# PopGun Godot SDK

Official **Godot 4.5+** GDExtension SDK, client-side Rust crates, and full standalone test-game source code for the **PopGun Multiplayer Engine** (protocol core `v2`, UDP default port `7777`).

Looking for Unity? See [`Open-Makers/popgun-unity-sdk`](https://github.com/Open-Makers/popgun-unity-sdk).

## What Is in This Repository

This repository publishes 100% of the client-side source code with zero obfuscation so every SDK binary and demo game is inspectable and buildable from source:
- `crates/sdk-godot/` — Godot 4.5+ GDExtension (`gdext`) bindings exposing `PopgunClient`.
- `crates/{config,protocol,net,sim,spatial}/` — deterministic client-side simulation kernel, protocol codec, UDP transport, and spatial index.
- `crates/rules-{space,fps,moba,survival,test}/` — deterministic shared genre rulesets.
- `godot/addons/popgun/` — Godot plugin, `popgun.gdextension`, Space Arena demo, Blacktide FPS, and New Nassau Survival scenes.
- `examples/godot/` — focused GDScript integration examples.
- `build/game/` — standalone Godot 4.5+ game projects (`build/game`, `build/game/fps`, `build/game/survival`).
- `scripts/build-godot-sdk.sh` — one-command native GDExtension build and addon sync script.

## Prebuilt SDK Installation

### Graphical Installers (Recommended)
Download from the [latest release](https://github.com/Open-Makers/popgun-godot-sdk/releases/latest) (current release: `v0.21.0`):
- **macOS (Universal — Apple Silicon & Intel):** `popgun-godot-sdk-v*-macos-installer.dmg`
- **Windows (x64):** `popgun-godot-sdk-v*-windows-setup.exe`
- **Linux (x64):** `popgun-godot-sdk-v*-linux-installer.run`

### Terminal One-Liner (macOS / Linux)
Run inside your Godot project directory (the folder containing `project.godot`):
```bash
curl -fsSL https://github.com/Open-Makers/popgun-godot-sdk/releases/latest/download/install-godot-sdk.sh | bash
```

### PowerShell One-Liner (Windows)
```powershell
irm https://github.com/Open-Makers/popgun-godot-sdk/releases/latest/download/install-godot-sdk.ps1 | iex
```

### Homebrew Tap (Standalone Demo Games on macOS)
```bash
brew tap open-makers/popgun https://github.com/Open-Makers/popgun-godot-sdk
brew install --cask popgun-arena
brew install --cask galleon-blacktide
brew install --cask new-nassau
```

For the Unity Space Arena cask (`popgun-arena-unity`), tap [`Open-Makers/popgun-unity-sdk`](https://github.com/Open-Makers/popgun-unity-sdk):
```bash
brew tap open-makers/popgun-unity https://github.com/Open-Makers/popgun-unity-sdk
brew install --cask popgun-arena-unity
```

## Build from Source

### Prerequisites
- Rust stable toolchain (see `rust-toolchain.toml`)
- Godot 4.5+

### 1. Run Deterministic Rust Tests
```bash
cargo test --workspace --locked
```

### 2. Build the Native GDExtension & Sync Addons
```bash
./scripts/build-godot-sdk.sh --release
```

This compiles `sdk-godot` into `godot/addons/popgun/bin/` and syncs `addons/popgun` into all three standalone game projects:
- `build/game/` (PopGun Space Arena)
- `build/game/fps/` (Galleon Blacktide FPS)
- `build/game/survival/` (New Nassau Survival)

### 3. Open in Godot 4.5+
Open `build/game/project.godot`, `build/game/fps/project.godot`, or `build/game/survival/project.godot` in Godot 4.5+ and press **F5** to run or export directly.

## Code Examples (`examples/godot/`)

- [`examples/godot/01_minimal_client.gd`](examples/godot/01_minimal_client.gd) — Connect, poll `get_entities()`, render custom 3D meshes.
- [`examples/godot/02_analog_input_and_fire.gd`](examples/godot/02_analog_input_and_fire.gd) — Analog movement, aim override, and firing.
- [`examples/godot/03_telemetry_overlay.gd`](examples/godot/03_telemetry_overlay.gd) — Live netcode HUD (`get_net_stats()`) + local bot stress test.
- [`examples/godot/04_matchmaker_connect.gd`](examples/godot/04_matchmaker_connect.gd) — Regional server allocation via `POST /matchmake` -> `connect_to()`.

## Verification

Every release includes `SHA256SUMS.txt` covering all SDK bundles and standalone game packages:
```bash
sha256sum --ignore-missing -c SHA256SUMS.txt
shasum -a 256 --ignore-missing -c SHA256SUMS.txt
```

## License & Third-Party Assets

All source code in this repository is licensed under the **MIT License** (see [`LICENSE`](LICENSE)). Third-party audio, 3D models, and visual demo assets bundled in the demo games are governed by their respective licenses listed in the `CREDITS.txt` files alongside those assets.
