# Your First Multiplayer Game in Godot 4 (10 Minutes)

You will go from an empty 3D scene to a connected multiplayer game: live ships from your hosted PopGun server, bots, WASD steering and a ping readout. No server binaries needed — you connect to the server you already run in the **PopGun Server Panel**.

Tested with Godot 4.8 and PopGun Godot SDK v0.24.0. Requires Godot 4.5+.

![Godot 4 editor with the finished scene: Scene tree, 3D viewport, FileSystem and bottom panel](./images/01-editor-panels.webp)

## Step 0 — Grab your server address and install the SDK

1. In the PopGun Server Panel open your server → **Overview → Connection** and copy the address, `<YOUR_SERVER_HOST>:<PORT>`. (It is also listed under **Games & SDK**.) Make sure the server status is **Started**.
2. Create a new Godot 4 project, then in the project folder run the installer (macOS/Linux; Windows: `install-godot-sdk.ps1` from the same release page):

   ```bash
   curl -fsSL https://github.com/Open-Makers/popgun-godot-sdk/releases/latest/download/install-godot-sdk.sh | bash
   ```

   Or download `popgun-godot-sdk-<version>.zip` from the [latest release](https://github.com/Open-Makers/popgun-godot-sdk/releases/latest) and unzip it into the project folder so you get `addons/popgun/`.
3. On macOS, if you unzipped manually, clear the quarantine flag (the installer already does this): `xattr -dr com.apple.quarantine addons/popgun`
4. Reopen the project (**Project → Reload Current Project**).

## Step 1 — Know the panels and add `PopgunClient`

The editor has four areas you will use (see the screenshot above):

| Panel | Where | What for |
| --- | --- | --- |
| **Scene** | top left | the node tree |
| **3D viewport** | center | placing and previewing nodes |
| **Inspector** | right | properties of the selected node |
| **Output** | bottom | `print()` messages and errors |

Build this scene and save it as `main.tscn`:

```text
Main (Node3D)            <- attach a new script: main.gd
├── WorldEnvironment     <- optional, dark background as in the screenshots
├── DirectionalLight3D
├── Camera3D
├── PopgunClient         <- Add Child Node → search "PopgunClient"
└── HudPanel (PanelContainer)
    └── Margin (MarginContainer)
        └── HudLabel (Label)
```

Select **PopgunClient** and in the Inspector set:

- **Auto Connect**: **off** (we connect from a script; the node would otherwise connect to the default address before our script runs)
- **Render Default Cubes**: **off** (we will draw our own meshes)

Leave **Rules Name** as `space`, or set it explicitly.

## Step 2 — Connect and print "Connected!"

Open `main.gd` and replace its contents:

```gdscript
extends Node3D

const SERVER := "YOUR_SERVER_HOST:PORT" # paste from Overview → Connection

@onready var client: PopgunClient = $PopgunClient

var was_connected := false

func _ready() -> void:
	client.rules_name = "space"
	client.connect_to(SERVER)

func _process(_delta: float) -> void:
	if client.is_connected_to_server() and not was_connected:
		was_connected = true
		print("Connected to PopGun!")
```

Press **F5** (choose `main.tscn` as the main scene when asked). The **Output** panel should print `Connected to PopGun!` within a second or two. If not, see the gotchas below.

## Step 3 — Spawn bots and draw live 3D entities

Add the following to `main.gd` (new lines are marked). This creates one box per replicated entity: green for you, orange for bots, red for other players.

```gdscript
@onready var camera: Camera3D = $Camera3D   # new
var ships := {}                              # new: entity id -> MeshInstance3D

func _process(_delta: float) -> void:
	if client.is_connected_to_server() and not was_connected:
		was_connected = true
		print("Connected to PopGun!")
		client.configure_bots(true, 5, 1)    # new: enabled, count, difficulty (0 easy, 1 normal, 2 hard)
	if was_connected:                        # new
		_sync_ships()                        # new

func _sync_ships() -> void:                  # new
	var seen := {}
	for e in client.get_entities():
		var id: int = e["id"]
		seen[id] = true
		if not ships.has(id):
			ships[id] = _make_ship(e)
		var ship: MeshInstance3D = ships[id]
		ship.position = Vector3(e["x"], e["y"], e["z"])
		if e["is_own"]:
			camera.position = ship.position + Vector3(0, 30, 30)
			camera.look_at(ship.position)
	for id in ships.keys():
		if not seen.has(id):
			ships[id].queue_free()
			ships.erase(id)

func _make_ship(e: Dictionary) -> MeshInstance3D:   # new
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.GREEN if e["is_own"] else (Color.ORANGE if e["is_bot"] else Color.RED)
	mesh.material_override = material
	add_child(mesh)
	return mesh
```

`configure_bots` starts local bots that join your server as extra players (up to 24), so the world is not empty while you test. Run again: you should see your green box plus the bots.

![Running game window: connection status HUD above a grid with the green own ship](./images/02-live-session.webp)

*Screenshot from a session of the SDK's own test project (cropped): its HUD has a few extra lines compared to the three you build below, and it shows only the green own ship. Your HUD and colored bots will look slightly different.*

## Step 4 — Move with WASD and read the ping

WASD already steers your ship by default (`input_enabled` is on). To feed your own input instead — for example from a gamepad — use `set_move_override`. Add to `main.gd`:

```gdscript
@onready var hud: Label = $HudPanel/Margin/HudLabel   # new

# call at the end of _process, inside `if was_connected:`
func _steer() -> void:
	var dir := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	client.set_move_override(dir.x, dir.y) # world x, world z; -Z is "forward"
	var stats := client.get_net_stats()
	hud.text = "%s\nPlayer #%d | tick %d\n%d entities | RTT %.1f ms" % [
		client.get_status_text(), client.get_player_id(),
		client.get_snapshot_tick(), ships.size(), stats["rtt_ms"]]
```

and change the end of `_process` to:

```gdscript
	if was_connected:
		_sync_ships()
		_steer()
```

Run it: hold **W/A/S/D** and your green box moves, the camera follows, and the HUD shows `RTT` in milliseconds. To go back to the built-in keyboard handling, call `client.clear_move_override()`.

## Top 3 gotchas

1. **`connect_to()`, not `connect()`.** `Node.connect()` wires signals. The server call is `client.connect_to("<YOUR_SERVER_HOST>:<PORT>")`.
2. **macOS blocks the native library** ("cannot be opened" / extension fails to load). Run `xattr -dr com.apple.quarantine addons/popgun` and reopen the project.
3. **`rules_name` must match the game type running on your server** (`space`, `fps`, …). A mismatch means no connection or no entities. Check the game type on the server's **Overview** page.

If it still will not connect, read `client.get_status_text()` — it contains the last error.

## Next steps

- Browse the full `PopgunClient` reference: press **F1** in the editor and search `PopgunClient`, or see the [SDK README](https://github.com/Open-Makers/popgun-godot-sdk/blob/main/godot/addons/popgun/README.md).
- Try the standalone Space Arena demo: [`Open-Makers/popgun-space-arena-godot`](https://github.com/Open-Makers/popgun-space-arena-godot).
