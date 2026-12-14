@echo off
setlocal
cd /d "%~dp0"
set "ENV_DIR=%LOCALAPPDATA%\SoloKick\face240"
set "PY=%ENV_DIR%\Scripts\python.exe"
if not exist "%PY%" (
    py -3.10 -m venv "%ENV_DIR%" || exit /b 1
)
"%PY%" -c "import mediapipe, avatar_mesh, fastapi, uvicorn" >nul 2>&1
if errorlevel 1 (
    "%PY%" -m pip install --timeout 180 -r requirements-face.txt || exit /b 1
)
set "SOLOKICK_DB_PATH=%ENV_DIR%\face-guests.db"
echo Starting SoloKick Face on 127.0.0.1 port 42841. Press Ctrl+C to stop.
"%PY%" -c "import mediapipe, avatar_mesh, uvicorn, main; uvicorn.run(main.app, host='127.0.0.1', port=42841, access_log=False)"
