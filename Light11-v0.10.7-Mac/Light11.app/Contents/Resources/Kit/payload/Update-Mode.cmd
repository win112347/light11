@echo off
setlocal
net session >nul 2>&1
if errorlevel 1 (
 echo Right-click this file and choose Run as administrator.
 pause
 exit /b 1
)
echo Light11 update control
echo 1. Request manual-only Windows updates
echo 2. Restore normal Windows automatic updates
echo 3. Open Windows Update
echo 4. Check for Defender security definitions
choice /c 1234 /n /m "Select 1, 2, 3 or 4: "
if errorlevel 4 (
 powershell.exe -NoProfile -Command "Update-MpSignature"
 pause
 exit /b 0
)
if errorlevel 3 (
 start "" ms-settings:windowsupdate
 exit /b 0
)
if errorlevel 2 (
 reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoUpdate /f
 reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v ExcludeWUDriversInQualityUpdate /f
 echo Automatic updates restored to Windows defaults. Restart if needed.
) else (
 reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoUpdate /t REG_DWORD /d 1 /f
 reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v ExcludeWUDriversInQualityUpdate /t REG_DWORD /d 1 /f
 echo Manual-only requested. Windows Home can override these policies.
 echo Keep Defender definitions and security fixes current.
)
pause
