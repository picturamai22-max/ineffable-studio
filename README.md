# Ineffable Studio

Make videos with your own Claude Code: pick a style, describe your idea, and Claude builds the video on your computer.
For members of Ineffable on Skool.

## Install on a Mac

Open **Terminal** (press Cmd + Space, type `Terminal`, press Enter) and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/picturamai22-max/ineffable-studio/main/install.sh | bash
```

It installs what is missing (Claude Code, Node.js, ffmpeg), then the app, and opens it. No Mac password needed.
Run the same command again any time to update or repair.

## Install on Windows

Open **PowerShell** (press the Windows key, type `PowerShell`, press Enter) and paste:

```powershell
powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/picturamai22-max/ineffable-studio/main/install.ps1 | iex"
```

It installs what is missing (Claude Code, Git for Windows, Node.js, ffmpeg, Python), then the app, and opens it.
No administrator rights needed: everything goes in your own user folder. Run the same command again any time to update or repair. From version 0.3.0, an **Update** button appears in the app when a new version is out.
To remove the app: Settings > Apps > Ineffable Studio > Uninstall (your videos stay).

If **Smart App Control** is on (Windows 11), the installer stops before installing anything: the app is not signed yet, and Smart App Control blocks apps that are not signed.

## What you need

- macOS 12 or newer (Apple chip or Intel), or Windows 10 (1809 or newer) or Windows 11, 64-bit
- A Claude plan (Pro or Max). To connect it, press **Sign in to Claude** in the app, then **Authorize** in your browser. Nothing opens? Press **Sign in from a window** under that button.

## Your files

Your videos are saved in `Ineffable Studio/Videos`, in your user folder. Claude Code runs on your computer, with your own Claude login.
The app asks you first before Claude uses the internet, installs a tool, opens a folder outside the Studio, or starts anything paid.

## About this repository

This repository only holds the installer and the app's releases. © Ineffable.ai, all rights reserved.
