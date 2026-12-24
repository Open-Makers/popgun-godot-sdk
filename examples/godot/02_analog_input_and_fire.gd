extends Node3D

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

	var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_client.set_move_override(move.x, move.y)

	if move.length() > 0.15:
		var aim := move.normalized()
		_client.set_aim_override(aim.x, aim.y)
	else:
		_client.clear_aim_override()

	var firing := (
		Input.is_physical_key_pressed(KEY_SPACE)
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	)
	_client.set_fire_input(firing)
