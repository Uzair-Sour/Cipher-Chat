@echo off
setlocal
cd /d "%~dp0" || exit /b 1
title BakarCipher Secure Messaging
set "BAKARCIPHER_DEMO="
if not "%~2"=="" goto usage
if /i "%~1"=="--demo" set "BAKARCIPHER_DEMO=1"
if not "%~1"=="" if /i not "%~1"=="--demo" if /i not "%~1"=="--setup-demo" goto usage

if not exist "venv\Scripts\python.exe" (
    echo [SETUP] Creating virtual environment...
    python -m venv venv || goto startup_failed
    "venv\Scripts\python.exe" -m pip install -r backend\requirements.txt || goto startup_failed
)

if /i "%~1"=="--setup-demo" (
    "venv\Scripts\python.exe" -m backend.seed
    exit /b
)

if defined BAKARCIPHER_DEMO (
    if not exist "data\demo.db" (
        echo [ERROR] Run run_server.bat --setup-demo first.
        exit /b 1
    )
    echo [INFO] Using the isolated demo database.
) else (
    echo [INFO] Using the existing project database.
)

echo [INFO] Admin Panel: http://127.0.0.1:8080/admin/
echo [INFO] API Docs:    http://127.0.0.1:8080/api/docs
echo [INFO] User Client: http://127.0.0.1:8080/user/
echo Press Ctrl+C to stop the server.

"venv\Scripts\python.exe" -m uvicorn backend.main:app --host 0.0.0.0 --port 8080 --reload --no-proxy-headers
if errorlevel 1 goto startup_failed
exit /b 0

:usage
echo Usage: run_server.bat [--setup-demo ^| --demo]
exit /b 2

:startup_failed
echo [ERROR] SecureMsg could not start. Check the error above.
exit /b 1
