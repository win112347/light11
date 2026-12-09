# Light11

**Light11 is a free, lightweight tool for cleaning up Windows 11, removing bloatware, improving privacy, and giving your PC a fresh desktop style.**

## 🚀 Choose Your Setup Method

### Method 1: Create a Windows USB using a Mac

Use this for a fresh Windows 11 Home installation.

1. Download and unzip `Light11-v0.10.7-Mac.zip`.
2. Open Light11.app or run `Build-Native-DMG.command` to create a DMG. The app is unsigned.
3. Install [Homebrew](https://brew.sh/) and run `brew install wimlib` in Terminal. Keep 20 GB of free space on your Mac.
4. In Disk Utility, erase a 16 GB+ USB as **MS-DOS (FAT)** with **Master Boot Record**. **This deletes all USB data.**
5. Click **Create USB**, choose an [English Windows 11 x64 ISO](https://www.microsoft.com/software-download/windows11) and your USB, then follow the prompts.
6. Wait for the success message, eject the USB, and boot your PC from it.

### Method 2: Clean up an existing Windows 11 PC

1. Download and extract `Light11-v0.10.7-Windows.zip`.
2. Run `Install-Light11.cmd` as administrator.
3. Type **INSTALL** when prompted.
4. Restart your PC when finished.

No Windows reinstall or disk formatting is required.

---

## 🛠️ What Light11 Does

- **New interface:** Seelen UI taskbar and dock, plus Dark Mode.
- **New browser:** Installs Firefox if missing.
- **Privacy:** Reduces optional data collection, personalized ads, location tracking, and Recall.
- **Updates:** Requests manual Windows updates where supported. Keep security updates current.

### ❌ What it removes

- Edge browser, Copilot, OneDrive, Teams, Widgets, Cortana and other selected Windows apps.
- Xbox app and Game Bar, plus promotional apps such as Spotify, Netflix, TikTok and Candy Crush.

### 📦 What it keeps

Microsoft Store, Windows Security, WebView2, Xbox sign-in and Gaming Services, Photos, Notepad, Paint, Calculator and Snipping Tool.

---

## 🔄 Keeping it Clean (Reremove)

Reremove has a custom blue recycling icon on your desktop. Double-click it to remove restored bloatware, Edge and Copilot. Its scheduled task also checks for successful Windows updates and retries cleanup after restarting.

### Already installed Light11?

1. Extract the latest Windows ZIP.
2. Run `Rebuild-Reremove.cmd` as administrator.
3. Type **REBUILD** to replace the shortcut and scheduled task and run cleanup immediately.

**No reinstall or full patching required.**

Removal uses [Win11Debloat](https://github.com/Raphire/Win11Debloat) for Edge and Copilot. A fixed version is downloaded initially and reused locally after updates.

> Back up important files, including OneDrive and browser data, before using Light11. Internet access is required for initial downloads. Forced Edge removal can affect Windows features, so install another browser first. Removal is best effort and the latest Windows changes have not yet been runtime-tested.

## License

MIT. Windows itself is not included.
