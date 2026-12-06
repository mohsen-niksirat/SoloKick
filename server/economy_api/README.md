# SoloKick Authoritative Economy API (`server/economy_api`)

Lightweight FastAPI + SQLite ACID backend scaffold (1-line swap to PostgreSQL) for anti-crack online economy, HMAC-SHA256 match settlement, atomic Escrow P2P player trading, and stadium upgrades.

## Quick Run
```bash
pip install -r requirements.txt
uvicorn main:app --reload --port 8000
```
Then open `http://127.0.0.1:8000/docs` for interactive Swagger API docs.
