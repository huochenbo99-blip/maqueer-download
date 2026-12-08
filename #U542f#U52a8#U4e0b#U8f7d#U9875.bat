@echo off
chcp 65001 >nul
cd /d "%~dp0"
set PORT=8080
set "PY=python"
where python >nul 2>nul || set "PY=py -3"
set "IP="
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /c:"IPv4"') do set "IP=%%a"
set "IP=%IP: =%"
echo ==========================================
echo   麻雀儿 Android 下载页
echo.
echo   电脑本机：http://127.0.0.1:%PORT%/docs/download/
if not "%IP%"=="" echo   手机访问：http://%IP%:%PORT%/docs/download/
echo.
echo   手机和电脑需连接同一个 Wi-Fi。
echo   按 Ctrl+C 停止服务。
echo ==========================================
start "" "http://127.0.0.1:%PORT%/docs/download/"
%PY% -m http.server %PORT%
pause
