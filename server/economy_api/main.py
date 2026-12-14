"""
SoloKick Server-Authoritative Economy API (Anti-Crack ACID Backend)
- SQLite with BEGIN IMMEDIATE atomic transactions (1-line swap to PostgreSQL)
- HMAC-SHA256 signed match settlement (clients cannot forge credits/rewards)
- Atomic Escrow P2P Player Marketplace (zero item duplication exploits)
"""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import time
import threading
import uuid
from contextlib import contextmanager
from typing import Any

from fastapi import BackgroundTasks, Response, FastAPI, Header, HTTPException
from pydantic import BaseModel, ConfigDict, Field

DB_PATH = os.environ.get("SOLOKICK_DB_PATH", "solokick_economy.db")
SOLOKICK_ENV = os.environ.get("SOLOKICK_ENV", "dev").lower()
_RAW_SECRET = os.environ.get("SOLOKICK_SERVER_SECRET", "")
if not _RAW_SECRET:
    if SOLOKICK_ENV != "dev":
        raise RuntimeError("SOLOKICK_SERVER_SECRET must be set when SOLOKICK_ENV != 'dev'")
    _RAW_SECRET = "dev-change-me-in-production"
SERVER_SHARED_SECRET = _RAW_SECRET
MARKET_TAX_RATE = 0.05

app = FastAPI(title="SoloKick Authoritative Economy API", version="1.5.1")


def _extract_bearer_token(authorization: str | None) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid Authorization Bearer token")
    token = authorization[len("Bearer "):].strip()
    if not token:
        raise HTTPException(status_code=401, detail="Empty Bearer token")
    return token


def _verify_user_token(conn: sqlite3.Connection, user_id: str, authorization: str | None) -> sqlite3.Row:
    token = _extract_bearer_token(authorization)
    user = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    if not hmac.compare_digest(str(user["token"]), token):
        raise HTTPException(status_code=403, detail="Token does not match user_id")
    return user


def init_db() -> None:
    with sqlite3.connect(DB_PATH) as conn:
        conn.execute("PRAGMA journal_mode=WAL;")
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id TEXT PRIMARY KEY,
                username TEXT UNIQUE NOT NULL,
                token TEXT NOT NULL,
                credits INTEGER NOT NULL DEFAULT 200 CHECK (credits >= 0),
                turf_level INTEGER NOT NULL DEFAULT 1,
                stands_level INTEGER NOT NULL DEFAULT 1,
                lights_level INTEGER NOT NULL DEFAULT 1,
                training_level INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS players (
                id TEXT PRIMARY KEY,
                owner_user_id TEXT NOT NULL REFERENCES users(id),
                name TEXT NOT NULL,
                role TEXT NOT NULL,
                jersey_number INTEGER NOT NULL,
                attributes_json TEXT NOT NULL,
                appearance_json TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'OWNED' CHECK (status IN ('OWNED', 'IN_ESCROW'))
            );

            CREATE TABLE IF NOT EXISTS market_listings (
                id TEXT PRIMARY KEY,
                player_id TEXT UNIQUE NOT NULL REFERENCES players(id),
                seller_user_id TEXT NOT NULL REFERENCES users(id),
                price_credits INTEGER NOT NULL CHECK (price_credits > 0),
                status TEXT NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'SOLD', 'CANCELLED')),
                created_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS wallet_ledger (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id TEXT NOT NULL REFERENCES users(id),
                delta_credits INTEGER NOT NULL,
                reason TEXT NOT NULL,
                idempotency_key TEXT UNIQUE NOT NULL,
                created_at INTEGER NOT NULL
            );
            """
        )


@contextmanager
def atomic_tx():
    conn = sqlite3.connect(DB_PATH, isolation_level=None)
    conn.row_factory = sqlite3.Row
    try:
        conn.execute("BEGIN IMMEDIATE;")
        yield conn
        conn.execute("COMMIT;")
    except Exception:
        conn.execute("ROLLBACK;")
        raise
    finally:
        conn.close()


init_db()


class RegisterReq(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    username: str = Field(min_length=2, max_length=32)


class MatchSubmitReq(BaseModel):
    match_id: str
    user_id: str
    won: bool
    draw: bool
    human_goals: int = Field(ge=0, le=50)
    signature: str


class MarketListReq(BaseModel):
    user_id: str
    player_id: str
    price_credits: int = Field(gt=0)


class MarketBuyReq(BaseModel):
    buyer_user_id: str
    listing_id: str
    idempotency_key: str


class StadiumUpgradeReq(BaseModel):
    user_id: str
    facility_key: str
    idempotency_key: str


def verify_match_signature(req: MatchSubmitReq) -> bool:
    payload = f"{req.match_id}:{req.user_id}:{int(req.won)}:{int(req.draw)}:{req.human_goals}".encode("utf-8")
    expected = hmac.new(SERVER_SHARED_SECRET.encode("utf-8"), payload, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, req.signature)


@app.post("/auth/register")
def register_user(req: RegisterReq) -> dict[str, Any]:
    user_id = str(uuid.uuid4())
    token = secrets.token_hex(24)
    now = int(time.time())
    starter_player_id = str(uuid.uuid4())
    default_attrs = json.dumps({"speed": 50, "shot": 50, "pass": 50, "dribble": 50, "stamina": 50, "tackling": 50})
    default_app = json.dumps({"height_scale": 1.0, "build_scale": 1.0, "skin_tone": "#E0AC69", "hair_style": "short_fade"})

    try:
        with atomic_tx() as conn:
            conn.execute(
                "INSERT INTO users (id, username, token, credits, created_at) VALUES (?, ?, ?, 200, ?)",
                (user_id, req.username, token, now),
            )
            # Keep one active player when the other is listed for sale.
            conn.executemany(
                "INSERT INTO players (id, owner_user_id, name, role, jersey_number, attributes_json, appearance_json) "
                "VALUES (?, ?, ?, ?, ?, ?, ?)",
                [
                    (starter_player_id, user_id, "Striker", "FWD", 10, default_attrs, default_app),
                    (str(uuid.uuid4()), user_id, "Keeper", "GK", 1, default_attrs, default_app),
                ],
            )
    except sqlite3.IntegrityError:
        raise HTTPException(status_code=409, detail="Username already exists")

    return {"user_id": user_id, "token": token, "credits": 200, "starter_player_id": starter_player_id}


@app.get("/wallet/{user_id}")
def get_wallet(user_id: str, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    with sqlite3.connect(DB_PATH) as conn:
        conn.row_factory = sqlite3.Row
        user = _verify_user_token(conn, user_id, authorization)
        players = conn.execute("SELECT * FROM players WHERE owner_user_id = ?", (user_id,)).fetchall()
        return {
            "user_id": user["id"],
            "username": user["username"],
            "credits": user["credits"],
            "stadium": {
                "turf_level": user["turf_level"],
                "stands_level": user["stands_level"],
                "lights_level": user["lights_level"],
                "training_level": user["training_level"],
            },
            "players": [
                {
                    "id": p["id"],
                    "name": p["name"],
                    "role": p["role"],
                    "jersey_number": p["jersey_number"],
                    "status": p["status"],
                    "attributes": json.loads(p["attributes_json"]),
                    "appearance": json.loads(p["appearance_json"]),
                }
                for p in players
            ],
        }


@app.post("/match/submit")
def submit_match_result(req: MatchSubmitReq) -> dict[str, Any]:
    if not verify_match_signature(req):
        raise HTTPException(status_code=403, detail="Invalid HMAC-SHA256 server signature")

    base_credits = 150 if req.won else (80 if req.draw else 40)
    credits_earned = base_credits + req.human_goals * 30
    idem_key = f"match:{req.match_id}:{req.user_id}"
    now = int(time.time())

    with atomic_tx() as conn:
        user = conn.execute("SELECT credits FROM users WHERE id = ?", (req.user_id,)).fetchone()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")
        try:
            conn.execute(
                "INSERT INTO wallet_ledger (user_id, delta_credits, reason, idempotency_key, created_at) "
                "VALUES (?, ?, 'MATCH_REWARD', ?, ?)",
                (req.user_id, credits_earned, idem_key, now),
            )
        except sqlite3.IntegrityError:
            raise HTTPException(status_code=409, detail="Match reward already settled")

        new_credits = user["credits"] + credits_earned
        conn.execute("UPDATE users SET credits = ? WHERE id = ?", (new_credits, req.user_id))

    return {"ok": True, "credits_earned": credits_earned, "total_credits": new_credits}


@app.post("/market/list")
def list_player_for_sale(req: MarketListReq, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    listing_id = str(uuid.uuid4())
    now = int(time.time())

    with atomic_tx() as conn:
        _verify_user_token(conn, req.user_id, authorization)
        player = conn.execute(
            "SELECT id, owner_user_id, status FROM players WHERE id = ?",
            (req.player_id,),
        ).fetchone()
        if not player or player["owner_user_id"] != req.user_id:
            raise HTTPException(status_code=404, detail="Player not owned by user")
        if player["status"] != "OWNED":
            raise HTTPException(status_code=409, detail="Player already in escrow")

        owned_count = conn.execute(
            "SELECT COUNT(*) AS cnt FROM players WHERE owner_user_id = ? AND status = 'OWNED'",
            (req.user_id,),
        ).fetchone()["cnt"]
        if owned_count <= 1:
            raise HTTPException(status_code=400, detail="Cannot list your last active player")

        conn.execute("UPDATE players SET status = 'IN_ESCROW' WHERE id = ?", (req.player_id,))
        conn.execute(
            "INSERT INTO market_listings (id, player_id, seller_user_id, price_credits, status, created_at) "
            "VALUES (?, ?, ?, ?, 'ACTIVE', ?)",
            (listing_id, req.player_id, req.user_id, req.price_credits, now),
        )

    return {"ok": True, "listing_id": listing_id, "status": "ACTIVE"}


@app.post("/market/buy")
def buy_market_listing(req: MarketBuyReq, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    now = int(time.time())

    with atomic_tx() as conn:
        buyer = _verify_user_token(conn, req.buyer_user_id, authorization)
        listing = conn.execute(
            "SELECT * FROM market_listings WHERE id = ? AND status = 'ACTIVE'",
            (req.listing_id,),
        ).fetchone()
        if not listing:
            raise HTTPException(status_code=404, detail="Listing unavailable or already sold")
        if listing["seller_user_id"] == req.buyer_user_id:
            raise HTTPException(status_code=400, detail="Cannot buy your own listing")

        seller = conn.execute("SELECT credits FROM users WHERE id = ?", (listing["seller_user_id"],)).fetchone()
        if not seller:
            raise HTTPException(status_code=404, detail="User not found")

        price = int(listing["price_credits"])
        if buyer["credits"] < price:
            raise HTTPException(status_code=402, detail="Insufficient credits")

        seller_payout = int(round(price * (1.0 - MARKET_TAX_RATE)))

        try:
            conn.execute(
                "INSERT INTO wallet_ledger (user_id, delta_credits, reason, idempotency_key, created_at) "
                "VALUES (?, ?, 'MARKET_BUY', ?, ?)",
                (req.buyer_user_id, -price, f"{req.idempotency_key}:buy", now),
            )
            conn.execute(
                "INSERT INTO wallet_ledger (user_id, delta_credits, reason, idempotency_key, created_at) "
                "VALUES (?, ?, 'MARKET_SELL', ?, ?)",
                (listing["seller_user_id"], seller_payout, f"{req.idempotency_key}:sell", now),
            )
        except sqlite3.IntegrityError:
            raise HTTPException(status_code=409, detail="Duplicate transaction idempotency_key")

        conn.execute("UPDATE users SET credits = credits - ? WHERE id = ?", (price, req.buyer_user_id))
        conn.execute("UPDATE users SET credits = credits + ? WHERE id = ?", (seller_payout, listing["seller_user_id"]))
        conn.execute(
            "UPDATE players SET owner_user_id = ?, status = 'OWNED' WHERE id = ?",
            (req.buyer_user_id, listing["player_id"]),
        )
        conn.execute("UPDATE market_listings SET status = 'SOLD' WHERE id = ?", (req.listing_id,))

    return {"ok": True, "player_id": listing["player_id"], "price_paid": price, "seller_payout": seller_payout}


@app.post("/stadium/upgrade")
def upgrade_stadium(req: StadiumUpgradeReq, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    allowed = {"turf_level", "stands_level", "lights_level", "training_level"}
    if req.facility_key not in allowed:
        raise HTTPException(status_code=400, detail="Invalid facility_key")

    now = int(time.time())
    with atomic_tx() as conn:
        user = _verify_user_token(conn, req.user_id, authorization)

        current_lvl = int(user[req.facility_key])
        if current_lvl >= 5:
            raise HTTPException(status_code=400, detail="Facility already at max level (5)")

        cost = 100 * current_lvl
        if user["credits"] < cost:
            raise HTTPException(status_code=402, detail="Insufficient credits")

        try:
            conn.execute(
                "INSERT INTO wallet_ledger (user_id, delta_credits, reason, idempotency_key, created_at) "
                "VALUES (?, ?, 'STADIUM_UPGRADE', ?, ?)",
                (req.user_id, -cost, req.idempotency_key, now),
            )
        except sqlite3.IntegrityError:
            raise HTTPException(status_code=409, detail="Duplicate transaction idempotency_key")

        new_lvl = current_lvl + 1
        conn.execute(
            f"UPDATE users SET credits = credits - ?, {req.facility_key} = ? WHERE id = ?",
            (cost, new_lvl, req.user_id),
        )

    return {"ok": True, "facility_key": req.facility_key, "new_level": new_lvl, "cost": cost}


class AvatarGenerateReq(BaseModel):
    user_id: str
    front_image_b64: str = Field(min_length=4, max_length=3_000_000)
    side_image_b64: str = Field(min_length=4, max_length=3_000_000)


_AVATAR_JOBS: dict[str, dict[str, Any]] = {}
_AVATAR_LOCK = threading.Lock()
_AVATAR_SLOTS = threading.BoundedSemaphore(2)


def _avatar_owner(user_id, authorization):
    with sqlite3.connect(DB_PATH) as conn:
        conn.row_factory = sqlite3.Row
        _verify_user_token(conn, user_id, authorization)


def _avatar_worker(job_id, front, side):
    try:
        from avatar_mesh import build
        data, tone = build(front, side)
        if len(data) > 800_000:
            raise ValueError("Generated face exceeds the mobile size limit.")
        result = dict(status="ready", avatar_dna={"skin_tone": tone}, data=data)
    except ValueError as exc:
        result = dict(status="failed", reason=str(exc))
    except Exception:
        result = dict(status="failed", reason="Face processing unavailable. Check the server installation.")
    finally:
        _AVATAR_SLOTS.release()
    with _AVATAR_LOCK:
        if job_id in _AVATAR_JOBS:
            _AVATAR_JOBS[job_id].update(result)


def _expire_avatar(job_id):
    with _AVATAR_LOCK:
        _AVATAR_JOBS.pop(job_id, None)


@app.post("/avatar/generate")
def generate_avatar(req: AvatarGenerateReq, tasks: BackgroundTasks,
                    authorization: str | None = Header(default=None)) -> dict[str, Any]:
    _avatar_owner(req.user_id, authorization)
    if not _AVATAR_SLOTS.acquire(blocking=False):
        raise HTTPException(429, "Face processor busy. Try again shortly.")
    try:
        from avatar_mesh import photo
        front, side = photo(req.front_image_b64), photo(req.side_image_b64)
        if front.size == side.size and front.tobytes() == side.tobytes():
            raise ValueError("Choose two different photos.")
    except ValueError as exc:
        _AVATAR_SLOTS.release()
        raise HTTPException(422, str(exc)) from exc
    except Exception as exc:
        _AVATAR_SLOTS.release()
        raise HTTPException(503, "Install the face processing dependencies.") from exc
    job_id = str(uuid.uuid4())
    with _AVATAR_LOCK:
        if len(_AVATAR_JOBS) >= 64:
            _AVATAR_SLOTS.release()
            raise HTTPException(429, "Job capacity reached.")
        _AVATAR_JOBS[job_id] = dict(user_id=req.user_id, status="queued")
    expiry = threading.Timer(300, _expire_avatar, args=(job_id,))
    expiry.daemon = True
    expiry.start()
    tasks.add_task(_avatar_worker, job_id, front, side)
    return {"job_id": job_id, "status": "queued"}


def _get_avatar(job_id, user_id, authorization):
    _avatar_owner(user_id, authorization)
    with _AVATAR_LOCK:
        job = _AVATAR_JOBS.get(job_id)
        if not job or job["user_id"] != user_id:
            raise HTTPException(404, "Avatar job not found")
        return job.copy()


@app.get("/avatar/status/{job_id}")
def get_avatar_status(job_id: str, user_id: str, authorization: str | None = Header(default=None)):
    job = _get_avatar(job_id, user_id, authorization)
    return {key: job[key] for key in ("status", "avatar_dna", "reason") if key in job}


@app.get("/avatar/model/{job_id}")
def get_avatar_model(job_id: str, user_id: str, authorization: str | None = Header(default=None)):
    job = _get_avatar(job_id, user_id, authorization)
    if job["status"] != "ready":
        raise HTTPException(409, "Model not ready")
    return Response(job["data"], media_type="model/gltf-binary", headers={"Cache-Control": "no-store"})
