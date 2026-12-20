# SoloKick Authoritative Economy API (`server/economy_api`)

FastAPI supports PostgreSQL and a local SQLite development database.
It handles player upgrades and transfers, kit licenses, HMAC-SHA256 match settlement and stadium upgrades.

## Online market in 2.5.0

From this directory, install requirements.txt with Python 3.10 in a virtual environment.
Set SOLOKICK_DATABASE_URL to a PostgreSQL connection URI for a dedicated database.
Use a role with permission to create tables in its schema. Keep the URI on the server.
If the variable is empty the service opens SQLite instead. Existing SQLite data stays separate.

On Windows, start-market.cmd creates its own virtual environment and binds to loopback.
It requires SOLOKICK_DATABASE_URL. For a local SQLite demo use the quick run below.
For Android USB testing, run `adb reverse tcp:8000 tcp:8000` on the development PC.
Select Market and connect to `http://127.0.0.1:8000` or enter a hosted HTTPS endpoint.
Use `adb reverse --remove tcp:8000` after testing.

The first connection creates a club. The token is stored locally per endpoint.
Clearing app data can lose access. There is no account recovery flow yet.
Local credits and online club credits are independent. Local match rewards stay local.

- Select a stat and upgrade an owned player. List locks the player until purchase or cancellation.
  Player sales retain the 5% transfer fee.
- Customize a kit in Look, then publish it in Market. Buyers receive a reusable license.
  Each license pays the designer 70% and removes 30% from circulation.
- Select Play or equip a kit before entering a match. Go Offline returns to the local roster.

Run `python -m pip install pytest httpx` then `python -m pytest test_economy_api.py`.
Tests default to temporary SQLite. For PostgreSQL set SOLOKICK_TEST_POSTGRES to a test
database URI with schema creation permission. The suite creates and drops its own schema.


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
In 2.9.6 the two-view service returns a cropped portrait and seven estimated shape weights for Studio 001. Adjust the weights in Face and the projection in Photo. For a single photo, use the offline button, then Align eyes and tap the leftmost eye first. This path uses manual alignment on the device and needs no service.
Input images stay in RAM for processing. Jobs, including the generated texture, expire in five minutes or on service exit.
Guest accounts remain in the service database. The client stores the GLB under user://avatars until removal or deletion of its profile.
Remove local face deletes the cached GLB or offline JPEG and restores the previous facial controls. The lobby excludes the portrait ID, alignment and previous settings. The selected shape weights are part of character appearance.

Run the optional integration check only with a disposable game profile and service database.
Set SOLOKICK_FACE_TEST=1 and use a temporary APPDATA folder containing sk29-. Run `godot --headless --path . -s test/face_scan_check.gd -- front.jpg side.jpg` from the project root. Omit side.jpg for the offline check.
