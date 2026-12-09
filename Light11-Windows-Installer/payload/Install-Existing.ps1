# Install Light11 on an already running Windows 11 desktop. No Windows Setup.
$ErrorActionPreference = 'Stop'
$result = 0
try {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Administrator approval is required.' }
    $os = Get-CimInstance Win32_OperatingSystem
    if ($os.ProductType -ne 1 -or [int]$os.BuildNumber -lt 22000 -or $os.Caption -notmatch 'Windows 11') { throw 'This installer is intended for Windows 11 client PCs only.' }
    Write-Host 'Light11 - existing Windows installer' -ForegroundColor Cyan
    Write-Host 'No USB, ISO, Windows reinstall or disk formatting is required.'
    Write-Host 'This removes selected apps (including Family Safety) and OneDrive, changes privacy, update and desktop settings, and installs missing Firefox and Seelen UI.'
    Write-Host 'Reremove and its update-triggered cleanup task will also be installed. Win11Debloat force-removes Edge browser and Copilot; WebView2 is retained. Force-removing Edge is not recommended and may break features. Back up browser data and ensure another browser is available.'
    Write-Host 'Back up important files, including OneDrive files, before continuing.'
    Write-Host 'Run from your own signed-in administrator account; using another account at UAC applies user settings to that account.'
    if ((Read-Host 'Type INSTALL to proceed') -cne 'INSTALL') { Write-Host 'Cancelled. No changes made.'; exit 0 }
    $source = Join-Path $PSScriptRoot 'Apply-Lite.ps1'
    $target = Join-Path $env:ProgramFiles 'Light11-Existing'
    New-Item -Path $target -ItemType Directory -Force | Out-Null
    if ((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Installation folder cannot be a junction or symbolic link.' }
    $acl = Get-Acl -LiteralPath $target
    $acl.SetSecurityDescriptorSddlForm('D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)',[Security.AccessControl.AccessControlSections]::Access)
    Set-Acl -LiteralPath $target -AclObject $acl
    $installed = Join-Path $target 'Apply-Lite.ps1'
    if (Test-Path -LiteralPath $installed) {
        if ((Get-Item -LiteralPath $installed).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Installation script cannot be a symbolic link.' }
    }
    Copy-Item -LiteralPath $source -Destination $installed -Force
    $acl = Get-Acl -LiteralPath $installed
    $acl.SetSecurityDescriptorSddlForm('D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;0x1200a9;;;BU)',[Security.AccessControl.AccessControlSections]::Access)
    Set-Acl -LiteralPath $installed -AclObject $acl
    $icon = Join-Path $target 'Reremove.ico'
    if ((Test-Path -LiteralPath $icon) -and ((Get-Item -LiteralPath $icon).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Installation icon cannot be a symbolic link.' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Reremove.ico') -Destination $icon -Force
    # Reset retry count on a deliberate new installation; offline retries reference the local copy.
    Remove-Item -LiteralPath (Join-Path $target 'apps.attempts') -Force -ErrorAction SilentlyContinue
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    & $exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $installed -Mode Both
    $result = $LASTEXITCODE
    Write-Host "Setup log: $target\setup.log"
    Write-Host 'Review any warnings. Internet is required for app downloads. Restart Windows manually when ready.'
} catch { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red; $result = 1 }
[void](Read-Host 'Press Enter to close')
exit $result
