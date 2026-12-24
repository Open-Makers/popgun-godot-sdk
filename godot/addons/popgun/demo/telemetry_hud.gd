class_name PopgunTelemetryHud
extends PanelContainer
## Live Netcode & Engine Telemetry HUD for the PopGun Godot SDK demo.
##
## Displays real transport metrics from `PopgunClient.get_net_stats()`,
## live sparklines (RTT and message payload bandwidth), snapshot tick pacing,
## client render-lerp delta, an engine event log, and visual debug toggles.
## Toggle visibility in-game with `F3` or backtick (`~`).

signal server_ghost_toggled(enabled: bool)
signal aoi_ring_toggled(enabled: bool)
signal reconnect_requested()

const MAX_SAMPLES := 60
const SAMPLE_INTERVAL := 0.25
const MAX_LOG_LINES := 5

var _last_epoch: int = -1
var _sample_accum: float = 0.0
var _rtt_samples: PackedFloat32Array = PackedFloat32Array()
var _bw_in_samples: PackedFloat32Array = PackedFloat32Array()
var _bw_out_samples: PackedFloat32Array = PackedFloat32Array()
var _event_lines: PackedStringArray = PackedStringArray()

var _rtt_lbl: Label
var _bw_lbl: Label
var _tick_lbl: Label
var _loss_lbl: Label
var _entities_lbl: Label
var _lerp_lbl: Label
var _rtt_graph: _SparklineControl
var _bw_graph: _SparklineControl
var _log_lbl: Label
var _ghost_btn: CheckButton
var _aoi_btn: CheckButton


func _init() -> void:
	name = "TelemetryHUD"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(310.0, 0.0)


func toggle_panel() -> void:
	visible = not visible


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -334.0
	offset_right = -14.0
	offset_top = 66.0
	offset_bottom = 66.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.14, 0.86)
	style.border_color = Color(0.18, 0.9, 1.0, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "ENGINE TELEMETRY  [F3 / ~]"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(0.2, 0.95, 1.0))
	vbox.add_child(header)

	_rtt_lbl = _make_metric_label("RTT: -- ms")
	vbox.add_child(_rtt_lbl)

	_rtt_graph = _SparklineControl.new()
	_rtt_graph.custom_minimum_size = Vector2(280.0, 34.0)
	_rtt_graph.primary_color = Color(0.18, 0.95, 1.0)
	_rtt_graph.unit_suffix = " ms"
	vbox.add_child(_rtt_graph)

	_bw_lbl = _make_metric_label("Payload: -- KB/s in  |  -- KB/s out")
	vbox.add_child(_bw_lbl)

	_bw_graph = _SparklineControl.new()
	_bw_graph.custom_minimum_size = Vector2(280.0, 34.0)
	_bw_graph.primary_color = Color(0.22, 1.0, 0.62)
	_bw_graph.secondary_color = Color(1.0, 0.72, 0.2)
	_bw_graph.unit_suffix = " KB/s"
	vbox.add_child(_bw_graph)

	_tick_lbl = _make_metric_label("Snapshot Rate: -- / -- Hz")
	vbox.add_child(_tick_lbl)

	_loss_lbl = _make_metric_label("Loss: 0.0%  |  Snaps: --/s  |  In: --/s")
	vbox.add_child(_loss_lbl)

	_entities_lbl = _make_metric_label("Entities: 0  |  Bots: 0/0  |  FPS: --")
	vbox.add_child(_entities_lbl)

	_lerp_lbl = _make_metric_label("Render Lerp Delta: 0.00 m")
	vbox.add_child(_lerp_lbl)

	vbox.add_child(HSeparator.new())

	# Visual debug toggles and quick reconnect
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 6)
	vbox.add_child(toggles)

	_ghost_btn = CheckButton.new()
	_ghost_btn.text = "Server Ghost"
	_ghost_btn.focus_mode = Control.FOCUS_NONE
	_ghost_btn.add_theme_font_size_override("font_size", 11)
	_ghost_btn.toggled.connect(func(on: bool) -> void: server_ghost_toggled.emit(on))
	toggles.add_child(_ghost_btn)

	_aoi_btn = CheckButton.new()
	_aoi_btn.text = "AOI Ring"
	_aoi_btn.focus_mode = Control.FOCUS_NONE
	_aoi_btn.add_theme_font_size_override("font_size", 11)
	_aoi_btn.toggled.connect(func(on: bool) -> void: aoi_ring_toggled.emit(on))
	toggles.add_child(_aoi_btn)

	var reconnect_btn := Button.new()
	reconnect_btn.text = "Reconnect"
	reconnect_btn.focus_mode = Control.FOCUS_NONE
	reconnect_btn.add_theme_font_size_override("font_size", 11)
	reconnect_btn.pressed.connect(func() -> void: reconnect_requested.emit())
	vbox.add_child(reconnect_btn)

	vbox.add_child(HSeparator.new())

	var log_hdr := Label.new()
	log_hdr.text = "EVENT LOG"
	log_hdr.add_theme_font_size_override("font_size", 11)
	log_hdr.add_theme_color_override("font_color", Color(1.0, 0.45, 0.78))
	vbox.add_child(log_hdr)

	_log_lbl = Label.new()
	_log_lbl.text = "(waiting for server...)"
	_log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_lbl.add_theme_font_size_override("font_size", 11)
	_log_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.96))
	vbox.add_child(_log_lbl)


## Appends a timestamped entry to the compact engine event log.
func log_event(message: String) -> void:
	var sec := Time.get_ticks_msec() / 1000.0
	var line := "[%05.1fs] %s" % [sec, message]
	_event_lines.append(line)
	while _event_lines.size() > MAX_LOG_LINES:
		_event_lines.remove_at(0)
	if _log_lbl != null:
		_log_lbl.text = "\n".join(_event_lines)


## Feeds live stats from `PopgunClient.get_net_stats()` and client render lerp offset.
func update_stats(stats: Dictionary, lerp_delta_m: float, delta: float) -> void:
	var epoch: int = int(stats.get("session_epoch", 0))
	if epoch != _last_epoch:
		_last_epoch = epoch
		_rtt_samples.clear()
		_bw_in_samples.clear()
		_bw_out_samples.clear()
		_sample_accum = 0.0
		_rtt_graph.set_series(_rtt_samples, PackedFloat32Array())
		_bw_graph.set_series(_bw_in_samples, _bw_out_samples)

	var connected: bool = bool(stats.get("connected", false))
	var rtt_ms: float = float(stats.get("rtt_ms", 0.0))
	var loss_pct: float = float(stats.get("packet_loss", 0.0)) * 100.0
	var kb_in: float = float(stats.get("kb_in_per_sec", 0.0))
	var kb_out: float = float(stats.get("kb_out_per_sec", 0.0))
	var snaps_s: float = float(stats.get("snapshots_per_sec", 0.0))
	var inputs_s: float = float(stats.get("inputs_per_sec", 0.0))
	var srv_hz: int = int(stats.get("server_tick_hz", 0))
	var snap_hz: float = float(stats.get("snapshot_rate_hz", 0.0))
	var ratio: float = float(stats.get("snapshot_rate_ratio", 0.0))
	var entities: int = int(stats.get("entity_count", 0))
	var bots: int = int(stats.get("bot_count", 0))
	var desired_bots: int = int(stats.get("desired_bot_count", 0))
	var fps: int = int(Engine.get_frames_per_second())

	if not connected:
		_rtt_lbl.text = "RTT: -- ms (disconnected)"
		_bw_lbl.text = "Payload: 0.0 KB/s in  |  0.0 KB/s out"
		_tick_lbl.text = "Snapshot Rate: -- / -- Hz"
		_tick_lbl.add_theme_color_override("font_color", Color(0.7, 0.78, 0.9))
		_loss_lbl.text = "Loss: 0.0%  |  Snaps: 0/s  |  In: 0/s"
		_entities_lbl.text = "Entities: %d  |  Bots: %d/%d  |  FPS: %d" % [entities, bots, desired_bots, fps]
		_lerp_lbl.text = "Render Lerp Delta: 0.00 m"
		return

	_rtt_lbl.text = "RTT: %.1f ms" % rtt_ms
	_bw_lbl.text = "Payload: %.2f KB/s in  |  %.2f KB/s out" % [kb_in, kb_out]
	_tick_lbl.text = "Snapshot Rate: %.1f / %d Hz (%.0f%%)" % [snap_hz, srv_hz, ratio * 100.0]
	var pace_col := Color(0.22, 1.0, 0.62)
	if ratio < 0.75:
		pace_col = Color(1.0, 0.35, 0.4)
	elif ratio < 0.92 or ratio > 1.15:
		pace_col = Color(1.0, 0.75, 0.25)
	_tick_lbl.add_theme_color_override("font_color", pace_col)

	_loss_lbl.text = "Loss: %.1f%%  |  Snaps: %.1f/s  |  In: %.1f/s" % [loss_pct, snaps_s, inputs_s]
	_entities_lbl.text = "Entities: %d  |  Bots: %d/%d  |  FPS: %d" % [entities, bots, desired_bots, fps]
	_lerp_lbl.text = "Render Lerp Delta: %.2f m (visual smoothing)" % lerp_delta_m

	_sample_accum += delta
	if _sample_accum >= SAMPLE_INTERVAL:
		_sample_accum = fmod(_sample_accum, SAMPLE_INTERVAL)
		_push_sample(_rtt_samples, rtt_ms)
		_push_sample(_bw_in_samples, kb_in)
		_push_sample(_bw_out_samples, kb_out)
		_rtt_graph.set_series(_rtt_samples, PackedFloat32Array())
		_bw_graph.set_series(_bw_in_samples, _bw_out_samples)


func _push_sample(buf: PackedFloat32Array, value: float) -> void:
	buf.append(value)
	while buf.size() > MAX_SAMPLES:
		buf.remove_at(0)


func _make_metric_label(initial: String) -> Label:
	var lbl := Label.new()
	lbl.text = initial
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	return lbl


class _SparklineControl extends Control:
	var primary_color: Color = Color(0.2, 0.95, 1.0)
	var secondary_color: Color = Color(1.0, 0.72, 0.2)
	var unit_suffix: String = ""
	var _primary: PackedFloat32Array = PackedFloat32Array()
	var _secondary: PackedFloat32Array = PackedFloat32Array()

	func set_series(primary: PackedFloat32Array, secondary: PackedFloat32Array) -> void:
		_primary = primary.duplicate()
		_secondary = secondary.duplicate()
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.02, 0.03, 0.08, 0.9), true)
		draw_rect(rect, Color(0.18, 0.4, 0.65, 0.45), false, 1.0)

		var max_val := 1.0
		for v in _primary:
			if v > max_val:
				max_val = v
		for v in _secondary:
			if v > max_val:
				max_val = v
		max_val *= 1.15

		_draw_line_series(_secondary, max_val, secondary_color)
		_draw_line_series(_primary, max_val, primary_color)

		var font := ThemeDB.fallback_font
		if font != null:
			var label_txt := "max %.1f%s" % [max_val / 1.15, unit_suffix]
			draw_string(font, Vector2(4.0, 11.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.65, 0.75, 0.88, 0.75))

	func _draw_line_series(series: PackedFloat32Array, max_val: float, col: Color) -> void:
		var n := series.size()
		if n < 2:
			return
		var w := size.x - 4.0
		var h := size.y - 4.0
		var pts := PackedVector2Array()
		pts.resize(n)
		for i in range(n):
			var x := 2.0 + (float(i) / float(n - 1)) * w
			var norm := clampf(series[i] / max_val, 0.0, 1.0)
			var y := 2.0 + (1.0 - norm) * h
			pts[i] = Vector2(x, y)
		draw_polyline(pts, col, 1.6, true)
