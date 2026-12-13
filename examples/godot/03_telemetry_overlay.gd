extends Node
## Example 3: Live netcode telemetry HUD (`get_net_stats`) + local bot stress test.
##
## Displays RTT, packet loss, payload KB/s in/out, snapshot rate, and entity counts
## in a top-left Label, and spawns 8 local bots against the server.

@export var server_addr := "127.0.0.1:7777"
@export_range(0, 24) var bot_count := 8

var _client: PopgunClient
var _label: Label


func _ready() -> void:
	_client = PopgunClient.new()
	_client.auto_connect = false
	add_child(_client)
	_client.configure_bots(bot_count > 0, bot_count, 1) # 0=Easy, 1=Normal, 2=Hard
	_client.connect_to(server_addr)

	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16.0, 16.0)
	layer.add_child(_label)


func _process(_delta: float) -> void:
	var s: Dictionary = _client.get_net_stats()
	if not bool(s["connected"]):
		_label.text = "Status: %s" % _client.get_status_text()
		return

	_label.text = (
		"RTT: %.1f ms | Loss: %.1f%%\n"
		+ "Net: %.1f KB/s in / %.1f KB/s out\n"
		+ "Snapshots: %.1f / %d Hz (%.0f%%) | Tick: %d\n"
		+ "Entities: %d | Bots: %d / %d"
	) % [
		float(s["rtt_ms"]),
		float(s["packet_loss"]) * 100.0,
		float(s["kb_in_per_sec"]),
		float(s["kb_out_per_sec"]),
		float(s["snapshot_rate_hz"]),
		int(s["server_tick_hz"]),
		float(s["snapshot_rate_ratio"]) * 100.0,
		int(s["snapshot_tick"]),
		int(s["entity_count"]),
		int(s["bot_count"]),
		int(s["desired_bot_count"]),
	]
