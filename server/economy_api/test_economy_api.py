import os
import uuid
from concurrent.futures import ThreadPoolExecutor
import tempfile
import unittest

from fastapi.testclient import TestClient

_tmp_db = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
_tmp_db.close()
os.environ["SOLOKICK_DB_PATH"] = _tmp_db.name
os.environ["SOLOKICK_ENV"] = "dev"

# Never use the normal server database when running tests.
_test_url = os.environ.get("SOLOKICK_TEST_POSTGRES", "")
os.environ["SOLOKICK_DATABASE_URL"] = _test_url
if _test_url:
    import psycopg
    _schema = "solo_" + uuid.uuid4().hex
    with psycopg.connect(_test_url) as _conn:
        _conn.execute("CREATE SCHEMA " + _schema)
    os.environ["PGOPTIONS"] = "-c search_path=" + _schema


def tearDownModule():
    if _test_url:
        with psycopg.connect(_test_url) as conn:
            conn.execute("DROP SCHEMA " + _schema + " CASCADE")
    os.unlink(_tmp_db.name)


import main as economy_main  # noqa: E402


class TestEconomyAPIAuth(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        economy_main.init_db()
        cls.client = TestClient(economy_main.app)

    def test_royalty_and_rollback(self):
        def account(name):
            row = self.client.post("/auth/register", json={"username": name}).json()
            return row["user_id"], {"Authorization": "Bearer " + row["token"]}

        def wallet(user):
            return self.client.get("/wallet/" + user[0], headers=user[1]).json()

        creator, buyer = account("designer"), account("fan")
        colors = {key: "#abcdef" for key in ("primary", "secondary", "shorts", "socks", "trim", "gk_base", "gk_sec")}
        design = dict(colors, pattern="chevron", collar="polo", crest="shield", sponsor="apex", density="6")
        def publish(price):
            return self.client.post("/market/kits", headers=creator[1], json={
                "user_id": creator[0], "dna": design, "price_credits": price,
            })
        def buy(user, listing, key):
            return self.client.post("/market/kits/buy", headers=user[1], json={
                "buyer_user_id": user[0], "listing_id": listing, "idempotency_key": key,
            })

        self.assertEqual(publish(11).status_code, 422)
        costly = publish(250).json()["id"]
        self.assertEqual(buy(buyer, costly, "expensive").status_code, 402)
        self.assertEqual(wallet(buyer)["kits"], [])
        design["pattern"] = "gradient"
        listing = publish(100).json()["id"]
        self.assertEqual(publish(100).status_code, 409)
        self.assertEqual(buy(creator, listing, "own").status_code, 400)
        with ThreadPoolExecutor(max_workers=4) as pool:
            responses = list(pool.map(lambda n: buy(buyer, listing, str(n)), range(4)))
        self.assertEqual(sorted(r.status_code for r in responses), [200, 409, 409, 409])
        sale = next(r.json() for r in responses if r.status_code == 200)
        self.assertEqual(sale, {"price_paid": 100, "creator_royalty": 70, "fee": 30})
        self.assertEqual(wallet(creator)["credits"], 270)
        self.assertEqual(wallet(buyer)["credits"], 100)
        self.assertEqual(wallet(buyer)["kits"][0]["dna"]["pattern"], "gradient")

    def test_upgrade_transfer_and_relist(self):
        def register(name):
            d = self.client.post("/auth/register", json={"username": name}).json()
            return d["user_id"], {"Authorization": "Bearer " + d["token"]}, d["starter_player_id"]
        seller, auth, player = register("coach")
        fans = [register("bidder" + str(i)) for i in range(4)]
        data = dict(user_id=seller, player_id=player, attribute="speed", idempotency_key="speed1")
        self.assertEqual(self.client.post("/players/upgrade", json=data, headers=auth).json()["attributes"]["speed"], 51)
        self.assertEqual(self.client.post("/players/upgrade", json=data, headers=auth).status_code, 409)
        def offer(uid, headers):
            return self.client.post("/market/list", json=dict(user_id=uid, player_id=player, price_credits=100), headers=headers).json()["listing_id"]
        listing = offer(seller, auth)
        board = self.client.get("/market?user_id=" + seller, headers=auth).json()
        row = next(p for p in board["players"] if p["id"] == listing)
        self.assertEqual(row["attributes"]["speed"], 51)
        self.assertEqual(self.client.post("/players/upgrade", json=data, headers=auth).status_code, 409)
        def bid(fan):
            uid, headers, _ = fan
            req = dict(buyer_user_id=uid, listing_id=listing, idempotency_key=uid)
            return self.client.post("/market/buy", json=req, headers=headers).status_code
        with ThreadPoolExecutor(max_workers=4) as pool:
            codes = list(pool.map(bid, fans))
        self.assertEqual(sorted(codes), [200, 404, 404, 404])
        uid, headers, _ = fans[codes.index(200)]
        roster = self.client.get("/wallet/" + uid, headers=headers).json()["players"]
        self.assertEqual(next(p for p in roster if p["id"] == player)["attributes"]["speed"], 51)
        renewed = offer(uid, headers)
        self.assertNotEqual(renewed, listing)
        cancel = dict(buyer_user_id=uid, listing_id=renewed, idempotency_key="cancel")
        self.assertEqual(self.client.post("/market/cancel", headers=headers, json=cancel).status_code, 200)

    def test_avatar_lifecycle(self):
        import base64
        import io
        from unittest.mock import patch
        from PIL import Image

        def photo(color):
            output = io.BytesIO()
            Image.new("RGB", (128, 128), color).save(output, "PNG")
            return base64.b64encode(output.getvalue()).decode()

        account = self.client.post("/auth/register", json={"username": "scanner"}).json()
        uid = account["user_id"]
        headers = {"Authorization": "Bearer " + account["token"]}
        payload = dict(user_id=uid, front_image_b64=photo("red"), side_image_b64=photo("red"))
        self.assertEqual(self.client.post("/avatar/generate", json=payload, headers=headers).status_code, 422)
        payload["side_image_b64"] = photo("green")
        with patch("avatar_mesh.build", return_value=(b"glTFdata", "#aa8866", {"Jaw_Width": 0.45})):
            job = self.client.post("/avatar/generate", json=payload, headers=headers).json()["job_id"]
        url = f"/avatar/model/{job}?user_id={uid}"
        self.assertEqual(self.client.get(url, headers=headers).content, b"glTFdata")
        status = self.client.get(f"/avatar/status/{job}?user_id={uid}", headers=headers).json()
        self.assertEqual(status["status"], "ready")
        self.assertNotIn("data", status)
        economy_main._expire_avatar(job)
        self.assertEqual(self.client.get(url, headers=headers).status_code, 404)
        with patch("avatar_mesh.build", side_effect=ValueError("No face")):
            job = self.client.post("/avatar/generate", json=payload, headers=headers).json()["job_id"]
        status = self.client.get(f"/avatar/status/{job}?user_id={uid}", headers=headers).json()
        self.assertEqual(status, {"status": "failed", "reason": "No face"})

    def test_trimmed_username_length(self) -> None:
        for name in ("   ", " x "):
            with self.subTest(name=name):
                self.assertEqual(self.client.post("/auth/register", json={"username": name}).status_code, 422)

    def test_starter_trade(self) -> None:
        def register(name):
            data = self.client.post("/auth/register", json={"username": name}).json()
            return data["user_id"], {"Authorization": "Bearer " + data["token"]}

        seller, headers = register("seller")
        buyer, buyer_headers = register("buyer")
        players = self.client.get(f"/wallet/{seller}", headers=headers).json()["players"]
        def offer(player):
            return self.client.post("/market/list", headers=headers, json={
                "user_id": seller, "player_id": player["id"], "price_credits": 100,
            })

        listing = offer(players[0])
        self.assertEqual(listing.status_code, 200, listing.text)
        self.assertEqual(offer(players[1]).status_code, 400)
        result = self.client.post("/market/buy", headers=buyer_headers, json={
            "buyer_user_id": buyer, "listing_id": listing.json()["listing_id"],
            "idempotency_key": "starter-trade-001",
        })
        self.assertEqual(result.status_code, 200, result.text)
        wallet = self.client.get(f"/wallet/{buyer}", headers=buyer_headers).json()
        self.assertEqual(wallet["credits"], 100)
        self.assertIn(players[0]["id"], [p["id"] for p in wallet["players"]])

    def test_auth_required_and_enforced(self) -> None:
        reg = self.client.post("/auth/register", json={"username": "tester_one"})
        self.assertEqual(reg.status_code, 200)
        data = reg.json()
        uid = data["user_id"]
        token = data["token"]

        # Unauthenticated wallet request -> 401
        r_no_auth = self.client.get(f"/wallet/{uid}")
        self.assertEqual(r_no_auth.status_code, 401)

        # Wrong Bearer token -> 403
        r_bad_auth = self.client.get(f"/wallet/{uid}", headers={"Authorization": "Bearer wrongtoken"})
        self.assertEqual(r_bad_auth.status_code, 403)

        # Valid Bearer token -> 200
        r_ok = self.client.get(f"/wallet/{uid}", headers={"Authorization": f"Bearer {token}"})
        self.assertEqual(r_ok.status_code, 200)
        self.assertEqual(r_ok.json()["credits"], 200)

        # Unauthenticated stadium upgrade -> 401
        r_upg_no_auth = self.client.post(
            "/stadium/upgrade",
            json={"user_id": uid, "facility_key": "turf_level", "idempotency_key": "k1"},
        )
        self.assertEqual(r_upg_no_auth.status_code, 401)

        # Authenticated stadium upgrade -> 200
        r_upg_ok = self.client.post(
            "/stadium/upgrade",
            json={"user_id": uid, "facility_key": "turf_level", "idempotency_key": "k2"},
            headers={"Authorization": f"Bearer {token}"},
        )
        self.assertEqual(r_upg_ok.status_code, 200)
        self.assertEqual(r_upg_ok.json()["new_level"], 2)

        # Unauthenticated avatar generate -> 401
        r_av_no_auth = self.client.post(
            "/avatar/generate",
            json={"user_id": uid, "front_image_b64": "ZmFrZQ==", "side_image_b64": "ZmFrZQ=="},
        )
        self.assertEqual(r_av_no_auth.status_code, 401)

        # Wrong Bearer token -> 403
        r_av_bad_auth = self.client.post(
            "/avatar/generate",
            json={"user_id": uid, "front_image_b64": "ZmFrZQ==", "side_image_b64": "ZmFrZQ=="},
            headers={"Authorization": "Bearer wrongtoken"},
        )
        self.assertEqual(r_av_bad_auth.status_code, 403)

        invalid = self.client.post("/avatar/generate", headers={"Authorization": f"Bearer {token}"},
            json={"user_id": uid, "front_image_b64": "ZmFrZQ==", "side_image_b64": "ZmFrZQ=="})
        self.assertEqual(invalid.status_code, 422)


if __name__ == "__main__":
    unittest.main()
