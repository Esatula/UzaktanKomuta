@echo off
cd /d "%~dp0"
echo.
echo ================================================
echo   REMOTE CONTROL SYSTEM - SERVER SETUP
echo ================================================
echo.

REM Sanal ortam yoksa olustur
if not exist "venv" (
    echo [1/3] Sanal ortam olusturuluyor...
    python -m venv venv
    echo Tamam.
)

REM Sanal ortami etkinlestir
echo [2/3] Sanal ortam etkinlestiriliyor...
call venv\Scripts\activate.bat

REM Bagimliliklari kur
echo [3/3] Bagimliliklar kontrol ediliyor...
pip install -r requirements.txt

echo.
echo ================================================
echo   SUNUCU BASLATILIYOR...
echo ================================================
python server.py
pause
