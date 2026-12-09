# Windows PowerShell 5.1. Light11 customization: privacy, appearance, OneDrive removal and app installs.
param([ValidateSet('Prepare','Machine','User','Both','Privacy','Apps','Reremove','ReremoveAuto','ReremoveSetup','ReremoveRebuild')][string]$Mode='Both')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$reremoveDir = Join-Path $env:ProgramFiles 'Light11-Reremove'
$reremoveState = 'HKLM:\SOFTWARE\Light11\Reremove'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
# Desktop launcher requests elevation rather than running elevated without consent.
if ($Mode -in @('Reremove','ReremoveRebuild') -and !$admin) {
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $elevateArgs = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "{0}" -Mode {1}' -f $PSCommandPath,$Mode
    try { Start-Process -FilePath $exe -ArgumentList $elevateArgs -Verb RunAs }
    catch { Write-Host "Reremove was not started: $($_.Exception.Message)" }
    exit
}
$logDir = Join-Path $env:ProgramData 'LiteGaming'
# The existing-Windows installer stages its code and downloads in a protected folder.
if ($root -eq (Join-Path $env:ProgramFiles 'Light11-Existing')) { $logDir = $root }
# The SYSTEM task writes only to the administrator-protected installation folder.
if ($Mode -eq 'ReremoveAuto' -or ($Mode -eq 'Reremove' -and $root -eq $reremoveDir)) {
    if ($root -ne $reremoveDir -or !(Test-Path -LiteralPath $reremoveDir -PathType Container) -or ((Get-Item -LiteralPath $reremoveDir).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid Reremove installation folder.' }
    $logDir = $reremoveDir
}
New-Item -Path $logDir -ItemType Directory -Force | Out-Null
$log = Join-Path $logDir $(if ($Mode -in @('Reremove','ReremoveAuto')) { 'reremove.log' } else { 'setup.log' })
function Log([string]$Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Mode, $Message
    Write-Host $line
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
}
function Try-Step([string]$Name,[scriptblock]$Action) {
    try { Log "START: $Name"; & $Action; Log "OK: $Name" }
    catch { Log "WARNING: ${Name}: $($_.Exception.Message)" }
}
function Dword([string]$Path,[string]$Name,[int]$Value) {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null
}

function Set-LiteServices {
    # Xbox app services are unnecessary for Prism Java sign-in via OAuth.
    # Keep XboxGipSvc (controllers), Microsoft account sign-in, Credential
    # Manager, Store licensing, Windows Installer and all security services.
    foreach ($name in @('RetailDemo','MapsBroker','Fax','WMPNetworkSvc','RemoteRegistry')) {
        $svc=Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($svc) {
            Try-Step "Disable unused service $name" {
                Set-Service -Name $name -StartupType Disabled -ErrorAction Stop
                if ($svc.Status -eq 'Running') { Stop-Service -Name $name -ErrorAction Stop }
            }
        }
    }
}
function Disable-OptionalTasks {
    # Exact optional task names only. Keep compatibility assessments, Updates,
    # Firefox/Edge WebView2 update tasks, Defender and maintenance untouched.
    $tasks=@(
        @{Path='\Microsoft\Windows\Maps\';Name='MapsUpdateTask'},
        @{Path='\Microsoft\Windows\Maps\';Name='MapsToastTask'},
        @{Path='\Microsoft\Windows\Feedback\Siuf\';Name='DmClient'},
        @{Path='\Microsoft\Windows\Feedback\Siuf\';Name='DmClientOnScenarioDownload'},
        @{Path='\Microsoft\Windows\Customer Experience Improvement Program\';Name='Consolidator'},
        @{Path='\Microsoft\Windows\Customer Experience Improvement Program\';Name='UsbCeip'}
    )
    foreach ($task in $tasks) {
        if (Get-ScheduledTask -TaskPath $task.Path -TaskName $task.Name -ErrorAction SilentlyContinue) {
            Try-Step "Disable optional task $($task.Path)$($task.Name)" {
                Disable-ScheduledTask -TaskPath $task.Path -TaskName $task.Name -ErrorAction Stop | Out-Null
            }
        }
    }
}
function Set-DefaultUserPreferences {
    # Before first sign-in, seed only known current-user settings in the default profile.
    $hive = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
    if (!(Test-Path -LiteralPath $hive)) { throw 'Default profile registry hive not found.' }
    & reg.exe load HKU\Light11Default "$hive" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not load default profile hive.' }
    try {
        $prefix='HKU\Light11Default\Software\Microsoft\Windows\CurrentVersion'
        $settings = @{
            'Explorer\Advanced'=@{Start_IrisRecommendations=0;Start_TrackDocs=0;Start_TrackProgs=0;Start_RecommendRecentFiles=0;Start_Layout=1;TaskbarDa=0;ShowCopilotButton=0}
            'Start'=@{ShowRecentList=0;ShowRecentSection=0;ShowAllPinsList=1;StartMenuSize=1}
            'ContentDeliveryManager'=@{SilentInstalledAppsEnabled=0;PreInstalledAppsEnabled=0;OemPreInstalledAppsEnabled=0;SystemPaneSuggestionsEnabled=0}
            'UserProfileEngagement'=@{ScoobeSystemSettingEnabled=0}
            'AdvertisingInfo'=@{Enabled=0}
            'Privacy'=@{TailoredExperiencesWithDiagnosticDataEnabled=0}
            'SearchSettings'=@{IsDynamicSearchBoxEnabled=0;IsMSACloudSearchEnabled=0;IsAADCloudSearchEnabled=0;IsDeviceSearchHistoryEnabled=0}
            'Themes\Personalize'=@{AppsUseLightTheme=0;SystemUsesLightTheme=0}
        }
        foreach ($sub in $settings.Keys) {
            foreach ($name in $settings[$sub].Keys) {
                & reg.exe add "$prefix\$sub" /v $name /t REG_DWORD /d ($settings[$sub][$name]) /f | Out-Null
                if ($LASTEXITCODE -ne 0) { Log "Default user value $name could not be set." }
            }
        }
        & reg.exe add 'HKU\Light11Default\Software\Microsoft\InputPersonalization' /v RestrictImplicitTextCollection /t REG_DWORD /d 1 /f | Out-Null
        & reg.exe add 'HKU\Light11Default\Software\Microsoft\InputPersonalization' /v RestrictImplicitInkCollection /t REG_DWORD /d 1 /f | Out-Null
        & reg.exe add 'HKU\Light11Default\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' /v HasAccepted /t REG_DWORD /d 0 /f | Out-Null
        $wallpaper = Join-Path $env:WINDIR 'Web\Wallpaper\Windows\img19.jpg' 
        if (Test-Path -LiteralPath $wallpaper) {
            $desktop = 'HKU\Light11Default\Control Panel\Desktop'
            & reg.exe add $desktop /v Wallpaper /t REG_SZ /d "$wallpaper" /f | Out-Null
            & reg.exe add $desktop /v WallpaperStyle /t REG_SZ /d 10 /f | Out-Null
            & reg.exe add $desktop /v TileWallpaper /t REG_SZ /d 0 /f | Out-Null
        } else { Log "Dark wallpaper not found: $wallpaper" }
        # OneDrive installs itself at first sign-in from this Run entry; the value may not exist.
        & reg.exe delete 'HKU\Light11Default\Software\Microsoft\Windows\CurrentVersion\Run' /v OneDriveSetup /f 2>&1 | Out-Null
    } finally {
        & reg.exe unload HKU\Light11Default | Out-Null
        if ($LASTEXITCODE -ne 0) { Log 'WARNING: Could not unload the default-user hive.' }
    }
}
function Set-PrivacyDefaults {
    # Windows Home honors required diagnostics at minimum; never claim zero network traffic.
    $data='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'
    Dword $data 'AllowTelemetry' 1
    Dword $data 'DoNotShowFeedbackNotifications' 1
    Dword $data 'DisableTelemetryOptInSettingsUx' 1
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'AllowRecallEnablement' 0
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\InputPersonalization' 'AllowInputPersonalization' 0
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsGetDiagnosticInfo' 2
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo' 'DisabledByGroupPolicy' 1
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableActivityFeed' 0
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'PublishUserActivities' 0
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'UploadUserActivities' 0
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors' 'DisableLocation' 1
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\FindMyDevice' 'AllowFindMyDevice' 0
    # Keep SmartScreen enabled explicitly despite declining Express settings.
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableSmartScreen' 1
    New-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name ShellSmartScreenLevel -PropertyType String -Value Warn -Force | Out-Null
}
function Set-UserPrivacy {
    Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
    Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0
    Dword 'HKCU:\Software\Microsoft\InputPersonalization' 'RestrictImplicitTextCollection' 1
    Dword 'HKCU:\Software\Microsoft\InputPersonalization' 'RestrictImplicitInkCollection' 1
    Dword 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted' 0
    Dword 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
    Dword 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' 'DisableTailoredExperiencesWithDiagnosticData' 1
    Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'Start_TrackProgs' 0
    Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'Start_TrackDocs' 0
    $search='HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'
    foreach ($name in @('IsDynamicSearchBoxEnabled','IsMSACloudSearchEnabled','IsAADCloudSearchEnabled','IsDeviceSearchHistoryEnabled')) { Dword $search $name 0 }
    Dword 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
}
function Disable-RecallFeature {
    # Only service the named optional feature, after installation. No forced reboot or system-file deletion.
    $feature = Get-WindowsOptionalFeature -Online | Where-Object FeatureName -eq 'Recall'
    if (!$feature) { Log 'Recall optional feature not present in this Windows image.'; return }
    if ($feature.State -in @('Disabled','DisabledWithPayloadRemoved','DisablePending')) { Log "Recall feature state: $($feature.State)"; return }
    $result = Disable-WindowsOptionalFeature -Online -FeatureName Recall -NoRestart
    Log "Recall feature disable requested. Restart needed: $($result.RestartNeeded)."
    $state = Get-WindowsOptionalFeature -Online -FeatureName Recall
    Log "Recall feature state after servicing: $($state.State)."
}
function Set-ManualUpdates {
    # Best-effort Windows policy; Home/build differences can override it.
    # Do not disable servicing services, Defender, the firewall or update access.
    $wu='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    Dword "$wu\AU" 'NoAutoUpdate' 1
    Dword $wu 'ExcludeWUDriversInQualityUpdate' 1
    Dword 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'IsContinuousInnovationOptedIn' 0
}
function Clear-CustomSetupPassword {
    # Setup normally scrubs passwords; remove residual credentials from our generated answer file only.
    $marker=Join-Path $root 'custom-install.marker'
    if (!(Test-Path -LiteralPath $marker)) { return }
    foreach ($relative in @('Panther\Unattend\Unattend.xml','Panther\unattend.xml','Panther\UnattendGC\unattend.xml')) {
        $path=Join-Path $env:WINDIR $relative
        if (!(Test-Path -LiteralPath $path)) { continue }
        [xml]$answer=Get-Content -LiteralPath $path -Raw
        $nodes=@($answer.SelectNodes("//*[local-name()='LocalAccount']/*[local-name()='Password']"))
        foreach ($node in $nodes) { [void]$node.ParentNode.RemoveChild($node) }
        if ($nodes.Count) { $answer.Save($path) }
    }
    Remove-Item -LiteralPath $marker -Force
}
function Prepare-Setup {
    # Short, registry-only specialize pass. Never run DISM, AppX removal, Firefox,
    # compiler or a shell start while the Windows installer is waiting.
    Try-Step 'Set minimal diagnostics and reject optional sharing' { Set-PrivacyDefaults }
    Try-Step 'Request manual-only Windows updates' { Set-ManualUpdates }
    Try-Step 'Seed dark mode and suppress app offers before account setup' { Set-DefaultUserPreferences }
    Try-Step 'Request local-account path if supported' {
        Dword 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 1
        Dword 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'DisablePrivacyExperience' 1
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OOBE' 'DisablePrivacyExperience' 1
    }
    Try-Step 'Suppress consumer suggestions where supported' {
        $cloud='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'
        Dword $cloud 'DisableWindowsConsumerFeatures' 1
        Dword $cloud 'DisableConsumerAccountStateContent' 1
        Dword $cloud 'DisableCloudOptimizedContent' 1
    }
}
function Machine-Settings {
    Try-Step 'Set minimal diagnostics and reject optional sharing' { Set-PrivacyDefaults }
    Try-Step 'Disable optional Recall feature after setup' { Disable-RecallFeature }
    Try-Step 'Request manual-only updates' { Set-ManualUpdates }
    Try-Step 'Request offline local-account path if supported' {
        Dword 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 1
    }
    Set-LiteServices
    Try-Step 'Disable optional feedback and maps scheduled tasks' { Disable-OptionalTasks }
    Try-Step 'Turn off Xbox Game DVR machine policy' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
    }
    Try-Step 'Hide Start Recommended section where supported' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer' 'HideRecommendedSection' 1
    }
    Try-Step 'Disable Bing/cloud search and search highlights where supported' {
        $search='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'
        Dword $search 'AllowCloudSearch' 0
        Dword $search 'DisableWebSearch' 1
        Dword $search 'ConnectedSearchUseWeb' 0
        Dword $search 'EnableDynamicContentInWSB' 0
    }
    Try-Step 'Turn off early non-security updates' {
        Dword 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'IsContinuousInnovationOptedIn' 0
    }
    Try-Step 'Disable peer-to-peer update sharing (where edition supports policy)' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0
    }
    Try-Step 'Suppress first-run privacy experience where supported (not security features)' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OOBE' 'DisablePrivacyExperience' 1
    }
    Try-Step 'Disable consumer suggestions (where edition supports policy)' {
        $cloud='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'
        Dword $cloud 'DisableWindowsConsumerFeatures' 1
        Dword $cloud 'DisableConsumerAccountStateContent' 1
        Dword $cloud 'DisableCloudOptimizedContent' 1
        Dword $cloud 'DisableSoftLanding' 1
    }
    Try-Step 'Set required diagnostic data (not zero)' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 1
    }
    Try-Step 'Disable Widgets policy (where supported)' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0
    }
    Try-Step 'Disable OneDrive file sync policy' { Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' 'DisableFileSyncNGSC' 1 }
    Try-Step 'Disable Copilot via legacy policy (where supported)' {
        Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    }
}
function Set-DarkAppearance {
    $theme = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Dword $theme 'AppsUseLightTheme' 0
    Dword $theme 'SystemUsesLightTheme' 0
    $wallpaper = Join-Path $env:WINDIR 'Web\Wallpaper\Windows\img19.jpg'
    if (!(Test-Path -LiteralPath $wallpaper)) {
        Log 'Dark wallpaper missing. Keeping the existing wallpaper.'
        return
    }
    $desktop = 'HKCU:\Control Panel\Desktop'
    if (!(Test-Path $desktop)) { New-Item -Path $desktop -Force | Out-Null }
    New-ItemProperty -Path $desktop -Name WallpaperStyle -Value '10' -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $desktop -Name TileWallpaper -Value '0' -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $desktop -Name Wallpaper -Value $wallpaper -PropertyType String -Force | Out-Null
    if (-not ('Light11.WallpaperNative' -as [type])) {
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
namespace Light11 {
    public static class WallpaperNative {
        [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        public static extern bool SystemParametersInfo(uint action, uint parameter, string value, uint flags);
    }
}
'@
    }
    if (-not [Light11.WallpaperNative]::SystemParametersInfo(20, 0, $wallpaper, 3)) {
        Log 'Wallpaper saved in registry; Windows did not refresh it immediately.'
    } else { Log "Applied dark Windows wallpaper: $wallpaper" }
}
# ---- Bloatware removal ----
# Matched with -like. Deliberately kept: Microsoft Store, WinGet, app runtimes
# (VCLibs, UI.Xaml, .NET, WindowsAppRuntime), WebView2, Windows Security, Xbox sign-in
# (XboxIdentityProvider, Xbox.TCUI, Gaming Services), Photos, Notepad, Paint, Calculator,
# Snipping Tool, Terminal, Camera, Media Player, Clock, Sticky Notes and Sound Recorder.
$bloatPackages = @(
    # Family and remote assistance
    'MicrosoftCorporationII.MicrosoftFamily','*FamilySafety*','MicrosoftCorporationII.QuickAssist',
    # Microsoft promotional and rarely used apps
    'Clipchamp.Clipchamp','Microsoft.549981C3F5F10','Microsoft.Bing*',
    'Microsoft.Copilot','Microsoft.MicrosoftCopilot','Microsoft.Windows.Ai.Copilot.Provider','MicrosoftWindows.Client.CoPilot',
    'Microsoft.GetHelp','Microsoft.Getstarted','Microsoft.MicrosoftOfficeHub','Microsoft.Office.OneNote',
    'Microsoft.OutlookForWindows','microsoft.windowscommunicationsapps','Microsoft.MicrosoftSolitaireCollection',
    'Microsoft.MixedReality.Portal','Microsoft.Microsoft3DViewer','Microsoft.Print3D','Microsoft.3DBuilder',
    'Microsoft.People','Microsoft.WindowsMaps','Microsoft.Todos','Microsoft.PowerAutomateDesktop',
    'Microsoft.WindowsFeedbackHub','Microsoft.YourPhone','MicrosoftWindows.CrossDevice','Microsoft.*DevHome*',
    'Microsoft.SkypeApp','Microsoft.MicrosoftJournal','Microsoft.Whiteboard','Microsoft.MicrosoftPCManager',
    'Microsoft.Wallet','Microsoft.ZuneVideo','MSTeams','MicrosoftTeams','MicrosoftWindows.Client.WebExperience',
    # Xbox UI apps (sign-in and Gaming Services are kept)
    'Microsoft.XboxApp','Microsoft.GamingApp','Microsoft.XboxGameOverlay','Microsoft.XboxGamingOverlay',
    # Third-party promotional apps
    'SpotifyAB.SpotifyMusic','Disney.*','4DF9E0F8.Netflix','Facebook.*','BytedancePte.Ltd.TikTok',
    'AmazonVideo.PrimeVideo','5319275A.WhatsAppDesktop','Microsoft.LinkedIn','king.com.*','*CandyCrush*',
    'Duolingo*','AdobeSystemsIncorporated.AdobePhotoshopExpress'
)
function Test-BloatName([string]$Name) {
    foreach ($pattern in $bloatPackages) { if ($Name -like $pattern) { return $true } }
    return $false
}
function Block-AppReinstall([string]$FamilyName) {
    # Marks the package family as deprovisioned so Windows does not install it again for new users or after updates.
    try {
        $key = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned\$FamilyName"
        if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
    } catch { Log "Could not block reinstall of ${FamilyName}: $($_.Exception.Message)" }
}
function Remove-Bloat([switch]$MachineOnly,[switch]$Strict) {
    $removed = 0
    $failed = @()
    foreach ($package in @(Get-AppxPackage -AllUsers | Where-Object { Test-BloatName $_.Name })) {
        Block-AppReinstall $package.PackageFamilyName
        for ($attempt = 1; $attempt -le 2; $attempt++) {
            try {
                Remove-AppxPackage -Package $package.PackageFullName -AllUsers -ErrorAction Stop
                $removed++
                break
            } catch {
                if ($attempt -eq 1 -and $package.InstallLocation) {
                    # Forced retry: end any process running from the package folder, then try again.
                    Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like "$($package.InstallLocation)\*" } | Stop-Process -Force -ErrorAction SilentlyContinue
                } else {
                    $failed += $package.Name
                    Log "Could not remove $($package.PackageFullName): $($_.Exception.Message)"
                }
            }
        }
    }
    foreach ($provisioned in @(Get-AppxProvisionedPackage -Online | Where-Object { Test-BloatName $_.DisplayName })) {
        Block-AppReinstall ($provisioned.PackageName -replace '^(.+?)_.*?_.*?_.*?_(.+)$','$1_$2')
        try { Remove-AppxProvisionedPackage -Online -PackageName $provisioned.PackageName -ErrorAction Stop | Out-Null; $removed++ }
        catch { $failed += $provisioned.DisplayName; Log "Could not deprovision $($provisioned.DisplayName): $($_.Exception.Message)" }
    }
    # Stop Windows from putting Outlook, Dev Home and Teams chat back.
    foreach ($name in 'OutlookUpdate','DevHomeUpdate') {
        Remove-Item -LiteralPath "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\$name" -Recurse -Force -ErrorAction SilentlyContinue
    }
    Dword 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Communications' 'ConfigureChatAutoInstall' 0
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0
    # Without the Game Bar app, these stop the "ms-gamebar" pop-up when pressing Win+G or a controller button.
    if (!$MachineOnly) {
        Dword 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
    }
    Log "Bloatware removal finished: $removed removed; not removed: $(if ($failed) { ($failed | Select-Object -Unique) -join ', ' } else { 'none' })"
    if ($Strict -and $failed.Count) { throw 'Some targeted packages could not be removed. See the log.' }
}

# ---- OneDrive removal ----
function Remove-OneDrive([switch]$MachineOnly) {
    Get-Process -Name OneDrive,OneDriveSetup -ErrorAction SilentlyContinue | Stop-Process -Force
    $patterns = @(
        (Join-Path $env:SystemRoot 'SysWOW64\OneDriveSetup.exe'),
        (Join-Path $env:SystemRoot 'System32\OneDriveSetup.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft OneDrive\*\OneDriveSetup.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft OneDrive\*\OneDriveSetup.exe')
    )
    if (!$MachineOnly) { $patterns += (Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\*\OneDriveSetup.exe') }
    $setups = @($patterns | ForEach-Object { Get-ChildItem -Path $_ -ErrorAction SilentlyContinue })
    if (-not $setups) { Log 'OneDrive uninstaller not found; nothing to remove.' }
    foreach ($setup in $setups) {
        $switches = @('/uninstall')
        if ($setup.FullName -like "$env:ProgramFiles*") { $switches += '/allusers' }
        Log "Running $($setup.FullName) $($switches -join ' ')"
        Start-Process -FilePath $setup.FullName -ArgumentList $switches -Wait | Out-Null
    }
    if (!$MachineOnly) {
        Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'OneDriveSetup','OneDrive' -ErrorAction SilentlyContinue
    }
}

# ---- Apps installed from the internet: Firefox and Seelen UI ----
# Official releases only. If the PC is offline at first sign-in, a logon task
# retries (at most 5 online attempts) until everything is installed.
$appTaskPath = '\Light11\'
$appTaskName = 'Install-Apps'
$appAttempts = Join-Path $logDir 'apps.attempts'
$appDownloads = Join-Path $logDir 'downloads'
function Test-Installed([string]$File,[string]$DisplayName) {
    if (Test-Path -LiteralPath (Join-Path $env:ProgramFiles $File)) { return $true }
    foreach ($key in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*') {
        if (Get-ItemProperty -Path $key -ErrorAction SilentlyContinue | Where-Object DisplayName -like "$DisplayName*") { return $true }
    }
    return $false
}
function Test-GitHubReachable {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri 'https://github.com' -Method Head -UseBasicParsing -TimeoutSec 10 | Out-Null
        return $true
    } catch { return $false }
}
function Get-LatestTag([string]$Repo) {
    # Follow the /releases/latest redirect; the REST API allows only 60 anonymous requests/hour per IP.
    $base = (Invoke-WebRequest -Uri "https://github.com/$Repo/releases/latest" -UseBasicParsing -TimeoutSec 30).BaseResponse
    $url = if ($base.ResponseUri) { $base.ResponseUri.AbsoluteUri } else { $base.RequestMessage.RequestUri.AbsoluteUri }
    if ($url -notmatch '/releases/tag/([^/?#]+)$') { throw "Could not determine the latest release of $Repo." }
    return $Matches[1]
}
function Save-Download([string]$Url,[string]$Path) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    New-Item -Path (Split-Path -Parent $Path) -ItemType Directory -Force | Out-Null
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing -TimeoutSec 600
            $stream = [IO.File]::OpenRead($Path)
            try { $isExe = ($stream.ReadByte() -eq 0x4D) -and ($stream.ReadByte() -eq 0x5A); $size = $stream.Length } finally { $stream.Dispose() }
            if (-not $isExe -or $size -lt 500KB) { throw 'Downloaded file is not a valid installer.' }
            return
        } catch {
            Log "Download attempt $attempt failed for ${Url}: $($_.Exception.Message)"
            Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
            if ($attempt -lt 3) { Start-Sleep -Seconds (5 * $attempt) }
        }
    }
    throw "Could not download $Url"
}
function Install-Firefox {
    $os = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'win64-aarch64' } else { 'win64' }
    $file = Join-Path $appDownloads 'FirefoxSetup.exe'
    Save-Download "https://download.mozilla.org/?product=firefox-latest-ssl&os=$os&lang=en-US" $file
    $exit = (Start-Process -FilePath $file -ArgumentList '-ms' -Wait -PassThru).ExitCode
    if ($exit -ne 0) { throw "Firefox installer exit code $exit." }
}
function Set-FirefoxDefaults {
    if (-not (Test-Installed 'Mozilla Firefox\firefox.exe' 'Mozilla Firefox')) { throw 'Firefox is not installed.' }
    $regPath = 'HKLM:\SOFTWARE\RegisteredApplications'
    $reg = Get-Item -LiteralPath $regPath
    $app = $reg.GetValueNames() | Where-Object { $_ -like 'Firefox*' } | Select-Object -First 1
    if (!$app) { throw 'Firefox registered application was not found. Set default browser manually.' }
    $cap = 'HKLM:\' + $reg.GetValue($app)
    # Preserve existing associations for everything except browser-related types.
    $xmlPath = Join-Path $logDir 'DefaultAssociations.xml'
    & dism.exe /Online "/Export-DefaultAppAssociations:$xmlPath" | Out-Null
    if ($LASTEXITCODE -ne 0 -or !(Test-Path $xmlPath)) { throw 'DISM could not export existing defaults.' }
    [xml]$xml = Get-Content -LiteralPath $xmlPath -Raw
    if (!$xml.DocumentElement -or $xml.DocumentElement.Name -ne 'DefaultAssociations') { throw 'Invalid existing default associations.' }
    $count = 0
    foreach ($id in @('http','https','.htm','.html')) {
        $sub = if ($id.StartsWith('.')) { 'FileAssociations' } else { 'URLAssociations' }
        $prog = (Get-Item -LiteralPath (Join-Path $cap $sub)).GetValue($id)
        if (!$prog) { throw "Firefox has no registered handler for $id" }
        $node = @($xml.DocumentElement.ChildNodes | Where-Object { $_.Name -eq 'Association' -and $_.GetAttribute('Identifier') -eq $id }) | Select-Object -First 1
        if (!$node) { $node=$xml.CreateElement('Association'); [void]$xml.DocumentElement.AppendChild($node) }
        $node.SetAttribute('Identifier',$id)
        $node.SetAttribute('ProgId',[string]$prog)
        $node.SetAttribute('ApplicationName','Firefox')
        $count++
    }
    $xml.Save($xmlPath)
    & dism.exe /Online "/Import-DefaultAppAssociations:$xmlPath" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'DISM import failed. Set Firefox manually under Settings > Apps > Default apps.' }
    Log "Imported $count Firefox associations for first logon. Verify in Settings."
}
function Install-SeelenUI {
    $tag = Get-LatestTag 'eythaann/Seelen-UI'
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
    $name = 'Seelen.UI_{0}_{1}-setup.exe' -f ($tag -replace '^v',''), $arch
    $file = Join-Path $appDownloads $name
    Save-Download "https://github.com/eythaann/Seelen-UI/releases/download/$tag/$name" $file
    # NSIS machine-wide install into Program Files\Seelen\Seelen UI. Relies on the WebView2 runtime that ships with Windows 11.
    $exit = (Start-Process -FilePath $file -ArgumentList '/S' -Wait -PassThru).ExitCode
    if ($exit -ne 0) { throw "Seelen UI installer exit code $exit." }
    # Start it without admin rights (via Explorer) so it behaves like a normal desktop app.
    $exe = Join-Path $env:ProgramFiles 'Seelen\Seelen UI\seelen-ui.exe'
    if (Test-Path -LiteralPath $exe) { Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList "`"$exe`"" }
}
$apps = @(
    @{ Name = 'Firefox';   Installed = { Test-Installed 'Mozilla Firefox\firefox.exe' 'Mozilla Firefox' }; Install = { Install-Firefox; Set-FirefoxDefaults } },
    @{ Name = 'Seelen UI'; Installed = { Test-Installed 'Seelen\Seelen UI\seelen-ui.exe' 'Seelen UI' };     Install = { Install-SeelenUI } }
)
function Get-MissingApps {
    @($apps | Where-Object { -not (& $_.Installed) } | ForEach-Object { $_.Name })
}
function Unregister-AppsRetry {
    if (Get-ScheduledTask -TaskPath $appTaskPath -TaskName $appTaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskPath $appTaskPath -TaskName $appTaskName -Confirm:$false
    }
}
function Register-AppsRetry {
    if (Get-ScheduledTask -TaskPath $appTaskPath -TaskName $appTaskName -ErrorAction SilentlyContinue) { return }
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = '-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Mode Apps' -f (Join-Path $root 'Apply-Lite.ps1')
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $trigger.Delay = 'PT1M'
    $task = @{
        TaskPath  = $appTaskPath
        TaskName  = $appTaskName
        Action    = New-ScheduledTaskAction -Execute $powershell -Argument $arguments
        Trigger   = $trigger
        Principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
        Settings  = New-ScheduledTaskSettingsSet -RunOnlyIfNetworkAvailable -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    }
    # The custom task folder may not exist on a stock Windows installation.
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    try { [void]$scheduler.GetFolder($appTaskPath.TrimEnd('\')) }
    catch { [void]$scheduler.GetFolder('\').CreateFolder('Light11', $null) }
    Register-ScheduledTask @task -Force | Out-Null
    Log 'Registered a logon task to retry the app installs.'
}
function Install-Apps {
    $missing = @(Get-MissingApps)
    if (-not $missing) { Unregister-AppsRetry; return }
    if (-not (Test-GitHubReachable)) {
        Log "No internet access; will retry at next sign-in: $($missing -join ', ')"
        Register-AppsRetry
        return
    }
    $attempts = 1 + [int]$(if (Test-Path -LiteralPath $appAttempts) { Get-Content -LiteralPath $appAttempts -Raw })
    Set-Content -LiteralPath $appAttempts -Value $attempts
    foreach ($app in $apps) {
        if ($missing -contains $app.Name) { Try-Step "Install $($app.Name)" $app.Install }
    }
    Remove-Item -LiteralPath $appDownloads -Recurse -Force -ErrorAction SilentlyContinue
    $missing = @(Get-MissingApps)
    if (-not $missing) { Unregister-AppsRetry }
    elseif ($attempts -ge 5) { Log "WARNING: Giving up after $attempts attempts. Not installed: $($missing -join ', ')"; Unregister-AppsRetry }
    else { Log "WARNING: Not installed yet ($($missing -join ', ')); attempt $attempts of 5."; Register-AppsRetry }
}

# ---- Reremove: removal only, manually or after a Windows update ----
function Get-ReremoveBuild {
    $version = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    return ('{0}.{1}' -f $version.CurrentBuildNumber,$version.UBR)
}
function Get-ReremoveUpdateTime {
    $event = Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-WindowsUpdateClient';Id=19} -MaxEvents 1 -ErrorAction SilentlyContinue
    if ($event -and $event.TimeCreated) { return $event.TimeCreated.ToUniversalTime().Ticks }
    return [long]0
}
function Save-ReremoveState([string]$Build,[long]$UpdateTime) {
    New-Item -Path $reremoveState -Force | Out-Null
    New-ItemProperty -Path $reremoveState -Name Build -Value $Build -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $reremoveState -Name UpdateTime -Value $UpdateTime -PropertyType QWord -Force | Out-Null
}

# Official Win11Debloat release 2026.10.30, fixed Git commit (not a mutable bootstrap).
# Download only during an administrator-initiated run; scheduled SYSTEM runs use local code.
$debloatCommit = '5d88bfe9ef2be5a8a643166a6400eb78a30c46ec'
function Invoke-EdgeCopilotRemoval([switch]$Automatic) {
    $cache = Join-Path $reremoveDir ('Win11Debloat-' + $debloatCommit)
    $entry = Join-Path $cache 'Win11Debloat.ps1'
    Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    if (!$Automatic) {
        Dword 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ShowCopilotButton' 0
    }
    if (!(Test-Path -LiteralPath $entry -PathType Leaf)) {
        if ($Automatic) { throw 'Win11Debloat is not cached. Run Reremove manually with internet access to initialize it.' }
        if (Test-Path -LiteralPath $cache) { throw 'Incomplete Win11Debloat cache. Ask an administrator to inspect the installation folder before retrying.' }
        $stage = Join-Path $reremoveDir ('download-' + [Guid]::NewGuid().ToString('N'))
        New-Item -Path $stage -ItemType Directory | Out-Null
        try {
            $zip = Join-Path $stage 'Win11Debloat.zip'
            $url = "https://github.com/Raphire/Win11Debloat/archive/$debloatCommit.zip"
            Log "Downloading Win11Debloat release 2026.10.30: $url"
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 120
            Expand-Archive -LiteralPath $zip -DestinationPath $stage -ErrorAction Stop
            $source = Join-Path $stage ('Win11Debloat-' + $debloatCommit)
            if (!(Test-Path -LiteralPath (Join-Path $source 'Win11Debloat.ps1') -PathType Leaf)) { throw 'Invalid Win11Debloat archive.' }
            # Reject reparse points before installing the versioned cache.
            if (@(Get-ChildItem -LiteralPath $source -Recurse -Force | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count) { throw 'Unexpected reparse point in Win11Debloat archive.' }
            Move-Item -LiteralPath $source -Destination $cache
        } finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
    if ((Get-Item -LiteralPath $cache).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Invalid Win11Debloat cache directory.' }
    if (@(Get-ChildItem -LiteralPath $cache -Recurse -Force | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count) { throw 'Unexpected reparse point in Win11Debloat cache.' }
    # Run separately so an upstream exit does not terminate Light11 and its logging.
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $params = @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$entry,'-ForceRemoveEdge','-DisableCopilot','-Silent','-SkipExplorerRestart','-LogPath',$reremoveDir)
    if (!$Automatic) { $params += '-CreateRestorePoint' }
    Log 'Win11Debloat: target Edge browser and Copilot only; keep Edge WebView2, Core and Update components.'
    Push-Location -LiteralPath $cache
    try {
        & $exe @params
        if ($LASTEXITCODE -ne 0) { throw "Win11Debloat exited with code $LASTEXITCODE." }
    } finally { Pop-Location }
    $edgePaths = @()
    foreach ($base in @($env:ProgramFiles,${env:ProgramFiles(x86)})) {
        if ($base) { $edgePaths += (Join-Path $base 'Microsoft\Edge\Application\msedge.exe') }
    }
    $remaining = @($edgePaths | Where-Object { Test-Path -LiteralPath $_ })
    if ($remaining.Count) { throw "Edge browser executable remains: $($remaining -join ', '). Restart and retry Reremove." }
    $copilot = @(Get-AppxPackage -AllUsers | Where-Object { $_.Name -in @('Microsoft.Copilot','Microsoft.MicrosoftCopilot') })
    if ($copilot.Count) { throw 'Copilot app package remains; restart and retry Reremove.' }
    Log 'Edge browser executable and standalone Copilot AppX package were not detected. WebView2 is intentionally retained.'
}

function Install-Reremove {
    # Stop any old automatic pass before replacing its script and icon.
    Stop-ScheduledTask -TaskName 'Light11-Reremove' -ErrorAction SilentlyContinue
    # Keep the task executable under Program Files, not on a USB or user-writable desktop.
    New-Item -Path $reremoveDir -ItemType Directory -Force | Out-Null
    if ((Get-Item -LiteralPath $reremoveDir).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Reremove installation folder must not be a junction or symbolic link.'
    }
    # Explicitly restrict the privileged task's code and logs to administrator/SYSTEM writes.
    $dirAcl = Get-Acl -LiteralPath $reremoveDir
    $dirAcl.SetSecurityDescriptorSddlForm('D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)',[Security.AccessControl.AccessControlSections]::Access)
    Set-Acl -LiteralPath $reremoveDir -AclObject $dirAcl
    $installed = Join-Path $reremoveDir 'Apply-Lite.ps1'
    if (Test-Path -LiteralPath $installed) {
        if ((Get-Item -LiteralPath $installed).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Reremove script must not be a symbolic link.'
        }
    }
    if ($PSCommandPath -ne $installed) { Copy-Item -LiteralPath $PSCommandPath -Destination $installed -Force }
    $fileAcl = Get-Acl -LiteralPath $installed
    $fileAcl.SetSecurityDescriptorSddlForm('D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;0x1200a9;;;BU)',[Security.AccessControl.AccessControlSections]::Access)
    Set-Acl -LiteralPath $installed -AclObject $fileAcl
    $iconName = 'Reremove.ico'
    $icon = Join-Path $reremoveDir $iconName
    $sourceIcon = Join-Path $root $iconName
    if (Test-Path -LiteralPath $icon) {
        if ((Get-Item -LiteralPath $icon).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reremove icon must not be a symbolic link.' }
    }
    if ($sourceIcon -ne $icon) { Copy-Item -LiteralPath $sourceIcon -Destination $icon -Force }
    $iconAcl = Get-Acl -LiteralPath $icon
    $iconAcl.SetSecurityDescriptorSddlForm('D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;0x1200a9;;;BU)',[Security.AccessControl.AccessControlSections]::Access)
    Set-Acl -LiteralPath $icon -AclObject $iconAcl
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $manualArgs = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "{0}" -Mode Reremove' -f $installed
    $publicDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path $publicDesktop 'Reremove.lnk'))
    $link.TargetPath = $exe
    $link.Arguments = $manualArgs
    $link.WorkingDirectory = $reremoveDir
    $link.IconLocation = "$icon,0"
    $link.Description = 'Light11: remove restored bloatware, OneDrive, Edge and Copilot (administrator approval required)'
    $link.Save()
    Log 'Created Reremove desktop shortcut for all users.'

    # The boot trigger catches updates whose event-trigger delay was interrupted by a reboot.
    # A build/revision change also catches upgrades that reset the Windows Update event log.
    if (!(Test-Path -LiteralPath $reremoveState)) {
        Save-ReremoveState (Get-ReremoveBuild) (Get-ReremoveUpdateTime)
    }
    $taskArgs = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -Mode ReremoveAuto' -f $installed
    $commandXml = [Security.SecurityElement]::Escape($exe)
    $argsXml = [Security.SecurityElement]::Escape($taskArgs)
    $xml = @"
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Light11 removal-only cleanup after successful Windows updates, with a reboot catch-up check.</Description></RegistrationInfo>
  <Triggers>
    <EventTrigger>
      <Enabled>true</Enabled>
      <Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name='Microsoft-Windows-WindowsUpdateClient'] and EventID=19]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription>
      <Delay>PT10M</Delay>
    </EventTrigger>
    <BootTrigger><Enabled>true</Enabled><Delay>PT10M</Delay></BootTrigger>
  </Triggers>
  <Principals>
    <Principal id="System"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <ExecutionTimeLimit>PT1H</ExecutionTimeLimit>
    <RestartOnFailure><Interval>PT15M</Interval><Count>2</Count></RestartOnFailure>
  </Settings>
  <Actions Context="System"><Exec><Command>$commandXml</Command><Arguments>$argsXml</Arguments></Exec></Actions>
</Task>
"@
    Register-ScheduledTask -TaskName 'Light11-Reremove' -Xml $xml -Force | Out-Null
    Log 'Registered Task Scheduler task Light11-Reremove (update success + startup catch-up).'
}
function Invoke-Reremove([switch]$Automatic) {
    $build = Get-ReremoveBuild
    $updateTime = Get-ReremoveUpdateTime
    if ($Automatic) {
        $previous = Get-ItemProperty -LiteralPath $reremoveState -ErrorAction SilentlyContinue
        if ($previous -and $previous.Build -eq $build -and [long]$previous.UpdateTime -ge $updateTime) {
            Log 'No new Windows update detected; skipping cleanup.'
            return
        }
        foreach ($pending in @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired',
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
        )) {
            if (Test-Path -LiteralPath $pending) {
                Log 'Windows servicing needs a reboot; cleanup deferred until the next startup check.'
                return
            }
        }
    }
    # Serialize desktop and scheduled cleanup using an administrator-writable lock file.
    $lock = $null
    try {
        $lock = [IO.File]::Open((Join-Path $logDir 'reremove.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        Log 'Reremove: running removal-only cleanup including Edge and Copilot.'
        $failed = $false
        try {
            Remove-OneDrive -MachineOnly:$Automatic
            Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' 'DisableFileSyncNGSC' 1
        } catch { Log "WARNING: OneDrive cleanup: $($_.Exception.Message)"; $failed = $true }
        try { Remove-Bloat -MachineOnly:$Automatic -Strict }
        catch { Log "WARNING: Bloatware cleanup: $($_.Exception.Message)"; $failed = $true }
        try { Invoke-EdgeCopilotRemoval -Automatic:$Automatic }
        catch { Log "WARNING: Edge/Copilot cleanup: $($_.Exception.Message)"; $failed = $true }
        if ($failed) { throw 'Cleanup completed with warnings. See the log.' }
        Save-ReremoveState $build $updateTime
        Log 'Reremove finished.'
    } finally {
        if ($lock) { $lock.Dispose() }
    }
}

function User-Settings {
    # Run as the actual first user; HKCU is deliberately not modified in specialize.
    Try-Step 'Apply per-user privacy defaults' { Set-UserPrivacy }
    Try-Step 'Apply dark Windows theme and wallpaper' { Set-DarkAppearance }
    Try-Step 'Turn off optional online speech privacy consent' { Dword 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted' 0 }
    Set-LiteServices
    Try-Step 'Disable optional feedback and maps scheduled tasks' { Disable-OptionalTasks }
    Try-Step 'Switch off early update preference again after OOBE' {
        Dword 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'IsContinuousInnovationOptedIn' 0
    }
    Try-Step 'Turn off tailored suggestions and preinstalled app offers' {
        $cdm='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        foreach ($name in @('SilentInstalledAppsEnabled','PreInstalledAppsEnabled','OemPreInstalledAppsEnabled','SystemPaneSuggestionsEnabled','SubscribedContent-310093Enabled','SubscribedContent-338388Enabled','SubscribedContent-338389Enabled','SubscribedContent-353698Enabled')) {
            Dword $cdm $name 0
        }
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0
    }
    Try-Step 'Suppress post-setup account and promotional reminders where supported' {
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
        Dword 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsSpotlightWindowsWelcomeExperience' 1
        Dword 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' 'DisableThirdPartySuggestions' 1
    }
    Try-Step 'Hide Widgets, Copilot, and disable transparency' {
        $explorer='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        Dword $explorer 'TaskbarDa' 0
        Dword $explorer 'ShowCopilotButton' 0
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0
    }
    Try-Step 'Use compact Start menu and turn off recommendations' {
        $advanced='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        $start='HKCU:\Software\Microsoft\Windows\CurrentVersion\Start'
        foreach ($name in @('Start_IrisRecommendations','Start_TrackDocs','Start_TrackProgs','Start_RecommendRecentFiles','Start_AccountNotifications')) { Dword $advanced $name 0 }
        Dword $advanced 'Start_Layout' 1
        Dword $start 'StartMenuSize' 1
        Dword $start 'ShowRecentList' 0
        Dword $start 'ShowRecentSection' 0
        Dword $start 'ShowAllPinsList' 1
        # Keep pinned apps available. Older builds ignore the native
        # StartMenuSize preference; no shell patches or preview features forced.
        Dword 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'HideRecommendedSection' 1
    }
    Try-Step 'Make Start search local: disable Bing, cloud and dynamic highlights' {
        Dword 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
        $search='HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'
        foreach ($name in @('IsDynamicSearchBoxEnabled','IsMSACloudSearchEnabled','IsAADCloudSearchEnabled','IsDeviceSearchHistoryEnabled')) { Dword $search $name 0 }
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'CortanaConsent' 0
        # Keep the Windows Search service, indexer, SearchHost and StartMenuExperienceHost.
    }
    Try-Step 'Disable game recording; keep Game Mode' {
        Dword 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
        Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
        Dword 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
    }
}
try {
    Log 'Starting customization.'
    if (!$admin) { throw 'Administrator rights required. Right-click Apply-Lite.cmd and choose Run as administrator.' }
    if ($Mode -eq 'ReremoveSetup') { Install-Reremove; exit 0 }
    if ($Mode -eq 'ReremoveRebuild') {
        $os = Get-CimInstance Win32_OperatingSystem
        if ($os.ProductType -ne 1 -or [int]$os.BuildNumber -lt 22000) { throw 'Windows 11 client required.' }
        Write-Host 'Light11 Reremove rebuild: no reinstall, no theme changes, no installer apps.'
        Write-Host 'This replaces the existing desktop shortcut and scheduled task and runs removal now.'
        Write-Host 'This removes selected apps, OneDrive, Edge browser and Copilot. Back up OneDrive files and browser data first.'
        Write-Host 'Make sure another browser is installed. Force-removing Edge is not recommended by Win11Debloat and may affect Windows features.'
        Write-Host 'The official pinned Win11Debloat release is downloaded once and reused locally after updates.'
        if ((Read-Host 'Type REBUILD to approve') -cne 'REBUILD') { Write-Host 'Cancelled.'; exit 0 }
        Stop-ScheduledTask -TaskName 'Light11-Reremove' -ErrorAction SilentlyContinue
        Install-Reremove
        $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        & $exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $reremoveDir 'Apply-Lite.ps1') -Mode Reremove
        exit $LASTEXITCODE
    }
    if ($Mode -in @('Reremove','ReremoveAuto')) {
        if ($root -ne $reremoveDir) { throw 'Use Rebuild-Reremove.cmd or the installed Reremove desktop shortcut.' }
        $result = 0
        try { Invoke-Reremove -Automatic:($Mode -eq 'ReremoveAuto') }
        catch { Log "ERROR: $($_.Exception.Message)"; $result = 1 }
        if ($Mode -eq 'Reremove') { Write-Host "Log: $log"; [void](Read-Host 'Press Enter to close') }
        exit $result
    }
    if ($Mode -eq 'Prepare') { Prepare-Setup; Log 'Setup preparation finished.'; exit 0 }
    if ($Mode -eq 'Apps') { Install-Apps; exit 0 }
    if ($Mode -eq 'Privacy') {
        Try-Step 'Reapply device privacy defaults' { Set-PrivacyDefaults }
        Try-Step 'Disable optional Recall feature' { Disable-RecallFeature }
        Log 'Privacy-only phase complete. Check warnings and restart if needed.'
        exit 0
    }
    if ($Mode -in @('User','Both')) {
        $custom = Test-Path -LiteralPath (Join-Path $root 'custom-install.marker')
        Try-Step 'Clear custom setup account credential from cached answer files' { Clear-CustomSetupPassword }
        if ($custom) { Try-Step 'Show Light11 network onboarding' { & (Join-Path $root 'Light11-Welcome.ps1') } }
    }
    if ($Mode -in @('Machine','Both')) { Machine-Settings; Set-Content -LiteralPath (Join-Path $logDir 'machine.done') -Value 'Machine phase finished.' }
    if ($Mode -in @('User','Both')) {
        User-Settings
        Try-Step 'Remove OneDrive' { Remove-OneDrive }
        Try-Step 'Remove bloatware and the Family app' { Remove-Bloat }
        Install-Apps
        Try-Step 'Install Reremove and remove Edge browser and Copilot' {
            Install-Reremove
            $initialLock = $null
            try {
                $initialLock = [IO.File]::Open((Join-Path $reremoveDir 'reremove.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
                Invoke-EdgeCopilotRemoval
            } finally { if ($initialLock) { $initialLock.Dispose() } }
        }
    }
    Log 'Customization finished. Review warnings above.'
} catch { Log "ERROR: $($_.Exception.Message)"; exit 1 }
exit 0
