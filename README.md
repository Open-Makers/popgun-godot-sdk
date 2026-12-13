# PopGun Godot SDK

Official **Godot 4.5+** GDExtension SDK for the **PopGun Multiplayer Engine** (protocol core `v1`, UDP default port `7777`).

## Requirements

- **Godot:** `4.5+` (GDExtension `compatibility_minimum = 4.5`)
- **Platforms:** macOS (Universal: Apple Silicon + Intel), Windows (`x86_64`), Linux (`x86_64`)
- **Server:** `popgun-node` with matching protocol core `v1`

## Install

Download the latest release from [Releases](https://github.com/Open-Makers/popgun-godot-sdk/releases/latest):

| Platform | Package | How to install |
| --- | --- | --- |
| **Windows** (x86_64) | `popgun-godot-sdk-*-windows-setup.exe` | Run the installer and select your Godot project folder. |
| **macOS** (Apple Silicon & Intel) | `popgun-godot-sdk-*-macos.dmg` | Open the `.dmg` and run **Install PopGun SDK.app**. |
| **Linux** (x86_64) | `popgun-godot-sdk-*-linux.run` | `chmod +x popgun-godot-sdk-*.run && ./popgun-godot-sdk-*.run /path/to/godot/project` |
| **Manual (all platforms)** | `popgun-godot-sdk-*.zip` | Extract `addons/popgun/` into your Godot project root. |

### Verify Downloads

Every release ships with `SHA256SUMS.txt` and GitHub SLSA build provenance:

```bash
sha256sum -c SHA256SUMS.txt
gh attestation verify popgun-godot-sdk-*.zip --owner Open-Makers
```

## Quick Start

1. Install the addon into `res://addons/popgun/` (using an installer or the release `.zip`).
2. Open your Godot 4.5+ project (or click **Project → Reload Current Project**).
3. Open `res://addons/popgun/demo/demo.tscn` and press **F6**.
4. Enter your server `host:port` (default UDP port `7777`), optionally enable local bots, and click **Connect**.

## Supported Rulesets

| Ruleset | Genre | Default Tick Rate | Highlights |
| --- | --- | --- | --- |
| `space` | Space MMO | 30 Hz | 6DOF flight, lag-comp lasers/projectiles, safe zones, star-system bubbles |
| `fps` | Arena-FPS | 128 Hz | Grounded 3D movement, capsule-vs-AABB collisions, hitscan headshot/torso rewind, DM/TDM |
| `moba` | MOBA | 30 Hz | Waypoint pathfinding + RVO avoidance, schema abilities, 3 lanes/towers/minions, server Fog of War |
| `test` | Reference demo | 30 Hz | Minimal 2D/3D arena used by `demo.tscn` and integration tests |

## GDScript API Reference (`PopgunClient`)

`PopgunClient` inherits from `Node`. Add it to your scene tree (or instantiate `PopgunClient.new()`).

### Exported Properties

| Property | Type | Default | Description |
| --- | --- | --- | --- |
| `server_addr` | `String` | `"127.0.0.1:7777"` | Target `host[:port]` or `ip[:port]` (IPv4). |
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
| `get_entities()` | `Array[Dictionary]` | Current replicated entities (keys: `id`, `x`, `z`, `owner`, `is_own`, `is_bot`, `hp`, `alive`). |
| `set_move_override(world_x: float, world_z: float)` | `void` | Overrides WASD movement with an analog world-space vector. |
| `clear_move_override()` | `void` | Restores keyboard movement. |
| `set_aim_override(world_x: float, world_z: float)` | `void` | Overrides aim direction with a unit world-space vector. |
| `clear_aim_override()` | `void` | Restores default velocity-aligned aim. |
| `set_fire_input(firing: bool)` | `void` | Sets/latches the fire button bit for the next input tick. |
| `configure_bots(enabled: bool, count: int, difficulty: int)` | `void` | Manages `0..=16` local demo bots (`difficulty`: `0` Easy, `1` Normal, `2` Hard). |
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
    for e in client.get_entities():
        if e["is_own"]:
            # Position your camera or local ship mesh from e["x"], e["z"], e["hp"], e["alive"]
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

- `res://addons/popgun/capabilities.json` — machine-readable SDK version, minimum Godot version, protocol core version, supported rulesets, matchmaker endpoints, and structured error codes.
- `res://addons/popgun/AGENTS.md` — local vs. remote MCP boundary guide and recovery table for coding agents.
