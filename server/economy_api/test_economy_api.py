import os
import tempfile
import unittest

from fastapi.testclient import TestClient

_tmp_db = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
_tmp_db.close()
os.environ["SOLOKICK_DB_PATH"] = _tmp_db.name
os.environ["SOLOKICK_ENV"] = "dev"

import main as economy_main  # noqa: E402


class TestEconomyAPIAuth(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        economy_main.init_db()
        cls.client = TestClient(economy_main.app)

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

        # Authenticated avatar generate & status -> 200
        r_av_ok = self.client.post(
            "/avatar/generate",
            json={"user_id": uid, "front_image_b64": "ZmFrZQ==", "side_image_b64": "ZmFrZQ=="},
            headers={"Authorization": f"Bearer {token}"},
        )
        self.assertEqual(r_av_ok.status_code, 200)
        job_id = r_av_ok.json()["job_id"]
        self.assertEqual(r_av_ok.json()["status"], "queued")

        r_av_status = self.client.get(
            f"/avatar/status/{job_id}?user_id={uid}",
            headers={"Authorization": f"Bearer {token}"},
        )
        self.assertEqual(r_av_status.status_code, 200)
        self.assertEqual(r_av_status.json()["status"], "ready")
        self.assertIn("avatar_dna", r_av_status.json())


if __name__ == "__main__":
    unittest.main()
