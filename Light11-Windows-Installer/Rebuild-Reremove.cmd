@echo off
setlocal
set "LIGHT11_BOOTSTRAP=%~dp0payload\Apply-Lite.ps1"
if not exist "%LIGHT11_BOOTSTRAP%" (
 echo Extract the entire Light11 ZIP before running the rebuilder.
 pause
 exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "try { $p = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList ('-NoLogo -NoProfile -ExecutionPolicy Bypass -File ' + [char]34 + $env:LIGHT11_BOOTSTRAP + [char]34 + ' -Mode ReremoveRebuild') -Verb RunAs -Wait -PassThru -ErrorAction Stop; exit $p.ExitCode } catch { Write-Host $_.Exception.Message; exit 1 }"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (echo Rebuilder did not complete successfully. Check the log. & pause)
exit /b %RESULT%
