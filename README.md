# PopGun Godot SDK

Official Godot 4.5+ GDExtension SDK and interactive Space Arena demo for the **PopGun Multiplayer Engine**.

## Install

### Graphical Installers (Recommended)
Download from the [latest release](https://github.com/Open-Makers/popgun-godot-sdk/releases/latest):
- **macOS (Apple Silicon & Intel):** `popgun-godot-sdk-v*-macos.dmg`
- **Windows (x64):** `popgun-godot-sdk-v*-windows-setup.exe`
- **Linux (x64):** `popgun-godot-sdk-v*-linux-x86_64.run`

### Terminal One-Liner (macOS / Linux)
Run inside your Godot project directory (the folder containing `project.godot`):
```bash
curl -fsSL https://github.com/Open-Makers/popgun-godot-sdk/releases/latest/download/install-godot-sdk.sh | bash
```

### PowerShell One-Liner (Windows)
```powershell
irm https://github.com/Open-Makers/popgun-godot-sdk/releases/latest/download/install-godot-sdk.ps1 | iex
```

## Quick Start
1. Open your Godot 4.5+ project (or click **Project → Reload Current Project** if Godot was already open).
2. Open `res://addons/popgun/demo/demo.tscn` and press **F6**.
3. Enter your server `IP:Port`, configure bots, display, and audio, then click **Connect**.

## Verification
Every release includes `SHA256SUMS.txt` and SLSA Build Provenance attestations signed by GitHub Actions:
```bash
gh attestation verify popgun-godot-sdk-v*.zip --repo Open-Makers/muliplayer-fps-engine
```
