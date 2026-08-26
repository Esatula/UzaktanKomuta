@echo off
cd /d "%~dp0"
echo.
echo ================================================
echo   UZAKTAN KOMUTA SISTEMI - ISTEMCI (FLUTTER)
echo ================================================
echo.
echo Flutter web uygulamasi Chrome'da aciliyor...
echo Bu islem ilk seferinde biraz surebilir.
echo.

set PURO="C:\Users\Burak\AppData\Local\Microsoft\WinGet\Packages\pingbird.Puro_Microsoft.Winget.Source_8wekyb3d8bbwe\puro.exe"

cd remote_control_client
%PURO% flutter run -d chrome

pause
