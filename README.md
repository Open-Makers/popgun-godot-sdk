# PopGun Godot SDK

Official **Godot 4.5+** GDExtension SDK and interactive Space Arena demo for the **PopGun Multiplayer Engine** (protocol core `v1`, UDP default port `7777`).

## Install

### Graphical Installers (Recommended)
Download from the [latest release](https://github.com/Open-Makers/popgun-godot-sdk/releases/latest):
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

### Manual Install
Unzip `popgun-godot-sdk-v*.zip` into the root of your Godot project (creates `res://addons/popgun/`).

## Quick Start & Built-in Showcase Demo

1. Open your Godot 4.5+ project (or click **Project → Reload Current Project**).
2. Press **F1** in the Godot editor and search **`PopgunClient`** to browse the built-in native Class Reference (compiled into the GDExtension).
3. Open `res://addons/popgun/demo/demo.tscn` and press **F6**.
4. Enter your server `host:port` (default UDP `7777`) or use **Matchmake** (`POST /matchmake`), optionally enable up to **24 local AI bots**, and click **Connect**.
5. Press **F3** or **`~`** in-game to open the **Engine Telemetry HUD**:
   - Live **RTT (ms)** and **Payload KB/s (in/out)** sparklines
   - **Snapshot Rate** pace indicator & **Render Lerp Delta**
   - **Server Ghost** toggle (raw un-interpolated server snapshot position)
   - **Approx. AOI Ring** toggle (spatial interest-management radius visualizer)
   - One-click **Reconnect** with measured handshake latency & event log

## Code Examples (`examples/godot/`)

Ready-to-use GDScript snippets in this repository:
- [`examples/godot/01_minimal_client.gd`](examples/godot/01_minimal_client.gd) — Connect, poll `get_entities()`, render custom 3D meshes (`render_default_cubes = false`).
- [`examples/godot/02_analog_input_and_fire.gd`](examples/godot/02_analog_input_and_fire.gd) — Analog movement, aim override, and firing (`set_move_override`, `set_aim_override`, `set_fire_input`).
- [`examples/godot/03_telemetry_overlay.gd`](examples/godot/03_telemetry_overlay.gd) — Live netcode HUD (`get_net_stats()`) + local bot stress test (`configure_bots`, up to 24 bots).
- [`examples/godot/04_matchmaker_connect.gd`](examples/godot/04_matchmaker_connect.gd) — Regional server allocation via `POST /matchmake` (`HTTPRequest`) → `connect_to()`.

## Supported Rulesets

| Ruleset | Genre | Default Tick Rate | Highlights |
| --- | --- | --- | --- |
| `space` | Space MMO | 30 Hz | 6DOF flight, lag-comp lasers/projectiles, safe zones, star-system bubbles |
| `fps` | Arena-FPS | 128 Hz | Grounded 3D movement, capsule-vs-AABB collisions, hitscan headshot/torso rewind, DM/TDM |
| `moba` | MOBA | 30 Hz | Waypoint pathfinding + RVO avoidance, schema abilities, 3 lanes/towers/minions, server Fog of War |
| `test` | Reference demo | 30 Hz | Minimal 2D/3D arena used by `demo.tscn` and integration tests |

## GDScript API Reference (`PopgunClient`)

`PopgunClient` inherits from `Node`. Add it to your scene tree (or instantiate `PopgunClient.new()`). Full inline documentation is available in Godot's **F1** Class Reference.

### Exported Properties

| Property | Type | Default | Description |
| --- | --- | --- | --- |
| `server_addr` | `String` | `"127.0.0.1:7777"` | Target `host[:port]` or `ip[:port]` (IPv4). |
| `rules_name` | `String` | `"space"` | Game ruleset negotiated during handshake (`"space"`, `"fps"`, `"moba"`, `"test"`). Must match the server's `--rules`. |
| `auto_connect` | `bool` | `true` | Automatically connects in `_ready()`. |
| `render_default_cubes` | `bool` | `true` | Spawns fallback `MeshInstance3D` cubes for replicated entities. Set `false` when rendering custom meshes. |
| `input_enabled` | `bool` | `true` | Enables local keyboard/override input transmission. |

### Methods

| Method | Return | Description |
| --- | --- | --- |
| `connect_to(addr: String)` | `bool` | Resolves IPv4 `host[:port]` and starts a UDP session. |
| `disconnect_from_server()` | `void` | Disconnects the player and any local demo bots. |
| `is_connected_to_server()` | `bool` | `true` once the server sends `Welcome`. |
| `get_status_text()` | `String` | Human-readable connection state or last error. |
| `get_player_id()` | `int` | Assigned server player ID, or `-1` before welcome. |
| `get_snapshot_tick()` | `int` | Latest applied server snapshot tick. |
| `get_net_stats()` | `Dictionary` | Live netcode telemetry (`connected`, `session_epoch`, `rtt_ms`, `packet_loss`, `bytes_sent`, `bytes_received`, `kb_in_per_sec`, `kb_out_per_sec`, `snapshots_per_sec`, `inputs_per_sec`, `server_tick_hz`, `snapshot_rate_hz`, `snapshot_rate_ratio`, `snapshot_tick`, `entity_count`, `bot_count`, `desired_bot_count`). |
| `get_entities()` | `Array[Dictionary]` | Current replicated entities (`id`, `x`, `y`, `z`, `owner`, `is_own`, `is_bot`, `hp`, `shield`, `alive`). |
| `set_move_override(world_x: float, world_z: float)` | `void` | Overrides WASD movement with an analog world-space vector. |
| `clear_move_override()` | `void` | Restores keyboard movement. |
| `set_aim_override(world_x: float, world_z: float)` | `void` | Overrides aim direction with a unit world-space vector. |
| `clear_aim_override()` | `void` | Restores default velocity-aligned aim. |
| `set_fire_input(firing: bool)` | `void` | Sets/latches the fire button bit for the next input tick. |
| `configure_bots(enabled: bool, count: int, difficulty: int)` | `void` | Manages `0..=24` local demo bots (`difficulty`: `0` Easy, `1` Normal, `2` Hard) with 1s retry backoff. |
| `get_bot_count()` | `int` | Number of active local bots. |

### Minimal GDScript Example

```gdscript
extends Node3D

var client: PopgunClient

func _ready() -> void:
    client = PopgunClient.new()
    client.auto_connect = false
    client.render_default_cubes = false
    add_child(client)
    client.connect_to("127.0.0.1:7777")

func _process(_delta: float) -> void:
    if not client.is_connected_to_server():
        return
    var stats: Dictionary = client.get_net_stats()
    # Read stats["rtt_ms"], stats["kb_in_per_sec"], stats["snapshot_rate_hz"], ...
    for e in client.get_entities():
        if e["is_own"]:
            # Position your local ship/camera from e["x"], e["z"], e["hp"], e["alive"]
            pass
```

## Matchmaker HTTP API (FPS & MOBA)

Session-based games (`fps`, `moba`) allocate a dedicated match endpoint via the Matchmaker HTTP/1.1 JSON API before calling `client.connect_to(endpoint)`:

- `GET /healthz` — allocator liveness (`active_matches`, `nodes`)
- `POST /nodes` — register/update a game node slot
- `POST /matchmake` — allocate a match in the lowest-RTT region (prefers warm pool)
- `POST /nodes/{node_id}/drain` — drain a node without interrupting active matches
- `POST /matches/{match_id}/finish` — release a finished match slot
- `POST /warm-pool/replenish` — refill warm capacity across non-draining nodes

```gdscript
func request_match(matchmaker_url: String) -> void:
    var http := HTTPRequest.new()
    add_child(http)
    http.request_completed.connect(func(_r, code, _h, body):
        if code == 200:
            var data := JSON.parse_string(body.get_string_from_utf8())
            client.connect_to(data["endpoint"])
        http.queue_free()
    )
    var payload := JSON.stringify({
        "rules": "fps",
        "max_players": 16,
        "pings": [
            {"region": "eu-central", "rtt_ms": 18},
            {"region": "us-east", "rtt_ms": 95}
        ]
    })
    http.request(matchmaker_url + "/matchmake", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
```

## Machine-Readable Contract & AI Agents

Installed inside `res://addons/popgun/`:
- `capabilities.json` — machine-readable SDK version, minimum Godot version, protocol version, supported rulesets, matchmaker endpoints, and structured error codes.
- `AGENTS.md` — local vs. remote MCP boundary guide and recovery table for coding agents.

## Verification

Every release includes `SHA256SUMS.txt` and SLSA Build Provenance attestations signed by GitHub Actions:
```bash
gh attestation verify popgun-godot-sdk-v*.zip --repo Open-Makers/muliplayer-fps-engine
```
