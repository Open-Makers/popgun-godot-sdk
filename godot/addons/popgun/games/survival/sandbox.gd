extends Node3D

## PopGun — New Nassau: Golden Age of Piracy Caribbean voxel sandbox client for `rules-survival`.
##
## Connects to `popgun-survival` (20 Hz authoritative voxel simulation), streams
## 16x128x16 RLE chunks of the bounded Caribbean island (coral reef, turquoise lagoon,
## deep underground caves, shipwreck salvage chests, coconut palms, jungle, central peak & stream), renders
## azure sky + drifting cumulus clouds + outer horizon ocean, hurricane weather,
## 9 fauna/NPC actor kinds, anchored pirate ships, combat, and Second Nassau progression.

const VoxelMesher = preload("res://addons/popgun/games/survival/voxel_mesher.gd")
const NassauMaterials = preload("res://addons/popgun/games/survival/nassau_materials.gd")
const NassauActors = preload("res://addons/popgun/games/survival/nassau_actors.gd")

const BLACKTIDE_MODELS_PATH := "res://addons/popgun/games/fps/blacktide_models.gd"
const PIRATE_CREW_GLB_PATH := "res://addons/popgun/games/fps/models/pirate_crew.glb"
const OCEAN_SFX_PATH := "res://addons/popgun/games/fps/audio/sfx/ocean.wav"

const ITEM_CUTLASS := NassauActors.ITEM_CUTLASS
const ITEM_FLINTLOCK := NassauActors.ITEM_FLINTLOCK
const ITEM_TOOL := NassauActors.ITEM_TOOL
const ITEM_PROVISIONS := NassauActors.ITEM_PROVISIONS
const ITEM_SHOVEL := NassauActors.ITEM_SHOVEL
const ITEM_PICKAXE := NassauActors.ITEM_PICKAXE
const BREAK_SWING_INTERVAL := 0.36

const UI_NAVY_BG := Color(0.043, 0.086, 0.125, 0.92)
const UI_NAVY_SLOT := Color(0.043, 0.086, 0.125, 0.84)
const UI_BRASS := Color(0.788, 0.643, 0.361, 0.95)
const UI_BRASS_DIM := Color(0.788, 0.643, 0.361, 0.42)
const UI_GOLD_TEXT := Color(0.95, 0.82, 0.46)
const UI_TEAL_SUB := Color(0.56, 0.84, 0.86)

const EYE_HEIGHT := 1.62
const PLAYER_HEIGHT := 1.8
const PITCH_LIMIT := 1.50
const MOUSE_SENSITIVITY := 0.0024
const RAY_MAX_DIST := 7.8
const CLIENT_REACH_DIST := 5.9
const ACTION_COOLDOWN := 0.22
const MAX_CHUNKS_PER_FRAME := 4
const CHUNK_VIEW_RADIUS := 5
const CHUNK_UNLOAD_RADIUS := 7
const MAX_TORCH_LIGHTS := 32
const OCEAN_EXTENT := 960.0
const OCEAN_SURFACE_Y := float(VoxelMesher.SEA_LEVEL) + 0.86
const RAIN_STREAK_COUNT := 44
const DEBRIS_PIECE_COUNT := 18
const MAX_HOTBAR_SLOTS := 9
const MUSIC_CALM_ATTENUATION := 0.40
const PROFILE_PATH := "user://popgun_survival_profile.cfg"

const WEATHER_NAMES := ["Clear Caribbean Skies", "Night Squall", "NOCTURNAL HURRICANE", "Clearing Night"]
const SETTLEMENT_NAMES := [
	"Castaway Camp",
	"Beachhead Outpost",
	"Smuggler's Cove",
	"Pirate Haven",
	"SECOND NASSAU",
]

const ANCHORED_SHIP_SPOTS := [
	{"pos": Vector3(34.0, float(VoxelMesher.SEA_LEVEL) - 0.05, -8.0), "yaw": -0.62},
	{"pos": Vector3(8.0, float(VoxelMesher.SEA_LEVEL) - 0.05, 36.0), "yaw": 2.18},
	{"pos": Vector3(44.0, float(VoxelMesher.SEA_LEVEL) - 0.05, 22.0), "yaw": -1.85},
]

# Priority ordering for the dynamic collected-only belt (only items with qty > 0 are shown).
const ITEM_PRIORITY_ORDER := [
	ITEM_CUTLASS,
	ITEM_FLINTLOCK,
	ITEM_TOOL,
	ITEM_SHOVEL,
	ITEM_PICKAXE,
	ITEM_PROVISIONS,
	VoxelMesher.BLOCK_COCONUT,
	VoxelMesher.BLOCK_WORKBENCH,
	VoxelMesher.BLOCK_PLANKS,
	VoxelMesher.BLOCK_WALL,
	VoxelMesher.BLOCK_THATCH,
	VoxelMesher.BLOCK_TORCH,
	VoxelMesher.BLOCK_SAIL,
	VoxelMesher.BLOCK_CANNON,
	VoxelMesher.BLOCK_WOOD,
	VoxelMesher.BLOCK_STONE,
	VoxelMesher.BLOCK_ORE,
	VoxelMesher.BLOCK_LEAVES,
	VoxelMesher.BLOCK_SAND,
	VoxelMesher.BLOCK_DIRT,
	VoxelMesher.BLOCK_GRASS,
	VoxelMesher.BLOCK_CORAL,
]

# Mirrors `SurvivalConfig::default().recipes` in `crates/rules-survival/src/lib.rs`.
const RECIPES := [
	{"id": 2, "name": "Wood Planks (from Palm)", "out_id": VoxelMesher.BLOCK_PLANKS, "out_qty": 4, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 1]]},
	{"id": 0, "name": "Fort Palisade", "out_id": VoxelMesher.BLOCK_WALL, "out_qty": 1, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 2]]},
	{"id": 1, "name": "Shipwright Bench", "out_id": VoxelMesher.BLOCK_WORKBENCH, "out_qty": 1, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 4], [VoxelMesher.BLOCK_STONE, 2]]},
	{"id": 3, "name": "Tiki Torch", "out_id": VoxelMesher.BLOCK_TORCH, "out_qty": 4, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 1], [VoxelMesher.BLOCK_ORE, 1]]},
	{"id": 4, "name": "Palm Thatch Roof", "out_id": VoxelMesher.BLOCK_THATCH, "out_qty": 4, "bench": false, "inputs": [[VoxelMesher.BLOCK_LEAVES, 2], [VoxelMesher.BLOCK_WOOD, 1]]},
	{"id": 5, "name": "Canvas Sail", "out_id": VoxelMesher.BLOCK_SAIL, "out_qty": 2, "bench": true, "inputs": [[VoxelMesher.BLOCK_PLANKS, 2], [VoxelMesher.BLOCK_LEAVES, 2]]},
	{"id": 6, "name": "Deck Cannon", "out_id": VoxelMesher.BLOCK_CANNON, "out_qty": 1, "bench": true, "inputs": [[VoxelMesher.BLOCK_STONE, 2], [VoxelMesher.BLOCK_ORE, 3]]},
	{"id": 7, "name": "Salvage Hatchet", "out_id": ITEM_TOOL, "out_qty": 1, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 2], [VoxelMesher.BLOCK_STONE, 2]]},
	{"id": 8, "name": "Boarding Cutlass", "out_id": ITEM_CUTLASS, "out_qty": 1, "bench": true, "inputs": [[VoxelMesher.BLOCK_WOOD, 1], [VoxelMesher.BLOCK_ORE, 2]]},
	{"id": 10, "name": "Salvage Shovel", "out_id": ITEM_SHOVEL, "out_qty": 1, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 2], [VoxelMesher.BLOCK_STONE, 1]]},
	{"id": 11, "name": "Salvage Pickaxe", "out_id": ITEM_PICKAXE, "out_qty": 1, "bench": false, "inputs": [[VoxelMesher.BLOCK_WOOD, 3]]},
	{"id": 9, "name": "Flintlock Pistol", "out_id": ITEM_FLINTLOCK, "out_qty": 1, "bench": true, "inputs": [[VoxelMesher.BLOCK_PLANKS, 2], [VoxelMesher.BLOCK_ORE, 3]]},
]

const MENU_MUSIC_PATH := "res://addons/popgun/games/survival/audio/the_captains_lullaby.mp3"
const GAMEPLAY_MUSIC_PATHS := [
	"res://addons/popgun/games/survival/audio/the_captains_watch.mp3",
	"res://addons/popgun/games/survival/audio/the_captains_watch_reprise.mp3",
]

const FP_HAND_BASE := Vector3(0.36, -0.38, -0.50)
const LID_OPEN_SECONDS := 0.55
const LID_CLOSE_SECONDS := 0.30
const LID_MAX_ANGLE := 1.95
const CHEST_REVEAL_DELAY := 0.62
@export var default_server := "127.0.0.1:7777"

var _client: PopgunClient
var _camera_rig: Node3D
var _camera: Camera3D
var _fp_hand_mount: Node3D
var _chunks_root: Node3D
var _ocean_root: Node3D
var _clouds_root: Node3D
var _ships_root: Node3D
var _rain_root: Node3D
var _debris_root: Node3D
var _avatars_root: Node3D
var _lights_root: Node3D

var _sky_mat: ProceduralSkyMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _cloud_mat: StandardMaterial3D
var _rain_mat: StandardMaterial3D
var _ocean_quads: Array[MeshInstance3D] = []
var _cloud_clusters: Array[Node3D] = []
var _ship_nodes: Array[Node3D] = []
var _rain_streaks: Array[MeshInstance3D] = []
var _debris_pieces: Array[Node3D] = []

var _materials: NassauMaterials
var _pirate_models: GDScript

var _chunk_nodes: Dictionary = {} # Vector2i -> {opaque: MeshInstance3D, water: MeshInstance3D, torches: Array[Vector3i]}
var _dirty_queue: Array[Vector2i] = []
var _dirty_set: Dictionary = {}
var _ocean_bounds_dirty := true
var _last_ocean_hole := Rect2(0.0, 0.0, 0.0, 0.0)
var _torch_lights: Array[OmniLight3D] = []
var _held_torch_light: OmniLight3D
var _avatars: Dictionary = {} # int -> Node3D
var _avatar_motion: Dictionary = {} # int -> {target: Vector3, vel: Vector3, kind: int, shot_seq: int, action_t: float}
var _entity_cache: Array[Dictionary] = []
var _targeted_entity: Dictionary = {}

# Initial castaway beach orientation looking straight toward the grounded shipwreck.
var _yaw := -2.15
var _pitch := -0.04
var _my_pos := Vector3(0.5, float(VoxelMesher.SEA_LEVEL) + 2.0, 0.5)
var _my_hp := 100.0
var _my_stamina := 100.0
var _has_local_pos := false
var _selected_slot := -1 # -1 = bare hands
var _pinned_item_id := 0
var _hotbar_items: Array[int] = []
var _last_inv_signature := ""
var _shown_fp_item := -1
var _fp_swing_timer := 0.0
var _walk_bob_phase := 0.0
var _sea_anim_time := 0.0
var _storm_visual := 0.0
var _daylight_visual := 1.0
var _last_debris_seq := -1
var _damage_flash := 0.0
var _heal_flash := 0.0
var _wheel_accum := 0.0
var _wheel_last_ms := 0
var _wheel_step_ms := 0
var _debris_jolt := 0.0
var _debris_alert_timer := 0.0
var _in_water_state := 0 # 0 = dry, 1 = wading/stream, 2 = deep swimming
var _action_cd := 0.0
var _breaking := false
var _break_pos := Vector3i.ZERO
var _break_block := 0
var _break_tool := 0
var _break_elapsed := 0.0
var _break_duration := 1.0
var _break_swing_timer := 0.0
var _break_bar: ProgressBar
var _current_hit: Dictionary = {"hit": false}
var _inventory: Dictionary = {}
var _island_state: Dictionary = {
	"weather": 0,
	"wind_pct": 18,
	"settlement_tier": 0,
	"ships_anchored": 0,
	"harbor_pts": 0,
	"shipyard_pts": 0,
	"town_pts": 0,
	"sheltered": false,
	"time_permille": 140,
	"debris_seq": 0,
}

var _menu_open := true
var _inv_open := false
var _craft_open := false
var _chest_open := false
var _chest_synced := false
var _chest_wait := 0.0
var _chest_sig := ""
var _chest_pos := Vector3i.ZERO
var _chest_shown := false
var _chest_reveal := 0.0
var _chest_lids: Dictionary = {} # Vector3i (world block) -> {node, open, target, creak, thud}
var _lid_sound_counts := {"creak": 0, "thud": 0}
var _fp_show := 0.0
var _hint_text := ""
var _hint_timer := 0.0
var _was_connected := false
var _player_name := ""
var _music_enabled := true
var _music_volume := 55
var _fullscreen := false
var _fullscreen_settle := 0.0
var _last_window_mode := Window.MODE_WINDOWED
var _last_server := ""
var _pending_addr := ""

# Music & ambient island players
var _music_player: AudioStreamPlayer
var _ocean_player: AudioStreamPlayer
var _stream_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _sfx_chop: AudioStreamWAV
var _sfx_mine: AudioStreamWAV
var _sfx_debris_hit: AudioStreamWAV
var _sfx_creak: AudioStreamWAV
var _sfx_thud: AudioStreamWAV
var _music_mode := ""
var _music_cache: Dictionary = {}
var _gameplay_track_idx := 0
var _gameplay_track_pos := 0.0

# UI widgets
var _hud_layer: CanvasLayer
var _damage_vignette: ColorRect
var _water_tint: ColorRect
var _stats_label: Label
var _nassau_banner: Label
var _prompt_label: Label
var _status_label: Label
var _bench_status_label: Label
var _crosshair: Control
var _hotbar_row: HBoxContainer
var _hp_bar: ProgressBar
var _hp_fill_style: StyleBoxFlat
var _hp_bar_label: Label
var _stam_bar: ProgressBar
var _stam_bar_label: Label
var _craft_ing_labels: Array = [] # Array of Array[Dictionary] ({lbl, id, need})
var _empty_hotbar_label: Label
var _hotbar_panels: Array[PanelContainer] = []
var _hotbar_key_labels: Array[Label] = []
var _hotbar_swatches: Array[Control] = []
var _hotbar_counts: Array[Label] = []
var _menu_overlay: CenterContainer
var _addr_edit: LineEdit
var _name_edit: LineEdit
var _connect_btn: Button
var _resume_btn: Button
var _music_toggle: CheckButton
var _fullscreen_toggle: CheckButton
var _telemetry_on := false
var _telemetry_toggle: CheckButton
var _telemetry_label: Label
var _telemetry_frames := 0
var _telemetry_time := 0.0
var _telemetry_worst_ms := 0.0
var _music_vol_slider: HSlider
var _music_vol_lbl: Label
var _inv_overlay: CenterContainer
var _inv_empty_label: Label
var _chest_overlay: CenterContainer
var _chest_lid: _ChestLid
var _chest_title: Label
var _chest_grid: GridContainer
var _bag_grid: GridContainer
var _inv_grid: GridContainer
var _craft_overlay: CenterContainer
var _craft_recipe_labels: Array[Label] = []
var _craft_buttons: Array[Button] = []


func _ready() -> void:
	_configure_window_scale()
	_load_profile_cfg()
	_init_materials()
	_init_music()
	_build_environment()
	_build_world_roots()
	_build_camera_rig()
	_build_client()
	_build_ui()
	_rebuild_dynamic_hotbar()
	_set_overlay_state(true, false, false)
	if _fullscreen:
		_set_fullscreen(true)
	_apply_launch_args()


func _configure_window_scale() -> void:
	var win := get_window()
	if win == null:
		return
	win.content_scale_size = Vector2i(1280, 720)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND


func _load_profile_cfg() -> void:
	var cfg := ConfigFile.new()
	var loaded := cfg.load(PROFILE_PATH) == OK
	var saved := String(cfg.get_value("profile", "name", "")).strip_edges() if loaded else ""
	if saved.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_player_name = "Pirate-%04X" % rng.randi_range(0, 0xFFFF)
	else:
		_player_name = saved
	_music_enabled = bool(cfg.get_value("audio", "music_enabled", true)) if loaded else true
	_music_volume = clampi(int(cfg.get_value("audio", "music_volume", 55)) if loaded else 55, 0, 100)
	_fullscreen = bool(cfg.get_value("video", "fullscreen", false)) if loaded else false
	_telemetry_on = bool(cfg.get_value("debug", "telemetry", false)) if loaded else false
	_last_server = _sanitize_server_addr(String(cfg.get_value("network", "last_server", ""))) if loaded else ""
	if not loaded or saved.is_empty():
		_save_profile_cfg()


func _save_profile_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_PATH)
	cfg.set_value("profile", "name", _player_name)
	cfg.set_value("audio", "music_enabled", _music_enabled)
	cfg.set_value("audio", "music_volume", _music_volume)
	cfg.set_value("video", "fullscreen", _fullscreen)
	cfg.set_value("debug", "telemetry", _telemetry_on)
	cfg.set_value("network", "last_server", _last_server)
	cfg.save(PROFILE_PATH)


# Host:port only (no scheme, path or query), so tokens in launch URIs can never be persisted.
static func _sanitize_server_addr(raw: String) -> String:
	var cleaned := raw.strip_edges()
	if cleaned.is_empty() or cleaned.length() > 255:
		return ""
	for idx in range(cleaned.length()):
		var c := cleaned.unicode_at(idx)
		var ok := (
			(c >= 48 and c <= 58) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
			or c == 46 or c == 45 or c == 91 or c == 93
		)
		if not ok:
			return ""
	return cleaned


func _is_fullscreen_mode(mode: int) -> bool:
	return mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN


func _set_fullscreen(on: bool) -> void:
	_fullscreen = on
	_fullscreen_settle = 0.6
	var win := get_window()
	if win != null:
		win.mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED
		_last_window_mode = win.mode
	if _fullscreen_toggle != null:
		_fullscreen_toggle.set_pressed_no_signal(on)
	_save_profile_cfg()


func _set_telemetry(on: bool) -> void:
	_telemetry_on = on
	_telemetry_frames = 0
	_telemetry_time = 0.0
	_telemetry_worst_ms = 0.0
	if _telemetry_label != null:
		_telemetry_label.visible = on
		if not on:
			_telemetry_label.text = ""
	if _telemetry_toggle != null:
		_telemetry_toggle.set_pressed_no_signal(on)
	_save_profile_cfg()


# Averages frame time over ~0.5 s so the panel is legible and cheap to refresh.
func _update_telemetry(delta: float) -> void:
	if not _telemetry_on or _telemetry_label == null:
		return
	_telemetry_frames += 1
	_telemetry_time += delta
	_telemetry_worst_ms = maxf(_telemetry_worst_ms, delta * 1000.0)
	if _telemetry_time < 0.5:
		return
	var avg_ms := _telemetry_time * 1000.0 / float(_telemetry_frames)
	var text := "FPS %.0f | Frame %.1f ms (max %.1f)" % [1000.0 / avg_ms, avg_ms, _telemetry_worst_ms]
	if _client.is_connected_to_server():
		var pchunk := _player_chunk()
		text += "\nRTT %.0f ms | ID #%d" % [float(_client.get_net_stats().get("rtt_ms", 0.0)), _client.get_player_id()]
		text += "\nXYZ %.1f, %.1f, %.1f" % [_my_pos.x, _my_pos.y, _my_pos.z]
		text += "\nChunk (%d,%d) | Loaded %d | Entities %d" % [pchunk.x, pchunk.y, _chunk_nodes.size(), _entity_cache.size()]
	else:
		text += "\nOffline"
	_telemetry_label.text = text
	_telemetry_frames = 0
	_telemetry_time = 0.0
	_telemetry_worst_ms = 0.0


# Follows window-manager changes (e.g. the macOS green button) once the last request has settled.
func _sync_fullscreen_state(delta: float) -> void:
	var win := get_window()
	if win == null:
		return
	if _fullscreen_settle > 0.0:
		_fullscreen_settle -= delta
		return
	if win.mode == _last_window_mode:
		return
	_last_window_mode = win.mode
	var now_fullscreen := _is_fullscreen_mode(win.mode)
	if now_fullscreen != _fullscreen:
		_fullscreen = now_fullscreen
		if _fullscreen_toggle != null:
			_fullscreen_toggle.set_pressed_no_signal(now_fullscreen)
		_save_profile_cfg()


func _save_player_name(new_name: String) -> void:
	var trimmed := new_name.strip_edges()
	if trimmed.is_empty():
		return
	_player_name = trimmed
	_save_profile_cfg()


func _music_db() -> float:
	return linear_to_db(maxf(0.001, (float(_music_volume) / 100.0) * MUSIC_CALM_ATTENUATION))


func _build_procedural_loop_wav(duration_sec: float, mode: int, seed_val: int) -> AudioStreamWAV:
	var rate := 22050
	var count := int(duration_sec * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env_seam := 1.0
		# Seamless loop cross-envelope at both ends so LOOP_FORWARD never clicks.
		var edge := minf(float(i), float(count - 1 - i)) / (0.08 * float(rate))
		if edge < 1.0:
			env_seam = smoothstep(0.0, 1.0, edge)
		var white := rng.randf_range(-1.0, 1.0)
		var sample := 0.0
		if mode == 0:
			# Babbling mountain stream: bright filtered water trickle + soft bubble modulation.
			lp1 += (white - lp1) * 0.24
			lp2 += (lp1 - lp2) * 0.06
			var trickle := lp1 - lp2
			var ripple := 0.62 + 0.38 * sin(t * TAU * 3.0) * cos(t * TAU * 1.5)
			sample = trickle * ripple * 0.42
		else:
			# Nocturnal hurricane gale: deep low-passed wind swell.
			lp1 += (white - lp1) * 0.035
			lp2 += (lp1 - lp2) * 0.014
			var gust := 0.58 + 0.42 * sin(t * TAU * 0.5)
			sample = lp2 * gust * 0.72
		var q := clampi(int(sample * env_seam * 32767.0), -32768, 32767)
		pcm.encode_s16(i * 2, q)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = pcm
	return wav


func _build_procedural_hit_wav(kind: int) -> AudioStreamWAV:
	var rate := 22050
	var duration := 0.16 if kind != 2 else 0.26
	var count := int(duration * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x53465800 + kind
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var decay := exp(-t * (22.0 if kind != 2 else 13.0))
		var white := rng.randf_range(-1.0, 1.0)
		var sample := 0.0
		if kind == 0:
			# Wood chop: warm resonant trunk thud + bark snap.
			lp += (white - lp) * 0.32
			sample = (sin(t * TAU * 138.0) * 0.55 + lp * 0.45) * decay * 0.65
		elif kind == 1:
			# Stone / iron strike: crisp mineral clink.
			lp += (white - lp) * 0.58
			sample = (sin(t * TAU * 640.0) * 0.38 + sin(t * TAU * 980.0) * 0.24 + lp * 0.42) * decay * 0.58
		else:
			# Storm debris impact: heavy splintering gust thud.
			lp += (white - lp) * 0.18
			sample = (sin(t * TAU * 86.0) * 0.62 + lp * 0.55) * decay * 0.78
		pcm.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = pcm
	return wav


## Creak: rusty hinge (gliding, jittery saw stack). Thud: heavy lid slam (low sine plus muffled wood knock).
func _build_chest_wav(creak: bool) -> AudioStreamWAV:
	var rate := 22050
	var duration := 0.62 if creak else 0.40
	var count := int(duration * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x4C494400 + (1 if creak else 2)
	var lp := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var sample := 0.0
		if creak:
			var freq := 210.0 + 150.0 * t / duration + 38.0 * sin(t * TAU * 11.0) + 24.0 * sin(t * TAU * 27.0)
			phase += freq / float(rate)
			var saw := fmod(phase, 1.0) * 2.0 - 1.0
			var env := sin(clampf(t / duration, 0.0, 1.0) * PI)
			sample = (saw * 0.42 + sin(phase * TAU * 2.0) * 0.18 + rng.randf_range(-0.10, 0.10)) * env * 0.55
		else:
			lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.10
			var decay := exp(-t * 13.0)
			sample = (sin(t * TAU * (58.0 - 30.0 * t)) * 0.80 + lp * 0.55) * decay * 0.95
		pcm.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = pcm
	return wav


func _init_music() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	if ResourceLoader.exists(OCEAN_SFX_PATH):
		var res := ResourceLoader.load(OCEAN_SFX_PATH)
		if res is AudioStreamWAV:
			var wav: AudioStreamWAV = (res as AudioStreamWAV).duplicate()
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
			_ocean_player = AudioStreamPlayer.new()
			_ocean_player.name = "OceanAmbientPlayer"
			_ocean_player.stream = wav
			_ocean_player.volume_db = -21.0
			add_child(_ocean_player)

	_stream_player = AudioStreamPlayer.new()
	_stream_player.name = "StreamAmbientPlayer"
	_stream_player.stream = _build_procedural_loop_wav(2.0, 0, 0x5354524D)
	_stream_player.volume_db = -60.0
	add_child(_stream_player)

	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "StormGalePlayer"
	_wind_player.stream = _build_procedural_loop_wav(2.0, 1, 0x47414C45)
	_wind_player.volume_db = -60.0
	add_child(_wind_player)

	_sfx_chop = _build_procedural_hit_wav(0)
	_sfx_mine = _build_procedural_hit_wav(1)
	_sfx_debris_hit = _build_procedural_hit_wav(2)
	_sfx_creak = _build_chest_wav(true)
	_sfx_thud = _build_chest_wav(false)
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "IslandSfxPlayer"
	_sfx_player.volume_db = -8.0
	add_child(_sfx_player)


func _play_sfx(stream: AudioStreamWAV, pitch_min: float = 0.94, pitch_max: float = 1.08) -> void:
	if _sfx_player == null or stream == null:
		return
	_sfx_player.stream = stream
	_sfx_player.pitch_scale = randf_range(pitch_min, pitch_max)
	_sfx_player.play()


func _load_mp3_stream(path: String, loop_track: bool) -> AudioStream:
	if _music_cache.has(path):
		var cached: AudioStream = _music_cache[path]
		if cached is AudioStreamMP3:
			(cached as AudioStreamMP3).loop = loop_track
		return cached
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is AudioStream:
			stream = res as AudioStream
			if stream is AudioStreamMP3:
				(stream as AudioStreamMP3).loop = loop_track
	if stream == null and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			mp3.loop = loop_track
			stream = mp3
	if stream != null:
		_music_cache[path] = stream
	return stream


func _set_music_mode(mode: String) -> void:
	if _music_player == null or mode == _music_mode:
		return
	if _music_mode == "gameplay" and _music_player.playing:
		_gameplay_track_pos = _music_player.get_playback_position()
	_music_mode = mode
	var loop_track := mode == "menu"
	var path := MENU_MUSIC_PATH if loop_track else String(GAMEPLAY_MUSIC_PATHS[_gameplay_track_idx])
	var start_pos := 0.0 if loop_track else _gameplay_track_pos
	_music_player.stream = _load_mp3_stream(path, loop_track)
	_music_player.stream_paused = false
	if _music_enabled and _music_volume > 0 and _music_player.stream != null:
		_music_player.volume_db = _music_db()
		_music_player.play(start_pos)
	elif _music_player.playing:
		_music_player.stop()


func _on_music_finished() -> void:
	if _music_mode != "gameplay" or GAMEPLAY_MUSIC_PATHS.is_empty():
		return
	_gameplay_track_idx = (_gameplay_track_idx + 1) % GAMEPLAY_MUSIC_PATHS.size()
	_gameplay_track_pos = 0.0
	_music_player.stream = _load_mp3_stream(String(GAMEPLAY_MUSIC_PATHS[_gameplay_track_idx]), false)
	if _music_enabled and _music_volume > 0 and _music_player.stream != null:
		_music_player.volume_db = _music_db()
		_music_player.play()


func _apply_audio_settings() -> void:
	if _music_toggle != null:
		_music_enabled = _music_toggle.button_pressed
	if _music_vol_slider != null:
		_music_volume = clampi(int(_music_vol_slider.value), 0, 100)
		_music_vol_slider.editable = _music_enabled
	if _music_vol_lbl != null:
		_music_vol_lbl.text = "%d%%" % _music_volume
	_save_profile_cfg()
	if _music_player == null:
		return
	if _music_enabled and _music_volume > 0 and _music_player.stream != null:
		_music_player.volume_db = _music_db()
		if _music_player.stream_paused:
			_music_player.stream_paused = false
		elif not _music_player.playing:
			var resume_pos := _gameplay_track_pos if _music_mode == "gameplay" else 0.0
			_music_player.play(resume_pos)
	elif _music_player.playing:
		if _music_mode == "gameplay":
			_gameplay_track_pos = _music_player.get_playback_position()
		_music_player.stream_paused = true


func _init_materials() -> void:
	_materials = NassauMaterials.new()

	if ResourceLoader.exists(BLACKTIDE_MODELS_PATH) and ResourceLoader.exists(PIRATE_CREW_GLB_PATH):
		var loaded := ResourceLoader.load(BLACKTIDE_MODELS_PATH)
		if loaded is GDScript:
			_pirate_models = loaded as GDScript


func _build_environment() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.08, 0.42, 0.78)
	_sky_mat.sky_horizon_color = Color(0.62, 0.86, 0.96)
	_sky_mat.sky_curve = 0.14
	_sky_mat.ground_bottom_color = Color(0.02, 0.22, 0.38)
	_sky_mat.ground_horizon_color = Color(0.48, 0.78, 0.88)
	_sky_mat.sun_angle_max = 18.0
	_sky_mat.sun_curve = 0.08

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.82
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.04
	_env.ssao_enabled = true
	_env.ssao_radius = 1.1
	_env.ssao_intensity = 1.25
	_env.glow_enabled = true
	_env.glow_intensity = 0.26
	_env.glow_bloom = 0.06
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_sky_affect = 0.0
	_env.fog_light_color = Color(0.66, 0.86, 0.95)
	_env.fog_depth_begin = 125.0
	_env.fog_depth_end = 290.0

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42.0, 36.0, 0.0)
	_sun.light_color = Color(1.0, 0.95, 0.84)
	_sun.light_energy = 1.45
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 96.0
	add_child(_sun)


func _build_world_roots() -> void:
	_chunks_root = Node3D.new()
	_chunks_root.name = "Chunks"
	add_child(_chunks_root)

	_ocean_root = Node3D.new()
	_ocean_root.name = "HorizonOcean"
	add_child(_ocean_root)
	_build_horizon_ocean()

	_clouds_root = Node3D.new()
	_clouds_root.name = "CaribbeanClouds"
	add_child(_clouds_root)
	_build_cloud_deck()

	_ships_root = Node3D.new()
	_ships_root.name = "AnchoredShips"
	add_child(_ships_root)
	_build_anchored_ships()

	_avatars_root = Node3D.new()
	_avatars_root.name = "Avatars"
	add_child(_avatars_root)

	_lights_root = Node3D.new()
	_lights_root.name = "TorchLights"
	add_child(_lights_root)

	for i in range(MAX_TORCH_LIGHTS):
		var light := OmniLight3D.new()
		light.name = "TorchLight_%d" % i
		light.light_color = Color(1.0, 0.76, 0.38)
		light.light_energy = 1.6
		light.omni_range = 8.5
		light.visible = false
		_lights_root.add_child(light)
		_torch_lights.append(light)


func _build_horizon_ocean() -> void:
	# Deep seabed floor under the entire horizon so steep angles never expose sky underneath.
	var seabed_mi := MeshInstance3D.new()
	var seabed_pm := PlaneMesh.new()
	seabed_pm.size = Vector2(OCEAN_EXTENT * 2.0, OCEAN_EXTENT * 2.0)
	var seabed_mat := StandardMaterial3D.new()
	seabed_mat.albedo_color = Color(0.03, 0.17, 0.28)
	seabed_mat.roughness = 0.95
	seabed_pm.material = seabed_mat
	seabed_mi.mesh = seabed_pm
	seabed_mi.position = Vector3(0.0, 0.5, 0.0)
	_ocean_root.add_child(seabed_mi)

	for i in range(4):
		var mi := MeshInstance3D.new()
		mi.name = "OceanSkirt_%d" % i
		var pm := PlaneMesh.new()
		pm.size = Vector2(256.0, 256.0)
		pm.subdivide_width = 24
		pm.subdivide_depth = 24
		mi.mesh = pm
		mi.material_override = _materials.get_ocean_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ocean_root.add_child(mi)
		_ocean_quads.append(mi)
	_update_ocean_skirt()


func _build_cloud_deck() -> void:
	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.albedo_color = Color(0.98, 0.98, 1.0)
	_cloud_mat.roughness = 0.95
	_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX

	var puff_sphere := SphereMesh.new()
	puff_sphere.radius = 1.0
	puff_sphere.height = 2.0
	puff_sphere.radial_segments = 16
	puff_sphere.rings = 8
	puff_sphere.material = _cloud_mat

	var rng := RandomNumberGenerator.new()
	rng.seed = 0x4E4153534155
	for i in range(14):
		var cluster := Node3D.new()
		cluster.position = Vector3(
			rng.randf_range(-260.0, 200.0),
			rng.randf_range(float(VoxelMesher.SEA_LEVEL) + 77.0, float(VoxelMesher.SEA_LEVEL) + 103.0),
			rng.randf_range(-260.0, 200.0),
		)
		var puffs := rng.randi_range(4, 6)
		for p in range(puffs):
			var mi := MeshInstance3D.new()
			mi.mesh = puff_sphere
			mi.scale = Vector3(
				rng.randf_range(11.0, 22.0),
				rng.randf_range(3.2, 6.2),
				rng.randf_range(9.0, 18.0),
			)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(
				rng.randf_range(-13.0, 13.0),
				rng.randf_range(-2.2, 2.8),
				rng.randf_range(-11.0, 11.0),
			)
			cluster.add_child(mi)
		_clouds_root.add_child(cluster)
		_cloud_clusters.append(cluster)


func _build_anchored_ships() -> void:
	for i in range(ANCHORED_SHIP_SPOTS.size()):
		var spot: Dictionary = ANCHORED_SHIP_SPOTS[i]
		var ship := NassauActors.build_anchored_ship(i, _materials.get_block_materials())
		var base_pos: Vector3 = spot["pos"]
		ship.position = base_pos
		ship.rotation.y = float(spot["yaw"])
		ship.visible = false
		_ships_root.add_child(ship)
		_ship_nodes.append(ship)


func _build_camera_rig() -> void:
	_camera_rig = Node3D.new()
	_camera_rig.name = "PlayerCameraRig"
	_camera_rig.position = _my_pos + Vector3(0.0, EYE_HEIGHT, 0.0)
	_camera_rig.rotation.y = _yaw
	add_child(_camera_rig)

	_camera = Camera3D.new()
	_camera.fov = 80.0
	_camera.near = 0.05
	_camera.far = 520.0
	_camera.rotation.x = _pitch
	_camera.current = true
	_camera_rig.add_child(_camera)

	_held_torch_light = OmniLight3D.new()
	_held_torch_light.name = "HeldTorchLight"
	_held_torch_light.light_color = Color(1.0, 0.78, 0.40)
	_held_torch_light.light_energy = 2.0
	_held_torch_light.omni_range = 10.5
	_held_torch_light.position = Vector3(0.32, -0.10, -0.55)
	_held_torch_light.visible = false
	_camera_rig.add_child(_held_torch_light)

	_fp_hand_mount = Node3D.new()
	_fp_hand_mount.name = "FirstPersonHand"
	_fp_hand_mount.position = FP_HAND_BASE
	_fp_hand_mount.visible = false
	_camera.add_child(_fp_hand_mount)
	_fp_hand_mount.add_child(NassauActors.build_first_person_hands())

	_rain_root = Node3D.new()
	_rain_root.name = "StormRain"
	_rain_root.visible = false
	_camera_rig.add_child(_rain_root)
	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.albedo_color = Color(0.76, 0.86, 0.96, 0.42)
	var rrng := RandomNumberGenerator.new()
	rrng.seed = 0x5241494E
	var streak_mesh := CylinderMesh.new()
	streak_mesh.top_radius = 0.008
	streak_mesh.bottom_radius = 0.012
	streak_mesh.height = 0.98
	streak_mesh.radial_segments = 6
	streak_mesh.material = _rain_mat
	for i in range(RAIN_STREAK_COUNT):
		var smi := MeshInstance3D.new()
		smi.mesh = streak_mesh
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.position = Vector3(
			rrng.randf_range(-9.0, 9.0),
			rrng.randf_range(-3.0, 7.0),
			rrng.randf_range(-9.0, 9.0),
		)
		smi.rotation_degrees = Vector3(0.0, 0.0, 16.0)
		_rain_root.add_child(smi)
		_rain_streaks.append(smi)

	_debris_root = Node3D.new()
	_debris_root.name = "HurricaneDebris"
	_debris_root.visible = false
	_camera_rig.add_child(_debris_root)
	_build_storm_debris()


func _build_storm_debris() -> void:
	var mats := _materials.get_block_materials()
	var plank_mat: Material = mats.get(VoxelMesher.BLOCK_PLANKS, null)
	var leaf_mat: Material = mats.get(VoxelMesher.BLOCK_LEAVES, null)
	var coco_mat: Material = mats.get(VoxelMesher.BLOCK_COCONUT, null)

	var splinter_mesh := CylinderMesh.new()
	splinter_mesh.top_radius = 0.018
	splinter_mesh.bottom_radius = 0.055
	splinter_mesh.height = 0.72
	splinter_mesh.radial_segments = 6
	splinter_mesh.material = plank_mat

	var frond_mesh := SphereMesh.new()
	frond_mesh.radius = 0.28
	frond_mesh.height = 0.56
	frond_mesh.radial_segments = 8
	frond_mesh.rings = 4
	frond_mesh.material = leaf_mat

	var coco_mesh := SphereMesh.new()
	coco_mesh.radius = 0.14
	coco_mesh.height = 0.28
	coco_mesh.radial_segments = 10
	coco_mesh.rings = 6
	coco_mesh.material = coco_mat

	var drng := RandomNumberGenerator.new()
	drng.seed = 0x44454252
	for i in range(DEBRIS_PIECE_COUNT):
		var holder := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var kind := i % 3
		if kind == 0:
			mi.mesh = splinter_mesh
			mi.scale = Vector3(1.0, drng.randf_range(0.8, 1.35), 0.35)
		elif kind == 1:
			mi.mesh = frond_mesh
			mi.scale = Vector3(1.45, 0.14, 0.42)
		else:
			mi.mesh = coco_mesh
			mi.scale = Vector3(1.0, 1.15, 1.0)
		holder.add_child(mi)
		holder.position = Vector3(
			drng.randf_range(-11.0, 11.0),
			drng.randf_range(-1.8, 4.8),
			drng.randf_range(-11.0, 11.0),
		)
		holder.rotation = Vector3(
			drng.randf_range(0.0, TAU),
			drng.randf_range(0.0, TAU),
			drng.randf_range(0.0, TAU),
		)
		_debris_root.add_child(holder)
		_debris_pieces.append(holder)


func _build_client() -> void:
	_client = PopgunClient.new()
	_client.name = "PopgunClient"
	_client.rules_name = "survival"
	_client.server_addr = default_server
	_client.auto_connect = false
	_client.render_default_cubes = false
	_client.input_enabled = true
	add_child(_client)


func _build_ui() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)

	_water_tint = ColorRect.new()
	_water_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_water_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water_tint.color = Color(0.04, 0.34, 0.44, 0.0)
	_hud_layer.add_child(_water_tint)

	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_vignette.color = Color(0.72, 0.10, 0.06, 0.0)
	_hud_layer.add_child(_damage_vignette)

	_stats_label = Label.new()
	_stats_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_stats_label.offset_left = 14
	_stats_label.offset_top = 10
	_stats_label.add_theme_font_size_override("font_size", 13)
	_stats_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_stats_label.add_theme_constant_override("shadow_offset_x", 1)
	_stats_label.add_theme_constant_override("shadow_offset_y", 1)
	_stats_label.text = "Disconnected"
	_hud_layer.add_child(_stats_label)

	_telemetry_label = Label.new()
	_telemetry_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_telemetry_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_telemetry_label.offset_right = -14
	_telemetry_label.offset_top = 62
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_telemetry_label.add_theme_font_size_override("font_size", 13)
	_telemetry_label.add_theme_color_override("font_color", Color(0.80, 1.0, 0.85))
	_telemetry_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_telemetry_label.add_theme_constant_override("shadow_offset_x", 1)
	_telemetry_label.add_theme_constant_override("shadow_offset_y", 1)
	_telemetry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_label.visible = _telemetry_on
	_hud_layer.add_child(_telemetry_label)

	_nassau_banner = Label.new()
	_nassau_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_nassau_banner.offset_top = 32
	_nassau_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nassau_banner.add_theme_font_size_override("font_size", 14)
	_nassau_banner.add_theme_color_override("font_color", UI_GOLD_TEXT)
	_nassau_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.88))
	_nassau_banner.add_theme_constant_override("shadow_offset_x", 1)
	_nassau_banner.add_theme_constant_override("shadow_offset_y", 1)
	_nassau_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nassau_banner.visible = false
	_hud_layer.add_child(_nassau_banner)

	_prompt_label = Label.new()
	_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	_prompt_label.offset_left = -340
	_prompt_label.offset_right = 340
	_prompt_label.offset_top = 22
	_prompt_label.offset_bottom = 54
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	_prompt_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.90))
	_prompt_label.add_theme_constant_override("shadow_offset_x", 1)
	_prompt_label.add_theme_constant_override("shadow_offset_y", 1)
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.text = ""
	_hud_layer.add_child(_prompt_label)

	_crosshair = _Crosshair.new()
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_crosshair)

	_break_bar = ProgressBar.new()
	_break_bar.set_anchors_preset(Control.PRESET_CENTER)
	_break_bar.offset_left = -60.0
	_break_bar.offset_right = 60.0
	_break_bar.offset_top = 34.0
	_break_bar.offset_bottom = 42.0
	_break_bar.max_value = 1.0
	_break_bar.show_percentage = false
	_break_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_break_bar.visible = false
	_hud_layer.add_child(_break_bar)

	_build_hotbar_ui()
	_build_menu_ui()
	_build_inv_ui()
	_build_chest_ui()
	_build_craft_ui()


static func _item_meta(item_id: int) -> Dictionary:
	match item_id:
		VoxelMesher.BLOCK_DIRT: return {"name": "Soil", "full": "Jungle Soil", "color": Color(0.42, 0.28, 0.16)}
		VoxelMesher.BLOCK_STONE: return {"name": "Stone", "full": "Granite Stone", "color": Color(0.46, 0.45, 0.43)}
		VoxelMesher.BLOCK_WOOD: return {"name": "Palm", "full": "Palm Timber", "color": Color(0.46, 0.33, 0.19)}
		VoxelMesher.BLOCK_ORE: return {"name": "Iron", "full": "Bog Iron Ore", "color": Color(0.76, 0.62, 0.24)}
		VoxelMesher.BLOCK_WALL: return {"name": "Fort", "full": "Fort Palisade", "color": Color(0.47, 0.31, 0.18)}
		VoxelMesher.BLOCK_WORKBENCH: return {"name": "Bench", "full": "Shipwright Bench", "color": Color(0.68, 0.46, 0.24)}
		VoxelMesher.BLOCK_GRASS: return {"name": "Turf", "full": "Meadow Turf", "color": Color(0.22, 0.56, 0.22)}
		VoxelMesher.BLOCK_LEAVES: return {"name": "Frond", "full": "Palm Fronds", "color": Color(0.18, 0.58, 0.22)}
		VoxelMesher.BLOCK_PLANKS: return {"name": "Planks", "full": "Wood Planks", "color": Color(0.58, 0.38, 0.21)}
		VoxelMesher.BLOCK_TORCH: return {"name": "Tiki", "full": "Tiki Torch", "color": Color(1.00, 0.84, 0.28)}
		VoxelMesher.BLOCK_SAND: return {"name": "Sand", "full": "Coral Sand", "color": Color(0.92, 0.84, 0.65)}
		VoxelMesher.BLOCK_CORAL: return {"name": "Coral", "full": "Reef Coral", "color": Color(0.90, 0.42, 0.48)}
		VoxelMesher.BLOCK_COCONUT: return {"name": "Coco", "full": "Fresh Coconut", "color": Color(0.44, 0.28, 0.14)}
		VoxelMesher.BLOCK_THATCH: return {"name": "Thatch", "full": "Palm Thatch Roof", "color": Color(0.76, 0.64, 0.32)}
		VoxelMesher.BLOCK_SAIL: return {"name": "Sail", "full": "Canvas Sail", "color": Color(0.92, 0.88, 0.78)}
		VoxelMesher.BLOCK_CANNON: return {"name": "Cannon", "full": "Deck Cannon", "color": Color(0.24, 0.25, 0.28)}
		VoxelMesher.BLOCK_BEDROCK: return {"name": "Bedrock", "full": "Abyssal Bedrock", "color": Color(0.14, 0.14, 0.16)}
		ITEM_CUTLASS: return {"name": "Cutlass", "full": "Boarding Cutlass", "color": Color(0.76, 0.80, 0.86)}
		ITEM_FLINTLOCK: return {"name": "Pistol", "full": "Flintlock Pistol", "color": Color(0.84, 0.66, 0.28)}
		ITEM_TOOL: return {"name": "Hatchet", "full": "Salvage Hatchet", "color": Color(0.58, 0.62, 0.68)}
		ITEM_SHOVEL: return {"name": "Shovel", "full": "Salvage Shovel", "color": Color(0.66, 0.54, 0.34)}
		ITEM_PICKAXE: return {"name": "Pickaxe", "full": "Salvage Pickaxe", "color": Color(0.50, 0.54, 0.60)}
		ITEM_PROVISIONS: return {"name": "Rations", "full": "Roasted Rations", "color": Color(0.68, 0.44, 0.22)}
		_: return {"name": "Item", "full": "Salvage Item", "color": Color(0.6, 0.6, 0.6)}


static func _make_panel_style(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.border_width_left = border_w
	st.border_width_right = border_w
	st.border_width_top = border_w
	st.border_width_bottom = border_w
	st.corner_radius_top_left = 4
	st.corner_radius_top_right = 4
	st.corner_radius_bottom_left = 4
	st.corner_radius_bottom_right = 4
	return st


func _active_item_id() -> int:
	if _selected_slot >= 0 and _selected_slot < _hotbar_items.size():
		return int(_hotbar_items[_selected_slot])
	return 0


func _build_hotbar_ui() -> void:
	var bottom_box := VBoxContainer.new()
	bottom_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_box.offset_top = -156
	bottom_box.offset_bottom = -10
	bottom_box.alignment = BoxContainer.ALIGNMENT_END
	bottom_box.add_theme_constant_override("separation", 5)
	bottom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(bottom_box)

	var hint := Label.new()
	hint.text = "WASD Move/Swim | Space Jump/Swim Up | LMB Gather/Hunt | RMB Place/Eat | Wheel/1-9 Item | 0 Bare Hands | E Open chest/Interact | F Eat | I Satchel | C Crafting Guide | F11 Fullscreen | F3 Telemetry | ESC Menu"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	bottom_box.add_child(hint)

	var vitals_center := CenterContainer.new()
	vitals_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_box.add_child(vitals_center)

	var vitals_row := HBoxContainer.new()
	vitals_row.add_theme_constant_override("separation", 12)
	vitals_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_center.add_child(vitals_row)

	var hp_bg := _make_panel_style(Color(0.08, 0.05, 0.06, 0.85), UI_BRASS_DIM, 1)
	hp_bg.set_corner_radius_all(4)
	_hp_fill_style = StyleBoxFlat.new()
	_hp_fill_style.bg_color = Color(0.20, 0.72, 0.34, 0.95)
	_hp_fill_style.set_corner_radius_all(3)
	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(210, 20)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.add_theme_stylebox_override("background", hp_bg)
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)
	vitals_row.add_child(_hp_bar)

	_hp_bar_label = Label.new()
	_hp_bar_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_bar_label.text = "HP 100 / 100"
	_hp_bar_label.add_theme_font_size_override("font_size", 11)
	_hp_bar_label.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
	_hp_bar_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_hp_bar_label.add_theme_constant_override("shadow_offset_x", 1)
	_hp_bar_label.add_theme_constant_override("shadow_offset_y", 1)
	_hp_bar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.add_child(_hp_bar_label)

	var stam_bg := _make_panel_style(Color(0.05, 0.09, 0.13, 0.85), UI_BRASS_DIM, 1)
	stam_bg.set_corner_radius_all(4)
	var stam_fill := StyleBoxFlat.new()
	stam_fill.bg_color = Color(0.24, 0.68, 0.86, 0.92)
	stam_fill.set_corner_radius_all(3)
	_stam_bar = ProgressBar.new()
	_stam_bar.min_value = 0.0
	_stam_bar.max_value = 100.0
	_stam_bar.value = 100.0
	_stam_bar.show_percentage = false
	_stam_bar.custom_minimum_size = Vector2(150, 20)
	_stam_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stam_bar.add_theme_stylebox_override("background", stam_bg)
	_stam_bar.add_theme_stylebox_override("fill", stam_fill)
	vitals_row.add_child(_stam_bar)

	_stam_bar_label = Label.new()
	_stam_bar_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stam_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stam_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stam_bar_label.text = "STAM 100"
	_stam_bar_label.add_theme_font_size_override("font_size", 11)
	_stam_bar_label.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0))
	_stam_bar_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_stam_bar_label.add_theme_constant_override("shadow_offset_x", 1)
	_stam_bar_label.add_theme_constant_override("shadow_offset_y", 1)
	_stam_bar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stam_bar.add_child(_stam_bar_label)

	_empty_hotbar_label = Label.new()
	_empty_hotbar_label.text = "Empty hands — [LMB] chop coconut palms or gather sand; craft a pickaxe [C] to mine stone; [E] opens chests  |  [I] Satchel  |  [C] Crafting Guide"
	_empty_hotbar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_hotbar_label.add_theme_font_size_override("font_size", 13)
	_empty_hotbar_label.add_theme_color_override("font_color", UI_GOLD_TEXT)
	_empty_hotbar_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.90))
	_empty_hotbar_label.add_theme_constant_override("shadow_offset_x", 1)
	_empty_hotbar_label.add_theme_constant_override("shadow_offset_y", 1)
	_empty_hotbar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_box.add_child(_empty_hotbar_label)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_box.add_child(center)

	_hotbar_row = HBoxContainer.new()
	_hotbar_row.add_theme_constant_override("separation", 5)
	_hotbar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_hotbar_row)

	for i in range(MAX_HOTBAR_SLOTS):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(72, 76)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = false
		_hotbar_row.add_child(panel)
		_hotbar_panels.append(panel)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		panel.add_child(vbox)

		var key_lbl := Label.new()
		key_lbl.text = "%d" % (i + 1)
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_lbl.add_theme_font_size_override("font_size", 11)
		vbox.add_child(key_lbl)
		_hotbar_key_labels.append(key_lbl)

		var icon_holder := CenterContainer.new()
		icon_holder.custom_minimum_size = Vector2(34, 28)
		vbox.add_child(icon_holder)
		_hotbar_swatches.append(icon_holder)

		var count_lbl := Label.new()
		count_lbl.text = ""
		count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(count_lbl)
		_hotbar_counts.append(count_lbl)


# Owned item ids (qty > 0) in belt priority order, unknown ids last.
static func _ordered_item_ids(inv: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	for id_val in ITEM_PRIORITY_ORDER:
		if int(inv.get(int(id_val), 0)) > 0:
			ids.append(int(id_val))
	var extra: Array[int] = []
	for key in inv.keys():
		var eid := int(key)
		if eid > 0 and int(inv.get(eid, 0)) > 0 and not ids.has(eid):
			extra.append(eid)
	extra.sort()
	ids.append_array(extra)
	return ids


func _rebuild_dynamic_hotbar(prefer_item_id: int = 0) -> void:
	var prev_id := prefer_item_id if prefer_item_id > 0 else _active_item_id()
	var collected := _ordered_item_ids(_inventory)

	if _pinned_item_id > 0 and int(_inventory.get(_pinned_item_id, 0)) <= 0:
		_pinned_item_id = 0

	if collected.size() > MAX_HOTBAR_SLOTS:
		var keep := collected.slice(0, MAX_HOTBAR_SLOTS)
		if _pinned_item_id > 0 and not keep.has(_pinned_item_id):
			keep[MAX_HOTBAR_SLOTS - 1] = _pinned_item_id
		_hotbar_items = keep
	else:
		_hotbar_items = collected

	# Bare hands (-1) stay selected until the player deliberately picks an item.
	_selected_slot = _hotbar_items.find(prev_id) if prev_id > 0 else -1

	if _hotbar_row != null:
		_hotbar_row.visible = not _hotbar_items.is_empty()
	if _empty_hotbar_label != null:
		_empty_hotbar_label.visible = _hotbar_items.is_empty()

	for i in range(_hotbar_panels.size()):
		if i < _hotbar_items.size():
			var item_id: int = _hotbar_items[i]
			var meta: Dictionary = _item_meta(item_id)
			_hotbar_panels[i].visible = true
			_hotbar_key_labels[i].text = "%d %s" % [i + 1, String(meta["name"])]
			_populate_slot_icon(_hotbar_swatches[i], item_id)
			_hotbar_counts[i].text = str(int(_inventory.get(item_id, 0)))
		else:
			_hotbar_panels[i].visible = false
	_update_hotbar_visuals()


func _populate_slot_icon(holder: Control, item_id: int, icon_size: Vector2 = Vector2(34, 28)) -> void:
	for c in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	holder.add_child(_ItemIcon.new(item_id, icon_size))


func _build_menu_ui() -> void:
	_menu_overlay = CenterContainer.new()
	_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_layer.add_child(_menu_overlay)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(UI_NAVY_BG, UI_BRASS, 1))
	_menu_overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "POPGUN — NEW NASSAU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UI_GOLD_TEXT)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Golden Age of Piracy · Caribbean Island Sandbox"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", UI_TEAL_SUB)
	vbox.add_child(subtitle)

	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 8)
	vbox.add_child(addr_row)
	var addr_lbl := Label.new()
	addr_lbl.text = "Server:"
	addr_lbl.custom_minimum_size = Vector2(72, 0)
	addr_row.add_child(addr_lbl)
	_addr_edit = LineEdit.new()
	_addr_edit.text = _last_server if not _last_server.is_empty() else default_server
	_addr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_row.add_child(_addr_edit)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	vbox.add_child(name_row)
	var name_lbl := Label.new()
	name_lbl.text = "Pirate:"
	name_lbl.custom_minimum_size = Vector2(72, 0)
	name_row.add_child(name_lbl)
	_name_edit = LineEdit.new()
	_name_edit.text = _player_name
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_edit)

	var audio_row := HBoxContainer.new()
	audio_row.add_theme_constant_override("separation", 8)
	vbox.add_child(audio_row)

	_music_toggle = CheckButton.new()
	_music_toggle.text = "Music"
	_music_toggle.button_pressed = _music_enabled
	_music_toggle.focus_mode = Control.FOCUS_NONE
	_music_toggle.toggled.connect(func(_on: bool) -> void: _apply_audio_settings())
	audio_row.add_child(_music_toggle)

	_music_vol_slider = HSlider.new()
	_music_vol_slider.min_value = 0
	_music_vol_slider.max_value = 100
	_music_vol_slider.step = 5
	_music_vol_slider.value = _music_volume
	_music_vol_slider.editable = _music_enabled
	_music_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_vol_slider.focus_mode = Control.FOCUS_NONE
	_music_vol_slider.value_changed.connect(func(_v: float) -> void: _apply_audio_settings())
	audio_row.add_child(_music_vol_slider)

	_music_vol_lbl = Label.new()
	_music_vol_lbl.text = "%d%%" % _music_volume
	_music_vol_lbl.custom_minimum_size = Vector2(40, 0)
	_music_vol_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	audio_row.add_child(_music_vol_lbl)

	_fullscreen_toggle = CheckButton.new()
	_fullscreen_toggle.text = "Fullscreen (F11 / Alt+Enter)"
	_fullscreen_toggle.button_pressed = _fullscreen
	_fullscreen_toggle.focus_mode = Control.FOCUS_NONE
	_fullscreen_toggle.toggled.connect(_set_fullscreen)
	vbox.add_child(_fullscreen_toggle)

	_telemetry_toggle = CheckButton.new()
	_telemetry_toggle.text = "Telemetry (F3)"
	_telemetry_toggle.button_pressed = _telemetry_on
	_telemetry_toggle.focus_mode = Control.FOCUS_NONE
	_telemetry_toggle.toggled.connect(_set_telemetry)
	vbox.add_child(_telemetry_toggle)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	_connect_btn = Button.new()
	_connect_btn.text = "Set Sail"
	_connect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connect_btn.pressed.connect(_on_connect_pressed)
	btn_row.add_child(_connect_btn)

	_resume_btn = Button.new()
	_resume_btn.text = "Resume"
	_resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resume_btn.visible = false
	_resume_btn.pressed.connect(func() -> void: _set_overlay_state(false, false, false))
	btn_row.add_child(_resume_btn)

	_status_label = Label.new()
	_status_label.text = "Start popgun-survival on 127.0.0.1:7777 and click Set Sail."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_status_label)


func _build_inv_ui() -> void:
	_inv_overlay = CenterContainer.new()
	_inv_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inv_overlay.visible = false
	_hud_layer.add_child(_inv_overlay)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(UI_NAVY_BG, UI_BRASS, 1))
	_inv_overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "CASTAWAY SATCHEL — COLLECTED ITEMS (I / TAB / ESC)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", UI_GOLD_TEXT)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Only items you have actually gathered appear here and on your belt. Click any item to equip it in hand."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", UI_TEAL_SUB)
	vbox.add_child(sub)

	_inv_empty_label = Label.new()
	_inv_empty_label.text = "Your satchel is currently empty.\nAim at a Coconut Palm or Stone boulder and click [LMB], or salvage a Shipwreck Chest [E / LMB]!"
	_inv_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inv_empty_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_inv_empty_label)

	_inv_grid = GridContainer.new()
	_inv_grid.columns = 3
	_inv_grid.add_theme_constant_override("h_separation", 8)
	_inv_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(_inv_grid)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)

	var to_craft := Button.new()
	to_craft.text = "Open Shipwright & Crafting Guide [C]"
	to_craft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to_craft.pressed.connect(func() -> void:
		_set_overlay_state(false, false, true)
		_sync_inventory(true)
	)
	footer.add_child(to_craft)

	var close_btn := Button.new()
	close_btn.text = "Close [ESC]"
	close_btn.custom_minimum_size = Vector2(120, 0)
	close_btn.pressed.connect(func() -> void: _set_overlay_state(false, false, false))
	footer.add_child(close_btn)


func _refresh_inv_ui() -> void:
	if _inv_grid == null:
		return
	for c in _inv_grid.get_children():
		_inv_grid.remove_child(c)
		c.queue_free()

	var collected_ids := _ordered_item_ids(_inventory)
	_inv_empty_label.visible = collected_ids.is_empty()
	_inv_grid.visible = not collected_ids.is_empty()

	var equipped := _active_item_id()
	for iid in collected_ids:
		var target_id := iid
		_inv_grid.add_child(_make_slot_button(iid, int(_inventory.get(iid, 0)), iid == equipped, func() -> void: _equip_from_satchel(target_id)))


# Button with an illustrated icon, item name and stack count (satchel and chest panels).
func _make_slot_button(item_id: int, qty: int, marked: bool, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(190, 40)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.offset_right = -6
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)
	row.add_child(_ItemIcon.new(item_id, Vector2(34, 30)))
	var name_lbl := Label.new()
	name_lbl.text = String(_item_meta(item_id)["full"]) + (" ★" if marked else "")
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)
	var count_lbl := Label.new()
	count_lbl.text = "×%d" % qty
	count_lbl.add_theme_font_size_override("font_size", 13)
	count_lbl.add_theme_color_override("font_color", UI_GOLD_TEXT)
	count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(count_lbl)
	btn.pressed.connect(on_press)
	return btn


func _build_chest_ui() -> void:
	_chest_overlay = CenterContainer.new()
	_chest_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chest_overlay.visible = false
	_hud_layer.add_child(_chest_overlay)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style(UI_NAVY_BG, UI_BRASS, 1))
	_chest_overlay.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 12)
	vbox.add_child(head)
	_chest_lid = _ChestLid.new()
	head.add_child(_chest_lid)
	_chest_title = Label.new()
	_chest_title.add_theme_font_size_override("font_size", 18)
	_chest_title.add_theme_color_override("font_color", UI_GOLD_TEXT)
	head.add_child(_chest_title)

	var sub := Label.new()
	sub.text = "Click: move 1  ·  Shift+Click: move whole stack  ·  ESC / E: close without taking anything"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", UI_TEAL_SUB)
	vbox.add_child(sub)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	vbox.add_child(columns)
	_chest_grid = _build_chest_column(columns, "SHARED CHEST  →  click to take")
	_bag_grid = _build_chest_column(columns, "YOUR SATCHEL  →  click to store")

	var close_btn := Button.new()
	close_btn.text = "Close [ESC]"
	close_btn.pressed.connect(_close_chest_ui)
	vbox.add_child(close_btn)


func _build_chest_column(parent: Control, title_text: String) -> GridContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	parent.add_child(col)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", UI_BRASS)
	col.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(404, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	return grid


func _fill_item_grid(grid: GridContainer, items: Dictionary, from_chest: bool) -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for iid in _ordered_item_ids(items):
		var target_id := iid
		var qty := int(items.get(iid, 0))
		grid.add_child(_make_slot_button(iid, qty, false, func() -> void: _on_chest_slot_pressed(target_id, from_chest)))


# The rebuild signature (chest rev + bag contents) avoids recreating buttons every frame.
func _update_chest_ui(delta: float) -> void:
	if not _chest_open:
		return
	var chest: Dictionary = _client.get_chest()
	if chest.is_empty():
		_chest_wait -= delta
		if _chest_synced or _chest_wait <= 0.0:
			_flash_hint("The chest closed.")
			_close_chest_ui()
		return
	_chest_synced = true
	# The panes appear only after the physical lid has finished opening.
	_chest_reveal = maxf(0.0, _chest_reveal - delta)
	if not _chest_shown:
		if _chest_reveal > 0.0:
			return
		_chest_shown = true
		_chest_overlay.visible = true
	var sig := "%d:%d,%d,%d|%s" % [int(chest["rev"]), int(chest["x"]), int(chest["y"]), int(chest["z"]), _last_inv_signature]
	if sig != _chest_sig:
		_chest_sig = sig
		_chest_title.text = "SHIPWRECK CHEST  (%d, %d, %d)" % [int(chest["x"]), int(chest["y"]), int(chest["z"])]
		_fill_item_grid(_chest_grid, chest["items"], true)
		_fill_item_grid(_bag_grid, _inventory, false)
	_chest_lid.open = move_toward(_chest_lid.open, 1.0, delta * 3.5)
	_chest_lid.queue_redraw()


func _on_chest_slot_pressed(item_id: int, from_chest: bool) -> void:
	# One request at a time so each transfer carries the revision of the latest sync.
	if _client.pending_action_count() > 0:
		return
	var source: Dictionary = _client.get_chest().get("items", {}) if from_chest else _inventory
	var stack := int(source.get(item_id, 0))
	if stack <= 0:
		return
	var qty := stack if Input.is_key_pressed(KEY_SHIFT) else 1
	if _client.chest_transfer(item_id, qty, not from_chest):
		_play_sfx(_sfx_chop, 1.2, 1.3)


func _open_chest_ui(pos: Vector3i) -> void:
	_chest_synced = false
	_chest_wait = 2.5
	_chest_sig = ""
	_chest_pos = pos
	_chest_reveal = 0.0
	_chest_lid.open = 0.0
	_chest_title.text = "OPENING CHEST…"
	_fill_item_grid(_chest_grid, {}, true)
	_fill_item_grid(_bag_grid, _inventory, false)
	_set_overlay_state(false, false, false, true)
	_chest_shown = true
	if _chest_overlay != null:
		_chest_overlay.visible = true


func _close_chest_ui() -> void:
	_set_overlay_state(false, false, false)


func _flash_hint(text: String) -> void:
	_hint_text = text
	_hint_timer = 2.4


func _equip_from_satchel(item_id: int) -> void:
	if int(_inventory.get(item_id, 0)) <= 0:
		return
	_pinned_item_id = item_id
	_rebuild_dynamic_hotbar(item_id)
	_set_overlay_state(false, false, false)


func _build_craft_ui() -> void:
	_craft_overlay = CenterContainer.new()
	_craft_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_craft_overlay.visible = false
	_hud_layer.add_child(_craft_overlay)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(UI_NAVY_BG, UI_BRASS, 1))
	_craft_overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "CRAFTING GUIDE (C / ESC)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", UI_GOLD_TEXT)
	vbox.add_child(title)

	var guide_lbl := Label.new()
	guide_lbl.text = "[LMB] Gather  ·  [RMB] Place  ·  [E] Chest  ·  [F] Eat  ·  [Bench] = near Shipwright Bench"
	guide_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_lbl.add_theme_font_size_override("font_size", 11)
	guide_lbl.add_theme_color_override("font_color", UI_TEAL_SUB)
	vbox.add_child(guide_lbl)

	_bench_status_label = Label.new()
	_bench_status_label.text = ""
	_bench_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bench_status_label.add_theme_font_size_override("font_size", 12)
	_bench_status_label.add_theme_color_override("font_color", UI_GOLD_TEXT)
	vbox.add_child(_bench_status_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(grid)

	_craft_recipe_labels.clear()
	_craft_ing_labels.clear()
	_craft_buttons.clear()

	for r in RECIPES:
		var rec: Dictionary = r
		var recipe_id: int = int(rec["id"])
		var out_id: int = int(rec["out_id"])
		var out_qty: int = int(rec.get("out_qty", 1))
		var needs_bench: bool = bool(rec.get("bench", false))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.13, 0.18, 0.90), UI_BRASS_DIM, 1))
		grid.add_child(card)

		var cm := MarginContainer.new()
		cm.add_theme_constant_override("margin_left", 8)
		cm.add_theme_constant_override("margin_right", 8)
		cm.add_theme_constant_override("margin_top", 5)
		cm.add_theme_constant_override("margin_bottom", 5)
		card.add_child(cm)

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		cm.add_child(row)

		# Visual output icon + caption
		var out_col := VBoxContainer.new()
		out_col.custom_minimum_size = Vector2(96, 0)
		out_col.alignment = BoxContainer.ALIGNMENT_CENTER
		out_col.add_theme_constant_override("separation", 1)
		row.add_child(out_col)

		var out_icon_box := CenterContainer.new()
		out_icon_box.custom_minimum_size = Vector2(36, 30)
		_populate_slot_icon(out_icon_box, out_id, Vector2(34, 28))
		out_col.add_child(out_icon_box)

		var out_lbl := Label.new()
		var qty_tag := " ×%d" % out_qty if out_qty > 1 else ""
		out_lbl.text = "%s%s" % [String(rec["name"]), qty_tag]
		out_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		out_lbl.add_theme_font_size_override("font_size", 10)
		out_lbl.add_theme_color_override("font_color", UI_GOLD_TEXT if needs_bench else Color(0.95, 0.95, 0.92))
		out_col.add_child(out_lbl)
		_craft_recipe_labels.append(out_lbl)

		var arrow := Label.new()
		arrow.text = "←"
		arrow.add_theme_font_size_override("font_size", 14)
		arrow.add_theme_color_override("font_color", UI_BRASS)
		row.add_child(arrow)

		# Visual ingredient icons + live have/need counters
		var ing_row := HBoxContainer.new()
		ing_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ing_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		ing_row.add_theme_constant_override("separation", 8)
		row.add_child(ing_row)

		var ing_entries: Array = []
		var reqs: Array = rec["inputs"]
		for req_var in reqs:
			var req: Array = req_var
			var req_id: int = int(req[0])
			var req_qty: int = int(req[1])
			var rmeta: Dictionary = _item_meta(req_id)

			var ing_col := VBoxContainer.new()
			ing_col.alignment = BoxContainer.ALIGNMENT_CENTER
			ing_col.add_theme_constant_override("separation", 1)
			ing_row.add_child(ing_col)

			var ing_icon := CenterContainer.new()
			ing_icon.custom_minimum_size = Vector2(28, 24)
			_populate_slot_icon(ing_icon, req_id, Vector2(26, 22))
			ing_col.add_child(ing_icon)

			var cnt_lbl := Label.new()
			cnt_lbl.text = "0/%d" % req_qty
			cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cnt_lbl.add_theme_font_size_override("font_size", 10)
			ing_col.add_child(cnt_lbl)

			var name_lbl := Label.new()
			name_lbl.text = String(rmeta["name"])
			name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_lbl.add_theme_font_size_override("font_size", 9)
			name_lbl.add_theme_color_override("font_color", UI_TEAL_SUB)
			ing_col.add_child(name_lbl)

			ing_entries.append({"lbl": cnt_lbl, "id": req_id, "need": req_qty})
		_craft_ing_labels.append(ing_entries)

		var btn := Button.new()
		btn.text = "Bench" if needs_bench else "Craft"
		btn.custom_minimum_size = Vector2(62, 34)
		btn.pressed.connect(func() -> void: _on_craft_pressed(recipe_id, out_id))
		row.add_child(btn)
		_craft_buttons.append(btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)

	var to_inv := Button.new()
	to_inv.text = "Open Castaway Satchel [I]"
	to_inv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to_inv.pressed.connect(func() -> void:
		_set_overlay_state(false, true, false)
		_sync_inventory(true)
	)
	footer.add_child(to_inv)

	var close_btn := Button.new()
	close_btn.text = "Close [ESC]"
	close_btn.custom_minimum_size = Vector2(120, 0)
	close_btn.pressed.connect(func() -> void: _set_overlay_state(false, false, false))
	footer.add_child(close_btn)


func _refresh_craft_ui() -> void:
	var bench_near := _has_nearby_workbench()
	if _bench_status_label != null:
		_bench_status_label.text = (
			"Shipwright Bench nearby — all recipes unlocked"
			if bench_near
			else "Hand crafting only — place a Shipwright Bench to unlock [Bench] recipes"
		)
	for i in range(RECIPES.size()):
		var rec: Dictionary = RECIPES[i]
		var needs_bench: bool = bool(rec.get("bench", false))
		var can_craft := (not needs_bench) or bench_near
		if i < _craft_ing_labels.size():
			for entry_var in _craft_ing_labels[i]:
				var entry: Dictionary = entry_var
				var req_id: int = int(entry["id"])
				var req_qty: int = int(entry["need"])
				var have_qty: int = int(_inventory.get(req_id, 0))
				var ok := have_qty >= req_qty
				if not ok:
					can_craft = false
				var cnt_lbl: Label = entry["lbl"]
				cnt_lbl.text = "%d/%d" % [have_qty, req_qty]
				cnt_lbl.add_theme_color_override("font_color", Color(0.42, 0.94, 0.54) if ok else Color(0.96, 0.45, 0.42))
		if i < _craft_buttons.size():
			var btn := _craft_buttons[i]
			btn.text = "Craft" if (not needs_bench or bench_near) else "Bench"
			btn.disabled = not can_craft


func _on_craft_pressed(recipe_id: int, out_id: int) -> void:
	if not _client.craft_recipe(recipe_id):
		return
	_pinned_item_id = out_id
	_sync_inventory(true)


func _apply_launch_args() -> void:
	var auto_server := ""
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg.begins_with("--server="):
			auto_server = arg.substr(9).strip_edges()
		elif arg == "--server" and i + 1 < args.size():
			i += 1
			auto_server = args[i].strip_edges()
		elif arg.begins_with("popgun-survival://"):
			auto_server = arg.substr(18).strip_edges().trim_suffix("/")
		elif arg.begins_with("--name="):
			_name_edit.text = arg.substr(7).strip_edges()
		i += 1
	if not auto_server.is_empty():
		_addr_edit.text = auto_server
		_on_connect_pressed()


func _remember_connected_server() -> void:
	var addr := _sanitize_server_addr(_pending_addr)
	if not addr.is_empty():
		_last_server = addr if addr.contains(":") else "%s:7777" % addr
		_save_profile_cfg()


func _on_connect_pressed() -> void:
	if _client.is_connected_to_server():
		_client.disconnect_from_server()
		return
	var addr := _addr_edit.text.strip_edges()
	if addr.is_empty():
		addr = default_server
		_addr_edit.text = addr
	_save_player_name(_name_edit.text)
	_client.set_player_name(_player_name)
	_status_label.text = "Connecting to %s as %s..." % [addr, _player_name]
	_pending_addr = addr
	_client.connect_to(addr)


func _set_overlay_state(menu: bool, inv: bool, craft: bool, chest: bool = false) -> void:
	var was_chest := _chest_open
	_menu_open = menu
	_inv_open = inv and not menu
	_craft_open = craft and not menu and not _inv_open
	_chest_open = chest and not menu and not _inv_open and not _craft_open
	if was_chest and not _chest_open:
		_client.close_chest()
	_chest_shown = _chest_shown and _chest_open
	if _chest_overlay != null:
		_chest_overlay.visible = _chest_open and _chest_shown
	if _menu_overlay != null:
		_menu_overlay.visible = _menu_open
	if _inv_overlay != null:
		_inv_overlay.visible = _inv_open
	if _craft_overlay != null:
		_craft_overlay.visible = _craft_open
	var playing := not _menu_open and not _inv_open and not _craft_open and not _chest_open
	if _crosshair != null:
		_crosshair.visible = playing
	if playing:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null:
			focused.release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if playing else Input.MOUSE_MODE_VISIBLE
	if not playing:
		_cancel_break()
		_client.set_move_override(0.0, 0.0)
		_client.set_fire_input(false)
	_set_music_mode("menu" if _menu_open else "gameplay")
	if _ocean_player != null:
		if not _menu_open:
			if not _ocean_player.playing:
				_ocean_player.play()
		elif _ocean_player.playing:
			_ocean_player.stop()
	if _menu_open:
		if _stream_player != null and _stream_player.playing:
			_stream_player.stop()
		if _wind_player != null and _wind_player.playing:
			_wind_player.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_cancel_break()


# `_input` so the shortcuts work while a menu control holds focus.
func _input(event: InputEvent) -> void:
	# Wheel & macOS Magic Mouse / trackpad pan-scroll while playing (menus keep ScrollContainers).
	var can_wheel := _client.is_connected_to_server() and not (_menu_open or _inv_open or _craft_open or _chest_open)
	if event is InputEventMouseButton:
		var wb := event as InputEventMouseButton
		if wb.pressed and can_wheel and (wb.button_index == MOUSE_BUTTON_WHEEL_UP or wb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var now_ms := Time.get_ticks_msec()
			var factor := wb.factor if wb.factor > 0.0 else 1.0
			# Smooth/momentum scroll mice (macOS) send many fractional ticks; throttle them.
			if factor < 0.95:
				if now_ms - _wheel_last_ms > 150:
					_wheel_accum = 0.0
				_wheel_last_ms = now_ms
				_wheel_accum += (-factor if wb.button_index == MOUSE_BUTTON_WHEEL_UP else factor)
				if absf(_wheel_accum) >= 0.6 and now_ms - _wheel_step_ms >= 120:
					_cycle_held_item(-1 if _wheel_accum < 0.0 else 1)
					_wheel_accum = 0.0
					_wheel_step_ms = now_ms
			else:
				_cycle_held_item(-1 if wb.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
				_wheel_step_ms = now_ms
			get_viewport().set_input_as_handled()
		return
	if event is InputEventPanGesture:
		if can_wheel:
			var pg := event as InputEventPanGesture
			if absf(pg.delta.y) > absf(pg.delta.x):
				var now_ms := Time.get_ticks_msec()
				if now_ms - _wheel_last_ms > 150:
					_wheel_accum = 0.0
				_wheel_last_ms = now_ms
				_wheel_accum += pg.delta.y
				if absf(_wheel_accum) >= 0.6 and now_ms - _wheel_step_ms >= 120:
					_cycle_held_item(-1 if _wheel_accum < 0.0 else 1)
					_wheel_accum = 0.0
					_wheel_step_ms = now_ms
				get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_F3:
		_set_telemetry(not _telemetry_on)
		get_viewport().set_input_as_handled()
		return
	var alt_enter := ke.alt_pressed and (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER)
	if ke.keycode == KEY_F11 or alt_enter:
		_set_fullscreen(not _fullscreen)
		get_viewport().set_input_as_handled()


# Cycles bare hands + every owned item (also beyond the 9 belt slots, via the pin).
func _cycle_held_item(step: int) -> void:
	_cancel_break()
	var owned := _ordered_item_ids(_inventory)
	var current := _active_item_id()
	var index := owned.find(current) + 1 if current > 0 else 0
	index = posmod(index + step, owned.size() + 1)
	if index == 0:
		_selected_slot = -1
		_update_hotbar_visuals()
		return
	var target := owned[index - 1]
	if _hotbar_items.has(target):
		_selected_slot = _hotbar_items.find(target)
		_update_hotbar_visuals()
	else:
		_pinned_item_id = target
		_rebuild_dynamic_hotbar(target)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var rb := event as InputEventMouseButton
		if rb.button_index == MOUSE_BUTTON_LEFT and not rb.pressed:
			_cancel_break()
			return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		var is_e := ke.keycode == KEY_E or ke.physical_keycode == KEY_E
		if ke.keycode == KEY_ESCAPE:
			if _inv_open or _craft_open or _chest_open:
				_set_overlay_state(false, false, false)
			elif _client.is_connected_to_server():
				_set_overlay_state(not _menu_open, false, false)
			return
		if _chest_open and is_e:
			_close_chest_ui()
			return
		if not _menu_open and not _chest_open and _client.is_connected_to_server():
			if ke.keycode == KEY_I or ke.keycode == KEY_TAB:
				_set_overlay_state(false, not _inv_open, false)
				if _inv_open:
					_sync_inventory(true)
				return
			if ke.keycode == KEY_C:
				_set_overlay_state(false, false, not _craft_open)
				if _craft_open:
					_sync_inventory(true)
				return
		if _menu_open or _inv_open or _craft_open or _chest_open:
			return
		if ke.keycode == KEY_0:
			_cancel_break()
			_selected_slot = -1
			_update_hotbar_visuals()
			return
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_9:
			_cancel_break()
			var idx := int(ke.keycode - KEY_1)
			if idx < _hotbar_items.size():
				_selected_slot = idx
				_update_hotbar_visuals()
			return
		if is_e:
			_on_interact_pressed()
			return
		if ke.keycode == KEY_F:
			_try_consume_food()
			return

	if _menu_open or _inv_open or _craft_open or _chest_open:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_yaw = wrapf(_yaw - mm.relative.x * MOUSE_SENSITIVITY, -PI, PI)
		_pitch = clampf(_pitch - mm.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)
		_camera_rig.rotation.y = _yaw
		_camera.rotation.x = _pitch
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_on_primary_action()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_on_secondary_action()


func _process(delta: float) -> void:
	_update_telemetry(delta)
	_sea_anim_time += delta
	_sync_fullscreen_state(delta)
	if _action_cd > 0.0:
		_action_cd = maxf(0.0, _action_cd - delta)
	if _fp_swing_timer > 0.0:
		_fp_swing_timer = maxf(0.0, _fp_swing_timer - delta)
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 1.9)
	if _debris_jolt > 0.0:
		_debris_jolt = maxf(0.0, _debris_jolt - delta * 2.8)
	if _debris_alert_timer > 0.0:
		_debris_alert_timer = maxf(0.0, _debris_alert_timer - delta)

	_animate_sky_and_ships(delta)

	var connected := _client.is_connected_to_server()
	if connected and not _was_connected:
		_was_connected = true
		_remember_connected_server()
		_last_debris_seq = -1
		_connect_btn.text = "Disconnect"
		_resume_btn.visible = true
		_nassau_banner.visible = true
		_status_label.text = "Connected as %s (#%d)" % [_player_name, _client.get_player_id()]
		_set_overlay_state(false, false, false)
	elif not connected and _was_connected:
		_was_connected = false
		_connect_btn.text = "Set Sail"
		_resume_btn.visible = false
		_nassau_banner.visible = false
		_prompt_label.text = ""
		_status_label.text = _client.get_status_text()
		_clear_world_state()
		_set_overlay_state(true, false, false)

	if not connected:
		_stats_label.text = _client.get_status_text()
		if _water_tint != null:
			_water_tint.color.a = 0.0
		if _damage_vignette != null:
			_damage_vignette.color.a = 0.0
		return

	_island_state = _client.get_island_state()
	var dseq: int = int(_island_state.get("debris_seq", 0))
	if _last_debris_seq < 0:
		_last_debris_seq = dseq
	elif dseq != _last_debris_seq:
		_last_debris_seq = dseq
		_damage_flash = 1.0
		_debris_jolt = 1.0
		_debris_alert_timer = 3.2
		_play_sfx(_sfx_debris_hit, 0.88, 1.06)

	_sync_entities(delta)
	_push_movement_input()
	_sync_inventory()
	_update_chunks()
	if _ocean_bounds_dirty:
		_update_ocean_skirt()
	_update_water_and_ambient_audio(delta)
	_update_target_ray()
	_update_break_hold(delta)
	_update_chest_ui(delta)
	_hint_timer = maxf(0.0, _hint_timer - delta)
	_heal_flash = maxf(0.0, _heal_flash - delta * 1.4)
	_update_first_person_hand(delta)
	_update_chest_lids(delta)
	_update_torch_lights()
	_update_hud()


static func _compute_daylight(time_permille: int) -> float:
	# Mirrors `island_time_permille` / `is_island_night` (`680..920` = tropical night).
	var t := posmod(time_permille, 1000)
	if t < 540:
		return 1.0
	if t < 680:
		var u := float(t - 540) / 140.0
		return lerpf(1.0, 0.16, u * u * (3.0 - 2.0 * u))
	if t < 910:
		return 0.16
	var d := float(t - 910) / 90.0
	return lerpf(0.16, 1.0, d * d * (3.0 - 2.0 * d))


func _animate_sky_and_ships(delta: float) -> void:
	var weather: int = int(_island_state.get("weather", 0))
	var wind_pct: int = int(_island_state.get("wind_pct", 18))
	var sheltered: bool = bool(_island_state.get("sheltered", false))
	var time_pm: int = int(_island_state.get("time_permille", 140))

	var target_storm := 0.0
	if weather == 1:
		target_storm = 0.52
	elif weather == 2:
		target_storm = 1.0
	elif weather >= 3:
		target_storm = 0.25
	_storm_visual = lerpf(_storm_visual, target_storm, clampf(delta * 1.4, 0.0, 1.0))
	_materials.set_storm_factor(_storm_visual)

	var target_daylight := _compute_daylight(time_pm)
	_daylight_visual = lerpf(_daylight_visual, target_daylight, clampf(delta * 2.2, 0.0, 1.0))
	_materials.set_daylight_factor(_daylight_visual)
	var night_t := clampf((1.0 - _daylight_visual) / 0.84, 0.0, 1.0)
	var dusk_t := sin(night_t * PI)

	if _sky_mat != null and _env != null and _sun != null:
		var day_top := Color(0.08, 0.42, 0.78)
		var dusk_top := Color(0.18, 0.16, 0.36)
		var night_top := Color(0.015, 0.030, 0.075)
		var sky_top := day_top.lerp(night_top, night_t).lerp(dusk_top, dusk_t * 0.45)

		var day_hor := Color(0.62, 0.86, 0.96)
		var dusk_hor := Color(0.92, 0.46, 0.24)
		var night_hor := Color(0.05, 0.10, 0.18)
		var sky_hor := day_hor.lerp(night_hor, night_t).lerp(dusk_hor, dusk_t * 0.65)

		_sky_mat.sky_top_color = sky_top.lerp(Color(0.05, 0.07, 0.10), _storm_visual * 0.85)
		_sky_mat.sky_horizon_color = sky_hor.lerp(Color(0.11, 0.14, 0.18), _storm_visual * 0.85)
		_sky_mat.ground_horizon_color = sky_hor.darkened(0.18)
		_env.fog_light_color = sky_hor.lerp(Color(0.12, 0.15, 0.20), _storm_visual * 0.85)
		_env.fog_depth_begin = lerpf(130.0, 24.0, _storm_visual)
		_env.fog_depth_end = lerpf(295.0, 88.0, _storm_visual)
		_env.fog_sky_affect = lerpf(0.0, 0.40, _storm_visual)
		_env.ambient_light_energy = lerpf(0.84, 0.24, night_t) * lerpf(1.0, 0.65, _storm_visual)

		var sun_pitch := lerpf(-18.0, -72.0, sin(clampf(float(time_pm) / 580.0, 0.0, 1.0) * PI))
		if night_t > 0.55:
			sun_pitch = -36.0
		_sun.rotation_degrees = Vector3(sun_pitch, 36.0 + float(time_pm) * 0.18, 0.0)
		var sun_day_col := Color(1.0, 0.95, 0.84).lerp(Color(1.0, 0.58, 0.32), dusk_t * 0.75)
		var moon_col := Color(0.46, 0.60, 0.86)
		_sun.light_color = sun_day_col.lerp(moon_col, night_t).lerp(Color(0.50, 0.56, 0.66), _storm_visual * 0.7)
		_sun.light_energy = lerpf(1.45, 0.22, night_t) * lerpf(1.0, 0.35, _storm_visual)

	if _cloud_mat != null:
		var base_cloud := Color(0.98, 0.98, 1.0).lerp(Color(0.18, 0.22, 0.32), night_t)
		base_cloud = base_cloud.lerp(Color(0.95, 0.60, 0.42), dusk_t * 0.42)
		_cloud_mat.albedo_color = base_cloud.lerp(Color(0.14, 0.16, 0.20), _storm_visual * 0.88)

	var cloud_speed := 1.4 + float(wind_pct) * 0.08
	for cluster in _cloud_clusters:
		cluster.position.x += cloud_speed * delta
		cluster.position.z += cloud_speed * 0.35 * delta
		if cluster.position.x > 220.0:
			cluster.position.x = -260.0
		if cluster.position.z > 220.0:
			cluster.position.z = -260.0

	if _rain_root != null:
		var raining := _storm_visual > 0.22 and not sheltered
		_rain_root.visible = raining
		if raining:
			var fall_speed := lerpf(15.0, 28.0, _storm_visual)
			if _rain_mat != null:
				_rain_mat.albedo_color = Color(0.76, 0.86, 0.96, lerpf(0.22, 0.56, _storm_visual))
			for smi in _rain_streaks:
				smi.position.y -= fall_speed * delta
				smi.position.x -= fall_speed * 0.24 * delta
				if smi.position.y < -3.5:
					smi.position.y = 7.0
					smi.position.x = fposmod(smi.position.x + 11.5, 18.0) - 9.0

	if _debris_root != null:
		var debris_active := (weather == 2 or _storm_visual > 0.65) and not sheltered
		_debris_root.visible = debris_active
		if debris_active:
			var gust := lerpf(11.0, 21.0, _storm_visual)
			for i in range(_debris_pieces.size()):
				var piece: Node3D = _debris_pieces[i]
				piece.position.x -= gust * delta
				piece.position.z += gust * 0.36 * delta
				piece.position.y += sin(_sea_anim_time * 4.5 + float(i)) * 1.4 * delta - 1.6 * delta
				piece.rotation.x += (3.2 + float(i % 4) * 0.9) * delta
				piece.rotation.z += (4.1 + float(i % 3) * 1.1) * delta
				if piece.position.x < -11.5 or piece.position.y < -2.6:
					piece.position.x = 11.0 + float(i % 5) * 0.6
					piece.position.z = fposmod(piece.position.z + 9.7, 22.0) - 11.0
					piece.position.y = 1.6 + float(i % 6) * 0.65

	if _camera != null:
		var storm_shake := sin(_sea_anim_time * 13.0) * 0.012 * _storm_visual if (weather == 2 and not sheltered) else 0.0
		var hit_jolt := sin(_sea_anim_time * 34.0) * 0.055 * _debris_jolt
		_camera.rotation.z = storm_shake + hit_jolt

	if _damage_vignette != null:
		_damage_vignette.color.a = clampf(_damage_flash * 0.38, 0.0, 0.42)

	var ships_anchored: int = int(_island_state.get("ships_anchored", 0))
	var wave_scale := 1.0 + _storm_visual * 1.8
	for i in range(_ship_nodes.size()):
		var ship: Node3D = _ship_nodes[i]
		ship.visible = i < ships_anchored
		if ship.visible:
			var spot: Dictionary = ANCHORED_SHIP_SPOTS[i]
			var bp: Vector3 = spot["pos"]
			var ph := _sea_anim_time * 1.15 + float(i) * 1.7
			ship.position.y = bp.y + sin(ph) * 0.12 * wave_scale
			ship.rotation.z = sin(ph * 0.85) * 0.032 * wave_scale
			ship.rotation.x = cos(ph * 0.72) * 0.018 * wave_scale


func _update_water_and_ambient_audio(delta: float) -> void:
	var px := int(floor(_my_pos.x))
	var pz := int(floor(_my_pos.z))
	var foot_y := int(floor(_my_pos.y + 0.18))
	var chest_y := int(floor(_my_pos.y + 1.05))
	var eye_y := int(floor(_my_pos.y + EYE_HEIGHT))

	var foot_water := _client.get_block(px, foot_y, pz) == VoxelMesher.BLOCK_WATER
	var chest_water := _client.get_block(px, chest_y, pz) == VoxelMesher.BLOCK_WATER
	var eye_water := _client.get_block(px, eye_y, pz) == VoxelMesher.BLOCK_WATER
	if chest_water or (_my_pos.y < float(VoxelMesher.SEA_LEVEL) - 0.05 and foot_water):
		_in_water_state = 2
	elif foot_water:
		_in_water_state = 1
	else:
		_in_water_state = 0

	if _water_tint != null:
		var target_a := 0.34 if eye_water else (0.12 if _in_water_state == 2 else 0.0)
		_water_tint.color.a = lerpf(_water_tint.color.a, target_a, clampf(delta * 8.0, 0.0, 1.0))

	if _menu_open or not _music_enabled:
		if _stream_player != null and _stream_player.playing:
			_stream_player.stop()
		if _wind_player != null and _wind_player.playing:
			_wind_player.stop()
		return

	# Spatialize babbling mountain stream volume based on proximity to upland BLOCK_WATER (`wy > SEA_LEVEL`).
	if _stream_player != null:
		var best_d2 := 9999.0
		var base_y := clampi(int(floor(_my_pos.y)), VoxelMesher.SEA_LEVEL, VoxelMesher.CHUNK_HEIGHT - 2)
		for dy in range(-2, 4):
			var wy := base_y + dy
			if wy <= VoxelMesher.SEA_LEVEL or wy >= VoxelMesher.CHUNK_HEIGHT:
				continue
			for dz in range(-7, 8, 2):
				for dx in range(-7, 8, 2):
					if _client.get_block(px + dx, wy, pz + dz) == VoxelMesher.BLOCK_WATER:
						var d2 := float(dx * dx + dy * dy + dz * dz)
						if d2 < best_d2:
							best_d2 = d2
		if best_d2 < 64.0:
			var prox := clampf(1.0 - sqrt(best_d2) / 8.0, 0.0, 1.0)
			_stream_player.volume_db = linear_to_db(maxf(0.002, prox * 0.26))
			if not _stream_player.playing:
				_stream_player.play()
		elif _stream_player.playing:
			_stream_player.stop()

	if _wind_player != null:
		var sheltered: bool = bool(_island_state.get("sheltered", false))
		var gale_gain := _storm_visual * (0.14 if sheltered else 0.36)
		if gale_gain > 0.02:
			_wind_player.volume_db = linear_to_db(gale_gain)
			if not _wind_player.playing:
				_wind_player.play()
		elif _wind_player.playing:
			_wind_player.stop()


func _push_movement_input() -> void:
	if _menu_open or _inv_open or _craft_open or _chest_open:
		_client.set_move_override(0.0, 0.0)
		_client.set_fire_input(false)
		return

	var forward := 0.0
	var strafe := 0.0
	if Input.is_physical_key_pressed(KEY_W):
		forward += 1.0
	if Input.is_physical_key_pressed(KEY_S):
		forward -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		strafe += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		strafe -= 1.0

	var move_dir := Vector3.ZERO
	if forward != 0.0 or strafe != 0.0:
		var fwd_vec := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var right_vec := Vector3(cos(_yaw), 0.0, -sin(_yaw))
		move_dir = (fwd_vec * forward + right_vec * strafe).normalized()

	# `PopgunClient::set_move_override` negates Z internally and `to_survival_input`
	# negates it back, so world-space `(move_dir.x, move_dir.z)` passes through directly.
	_client.set_move_override(move_dir.x, move_dir.z)
	_client.set_fire_input(Input.is_physical_key_pressed(KEY_SPACE))


## Rendered terrain height under `p` (world), falling back to `fallback_y` when the chunk is not meshed.
func _crab_ground_y(p: Vector3, fallback_y: float) -> float:
	var coord := Vector2i(floori(p.x / float(VoxelMesher.CHUNK_SIZE)), floori(p.z / float(VoxelMesher.CHUNK_SIZE)))
	var entry: Dictionary = _chunk_nodes.get(coord, {})
	if entry.is_empty():
		return fallback_y
	var y := VoxelMesher.terrain_y_at(
		entry["corner_h"],
		entry["column_center_y"],
		p.x - float(coord.x * VoxelMesher.CHUNK_SIZE),
		p.z - float(coord.y * VoxelMesher.CHUNK_SIZE),
	)
	return fallback_y if is_nan(y) else y


func _sync_entities(delta: float) -> void:
	var entities := _client.get_entities()
	var seen_ids: Dictionary = {}
	_entity_cache.clear()
	for e_var in entities:
		var e: Dictionary = e_var
		var eid: int = int(e.get("id", 0))
		var pos := Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0)))
		var kind: int = int(e.get("character", 0))
		var alive: bool = bool(e.get("alive", true))
		var is_carcass: bool = bool(e.get("carcass", false))
		var hp_val: int = int(e.get("hp", 100))
		var weapon_id: int = int(e.get("weapon", 0))
		var shot_seq: int = int(e.get("shot_seq", 0))
		var srv_yaw: float = float(e.get("yaw", 0.0))

		if bool(e.get("is_own", false)):
			if not _has_local_pos or _my_pos.distance_to(pos) > 5.0:
				var first_spawn := not _has_local_pos
				_my_pos = pos
				if first_spawn:
					_yaw = -2.15
					_pitch = -0.04
					_camera_rig.rotation.y = _yaw
					_camera.rotation.x = _pitch
			else:
				_my_pos = _my_pos.lerp(pos, clampf(delta * 18.0, 0.0, 1.0))
			_has_local_pos = true
			var prev_hp := _my_hp
			var new_hp := float(hp_val)
			if new_hp + 0.5 < prev_hp:
				_damage_flash = maxf(_damage_flash, 0.65)
			elif prev_hp > 0.0 and new_hp > prev_hp + 0.5:
				_heal_flash = 0.75
			_my_hp = new_hp
			_my_stamina = float(e.get("shield", 100.0))
			_camera_rig.position = _my_pos + Vector3(0.0, EYE_HEIGHT, 0.0)
			continue

		seen_ids[eid] = true
		var show_actor := alive or is_carcass
		var render_pos := pos + Vector3(0.0, NassauActors.carcass_y_offset(kind) if is_carcass else 0.0, 0.0)
		var is_crab := kind == NassauActors.ENTITY_CRAB
		if is_crab:
			render_pos.y = _crab_ground_y(pos, render_pos.y)
		if show_actor:
			_entity_cache.append({
				"id": eid,
				"kind": kind,
				"pos": pos,
				"hp": hp_val,
				"carcass": is_carcass,
			})

		var avatar: Node3D = _avatars.get(eid)
		var motion: Dictionary = _avatar_motion.get(eid, {})
		var prev_kind: int = int(motion.get("kind", -1))
		if avatar == null or prev_kind != kind:
			if avatar != null and is_instance_valid(avatar):
				avatar.queue_free()
			var owner_seed: int = int(e.get("owner", eid)) + eid * 7
			avatar = NassauActors.build_actor(kind, owner_seed, _pirate_models)
			_avatars_root.add_child(avatar)
			avatar.position = render_pos
			avatar.rotation.y = srv_yaw
			NassauActors.set_actor_carcass(avatar, is_carcass, kind)
			_avatars[eid] = avatar
			motion = {
				"target": render_pos,
				"vel": Vector3.ZERO,
				"kind": kind,
				"shot_seq": shot_seq,
				"action_t": 0.0,
				"carcass": is_carcass,
			}
			_avatar_motion[eid] = motion
		else:
			var prev_target: Vector3 = motion["target"]
			var vel: Vector3 = motion["vel"]
			var prev_seq: int = int(motion.get("shot_seq", shot_seq))
			var was_carcass: bool = bool(motion.get("carcass", false))
			var action_t: float = maxf(0.0, float(motion.get("action_t", 0.0)) - delta)
			if shot_seq != prev_seq:
				action_t = 0.38
			if was_carcass != is_carcass:
				NassauActors.set_actor_carcass(avatar, is_carcass, kind)
			var raw_vel := (render_pos - prev_target) / maxf(delta, 0.001) if render_pos.distance_to(prev_target) < 6.0 else Vector3.ZERO
			vel = vel.lerp(raw_vel, 1.0 - exp(-delta * 8.0))
			motion["target"] = render_pos
			motion["vel"] = vel
			motion["shot_seq"] = shot_seq
			motion["action_t"] = action_t
			motion["carcass"] = is_carcass
			_avatar_motion[eid] = motion

			if avatar.position.distance_to(render_pos) > 8.0:
				avatar.position = render_pos
			else:
				avatar.position = avatar.position.lerp(render_pos, clampf(delta * 14.0, 0.0, 1.0))
			if is_crab:
				# Re-ground at the displayed (interpolated) XZ so the crab never sinks under the beach.
				var carcass_lift := NassauActors.carcass_y_offset(kind) if is_carcass else 0.0
				avatar.position.y = _crab_ground_y(avatar.position, avatar.position.y - carcass_lift) + carcass_lift
				if show_actor and not _entity_cache.is_empty():
					_entity_cache[_entity_cache.size() - 1]["pos"] = avatar.position - Vector3(0.0, carcass_lift, 0.0)

			if not is_carcass:
				var horiz_speed := Vector2(vel.x, vel.z).length()
				var desired_yaw := atan2(-vel.x, -vel.z) if horiz_speed > 0.22 else srv_yaw
				avatar.rotation.y = lerp_angle(avatar.rotation.y, desired_yaw, clampf(delta * 10.0, 0.0, 1.0))
			if show_actor:
				NassauActors.animate_actor(avatar, kind, delta, vel, weapon_id, action_t, _pirate_models, eid)

		avatar.visible = show_actor

	for eid in _avatars.keys():
		if not seen_ids.has(eid):
			var node: Node = _avatars[eid]
			if is_instance_valid(node):
				node.queue_free()
			_avatars.erase(eid)
			_avatar_motion.erase(eid)


func _has_nearby_workbench() -> bool:
	var px := int(floor(_my_pos.x))
	var py := int(floor(_my_pos.y))
	var pz := int(floor(_my_pos.z))
	for dy in range(-2, 4):
		var wy := py + dy
		if wy < 0 or wy >= VoxelMesher.CHUNK_HEIGHT:
			continue
		for dz in range(-6, 7):
			for dx in range(-6, 7):
				if _client.get_block(px + dx, wy, pz + dz) == VoxelMesher.BLOCK_WORKBENCH:
					return true
	return false


func _inventory_signature(inv: Dictionary) -> String:
	var keys := inv.keys()
	keys.sort()
	var parts: Array[String] = []
	for k in keys:
		var qty := int(inv.get(k, 0))
		if qty > 0:
			parts.append("%d:%d" % [int(k), qty])
	return "|".join(parts)


func _sync_inventory(force_refresh: bool = false) -> void:
	_inventory = _client.get_inventory()
	var sig := _inventory_signature(_inventory)
	var changed := force_refresh or (sig != _last_inv_signature)
	if changed:
		_last_inv_signature = sig
		_rebuild_dynamic_hotbar()
		if _inv_open:
			_refresh_inv_ui()
	if _craft_open:
		_refresh_craft_ui()


func _update_first_person_hand(delta: float) -> void:
	if _fp_hand_mount == null:
		return
	var active_id: int = _active_item_id()
	var has_item := active_id > 0 and int(_inventory.get(active_id, 0)) > 0
	var shown_target := active_id if has_item else 0
	if shown_target != _shown_fp_item:
		_shown_fp_item = shown_target
		NassauActors.attach_held_item(
			_fp_hand_mount,
			shown_target,
			true,
			_pirate_models,
			_materials.get_block_materials(),
		)
	var moving := (
		not _menu_open
		and not _inv_open
		and not _craft_open
		and not _chest_open
		and (
			Input.is_physical_key_pressed(KEY_W)
			or Input.is_physical_key_pressed(KEY_S)
			or Input.is_physical_key_pressed(KEY_A)
			or Input.is_physical_key_pressed(KEY_D)
		)
	)
	if moving:
		_walk_bob_phase += delta * (5.6 if _in_water_state == 2 else 8.5)
	var bob_y := sin(_walk_bob_phase) * 0.014 if moving else 0.0
	var bob_x := cos(_walk_bob_phase * 0.5) * 0.010 if moving else 0.0
	var swing_p := clampf(1.0 - _fp_swing_timer / 0.24, 0.0, 1.0) if _fp_swing_timer > 0.0 else 0.0
	var swing_t := sin(sqrt(swing_p) * PI)
	var playing := (
		_client.is_connected_to_server()
		and _my_hp > 0.0
		and not (_menu_open or _inv_open or _craft_open or _chest_open)
	)
	var want_shown := playing and (shown_target > 0 or _breaking or _fp_swing_timer > 0.0)
	_fp_show = move_toward(_fp_show, 1.0 if want_shown else 0.0, delta * (12.0 if want_shown else 6.0))
	_fp_hand_mount.visible = _fp_show > 0.01
	var retract := 1.0 - _fp_show * _fp_show * (3.0 - 2.0 * _fp_show)
	var breathe := sin(Time.get_ticks_msec() * 0.0018) * 0.004
	_fp_hand_mount.position = (
		FP_HAND_BASE
		+ Vector3(
			bob_x - swing_t * 0.14 + retract * 0.06,
			bob_y + breathe + sin(swing_p * PI) * 0.03 - swing_t * 0.05 - retract * 0.34,
			-swing_t * 0.16 + retract * 0.04,
		)
	)
	_fp_hand_mount.rotation_degrees = Vector3(-swing_t * 16.0 + retract * 8.0, swing_t * 26.0, swing_t * 14.0)


func _update_hotbar_visuals() -> void:
	for i in range(_hotbar_panels.size()):
		if not _hotbar_panels[i].visible:
			continue
		var selected := i == _selected_slot
		var bw := 2 if selected else 1
		var border := UI_BRASS if selected else UI_BRASS_DIM
		_hotbar_panels[i].add_theme_stylebox_override("panel", _make_panel_style(UI_NAVY_SLOT, border, bw))


func _enqueue_dirty(coord: Vector2i) -> void:
	if not _dirty_set.has(coord):
		_dirty_set[coord] = true
		_dirty_queue.append(coord)


func _player_chunk() -> Vector2i:
	return Vector2i(
		int(floor(_my_pos.x / float(VoxelMesher.CHUNK_SIZE))),
		int(floor(_my_pos.z / float(VoxelMesher.CHUNK_SIZE))),
	)


func _update_chunks() -> void:
	var dirty := _client.take_dirty_chunks()
	for coord in dirty:
		_enqueue_dirty(coord)
		# Smooth heightfield corners share 8-neighbor samples, so refresh all 8 neighbors too.
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var n := Vector2i(coord.x + dx, coord.y + dz)
				if _chunk_nodes.has(n):
					_enqueue_dirty(n)

	var pchunk := _player_chunk()
	for dz in range(-CHUNK_VIEW_RADIUS, CHUNK_VIEW_RADIUS + 1):
		for dx in range(-CHUNK_VIEW_RADIUS, CHUNK_VIEW_RADIUS + 1):
			var c := Vector2i(pchunk.x + dx, pchunk.y + dz)
			if not _chunk_nodes.has(c) and not _dirty_set.has(c):
				if _client.get_chunk_blocks(c.x, c.y).size() == VoxelMesher.CHUNK_VOLUME:
					_enqueue_dirty(c)

	for c in _chunk_nodes.keys():
		var dist := maxi(absi(c.x - pchunk.x), absi(c.y - pchunk.y))
		if dist > CHUNK_UNLOAD_RADIUS:
			_free_chunk_node(c)

	var built := 0
	while built < MAX_CHUNKS_PER_FRAME and not _dirty_queue.is_empty():
		var coord: Vector2i = _dirty_queue.pop_front()
		_dirty_set.erase(coord)
		var dist := maxi(absi(coord.x - pchunk.x), absi(coord.y - pchunk.y))
		if dist > CHUNK_UNLOAD_RADIUS:
			continue
		_rebuild_chunk_mesh(coord)
		built += 1


func _rebuild_chunk_mesh(coord: Vector2i) -> void:
	var blocks := _client.get_chunk_blocks(coord.x, coord.y)
	if blocks.size() != VoxelMesher.CHUNK_VOLUME:
		return
	var nx_neg := _client.get_chunk_blocks(coord.x - 1, coord.y)
	var nx_pos := _client.get_chunk_blocks(coord.x + 1, coord.y)
	var nz_neg := _client.get_chunk_blocks(coord.x, coord.y - 1)
	var nz_pos := _client.get_chunk_blocks(coord.x, coord.y + 1)
	var diag_chunks := [
		_client.get_chunk_blocks(coord.x - 1, coord.y - 1),
		_client.get_chunk_blocks(coord.x + 1, coord.y - 1),
		_client.get_chunk_blocks(coord.x - 1, coord.y + 1),
		_client.get_chunk_blocks(coord.x + 1, coord.y + 1),
	]

	var built := VoxelMesher.build_chunk(
		blocks,
		nx_neg,
		nx_pos,
		nz_neg,
		nz_pos,
		_materials.get_block_materials(),
		coord,
		diag_chunks,
	)
	var entry: Dictionary = _chunk_nodes.get(coord, {})
	var world_origin := Vector3(
		float(coord.x * VoxelMesher.CHUNK_SIZE),
		0.0,
		float(coord.y * VoxelMesher.CHUNK_SIZE),
	)

	var opaque_mi: MeshInstance3D = entry.get("opaque")
	if built["opaque"] != null:
		if opaque_mi == null:
			opaque_mi = MeshInstance3D.new()
			opaque_mi.position = world_origin
			_chunks_root.add_child(opaque_mi)
		opaque_mi.mesh = built["opaque"]
	elif opaque_mi != null:
		opaque_mi.queue_free()
		opaque_mi = null

	var water_mi: MeshInstance3D = entry.get("water")
	if built["water"] != null:
		if water_mi == null:
			water_mi = MeshInstance3D.new()
			water_mi.position = world_origin
			water_mi.material_override = _materials.get_water_material()
			_chunks_root.add_child(water_mi)
		water_mi.mesh = built["water"]
	elif water_mi != null:
		water_mi.queue_free()
		water_mi = null

	var lid_keys := _sync_chunk_lids(coord, built.get("chests", []))
	_chunk_nodes[coord] = {
		"opaque": opaque_mi,
		"water": water_mi,
		"torches": built["torches"],
		"lid_keys": lid_keys,
		"corner_h": built.get("corner_h", PackedFloat32Array()),
		"column_center_y": built.get("column_center_y", PackedFloat32Array()),
	}
	_ocean_bounds_dirty = true


## Keeps one hinged lid node per chest keyed by world block; lids survive remeshes and are dropped with the block.
func _sync_chunk_lids(coord: Vector2i, local_chests: Array) -> Array[Vector3i]:
	var keys: Array[Vector3i] = []
	var open_now := _open_chest_set()
	for lc in local_chests:
		var local: Vector3i = lc
		var world := Vector3i(coord.x * VoxelMesher.CHUNK_SIZE + local.x, local.y, coord.y * VoxelMesher.CHUNK_SIZE + local.z)
		keys.append(world)
		if _chest_lids.has(world):
			continue
		var is_open := open_now.has(world)
		var node := VoxelMesher.build_chest_lid(_materials.get_block_materials())
		node.position = VoxelMesher.chest_hinge_position(world)
		node.rotation.x = LID_MAX_ANGLE if is_open else 0.0
		_chunks_root.add_child(node)
		var creak := AudioStreamPlayer3D.new()
		creak.stream = _sfx_creak
		creak.unit_size = 4.0
		creak.max_distance = 28.0
		node.add_child(creak)
		var thud := AudioStreamPlayer3D.new()
		thud.stream = _sfx_thud
		thud.unit_size = 5.0
		thud.max_distance = 32.0
		node.add_child(thud)
		_chest_lids[world] = {
			"node": node,
			"open": 1.0 if is_open else 0.0,
			"target": is_open,
			"closing": false,
			"creak": creak,
			"thud": thud,
		}
	var previous: Array = _chunk_nodes.get(coord, {}).get("lid_keys", [])
	for old_key in previous:
		if not keys.has(old_key):
			_free_chest_lid(old_key)
	return keys


func _free_chest_lid(key: Vector3i) -> void:
	var lid: Dictionary = _chest_lids.get(key, {})
	var node: Node3D = lid.get("node")
	if node != null and is_instance_valid(node):
		node.queue_free()
	_chest_lids.erase(key)


func _open_chest_set() -> Dictionary:
	var open_now: Dictionary = {}
	for p in _client.get_open_chests():
		open_now[p] = true
	if _chest_open:
		open_now[_chest_pos] = true
	return open_now


func _update_chest_lids(delta: float) -> void:
	if _chest_lids.is_empty():
		return
	var open_now := _open_chest_set()
	for key in _chest_lids:
		var lid: Dictionary = _chest_lids[key]
		var want: bool = open_now.has(key)
		if want != bool(lid["target"]):
			lid["target"] = want
			if want:
				lid["closing"] = false
				if float(lid["open"]) < 1.0:
					(lid["creak"] as AudioStreamPlayer3D).pitch_scale = randf_range(0.92, 1.08)
					(lid["creak"] as AudioStreamPlayer3D).play()
					_lid_sound_counts["creak"] += 1
			else:
				lid["closing"] = float(lid["open"]) > 0.02
		var open_amount := float(lid["open"])
		if want:
			open_amount = minf(1.0, open_amount + delta / LID_OPEN_SECONDS)
		else:
			open_amount = maxf(0.0, open_amount - delta / LID_CLOSE_SECONDS)
			if open_amount <= 0.0 and bool(lid["closing"]):
				lid["closing"] = false
				(lid["thud"] as AudioStreamPlayer3D).pitch_scale = randf_range(0.9, 1.05)
				(lid["thud"] as AudioStreamPlayer3D).play()
				_lid_sound_counts["thud"] += 1
		lid["open"] = open_amount
		# Opening eases out; closing accelerates into the slam.
		var eased := 1.0 - pow(1.0 - open_amount, 2.0) if want else open_amount * open_amount
		(lid["node"] as Node3D).rotation.x = eased * LID_MAX_ANGLE


func _free_chunk_node(coord: Vector2i) -> void:
	var entry: Dictionary = _chunk_nodes.get(coord, {})
	for lid_key in entry.get("lid_keys", []):
		_free_chest_lid(lid_key)
	for key in ["opaque", "water"]:
		var mi: MeshInstance3D = entry.get(key)
		if mi != null and is_instance_valid(mi):
			mi.queue_free()
	_chunk_nodes.erase(coord)
	_ocean_bounds_dirty = true


func _update_ocean_skirt() -> void:
	_ocean_bounds_dirty = false
	if _ocean_quads.size() < 4:
		return

	var hole := Rect2(-8.0, -8.0, 16.0, 16.0)
	var pchunk := _player_chunk()
	if _chunk_nodes.has(pchunk):
		var filled_r := 0
		for r in range(1, CHUNK_VIEW_RADIUS + 1):
			var all_present := true
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if not _chunk_nodes.has(Vector2i(pchunk.x + dx, pchunk.y + dz)):
						all_present = false
						break
				if not all_present:
					break
			if all_present:
				filled_r = r
			else:
				break
		var cs := float(VoxelMesher.CHUNK_SIZE)
		var x0 := float(pchunk.x - filled_r) * cs
		var z0 := float(pchunk.y - filled_r) * cs
		var span := float(filled_r * 2 + 1) * cs
		hole = Rect2(x0, z0, span, span)

	if hole == _last_ocean_hole:
		return
	_last_ocean_hole = hole

	var hx0 := clampf(hole.position.x, -OCEAN_EXTENT + 16.0, OCEAN_EXTENT - 16.0)
	var hz0 := clampf(hole.position.y, -OCEAN_EXTENT + 16.0, OCEAN_EXTENT - 16.0)
	var hx1 := clampf(hole.position.x + hole.size.x, hx0 + 16.0, OCEAN_EXTENT - 16.0)
	var hz1 := clampf(hole.position.y + hole.size.y, hz0 + 16.0, OCEAN_EXTENT - 16.0)

	var rects := [
		Rect2(-OCEAN_EXTENT, -OCEAN_EXTENT, OCEAN_EXTENT * 2.0, hz0 + OCEAN_EXTENT),
		Rect2(-OCEAN_EXTENT, hz1, OCEAN_EXTENT * 2.0, OCEAN_EXTENT - hz1),
		Rect2(-OCEAN_EXTENT, hz0, hx0 + OCEAN_EXTENT, hz1 - hz0),
		Rect2(hx1, hz0, OCEAN_EXTENT - hx1, hz1 - hz0),
	]
	for i in range(4):
		var r: Rect2 = rects[i]
		var q: MeshInstance3D = _ocean_quads[i]
		var pm: PlaneMesh = q.mesh as PlaneMesh
		pm.size = Vector2(maxf(1.0, r.size.x), maxf(1.0, r.size.y))
		q.position = Vector3(r.position.x + r.size.x * 0.5, OCEAN_SURFACE_Y, r.position.y + r.size.y * 0.5)


func _clear_world_state() -> void:
	_chest_open = false
	_chest_shown = false
	_fp_show = 0.0
	if _chest_overlay != null:
		_chest_overlay.visible = false
	_hint_timer = 0.0
	for coord in _chunk_nodes.keys():
		_free_chunk_node(coord)
	_dirty_queue.clear()
	_dirty_set.clear()
	_ocean_bounds_dirty = true
	_update_ocean_skirt()
	for eid in _avatars.keys():
		var node: Node = _avatars[eid]
		if is_instance_valid(node):
			node.queue_free()
	_avatars.clear()
	_avatar_motion.clear()
	_entity_cache.clear()
	_targeted_entity.clear()
	for ship in _ship_nodes:
		ship.visible = false
	for light in _torch_lights:
		light.visible = false
	_has_local_pos = false
	_current_hit = {"hit": false}
	_cancel_break()
	_inventory.clear()
	_last_inv_signature = "__cleared__"
	_pinned_item_id = 0
	_rebuild_dynamic_hotbar()


func _update_torch_lights() -> void:
	var candidates: Array[Dictionary] = []
	for key in _chunk_nodes.keys():
		var coord: Vector2i = key
		var torches: Array = _chunk_nodes[coord].get("torches", [])
		if torches.is_empty():
			continue
		var ox: int = coord.x * VoxelMesher.CHUNK_SIZE
		var oz: int = coord.y * VoxelMesher.CHUNK_SIZE
		for t in torches:
			var wp := Vector3(float(ox + t.x) + 0.5, float(t.y) + 0.72, float(oz + t.z) + 0.5)
			var d2 := wp.distance_squared_to(_my_pos)
			if d2 <= 48.0 * 48.0:
				candidates.append({"pos": wp, "d2": d2})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d2"] < b["d2"])
	var night_boost := lerpf(1.65, 2.75, clampf(1.0 - _daylight_visual, 0.0, 1.0))
	for i in range(MAX_TORCH_LIGHTS):
		if i < candidates.size():
			_torch_lights[i].position = candidates[i]["pos"]
			_torch_lights[i].light_energy = night_boost
			_torch_lights[i].omni_range = lerpf(9.5, 14.5, clampf(1.0 - _daylight_visual, 0.0, 1.0))
			_torch_lights[i].visible = true
		else:
			_torch_lights[i].visible = false
	if _held_torch_light != null:
		var holding_torch := _client.is_connected_to_server() and _active_item_id() == VoxelMesher.BLOCK_TORCH
		_held_torch_light.visible = holding_torch
		if holding_torch:
			_held_torch_light.light_energy = night_boost * 0.9
			_held_torch_light.omni_range = lerpf(9.0, 13.5, clampf(1.0 - _daylight_visual, 0.0, 1.0))


# Distance along the ray at which it enters the unit voxel `cell`.
static func _ray_voxel_entry_t(origin: Vector3, dir: Vector3, cell: Vector3i) -> float:
	var t_near := 0.0
	var t_far := INF
	for axis in range(3):
		var lo := float(cell[axis])
		if absf(dir[axis]) < 1e-6:
			continue
		var t0 := (lo - origin[axis]) / dir[axis]
		var t1 := (lo + 1.0 - origin[axis]) / dir[axis]
		t_near = maxf(t_near, minf(t0, t1))
		t_far = minf(t_far, maxf(t0, t1))
	return t_near if t_near <= t_far else INF


# Everything is selected strictly along the camera's centre ray (the crosshair dot).
func _update_target_ray() -> void:
	var origin := _camera.global_position
	var dir := -_camera.global_transform.basis.z

	var hit := VoxelMesher.raycast_voxel(
		origin,
		dir,
		RAY_MAX_DIST,
		func(x: int, y: int, z: int) -> int: return _client.get_block(x, y, z),
	)
	var block_t := INF
	if bool(hit.get("hit", false)):
		block_t = _ray_voxel_entry_t(origin, dir, hit["pos"])

	# Live actors & carcasses: tight ray-vs-sphere test, hidden behind terrain in front of them.
	_targeted_entity = {}
	var active_id: int = _active_item_id()
	var max_ent_dist := 26.0 if active_id == ITEM_FLINTLOCK else 6.5
	var best_ent_t := minf(max_ent_dist, block_t)
	for ent in _entity_cache:
		var ep: Vector3 = ent["pos"]
		var is_carcass: bool = bool(ent.get("carcass", false))
		var limit_t := minf(4.4 if is_carcass else best_ent_t, block_t)
		var aim_h := 0.28 if is_carcass else (0.14 if int(ent.get("kind", 0)) == NassauActors.ENTITY_CRAB else 0.85)
		var center := ep + Vector3(0.0, aim_h, 0.0)
		var to_c := center - origin
		var along := to_c.dot(dir)
		if along < 0.20 or along > limit_t:
			continue
		var perp := (to_c - dir * along).length()
		var radius := 0.55 if is_carcass else 0.50
		if perp <= radius and along < best_ent_t:
			best_ent_t = along
			_targeted_entity = ent

	if bool(hit.get("hit", false)):
		var pos: Vector3i = hit["pos"]
		var center := Vector3(float(pos.x) + 0.5, float(pos.y) + 0.5, float(pos.z) + 0.5)
		if _my_pos.distance_to(center) <= CLIENT_REACH_DIST:
			_current_hit = hit
			return

	# Curved palm trunks lean slightly outside their voxel column; accept a very thin
	# corridor around the centre ray for those props only, and never through terrain.
	var best_prop_pos := Vector3i.ZERO
	var best_prop_blk := 0
	var best_prop_t := minf(999.0, block_t)
	var t := 0.7
	while t <= 5.6:
		var sample := origin + dir * t
		var bx := int(floor(sample.x))
		var by := int(floor(sample.y))
		var bz := int(floor(sample.z))
		for dy in range(-1, 2):
			var wy := by + dy
			if wy < 0 or wy >= VoxelMesher.CHUNK_HEIGHT:
				continue
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var blk := _client.get_block(bx + dx, wy, bz + dz)
					if blk != VoxelMesher.BLOCK_WOOD and blk != VoxelMesher.BLOCK_COCONUT and blk != VoxelMesher.BLOCK_CHEST and blk != VoxelMesher.BLOCK_WORKBENCH:
						continue
					var vc := Vector3(float(bx + dx) + 0.5, float(wy) + 0.5, float(bz + dz) + 0.5)
					if _my_pos.distance_to(vc) > CLIENT_REACH_DIST:
						continue
					var to_v := vc - origin
					var along_v := to_v.dot(dir)
					if along_v < 0.25 or along_v >= best_prop_t:
						continue
					var perp_v := (to_v - dir * along_v).length()
					if perp_v <= 0.30:
						best_prop_t = along_v
						best_prop_pos = Vector3i(bx + dx, wy, bz + dz)
						best_prop_blk = blk
		t += 0.35

	if best_prop_blk != 0:
		var to_eye := origin - (Vector3(best_prop_pos) + Vector3(0.5, 0.5, 0.5))
		var side_norm := Vector3i(1 if to_eye.x >= 0.0 else -1, 0, 0) if absf(to_eye.x) >= absf(to_eye.z) else Vector3i(0, 0, 1 if to_eye.z >= 0.0 else -1)
		_current_hit = {"hit": true, "pos": best_prop_pos, "normal": side_norm, "block": best_prop_blk}
		return

	_current_hit = {"hit": false}


func _find_nearby_interactable() -> Dictionary:
	var eye := _my_pos + Vector3(0.0, EYE_HEIGHT, 0.0)
	var fwd := -_camera.global_transform.basis.z.normalized()
	var cx := int(floor(eye.x))
	var cy := int(floor(eye.y))
	var cz := int(floor(eye.z))
	var reach := int(ceil(CLIENT_REACH_DIST))
	var best_score := -1.0
	var best := {}
	for dy in range(-2, 3):
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var cell := Vector3i(cx + dx, cy + dy, cz + dz)
				var b := _client.get_block(cell.x, cell.y, cell.z)
				if b != VoxelMesher.BLOCK_CHEST and b != VoxelMesher.BLOCK_WORKBENCH:
					continue
				var center := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
				var to_cell := center - eye
				var dist := to_cell.length()
				if dist < 0.01 or dist > CLIENT_REACH_DIST:
					continue
				var dir := to_cell / dist
				var dot := fwd.dot(dir)
				if dot < 0.55:
					continue
				var los := VoxelMesher.raycast_voxel(
					eye,
					dir,
					dist + 0.2,
					func(x: int, y: int, z: int) -> int: return _client.get_block(x, y, z)
				)
				if not bool(los.get("hit", false)) or los["pos"] != cell:
					continue
				var score := dot * 2.0 - dist * 0.25
				if score > best_score:
					best_score = score
					best = {"pos": cell, "block": b}
	return best


func _on_interact_pressed() -> void:
	if not _targeted_entity.is_empty() and bool(_targeted_entity.get("carcass", false)):
		_try_harvest_carcass()
		return
	var target_pos := Vector3i.ZERO
	var bid := 0
	if bool(_current_hit.get("hit", false)):
		var hit_bid: int = int(_current_hit.get("block", 0))
		if hit_bid == VoxelMesher.BLOCK_CHEST or hit_bid == VoxelMesher.BLOCK_WORKBENCH:
			bid = hit_bid
			target_pos = _current_hit["pos"]
	if bid == 0:
		var nearby := _find_nearby_interactable()
		if not nearby.is_empty():
			bid = int(nearby["block"])
			target_pos = nearby["pos"]
	if bid == VoxelMesher.BLOCK_CHEST:
		_try_open_chest(target_pos)
	elif bid == VoxelMesher.BLOCK_WORKBENCH:
		_set_overlay_state(false, false, true)
		_sync_inventory(true)
	else:
		_flash_hint("Aim at a nearby chest and press [E]")


func _try_harvest_carcass() -> bool:
	if _action_cd > 0.0:
		return false
	if _client.harvest_carcass(_yaw, _pitch):
		_action_cd = ACTION_COOLDOWN
		_fp_swing_timer = 0.26
		_play_sfx(_sfx_chop, 0.85, 0.98)
		return true
	return false


func _try_open_chest(target_pos: Variant = null) -> bool:
	var pos: Vector3i
	if target_pos is Vector3i:
		pos = target_pos
	elif bool(_current_hit.get("hit", false)):
		pos = _current_hit["pos"]
	else:
		return false
	if _client.get_block(pos.x, pos.y, pos.z) != VoxelMesher.BLOCK_CHEST:
		return false
	if _client.open_chest(pos.x, pos.y, pos.z):
		_action_cd = ACTION_COOLDOWN
		_open_chest_ui(pos)
		return true
	_flash_hint("Could not open chest — try again")
	return false


func _best_melee_weapon() -> int:
	var active_id := _active_item_id()
	if (active_id == ITEM_CUTLASS or active_id == ITEM_TOOL) and int(_inventory.get(active_id, 0)) > 0:
		return active_id
	if int(_inventory.get(ITEM_CUTLASS, 0)) > 0:
		return ITEM_CUTLASS
	if int(_inventory.get(ITEM_TOOL, 0)) > 0:
		return ITEM_TOOL
	return 0


func _try_attack(preferred_weapon: int) -> bool:
	if _action_cd > 0.0:
		return false
	var weapon_to_use := preferred_weapon
	if weapon_to_use > 0 and int(_inventory.get(weapon_to_use, 0)) <= 0:
		if weapon_to_use == ITEM_FLINTLOCK:
			return false
		weapon_to_use = 0
	if _client.attack_aim(weapon_to_use, _yaw, _pitch):
		_action_cd = 0.72 if weapon_to_use == ITEM_FLINTLOCK else 0.36
		_fp_swing_timer = 0.28
		_play_sfx(_sfx_mine if weapon_to_use == ITEM_FLINTLOCK else _sfx_chop, 0.92, 1.10)
		return true
	return false


func _try_consume_food() -> bool:
	if _action_cd > 0.0:
		return false
	if _my_hp >= 99.9 and _my_stamina >= 99.9:
		_flash_hint("Health & Stamina already full")
		return false
	var active_id := _active_item_id()
	var food_id := 0
	if (active_id == ITEM_PROVISIONS or active_id == VoxelMesher.BLOCK_COCONUT) and int(_inventory.get(active_id, 0)) > 0:
		food_id = active_id
	elif int(_inventory.get(ITEM_PROVISIONS, 0)) > 0:
		food_id = ITEM_PROVISIONS
	elif int(_inventory.get(VoxelMesher.BLOCK_COCONUT, 0)) > 0:
		food_id = VoxelMesher.BLOCK_COCONUT
	if food_id == 0:
		_flash_hint("No food in satchel (hunt or chop palms for Coconuts)")
		return false
	if _client.consume_item(food_id):
		_action_cd = 0.30
		_fp_swing_timer = 0.24
		_play_sfx(_sfx_chop, 1.35, 1.55)
		var food_name := "Roasted Rations" if food_id == ITEM_PROVISIONS else "Coconut"
		var heal_amt := 35 if food_id == ITEM_PROVISIONS else 18
		_flash_hint("Ate %s (+%d HP)" % [food_name, heal_amt])
		return true
	return false


func _on_primary_action() -> void:
	# Contextual LMB:
	# 1. Hunted carcass in sights -> butcher for Roasted Rations.
	# 2. Live huntable fauna or hostile native in sights -> attack (ranged with Flintlock, melee otherwise).
	# 3. Shipwreck chest in sights -> salvage loot.
	# 4. Any gatherable block/palm/stone in reach -> chop/mine regardless of held weapon/item!
	# 5. Otherwise -> swing/fire held weapon into open air.
	if not _targeted_entity.is_empty():
		var is_carcass: bool = bool(_targeted_entity.get("carcass", false))
		var ent_pos: Vector3 = _targeted_entity["pos"]
		if is_carcass and _my_pos.distance_to(ent_pos) <= 4.4:
			if _try_harvest_carcass():
				return
		elif not is_carcass:
			var ent_kind: int = int(_targeted_entity.get("kind", 0))
			if NassauActors.is_huntable_or_hostile(ent_kind):
				var active_w := _active_item_id()
				if active_w == ITEM_FLINTLOCK and int(_inventory.get(ITEM_FLINTLOCK, 0)) > 0:
					if _try_attack(ITEM_FLINTLOCK):
						return
				elif _my_pos.distance_to(ent_pos) <= 4.2:
					if _try_attack(_best_melee_weapon()):
						return

	if bool(_current_hit.get("hit", false)):
		var hit_blk: int = int(_current_hit.get("block", 0))
		if hit_blk == VoxelMesher.BLOCK_CHEST:
			_try_open_chest()
			return
		if _begin_break():
			return

	var selected_id: int = _active_item_id()
	if selected_id == ITEM_PROVISIONS or selected_id == VoxelMesher.BLOCK_COCONUT:
		_try_consume_food()
		return
	if selected_id == ITEM_FLINTLOCK or selected_id == ITEM_CUTLASS or selected_id == ITEM_TOOL:
		_try_attack(selected_id)


func _on_secondary_action() -> void:
	var selected_id: int = _active_item_id()
	if selected_id == ITEM_PROVISIONS or selected_id == VoxelMesher.BLOCK_COCONUT:
		_try_consume_food()
		return
	if bool(_current_hit.get("hit", false)):
		var hit_blk: int = int(_current_hit.get("block", 0))
		if hit_blk == VoxelMesher.BLOCK_CHEST and (selected_id == 0 or selected_id >= 100):
			_try_open_chest()
			return
		if hit_blk == VoxelMesher.BLOCK_WORKBENCH and (selected_id == 0 or selected_id >= 100):
			_set_overlay_state(false, false, true)
			_sync_inventory(true)
			return
	if selected_id > 0 and selected_id < 100:
		_try_place_block(selected_id)


func _break_tool_id() -> int:
	var active := _active_item_id()
	if (active == ITEM_TOOL or active == ITEM_SHOVEL or active == ITEM_PICKAXE) and int(_inventory.get(active, 0)) > 0:
		return active
	return 0


func _begin_break() -> bool:
	if not bool(_current_hit.get("hit", false)) or _my_hp <= 0.0:
		return false
	var pos: Vector3i = _current_hit["pos"]
	var blk: int = int(_current_hit.get("block", 0))
	var center := Vector3(float(pos.x) + 0.5, float(pos.y) + 0.5, float(pos.z) + 0.5)
	if blk == VoxelMesher.BLOCK_CHEST or _my_pos.distance_to(center) > CLIENT_REACH_DIST:
		return false
	if blk == VoxelMesher.BLOCK_BEDROCK or pos.y <= 0:
		_flash_hint("Abyssal Bedrock cannot be broken.")
		return false
	if (blk == VoxelMesher.BLOCK_STONE or blk == VoxelMesher.BLOCK_ORE) and _break_tool_id() != ITEM_PICKAXE:
		_flash_hint("You need a Salvage Pickaxe selected to break rock — craft one [C].")
		return false
	_breaking = true
	_break_pos = pos
	_break_block = blk
	_break_tool = _break_tool_id()
	_break_elapsed = 0.0
	_break_duration = maxf(_client.break_seconds(blk, _break_tool), 0.05)
	_break_swing_timer = 0.0
	_client.hold_break(pos.x, pos.y, pos.z, _break_tool)
	return true


func _cancel_break() -> void:
	_breaking = false
	_client.release_break()
	if _break_bar != null:
		_break_bar.visible = false


# Visual feedback only: the server decides when the block actually breaks.
func _update_break_hold(delta: float) -> void:
	if not _breaking:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _my_hp <= 0.0:
		_cancel_break()
		return
	var pos: Vector3i = _current_hit.get("pos", Vector3i.ZERO)
	var center := Vector3(float(pos.x) + 0.5, float(pos.y) + 0.5, float(pos.z) + 0.5)
	var still_valid := (
		bool(_current_hit.get("hit", false))
		and pos == _break_pos
		and int(_current_hit.get("block", 0)) == _break_block
		and _client.get_block(pos.x, pos.y, pos.z) == _break_block
		and _break_tool_id() == _break_tool
		and _my_pos.distance_to(center) <= CLIENT_REACH_DIST
	)
	if not still_valid:
		# Retarget (or block gone): drop progress, then keep holding on whatever is now aimed at.
		_breaking = false
		_client.release_break()
		_break_bar.visible = false
		if _targeted_entity.is_empty():
			_begin_break()
		return
	_break_elapsed += delta
	_break_bar.value = minf(_break_elapsed / _break_duration, 0.98)
	_break_bar.visible = true
	_break_swing_timer -= delta
	if _break_swing_timer <= 0.0:
		_break_swing_timer = BREAK_SWING_INTERVAL
		_fp_swing_timer = 0.24
		var is_stony := (
			_break_block == VoxelMesher.BLOCK_STONE
			or _break_block == VoxelMesher.BLOCK_ORE
			or _break_block == VoxelMesher.BLOCK_CORAL
			or _break_block == VoxelMesher.BLOCK_CANNON
		)
		_play_sfx(_sfx_mine if is_stony else _sfx_chop, 0.92, 1.08)


func _try_place_block(block_id: int) -> void:
	if _action_cd > 0.0 or not bool(_current_hit.get("hit", false)):
		return
	if int(_inventory.get(block_id, 0)) <= 0:
		return
	var hit_pos: Vector3i = _current_hit["pos"]
	var hit_norm: Vector3i = _current_hit["normal"]
	var target: Vector3i = hit_pos + hit_norm
	if target.y < 0 or target.y >= VoxelMesher.CHUNK_HEIGHT:
		return
	var center := Vector3(float(target.x) + 0.5, float(target.y) + 0.5, float(target.z) + 0.5)
	if _my_pos.distance_to(center) > CLIENT_REACH_DIST:
		return
	var existing := _client.get_block(target.x, target.y, target.z)
	if existing != VoxelMesher.BLOCK_AIR and existing != VoxelMesher.BLOCK_WATER:
		return
	if VoxelMesher.is_solid(block_id):
		var px := int(floor(_my_pos.x))
		var pz := int(floor(_my_pos.z))
		var fy := int(floor(_my_pos.y))
		var hy := int(floor(_my_pos.y + PLAYER_HEIGHT - 0.001))
		if target.x == px and target.z == pz and target.y >= fy and target.y <= hy:
			return
	if _client.place_block(target.x, target.y, target.z, block_id):
		_action_cd = ACTION_COOLDOWN
		_fp_swing_timer = 0.22
		_play_sfx(_sfx_chop, 0.96, 1.10)


static func _format_island_clock(time_permille: int) -> String:
	# Maps `0..1000` (`0` = 07:00 morning, `250` = 13:00, `580` = sunset, `680..920` = night) to 24h clock + phase.
	var total_mins := posmod(7 * 60 + int(round(float(time_permille) * 1.44)), 1440)
	var hh := total_mins / 60
	var mm := total_mins % 60
	var phase := "Day"
	if time_permille >= 680 and time_permille < 920:
		phase = "NIGHT"
	elif time_permille >= 560 and time_permille < 680:
		phase = "Dusk"
	elif time_permille >= 920:
		phase = "Dawn"
	return "%02d:%02d (%s)" % [hh, mm, phase]


func _update_hud() -> void:
	var weather_idx: int = clampi(int(_island_state.get("weather", 0)), 0, WEATHER_NAMES.size() - 1)
	var wind_pct: int = int(_island_state.get("wind_pct", 18))
	var tier_idx: int = clampi(int(_island_state.get("settlement_tier", 0)), 0, SETTLEMENT_NAMES.size() - 1)
	var ships_cnt: int = int(_island_state.get("ships_anchored", 0))
	var harbor_pts: int = int(_island_state.get("harbor_pts", 0))
	var shipyard_pts: int = int(_island_state.get("shipyard_pts", 0))
	var town_pts: int = int(_island_state.get("town_pts", 0))
	var sheltered: bool = bool(_island_state.get("sheltered", false))
	var time_pm: int = int(_island_state.get("time_permille", 140))
	var swim_tag := " | SWIMMING" if _in_water_state == 2 else (" | Wading" if _in_water_state == 1 else "")

	_stats_label.text = (
		"%s | HP %.0f | Stam %.0f%s | %s | %s (Wind %d%%%s)"
		% [
			_player_name,
			_my_hp,
			_my_stamina,
			swim_tag,
			_format_island_clock(time_pm),
			String(WEATHER_NAMES[weather_idx]),
			wind_pct,
			", Sheltered" if sheltered else "",
		]
	)

	if _hp_bar != null:
		var hp_clamped := clampf(_my_hp, 0.0, 100.0)
		_hp_bar.value = hp_clamped
		_hp_bar_label.text = "HP %.0f / 100" % hp_clamped
		if _hp_fill_style != null:
			var base_col := Color(0.20, 0.72, 0.34, 0.95)
			if hp_clamped <= 30.0:
				base_col = Color(0.86, 0.22, 0.20, 0.96)
			elif hp_clamped <= 60.0:
				base_col = Color(0.88, 0.64, 0.16, 0.95)
			if _heal_flash > 0.01:
				base_col = base_col.lerp(Color(0.55, 1.0, 0.62, 0.98), clampf(_heal_flash, 0.0, 1.0))
			_hp_fill_style.bg_color = base_col
	if _stam_bar != null:
		var stam_clamped := clampf(_my_stamina, 0.0, 100.0)
		_stam_bar.value = stam_clamped
		_stam_bar_label.text = "STAM %.0f" % stam_clamped

	_nassau_banner.text = (
		"%s (Tier %d/4) · Pirate Ships Anchored: %d/3 · Harbor %d/12 · Shipyard %d/8 · Town %d/14"
		% [
			String(SETTLEMENT_NAMES[tier_idx]),
			tier_idx,
			ships_cnt,
			harbor_pts,
			shipyard_pts,
			town_pts,
		]
	)
	if _debris_alert_timer > 0.0:
		_nassau_banner.text += "  [STRUCK BY FLYING STORM DEBRIS! Get under a Thatch/Deck roof!]"
	elif weather_idx == 2 and not sheltered:
		_nassau_banner.text += "  [NOCTURNAL HURRICANE! Flying debris deals damage — take cover under a roof or behind 4 walls!]"
	elif time_pm >= 680 and time_pm < 920:
		_nassau_banner.text += "  [Tropical Night — watch for raiding Island Natives & squalls]"

	var prompt := ""
	if not _targeted_entity.is_empty():
		var ekind: int = int(_targeted_entity.get("kind", 0))
		var ehp: int = int(_targeted_entity.get("hp", 0))
		var elabel := NassauActors.entity_label(ekind)
		if bool(_targeted_entity.get("carcass", false)):
			prompt = "Hunted %s Carcass — [LMB / E] Butcher for Roasted Rations" % elabel
		elif NassauActors.is_huntable_or_hostile(ekind):
			prompt = "%s (HP %d) — [LMB] Attack / Hunt" % [elabel, ehp]
		else:
			prompt = "%s — Citizen of New Nassau" % elabel
	if prompt.is_empty() and bool(_current_hit.get("hit", false)):
		var b_id: int = int(_current_hit.get("block", 0))
		if b_id == VoxelMesher.BLOCK_CHEST:
			prompt = "[E / LMB] Open Shared Chest"
		elif b_id == VoxelMesher.BLOCK_BEDROCK:
			prompt = "Abyssal Bedrock — Unbreakable"
		elif b_id == VoxelMesher.BLOCK_WORKBENCH:
			prompt = "[E / RMB / C] Open Shipwright Crafting Guide"
		elif b_id == VoxelMesher.BLOCK_COCONUT:
			prompt = "[LMB] Harvest Fresh Coconut"
		elif b_id == VoxelMesher.BLOCK_WOOD:
			prompt = "[LMB] Chop Palm Timber"
		elif b_id == VoxelMesher.BLOCK_STONE:
			prompt = "[LMB] Mine Granite Stone" if _break_tool_id() == ITEM_PICKAXE else "Granite Stone — hold a Salvage Pickaxe (craft with [C])"
		elif b_id == VoxelMesher.BLOCK_ORE:
			prompt = "[LMB] Mine Bog Iron Ore" if _break_tool_id() == ITEM_PICKAXE else "Bog Iron Ore — hold a Salvage Pickaxe (craft with [C])"
		else:
			var bmeta: Dictionary = _item_meta(b_id)
			prompt = "[LMB] Gather %s" % String(bmeta["full"])
	_prompt_label.text = _hint_text if _hint_timer > 0.0 else prompt


class _Crosshair extends Control:
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 3.0, Color(0.0, 0.0, 0.0, 0.85))
		draw_circle(c, 1.7, Color(1.0, 1.0, 1.0, 1.0))


# Hand-drawn silhouettes for belt, satchel and chest slots (no plain colour swatches).
class _ItemIcon extends Control:
	var item_id := 0

	func _init(id: int = 0, min_size: Vector2 = Vector2(34, 30)) -> void:
		item_id = id
		custom_minimum_size = min_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
		draw_line(a * size, b * size, col, w, true)

	func _poly(points: Array, col: Color) -> void:
		var pts := PackedVector2Array()
		for p in points:
			pts.append((p as Vector2) * size)
		draw_colored_polygon(pts, col)

	func _rect(x: float, y: float, w: float, h: float, col: Color) -> void:
		draw_rect(Rect2(Vector2(x, y) * size, Vector2(w, h) * size), col)

	func _draw() -> void:
		var steel := Color(0.78, 0.82, 0.86)
		var dark := Color(0.16, 0.12, 0.09)
		var wood := Color(0.62, 0.42, 0.22)
		var stone := Color(0.55, 0.54, 0.52)
		match item_id:
			101: # cutlass
				_poly([Vector2(0.18, 0.88), Vector2(0.8, 0.12), Vector2(0.92, 0.18), Vector2(0.4, 0.78)], steel)
				_line(Vector2(0.18, 0.62), Vector2(0.42, 0.86), Color(0.85, 0.68, 0.25), 3.0)
				_line(Vector2(0.14, 0.9), Vector2(0.26, 0.74), Color(0.5, 0.32, 0.16), 3.5)
			102: # flintlock
				_poly([Vector2(0.1, 0.35), Vector2(0.78, 0.35), Vector2(0.78, 0.48), Vector2(0.42, 0.5), Vector2(0.5, 0.88), Vector2(0.3, 0.9), Vector2(0.24, 0.5), Vector2(0.1, 0.48)], Color(0.35, 0.33, 0.34))
				_poly([Vector2(0.3, 0.5), Vector2(0.5, 0.5), Vector2(0.56, 0.9), Vector2(0.38, 0.92)], wood)
				draw_circle(Vector2(0.84, 0.28) * size, size.y * 0.1, Color(1.0, 0.7, 0.25))
			103: # hatchet
				_line(Vector2(0.24, 0.9), Vector2(0.72, 0.2), Color(0.55, 0.36, 0.18), 3.0)
				_poly([Vector2(0.55, 0.12), Vector2(0.92, 0.2), Vector2(0.88, 0.52), Vector2(0.68, 0.4)], steel)
			104: # rations
				draw_circle(Vector2(0.5, 0.58) * size, size.y * 0.3, Color(0.72, 0.4, 0.2))
				_line(Vector2(0.28, 0.4), Vector2(0.62, 0.78), Color(0.95, 0.9, 0.78), 4.0)
				draw_circle(Vector2(0.7, 0.35) * size, size.y * 0.1, Color(0.9, 0.85, 0.7))
			105: # shovel
				_line(Vector2(0.3, 0.12), Vector2(0.62, 0.62), Color(0.55, 0.36, 0.18), 3.0)
				_line(Vector2(0.2, 0.14), Vector2(0.38, 0.08), Color(0.55, 0.36, 0.18), 3.0)
				_poly([Vector2(0.52, 0.55), Vector2(0.74, 0.6), Vector2(0.86, 0.92), Vector2(0.5, 0.82)], steel)
			106: # pickaxe
				_line(Vector2(0.26, 0.92), Vector2(0.7, 0.26), Color(0.55, 0.36, 0.18), 3.0)
				_poly([Vector2(0.14, 0.3), Vector2(0.45, 0.1), Vector2(0.86, 0.14), Vector2(0.94, 0.3), Vector2(0.6, 0.22), Vector2(0.4, 0.28), Vector2(0.18, 0.42)], steel)
			VoxelMesher.BLOCK_WOOD:
				_rect(0.12, 0.3, 0.76, 0.4, Color(0.55, 0.36, 0.2))
				draw_circle(Vector2(0.14, 0.5) * size, size.y * 0.22, Color(0.78, 0.56, 0.32))
				draw_circle(Vector2(0.14, 0.5) * size, size.y * 0.1, Color(0.6, 0.4, 0.22))
			VoxelMesher.BLOCK_STONE:
				_poly([Vector2(0.12, 0.75), Vector2(0.2, 0.4), Vector2(0.45, 0.22), Vector2(0.78, 0.3), Vector2(0.9, 0.62), Vector2(0.7, 0.85)], stone)
				_line(Vector2(0.3, 0.45), Vector2(0.6, 0.5), Color(0.38, 0.37, 0.36), 1.5)
			VoxelMesher.BLOCK_ORE:
				_poly([Vector2(0.12, 0.75), Vector2(0.2, 0.4), Vector2(0.45, 0.22), Vector2(0.78, 0.3), Vector2(0.9, 0.62), Vector2(0.7, 0.85)], Color(0.38, 0.37, 0.38))
				for p in [Vector2(0.36, 0.5), Vector2(0.62, 0.42), Vector2(0.55, 0.68)]:
					draw_circle(p * size, size.y * 0.08, Color(0.95, 0.72, 0.28))
			VoxelMesher.BLOCK_COCONUT:
				draw_circle(Vector2(0.5, 0.55) * size, size.y * 0.34, Color(0.4, 0.26, 0.14))
				draw_circle(Vector2(0.4, 0.48) * size, size.y * 0.04, Color(0.12, 0.08, 0.05))
				draw_circle(Vector2(0.58, 0.48) * size, size.y * 0.04, Color(0.12, 0.08, 0.05))
			VoxelMesher.BLOCK_TORCH:
				_line(Vector2(0.5, 0.92), Vector2(0.5, 0.42), wood, 4.0)
				_poly([Vector2(0.5, 0.05), Vector2(0.68, 0.3), Vector2(0.5, 0.45), Vector2(0.32, 0.3)], Color(1.0, 0.6, 0.15))
			VoxelMesher.BLOCK_CANNON:
				_poly([Vector2(0.1, 0.35), Vector2(0.78, 0.25), Vector2(0.84, 0.55), Vector2(0.1, 0.62)], Color(0.28, 0.28, 0.3))
				draw_circle(Vector2(0.3, 0.8) * size, size.y * 0.15, wood)
				draw_circle(Vector2(0.65, 0.8) * size, size.y * 0.15, wood)
			VoxelMesher.BLOCK_WORKBENCH:
				_rect(0.08, 0.3, 0.84, 0.16, wood)
				_rect(0.14, 0.46, 0.1, 0.42, Color(0.45, 0.3, 0.16))
				_rect(0.76, 0.46, 0.1, 0.42, Color(0.45, 0.3, 0.16))
				_line(Vector2(0.3, 0.26), Vector2(0.6, 0.08), steel, 3.0)
			VoxelMesher.BLOCK_PLANKS:
				for k in range(3):
					_rect(0.1, 0.18 + 0.24 * k, 0.8, 0.2, Color(0.75, 0.55, 0.32) if k % 2 == 0 else Color(0.68, 0.48, 0.27))
			VoxelMesher.BLOCK_SAND:
				_poly([Vector2(0.06, 0.82), Vector2(0.3, 0.38), Vector2(0.55, 0.55), Vector2(0.72, 0.3), Vector2(0.94, 0.82)], Color(0.9, 0.82, 0.55))
			VoxelMesher.BLOCK_LEAVES:
				for k in range(5):
					_line(Vector2(0.5, 0.9), Vector2(0.1 + 0.2 * k, 0.15), Color(0.25, 0.6, 0.28), 3.0)
			_:
				var col := Color.from_hsv(float(item_id % 17) / 17.0, 0.45, 0.8)
				_rect(0.2, 0.2, 0.6, 0.6, col)
				draw_rect(Rect2(Vector2(0.2, 0.2) * size, Vector2(0.6, 0.6) * size), dark, false, 1.5)


# Animated chest glyph in the chest panel header: the lid swings open.
class _ChestLid extends Control:
	var open := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(56, 44)

	func _draw() -> void:
		var base := Color(0.5, 0.32, 0.15)
		draw_rect(Rect2(6, 22, 44, 20), base)
		draw_rect(Rect2(6, 22, 44, 4), Color(0.85, 0.68, 0.25))
		var lift := open * 16.0
		var lid := PackedVector2Array([Vector2(6, 22), Vector2(50, 22), Vector2(50 - open * 6.0, 22 - 12.0 - lift * 0.4), Vector2(6 + open * 6.0, 22 - 12.0 - lift * 0.4)])
		draw_colored_polygon(lid, Color(0.62, 0.4, 0.2))
		if open > 0.05:
			draw_rect(Rect2(10, 24, 36, 6), Color(1.0, 0.85, 0.35, open * 0.7))
