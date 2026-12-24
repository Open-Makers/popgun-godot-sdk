extends Node3D
## PopGun Multiplayer Space Arena Demo.
##
## Showcase scene demonstrating the `PopgunClient` GDExtension API end-to-end:
## - Authoritative UDP connection (`connect_to`, `disconnect_from_server`)
## - Analog steering / aim / fire inputs (`set_move_override`, `set_aim_override`, `set_fire_input`)
## - Snapshot entity replication (`get_entities`, `get_snapshot_tick`)
## - Live netcode telemetry HUD (`get_net_stats`, toggle with `F3` or backtick `~`)
## - Local multi-client bot stress testing (`configure_bots`, up to 24 bots)
## - Matchmaker HTTP allocation (`POST /matchmake` -> `connect_to`)
##
## Press F6 on this scene to connect to any PopGun server.

const ARENA_HALF := 50.0
const ARENA_BOUNDARY_RADIUS := 3000.0
const OUT_OF_BOUNDS_LIMIT := 15.0
const SpaceBackdropScript := preload("res://addons/popgun/demo/space_backdrop.gd")
const TelemetryHudScript := preload("res://addons/popgun/demo/telemetry_hud.gd")
const FlightHudScript := preload("res://addons/popgun/demo/flight_hud.gd")
const CockpitViewScript := preload("res://addons/popgun/demo/cockpit_view.gd")
const SpaceAudioScript := preload("res://addons/popgun/demo/space_audio.gd")
const SpaceArenaScript := preload("res://addons/popgun/demo/space_arena.gd")
const MissileSystemScript := preload("res://addons/popgun/demo/missile_system.gd")
const PLAYER_SHIP_MODELS := [
	"vanguard_viper",
	"vanguard_nova",
	"vanguard_wraith",
	"vanguard_bastion",
]
const BOT_SHIP_MODELS := [
	"syndicate_wasp",
	"syndicate_raider",
	"syndicate_shredder",
	"syndicate_juggernaut",
]
const SHIP_EXHAUSTS := {
	"vanguard_viper": [Vector3(-0.36, 0.01, 1.35), Vector3(0.36, 0.01, 1.35)],
	"vanguard_nova": [Vector3(-0.26, 0.01, 1.40), Vector3(0.26, 0.01, 1.40)],
	"vanguard_wraith": [Vector3(-0.30, 0.01, 1.05), Vector3(0.30, 0.01, 1.05)],
	"vanguard_bastion": [Vector3(-1.22, 0.01, 1.28), Vector3(0.0, 0.01, 1.36), Vector3(1.22, 0.01, 1.28)],
	"vanguard_ally": [Vector3(-0.36, 0.01, 1.35), Vector3(0.36, 0.01, 1.35)],
	"syndicate_wasp": [Vector3(-0.32, 0.0, 1.12), Vector3(0.32, 0.0, 1.12)],
	"syndicate_raider": [Vector3(-0.76, 0.01, 1.18), Vector3(0.76, 0.01, 1.18)],
	"syndicate_shredder": [Vector3(-0.40, 0.01, 1.20), Vector3(0.40, 0.01, 1.20)],
	"syndicate_juggernaut": [Vector3(-1.10, 0.01, 1.24), Vector3(0.0, 0.01, 1.32), Vector3(1.10, 0.01, 1.24)],
}
const CONFIG_PATH := "user://popgun_demo.cfg"
const MENU_MUSIC_PATH := "res://addons/popgun/demo/audio/01-1087500-Synthaurion-Rebelion.mp3"
const GAMEPLAY_MUSIC_PATHS := [
	"res://addons/popgun/demo/audio/02-649992-Synthaurion-InTheWellOfFate.mp3",
	"res://addons/popgun/demo/audio/03-649982-Synthaurion-TheRiseOfTheNewSun.mp3",
	"res://addons/popgun/demo/audio/04-649989-Synthaurion-NewLife.mp3",
	"res://addons/popgun/demo/audio/05-649987-Synthaurion-TowardsTheStarOfHope.mp3",
]
const DEFAULT_ADDR := "127.0.0.1:7777"
const DEFAULT_MATCHMAKER_URL := "http://127.0.0.1:8080"
const APPROX_AOI_RADIUS := 28.0
const FIRE_COOLDOWN := 0.16
const LASER_SPEED := 650.0
const LASER_LIFETIME := 1.15
const HIT_RADIUS := 4.0
const PLAYER_MAX_SHIELD := 100
const PLAYER_MAX_HP := 100
const BOT_MAX_SHIELD := 100
const BOT_MAX_HP := 100
const PLAYER_LASER_DAMAGE := 20
const BOT_LASER_DAMAGE := 20
const HIT_IFRAME_TIME := 0.25
const SHIELD_REGEN_DELAY := 2.0
const SHIELD_REGEN_RATE := 28.0
const RESPAWN_DELAY := 3.5
const BOT_RESPAWN_DELAY := 3.5
const SPAWN_INVULN_TIME := 1.8
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

var _client: Node = null
var _camera: Camera3D
var _env: Environment
var _backdrop: SpaceBackdropScript
var _arena_root: Node3D
var _ships_root: Node3D
var _fx_root: Node3D
var _missile_sys: RefCounted = MissileSystemScript.new()
var _missile_fired_this_frame := false
var _reticle: Node3D
var _music_player: AudioStreamPlayer
var _music_mode := ""
var _gameplay_track_idx := 0
var _gameplay_track_pos := 0.0
var _music_cache: Dictionary = {}
var _audio: SpaceAudioScript
var _space_arena: SpaceArenaScript
var _loading_config := false

# UI elements
var _menu_overlay: CenterContainer
var _player_name_edit: LineEdit
var _ship_option: OptionButton
var _overdrive_timer: float = 0.0
var _pickup_banner_timer: float = 0.0
var _pickup_banner_text: String = ""
var _addr_edit: LineEdit
var _connect_btn: Button
var _matchmaker_edit: LineEdit
var _matchmake_btn: Button
var _matchmake_http: HTTPRequest
var _telemetry_hud: TelemetryHudScript
var _bots_toggle: CheckButton
var _bots_slider: HSlider
var _bots_count_lbl: Label
var _diff_option: OptionButton
var _win_mode_option: OptionButton
var _res_option: OptionButton
var _vsync_toggle: CheckButton
var _hdr_toggle: CheckButton
var _telemetry_toggle: CheckButton
var _music_toggle: CheckButton
var _sfx_toggle: CheckButton
var _music_vol_slider: HSlider
var _music_vol_lbl: Label
var _menu_status_lbl: Label
var _hud_status_lbl: Label
var _hud_stats_lbl: Label
var _hud_shield_bar: ProgressBar
var _hud_shield_lbl: Label
var _hud_hp_bar: ProgressBar
var _hud_hp_lbl: Label
var _hud_throttle_bar: ProgressBar
var _hud_throttle_lbl: Label
var _hud_flight_panel: PanelContainer
var _cockpit_view_node: CockpitViewScript
var _chase_reticle: FlightHudScript
var _resume_flight_btn: Button
var _shield_vignette: ColorRect
var _damage_vignette: ColorRect
var _respawn_banner: Label
var _oob_banner: Label
var _oob_timer := 0.0
var _error_banner: Label

# Debug visualizers (toggled from Telemetry HUD)
var _server_ghost: MeshInstance3D
var _aoi_ring: MeshInstance3D
var _show_server_ghost := false
var _show_aoi_ring := false
var _own_lerp_delta_m := 0.0
var _reconnect_started_ms := 0

# Simulation visual state
var _ships: Dictionary = {} # entity_id -> { node, pos, vel, yaw, bank, is_own, is_bot, flash, hp }
var _ship_model_cache: Dictionary = {} # model_key -> Node3D prototype loaded from .glb
var _lasers: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _cam_target := Vector3.ZERO
var _cam_orbit_angle := 0.0
var _cam_shake := 0.0
var _prev_own_vel := Vector3.ZERO
var _cockpit_view := false
var _ship_basis := Basis.IDENTITY
var _visual_roll := 0.0
var _turn_yaw_rate := 0.0
var _turn_pitch_rate := 0.0
var _turn_bank := 0.0
var _match_speed := false
var _locked_target_id := -1
var _full_stop_timer := 0.0
var _vjoy := Vector2.ZERO
var _cruise_throttle := 0.0
var _effective_throttle := 0.0
var _last_roll_rad := 0.0
var _cockpit_sway := Vector2.ZERO
var _weapon_flash_timer := 0.0
var _mouse_sensitivity := 0.55
var _shield_flash := 0.0
var _damage_flash := 0.0
var _fire_timer := 0.0
var _bot_fire_timer := 0.6
var _hits := 0
var _kills := 0
var _deaths := 0
var _player_shield := PLAYER_MAX_SHIELD
var _player_shield_f := float(PLAYER_MAX_SHIELD)
var _player_hp := PLAYER_MAX_HP
var _player_hp_f := float(PLAYER_MAX_HP)
var _player_dead := false
var _respawn_timer := 0.0
var _spawn_invuln := 0.0
var _hit_iframe := 0.0
var _shield_regen_delay_timer := 0.0
var _last_server_shield := float(PLAYER_MAX_SHIELD)
var _last_server_hp := float(PLAYER_MAX_HP)
var _pending_local_damage := 0.0
var _mouse_world_pos := Vector3.ZERO
var _mouse_aim_valid := false
var _ship_throttle := 0.0
var _ship_strafe := 0.0
var _ship_vertical := 0.0
var _connecting := false
var _last_connected := false


func _ready() -> void:
	_configure_window_scale()
	_build_environment()
	_build_arena()
	_build_ui()
	_init_music()
	_init_sfx()
	_init_popgun_client()
	_load_config()
	_apply_display_settings()
	_apply_audio_settings()
	_apply_bot_settings()
	_update_hp_hud()
	_set_menu_visible(true)
	_apply_launch_args()


func _apply_launch_args() -> void:
	# Read user args (passed after `--`) so untrusted URL handlers cannot inject Godot engine flags.
	var args := OS.get_cmdline_user_args()
	var parsed_addr := ""
	var from_uri := false
	var autoconnect := false
	var i := 0
	while i < args.size():
		var arg := str(args[i]).strip_edges()
		if arg == "--autoconnect":
			autoconnect = true
		elif arg == "--server" and i + 1 < args.size():
			parsed_addr = _sanitize_server_addr(str(args[i + 1]))
			i += 1
		elif arg.begins_with("--server="):
			parsed_addr = _sanitize_server_addr(arg.substr(9))
		elif arg.to_lower().begins_with("popgun://"):
			parsed_addr = _parse_popgun_uri(arg)
			from_uri = not parsed_addr.is_empty()
		i += 1

	# Fallback: some desktop launchers pass a bare `popgun://` token without `--`.
	if parsed_addr.is_empty():
		for raw_arg in OS.get_cmdline_args():
			var arg := str(raw_arg).strip_edges()
			if arg.to_lower().begins_with("popgun://"):
				parsed_addr = _parse_popgun_uri(arg)
				from_uri = not parsed_addr.is_empty()
				if from_uri:
					break

	if not parsed_addr.is_empty():
		_apply_launch_target(parsed_addr, from_uri or autoconnect)
		return

	_poll_launch_url()


func _poll_launch_url() -> void:
	if _client == null or not _client.has_method("take_pending_launch_url"):
		return
	var uri: String = str(_client.call("take_pending_launch_url")).strip_edges()
	if uri.is_empty():
		return
	var parsed_addr := _parse_popgun_uri(uri)
	if parsed_addr.is_empty():
		return
	_apply_launch_target(parsed_addr, true)


func _apply_launch_target(addr: String, connect_now: bool) -> void:
	if _connecting or (_client != null and bool(_client.call("is_connected_to_server"))):
		_disconnect_client()
	_addr_edit.text = addr
	_save_config()
	if connect_now:
		_set_menu_visible(true)
		call_deferred("_start_connect", addr)


func _parse_popgun_uri(uri: String) -> String:
	var rest := uri.substr(9) # strip "popgun://"
	if rest.to_lower().begins_with("connect/"):
		rest = rest.substr(8)
	var slash := rest.find("/")
	if slash != -1:
		rest = rest.substr(0, slash)
	var query := rest.find("?")
	if query != -1:
		rest = rest.substr(0, query)
	return _sanitize_server_addr(rest.uri_decode())


func _sanitize_server_addr(raw: String) -> String:
	var candidate := raw.strip_edges()
	if candidate.is_empty() or candidate.length() > 260:
		return ""
	var re := RegEx.new()
	if re.compile("^(?:\\[[0-9A-Fa-f:]{2,45}\\]|[A-Za-z0-9.-]{1,253}):([0-9]{1,5})$") != OK:
		return ""
	var m := re.search(candidate)
	if m == null:
		return ""
	var port := int(m.get_string(1))
	if port < 1 or port > 65535:
		return ""
	return candidate


func _exit_tree() -> void:
	if _client != null and _client.has_method("disconnect_from_server"):
		_client.call("disconnect_from_server")
	for cached in _ship_model_cache.values():
		if cached is Node and is_instance_valid(cached):
			(cached as Node).free()
	_ship_model_cache.clear()


func _configure_window_scale() -> void:
	var win := get_window()
	if win == null:
		return
	win.content_scale_size = Vector2i(1280, 720)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND


func _init_music() -> void:
	_gameplay_track_idx = randi() % GAMEPLAY_MUSIC_PATHS.size()
	_gameplay_track_pos = 0.0
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)


func _load_mp3_stream(path: String, loop_track: bool) -> AudioStream:
	if _music_cache.has(path):
		var cached := _music_cache[path] as AudioStream
		if cached is AudioStreamMP3:
			(cached as AudioStreamMP3).loop = loop_track
		return cached
	var stream: AudioStream = null
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			mp3.loop = loop_track
			stream = mp3
	if stream == null and ResourceLoader.exists(path):
		stream = ResourceLoader.load(path)
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = loop_track
	if stream != null:
		_music_cache[path] = stream
	return stream


func _set_music_mode(mode: String) -> void:
	if _music_player == null or mode == _music_mode:
		return
	if _music_mode == "gameplay" and _music_player.playing:
		_gameplay_track_pos = _music_player.get_playback_position()
	_music_mode = mode
	var path := MENU_MUSIC_PATH if mode == "menu" else String(GAMEPLAY_MUSIC_PATHS[_gameplay_track_idx])
	var loop_track := mode == "menu"
	var start_pos := 0.0 if mode == "menu" else _gameplay_track_pos
	_music_player.stream = _load_mp3_stream(path, loop_track)
	var enabled := _music_toggle != null and _music_toggle.button_pressed
	var pct := int(_music_vol_slider.value) if _music_vol_slider != null else 55
	if enabled and pct > 0 and _music_player.stream != null:
		_music_player.volume_db = linear_to_db(float(pct) / 100.0)
		_music_player.play(start_pos)
	elif _music_player.playing:
		_music_player.stop()


func _on_music_finished() -> void:
	if _music_mode != "gameplay":
		return
	_gameplay_track_idx = (_gameplay_track_idx + 1) % GAMEPLAY_MUSIC_PATHS.size()
	_gameplay_track_pos = 0.0
	_music_player.stream = _load_mp3_stream(String(GAMEPLAY_MUSIC_PATHS[_gameplay_track_idx]), false)
	var enabled := _music_toggle != null and _music_toggle.button_pressed
	var pct := int(_music_vol_slider.value) if _music_vol_slider != null else 55
	if enabled and pct > 0 and _music_player.stream != null:
		_music_player.volume_db = linear_to_db(float(pct) / 100.0)
		_music_player.play()


func _init_sfx() -> void:
	_audio = SpaceAudioScript.new()
	_audio.name = "SpaceAudio"
	add_child(_audio)


func _init_popgun_client() -> void:
	# Instantiate the native Rust GDExtension client node (`crates/sdk-godot`).
	# Press F1 in the Godot editor and search "PopgunClient" for the full Class Reference.
	if not ClassDB.class_exists("PopgunClient"):
		_error_banner.visible = true
		_error_banner.text = (
			"PopgunClient GDExtension not loaded!\n"
			+ "In Godot click: Project -> Reload Current Project (or reopen Godot).\n"
			+ "On macOS if blocked: xattr -dr com.apple.quarantine addons/popgun"
		)
		_connect_btn.disabled = true
		return
	_client = ClassDB.instantiate("PopgunClient")
	_client.name = "PopgunClient"
	_client.set("rules_name", "space")
	_client.set("auto_connect", false)
	_client.set("render_default_cubes", false)
	_client.set("input_enabled", false)
	add_child(_client)

	_matchmake_http = HTTPRequest.new()
	_matchmake_http.name = "MatchmakerHTTP"
	_matchmake_http.timeout = 5.0
	_matchmake_http.request_completed.connect(_on_matchmake_completed)
	add_child(_matchmake_http)


func _build_environment() -> void:
	_arena_root = Node3D.new()
	_arena_root.name = "Arena"
	add_child(_arena_root)

	_ships_root = Node3D.new()
	_ships_root.name = "Ships"
	add_child(_ships_root)

	_build_debug_visualizers()

	_fx_root = Node3D.new()
	_fx_root.name = "FX"
	add_child(_fx_root)

	_reticle = _build_reticle()
	_reticle.visible = false
	_fx_root.add_child(_reticle)

	_env = Environment.new()
	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_backdrop = SpaceBackdropScript.new()
	_backdrop.name = "SpaceBackdrop"
	add_child(_backdrop)
	_backdrop.build(_env, ARENA_HALF)

	_camera = Camera3D.new()
	_camera.fov = 58.0
	_camera.near = 0.2
	_camera.far = 9000.0
	add_child(_camera)
	_camera.position = Vector3(0.0, 6.0, 22.0)
	_camera.look_at(Vector3(0.0, 4.0, -40.0))


func _build_arena() -> void:
	# 3D CC0 space arena structures (orbital station, Overdrive gates, Repair beacons, asteroids).
	_space_arena = SpaceArenaScript.new()
	_space_arena.name = "SpaceArenaProps"
	_arena_root.add_child(_space_arena)
	_space_arena.build()


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	# First-person procedural fighter Cockpit View (underneath top bar & Flight HUD)
	_cockpit_view_node = CockpitViewScript.new()
	_cockpit_view_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cockpit_view_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cockpit_view_node.visible = false
	canvas.add_child(_cockpit_view_node)

	# Top HUD bar (sleek deep-space slate)
	var hud_bar := PanelContainer.new()
	hud_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hud_bar.offset_left = 16.0
	hud_bar.offset_top = 12.0
	hud_bar.offset_right = -16.0
	hud_bar.offset_bottom = 52.0
	hud_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.063, 0.090, 0.165, 0.88), Color(0.227, 0.345, 0.443, 0.85)))
	canvas.add_child(hud_bar)

	var hud_hbox := HBoxContainer.new()
	hud_hbox.add_theme_constant_override("separation", 18)
	hud_bar.add_child(hud_hbox)

	var title := Label.new()
	title.text = "POPGUN SPACE ARENA"
	title.add_theme_color_override("font_color", Color(0.388, 0.867, 0.918))
	hud_hbox.add_child(title)

	_hud_status_lbl = Label.new()
	_hud_status_lbl.text = "Disconnected"
	_hud_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_hbox.add_child(_hud_status_lbl)

	_hud_stats_lbl = Label.new()
	_hud_stats_lbl.text = "Ships: 0  |  Bots: 0  |  K/D: 0/0  |  [V] Chase  |  [Esc] Menu"
	_hud_stats_lbl.add_theme_color_override("font_color", Color(0.88, 0.93, 1.0))
	hud_hbox.add_child(_hud_stats_lbl)

	# Freelancer / Everspace style Flight & 3D Target HUD (visible in Chase View)
	_chase_reticle = FlightHudScript.new()
	_chase_reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chase_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chase_reticle.visible = false
	canvas.add_child(_chase_reticle)

	# Bottom-center sleek Flight Readout (HP + signed Throttle)
	_hud_flight_panel = PanelContainer.new()
	_hud_flight_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hud_flight_panel.offset_left = -182.0
	_hud_flight_panel.offset_right = 182.0
	_hud_flight_panel.offset_top = -124.0
	_hud_flight_panel.offset_bottom = -36.0
	_hud_flight_panel.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0.063, 0.090, 0.165, 0.90), Color(0.227, 0.345, 0.443, 0.85))
	)
	_hud_flight_panel.visible = false
	canvas.add_child(_hud_flight_panel)

	var flight_vb := VBoxContainer.new()
	flight_vb.add_theme_constant_override("separation", 4)
	_hud_flight_panel.add_child(flight_vb)

	var track_bg := StyleBoxFlat.new()
	track_bg.bg_color = Color(0.161, 0.216, 0.306, 0.95)
	track_bg.set_corner_radius_all(3)

	var shd_row := HBoxContainer.new()
	shd_row.add_theme_constant_override("separation", 8)
	flight_vb.add_child(shd_row)

	_hud_shield_lbl = Label.new()
	_hud_shield_lbl.text = "SHLD 100 / 100"
	_hud_shield_lbl.custom_minimum_size = Vector2(114.0, 0.0)
	_hud_shield_lbl.add_theme_color_override("font_color", Color(0.35, 0.88, 1.0))
	shd_row.add_child(_hud_shield_lbl)

	_hud_shield_bar = ProgressBar.new()
	_hud_shield_bar.min_value = 0
	_hud_shield_bar.max_value = PLAYER_MAX_SHIELD
	_hud_shield_bar.value = PLAYER_MAX_SHIELD
	_hud_shield_bar.show_percentage = false
	_hud_shield_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_shield_bar.custom_minimum_size = Vector2(0.0, 10.0)
	_hud_shield_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_shield_bar.add_theme_stylebox_override("background", track_bg)
	var shd_fill := StyleBoxFlat.new()
	shd_fill.bg_color = Color(0.28, 0.86, 1.0)
	shd_fill.set_corner_radius_all(3)
	_hud_shield_bar.add_theme_stylebox_override("fill", shd_fill)
	shd_row.add_child(_hud_shield_bar)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	flight_vb.add_child(hp_row)

	_hud_hp_lbl = Label.new()
	_hud_hp_lbl.text = "HULL 100 / 100"
	_hud_hp_lbl.custom_minimum_size = Vector2(114.0, 0.0)
	_hud_hp_lbl.add_theme_color_override("font_color", Color(0.325, 0.965, 0.769))
	hp_row.add_child(_hud_hp_lbl)

	_hud_hp_bar = ProgressBar.new()
	_hud_hp_bar.min_value = 0
	_hud_hp_bar.max_value = PLAYER_MAX_HP
	_hud_hp_bar.value = PLAYER_MAX_HP
	_hud_hp_bar.show_percentage = false
	_hud_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_hp_bar.custom_minimum_size = Vector2(0.0, 10.0)
	_hud_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_hp_bar.add_theme_stylebox_override("background", track_bg)
	hp_row.add_child(_hud_hp_bar)

	var thr_row := HBoxContainer.new()
	thr_row.add_theme_constant_override("separation", 8)
	flight_vb.add_child(thr_row)

	_hud_throttle_lbl = Label.new()
	_hud_throttle_lbl.text = "THROTTLE 0%"
	_hud_throttle_lbl.custom_minimum_size = Vector2(114.0, 0.0)
	_hud_throttle_lbl.add_theme_color_override("font_color", Color(0.663, 0.741, 0.827))
	thr_row.add_child(_hud_throttle_lbl)

	_hud_throttle_bar = ProgressBar.new()
	_hud_throttle_bar.min_value = -45
	_hud_throttle_bar.max_value = 100
	_hud_throttle_bar.value = 0
	_hud_throttle_bar.show_percentage = false
	_hud_throttle_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_throttle_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_hud_throttle_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_throttle_bar.add_theme_stylebox_override("background", track_bg)
	var thr_fill := StyleBoxFlat.new()
	thr_fill.bg_color = Color(0.388, 0.867, 0.918)
	thr_fill.set_corner_radius_all(3)
	_hud_throttle_bar.add_theme_stylebox_override("fill", thr_fill)
	thr_row.add_child(_hud_throttle_bar)

	# Resume flight pill (shown in Chase View when mouse is released and no overlay is open)
	_resume_flight_btn = Button.new()
	_resume_flight_btn.text = "Flight controls paused — Click to Resume Flight"
	_resume_flight_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_resume_flight_btn.offset_left = -190.0
	_resume_flight_btn.offset_right = 190.0
	_resume_flight_btn.offset_top = -148.0
	_resume_flight_btn.offset_bottom = -114.0
	_resume_flight_btn.focus_mode = Control.FOCUS_NONE
	_resume_flight_btn.visible = false
	_resume_flight_btn.pressed.connect(func() -> void: _set_flight_capture(true))
	canvas.add_child(_resume_flight_btn)

	# Full-screen cyan shield flash & red hull damage flash overlays (non-blocking)
	_shield_vignette = ColorRect.new()
	_shield_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shield_vignette.color = Color(0.20, 0.86, 1.0, 0.0)
	_shield_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_shield_vignette)

	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.color = Color(1.0, 0.1, 0.18, 0.0)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_damage_vignette)

	# Respawn banner
	_respawn_banner = Label.new()
	_respawn_banner.set_anchors_preset(Control.PRESET_CENTER)
	_respawn_banner.offset_left = -260.0
	_respawn_banner.offset_right = 260.0
	_respawn_banner.offset_top = -36.0
	_respawn_banner.offset_bottom = 36.0
	_respawn_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_respawn_banner.add_theme_font_size_override("font_size", 28)
	_respawn_banner.add_theme_color_override("font_color", Color(1.0, 0.51, 0.49))
	_respawn_banner.visible = false
	canvas.add_child(_respawn_banner)

	# Out-of-bounds warning banner (non-blocking)
	_oob_banner = Label.new()
	_oob_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_oob_banner.offset_left = -300.0
	_oob_banner.offset_right = 300.0
	_oob_banner.offset_top = 84.0
	_oob_banner.offset_bottom = 152.0
	_oob_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_oob_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_oob_banner.add_theme_font_size_override("font_size", 22)
	_oob_banner.add_theme_color_override("font_color", Color(1.0, 0.34, 0.24))
	_oob_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_oob_banner.visible = false
	canvas.add_child(_oob_banner)

	# Bottom controls hint
	var hint := Label.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_bottom = -6.0
	hint.offset_top = -24.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.clip_text = true
	hint.add_theme_font_size_override("font_size", 11)
	hint.text = "Mouse: Steer (RMB Center)  •  W/S: Thrust  •  Shift: Boost  •  A/D: Strafe+Roll  •  G/MMB: Missile  •  T/Tab: Target  •  M: Match  •  V: View"
	hint.add_theme_color_override("font_color", Color(0.663, 0.741, 0.827, 0.88))
	canvas.add_child(hint)

	# Live Engine Telemetry HUD (toggle with F3 or ~)
	_telemetry_hud = TelemetryHudScript.new()
	_telemetry_hud.server_ghost_toggled.connect(func(on: bool) -> void:
		_show_server_ghost = on
		if _server_ghost != null:
			_server_ghost.visible = on and _last_connected and not _player_dead
	)
	_telemetry_hud.aoi_ring_toggled.connect(func(on: bool) -> void:
		_show_aoi_ring = on
		if _aoi_ring != null:
			_aoi_ring.visible = on and _last_connected and not _player_dead
	)
	_telemetry_hud.reconnect_requested.connect(_on_reconnect_requested)
	canvas.add_child(_telemetry_hud)

	# Centered Menu Overlay
	_menu_overlay = CenterContainer.new()
	_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(_menu_overlay)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(510.0, 0.0)
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.06, 0.14, 0.94), Color(0.2, 0.9, 1.0, 0.85)))
	_menu_overlay.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	card.add_child(margin)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 8)
	margin.add_child(outer_vb)

	var header := Label.new()
	header.text = "POPGUN MULTIPLAYER DEMO"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 20)
	header.add_theme_color_override("font_color", Color(0.18, 0.95, 1.0))
	outer_vb.add_child(header)

	_error_banner = Label.new()
	_error_banner.visible = false
	_error_banner.autowrap_mode = TextServer.AUTOWRAP_WORD
	_error_banner.add_theme_color_override("font_color", Color(1.0, 0.35, 0.4))
	outer_vb.add_child(_error_banner)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(468.0, 440.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vb.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	# Pilot Name (saved locally, displayed in HUD)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	vbox.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Pilot Name"
	name_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	name_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	name_row.add_child(name_lbl)

	_player_name_edit = LineEdit.new()
	_player_name_edit.placeholder_text = "e.g. Maverick"
	_player_name_edit.max_length = 24
	_player_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_name_edit.text_changed.connect(func(t: String) -> void:
		if _client != null and _client.has_method("set_player_name"):
			_client.call("set_player_name", t.strip_edges())
		_save_config()
	)
	_player_name_edit.text_submitted.connect(func(_t: String) -> void: _on_connect_pressed())
	name_row.add_child(_player_name_edit)

	var ship_row := HBoxContainer.new()
	ship_row.add_theme_constant_override("separation", 8)
	vbox.add_child(ship_row)

	var ship_lbl := Label.new()
	ship_lbl.text = "Ship Class"
	ship_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	ship_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	ship_row.add_child(ship_lbl)

	_ship_option = OptionButton.new()
	_ship_option.add_item("Viper Mk III (Fighter)")
	_ship_option.add_item("Nova (Interceptor)")
	_ship_option.add_item("Wraith (Stealth)")
	_ship_option.add_item("Bastion (Gunship)")
	_ship_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_option.focus_mode = Control.FOCUS_NONE
	_ship_option.item_selected.connect(func(_idx: int) -> void:
		_save_config()
		_rebuild_own_ship_visual()
	)
	ship_row.add_child(_ship_option)

	# Server Host:Port / IP:Port
	var addr_lbl := Label.new()
	addr_lbl.text = "Server Address (Host:Port or IP:Port)"
	addr_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	vbox.add_child(addr_lbl)

	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 8)
	vbox.add_child(addr_row)

	_addr_edit = LineEdit.new()
	_addr_edit.placeholder_text = "e.g. faded-banshee-grove.maxc.gg:7782 or 46.4.29.245:7782"
	_addr_edit.text = DEFAULT_ADDR
	_addr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_addr_edit.text_submitted.connect(func(_t: String) -> void: _on_connect_pressed())
	addr_row.add_child(_addr_edit)

	_connect_btn = Button.new()
	_connect_btn.text = "Connect"
	_connect_btn.custom_minimum_size = Vector2(115.0, 34.0)
	_connect_btn.focus_mode = Control.FOCUS_NONE
	_connect_btn.pressed.connect(_on_connect_pressed)
	addr_row.add_child(_connect_btn)

	# Optional Matchmaker HTTP allocation (`POST /matchmake`, hidden in public demo until live matchmaker is up)
	var mm_row := HBoxContainer.new()
	mm_row.add_theme_constant_override("separation", 8)
	mm_row.visible = false
	vbox.add_child(mm_row)

	_matchmaker_edit = LineEdit.new()
	_matchmaker_edit.placeholder_text = "Matchmaker URL (e.g. http://127.0.0.1:8080)"
	_matchmaker_edit.text = DEFAULT_MATCHMAKER_URL
	_matchmaker_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mm_row.add_child(_matchmaker_edit)

	_matchmake_btn = Button.new()
	_matchmake_btn.text = "Matchmake"
	_matchmake_btn.custom_minimum_size = Vector2(115.0, 32.0)
	_matchmake_btn.focus_mode = Control.FOCUS_NONE
	_matchmake_btn.pressed.connect(_on_matchmake_pressed)
	mm_row.add_child(_matchmake_btn)

	vbox.add_child(HSeparator.new())

	# Bots section
	var bots_header := Label.new()
	bots_header.text = "BOTS (STRESS TEST)"
	bots_header.add_theme_color_override("font_color", Color(1.0, 0.35, 0.75))
	vbox.add_child(bots_header)

	_bots_toggle = CheckButton.new()
	_bots_toggle.text = "Enable AI Bots"
	_bots_toggle.button_pressed = true
	_bots_toggle.focus_mode = Control.FOCUS_NONE
	_bots_toggle.toggled.connect(func(_on: bool) -> void: _apply_bot_settings())
	vbox.add_child(_bots_toggle)

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 10)
	vbox.add_child(count_row)

	var count_title := Label.new()
	count_title.text = "Bot Count:"
	count_row.add_child(count_title)

	_bots_slider = HSlider.new()
	_bots_slider.min_value = 0
	_bots_slider.max_value = 24
	_bots_slider.step = 1
	_bots_slider.value = 4
	_bots_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bots_slider.focus_mode = Control.FOCUS_NONE
	_bots_slider.value_changed.connect(func(_v: float) -> void: _apply_bot_settings())
	count_row.add_child(_bots_slider)

	_bots_count_lbl = Label.new()
	_bots_count_lbl.text = "4"
	_bots_count_lbl.custom_minimum_size = Vector2(28.0, 0.0)
	_bots_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_row.add_child(_bots_count_lbl)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	vbox.add_child(diff_row)

	var diff_title := Label.new()
	diff_title.text = "Difficulty:"
	diff_row.add_child(diff_title)

	_diff_option = OptionButton.new()
	_diff_option.add_item("Easy", 0)
	_diff_option.add_item("Normal", 1)
	_diff_option.add_item("Hard", 2)
	_diff_option.selected = 1
	_diff_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diff_option.focus_mode = Control.FOCUS_NONE
	_diff_option.item_selected.connect(func(_idx: int) -> void: _apply_bot_settings())
	diff_row.add_child(_diff_option)

	vbox.add_child(HSeparator.new())

	# Display section
	var display_header := Label.new()
	display_header.text = "DISPLAY"
	display_header.add_theme_color_override("font_color", Color(0.18, 0.95, 1.0))
	vbox.add_child(display_header)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	vbox.add_child(mode_row)

	var mode_lbl := Label.new()
	mode_lbl.text = "Window Mode:"
	mode_lbl.custom_minimum_size = Vector2(115.0, 0.0)
	mode_row.add_child(mode_lbl)

	_win_mode_option = OptionButton.new()
	_win_mode_option.add_item("Windowed", 0)
	_win_mode_option.add_item("Maximized", 1)
	_win_mode_option.add_item("Fullscreen", 2)
	_win_mode_option.add_item("Borderless", 3)
	_win_mode_option.selected = 1
	_win_mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_mode_option.focus_mode = Control.FOCUS_NONE
	_win_mode_option.item_selected.connect(func(_idx: int) -> void: _apply_display_settings())
	mode_row.add_child(_win_mode_option)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	vbox.add_child(res_row)

	var res_lbl := Label.new()
	res_lbl.text = "Resolution:"
	res_lbl.custom_minimum_size = Vector2(115.0, 0.0)
	res_row.add_child(res_lbl)

	_res_option = OptionButton.new()
	for r in RESOLUTIONS:
		_res_option.add_item("%dx%d" % [r.x, r.y])
	_res_option.selected = 1
	_res_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_option.focus_mode = Control.FOCUS_NONE
	_res_option.item_selected.connect(func(_idx: int) -> void: _apply_display_settings())
	res_row.add_child(_res_option)

	var display_toggles := HBoxContainer.new()
	display_toggles.add_theme_constant_override("separation", 18)
	vbox.add_child(display_toggles)

	_vsync_toggle = CheckButton.new()
	_vsync_toggle.text = "V-Sync"
	_vsync_toggle.button_pressed = true
	_vsync_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vsync_toggle.focus_mode = Control.FOCUS_NONE
	_vsync_toggle.toggled.connect(func(_on: bool) -> void: _apply_display_settings())
	display_toggles.add_child(_vsync_toggle)

	_hdr_toggle = CheckButton.new()
	_hdr_toggle.text = "HDR"
	_hdr_toggle.button_pressed = _is_hdr_supported()
	_hdr_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hdr_toggle.focus_mode = Control.FOCUS_NONE
	_hdr_toggle.toggled.connect(func(_on: bool) -> void: _apply_display_settings())
	display_toggles.add_child(_hdr_toggle)

	_telemetry_toggle = CheckButton.new()
	_telemetry_toggle.text = "Telemetry (F3)"
	_telemetry_toggle.button_pressed = _telemetry_hud != null and _telemetry_hud.visible
	_telemetry_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_telemetry_toggle.focus_mode = Control.FOCUS_NONE
	_telemetry_toggle.toggled.connect(func(on: bool) -> void:
		if _telemetry_hud != null:
			_telemetry_hud.visible = on
	)
	display_toggles.add_child(_telemetry_toggle)

	vbox.add_child(HSeparator.new())

	# Audio section
	var audio_header := Label.new()
	audio_header.text = "AUDIO"
	audio_header.add_theme_color_override("font_color", Color(0.55, 0.95, 0.45))
	vbox.add_child(audio_header)

	var audio_toggles := HBoxContainer.new()
	audio_toggles.add_theme_constant_override("separation", 18)
	vbox.add_child(audio_toggles)

	_music_toggle = CheckButton.new()
	_music_toggle.text = "Music"
	_music_toggle.button_pressed = true
	_music_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_toggle.focus_mode = Control.FOCUS_NONE
	_music_toggle.toggled.connect(func(_on: bool) -> void: _apply_audio_settings())
	audio_toggles.add_child(_music_toggle)

	_sfx_toggle = CheckButton.new()
	_sfx_toggle.text = "SFX (Lasers / Explosions)"
	_sfx_toggle.button_pressed = true
	_sfx_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_toggle.focus_mode = Control.FOCUS_NONE
	_sfx_toggle.toggled.connect(func(_on: bool) -> void: _apply_audio_settings())
	audio_toggles.add_child(_sfx_toggle)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 10)
	vbox.add_child(vol_row)

	var vol_lbl := Label.new()
	vol_lbl.text = "Volume:"
	vol_row.add_child(vol_lbl)

	_music_vol_slider = HSlider.new()
	_music_vol_slider.min_value = 0
	_music_vol_slider.max_value = 100
	_music_vol_slider.step = 5
	_music_vol_slider.value = 55
	_music_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_vol_slider.focus_mode = Control.FOCUS_NONE
	_music_vol_slider.value_changed.connect(func(_v: float) -> void: _apply_audio_settings())
	vol_row.add_child(_music_vol_slider)

	_music_vol_lbl = Label.new()
	_music_vol_lbl.text = "55%"
	_music_vol_lbl.custom_minimum_size = Vector2(40.0, 0.0)
	_music_vol_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vol_row.add_child(_music_vol_lbl)

	var credit_row := HBoxContainer.new()
	credit_row.add_theme_constant_override("separation", 4)
	vbox.add_child(credit_row)

	var music_prefix := Label.new()
	music_prefix.text = "Music by"
	music_prefix.add_theme_font_size_override("font_size", 11)
	music_prefix.add_theme_color_override("font_color", Color(0.62, 0.72, 0.85))
	credit_row.add_child(music_prefix)

	var author_link := LinkButton.new()
	author_link.text = "Synthaurion"
	author_link.uri = "https://soundcloud.com/synthaurion"
	author_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	author_link.focus_mode = Control.FOCUS_NONE
	author_link.add_theme_font_size_override("font_size", 11)
	author_link.add_theme_color_override("font_color", Color(0.388, 0.867, 0.918))
	author_link.add_theme_color_override("font_hover_color", Color(0.65, 0.98, 1.0))
	credit_row.add_child(author_link)

	var track_link := LinkButton.new()
	track_link.text = "(Jamendo, CC BY / BY-SA 3.0)"
	track_link.uri = "https://www.jamendo.com/artist/363117/synthaurion"
	track_link.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	track_link.focus_mode = Control.FOCUS_NONE
	track_link.add_theme_font_size_override("font_size", 11)
	track_link.add_theme_color_override("font_color", Color(0.62, 0.72, 0.85))
	track_link.add_theme_color_override("font_hover_color", Color(0.85, 0.94, 1.0))
	credit_row.add_child(track_link)

	var assets_row := HBoxContainer.new()
	assets_row.add_theme_constant_override("separation", 4)
	vbox.add_child(assets_row)

	var assets_prefix := Label.new()
	assets_prefix.text = "3D & SFX (CC0):"
	assets_prefix.add_theme_font_size_override("font_size", 11)
	assets_prefix.add_theme_color_override("font_color", Color(0.62, 0.72, 0.85))
	assets_row.add_child(assets_prefix)

	var kenney_space := LinkButton.new()
	kenney_space.text = "Kenney Space Kit"
	kenney_space.uri = "https://kenney.nl/assets/space-kit"
	kenney_space.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	kenney_space.focus_mode = Control.FOCUS_NONE
	kenney_space.add_theme_font_size_override("font_size", 11)
	kenney_space.add_theme_color_override("font_color", Color(0.388, 0.867, 0.918))
	kenney_space.add_theme_color_override("font_hover_color", Color(0.65, 0.98, 1.0))
	assets_row.add_child(kenney_space)

	var assets_sep := Label.new()
	assets_sep.text = "•"
	assets_sep.add_theme_font_size_override("font_size", 11)
	assets_sep.add_theme_color_override("font_color", Color(0.62, 0.72, 0.85))
	assets_row.add_child(assets_sep)

	var kenney_sfx := LinkButton.new()
	kenney_sfx.text = "Sci-Fi Sounds"
	kenney_sfx.uri = "https://kenney.nl/assets/sci-fi-sounds"
	kenney_sfx.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	kenney_sfx.focus_mode = Control.FOCUS_NONE
	kenney_sfx.add_theme_font_size_override("font_size", 11)
	kenney_sfx.add_theme_color_override("font_color", Color(0.388, 0.867, 0.918))
	kenney_sfx.add_theme_color_override("font_hover_color", Color(0.65, 0.98, 1.0))
	assets_row.add_child(kenney_sfx)

	outer_vb.add_child(HSeparator.new())

	_menu_status_lbl = Label.new()
	_menu_status_lbl.text = "Status: Disconnected"
	_menu_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_status_lbl.add_theme_color_override("font_color", Color(0.8, 0.88, 1.0))
	outer_vb.add_child(_menu_status_lbl)

	var resume_btn := Button.new()
	resume_btn.text = "Close Menu (Esc)"
	resume_btn.focus_mode = Control.FOCUS_NONE
	resume_btn.pressed.connect(func() -> void: _set_menu_visible(false))
	outer_vb.add_child(resume_btn)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		var typing_text := focus_owner is LineEdit or focus_owner is TextEdit
		if event.keycode == KEY_ESCAPE:
			if _telemetry_hud != null and _telemetry_hud.visible and not _menu_overlay.visible:
				_telemetry_hud.toggle_panel()
				if _telemetry_toggle != null:
					_telemetry_toggle.set_pressed_no_signal(_telemetry_hud.visible)
				_set_flight_capture(_can_fly_chase())
			else:
				_set_menu_visible(not _menu_overlay.visible)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F3 or (event.keycode == KEY_QUOTELEFT and not typing_text):
			if _telemetry_hud != null:
				_telemetry_hud.toggle_panel()
				if _telemetry_toggle != null:
					_telemetry_toggle.set_pressed_no_signal(_telemetry_hud.visible)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_V and not typing_text and not _menu_overlay.visible:
			_cockpit_view = not _cockpit_view
			if _can_fly_chase():
				_set_flight_capture(true)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_M and not typing_text and not _menu_overlay.visible:
			if _match_speed:
				_match_speed = false
			else:
				if _locked_target_id < 0 or not _is_ship_alive(_locked_target_id):
					_lock_target_under_reticle()
				if _locked_target_id >= 0:
					_match_speed = true
					_cruise_throttle = 0.0
					_full_stop_timer = 0.0
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_T and not typing_text and not _menu_overlay.visible:
			_lock_target_under_reticle()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_G and not typing_text and not _menu_overlay.visible:
			_try_fire_player_missile()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_TAB and not typing_text and not _menu_overlay.visible:
			_cycle_locked_target()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_BACKSPACE and not typing_text and not _menu_overlay.visible:
			_cruise_throttle = 0.0
			_match_speed = false
			_full_stop_timer = 0.65
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			_win_mode_option.selected = 1 if _win_mode_option.selected >= 2 else 2
			_apply_display_settings()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _can_fly_chase():
			_vjoy += event.relative * _mouse_sensitivity
			var max_r := FlightHudScript.VJOY_MAX_RADIUS
			if _vjoy.length() > max_r:
				_vjoy = _vjoy.normalized() * max_r
			return

	if not _menu_overlay.visible and _last_connected and not _player_dead:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_match_speed = false
				_full_stop_timer = 0.0
				_cruise_throttle = clampf(_cruise_throttle + 0.15, -0.4, 1.0)
				return
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_match_speed = false
				_full_stop_timer = 0.0
				_cruise_throttle = clampf(_cruise_throttle - 0.15, -0.4, 1.0)
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_vjoy = Vector2.ZERO
				return
			if event.button_index == MOUSE_BUTTON_MIDDLE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					_try_fire_player_missile()
					get_viewport().set_input_as_handled()
				return
			if event.button_index == MOUSE_BUTTON_LEFT:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					_set_flight_capture(true)
					get_viewport().set_input_as_handled()
					return
				_try_fire_player_laser()


func _can_fly_chase() -> bool:
	return _last_connected and not _player_dead and not _menu_overlay.visible


func _set_flight_capture(captured: bool) -> void:
	if captured and _can_fly_chase():
		_vjoy = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_vjoy = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _client != null:
			if _client.has_method("set_move_override"):
				_client.call("set_move_override", 0.0, 0.0)
			if _client.has_method("set_fire_input"):
				_client.call("set_fire_input", false)
			if _client.has_method("set_boost_input"):
				_client.call("set_boost_input", false)


func _set_menu_visible(show_menu: bool) -> void:
	_menu_overlay.visible = show_menu
	_set_music_mode("menu" if show_menu else "gameplay")
	if show_menu:
		_set_flight_capture(false)
	else:
		get_viewport().gui_release_focus()
		if _can_fly_chase():
			_set_flight_capture(true)
	if _client != null:
		_client.set("input_enabled", (not show_menu) and (not _player_dead))


func _end_session_visuals() -> void:
	_clear_ships()
	_set_flight_capture(false)
	if _server_ghost != null:
		_server_ghost.visible = false
	if _aoi_ring != null:
		_aoi_ring.visible = false


func _disconnect_client() -> void:
	if _client != null and _client.has_method("disconnect_from_server"):
		_client.call("disconnect_from_server")
	_connecting = false
	_last_connected = false
	_reconnect_started_ms = 0
	if _connect_btn != null:
		_connect_btn.text = "Connect"
	_end_session_visuals()
	if _telemetry_hud != null:
		_telemetry_hud.log_event("Disconnected")


func _show_connection_error(msg: String) -> void:
	if _error_banner != null:
		_error_banner.text = msg
		_error_banner.visible = not msg.is_empty()


func _format_connection_error(status: String, during_connect: bool) -> String:
	if status == "Disconnected":
		if during_connect:
			return "Server not responding (connection timed out). Check IP:Port and server status."
		return "Disconnected from server."
	if status.find("RulesMismatch") != -1:
		return "%s — server and client run incompatible game versions." % status
	return status


func _start_connect(addr: String) -> bool:
	if _client == null:
		return false
	if _connecting or bool(_client.call("is_connected_to_server")):
		_disconnect_client()
	_show_connection_error("")
	_save_config()
	_apply_bot_settings()
	if _client.call("connect_to", addr):
		_gameplay_track_idx = randi() % GAMEPLAY_MUSIC_PATHS.size()
		_gameplay_track_pos = 0.0
		_connecting = true
		_connect_btn.text = "Cancel"
		return true
	var status := str(_client.call("get_status_text"))
	_show_connection_error(_format_connection_error(status, true))
	_set_menu_visible(true)
	return false


func _on_connect_pressed() -> void:
	if _client == null:
		return
	if _connecting or bool(_client.call("is_connected_to_server")):
		_disconnect_client()
		_show_connection_error("")
		return
	var addr := _addr_edit.text.strip_edges()
	if addr.is_empty():
		_menu_status_lbl.text = "Enter Host:Port or IP:Port (e.g. faded-banshee-grove.maxc.gg:7782)"
		return
	_start_connect(addr)


func _on_reconnect_requested() -> void:
	# Demonstrates fast session teardown + re-handshake against the authoritative server.
	if _client == null:
		return
	var addr := _addr_edit.text.strip_edges()
	if addr.is_empty():
		addr = DEFAULT_ADDR
	if _connecting or bool(_client.call("is_connected_to_server")):
		_disconnect_client()
	_reconnect_started_ms = Time.get_ticks_msec()
	if _telemetry_hud != null:
		_telemetry_hud.log_event("Reconnecting to %s..." % addr)
	_start_connect(addr)


func _on_matchmake_pressed() -> void:
	# Calls the PopGun matchmaker HTTP API (`POST /matchmake`, `crates/matchmaker/src/http.rs`)
	# to allocate a regional game server, then connects `PopgunClient` to the returned endpoint.
	if _matchmake_http == null or _client == null:
		return
	var base := _matchmaker_edit.text.strip_edges().trim_suffix("/")
	if base.is_empty():
		_menu_status_lbl.text = "Enter Matchmaker URL (e.g. http://127.0.0.1:8080)"
		return
	_save_config()
	_matchmake_btn.disabled = true
	_menu_status_lbl.text = "Status: Matchmaking via %s..." % base
	if _telemetry_hud != null:
		_telemetry_hud.log_event("POST %s/matchmake" % base)
	var payload := JSON.stringify({
		"rules": "space",
		"max_players": 64,
		"pings": [{"region": "eu-central", "rtt_ms": 25}],
	})
	var err := _matchmake_http.request(
		base + "/matchmake",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		payload
	)
	if err != OK:
		_matchmake_btn.disabled = false
		_menu_status_lbl.text = "Matchmake request error: %d" % err
		if _telemetry_hud != null:
			_telemetry_hud.log_event("Matchmake error: %d" % err)


func _on_matchmake_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	_matchmake_btn.disabled = false
	if result != HTTPRequest.RESULT_SUCCESS:
		var msg := "Matchmaker unreachable (err %d)" % result
		_menu_status_lbl.text = msg
		if _telemetry_hud != null:
			_telemetry_hud.log_event(msg)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if response_code == 200 and parsed is Dictionary:
		var endpoint := str(parsed.get("endpoint", "")).strip_edges()
		var region := str(parsed.get("region", "?"))
		var warm := bool(parsed.get("from_warm_pool", false))
		if endpoint.is_empty():
			_menu_status_lbl.text = "Matchmaker returned empty endpoint"
			return
		_addr_edit.text = endpoint
		_save_config()
		if _telemetry_hud != null:
			_telemetry_hud.log_event(
				"Allocated %s (%s%s)" % [endpoint, region, ", warm" if warm else ""]
			)
		_start_connect(endpoint)
	elif response_code == 503:
		_menu_status_lbl.text = "Matchmaker: no server capacity (503)"
		if _telemetry_hud != null:
			_telemetry_hud.log_event("Matchmake 503: no_capacity")
	else:
		var detail := ""
		if parsed is Dictionary and parsed.has("error"):
			detail = ": " + str(parsed["error"])
		_menu_status_lbl.text = "Matchmake failed (HTTP %d%s)" % [response_code, detail]
		if _telemetry_hud != null:
			_telemetry_hud.log_event("Matchmake HTTP %d%s" % [response_code, detail])


func _is_hdr_supported() -> bool:
	if DisplayServer.has_method("window_is_hdr_output_supported"):
		return bool(DisplayServer.call("window_is_hdr_output_supported"))
	return false


func _apply_display_settings() -> void:
	var mode_idx := _win_mode_option.selected
	_res_option.disabled = (mode_idx != 0)
	var embedded := Engine.has_method("is_embedded_in_editor") and bool(Engine.call("is_embedded_in_editor"))
	if not embedded:
		match mode_idx:
			0:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				var res: Vector2i = RESOLUTIONS[clampi(_res_option.selected, 0, RESOLUTIONS.size() - 1)]
				var screen := DisplayServer.window_get_current_screen()
				var usable := DisplayServer.screen_get_usable_rect(screen)
				var target := Vector2i(mini(res.x, usable.size.x), mini(res.y, usable.size.y))
				DisplayServer.window_set_size(target)
				DisplayServer.window_set_position(usable.position + (usable.size - target) / 2)
			1:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
			2:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			3:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

	var vsync_mode := (
		DisplayServer.VSYNC_ENABLED if _vsync_toggle.button_pressed else DisplayServer.VSYNC_DISABLED
	)
	DisplayServer.window_set_vsync_mode(vsync_mode)

	var hdr := _hdr_toggle.button_pressed
	var win := get_window()
	if win != null:
		win.use_hdr_2d = hdr
	if DisplayServer.has_method("window_set_hdr_output_enabled"):
		DisplayServer.call("window_set_hdr_output_enabled", hdr)
	if _env != null:
		_env.tonemap_mode = Environment.TONE_MAPPER_ACES
		_env.tonemap_exposure = 0.85
		_env.tonemap_white = 6.0
		if hdr:
			_env.glow_intensity = 0.80
			_env.glow_bloom = 0.18
			_env.glow_hdr_threshold = 1.05
		else:
			_env.glow_intensity = 0.65
			_env.glow_bloom = 0.14
			_env.glow_hdr_threshold = 1.05

	_save_config()


func _apply_audio_settings() -> void:
	if _loading_config:
		return
	var enabled := _music_toggle.button_pressed
	var pct := int(_music_vol_slider.value)
	_music_vol_lbl.text = "%d%%" % pct
	_music_vol_slider.editable = enabled
	if _music_player != null:
		if enabled and pct > 0 and _music_player.stream != null:
			_music_player.volume_db = linear_to_db(float(pct) / 100.0)
			if not _music_player.playing:
				_music_player.play()
		else:
			if _music_player.playing:
				_music_player.stop()
	if _audio != null:
		_audio.set_mix(float(pct) / 100.0, _sfx_toggle.button_pressed if _sfx_toggle != null else true)
	_save_config()


func _apply_bot_settings() -> void:
	if _loading_config:
		return
	var enabled := _bots_toggle.button_pressed
	var count := int(_bots_slider.value)
	var diff := _diff_option.selected
	_bots_count_lbl.text = str(count)
	_bots_slider.editable = enabled
	_diff_option.disabled = not enabled
	if _client != null:
		if _client.has_method("set_player_name") and _player_name_edit != null:
			_client.call("set_player_name", _player_name_edit.text.strip_edges())
		_client.call("configure_bots", enabled, count, diff)
	_save_config()


func _process(delta: float) -> void:
	_poll_launch_url()
	_fire_timer = maxf(0.0, _fire_timer - delta)
	_weapon_flash_timer = maxf(0.0, _weapon_flash_timer - delta)
	_overdrive_timer = maxf(0.0, _overdrive_timer - delta)
	_pickup_banner_timer = maxf(0.0, _pickup_banner_timer - delta)
	_cam_shake = maxf(0.0, _cam_shake - delta * 2.5)
	_shield_flash = maxf(0.0, _shield_flash - delta * 3.2)
	_damage_flash = maxf(0.0, _damage_flash - delta * 2.8)
	_pending_local_damage = maxf(0.0, _pending_local_damage - delta * 8.0)
	if _shield_vignette != null:
		_shield_vignette.color = Color(0.20, 0.86, 1.0, 0.0 if _cockpit_view else _shield_flash * 0.24)
	if _damage_vignette != null:
		_damage_vignette.color = Color(1.0, 0.1, 0.18, 0.0 if _cockpit_view else _damage_flash * 0.32)

	if _spawn_invuln > 0.0:
		_spawn_invuln = maxf(0.0, _spawn_invuln - delta)
	if _hit_iframe > 0.0:
		_hit_iframe = maxf(0.0, _hit_iframe - delta)

	if _player_dead:
		_respawn_timer = maxf(0.0, _respawn_timer - delta)
		if _respawn_banner != null:
			_respawn_banner.visible = true
			if _respawn_timer > 0.0:
				_respawn_banner.text = "SHIP DESTROYED\nRespawning in %.1fs..." % _respawn_timer
			else:
				_respawn_player()
	else:
		# Energy Shield regenerates after SHIELD_REGEN_DELAY; Hull never auto-regenerates.
		_shield_regen_delay_timer = maxf(0.0, _shield_regen_delay_timer - delta)
		if _shield_regen_delay_timer <= 0.0 and _player_shield_f < float(PLAYER_MAX_SHIELD):
			_player_shield_f = minf(float(PLAYER_MAX_SHIELD), _player_shield_f + SHIELD_REGEN_RATE * delta)
			var new_shd := int(round(_player_shield_f))
			if new_shd != _player_shield:
				_player_shield = new_shd
				_update_hp_hud()

	if _client != null:
		var status: String = _client.call("get_status_text")
		var connected: bool = _client.call("is_connected_to_server")
		var still_connecting: bool = (
			bool(_client.call("is_connecting"))
			if _client.has_method("is_connecting")
			else status.begins_with("Connecting")
		)
		var pname := _player_name_edit.text.strip_edges() if _player_name_edit != null else ""
		_hud_status_lbl.text = ("%s  |  %s" % [pname, status]) if not pname.is_empty() else status
		_menu_status_lbl.text = "Status: " + status
		if connected != _last_connected:
			_last_connected = connected
			_connecting = false
			_connect_btn.text = "Disconnect" if connected else "Connect"
			if connected:
				_show_connection_error("")
				if _telemetry_hud != null:
					if _reconnect_started_ms > 0:
						var elapsed := Time.get_ticks_msec() - _reconnect_started_ms
						_telemetry_hud.log_event("Reconnected in %d ms" % elapsed)
						_reconnect_started_ms = 0
					else:
						_telemetry_hud.log_event("Connected (%s)" % _addr_edit.text.strip_edges())
				_player_shield = PLAYER_MAX_SHIELD
				_player_shield_f = float(PLAYER_MAX_SHIELD)
				_player_hp = PLAYER_MAX_HP
				_player_hp_f = float(PLAYER_MAX_HP)
				_last_server_shield = float(PLAYER_MAX_SHIELD)
				_last_server_hp = float(PLAYER_MAX_HP)
				_pending_local_damage = 0.0
				_player_dead = false
				_respawn_timer = 0.0
				_spawn_invuln = SPAWN_INVULN_TIME
				_hit_iframe = 0.0
				_shield_regen_delay_timer = 0.0
				if _respawn_banner != null:
					_respawn_banner.visible = false
				_update_hp_hud()
				_set_menu_visible(false)
			else:
				_reconnect_started_ms = 0
				if _telemetry_hud != null:
					_telemetry_hud.log_event("Disconnected (%s)" % status)
				_end_session_visuals()
				_show_connection_error(_format_connection_error(status, false))
				_set_menu_visible(true)
		elif _connecting and not connected and not still_connecting:
			_connecting = false
			_reconnect_started_ms = 0
			_connect_btn.text = "Connect"
			if _telemetry_hud != null:
				_telemetry_hud.log_event("Connect failed (%s)" % status)
			_end_session_visuals()
			_show_connection_error(_format_connection_error(status, true))
			_set_menu_visible(true)
		# Poll authoritative snapshot entities + live netcode telemetry from `PopgunClient`.
		var entities: Array = _client.call("get_entities")
		_update_mouse_controls(connected, delta)
		_sync_ships(entities, delta)
		var bot_count: int = _client.call("get_bot_count")
		var tick: int = _client.call("get_snapshot_tick")
		var view_tag := "Chase" if _cockpit_view else "Cockpit"
		var match_tag := "  |  [M] MATCH" if _match_speed else ""
		var bonus_tag := ""
		if _pickup_banner_timer > 0.0:
			bonus_tag = "  |  " + _pickup_banner_text
		elif _overdrive_timer > 0.0:
			bonus_tag = "  |  OVERDRIVE %.1fs" % _overdrive_timer
		_hud_stats_lbl.text = (
			"Ships: %d  |  Bots: %d  |  K/D: %d/%d  |  [V] %s%s%s"
			% [entities.size(), bot_count, _kills, _deaths, view_tag, match_tag, bonus_tag]
		)
		if _hud_flight_panel != null:
			_hud_flight_panel.visible = (not _cockpit_view) and connected and not _menu_overlay.visible
		if _resume_flight_btn != null:
			_resume_flight_btn.visible = _can_fly_chase() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		if _telemetry_hud != null and _client.has_method("get_net_stats"):
			var stats: Dictionary = _client.call("get_net_stats")
			_telemetry_hud.update_stats(stats, _own_lerp_delta_m, delta)

		var chase_ready := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		var firing := (
			Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			or Input.is_physical_key_pressed(KEY_F)
		)
		var can_fire := (
			not _menu_overlay.visible
			and chase_ready
			and not _player_dead
			and connected
			and firing
		)
		if _client.has_method("set_fire_input"):
			_client.call("set_fire_input", can_fire)
		if _client.has_method("set_missile_input") and not _missile_fired_this_frame:
			_client.call("set_missile_input", false)
		_missile_fired_this_frame = false
		if can_fire:
			_try_fire_player_laser()

		if connected:
			_step_bot_fire(delta)

	_step_missiles(delta)
	_step_lasers(delta)
	_step_sparks(delta)
	_update_camera(delta)
	if _audio != null:
		var engine_on := _last_connected and not _menu_overlay.visible and not _player_dead
		var own_vel := Vector3.ZERO
		var own_spd := 0.0
		var own_pos := Vector3.ZERO
		var has_own := false
		for id in _ships.keys():
			if bool(_ships[id]["is_own"]):
				own_vel = _ships[id].get("vel", Vector3.ZERO) as Vector3
				own_spd = own_vel.length()
				own_pos = _ships[id]["pos"] as Vector3
				has_own = true
				break
		if has_own and engine_on and _space_arena != null:
			var impact := _space_arena.check_collision_impact(own_pos, _prev_own_vel, own_vel, delta)
			if impact > 0.0:
				_audio.play_collision(impact)
				_cam_shake = minf(1.1, _cam_shake + clampf(impact / 260.0, 0.14, 0.85))
			var trig := _space_arena.check_player_triggers(own_pos)
			if bool(trig.get("overdrive", false)):
				_overdrive_timer = 6.0
				_pickup_banner_text = "OVERDRIVE GATE — 2x FIRE RATE!"
				_pickup_banner_timer = 3.0
				_audio.play_hit(0.75)
			if bool(trig.get("repair", false)):
				var max_hull := _last_server_hp if _last_connected else float(PLAYER_MAX_HP)
				_player_shield_f = minf(float(PLAYER_MAX_SHIELD), _player_shield_f + 50.0)
				_player_shield = int(round(_player_shield_f))
				_player_hp_f = minf(max_hull, _player_hp_f + 35.0)
				_player_hp = int(round(_player_hp_f))
				_update_hp_hud()
				_pickup_banner_text = "REPAIR BEACON — +50 SHIELD / +35 HULL"
				_pickup_banner_timer = 3.0
				_audio.play_shield_hit(0.75)
		_prev_own_vel = own_vel if has_own else Vector3.ZERO
		if _oob_banner != null:
			if has_own and engine_on and own_pos.length() > ARENA_BOUNDARY_RADIUS:
				_oob_timer = minf(OUT_OF_BOUNDS_LIMIT, _oob_timer + delta)
				var rem := maxf(0.0, OUT_OF_BOUNDS_LIMIT - _oob_timer)
				_oob_banner.visible = true
				_oob_banner.text = "WARNING: LEAVING ARENA — RETURN TO SECTOR\nSELF-DESTRUCT IN %.1fs" % rem
				var pulse := 0.65 + 0.35 * sin(float(Time.get_ticks_msec()) * 0.012)
				_oob_banner.modulate = Color(1.0, 1.0, 1.0, pulse)
			else:
				_oob_timer = 0.0
				_oob_banner.visible = false
		var thrust_mag := Vector3(_effective_throttle, _ship_strafe, _ship_vertical).length()
		var boosting := engine_on and Input.is_key_pressed(KEY_SHIFT)
		_audio.update_engine(delta, engine_on, own_spd / 220.0, thrust_mag, boosting)


func _build_reticle() -> Node3D:
	var r := Node3D.new()
	var mat := _emissive_mat(Color(0.18, 1.0, 0.62), 2.1)
	var tick_x := BoxMesh.new()
	tick_x.size = Vector3(0.55, 0.04, 0.09)
	var tick_z := BoxMesh.new()
	tick_z.size = Vector3(0.09, 0.04, 0.55)
	_add_part(r, tick_x, mat, Vector3(-0.75, 0.12, 0.0))
	_add_part(r, tick_x, mat, Vector3(0.75, 0.12, 0.0))
	_add_part(r, tick_z, mat, Vector3(0.0, 0.12, -0.75))
	_add_part(r, tick_z, mat, Vector3(0.0, 0.12, 0.75))
	var dot := BoxMesh.new()
	dot.size = Vector3(0.16, 0.04, 0.16)
	_add_part(r, dot, mat, Vector3(0.0, 0.12, 0.0))
	return r


func _update_mouse_controls(connected: bool, delta: float) -> void:
	var active := connected and not _menu_overlay.visible and not _player_dead
	_mouse_aim_valid = false
	if _reticle != null:
		_reticle.visible = false
	if not active or _camera == null:
		_ship_throttle = 0.0
		_effective_throttle = 0.0
		_ship_strafe = 0.0
		_ship_vertical = 0.0
		_turn_yaw_rate = 0.0
		_turn_bank = 0.0
		_update_throttle_hud()
		if _client != null:
			if _client.has_method("set_move_override_3d"):
				_client.call("set_move_override_3d", 0.0, 0.0, 0.0)
			elif _client.has_method("set_move_override"):
				_client.call("set_move_override", 0.0, 0.0)
		return

	if _client == null or not _client.has_method("set_move_override"):
		return

	var own_ship: Dictionary = {}
	for id in _ships.keys():
		if bool(_ships[id]["is_own"]):
			own_ship = _ships[id]
			break
	if own_ship.is_empty():
		if _client.has_method("set_move_override_3d"):
			_client.call("set_move_override_3d", 0.0, 0.0, 0.0)
		else:
			_client.call("set_move_override", 0.0, 0.0)
		return

	var w_held := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var s_held := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var strafe_left := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var strafe_right := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var roll_left := Input.is_key_pressed(KEY_Q)
	var roll_right := Input.is_key_pressed(KEY_E)
	var boost_held := Input.is_key_pressed(KEY_SHIFT)
	var brake_held := Input.is_key_pressed(KEY_B)
	var up_held := Input.is_key_pressed(KEY_SPACE)
	var down_held := Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)

	if _full_stop_timer > 0.0:
		_full_stop_timer = maxf(0.0, _full_stop_timer - delta)
		if w_held or s_held or boost_held:
			_full_stop_timer = 0.0
	var effective_brake := brake_held or _full_stop_timer > 0.0

	# True 6DoF Airplane-style Bank-to-Turn Flight:
	# - Unrestricted 360° local pitch/yaw/roll (full loops, inverted loops, Immelmann, Split-S)
	# - Sideways mouse banks the wings into the turn and carves a smooth sweeping arc
	# - M matches target speed (FreeSpace 2 style), T/Tab lock target, Backspace = Full Stop
	var target_yaw_rate := 0.0
	var target_pitch_rate := 0.0
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var vlen := _vjoy.length()
		var dz := FlightHudScript.VJOY_DEADZONE
		var max_r := FlightHudScript.VJOY_MAX_RADIUS
		if vlen > dz:
			var norm := clampf((vlen - dz) / (max_r - dz), 0.0, 1.0)
			var curve := norm * (0.35 + 0.65 * norm)
			var dir2 := _vjoy / vlen
			var turn_mult := 1.6 if brake_held else 1.0
			target_yaw_rate = -dir2.x * curve * 2.15 * turn_mult
			target_pitch_rate = -dir2.y * curve * 1.95 * turn_mult
	# Couple yaw turn rate and wing bank angle so turns roll smoothly into an arc and level out cleanly.
	_turn_yaw_rate = lerpf(_turn_yaw_rate, target_yaw_rate, minf(1.0, delta * 7.5))
	if absf(_turn_yaw_rate) < 0.0005 and target_yaw_rate == 0.0:
		_turn_yaw_rate = 0.0
	_turn_pitch_rate = lerpf(_turn_pitch_rate, target_pitch_rate, minf(1.0, delta * 8.5))
	if absf(_turn_pitch_rate) < 0.0005 and target_pitch_rate == 0.0:
		_turn_pitch_rate = 0.0
	_turn_bank = clampf(_turn_yaw_rate * 0.46, -0.88, 0.88)
	var yaw_rate := _turn_yaw_rate
	var pitch_rate := _turn_pitch_rate
	# Rotate around local ship axes — no pitch clamp, no gimbal lock, full 3D loops & inverted flight.
	if absf(yaw_rate) > 1e-5:
		_ship_basis = _ship_basis.rotated(_ship_basis.y, yaw_rate * delta)
	if absf(pitch_rate) > 1e-5:
		_ship_basis = _ship_basis.rotated(_ship_basis.x, pitch_rate * delta)
	if roll_left or roll_right:
		var manual_roll := (1.0 if roll_left else 0.0) - (1.0 if roll_right else 0.0)
		_ship_basis = _ship_basis.rotated(_ship_basis.z, manual_roll * 2.4 * delta)
	_ship_basis = _ship_basis.orthonormalized()

	var strafe_target := (1.0 if strafe_right else 0.0) - (1.0 if strafe_left else 0.0)
	var roll_input := (1.0 if strafe_left else 0.0) - (1.0 if strafe_right else 0.0)
	if roll_input != 0.0:
		_visual_roll += roll_input * 4.4 * delta
	else:
		# Smoothly finish the 360° roll to the nearest level angle when keys are released
		var nearest_level := roundf(_visual_roll / TAU) * TAU
		_visual_roll = move_toward(_visual_roll, nearest_level, delta * 3.8)
		if absf(_visual_roll - nearest_level) < 0.001:
			_visual_roll = 0.0

	var fwd3 := -_ship_basis.z
	var right3 := _ship_basis.x
	var up3 := _ship_basis.y
	var fwd := Vector2(fwd3.x, fwd3.z).normalized() if Vector2(fwd3.x, fwd3.z).length() > 0.001 else Vector2(0.0, -1.0)

	var vertical_target := (1.0 if up_held else 0.0) - (1.0 if down_held else 0.0)
	_ship_strafe = move_toward(_ship_strafe, strafe_target, delta * 8.0)
	_ship_vertical = move_toward(_ship_vertical, vertical_target, delta * 8.0)

	var target_sway := Vector2(-yaw_rate * 2.2, pitch_rate * 2.0 + (2.5 if boost_held else 0.0))
	_cockpit_sway = _cockpit_sway.lerp(target_sway, minf(1.0, delta * 6.0))

	if effective_brake:
		_cruise_throttle = 0.0
		_match_speed = false
		_ship_throttle = 0.0
	elif boost_held:
		_cruise_throttle = 0.0
		_match_speed = false
		_ship_throttle = move_toward(_ship_throttle, 1.0, delta * 6.0)
	elif w_held and not s_held:
		_cruise_throttle = 0.0
		_match_speed = false
		_ship_throttle = move_toward(_ship_throttle, 0.85, delta * 4.5)
	elif s_held and not w_held:
		_cruise_throttle = 0.0
		_match_speed = false
		if _ship_throttle > 0.0:
			_ship_throttle = maxf(0.0, _ship_throttle - delta * 5.0)
		else:
			_ship_throttle = move_toward(_ship_throttle, -0.55, delta * 3.0)
	elif _match_speed:
		if _is_ship_alive(_locked_target_id):
			var target_ship: Dictionary = _ships[_locked_target_id]
			var target_spd := (target_ship.get("vel", Vector3.ZERO) as Vector3).length()
			var own_fwd_spd := (own_ship.get("vel", Vector3.ZERO) as Vector3).dot(fwd3)
			var spd_err := target_spd - own_fwd_spd
			_ship_throttle = clampf(spd_err / 40.0, -0.65, 1.0)
		else:
			_match_speed = false
			_ship_throttle = 0.0
	else:
		_ship_throttle = move_toward(_ship_throttle, _cruise_throttle, delta * 2.4)

	var effective_throttle := _ship_throttle
	var maneuver_mag := maxf(absf(_turn_bank) / 0.45, absf(pitch_rate) / 1.25)
	if not effective_brake and not s_held and _ship_throttle >= -0.01 and maneuver_mag > 0.10:
		var arc_thrust := clampf((maneuver_mag - 0.10) / 0.90, 0.0, 1.0) * 0.62
		effective_throttle = maxf(effective_throttle, arc_thrust)
	_effective_throttle = effective_throttle
	_update_throttle_hud()
	# Banked wings generate inward centripetal lift so the ship carves a crisp airplane arc.
	var bank_carve := -sin(_turn_bank) * maxf(effective_throttle, 0.0) * 0.24
	var move_vec := fwd3 * effective_throttle + right3 * (_ship_strafe * 0.9 + bank_carve) + up3 * (_ship_vertical * 0.9)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()
	if _client.has_method("set_move_override_3d"):
		_client.call("set_move_override_3d", move_vec.x, move_vec.y, move_vec.z)
	else:
		_client.call("set_move_override", move_vec.x, move_vec.z)
	if _client.has_method("set_boost_input"):
		_client.call("set_boost_input", boost_held)
	if _client.has_method("set_drift_input"):
		_client.call("set_drift_input", false)
	if _client.has_method("set_aim_override"):
		_client.call("set_aim_override", fwd.x, fwd.y)


func _update_throttle_hud() -> void:
	if _hud_throttle_bar == null or _hud_throttle_lbl == null:
		return
	var pct := int(round(_effective_throttle * 100.0))
	_hud_throttle_bar.value = pct
	if _match_speed:
		_hud_throttle_lbl.text = "MATCH %d%%" % pct
		_hud_throttle_lbl.add_theme_color_override("font_color", Color(0.388, 0.867, 0.918))
	else:
		_hud_throttle_lbl.text = "THROTTLE %d%%" % pct
		_hud_throttle_lbl.remove_theme_color_override("font_color")


func _is_ship_alive(entity_id: int) -> bool:
	if not _ships.has(entity_id):
		return false
	var s: Dictionary = _ships[entity_id]
	return (not bool(s.get("is_own", false))) and bool(s.get("alive", true))


func _lock_target_under_reticle() -> void:
	if _camera == null:
		return
	var cam_pos := _camera.global_position
	var cam_fwd := -_camera.global_transform.basis.z
	var best_id := -1
	var best_score := -INF
	for id in _ships.keys():
		var eid := int(id)
		if not _is_ship_alive(eid):
			continue
		var to_t: Vector3 = (_ships[eid]["pos"] as Vector3) - cam_pos
		var d := to_t.length()
		if d < 0.01:
			continue
		var align := cam_fwd.dot(to_t / d) # 1.0 dead center, -1.0 behind
		var score := align * 1000.0 - d * 0.25
		if score > best_score:
			best_score = score
			best_id = eid
	_locked_target_id = best_id


func _cycle_locked_target() -> void:
	var alive_ids: Array[int] = []
	for id in _ships.keys():
		var eid := int(id)
		if _is_ship_alive(eid):
			alive_ids.append(eid)
	if alive_ids.is_empty():
		_locked_target_id = -1
		_match_speed = false
		return
	alive_ids.sort()
	var cur := alive_ids.find(_locked_target_id)
	_locked_target_id = alive_ids[(cur + 1) % alive_ids.size()]


static func _apply_shield_hull_damage(shield_f: float, hp_f: float, amount: float) -> Dictionary:
	var dmg := maxf(0.0, amount)
	var absorbed := minf(shield_f, dmg)
	var new_shd := maxf(0.0, shield_f - absorbed)
	var hull_dmg := maxf(0.0, dmg - absorbed)
	var new_hp := maxf(0.0, hp_f - hull_dmg)
	return {
		"shield": new_shd,
		"hp": new_hp,
		"shield_absorbed": absorbed,
		"hull_damage": hull_dmg,
		"shield_broke": shield_f > 0.0 and new_shd <= 0.0,
	}


func _update_hp_hud() -> void:
	if _hud_shield_bar != null and _hud_shield_lbl != null:
		_hud_shield_bar.value = _player_shield
		_hud_shield_lbl.text = "SHLD %d / %d" % [_player_shield, PLAYER_MAX_SHIELD]
		var shd_col := Color(0.28, 0.86, 1.0) if _player_shield > 0 else Color(1.0, 0.776, 0.42)
		_hud_shield_lbl.add_theme_color_override("font_color", shd_col)
	if _hud_hp_bar == null or _hud_hp_lbl == null:
		return
	_hud_hp_bar.value = _player_hp
	_hud_hp_lbl.text = "HULL %d / %d" % [_player_hp, PLAYER_MAX_HP]
	var col := Color(0.325, 0.965, 0.769) # #53F6C4
	if _player_hp <= 30:
		col = Color(1.0, 0.51, 0.494) # #FF827E
	elif _player_hp <= 60:
		col = Color(1.0, 0.776, 0.42) # #FFC66B
	_hud_hp_lbl.add_theme_color_override("font_color", col)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_corner_radius_all(3)
	_hud_hp_bar.add_theme_stylebox_override("fill", fill)


func _damage_player(amount: float, hit_pos: Vector3, from_server := false) -> void:
	if _player_dead or (not from_server and (_spawn_invuln > 0.0 or _hit_iframe > 0.0)):
		return
	var res := _apply_shield_hull_damage(_player_shield_f, _player_hp_f, amount)
	_player_shield_f = float(res["shield"])
	_player_shield = int(round(_player_shield_f))
	_player_hp_f = float(res["hp"])
	_player_hp = int(round(_player_hp_f))
	if not from_server:
		_hit_iframe = HIT_IFRAME_TIME
		_pending_local_damage += amount
	_shield_regen_delay_timer = SHIELD_REGEN_DELAY

	var hull_dmg := float(res["hull_damage"])
	var shield_broke := bool(res["shield_broke"])
	if shield_broke:
		_shield_flash = 0.95
		_pickup_banner_text = "SHIELDS DOWN — HULL EXPOSED!"
		_pickup_banner_timer = 2.2
	if hull_dmg > 0.0:
		_damage_flash = 0.85
		_cam_shake = minf(0.85, _cam_shake + 0.30)
		if _audio != null and not from_server:
			_audio.play_hit(0.90, 0.08)
	else:
		_shield_flash = maxf(_shield_flash, 0.72)
		_cam_shake = minf(0.55, _cam_shake + 0.16)
		if _audio != null and not from_server:
			_audio.play_shield_hit(0.85, 0.08)

	_update_hp_hud()
	if _player_hp <= 0:
		_player_dead = true
		_respawn_timer = RESPAWN_DELAY
		_deaths += 1
		if _client != null:
			_client.set("input_enabled", false)
		for id in _ships.keys():
			if bool(_ships[id]["is_own"]):
				(_ships[id]["node"] as Node3D).visible = false
				hit_pos = _ships[id]["pos"]
				break
		_spawn_explosion(hit_pos, Color(0.15, 1.0, 0.6))
		if _audio != null:
			_audio.play_explosion(1.15, 0.05)
		_cam_shake = 1.1


func _respawn_player() -> void:
	_player_dead = false
	_player_shield = PLAYER_MAX_SHIELD
	_player_shield_f = float(PLAYER_MAX_SHIELD)
	_player_hp = PLAYER_MAX_HP
	_player_hp_f = float(PLAYER_MAX_HP)
	_last_server_shield = float(PLAYER_MAX_SHIELD)
	_last_server_hp = float(PLAYER_MAX_HP)
	_pending_local_damage = 0.0
	_spawn_invuln = SPAWN_INVULN_TIME
	_hit_iframe = 0.0
	_shield_regen_delay_timer = 0.0
	_missile_sys.reset_on_respawn()
	if _respawn_banner != null:
		_respawn_banner.visible = false
	for id in _ships.keys():
		if bool(_ships[id]["is_own"]):
			(_ships[id]["node"] as Node3D).visible = true
			break
	if _client != null:
		_client.set("input_enabled", not _menu_overlay.visible)
	_update_hp_hud()


func _sync_ships(entities: Array, delta: float) -> void:
	var present := {}
	for e in entities:
		var id: int = int(e["id"])
		present[id] = true
		var tx := float(e["x"])
		var ty := float(e.get("y", 0.0))
		var tz := float(e["z"])
		var is_own := bool(e["is_own"])
		var is_bot := bool(e["is_bot"])
		var server_shield: float = float(e.get("shield", PLAYER_MAX_SHIELD if is_own else BOT_MAX_SHIELD))
		var server_hp: int = int(e.get("hp", PLAYER_MAX_HP if is_own else BOT_MAX_HP))
		var server_alive: bool = bool(e.get("alive", true))
		var target_pos := Vector3(tx, ty, tz)

		if not _ships.has(id):
			var ship_node := _create_ship_node(is_own, is_bot, id)
			ship_node.position = target_pos
			ship_node.visible = server_alive
			_ships_root.add_child(ship_node)
			var shd_fill: MeshInstance3D = null
			var hp_fill: MeshInstance3D = null
			var hp_root: Node3D = null
			if not is_own:
				var bar := _create_enemy_hp_bar()
				ship_node.add_child(bar["root"])
				hp_root = bar["root"]
				shd_fill = bar["shield_fill"]
				hp_fill = bar["fill"]
			_ships[id] = {
				"node": ship_node,
				"pos": target_pos,
				"vel": Vector3.ZERO,
				"yaw": 0.0,
				"pitch": 0.0,
				"bank": 0.0,
				"is_own": is_own,
				"is_bot": is_bot,
				"flash": 0.0,
				"shield_f": server_shield,
				"shield": int(round(server_shield)),
				"shield_regen_timer": 0.0,
				"hp": server_hp,
				"last_srv_shield": server_shield,
				"last_srv_hp": float(server_hp),
				"pending_client_dmg": 0.0,
				"bot_burst_shots": 0,
				"bot_burst_cool": 0.0,
				"alive": server_alive,
				"hit_by_player": false,
				"dead_timer": 0.0 if server_alive else BOT_RESPAWN_DELAY,
				"hp_root": hp_root,
				"shd_fill": shd_fill,
				"hp_fill": hp_fill,
			}
			if is_own:
				_player_shield_f = server_shield
				_player_shield = int(round(server_shield))
				_player_hp = server_hp
				_player_hp_f = float(server_hp)
				_last_server_shield = server_shield
				_last_server_hp = float(server_hp)
				_pending_local_damage = 0.0
				_player_dead = not server_alive
				_update_hp_hud()
			else:
				_update_enemy_hp_bar(_ships[id])
		else:
			var s: Dictionary = _ships[id]
			var prev: Vector3 = s["pos"]
			var step_vec := target_pos - prev
			var dx := step_vec.x
			var dy := step_vec.y
			var dz := step_vec.z
			var teleported := step_vec.length() > 120.0
			var new_pos := target_pos if teleported else prev.lerp(target_pos, minf(1.0, delta * 18.0))
			var inst_vel := Vector3.ZERO if teleported else ((new_pos - prev) / maxf(delta, 0.001))
			var prev_vel: Vector3 = s.get("vel", Vector3.ZERO)
			var vel := Vector3.ZERO if teleported else prev_vel.lerp(inst_vel, minf(1.0, delta * 8.0))
			var yaw: float = s["yaw"]
			var pitch: float = float(s.get("pitch", 0.0))
			var target_bank := 0.0
			if not is_own:
				# Orient enemy/remote fighters smoothly along their 3D velocity vector so they
				# bank, pitch, climb, and dive naturally instead of hovering like side-locked turrets.
				var vel_spd := vel.length()
				var look_vec := vel if vel_spd >= 10.0 else Vector3.ZERO
				var look_horiz := Vector2(look_vec.x, look_vec.z).length()
				if look_horiz > 0.5:
					var desired_yaw := atan2(-look_vec.x, -look_vec.z)
					var diff_yaw := wrapf(desired_yaw - yaw, -PI, PI)
					yaw = wrapf(yaw + diff_yaw * minf(1.0, delta * 7.5), -PI, PI)
					var desired_pitch := clampf(atan2(look_vec.y, look_horiz), -0.95, 0.95)
					pitch = lerpf(pitch, desired_pitch, minf(1.0, delta * 6.5))
					target_bank = clampf(-diff_yaw * 1.65, -0.95, 0.95)
			var diff_bank := wrapf(target_bank - float(s["bank"]), -PI, PI)
			var bank := wrapf(float(s["bank"]) + diff_bank * minf(1.0, delta * 10.0), -PI, PI)
			s["pos"] = new_pos
			s["vel"] = vel
			s["yaw"] = yaw
			s["pitch"] = pitch
			s["bank"] = bank
			s["is_own"] = is_own
			s["is_bot"] = is_bot
			s["flash"] = maxf(0.0, float(s["flash"]) - delta * 4.0)

			var node: Node3D = s["node"]
			node.position = new_pos
			var scale_bump := 1.35 * (1.0 + float(s["flash"]) * 0.14)
			if is_own:
				node.basis = _ship_basis.rotated(_ship_basis.z, _visual_roll + _turn_bank).scaled(Vector3.ONE * scale_bump)
			else:
				node.rotation = Vector3(pitch, yaw, bank)
				node.scale = Vector3.ONE * scale_bump
			if is_own:
				if not server_alive and not _player_dead:
					_player_dead = true
					_deaths += 1
					_player_shield = 0
					_player_shield_f = 0.0
					_player_hp = 0
					_player_hp_f = 0.0
					_last_server_shield = 0.0
					_last_server_hp = 0.0
					_respawn_timer = RESPAWN_DELAY
					_damage_flash = 1.0
					_spawn_explosion(prev, Color(0.2, 0.9, 1.0))
					if _audio != null:
						_audio.play_explosion(1.15, 0.05)
					_cam_shake = 1.1
					if _client != null:
						_client.set("input_enabled", false)
					_update_hp_hud()
				elif server_alive and _player_dead:
					_respawn_player()
					_player_shield_f = server_shield
					_player_shield = int(round(server_shield))
					_player_hp = server_hp
					_player_hp_f = float(server_hp)
					_last_server_shield = server_shield
					_last_server_hp = float(server_hp)
					_update_hp_hud()
				elif server_alive:
					var srv_shd_drop := maxf(0.0, _last_server_shield - server_shield)
					var srv_hp_drop := maxf(0.0, _last_server_hp - float(server_hp))
					var raw_drop := srv_shd_drop + srv_hp_drop
					_last_server_shield = server_shield
					_last_server_hp = float(server_hp)
					if raw_drop > 0.05:
						var credited := minf(_pending_local_damage, raw_drop)
						_pending_local_damage = maxf(0.0, _pending_local_damage - credited)
						var after_credit := raw_drop - credited
						var client_excess := maxf(0.0, _player_shield_f - server_shield) + maxf(0.0, _player_hp_f - float(server_hp))
						var net_drop := minf(after_credit, client_excess)
						if net_drop > 0.5:
							if _audio != null:
								if _space_arena != null and _space_arena.is_near_obstacle(new_pos):
									if _space_arena.try_consume_collision_sfx():
										_audio.play_collision(net_drop * 8.0 + 60.0)
								elif _player_shield_f > net_drop:
									_audio.play_shield_hit(0.90, 0.08)
								else:
									_audio.play_hit(0.95, 0.08)
							_damage_player(net_drop, new_pos, true)
				s["shield_f"] = _player_shield_f
				s["shield"] = _player_shield
				s["hp"] = _player_hp
				s["alive"] = not _player_dead
				if _player_dead or _cockpit_view:
					node.visible = false
				elif _spawn_invuln > 0.0:
					node.visible = (int(_spawn_invuln * 14.0) % 2) == 0
				else:
					node.visible = true
				# Update debug visualizers directly.
				_own_lerp_delta_m = target_pos.distance_to(new_pos)
				if _server_ghost != null:
					_server_ghost.position = target_pos
					_server_ghost.rotation = Vector3(0.0, yaw, 0.0)
					_server_ghost.visible = _show_server_ghost and not _player_dead
				if _aoi_ring != null:
					_aoi_ring.position = Vector3(new_pos.x, 0.06, new_pos.z)
					_aoi_ring.visible = _show_aoi_ring and not _player_dead
			else:
				s["pending_client_dmg"] = maxf(0.0, float(s.get("pending_client_dmg", 0.0)) - delta * 8.0)
				var was_alive := bool(s["alive"])
				if not was_alive:
					var dt_dead := maxf(0.0, float(s.get("dead_timer", 0.0)) - delta)
					s["dead_timer"] = dt_dead
					if dt_dead <= 0.0 and server_alive:
						s["alive"] = true
						s["shield_f"] = float(BOT_MAX_SHIELD)
						s["shield"] = BOT_MAX_SHIELD
						s["shield_regen_timer"] = 0.0
						s["hp"] = server_hp
						s["last_srv_shield"] = server_shield
						s["last_srv_hp"] = float(server_hp)
						s["pending_client_dmg"] = 0.0
						s["hit_by_player"] = false
						node.visible = true
					else:
						node.visible = false
				elif not server_alive:
					_kill_enemy_ship(s, prev)
				else:
					# Enemy shield regeneration after SHIELD_REGEN_DELAY; hull never auto-regenerates.
					var rtimer := maxf(0.0, float(s.get("shield_regen_timer", 0.0)) - delta)
					s["shield_regen_timer"] = rtimer
					if rtimer <= 0.0 and float(s.get("shield_f", float(BOT_MAX_SHIELD))) < float(BOT_MAX_SHIELD):
						var next_shd := minf(float(BOT_MAX_SHIELD), float(s["shield_f"]) + SHIELD_REGEN_RATE * delta)
						s["shield_f"] = next_shd
						s["shield"] = int(round(next_shd))
					var srv_shd_drop := maxf(0.0, float(s.get("last_srv_shield", server_shield)) - server_shield)
					var srv_hp_drop := maxf(0.0, float(s.get("last_srv_hp", float(server_hp))) - float(server_hp))
					var raw_drop := srv_shd_drop + srv_hp_drop
					s["last_srv_shield"] = server_shield
					s["last_srv_hp"] = float(server_hp)
					if raw_drop > 0.05:
						var pend := float(s.get("pending_client_dmg", 0.0))
						var cred := minf(pend, raw_drop)
						s["pending_client_dmg"] = maxf(0.0, pend - cred)
						var after_cred := raw_drop - cred
						var client_excess := maxf(0.0, float(s["shield_f"]) - server_shield) + maxf(0.0, float(s["hp"]) - float(server_hp))
						var net_drop := minf(after_cred, client_excess)
						if net_drop > 0.5:
							var dmg_res := _apply_shield_hull_damage(float(s["shield_f"]), float(s["hp"]), net_drop)
							s["shield_f"] = float(dmg_res["shield"])
							s["shield"] = int(round(float(s["shield_f"])))
							s["hp"] = int(round(float(dmg_res["hp"])))
							s["shield_regen_timer"] = SHIELD_REGEN_DELAY
							if int(s["hp"]) <= 0:
								_kill_enemy_ship(s, prev)
					node.visible = bool(s["alive"])
				_update_enemy_hp_bar(s)

	for id in _ships.keys():
		if not present.has(id):
			var node: Node3D = _ships[id]["node"]
			node.queue_free()
			_ships.erase(id)


func _clear_ships() -> void:
	for id in _ships.keys():
		_ships[id]["node"].queue_free()
	_ships.clear()
	_missile_sys.clear_all()


func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_thruster_trail(parent: Node3D, pos: Vector3, mat: Material) -> void:
	var trail := CPUParticles3D.new()
	trail.position = pos
	trail.amount = 18
	trail.lifetime = 0.34
	trail.direction = Vector3(0.0, 0.0, 1.0)
	trail.spread = 8.0
	trail.gravity = Vector3.ZERO
	trail.initial_velocity_min = 3.5
	trail.initial_velocity_max = 6.5
	trail.scale_amount_min = 0.16
	trail.scale_amount_max = 0.03
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(0.18, 0.14, 0.24)
	p_mesh.material = mat
	trail.mesh = p_mesh
	parent.add_child(trail)


func _load_ship_glb(model_key: String) -> Node3D:
	if _ship_model_cache.has(model_key):
		var cached: Variant = _ship_model_cache[model_key]
		if cached is PackedScene:
			var inst := (cached as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
		elif cached is Node3D:
			return (cached as Node3D).duplicate()
	var path := "res://addons/popgun/demo/models/%s.glb" % model_key
	if ResourceLoader.exists(path):
		var packed := ResourceLoader.load(path)
		if packed is PackedScene:
			_ship_model_cache[model_key] = packed
			var inst := (packed as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
	if not FileAccess.file_exists(path):
		push_warning("PopGun demo: missing ship asset " + path)
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_warning("PopGun demo: failed to parse %s (err %d)" % [path, err])
		return null
	var scene := doc.generate_scene(state)
	if scene is Node3D:
		_ship_model_cache[model_key] = scene
		return (scene as Node3D).duplicate()
	return null


func _rebuild_own_ship_visual() -> void:
	for id in _ships.keys():
		var s: Dictionary = _ships[id]
		if bool(s["is_own"]):
			var old_node: Node3D = s["node"]
			var xform := old_node.transform
			var vis := old_node.visible
			old_node.queue_free()
			var new_node := _create_ship_node(true, false, int(id))
			new_node.transform = xform
			new_node.visible = vis
			_ships_root.add_child(new_node)
			s["node"] = new_node
			return


func _create_ship_node(is_own: bool, is_bot: bool, seed_id: int) -> Node3D:
	var root := Node3D.new()
	var model_key: String
	var engine_col: Color
	if is_own:
		var ship_idx := _ship_option.selected if _ship_option != null else 0
		model_key = PLAYER_SHIP_MODELS[clampi(ship_idx, 0, PLAYER_SHIP_MODELS.size() - 1)]
		engine_col = Color(0.15, 1.0, 0.65)
	elif is_bot:
		model_key = BOT_SHIP_MODELS[absi(seed_id) % BOT_SHIP_MODELS.size()]
		engine_col = Color(1.0, 0.46, 0.12)
	else:
		model_key = "vanguard_ally"
		engine_col = Color(0.25, 0.85, 1.0)

	var model := _load_ship_glb(model_key)
	if model != null:
		root.add_child(model)
	else:
		var fallback := BoxMesh.new()
		fallback.size = Vector3(1.2, 0.35, 2.2)
		_add_part(root, fallback, _emissive_mat(engine_col, 1.2), Vector3.ZERO)

	var thruster_mat := _emissive_mat(engine_col, 2.2)
	var exhausts: Array = SHIP_EXHAUSTS.get(model_key, [Vector3(-0.36, 0.01, 1.35), Vector3(0.36, 0.01, 1.35)])
	for ex_pos in exhausts:
		_add_thruster_trail(root, ex_pos as Vector3, thruster_mat)

	root.scale = Vector3.ONE * 1.35
	return root


func _try_fire_player_laser() -> void:
	if _fire_timer > 0.0 or _player_dead:
		return
	for id in _ships.keys():
		var s: Dictionary = _ships[id]
		if bool(s["is_own"]):
			var overdrive := _overdrive_timer > 0.0
			_fire_timer = FIRE_COOLDOWN * (0.5 if overdrive else 1.0)
			_weapon_flash_timer = 0.10
			if _client != null and _client.has_method("set_fire_input"):
				_client.call("set_fire_input", true)
			var fwd := -_ship_basis.z
			var right := _ship_basis.x
			var up := _ship_basis.y
			var hull_basis := _ship_basis.rotated(_ship_basis.z, _visual_roll + _turn_bank)
			var muzzle_right := hull_basis.x
			var muzzle_up := hull_basis.y
			# Slight Freelancer-style gimbal assist toward the virtual cursor
			var gx := clampf(_vjoy.x / FlightHudScript.VJOY_MAX_RADIUS, -1.0, 1.0) * 0.16
			var gy := -clampf(_vjoy.y / FlightHudScript.VJOY_MAX_RADIUS, -1.0, 1.0) * 0.12
			var aim_dir := (fwd + right * gx + up * gy).normalized()
			var base_vel: Vector3 = s.get("vel", Vector3.ZERO)
			var fwd_speed := maxf(0.0, base_vel.dot(aim_dir))
			var bolt_vel := aim_dir * (LASER_SPEED + fwd_speed)
			var v_off := -0.55 if _cockpit_view else 0.0
			var w_off := 1.15 if _cockpit_view else 0.75
			var f_off := 5.2 if _cockpit_view else 3.2
			var bolt_col := Color(1.0, 0.88, 0.25) if overdrive else Color(0.2, 1.0, 0.72)
			for side in [-w_off, w_off]:
				_spawn_laser(s["pos"] + fwd * f_off + muzzle_right * side + muzzle_up * v_off, bolt_vel, id, bolt_col, true)
			if _audio != null:
				_audio.play_laser_player()
			_cam_shake = minf(0.22, _cam_shake + 0.04)
			return


func _create_enemy_hp_bar() -> Dictionary:
	var bar_root := Node3D.new()
	bar_root.position = Vector3(0.0, 1.42, 0.0)
	bar_root.visible = false

	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(2.0, 0.28, 0.14)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color(0.06, 0.08, 0.14, 0.9)
	var bg := MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	bg.position = Vector3(0.0, 0.06, 0.0)
	bar_root.add_child(bg)

	var shd_mesh := BoxMesh.new()
	shd_mesh.size = Vector3(1.9, 0.09, 0.17)
	var shd_fill := MeshInstance3D.new()
	shd_fill.mesh = shd_mesh
	shd_fill.material_override = _emissive_mat(Color(0.24, 0.88, 1.0), 2.2)
	shd_fill.position = Vector3(0.0, 0.13, 0.0)
	bar_root.add_child(shd_fill)

	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(1.9, 0.11, 0.17)
	var fill := MeshInstance3D.new()
	fill.mesh = fill_mesh
	fill.material_override = _emissive_mat(Color(1.0, 0.25, 0.35), 2.0)
	fill.position = Vector3(0.0, -0.01, 0.0)
	bar_root.add_child(fill)

	return {"root": bar_root, "shield_fill": shd_fill, "fill": fill}


func _update_enemy_hp_bar(s: Dictionary) -> void:
	var hp_root: Node3D = s["hp_root"]
	var shd_fill: MeshInstance3D = s.get("shd_fill", null)
	var hp_fill: MeshInstance3D = s["hp_fill"]
	if hp_root == null or hp_fill == null:
		return
	var shd := float(s.get("shield_f", float(BOT_MAX_SHIELD)))
	var hp := int(s["hp"])
	if (shd >= float(BOT_MAX_SHIELD) - 0.5 and hp >= BOT_MAX_HP) or not bool(s.get("alive", true)):
		hp_root.visible = false
		return
	hp_root.visible = true
	if shd_fill != null:
		if shd <= 0.25:
			shd_fill.visible = false
		else:
			shd_fill.visible = true
			var s_ratio := clampf(shd / float(BOT_MAX_SHIELD), 0.04, 1.0)
			shd_fill.scale = Vector3(s_ratio, 1.0, 1.0)
			shd_fill.position.x = -(1.0 - s_ratio) * 0.95
	var ratio := clampf(float(hp) / float(BOT_MAX_HP), 0.05, 1.0)
	hp_fill.scale = Vector3(ratio, 1.0, 1.0)
	hp_fill.position.x = -(1.0 - ratio) * 0.95


func _kill_enemy_ship(s: Dictionary, pos: Vector3) -> void:
	s["alive"] = false
	s["shield_f"] = 0.0
	s["shield"] = 0
	s["hp"] = 0
	s["dead_timer"] = BOT_RESPAWN_DELAY
	(s["node"] as Node3D).visible = false
	if bool(s["hit_by_player"]):
		_kills += 1
		s["hit_by_player"] = false
	_spawn_explosion(pos, Color(1.0, 0.45, 0.15))
	if _audio != null:
		_audio.play_explosion(0.95, 0.08)
	_cam_shake = minf(0.75, _cam_shake + 0.35)
	_update_enemy_hp_bar(s)


func _damage_enemy_ship(s: Dictionary, amount: float, hit_pos: Vector3, by_player: bool) -> void:
	if not bool(s.get("alive", true)):
		return
	if by_player:
		s["hit_by_player"] = true
	s["pending_client_dmg"] = float(s.get("pending_client_dmg", 0.0)) + amount
	s["shield_regen_timer"] = SHIELD_REGEN_DELAY
	var res := _apply_shield_hull_damage(float(s.get("shield_f", float(BOT_MAX_SHIELD))), float(s["hp"]), amount)
	s["shield_f"] = float(res["shield"])
	s["shield"] = int(round(float(s["shield_f"])))
	s["hp"] = int(round(float(res["hp"])))
	var hull_dmg := float(res["hull_damage"])
	if bool(res["shield_broke"]):
		_spawn_hit_burst(hit_pos, Color(0.25, 0.92, 1.0))
	if hull_dmg > 0.0:
		if _audio != null:
			_audio.play_hit(0.78 if by_player else 0.35, 0.10)
	else:
		_spawn_hit_burst(hit_pos, Color(0.24, 0.88, 1.0))
		if _audio != null:
			_audio.play_shield_hit(0.75 if by_player else 0.35, 0.10)
	if int(s["hp"]) <= 0:
		_kill_enemy_ship(s, s["pos"])
	else:
		_update_enemy_hp_bar(s)


func _step_bot_fire(delta: float) -> void:
	for id in _ships.keys():
		var sb: Dictionary = _ships[id]
		if bool(sb.get("is_bot", false)):
			sb["bot_burst_cool"] = maxf(0.0, float(sb.get("bot_burst_cool", 0.0)) - delta)

	_bot_fire_timer -= delta
	if _bot_fire_timer > 0.0:
		return
	var diff := 1
	if _diff_option != null:
		diff = clampi(_diff_option.selected, 0, 2)
	var cadence_min := 0.40 if diff == 1 else (0.75 if diff == 0 else 0.22)
	var cadence_max := 0.72 if diff == 1 else (1.25 if diff == 0 else 0.45)
	var max_range := 190.0 if diff == 1 else (140.0 if diff == 0 else 240.0)
	var fire_cos := 0.60 if diff == 1 else (0.68 if diff == 0 else 0.52)
	var max_burst := 4 if diff == 1 else (3 if diff == 0 else 5)
	var cool_min := 2.4 if diff == 1 else (2.6 if diff == 0 else 2.2)
	var cool_max := 2.9 if diff == 1 else (3.2 if diff == 0 else 2.6)
	var spread := 0.045 if diff == 1 else (0.085 if diff == 0 else 0.022)
	_bot_fire_timer = randf_range(cadence_min, cadence_max)

	if _player_dead:
		return
	var own_pos := Vector3.ZERO
	var own_vel := Vector3.ZERO
	var has_own := false
	for pid in _ships.keys():
		if bool(_ships[pid]["is_own"]):
			own_pos = _ships[pid]["pos"]
			own_vel = _ships[pid].get("vel", Vector3.ZERO)
			has_own = true
			break
	if not has_own:
		return

	var ready_bots: Array = []
	for id in _ships.keys():
		var s: Dictionary = _ships[id]
		if not bool(s["is_bot"]) or not bool(s.get("alive", true)):
			continue
		if float(s.get("bot_burst_cool", 0.0)) > 0.0:
			continue
		var syaw := float(s["yaw"])
		var spitch := float(s.get("pitch", 0.0))
		var cp := cos(spitch)
		var fwd := Vector3(-sin(syaw) * cp, sin(spitch), -cos(syaw) * cp).normalized()
		var delta_vec: Vector3 = own_pos - s["pos"]
		var dist := delta_vec.length()
		if dist > 8.0 and dist < max_range:
			var to_player := delta_vec / dist
			if fwd.dot(to_player) >= fire_cos:
				ready_bots.append({"id": id, "pos": s["pos"], "vel": s.get("vel", Vector3.ZERO), "dist": dist})

	if ready_bots.is_empty():
		return
	var pick: Dictionary = ready_bots[randi() % ready_bots.size()]
	var pick_ship: Dictionary = _ships[pick["id"]]
	var shots_fired := int(pick_ship.get("bot_burst_shots", 0)) + 1
	if shots_fired >= max_burst:
		pick_ship["bot_burst_shots"] = 0
		pick_ship["bot_burst_cool"] = randf_range(cool_min, cool_max)
	else:
		pick_ship["bot_burst_shots"] = shots_fired
	var bolt_speed := LASER_SPEED * 0.68
	var t_hit := float(pick["dist"]) / bolt_speed
	var lead_target := own_pos + own_vel * minf(t_hit, 0.9)
	var aim_dir := (lead_target - (pick["pos"] as Vector3)).normalized()
	aim_dir = (aim_dir + Vector3(
		randf_range(-spread, spread),
		randf_range(-spread, spread),
		randf_range(-spread, spread),
	)).normalized()
	var right := aim_dir.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT
	var bolt_vel := aim_dir * bolt_speed
	for side in [-0.65, 0.65]:
		_spawn_laser((pick["pos"] as Vector3) + aim_dir * 2.2 + right * side, bolt_vel, int(pick["id"]), Color(1.0, 0.18, 0.45), false)
	if _audio != null:
		_audio.play_laser_bot()


func _spawn_laser(origin: Vector3, vel: Vector3, owner_id: int, col: Color, from_player: bool) -> void:
	var dir := vel.normalized() if vel.length_squared() > 0.001 else Vector3(0.0, 0.0, -1.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.11, 0.11, 4.8) if from_player else Vector3(0.18, 0.18, 5.2)
	var bolt := MeshInstance3D.new()
	bolt.mesh = mesh
	bolt.material_override = _emissive_mat(col, 2.6 if from_player else 3.2)
	_fx_root.add_child(bolt)
	var up_ref := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	bolt.look_at_from_position(origin, origin + dir * 10.0, up_ref)
	_lasers.append({
		"node": bolt,
		"pos": origin,
		"vel": vel,
		"owner": owner_id,
		"from_player": from_player,
		"life": LASER_LIFETIME,
		"col": col,
	})


func _step_lasers(delta: float) -> void:
	var diff := 1
	if _diff_option != null:
		diff = clampi(_diff_option.selected, 0, 2)
	var bot_dmg := 12 if diff == 1 else (8 if diff == 0 else 16)
	var i := _lasers.size() - 1
	while i >= 0:
		var l: Dictionary = _lasers[i]
		l["life"] = float(l["life"]) - delta
		var prev_pos: Vector3 = l["pos"]
		var pos: Vector3 = prev_pos + l["vel"] * delta
		var seg_end := pos
		var obs_hit: Variant = null
		if _space_arena != null:
			obs_hit = _space_arena.raycast_obstacle(prev_pos, pos)
			if obs_hit is Vector3:
				seg_end = obs_hit
		l["pos"] = seg_end
		l["node"].position = seg_end

		var hit := false
		for id in _ships.keys():
			if id == int(l["owner"]):
				continue
			var s: Dictionary = _ships[id]
			if bool(s["is_own"]) and _player_dead:
				continue
			if not bool(s["is_own"]) and not bool(s.get("alive", true)):
				continue
			var hit_r := 3.4 if bool(s["is_own"]) else (HIT_RADIUS + 0.5)
			var closest := Geometry3D.get_closest_point_to_segment(s["pos"], prev_pos, seg_end)
			if closest.distance_to(s["pos"]) <= hit_r:
				hit = true
				s["flash"] = 1.0
				_spawn_hit_burst(closest, l["col"])
				if bool(s["is_own"]):
					_damage_player(float(bot_dmg), closest, false)
				elif bool(l["from_player"]):
					_hits += 1
					_cam_shake = minf(0.45, _cam_shake + 0.14)
					_damage_enemy_ship(s, float(PLAYER_LASER_DAMAGE), closest, true)
				else:
					if float(s.get("shield_f", 0.0)) > 0.0:
						_spawn_hit_burst(closest, Color(0.24, 0.88, 1.0))
						if _audio != null:
							_audio.play_shield_hit(0.35, 0.12)
					elif _audio != null:
						_audio.play_hit(0.35, 0.12)
				break

		if not hit and obs_hit is Vector3:
			hit = true
			_spawn_hit_burst(obs_hit as Vector3, l["col"])

		if hit or float(l["life"]) <= 0.0:
			l["node"].queue_free()
			_lasers.remove_at(i)
		i -= 1


func _spawn_explosion(pos: Vector3, col: Color) -> void:
	var fire := CPUParticles3D.new()
	fire.position = pos
	fire.one_shot = true
	fire.explosiveness = 0.98
	fire.amount = 42
	fire.lifetime = 0.75
	fire.spread = 180.0
	fire.gravity = Vector3.ZERO
	fire.initial_velocity_min = 6.0
	fire.initial_velocity_max = 22.0
	fire.scale_amount_min = 0.45
	fire.scale_amount_max = 0.05
	var fm := BoxMesh.new()
	fm.size = Vector3(0.55, 0.55, 0.55)
	fm.material = _emissive_mat(col, 3.0)
	fire.mesh = fm
	fire.emitting = true
	_fx_root.add_child(fire)
	_sparks.append({"node": fire, "life": 0.9})

	var core := CPUParticles3D.new()
	core.position = pos
	core.one_shot = true
	core.explosiveness = 1.0
	core.amount = 20
	core.lifetime = 0.45
	core.spread = 180.0
	core.gravity = Vector3.ZERO
	core.initial_velocity_min = 2.0
	core.initial_velocity_max = 11.0
	var cm := BoxMesh.new()
	cm.size = Vector3(0.7, 0.7, 0.7)
	cm.material = _emissive_mat(Color(1.0, 0.85, 0.45), 3.4)
	core.mesh = cm
	core.emitting = true
	_fx_root.add_child(core)
	_sparks.append({"node": core, "life": 0.6})


func _spawn_hit_burst(pos: Vector3, col: Color) -> void:
	var burst := CPUParticles3D.new()
	burst.position = pos
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = 14
	burst.lifetime = 0.32
	burst.spread = 180.0
	burst.gravity = Vector3.ZERO
	burst.initial_velocity_min = 6.0
	burst.initial_velocity_max = 15.0
	burst.scale_amount_min = 0.35
	burst.scale_amount_max = 0.05
	var pm := BoxMesh.new()
	pm.size = Vector3(0.14, 0.14, 0.14)
	pm.material = _emissive_mat(col, 2.8)
	burst.mesh = pm
	burst.emitting = true
	_fx_root.add_child(burst)
	_sparks.append({"node": burst, "life": 0.45})


func _step_sparks(delta: float) -> void:
	var i := _sparks.size() - 1
	while i >= 0:
		_sparks[i]["life"] = float(_sparks[i]["life"]) - delta
		if float(_sparks[i]["life"]) <= 0.0:
			_sparks[i]["node"].queue_free()
			_sparks.remove_at(i)
		i -= 1


func _update_camera(delta: float) -> void:
	var own_ship: Dictionary = {}
	for id in _ships.keys():
		if bool(_ships[id]["is_own"]):
			own_ship = _ships[id]
			break

	var fwd := -_ship_basis.z
	var backdrop_yaw := atan2(-fwd.x, -fwd.z) if Vector2(fwd.x, fwd.z).length() > 0.001 else 0.0
	if not own_ship.is_empty():
		var target_pos: Vector3 = own_ship["pos"]
		_cam_target = target_pos
		var right := _ship_basis.x
		var up := _ship_basis.y
		var shake := (
			right * randf_range(-_cam_shake, _cam_shake)
			+ up * randf_range(-_cam_shake * 0.4, _cam_shake * 0.4)
		)
		var boost_fov := 5.5 if Input.is_key_pressed(KEY_SHIFT) else 0.0
		if _cockpit_view:
			var cockpit_basis := _ship_basis.rotated(_ship_basis.z, _visual_roll + _turn_bank)
			_camera.position = target_pos + cockpit_basis.y * 0.42 + fwd * 0.85 + shake * 0.25
			_camera.global_basis = cockpit_basis
			var target_fov := 66.0 + clampf(_effective_throttle, 0.0, 1.0) * 6.0 + boost_fov
			_camera.fov = lerpf(_camera.fov, target_fov, minf(1.0, delta * 7.0))
		else:
			var pullback := clampf(_effective_throttle, -0.35, 1.0) * 2.4
			var lateral := clampf(_ship_strafe, -1.0, 1.0) * 0.55 + _turn_bank * 1.35
			_camera.position = target_pos - fwd * (9.8 + pullback) + right * lateral + up * 2.8 + shake
			var look_point := target_pos + fwd * 36.0 + up * 1.1
			var cam_up := up.rotated(_ship_basis.z, _turn_bank * 0.30)
			var desired_xform := Transform3D(Basis.IDENTITY, _camera.position).looking_at(look_point, cam_up)
			_camera.global_basis = _camera.global_basis.orthonormalized().slerp(desired_xform.basis.orthonormalized(), minf(1.0, delta * 18.0))
			var target_fov := 58.0 + clampf(_effective_throttle, 0.0, 1.0) * 7.5 + boost_fov
			_camera.fov = lerpf(_camera.fov, target_fov, minf(1.0, delta * 6.0))
		_update_flight_hud(own_ship)
	else:
		if _chase_reticle != null:
			_chase_reticle.visible = false
		if _cockpit_view_node != null:
			_cockpit_view_node.visible = false
		_cam_orbit_angle += delta * 0.05
		var sway := sin(_cam_orbit_angle) * 14.0
		_camera.position = Vector3(sway, 6.5, 24.0)
		_camera.look_at(Vector3(sway * 0.25, 4.5, -45.0), Vector3.UP)
		_camera.fov = 58.0
		backdrop_yaw = 0.0

	if _backdrop != null:
		_backdrop.update_backdrop(_camera.position, backdrop_yaw, delta)


func _update_flight_hud(own_ship: Dictionary) -> void:
	if _chase_reticle == null or _camera == null:
		return
	var show_hud := _last_connected and not _menu_overlay.visible and not _player_dead
	_chase_reticle.visible = show_hud
	if _cockpit_view_node != null:
		_cockpit_view_node.visible = show_hud and _cockpit_view
	if not show_hud:
		return

	var vp_size := get_viewport().get_visible_rect().size
	var bottom_safe := 178.0 if _cockpit_view else 68.0
	var own_pos: Vector3 = own_ship["pos"]
	var targets: Array[Dictionary] = []
	var radar_contacts: Array[Dictionary] = []
	var best_lead := Vector2.ZERO
	var best_target_screen := Vector2.ZERO
	var has_lead := false
	var best_idx := -1
	var best_dist := INF
	var best_shield_pct := 0
	var best_hp_pct := 0
	var cam_inv := _camera.global_transform.basis.inverse()
	var ship_inv := _ship_basis.inverse()

	if _locked_target_id >= 0 and not _is_ship_alive(_locked_target_id):
		_locked_target_id = -1
		_match_speed = false
	var manual_lock := _locked_target_id >= 0

	for id in _ships.keys():
		var eid := int(id)
		var s: Dictionary = _ships[eid]
		if bool(s["is_own"]) or not bool(s.get("alive", true)):
			continue
		var epos: Vector3 = s["pos"]
		var dist := own_pos.distance_to(epos)
		var behind := _camera.is_position_behind(epos)
		var screen_pos := Vector2.ZERO
		var on_screen := false
		if not behind:
			screen_pos = _camera.unproject_position(epos)
			on_screen = (
				screen_pos.x >= 28.0
				and screen_pos.x <= vp_size.x - 28.0
				and screen_pos.y >= 66.0
				and screen_pos.y <= vp_size.y - bottom_safe
			)
		var local := cam_inv * (epos - _camera.global_position)
		var edge_dir := Vector2(local.x, -local.y)
		if edge_dir.length_squared() < 0.0001:
			edge_dir = Vector2.UP
		else:
			edge_dir = edge_dir.normalized()
		var shield_frac := clampf(float(s.get("shield_f", float(BOT_MAX_SHIELD))) / float(BOT_MAX_SHIELD), 0.0, 1.0)
		var hp_frac := clampf(float(s.get("hp", BOT_MAX_HP)) / float(BOT_MAX_HP), 0.0, 1.0)
		var idx := targets.size()
		targets.append({
			"pos": screen_pos,
			"on_screen": on_screen,
			"dir": edge_dir,
			"dist": dist,
			"shield_frac": shield_frac,
			"hp_frac": hp_frac,
			"primary": false,
		})
		if dist <= CockpitViewScript.RADAR_RANGE:
			var rloc := ship_inv * (epos - own_pos)
			radar_contacts.append({
				"x": rloc.x,
				"y": rloc.y,
				"z": rloc.z,
				"primary": false,
				"target_idx": idx,
			})
		var is_manual := manual_lock and eid == _locked_target_id
		var pick_auto := (not manual_lock) and on_screen and dist < best_dist and dist < 380.0
		if is_manual or pick_auto:
			best_dist = dist
			best_shield_pct = int(round(shield_frac * 100.0))
			best_hp_pct = int(round(hp_frac * 100.0))
			best_idx = idx
			if on_screen and dist < 420.0:
				var evel: Vector3 = s.get("vel", Vector3.ZERO)
				var lead_world := epos + evel * (dist / LASER_SPEED)
				if not _camera.is_position_behind(lead_world):
					best_lead = _camera.unproject_position(lead_world)
					best_target_screen = screen_pos
					has_lead = true

	if best_idx >= 0:
		targets[best_idx]["primary"] = true
		for c in radar_contacts:
			if int(c["target_idx"]) == best_idx:
				c["primary"] = true
				break

	var paused := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	var target_pos_map: Dictionary = {}
	for id in _ships.keys():
		var s_item: Dictionary = _ships[id]
		if not bool(s_item["is_own"]) and bool(s_item.get("alive", true)):
			target_pos_map[int(id)] = s_item["pos"]
	var missile_hud: Dictionary = _missile_sys.get_hud_state(_camera, vp_size, target_pos_map)
	_chase_reticle.update_hud(_vjoy, paused, targets, has_lead, best_lead, best_target_screen, bottom_safe, missile_hud)

	if _cockpit_view_node != null and _cockpit_view:
		var cockpit_basis := _ship_basis.rotated(_ship_basis.z, _visual_roll + _turn_bank)
		var fwd := -cockpit_basis.z
		var up := cockpit_basis.y
		var ref_up := Vector3.UP - fwd * Vector3.UP.dot(fwd)
		if ref_up.length_squared() > 0.0001:
			ref_up = ref_up.normalized()
			var ref_right := fwd.cross(ref_up).normalized()
			_last_roll_rad = atan2(up.dot(ref_right), up.dot(ref_up))
		var pitch_rad := asin(clampf(fwd.y, -1.0, 1.0))
		var spd := (own_ship.get("vel", Vector3.ZERO) as Vector3).length()
		_cockpit_view_node.update_cockpit({
			"shield": _player_shield,
			"max_shield": PLAYER_MAX_SHIELD,
			"hp": _player_hp,
			"max_hp": PLAYER_MAX_HP,
			"throttle": _effective_throttle,
			"speed": spd,
			"boosting": Input.is_key_pressed(KEY_SHIFT),
			"roll_rad": _last_roll_rad,
			"pitch_rad": pitch_rad,
			"kills": _kills,
			"deaths": _deaths,
			"has_target": best_idx >= 0,
			"target_dist": best_dist if best_idx >= 0 else 0.0,
			"target_shield_pct": best_shield_pct,
			"target_hp_pct": best_hp_pct,
			"weapon_firing": _weapon_flash_timer > 0.0,
			"weapon_ready": _fire_timer <= 0.0,
			"missile_ammo": int(missile_hud.get("ammo", 24)),
			"missile_max_ammo": int(missile_hud.get("max_ammo", 24)),
			"missile_locked": bool(missile_hud.get("locked", false)),
			"missile_reloading": bool(missile_hud.get("reloading", false)),
			"shield_flash": _shield_flash,
			"damage_flash": _damage_flash,
			"contacts": radar_contacts,
			"has_data": true,
			"connected": _last_connected,
			"sway": _cockpit_sway,
		})


func _try_fire_player_missile() -> void:
	if _menu_overlay.visible or _player_dead or not _last_connected:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var own_ship: Dictionary = {}
	for id in _ships.keys():
		if bool(_ships[id]["is_own"]):
			own_ship = _ships[id]
			break
	if own_ship.is_empty():
		return
	var own_pos: Vector3 = own_ship["pos"]
	var own_vel: Vector3 = own_ship.get("vel", Vector3.ZERO)
	var own_fwd := -_ship_basis.z.normalized()
	var own_right := _ship_basis.x.normalized()
	var own_up := _ship_basis.y.normalized()
	if _missile_sys.try_fire(own_pos, own_fwd, own_right, own_up, own_vel, _audio, _fx_root):
		_missile_fired_this_frame = true
		if _client != null and _client.has_method("set_missile_input"):
			_client.call("set_missile_input", true)
		_cam_shake = minf(0.45, _cam_shake + 0.14)


func _step_missiles(delta: float) -> void:
	var own_pos := Vector3.ZERO
	var has_own := false
	var enemies: Array[Dictionary] = []
	var target_positions: Dictionary = {}
	var target_is_bot: Dictionary = {}
	for id in _ships.keys():
		var eid := int(id)
		var s: Dictionary = _ships[eid]
		if bool(s["is_own"]):
			own_pos = s["pos"]
			has_own = true
		elif bool(s.get("alive", true)):
			enemies.append({"id": eid, "pos": s["pos"]})
			target_positions[eid] = s["pos"]
			target_is_bot[eid] = bool(s.get("is_bot", false))

	var can_lock := (
		has_own
		and _last_connected
		and not _menu_overlay.visible
		and not _player_dead
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	)
	var own_fwd := -_ship_basis.z.normalized()
	_missile_sys.update_lock(delta, own_pos, own_fwd, enemies, can_lock, _audio)

	var obstacles: Array = []
	if _space_arena != null and _space_arena.has_method("get_obstacles"):
		obstacles = _space_arena.get_obstacles()
	_missile_sys.step_missiles(delta, target_positions, target_is_bot, obstacles, _fx_root, _on_missile_impact)


func _on_missile_impact(hit_pos: Vector3, hit_id: int, is_bot: bool) -> void:
	_spawn_explosion(hit_pos, Color(1.0, 0.55, 0.18))
	if _audio != null:
		_audio.play_explosion(1.0, 0.06)
	_cam_shake = minf(0.75, _cam_shake + 0.28)
	if hit_id != -1 and is_bot and _ships.has(hit_id):
		var s: Dictionary = _ships[hit_id]
		if bool(s.get("alive", true)):
			_damage_enemy_ship(s, float(MissileSystemScript.MISSILE_DAMAGE), hit_pos, true)


func _wrap_delta(to_val: float, from_val: float, half: float) -> float:
	return fposmod(to_val - from_val + half, 2.0 * half) - half


func _emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col * energy
	return mat


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _build_debug_visualizers() -> void:
	# Server Ghost: translucent cyan hull rendered at raw un-interpolated server snapshot position.
	_server_ghost = MeshInstance3D.new()
	_server_ghost.name = "ServerGhost"
	var ghost_mesh := BoxMesh.new()
	ghost_mesh.size = Vector3(1.5, 0.55, 2.2)
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.2, 1.0, 0.95, 0.32)
	ghost_mesh.material = ghost_mat
	_server_ghost.mesh = ghost_mesh
	_server_ghost.visible = false
	_arena_root.add_child(_server_ghost)

	# Approx. AOI Ring: ground torus illustrating the spatial interest-management radius.
	_aoi_ring = MeshInstance3D.new()
	_aoi_ring.name = "ApproxAoiRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = APPROX_AOI_RADIUS - 0.14
	ring_mesh.outer_radius = APPROX_AOI_RADIUS + 0.14
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.25, 0.85, 1.0, 0.45)
	ring_mesh.material = ring_mat
	_aoi_ring.mesh = ring_mesh
	_aoi_ring.visible = false
	_arena_root.add_child(_aoi_ring)


func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	_loading_config = true
	_player_name_edit.text = str(cfg.get_value("demo", "player_name", ""))
	if _ship_option != null:
		_ship_option.selected = clampi(int(cfg.get_value("demo", "ship_model", 0)), 0, PLAYER_SHIP_MODELS.size() - 1)
	_addr_edit.text = str(cfg.get_value("demo", "server_addr", DEFAULT_ADDR))
	_matchmaker_edit.text = str(cfg.get_value("demo", "matchmaker_url", DEFAULT_MATCHMAKER_URL))
	_bots_toggle.button_pressed = bool(cfg.get_value("demo", "bots_enabled", true))
	_bots_slider.value = int(cfg.get_value("demo", "bots_count", 4))
	_diff_option.selected = clampi(int(cfg.get_value("demo", "bots_difficulty", 1)), 0, 2)
	_win_mode_option.selected = clampi(int(cfg.get_value("demo", "window_mode", 1)), 0, 3)
	_res_option.selected = clampi(int(cfg.get_value("demo", "resolution", 1)), 0, RESOLUTIONS.size() - 1)
	_vsync_toggle.button_pressed = bool(cfg.get_value("demo", "vsync", true))
	_hdr_toggle.button_pressed = bool(cfg.get_value("demo", "hdr", _is_hdr_supported()))
	_music_toggle.button_pressed = bool(cfg.get_value("demo", "music_enabled", true))
	_sfx_toggle.button_pressed = bool(cfg.get_value("demo", "sfx_enabled", true))
	_music_vol_slider.value = clampi(int(cfg.get_value("demo", "music_volume", 55)), 0, 100)
	_loading_config = false


func _save_config() -> void:
	if _loading_config:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("demo", "player_name", _player_name_edit.text.strip_edges())
	if _ship_option != null:
		cfg.set_value("demo", "ship_model", _ship_option.selected)
	cfg.set_value("demo", "server_addr", _addr_edit.text.strip_edges())
	cfg.set_value("demo", "matchmaker_url", _matchmaker_edit.text.strip_edges())
	cfg.set_value("demo", "bots_enabled", _bots_toggle.button_pressed)
	cfg.set_value("demo", "bots_count", int(_bots_slider.value))
	cfg.set_value("demo", "bots_difficulty", _diff_option.selected)
	cfg.set_value("demo", "window_mode", _win_mode_option.selected)
	cfg.set_value("demo", "resolution", _res_option.selected)
	cfg.set_value("demo", "vsync", _vsync_toggle.button_pressed)
	cfg.set_value("demo", "hdr", _hdr_toggle.button_pressed)
	cfg.set_value("demo", "music_enabled", _music_toggle.button_pressed)
	cfg.set_value("demo", "sfx_enabled", _sfx_toggle.button_pressed)
	cfg.set_value("demo", "music_volume", int(_music_vol_slider.value))
	cfg.save(CONFIG_PATH)


