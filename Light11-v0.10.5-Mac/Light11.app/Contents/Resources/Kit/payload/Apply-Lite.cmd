@echo off
setlocal
set "MODE=%~1"
if /i "%MODE%"=="Auto" (
 set "MODE=Both"
 set "AUTO=1"
 goto run
)
if /i "%MODE%"=="Prepare" goto run
if /i "%MODE%"=="Machine" goto run
if /i "%MODE%"=="User" goto run
if /i "%MODE%"=="Privacy" goto run
if /i "%MODE%"=="Apps" goto run
if /i "%MODE%"=="Reremove" goto run
if /i "%MODE%"=="ReremoveSetup" goto run
set "MODE=Both"
:run
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply-Lite.ps1" -Mode "%MODE%"
set "RESULT=%ERRORLEVEL%"
if /i "%MODE%"=="Both" if not defined AUTO pause
exit /b %RESULT%
