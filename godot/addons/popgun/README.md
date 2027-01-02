# PopGun Godot SDK

> **New to PopGun?** Follow the illustrated tutorial: [Your First Multiplayer Game in Godot 4 (10 Minutes)](https://github.com/Open-Makers/popgun-godot-sdk/blob/main/godot/addons/popgun/docs/getting-started.md)

Official **Godot 4.5+** GDExtension SDK for the **PopGun Multiplayer Engine** (protocol core `v2`, UDP default port `7777`).

## Requirements

- **Godot:** `4.5+` (GDExtension `compatibility_minimum = 4.5`)
- **Platforms:** macOS (Universal: Apple Silicon + Intel), Windows (`x86_64`), Linux (`x86_64`)
- **Server:** per-genre binary (`popgun-space`, `popgun-fps`, `popgun-moba`, `popgun-survival`) or `ghcr.io/open-makers/fps/popgun-node:latest` with matching protocol core `v2`

## Quick Start

1. Install the addon into `res://addons/popgun/` (using an installer or the release `.zip`).
2. Open your Godot 4.5+ project (or click **Project → Reload Current Project**).
3. Press **F1** in the Godot editor and search **`PopgunClient`** to browse the built-in native Class Reference (compiled into the GDExtension via `register-docs`).
4. Follow `res://addons/popgun/docs/getting-started.md` or clone one of the standalone demo games below.
5. Enter your server `host:port` (default UDP port `7777`) or use **Matchmake** (`POST /matchmake`), optionally enable up to 24 local bots, and click **Connect**.
6. Press **F3** or **`~`** in-game to open the **Engine Telemetry HUD** (live RTT & KB/s sparklines, Snapshot Rate pace, Server Ghost, Approx. AOI Ring, and one-click Reconnect).

## Standalone Reference Games

| Game | Genre / Ruleset | Repository | Notes |
| --- | --- | --- | --- |
| Space Arena | `space` (30 Hz) | [`Open-Makers/popgun-space-arena-godot`](https://github.com/Open-Makers/popgun-space-arena-godot) | 6DOF space combat, telemetry HUD, local AI bots |
| Galleon Blacktide | `fps` (128 Hz) | [`Open-Makers/popgun-galleon-blacktide`](https://github.com/Open-Makers/popgun-galleon-blacktide) | 18th-century 3-deck pirate ship FPS (FastDL `.pgmap`), Flintlock/Cutlass/Blunderbuss, 6 pirate avatars |
| New Nassau | `survival` (30 Hz) | [`Open-Makers/popgun-new-nassau`](https://github.com/Open-Makers/popgun-new-nassau) | Persistent voxel survival sandbox |

## Supported Rulesets

| Ruleset | Genre | Server Binary | Default Tick Rate | Highlights |
| --- | --- | --- | --- | --- |
| `space` | Space MMO | `popgun-space` | 30 Hz | 6DOF flight, lag-comp lasers/projectiles, safe zones, star-system bubbles |
| `fps` | Arena-FPS | `popgun-fps` | 128 Hz | Grounded 3D movement, `.pgmap` 3D BVH (ramps/slopes/step-up) & AABB `.toml`, lag-comp hitscan, DM/TDM |
| `moba` | MOBA | `popgun-moba` | 30 Hz | Waypoint pathfinding + RVO avoidance, schema abilities, 3 lanes/towers/minions, server Fog of War |
| `survival` | Survival | `popgun-survival` | 30 Hz | Persistent world state, gathering/crafting/building |
| `test` | Reference demo | `popgun-space` | 30 Hz | Minimal 2D/3D arena used by `demo.tscn` and integration tests |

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
| `is_connecting()` | `bool` | `true` while a UDP session is attempting the netcode + `Hello` handshake. |
| `is_connected_to_server()` | `bool` | `true` once the server sends `Welcome`. |
| `get_status_text()` | `String` | Human-readable connection state or last error. |
| `get_player_id()` | `int` | Assigned server player ID, or `-1` before welcome. |
| `get_snapshot_tick()` | `int` | Latest applied server snapshot tick. |
| `get_net_stats()` | `Dictionary` | Live netcode telemetry (`connected`, `session_epoch`, `rtt_ms`, `packet_loss`, `bytes_sent`, `bytes_received`, `kb_in_per_sec`, `kb_out_per_sec`, `snapshots_per_sec`, `inputs_per_sec`, `server_tick_hz`, `snapshot_rate_hz`, `snapshot_rate_ratio`, `snapshot_tick`, `entity_count`, `bot_count`, `desired_bot_count`). |
| `get_entities()` | `Array[Dictionary]` | Current replicated entities (keys: `id`, `x`, `y`, `z`, `yaw`, `pitch`, `owner`, `team`, `is_own`, `is_bot`, `hp`, `shield`, `alive`). |
| `set_fps_input(forward: float, strafe: float, yaw_rad: float, pitch_rad: float, fire: bool, jump: bool, sprint: bool)` | `void` | Sends 1st-person FPS input (`yaw_rad` uses Godot's `rotation.y` convention; `fire`/`jump` latch until sent). |
| `clear_fps_input()` | `void` | Clears the FPS input override (preserves last yaw/pitch while paused). |
| `set_move_override(world_x: float, world_z: float)` | `void` | Overrides WASD movement with an analog world-space vector. |
| `clear_move_override()` | `void` | Restores keyboard movement. |
| `set_aim_override(world_x: float, world_z: float)` | `void` | Overrides aim direction with a unit world-space vector. |
| `clear_aim_override()` | `void` | Restores default velocity-aligned aim. |
| `set_fire_input(firing: bool)` | `void` | Sets/latches the fire button bit for the next input tick. |
| `configure_bots(enabled: bool, count: int, difficulty: int)` | `void` | Manages `0..=24` local demo bots (`difficulty`: `0` Easy, `1` Normal, `2` Hard) with 1s retry backoff. |
| `get_bot_count()` | `int` | Number of active local bots. |
| `get_map_name()` | `String` | Active server map identifier from `Welcome` or `Control::MapChange`. |
| `get_map_hash()` | `String` | 16-char lowercase hex 64-bit content hash of the active server map. |
| `get_map_epoch()` | `int` | Monotonic map epoch (`FullSnapshot` packets from older epochs are ignored automatically). |
| `get_map_file_url()` | `String` | Announced FastDL URL for the active server map file (empty when none). |
| `get_map_file_sha256()` | `String` | 64-char lowercase hex SHA-256 of the active server map file (empty when none). |
| `get_map_file_size()` | `int` | Expected byte size of the active server map file (`0` when none). |
| `verify_map_file(bytes: PackedByteArray)` | `int` | Verifies downloaded map bytes against the active `MapFile` (`0` ok, `1` no map file, `2` size mismatch, `3` hash mismatch). |
| `encode_pgmap(name: String, vertices: PackedVector3Array, indices: PackedInt32Array, spawns: Array)` | `PackedByteArray` | Encodes arbitrary 3D triangle mesh + spawn points into binary `PGM1` `.pgmap` bytes (`genre-fps` feature). |
| `hash_pgmap_bytes(bytes: PackedByteArray)` | `String` | Computes the 64-bit lowercase hex content hash of `.pgmap` bytes (`genre-fps` feature). |

### Signals

| Signal | Arguments | Description |
| --- | --- | --- |
| `map_changed` | `(map_name: String, map_hash: String, map_epoch: int)` | Emitted on `Welcome` (initial map) and on server-initiated `changelevel` (`Control::MapChange`). |
| `map_file_ready` | `(url: String, sha256_hex: String, size: int)` | Emitted when the server announces a downloadable map file via `Control::MapFile` (after `Welcome` or `Control::MapChange`). |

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

## Exporting & Loading FPS Maps (`.pgmap` 3D & Legacy TOML)

1. Enable **PopGun Multiplayer SDK** under **Project → Project Settings → Plugins**.
2. Build your 3D arena scene with `StaticBody3D` + `CollisionShape3D` colliders (boxes, ramps, concave/convex meshes, or `MeshInstance3D` in group `popgun_collider`) and `Marker3D` spawn points in groups `popgun_spawn` (DM/any), `popgun_spawn_t1` (team 1), or `popgun_spawn_t2` (team 2).
3. Export via:
   - **Recommended 3D format:** **Project → Tools → PopGun: Export FPS Map (.pgmap 3D)...** → writes `maps/arena.pgmap` (binary `PGM1` + `bitcode` mesh + spawns, loaded into a deterministic BVH on the server).
   - **Legacy AABB format:** **Project → Tools → PopGun: Export FPS Map (TOML)...** → writes `maps/arena.toml`.
4. Point `server.toml` at the exported file and start `popgun-fps`:

```toml
rules = "fps"
tick_hz = 128
map = "maps/arena.pgmap"
```

## Machine-Readable Contract & AI Agents

- `res://addons/popgun/capabilities.json` — machine-readable SDK version, minimum Godot version, protocol core version, supported rulesets, matchmaker endpoints, and structured error codes.
- `res://addons/popgun/AGENTS.md` — local vs. remote MCP boundary guide and recovery table for coding agents.
