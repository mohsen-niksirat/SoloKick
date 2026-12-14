# SoloKick Authoritative Economy API (`server/economy_api`)

Lightweight FastAPI + SQLite ACID backend scaffold (1-line swap to PostgreSQL) for anti-crack online economy, HMAC-SHA256 match settlement, atomic Escrow P2P player trading, and stadium upgrades.

## Quick Run
```bash
pip install -r requirements.txt
uvicorn main:app --reload --port 8000
```
Then open `http://127.0.0.1:8000/docs` for interactive Swagger API docs.

## Local face processor (2.4.0 preview)

On Windows with Python 3.10, run `start-face.cmd` and wait for Uvicorn on port 42841.
The launcher uses a local virtual environment and a separate SQLite database for guest accounts.
On other systems install requirements-face.txt and run `python -m uvicorn main:app --host 127.0.0.1 --port 42841` in this directory with one worker.
For a USB-connected Android development device use `adb reverse tcp:42841 tcp:42841` while testing.

Open Look > AI Face Scan. Use a centered front view and a second photo turned roughly 35 degrees.
Generate creates a guest account per menu session on first use. The game posts resized images to the loopback service.
MediaPipe landmarks drive a fitted face surface on the default rig. This prototype does not implement FLAME, HRN, a full skull, or identity matching.
Input images stay in RAM for processing. Jobs, including the generated texture, expire in five minutes or on service exit.
Guest accounts remain in the service database. The client stores the GLB under user://avatars until removal or deletion of its profile.
Use Remove Local Face to revert. Other body models do not display this overlay. The lobby omits the local file identifier.

Run the optional integration check only with a disposable game profile and service database.
Set SOLOKICK_FACE_TEST=1 and use `godot --headless --path . -s test/face_scan_check.gd -- front.jpg side.jpg` from the project root.
