@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "PY=python"
where python >nul 2>nul || set "PY=py -3"
%PY% tool\make_download_zip.py
echo.
echo 即将打开 Netlify Drop，把 docs\download.zip 拖进去即可。
start "" "https://app.netlify.com/drop"
pause
