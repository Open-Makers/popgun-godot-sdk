# PopGun Godot SDK

Official **Godot 4.5+** GDExtension SDK and client-side Rust crates for the **PopGun Multiplayer Engine** (protocol core `v2`, UDP default port `7777`).

Looking for Unity? See [`Open-Makers/popgun-unity-sdk`](https://github.com/Open-Makers/popgun-unity-sdk).

## Standalone Demo Games

Demo games live in their own repositories and consume this SDK:
- [`Open-Makers/popgun-space-arena-godot`](https://github.com/Open-Makers/popgun-space-arena-godot) — PopGun Space Arena (Godot)
- [`Open-Makers/popgun-galleon-blacktide`](https://github.com/Open-Makers/popgun-galleon-blacktide) — Galleon Blacktide (FPS)
- [`Open-Makers/popgun-new-nassau`](https://github.com/Open-Makers/popgun-new-nassau) — New Nassau (Survival)

## Start Here: Build Your First Multiplayer Game in 10 Minutes

Follow the illustrated tutorial: [`godot/addons/popgun/docs/getting-started.md`](godot/addons/popgun/docs/getting-started.md).

Connect to the hosted server shown in your PopGun Server Panel (`<YOUR_SERVER_HOST>:<PORT>`). The SDK does not run or bundle a game server.

## What Is in This Repository

This repository publishes 100% of the client-side source code with zero obfuscation so every SDK binary is inspectable and buildable from source:
- `crates/sdk-godot/` — Godot 4.5+ GDExtension (`gdext`) bindings exposing `PopgunClient`.
- `crates/{config,protocol,net,sim,spatial}/` — deterministic client-side simulation kernel, protocol codec, UDP transport, and spatial index.
- `crates/rules-{space,fps,moba,survival,test}/` — deterministic shared genre rulesets.
- `godot/addons/popgun/` — Godot plugin, `popgun.gdextension`, docs, and agent contract (`capabilities.json`).
- `examples/godot/` — focused GDScript integration examples.
- `scripts/build-godot-sdk.sh` — one-command native GDExtension build script.

## Prebuilt SDK Installation

### Graphical Installers (Recommended)
Download from the [latest release](https://github.com/Open-Makers/popgun-godot-sdk/releases/latest) (current release: `v0.28.3`):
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
brew tap open-makers/popgun-games && brew trust open-makers/popgun-games
brew install --cask open-makers/popgun-games/popgun-arena open-makers/popgun-games/galleon-blacktide open-makers/popgun-games/new-nassau
```

## Build from Source

### Prerequisites
- Rust stable toolchain (see `rust-toolchain.toml`)
- Godot 4.5+

### 1. Run Deterministic Rust Tests
```bash
cargo test --workspace --locked
```

### 2. Build the Native GDExtension
```bash
./scripts/build-godot-sdk.sh --release
```

This compiles `sdk-godot` into `godot/addons/popgun/bin/`. Copy `godot/addons/popgun/` into your Godot 4.5+ project's `addons/popgun/` directory.

## Code Examples (`examples/godot/`)

- [`examples/godot/01_minimal_client.gd`](examples/godot/01_minimal_client.gd) — Connect, poll `get_entities()`, render custom 3D meshes.
- [`examples/godot/02_analog_input_and_fire.gd`](examples/godot/02_analog_input_and_fire.gd) — Analog movement, aim override, and firing.
- [`examples/godot/03_telemetry_overlay.gd`](examples/godot/03_telemetry_overlay.gd) — Live netcode HUD (`get_net_stats()`) + local bot stress test.
- [`examples/godot/04_matchmaker_connect.gd`](examples/godot/04_matchmaker_connect.gd) — Regional server allocation via `POST /matchmake` -> `connect_to()`.

## Verification

Every release includes `SHA256SUMS.txt`:
```bash
sha256sum --ignore-missing -c SHA256SUMS.txt
shasum -a 256 --ignore-missing -c SHA256SUMS.txt
```

## License

All source code in this repository is licensed under the **MIT License** (see [`LICENSE`](LICENSE)). Any bundled third-party demo assets follow their adjacent `CREDITS.txt` licenses.
