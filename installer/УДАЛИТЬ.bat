@echo off
if not exist "%~dp0data\uninstall.ps1" goto nozip
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0data\uninstall.ps1" %*
echo.
pause
exit /b
:nozip
chcp 65001 >nul
echo Сначала распакуйте архив целиком (правой кнопкой - Извлечь все), потом запустите этот файл.
echo Unpack the whole zip first, then run this file.
pause
