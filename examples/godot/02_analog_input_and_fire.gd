extends Node3D
## Example 2: Analog movement, mouse/stick aim override, and firing.
##
## Shows how to replace the built-in WASD keyboard reader with custom analog
## world-space vectors (`set_move_override`, `set_aim_override`, `set_fire_input`).

@export var server_addr := "127.0.0.1:7777"

var _client: PopgunClient


func _ready() -> void:
	_client = PopgunClient.new()
	_client.auto_connect = false
	add_child(_client)
	_client.connect_to(server_addr)


func _physics_process(_delta: float) -> void:
	if not _client.is_connected_to_server():
		return

	# Read gamepad left stick or fallback to UI arrow keys.
	var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_client.set_move_override(move.x, move.y)

	# Aim toward the movement direction (or feed a raycasted mouse vector).
	if move.length() > 0.15:
		var aim := move.normalized()
		_client.set_aim_override(aim.x, aim.y)
	else:
		_client.clear_aim_override()

	# Latch fire bit while Space or Left Mouse Button is held.
	var firing := (
		Input.is_physical_key_pressed(KEY_SPACE)
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	)
	_client.set_fire_input(firing)
