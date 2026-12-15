@echo off
setlocal
cd /d "%~dp0"
if not defined SOLOKICK_DATABASE_URL (
    echo Set SOLOKICK_DATABASE_URL to your PostgreSQL connection URI first.
    exit /b 1
)
set "ENV_DIR=%LOCALAPPDATA%\SoloKick\market250"
set "PY=%ENV_DIR%\Scripts\python.exe"
if not exist "%PY%" (
    py -3.10 -m venv "%ENV_DIR%" || exit /b 1
)
"%PY%" -c "import psycopg, fastapi, uvicorn, numpy, scipy, PIL" >nul 2>&1
if errorlevel 1 (
    "%PY%" -m pip install --timeout 180 -r requirements.txt || exit /b 1
)
"%PY%" -m uvicorn main:app --host 127.0.0.1 --port 8000 --no-access-log
