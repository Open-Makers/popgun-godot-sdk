extends Node3D

## Galleon Blacktide — 18th-century pirate ship Arena FPS for `rules-fps`.
##
## Connects to a 128 Hz `popgun-fps` server running `server.toml`
## (`map = "maps/blacktide.pgmap"`), renders the 4-deck galleon via
## `BlacktideMap`, drives first-person pirate weapons (Flintlock, Cutlass,
## Blunderbuss), 6 original pirate avatars, shootable cabin windows & ship's bells,
## sea-shanty music & black-powder SFX, and local AI bots via `PopgunClient`.

const BlacktideAssets := preload("res://addons/popgun/games/fps/blacktide_assets.gd")
const BlacktideAudio := preload("res://addons/popgun/games/fps/blacktide_audio.gd")
const BlacktideMap := preload("res://addons/popgun/games/fps/blacktide_map.gd")
const BlacktideModels := preload("res://addons/popgun/games/fps/blacktide_models.gd")
const CREDITS_PATH := "res://addons/popgun/games/fps/CREDITS.txt"
const PREFS_PATH := "user://blacktide_prefs.cfg"

const EYE_HEIGHT := 1.6
const CROUCH_EYE_HEIGHT := 1.05
const FP_VIEWMODEL_LAYER := 1 << 1
const WALL_TUCK_PROBE := 0.95
const WALL_TUCK_START := 0.95
const WALL_TUCK_PULLBACK := 0.11
const WALL_TUCK_LIFT := 0.045
const WALL_TUCK_TILT := 0.18
const ALLY_AIM_RANGE := 28.0
const ALLY_AIM_RADIUS := 0.55
const PITCH_LIMIT := 1.50
const MOUSE_SENSITIVITY := 0.0024
const TRACER_LIFETIME := 0.08
const FLINTLOCK_RANGE := 110.0
const BLUNDERBUSS_RANGE := 24.0
const CUTLASS_RANGE := 3.2
const CUTLASS_COMBO_RESET := 1.85
const GLASS_RESPAWN_SECONDS := 25.0
const BLUNDERBUSS_PELLETS := [
	Vector2(0.0, 0.0),
	Vector2(0.055, 0.015),
	Vector2(-0.055, 0.015),
	Vector2(0.032, -0.045),
	Vector2(-0.032, -0.045),
	Vector2(0.0, 0.058),
]

const WEAPON_FLINTLOCK := 0
const WEAPON_CUTLASS := 1
const WEAPON_BLUNDERBUSS := 2
const WEAPON_NAMES := ["Flintlock Pistol", "Boarding Cutlass", "Brass Blunderbuss"]
const WEAPON_COOLDOWNS := [0.85, 0.55, 1.40]

@export var default_server := "127.0.0.1:7777"
@export var default_bot_count := 5

var _client: PopgunClient
var _audio: BlacktideAudio
var _ocean_mesh: MeshInstance3D
var _camera_rig: Node3D
var _camera: Camera3D
var _fp_weapon_mount: Node3D
var _fp_viewport_container: SubViewportContainer
var _fp_viewport: SubViewport
var _fp_camera: Camera3D
var _wall_tuck := 0.0
var _death_in_water := false
var _my_team := 0
var _fp_weapon_node: Node3D
var _muzzle_flash: MeshInstance3D
var _muzzle_light: OmniLight3D
var _avatars_root: Node3D
var _avatars: Dictionary = {}
var _avatar_meta: Dictionary = {}
var _entity_shot_seq: Dictionary = {}
var _entity_prev_hp: Dictionary = {}
var _avatar_muzzle_timers: Dictionary = {}
var _avatar_fire_timers: Dictionary = {}
var _avatar_slash_timers: Dictionary = {}
var _avatar_slash_step: Dictionary = {}
var _avatar_slash_idle: Dictionary = {}
var _entity_prev_pos: Dictionary = {}
var _entity_snap_age: Dictionary = {}
var _entity_vel: Dictionary = {}
var _entity_prev_alive: Dictionary = {}
var _entity_air_time: Dictionary = {}
var _entity_step_phase: Dictionary = {}
var _tracers: Array[Dictionary] = []
var _vfx_puffs: Array[Dictionary] = []
var _bell_swings: Array[Dictionary] = []
var _broken_panes: Array[Dictionary] = []

var _yaw := 0.0
var _pitch := 0.0
var _cam_kick := 0.0
var _cam_roll_kick := 0.0
var _cutlass_swing_t := -1.0
var _cutlass_combo_step := 0
var _cutlass_combo_idle := 99.0
var _damage_flash := 0.0
var _my_prev_hp := 100
var _walk_bob := 0.0
var _pending_connect_from_launch := false
var _pending_connect_addr := ""
var _crouch_toggled := false
var _want_crouch := false
var _my_server_crouched := false
var _eye_height_cur := EYE_HEIGHT
var _my_prev_snap_pos := Vector3.ZERO
var _my_snap_age := 0.0
var _my_vel := Vector3.ZERO
var _my_spawn_pos_initialized := false
var _local_grounded := true
var _local_air_time := 0.0
var _local_step_phase := 0.58
var _last_local_shot_age := 99.0
var _last_local_shot_origin := Vector3.ZERO
var _last_local_shot_dir := Vector3.FORWARD
var _last_local_shot_weapon := WEAPON_FLINTLOCK
var _muzzle_timer := 0.0
var _local_fire_cd := 0.0
var _local_fire_cd_max := 0.85
var _recoil_anim := 0.0
var _ocean_time := 0.0
var _my_alive := false
var _spawn_yaw_initialized := false
var _recapture_fire_suppress := 0.0
var _map_mismatch_active := false
var _map_name_mismatch := false
var _map_http: HTTPRequest = null
var _map_download_sha := ""
var _map_verified_sha := ""
var _map_download_gen := 0
var _menu_open := true
var _was_connected := false
var _fire_queued := false
var _jump_queued := false
var _selected_weapon := WEAPON_FLINTLOCK
var _selected_character := 0

# HUD / Menu widgets
var _hud_layer: CanvasLayer
var _damage_vignette: ColorRect
var _stats_label: Label
var _weapon_label: Label
var _reload_bar: ProgressBar
var _bottom_weapon_box: VBoxContainer
var _track_label: Label
var _map_warning_label: Label
var _status_label: Label
var _crosshair: _Crosshair
var _respawn_label: Label
var _ally_label: Label
var _hp_box: PanelContainer
var _hp_label: Label
var _hp_bar: ProgressBar
var _killfeed_box: VBoxContainer
var _killfeed_entries: Array[Dictionary] = []
var _menu_overlay: CenterContainer
var _credits_overlay: CenterContainer
var _addr_edit: LineEdit
var _connect_btn: Button
var _resume_btn: Button
var _mute_btn: Button
var _bots_spin: SpinBox
var _diff_opt: OptionButton
var _char_cards: Array[Button] = []
var _menu_weapon_btns: Array[Button] = []
var _preview_viewport: SubViewport
var _preview_pivot: Node3D
var _preview_avatar: Node3D
var _preview_slash_timer := 0.0
var _preview_slash_step := -1
var _preview_slash_retrigger := false
var _char_desc_label: Label
var _team_score_label: Label
var _team1_score: int = 0
var _team2_score: int = 0

var _mat_tracer: StandardMaterial3D
var _mat_ball_streak: StandardMaterial3D
var _mat_smoke: StandardMaterial3D
var _mat_spark: StandardMaterial3D
var _mat_splinter: StandardMaterial3D
var _mat_glass_shard: StandardMaterial3D
var _mat_hp_team1: StandardMaterial3D
var _mat_hp_team2: StandardMaterial3D
var _mat_hp_ffa: StandardMaterial3D


func _ready() -> void:
	DisplayServer.window_set_title("PopGun — Galleon Blacktide")
	_configure_window_scale()
	_init_materials()
	_init_audio()
	_build_environment()
	_build_map()
	_build_camera_rig()
	_build_client()
	_build_ui()
	_load_user_prefs()
	_set_menu_open(true)
	_apply_launch_args()


func _configure_window_scale() -> void:
	var win := get_window()
	if win == null:
		return
	win.content_scale_size = Vector2i(1280, 720)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND


func _init_materials() -> void:
	_mat_tracer = StandardMaterial3D.new()
	_mat_tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_tracer.albedo_color = Color(1.0, 0.82, 0.36)
	_mat_tracer.emission_enabled = true
	_mat_tracer.emission = Color(1.0, 0.65, 0.20)
	_mat_tracer.emission_energy_multiplier = 4.2

	_mat_ball_streak = StandardMaterial3D.new()
	_mat_ball_streak.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ball_streak.albedo_color = Color(1.0, 0.86, 0.58)
	_mat_ball_streak.emission_enabled = true
	_mat_ball_streak.emission = Color(1.0, 0.68, 0.28)
	_mat_ball_streak.emission_energy_multiplier = 1.65

	_mat_smoke = StandardMaterial3D.new()
	_mat_smoke.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_mat_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat_smoke.billboard_keep_scale = true
	_mat_smoke.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat_smoke.albedo_texture = BlacktideAssets.get_smoke_texture()
	_mat_smoke.albedo_color = Color(0.90, 0.88, 0.84, 0.65)

	_mat_spark = StandardMaterial3D.new()
	_mat_spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_spark.albedo_color = Color(1.0, 0.90, 0.42)
	_mat_spark.emission_enabled = true
	_mat_spark.emission = Color(1.0, 0.74, 0.22)
	_mat_spark.emission_energy_multiplier = 5.0

	_mat_splinter = StandardMaterial3D.new()
	_mat_splinter.albedo_color = Color(0.56, 0.39, 0.22)
	_mat_splinter.roughness = 0.84

	_mat_glass_shard = StandardMaterial3D.new()
	_mat_glass_shard.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_glass_shard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass_shard.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_glass_shard.albedo_color = Color(0.76, 0.92, 0.96, 0.78)
	_mat_glass_shard.emission_enabled = true
	_mat_glass_shard.emission = Color(0.70, 0.88, 0.95)
	_mat_glass_shard.emission_energy_multiplier = 1.6

	_mat_hp_team1 = _make_unshaded_mat(Color(0.24, 0.62, 0.96))
	_mat_hp_team2 = _make_unshaded_mat(Color(0.92, 0.30, 0.24))
	_mat_hp_ffa = _make_unshaded_mat(Color(0.94, 0.74, 0.28))


func _make_unshaded_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	mat.albedo_color = color
	return mat


func _init_audio() -> void:
	_audio = BlacktideAudio.new()
	_audio.name = "BlacktideAudio"
	add_child(_audio)
	_audio.track_changed.connect(_on_track_changed)


func _on_track_changed(title: String) -> void:
	if _track_label == null:
		return
	if _audio.is_muted():
		_track_label.text = "🔇 Music Muted  ·  [M] Unmute"
	elif not title.is_empty():
		_track_label.text = "♫ %s  ·  [M] Mute Music  [N] Next" % title


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.06, 0.14, 0.30)
	sky_mat.sky_horizon_color = Color(0.96, 0.50, 0.22)
	sky_mat.sky_curve = 0.13
	sky_mat.ground_bottom_color = Color(0.02, 0.08, 0.15)
	sky_mat.ground_horizon_color = Color(0.36, 0.30, 0.34)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.045

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.92
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ssao_enabled = true
	env.ssao_radius = 1.15
	env.ssao_intensity = 1.45
	env.glow_enabled = true
	env.glow_intensity = 0.28
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.52, 0.36)
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-12.0, 48.0, 0.0)
	sun.light_color = Color(1.0, 0.78, 0.48)
	sun.light_energy = 1.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)


func _build_map() -> void:
	_ocean_mesh = BlacktideMap.build_ship(self)
	_build_gun_deck_lantern_glow()
	_avatars_root = Node3D.new()
	_avatars_root.name = "Avatars"
	add_child(_avatars_root)


func _build_gun_deck_lantern_glow() -> void:
	var lantern_root := Node3D.new()
	lantern_root.name = "GunDeckLanternGlow"
	add_child(lantern_root)
	for z_pos: float in [-12.0, -4.0, 4.0, 12.0]:
		for x_pos: float in [-3.2, 3.2]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x_pos, 2.35, z_pos)
			lamp.light_color = Color(1.0, 0.64, 0.24)
			lamp.light_energy = 2.6
			lamp.omni_range = 10.5
			lamp.omni_attenuation = 1.35
			lamp.shadow_enabled = false
			lantern_root.add_child(lamp)


func _build_camera_rig() -> void:
	_camera_rig = Node3D.new()
	_camera_rig.name = "PlayerCameraRig"
	_camera_rig.position = Vector3(0.0, 3.6 + EYE_HEIGHT, 12.0)
	add_child(_camera_rig)

	_camera = Camera3D.new()
	_camera.fov = 90.0
	_camera.near = 0.05
	_camera.far = 280.0
	_camera.cull_mask = 0xFFFFF & ~FP_VIEWMODEL_LAYER
	_camera.current = true
	_camera_rig.add_child(_camera)

	_build_viewmodel_viewport()

	_fp_weapon_mount = Node3D.new()
	_fp_weapon_mount.name = "FpWeaponMount"
	_fp_weapon_mount.position = Vector3(0.24, -0.22, -0.44)
	_fp_camera.add_child(_fp_weapon_mount)

	_muzzle_flash = MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.085
	flash_mesh.height = 0.17
	flash_mesh.material = _mat_tracer
	_muzzle_flash.mesh = flash_mesh
	_muzzle_flash.position = Vector3(0.24, -0.17, -0.92)
	_muzzle_flash.visible = false
	_fp_camera.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.24, -0.16, -0.95)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.28)
	_muzzle_light.light_energy = 7.5
	_muzzle_light.omni_range = 10.5
	_muzzle_light.visible = false
	_camera.add_child(_muzzle_light)

	_apply_viewmodel_layers(_fp_weapon_mount)
	_apply_viewmodel_layers(_muzzle_flash)
	_equip_weapon_visual(_selected_weapon)


# The viewmodel renders in its own viewport (shared world, own depth buffer) so barrels never clip into walls.
func _build_viewmodel_viewport() -> void:
	var fp_layer := CanvasLayer.new()
	fp_layer.name = "FpViewmodelLayer"
	fp_layer.layer = 0
	add_child(fp_layer)

	_fp_viewport_container = SubViewportContainer.new()
	_fp_viewport_container.name = "FpViewportContainer"
	_fp_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fp_viewport_container.stretch = true
	_fp_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fp_layer.add_child(_fp_viewport_container)

	_fp_viewport = SubViewport.new()
	_fp_viewport.own_world_3d = false
	_fp_viewport.transparent_bg = true
	_fp_viewport.world_3d = get_viewport().world_3d
	_fp_viewport.msaa_3d = Viewport.MSAA_2X
	_fp_viewport.audio_listener_enable_3d = false
	_fp_viewport.handle_input_locally = false
	_fp_viewport_container.add_child(_fp_viewport)

	_fp_camera = Camera3D.new()
	_fp_camera.name = "FpViewmodelCamera"
	_fp_camera.cull_mask = FP_VIEWMODEL_LAYER
	_fp_camera.near = 0.01
	_fp_camera.far = 8.0
	_fp_camera.fov = 68.0
	_fp_viewport.add_child(_fp_camera)
	_fp_camera.current = true

	var fp_fill := OmniLight3D.new()
	fp_fill.name = "FpViewmodelFillLight"
	fp_fill.position = Vector3(-0.30, 0.30, 0.25)
	fp_fill.light_cull_mask = FP_VIEWMODEL_LAYER
	fp_fill.light_color = Color(1.0, 0.88, 0.72)
	fp_fill.light_energy = 0.35
	fp_fill.omni_range = 2.4
	fp_fill.shadow_enabled = false
	_fp_camera.add_child(fp_fill)


func _apply_viewmodel_layers(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = FP_VIEWMODEL_LAYER
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_viewmodel_layers(child)


func _update_viewmodel(delta: float) -> void:
	if _fp_viewport.world_3d != get_viewport().world_3d:
		_fp_viewport.world_3d = get_viewport().world_3d
	_fp_camera.global_transform = _camera.global_transform
	_fp_camera.fov = 68.0
	var show_vm := (not _menu_open) and ((not _was_connected) or _my_alive)
	_fp_weapon_mount.visible = show_vm
	_fp_viewport_container.visible = show_vm

	var target := 0.0
	var space := _camera.get_world_3d().direct_space_state
	var from_pt := _camera.global_position
	var cam_basis := _camera.global_transform.basis
	var fwd := -cam_basis.z
	var min_hit_dist := WALL_TUCK_PROBE + 1.0
	if space != null:
		var q1 := PhysicsRayQueryParameters3D.create(from_pt, from_pt + fwd * WALL_TUCK_PROBE, BlacktideMap.SOLID_LAYER)
		var hit1 := space.intersect_ray(q1)
		if not hit1.is_empty():
			var p1: Vector3 = hit1["position"]
			min_hit_dist = minf(min_hit_dist, from_pt.distance_to(p1))
		var barrel_origin := from_pt + cam_basis.x * 0.24 - cam_basis.y * 0.16
		var q2 := PhysicsRayQueryParameters3D.create(barrel_origin, barrel_origin + fwd * WALL_TUCK_PROBE, BlacktideMap.SOLID_LAYER)
		var hit2 := space.intersect_ray(q2)
		if not hit2.is_empty():
			var p2: Vector3 = hit2["position"]
			min_hit_dist = minf(min_hit_dist, barrel_origin.distance_to(p2))
	if min_hit_dist <= WALL_TUCK_PROBE:
		target = clampf(1.0 - min_hit_dist / WALL_TUCK_START, 0.0, 1.0)
	for eid: Variant in _avatars.keys():
		if not bool(_entity_prev_alive.get(eid, false)):
			continue
		var av: Node3D = _avatars[eid] as Node3D
		if av == null or not is_instance_valid(av):
			continue
		var chest := av.global_position + Vector3(0.0, 1.25, 0.0)
		var to_av := chest - from_pt
		var av_dist := to_av.length()
		if av_dist < 1.05 and av_dist > 0.001 and (to_av / av_dist).dot(fwd) > 0.25:
			var avatar_tuck := clampf(1.0 - (av_dist - 0.45) / 0.60, 0.0, 1.0)
			target = maxf(target, avatar_tuck)
	_wall_tuck = lerpf(_wall_tuck, target, 1.0 - exp(-delta * 14.0))
	_fp_weapon_mount.position.z += WALL_TUCK_PULLBACK * _wall_tuck
	_fp_weapon_mount.position.y += WALL_TUCK_LIFT * _wall_tuck
	_fp_weapon_mount.rotation.x += WALL_TUCK_TILT * _wall_tuck


func _equip_weapon_visual(weapon: int) -> void:
	BlacktideModels.attach_weapon_mesh(_fp_weapon_mount, weapon, true, _selected_character, _my_team)
	_fp_weapon_node = _fp_weapon_mount
	_apply_viewmodel_layers(_fp_weapon_mount)
	_update_weapon_hud()


func _select_weapon(weapon: int) -> void:
	var clamped := clampi(weapon, WEAPON_FLINTLOCK, WEAPON_BLUNDERBUSS)
	if clamped == _selected_weapon:
		if _menu_open and clamped == WEAPON_CUTLASS:
			_trigger_preview_slash()
		return
	_selected_weapon = clamped
	_cutlass_swing_t = -1.0
	_recoil_anim = 0.0
	_equip_weapon_visual(_selected_weapon)
	_refresh_menu_weapon_ui()
	_sync_loadout()
	if _menu_open and clamped == WEAPON_CUTLASS:
		_trigger_preview_slash()


func _sync_loadout() -> void:
	if _client != null and _client.has_method("set_fps_loadout"):
		_client.set_fps_loadout(_selected_weapon, _selected_character)


func _build_client() -> void:
	_client = PopgunClient.new()
	_client.name = "PopgunClient"
	_client.rules_name = "fps"
	_client.server_addr = default_server
	_client.auto_connect = false
	_client.render_default_cubes = false
	_client.input_enabled = false
	if _client.has_signal("map_changed"):
		_client.connect("map_changed", _on_map_changed)
	if _client.has_signal("map_file_ready"):
		_client.connect("map_file_ready", _on_map_file_ready)
	add_child(_client)
	_sync_loadout()


func _show_map_warning(message: String) -> void:
	_map_mismatch_active = true
	if _map_warning_label != null:
		_map_warning_label.text = message
		_map_warning_label.visible = not _menu_open


func _clear_map_warning() -> void:
	_map_mismatch_active = false
	if _map_warning_label != null:
		_map_warning_label.visible = false


func _cancel_map_download(reset_verified: bool = false) -> void:
	_map_download_gen += 1
	_map_download_sha = ""
	if reset_verified:
		_map_verified_sha = ""
		_map_name_mismatch = false
	if _map_http != null:
		_map_http.cancel_request()
		_map_http.queue_free()
		_map_http = null


func _on_map_changed(map_name: String, map_hash: String, map_epoch: int) -> void:
	if map_epoch > 0:
		_clear_avatars()
	if _status_label != null and not map_name.is_empty():
		_status_label.text = "Map: %s (#%d, %s)" % [map_name, map_epoch, map_hash.left(8)]
	var norm_name := map_name.strip_edges().get_file().get_basename().to_lower()
	_map_name_mismatch = (not norm_name.is_empty() and norm_name != "blacktide")
	if _map_name_mismatch:
		_show_map_warning("⚠ SERVER MAP MISMATCH: server runs '%s' (%s) — switch server.toml to map = \"maps/blacktide.pgmap\"!" % [map_name, map_hash.left(8)])
	else:
		_clear_map_warning()


func _on_map_file_ready(url: String, sha: String, size: int) -> void:
	if url.is_empty() or sha.is_empty() or size <= 0:
		return
	if sha == _map_download_sha:
		return
	if sha == _map_verified_sha:
		if not _map_name_mismatch:
			_clear_map_warning()
		return
	_cancel_map_download()
	_map_download_sha = sha
	_start_map_download(url, sha, size, 0, _map_download_gen)


func _start_map_download(url: String, sha: String, size: int, attempt: int, gen: int) -> void:
	if gen != _map_download_gen or _client == null or str(_client.get_map_file_sha256()) != sha:
		return
	if _map_http != null:
		_map_http.cancel_request()
		_map_http.queue_free()
		_map_http = null
	var http := HTTPRequest.new()
	http.max_redirects = 0
	http.body_size_limit = size
	http.timeout = 10.0 + float(size) / 262144.0
	add_child(http)
	_map_http = http
	http.request_completed.connect(
		func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			_on_map_download_completed(http, url, sha, size, attempt, gen, result, response_code, body)
	)
	var err := http.request(url)
	if err != OK:
		_retry_or_fail_map_download(http, url, sha, size, attempt, gen, "request error %d" % err, true)


func _on_map_download_completed(
	http: HTTPRequest,
	url: String,
	sha: String,
	size: int,
	attempt: int,
	gen: int,
	result: int,
	response_code: int,
	body: PackedByteArray,
) -> void:
	if _map_http == http:
		_map_http = null
	if is_instance_valid(http):
		http.queue_free()
	if gen != _map_download_gen or _client == null or str(_client.get_map_file_sha256()) != sha:
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			_map_download_sha = ""
			_show_map_warning("⚠ Server map file changed on disk — restart the server")
			return
		var retryable := result != HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED
		_retry_or_fail_map_download(null, url, sha, size, attempt, gen, "network error %d" % result, retryable)
		return
	if response_code != 200:
		var retryable := response_code == 429 or (response_code >= 500 and response_code < 600)
		_retry_or_fail_map_download(null, url, sha, size, attempt, gen, "HTTP %d" % response_code, retryable)
		return
	_map_download_sha = ""
	var verify_rc: int = _client.verify_map_file(body)
	if verify_rc == 0:
		_map_verified_sha = sha
		if not _map_name_mismatch:
			_clear_map_warning()
	elif verify_rc == 2 or verify_rc == 3:
		_show_map_warning("⚠ Server map file changed on disk — restart the server")
	else:
		_show_map_warning("⚠ Map download failed (verify error %d)" % verify_rc)


func _retry_or_fail_map_download(
	http: HTTPRequest,
	url: String,
	sha: String,
	size: int,
	attempt: int,
	gen: int,
	reason: String,
	retryable: bool,
) -> void:
	if http != null:
		if _map_http == http:
			_map_http = null
		if is_instance_valid(http):
			http.queue_free()
	if gen != _map_download_gen or _client == null or str(_client.get_map_file_sha256()) != sha:
		return
	if retryable and attempt < 2:
		var delay := randf_range(0.5, 1.5)
		get_tree().create_timer(delay).timeout.connect(
			func() -> void:
				_start_map_download(url, sha, size, attempt + 1, gen)
		)
		return
	_map_download_sha = ""
	_show_map_warning("⚠ Map download failed (%s)" % reason)


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.05, 0.92)
	style.border_color = Color(0.76, 0.58, 0.24, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style


func _build_ui() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 1
	add_child(_hud_layer)

	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_vignette.color = Color(0.75, 0.06, 0.04, 0.0)
	_hud_layer.add_child(_damage_vignette)

	_stats_label = Label.new()
	_stats_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_stats_label.offset_left = 18
	_stats_label.offset_top = 14
	_stats_label.add_theme_font_size_override("font_size", 15)
	_stats_label.add_theme_color_override("font_color", Color(0.98, 0.93, 0.80))
	_stats_label.text = "Disconnected"
	_style_hud_pill(_stats_label)
	_hud_layer.add_child(_stats_label)

	_team_score_label = Label.new()
	_team_score_label.anchor_left = 0.5
	_team_score_label.anchor_right = 0.5
	_team_score_label.anchor_top = 0.0
	_team_score_label.offset_top = 12
	_team_score_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_team_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_team_score_label.add_theme_font_size_override("font_size", 15)
	_team_score_label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76))
	_team_score_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_team_score_label.add_theme_constant_override("outline_size", 2)
	_team_score_label.text = "BLUE CREW  0 — 0  RED CREW"
	_team_score_label.visible = false
	var score_style := StyleBoxFlat.new()
	score_style.bg_color = Color(0.06, 0.07, 0.09, 0.84)
	score_style.border_color = Color(0.76, 0.60, 0.30, 0.85)
	score_style.set_border_width_all(1)
	score_style.set_corner_radius_all(8)
	score_style.content_margin_left = 14
	score_style.content_margin_right = 14
	score_style.content_margin_top = 6
	score_style.content_margin_bottom = 6
	_team_score_label.add_theme_stylebox_override("normal", score_style)
	_hud_layer.add_child(_team_score_label)

	_map_warning_label = Label.new()
	_map_warning_label.anchor_left = 0.5
	_map_warning_label.anchor_right = 0.5
	_map_warning_label.anchor_top = 0.0
	_map_warning_label.offset_top = 86
	_map_warning_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_map_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_warning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_warning_label.add_theme_font_size_override("font_size", 14)
	_map_warning_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	_map_warning_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_map_warning_label.add_theme_constant_override("outline_size", 3)
	var warn_style := StyleBoxFlat.new()
	warn_style.bg_color = Color(0.46, 0.08, 0.06, 0.92)
	warn_style.border_color = Color(0.96, 0.68, 0.22, 0.95)
	warn_style.set_border_width_all(2)
	warn_style.set_corner_radius_all(6)
	warn_style.content_margin_left = 14
	warn_style.content_margin_right = 14
	warn_style.content_margin_top = 6
	warn_style.content_margin_bottom = 6
	_map_warning_label.add_theme_stylebox_override("normal", warn_style)
	_map_warning_label.visible = false
	_hud_layer.add_child(_map_warning_label)

	_track_label = Label.new()
	_track_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_track_label.offset_left = -460
	_track_label.offset_right = -18
	_track_label.offset_top = 14
	_track_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_track_label.add_theme_font_size_override("font_size", 13)
	_track_label.add_theme_color_override("font_color", Color(0.88, 0.74, 0.44))
	_track_label.text = "Shanty: %s" % _audio.get_current_track_title()
	_track_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_style_hud_pill(_track_label)
	_hud_layer.add_child(_track_label)

	_killfeed_box = VBoxContainer.new()
	_killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_killfeed_box.offset_left = -360
	_killfeed_box.offset_right = -18
	_killfeed_box.offset_top = 52
	_killfeed_box.offset_bottom = 220
	_killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_killfeed_box.add_theme_constant_override("separation", 4)
	_hud_layer.add_child(_killfeed_box)

	_hp_box = PanelContainer.new()
	_hp_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hp_box.offset_left = 18
	_hp_box.offset_top = -76
	_hp_box.offset_right = 224
	_hp_box.offset_bottom = -14
	_hp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_box.add_theme_stylebox_override("panel", _make_hud_pill_style())
	_hud_layer.add_child(_hp_box)

	var hp_inner := VBoxContainer.new()
	hp_inner.add_theme_constant_override("separation", 4)
	_hp_box.add_child(hp_inner)

	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 15)
	_hp_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.72))
	_hp_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_hp_label.add_theme_constant_override("outline_size", 2)
	_hp_label.text = "HP 100 / 100  ·  COAT 50"
	hp_inner.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(182, 10)
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.84, 0.34, 0.22, 0.95)
	hp_fill.set_corner_radius_all(3)
	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color(0.14, 0.16, 0.20, 0.85)
	hp_bg.set_corner_radius_all(3)
	_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	_hp_bar.add_theme_stylebox_override("background", hp_bg)
	hp_inner.add_child(_hp_bar)

	_bottom_weapon_box = VBoxContainer.new()
	_bottom_weapon_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_weapon_box.offset_top = -82
	_bottom_weapon_box.offset_bottom = -14
	_bottom_weapon_box.offset_left = 240
	_bottom_weapon_box.offset_right = -240
	_bottom_weapon_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_hud_layer.add_child(_bottom_weapon_box)

	var weapon_pill := PanelContainer.new()
	weapon_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	weapon_pill.add_theme_stylebox_override("panel", _make_hud_pill_style())
	_bottom_weapon_box.add_child(weapon_pill)

	var weapon_inner := VBoxContainer.new()
	weapon_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	weapon_pill.add_child(weapon_inner)

	_weapon_label = Label.new()
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_label.add_theme_font_size_override("font_size", 15)
	_weapon_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.62))
	_weapon_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_weapon_label.add_theme_constant_override("outline_size", 3)
	weapon_inner.add_child(_weapon_label)

	_reload_bar = ProgressBar.new()
	_reload_bar.min_value = 0.0
	_reload_bar.max_value = 1.0
	_reload_bar.value = 1.0
	_reload_bar.show_percentage = false
	_reload_bar.custom_minimum_size = Vector2(260, 8)
	weapon_inner.add_child(_reload_bar)

	_respawn_label = Label.new()
	_respawn_label.set_anchors_preset(Control.PRESET_CENTER)
	_respawn_label.offset_left = -220
	_respawn_label.offset_right = 220
	_respawn_label.offset_top = -90
	_respawn_label.offset_bottom = -50
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_font_size_override("font_size", 24)
	_respawn_label.add_theme_color_override("font_color", Color(0.98, 0.42, 0.28))
	_respawn_label.text = "LOST AT SEA — RESPAWNING ON DECK..."
	_style_hud_pill(_respawn_label)
	_respawn_label.visible = false
	_hud_layer.add_child(_respawn_label)

	_ally_label = Label.new()
	_ally_label.set_anchors_preset(Control.PRESET_CENTER)
	_ally_label.offset_left = -160
	_ally_label.offset_right = 160
	_ally_label.offset_top = 26
	_ally_label.offset_bottom = 52
	_ally_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ally_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_label.add_theme_font_size_override("font_size", 14)
	_ally_label.add_theme_color_override("font_color", Color(0.52, 1.0, 0.72))
	_ally_label.text = "ALLY — NO FRIENDLY FIRE"
	_style_hud_pill(_ally_label)
	_ally_label.visible = false
	_hud_layer.add_child(_ally_label)

	_crosshair = _Crosshair.new()
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_crosshair)

	_build_menu_ui()
	_build_credits_ui()
	_update_weapon_hud()


func _make_hud_pill_style() -> StyleBoxFlat:
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.06, 0.08, 0.11, 0.84)
	pill.border_color = Color(0.72, 0.56, 0.28, 0.65)
	pill.set_border_width_all(1)
	pill.set_corner_radius_all(5)
	pill.content_margin_left = 10.0
	pill.content_margin_right = 10.0
	pill.content_margin_top = 6.0
	pill.content_margin_bottom = 6.0
	return pill


func _push_killfeed(text: String) -> void:
	if _killfeed_box == null:
		return
	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76))
	lbl.text = text
	_style_hud_pill(lbl)
	_killfeed_box.add_child(lbl)
	_killfeed_entries.append({"label": lbl, "ttl": 5.0})
	while _killfeed_entries.size() > 4:
		var oldest: Dictionary = _killfeed_entries.pop_front()
		var old_lbl: Label = oldest["label"]
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()


func _update_killfeed(delta: float) -> void:
	var i := _killfeed_entries.size() - 1
	while i >= 0:
		var entry: Dictionary = _killfeed_entries[i]
		entry["ttl"] = float(entry["ttl"]) - delta
		var lbl: Label = entry["label"]
		if float(entry["ttl"]) <= 0.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_killfeed_entries.remove_at(i)
		elif float(entry["ttl"]) < 1.0:
			lbl.modulate.a = clampf(float(entry["ttl"]), 0.0, 1.0)
		i -= 1


func _style_hud_pill(label: Label) -> void:
	label.add_theme_stylebox_override("normal", _make_hud_pill_style())
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 3)


func _build_menu_ui() -> void:
	_menu_overlay = CenterContainer.new()
	_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_layer.add_child(_menu_overlay)

	var menu_panel := PanelContainer.new()
	menu_panel.custom_minimum_size = Vector2(700.0, 0.0)
	menu_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_menu_overlay.add_child(menu_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	menu_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "GALLEON BLACKTIDE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.96, 0.80, 0.40))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "18th-Century 4-Deck Pirate Arena · Kambuz, Cabins, Windows & Bell · PopGun 128Hz"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.84, 0.78, 0.68))
	vbox.add_child(subtitle)

	var showcase := HBoxContainer.new()
	showcase.add_theme_constant_override("separation", 14)
	vbox.add_child(showcase)

	# Live 3D rotating portrait of the selected pirate crew member.
	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(252, 282)
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.08, 0.06, 0.05, 0.96)
	pstyle.border_color = Color(0.84, 0.64, 0.28, 0.95)
	pstyle.set_border_width_all(2)
	pstyle.set_corner_radius_all(6)
	preview_frame.add_theme_stylebox_override("panel", pstyle)
	showcase.add_child(preview_frame)

	# Render at 480x540 and display at 0.5 scale so the 240x270 layout slot gets crisp 2x pixels.
	var svc_slot := Control.new()
	svc_slot.custom_minimum_size = Vector2(240, 270)
	svc_slot.clip_contents = true
	preview_frame.add_child(svc_slot)

	var svc := SubViewportContainer.new()
	svc.stretch = false
	svc.custom_minimum_size = Vector2(480, 540)
	svc.scale = Vector2(0.5, 0.5)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	svc_slot.add_child(svc)

	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = false
	sv.size = Vector2i(480, 540)
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(sv)
	_preview_viewport = sv

	var prev_env := WorldEnvironment.new()
	var pe := Environment.new()
	var prev_sky_mat := ProceduralSkyMaterial.new()
	prev_sky_mat.sky_top_color = Color(0.16, 0.24, 0.36)
	prev_sky_mat.sky_horizon_color = Color(0.56, 0.44, 0.32)
	prev_sky_mat.ground_horizon_color = Color(0.28, 0.20, 0.14)
	prev_sky_mat.ground_bottom_color = Color(0.10, 0.07, 0.05)
	var prev_sky := Sky.new()
	prev_sky.sky_material = prev_sky_mat
	pe.sky = prev_sky
	pe.background_mode = Environment.BG_COLOR
	pe.background_color = Color(0.07, 0.055, 0.05)
	pe.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	pe.ambient_light_color = Color(0.72, 0.58, 0.44)
	pe.ambient_light_sky_contribution = 0.55
	pe.ambient_light_energy = 0.72
	pe.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	prev_env.environment = pe
	sv.add_child(prev_env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 34.0, 0.0)
	key_light.light_color = Color(1.0, 0.89, 0.73)
	key_light.light_energy = 1.48
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 5.0
	key_light.shadow_bias = 0.02
	key_light.shadow_normal_bias = 1.4
	sv.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(-1.55, 1.88, -1.45)
	rim_light.light_color = Color(0.46, 0.72, 0.98)
	rim_light.light_energy = 2.35
	rim_light.omni_range = 5.5
	sv.add_child(rim_light)

	var fill_light := OmniLight3D.new()
	fill_light.position = Vector3(1.25, 0.62, 1.65)
	fill_light.light_color = Color(0.96, 0.68, 0.40)
	fill_light.light_energy = 0.68
	fill_light.omni_range = 4.5
	sv.add_child(fill_light)

	var prev_cam := Camera3D.new()
	prev_cam.fov = 36.5
	prev_cam.position = Vector3(0.0, 1.02, 3.12)
	sv.add_child(prev_cam)
	prev_cam.look_at(Vector3(0.0, 0.96, 0.0), Vector3.UP)

	_preview_pivot = Node3D.new()
	_preview_pivot.rotation.y = PI - 0.34
	sv.add_child(_preview_pivot)

	# Right side: 6 clickable pirate crew cards + weapon loadout + profile summary.
	var crew_col := VBoxContainer.new()
	crew_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crew_col.add_theme_constant_override("separation", 6)
	showcase.add_child(crew_col)

	var crew_hdr := Label.new()
	crew_hdr.text = "CHOOSE YOUR PIRATE"
	crew_hdr.add_theme_font_size_override("font_size", 13)
	crew_hdr.add_theme_color_override("font_color", Color(0.94, 0.78, 0.42))
	crew_col.add_child(crew_hdr)

	var crew_grid := GridContainer.new()
	crew_grid.columns = 2
	crew_grid.add_theme_constant_override("h_separation", 6)
	crew_grid.add_theme_constant_override("v_separation", 6)
	crew_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crew_col.add_child(crew_grid)

	_char_cards.clear()
	for idx in range(BlacktideModels.CHARACTERS.size()):
		var p: Dictionary = BlacktideModels.CHARACTERS[idx]
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 48)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = " %s\n %s" % [p["name"], p["role"]]
		card.add_theme_font_size_override("font_size", 12)
		var captured_idx := idx
		card.pressed.connect(func() -> void: _on_character_selected(captured_idx))
		crew_grid.add_child(card)
		_char_cards.append(card)

	var wpn_row := HBoxContainer.new()
	wpn_row.add_theme_constant_override("separation", 6)
	crew_col.add_child(wpn_row)
	var wpn_short := ["[1] Flintlock", "[2] Cutlass", "[3] Blunderbuss"]
	_menu_weapon_btns.clear()
	for w_idx in range(wpn_short.size()):
		var wbtn := Button.new()
		wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbtn.custom_minimum_size = Vector2(0, 26)
		wbtn.text = wpn_short[w_idx]
		wbtn.add_theme_font_size_override("font_size", 11)
		var cap_w := w_idx
		wbtn.pressed.connect(func() -> void: _select_weapon(cap_w))
		wpn_row.add_child(wbtn)
		_menu_weapon_btns.append(wbtn)

	_char_desc_label = Label.new()
	_char_desc_label.add_theme_font_size_override("font_size", 12)
	_char_desc_label.add_theme_color_override("font_color", Color(0.84, 0.76, 0.62))
	_char_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_char_desc_label.text = _character_summary(_selected_character)
	crew_col.add_child(_char_desc_label)

	_refresh_character_preview()

	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 8)
	vbox.add_child(addr_row)
	var addr_lbl := Label.new()
	addr_lbl.text = "Server:"
	addr_lbl.custom_minimum_size = Vector2(72, 0)
	addr_row.add_child(addr_lbl)
	_addr_edit = LineEdit.new()
	_addr_edit.text = default_server
	_addr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_addr_edit.text_submitted.connect(_on_addr_submitted)
	addr_row.add_child(_addr_edit)

	_connect_btn = Button.new()
	_connect_btn.text = "Board Ship (Connect)"
	_connect_btn.pressed.connect(_on_connect_pressed)
	vbox.add_child(_connect_btn)

	_resume_btn = Button.new()
	_resume_btn.text = "Return to Deck"
	_resume_btn.visible = false
	_resume_btn.pressed.connect(func() -> void: _set_menu_open(false))
	vbox.add_child(_resume_btn)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 8)
	vbox.add_child(bot_row)
	var bot_lbl := Label.new()
	bot_lbl.text = "Crew Bots:"
	bot_lbl.custom_minimum_size = Vector2(72, 0)
	bot_row.add_child(bot_lbl)
	_bots_spin = SpinBox.new()
	_bots_spin.min_value = 0
	_bots_spin.max_value = 15
	_bots_spin.value = default_bot_count
	bot_row.add_child(_bots_spin)

	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Deckhand (Easy)", 0)
	_diff_opt.add_item("Corsair (Medium)", 1)
	_diff_opt.add_item("Captain (Hard)", 2)
	_diff_opt.select(1)
	_diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_child(_diff_opt)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	vbox.add_child(action_row)

	var apply_bots_btn := Button.new()
	apply_bots_btn.text = "Update Bots"
	apply_bots_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_bots_btn.pressed.connect(_apply_bots)
	action_row.add_child(apply_bots_btn)

	_mute_btn = Button.new()
	_mute_btn.pressed.connect(_on_toggle_mute)
	action_row.add_child(_mute_btn)
	_refresh_mute_ui()

	var credits_btn := Button.new()
	credits_btn.text = "Credits & Sources"
	credits_btn.pressed.connect(func() -> void: _credits_overlay.visible = true)
	action_row.add_child(credits_btn)

	_status_label = Label.new()
	_status_label.text = "Server: popgun-fps --config godot/addons/popgun/games/fps/server.toml"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.75, 0.72, 0.66))
	vbox.add_child(_status_label)

	var hint := Label.new()
	hint.text = "WASD move · Shift sprint · C/Ctrl crouch · Space jump · 1/2/3 weapons · [M] mute music · Esc menu"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.86, 0.76, 0.56))
	vbox.add_child(hint)


func _build_credits_ui() -> void:
	_credits_overlay = CenterContainer.new()
	_credits_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_overlay.visible = false
	_hud_layer.add_child(_credits_overlay)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620.0, 440.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	_credits_overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var heading := Label.new()
	heading.text = "CREDITS & ASSET SOURCES"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color(0.96, 0.80, 0.40))
	vbox.add_child(heading)

	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = false
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	body.text = _load_credits_bbcode()
	vbox.add_child(body)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.pressed.connect(func() -> void: _credits_overlay.visible = false)
	vbox.add_child(close_btn)


func _load_credits_bbcode() -> String:
	var raw := "Galleon Blacktide — PopGun Arena FPS\nhttps://github.com/Open-Makers/muliplayer-fps-engine"
	if FileAccess.file_exists(CREDITS_PATH):
		var f := FileAccess.open(CREDITS_PATH, FileAccess.READ)
		if f != null:
			raw = f.get_as_text()
			f.close()
	var regex := RegEx.new()
	regex.compile("(https?://[^\\s\\)]+)")
	return regex.sub(raw, "[url=$1][color=#f0c468]$1[/color][/url]", true)


func _character_summary(char_id: int) -> String:
	var p: Dictionary = BlacktideModels.CHARACTERS[clampi(char_id, 0, BlacktideModels.CHARACTERS.size() - 1)]
	return "Loadout profile: %s · %s hat · distinctive coat & trim." % [p["role"], str(p["hat"]).capitalize()]


func _on_character_selected(idx: int) -> void:
	_selected_character = clampi(idx, 0, BlacktideModels.CHARACTERS.size() - 1)
	if _char_desc_label != null:
		_char_desc_label.text = _character_summary(_selected_character)
	_equip_weapon_visual(_selected_weapon)
	_refresh_character_preview()
	_sync_loadout()


func _refresh_character_preview() -> void:
	if _preview_pivot != null:
		for child in _preview_pivot.get_children():
			child.queue_free()
		var pedestal := MeshInstance3D.new()
		var ped_cyl := CylinderMesh.new()
		ped_cyl.top_radius = 0.60
		ped_cyl.bottom_radius = 0.64
		ped_cyl.height = 0.08
		ped_cyl.radial_segments = 48
		ped_cyl.material = BlacktideAssets.get_wood_planks(
			"menu_pedestal_oak",
			Color(0.32, 0.21, 0.13),
			Color(0.16, 0.10, 0.06),
			0.76,
			Vector3(1.8, 1.8, 1.8),
			false,
			6
		)
		pedestal.mesh = ped_cyl
		pedestal.position = Vector3(0.0, -0.04, 0.0)
		_preview_pivot.add_child(pedestal)

		var ped_rim := MeshInstance3D.new()
		var rim_torus := TorusMesh.new()
		rim_torus.inner_radius = 0.595
		rim_torus.outer_radius = 0.625
		rim_torus.rings = 48
		rim_torus.ring_segments = 12
		rim_torus.material = BlacktideAssets.get_metal("menu_pedestal_brass", Color(0.84, 0.62, 0.24), 0.28, 0.90, Vector3(2.0, 2.0, 2.0), false)
		ped_rim.mesh = rim_torus
		ped_rim.position = Vector3(0.0, -0.008, 0.0)
		_preview_pivot.add_child(ped_rim)

		var avatar := BlacktideModels.build_pirate_avatar(_selected_character, 0, false)
		var wm := BlacktideModels.get_weapon_mount(avatar)
		if wm != null:
			BlacktideModels.attach_weapon_mesh(wm, _selected_weapon, false, _selected_character, 0)
		_preview_pivot.add_child(avatar)
		_preview_avatar = avatar
		_preview_slash_timer = 0.0
		_preview_slash_retrigger = false
		BlacktideModels.drive_avatar_animation(
			_preview_avatar, 0.016, Vector3.ZERO, false, false, 0.0, _selected_weapon, 0.0, 0.0, true, false, 0
		)
		_preview_pivot.rotation.y = PI - 0.34
	_refresh_menu_weapon_ui()

	for idx in range(_char_cards.size()):
		var p: Dictionary = BlacktideModels.CHARACTERS[idx]
		var coat: Color = p["coat"]
		var trim: Color = p["trim"]
		var selected := (idx == _selected_character)
		var st := StyleBoxFlat.new()
		st.bg_color = coat.lerp(Color(0.10, 0.08, 0.07), 0.35 if selected else 0.58)
		st.border_color = Color(0.98, 0.82, 0.36) if selected else trim.darkened(0.35)
		st.set_border_width_all(2 if selected else 1)
		st.set_corner_radius_all(5)
		st.content_margin_left = 8
		st.content_margin_right = 8
		st.content_margin_top = 5
		st.content_margin_bottom = 5
		_char_cards[idx].add_theme_stylebox_override("normal", st)
		_char_cards[idx].add_theme_stylebox_override("hover", st)
		_char_cards[idx].add_theme_stylebox_override("pressed", st)
		_char_cards[idx].add_theme_color_override(
			"font_color",
			Color(1.0, 0.94, 0.78) if selected else Color(0.86, 0.82, 0.74)
		)


func _refresh_menu_weapon_ui() -> void:
	if _preview_avatar != null and is_instance_valid(_preview_avatar):
		var wm := BlacktideModels.get_weapon_mount(_preview_avatar)
		if wm != null:
			BlacktideModels.attach_weapon_mesh(wm, _selected_weapon, false, _selected_character, 0)
	for w_idx in range(_menu_weapon_btns.size()):
		var active := (w_idx == _selected_weapon)
		var wst := StyleBoxFlat.new()
		wst.bg_color = Color(0.26, 0.19, 0.10, 0.95) if active else Color(0.11, 0.09, 0.08, 0.88)
		wst.border_color = Color(0.98, 0.82, 0.36) if active else Color(0.42, 0.33, 0.20)
		wst.set_border_width_all(2 if active else 1)
		wst.set_corner_radius_all(4)
		wst.content_margin_left = 6
		wst.content_margin_right = 6
		wst.content_margin_top = 3
		wst.content_margin_bottom = 3
		_menu_weapon_btns[w_idx].add_theme_stylebox_override("normal", wst)
		_menu_weapon_btns[w_idx].add_theme_stylebox_override("hover", wst)
		_menu_weapon_btns[w_idx].add_theme_stylebox_override("pressed", wst)
		_menu_weapon_btns[w_idx].add_theme_color_override(
			"font_color",
			Color(1.0, 0.94, 0.76) if active else Color(0.80, 0.75, 0.66)
		)


func _trigger_preview_slash() -> void:
	if _preview_avatar == null or not is_instance_valid(_preview_avatar):
		return
	_preview_slash_step = (_preview_slash_step + 1) % 3
	_preview_slash_timer = 0.44
	_preview_slash_retrigger = true


func _refresh_mute_ui() -> void:
	if _mute_btn != null:
		_mute_btn.text = "Unmute Music [M]" if _audio.is_muted() else "Mute Music [M]"
	_on_track_changed(_audio.get_current_track_title())


func _on_toggle_mute() -> void:
	var muted := _audio.toggle_mute()
	_refresh_mute_ui()
	_save_user_pref("audio", "music_muted", muted)


func _on_addr_submitted(_text: String) -> void:
	if not _client.is_connected_to_server() and not _was_connected:
		_on_connect_pressed()


func _update_weapon_hud() -> void:
	if _weapon_label == null:
		return
	var slots: Array[String] = []
	for i in range(WEAPON_NAMES.size()):
		if i == _selected_weapon:
			slots.append("[%d] > %s <" % [i + 1, WEAPON_NAMES[i]])
		else:
			slots.append("[%d] %s" % [i + 1, WEAPON_NAMES[i]])
	_weapon_label.text = "   ·   ".join(slots)


func _reset_local_movement_state() -> void:
	_crouch_toggled = false
	_want_crouch = false
	_my_server_crouched = false
	_eye_height_cur = EYE_HEIGHT
	_my_spawn_pos_initialized = false
	_my_vel = Vector3.ZERO
	_my_snap_age = 0.0
	_local_grounded = true
	_local_air_time = 0.0
	_local_step_phase = 0.58
	_cam_kick = 0.0
	_cam_roll_kick = 0.0
	_cutlass_swing_t = -1.0
	_cutlass_combo_step = 0
	_cutlass_combo_idle = 99.0
	if _camera != null:
		_camera.rotation.z = 0.0


func _connect_from_launch() -> void:
	_on_connect_impl(true)


func _on_connect_pressed() -> void:
	_on_connect_impl(false)


func _on_connect_impl(from_launch: bool) -> void:
	if _client.is_connected_to_server() or _was_connected:
		_client.configure_bots(false, 0, 1)
		_client.disconnect_from_server()
		_was_connected = false
		_spawn_yaw_initialized = false
		_cancel_map_download(true)
		_clear_map_warning()
		_my_team = 0
		_reset_local_movement_state()
		_equip_weapon_visual(_selected_weapon)
		_connect_btn.text = "Board Ship (Connect)"
		_resume_btn.visible = false
		_clear_avatars()
		_audio.set_menu_mode(true)
		_status_label.text = "Disconnected."
		_refresh_hud_visibility()
		return

	var addr := _addr_edit.text.strip_edges()
	if addr.is_empty():
		addr = default_server
	_pending_connect_addr = addr
	_pending_connect_from_launch = from_launch
	_client.rules_name = "fps"
	_sync_loadout()
	_status_label.text = "Sailing to %s..." % addr
	if not _client.connect_to(addr):
		_pending_connect_from_launch = false
		_status_label.text = "Connect failed: %s" % _client.get_status_text()


func _apply_bots() -> void:
	if not _client.is_connected_to_server():
		return
	var count := int(_bots_spin.value)
	var diff := _diff_opt.selected
	_client.configure_bots(count > 0, count, diff)


func _refresh_hud_visibility() -> void:
	if _menu_open:
		if _stats_label != null:
			_stats_label.visible = false
		if _track_label != null:
			_track_label.visible = false
		if _map_warning_label != null:
			_map_warning_label.visible = false
		if _bottom_weapon_box != null:
			_bottom_weapon_box.visible = false
		if _hp_box != null:
			_hp_box.visible = false
		if _crosshair != null:
			_crosshair.visible = false
		if _ally_label != null:
			_ally_label.visible = false
		if _respawn_label != null:
			_respawn_label.visible = false
		if _team_score_label != null:
			_team_score_label.visible = false
		if _killfeed_box != null:
			_killfeed_box.visible = false
		return

	if _stats_label != null:
		_stats_label.visible = true
	if _track_label != null:
		_track_label.visible = true
	if _map_warning_label != null:
		_map_warning_label.visible = _map_mismatch_active
	if _killfeed_box != null:
		_killfeed_box.visible = true
	var show_combat_hud := (not _was_connected) or _my_alive
	if _bottom_weapon_box != null:
		_bottom_weapon_box.visible = show_combat_hud
	if _hp_box != null:
		_hp_box.visible = show_combat_hud
	if _crosshair != null:
		_crosshair.visible = show_combat_hud
	if _team_score_label != null:
		_team_score_label.visible = _was_connected
	if _respawn_label != null:
		_respawn_label.visible = _was_connected and (not _my_alive)
	if not show_combat_hud and _ally_label != null:
		_ally_label.visible = false


func _set_menu_open(open: bool) -> void:
	_menu_open = open
	_menu_overlay.visible = open
	if _preview_viewport != null:
		_preview_viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED
		)
	if not open and _credits_overlay != null:
		_credits_overlay.visible = false
	_refresh_hud_visibility()
	if _fp_weapon_mount != null:
		_fp_weapon_mount.visible = (not open) and (_my_alive or not _was_connected)
	if open:
		_crouch_toggled = false
		_want_crouch = false
		_cam_kick = 0.0
		_cam_roll_kick = 0.0
		_cutlass_swing_t = -1.0
		if _camera != null:
			_camera.rotation.z = 0.0
		if _muzzle_flash != null:
			_muzzle_flash.visible = false
		if _muzzle_light != null:
			_muzzle_light.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_client.input_enabled = false
		if _client.has_method("set_fps_crouch"):
			_client.set_fps_crouch(false)
		_client.clear_fps_input()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_client.input_enabled = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if not _menu_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _credits_overlay != null and _credits_overlay.visible:
				_credits_overlay.visible = false
				return
			if _client.is_connected_to_server():
				_set_menu_open(not _menu_open)
			return
		if event.keycode == KEY_M and not (_addr_edit != null and _addr_edit.has_focus()):
			_on_toggle_mute()
			return
		if event.keycode == KEY_N and not (_addr_edit != null and _addr_edit.has_focus()):
			_audio.next_battle_track()
			return
		if not (_addr_edit != null and _addr_edit.has_focus()):
			if event.keycode == KEY_1:
				_select_weapon(WEAPON_FLINTLOCK)
				if _menu_open:
					return
			elif event.keycode == KEY_2:
				_select_weapon(WEAPON_CUTLASS)
				if _menu_open:
					return
			elif event.keycode == KEY_3:
				_select_weapon(WEAPON_BLUNDERBUSS)
				if _menu_open:
					return
		if not _menu_open:
			if event.keycode == KEY_SPACE:
				_crouch_toggled = false
				_jump_queued = true
			elif event.keycode == KEY_C:
				_crouch_toggled = not _crouch_toggled
			elif event.keycode == KEY_Q:
				_select_weapon((_selected_weapon + 1) % WEAPON_NAMES.size())

	if _menu_open:
		return

	if event is InputEventMouseButton:
		var mb_focus := event as InputEventMouseButton
		if mb_focus.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_recapture_fire_suppress = 0.15
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_yaw = wrapf(_yaw - mm.relative.x * MOUSE_SENSITIVITY, -PI, PI)
		_pitch = clampf(_pitch - mm.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)
		_camera_rig.rotation.y = _yaw
		_camera.rotation.x = _pitch
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_fire_queued = true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_select_weapon((_selected_weapon + WEAPON_NAMES.size() - 1) % WEAPON_NAMES.size())
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_select_weapon((_selected_weapon + 1) % WEAPON_NAMES.size())


func _process(delta: float) -> void:
	_poll_launch_url()
	_ocean_time += delta
	_last_local_shot_age += delta
	if _recapture_fire_suppress > 0.0:
		_recapture_fire_suppress = maxf(0.0, _recapture_fire_suppress - delta)
	if _ocean_mesh != null:
		_ocean_mesh.position.y = -1.35 + sin(_ocean_time * 1.15) * 0.14
	_update_tracers(delta)
	_update_vfx_puffs(delta)
	_update_bell_swings(delta)
	_update_broken_panes(delta)
	_update_avatar_muzzles(delta)
	_update_killfeed(delta)
	if _crosshair != null:
		_crosshair.tick_hitmarker(delta)
	if _local_fire_cd > 0.0:
		_local_fire_cd = maxf(0.0, _local_fire_cd - delta)
	_cutlass_combo_idle += delta
	if _reload_bar != null:
		var frac := 1.0 - (_local_fire_cd / maxf(_local_fire_cd_max, 0.01))
		_reload_bar.value = clampf(frac, 0.0, 1.0)
	_cam_kick = move_toward(_cam_kick, 0.0, delta * 5.8)
	_cam_roll_kick = move_toward(_cam_roll_kick, 0.0, delta * 6.5)
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 1.9)
		if _damage_vignette != null:
			_damage_vignette.color.a = _damage_flash * 0.42
	_camera.rotation.x = clampf(_pitch + _cam_kick, -PITCH_LIMIT, PITCH_LIMIT)
	_camera.rotation.z = _cam_roll_kick

	var bob_x := sin(_walk_bob) * 0.014
	var bob_y := absf(cos(_walk_bob)) * -0.016
	var base_rot := Vector3(0.03, 0.09, 0.0)
	var base_pos := Vector3(0.24 + bob_x, -0.23 + bob_y, -0.44)
	if _selected_weapon == WEAPON_CUTLASS:
		base_rot = Vector3(0.08, 0.16, -0.08)
		base_pos = Vector3(0.27 + bob_x, -0.26 + bob_y, -0.42)
	elif _selected_weapon == WEAPON_BLUNDERBUSS:
		base_rot = Vector3(0.03, 0.08, 0.0)
		base_pos = Vector3(0.26 + bob_x, -0.21 + bob_y, -0.38)
	if _eye_height_cur < EYE_HEIGHT - 0.15:
		base_pos += Vector3(-0.015, -0.018, 0.015)
		base_rot.z -= 0.05

	if _selected_weapon == WEAPON_CUTLASS and _cutlass_swing_t >= 0.0:
		_cutlass_swing_t -= delta
		if _cutlass_swing_t < 0.0:
			_fp_weapon_mount.rotation = base_rot
			_fp_weapon_mount.position = base_pos
		else:
			var u := clampf(1.0 - (_cutlass_swing_t / 0.42), 0.0, 1.0)
			_apply_fp_cutlass_pose(base_pos, base_rot, _cutlass_combo_step, u)
		_recoil_anim = 0.0
	elif _recoil_anim > 0.0:
		_recoil_anim = maxf(0.0, _recoil_anim - delta * 4.8)
		if _selected_weapon == WEAPON_BLUNDERBUSS:
			_fp_weapon_mount.rotation = base_rot + Vector3(_recoil_anim * 0.58, 0.0, _recoil_anim * 0.06)
			_fp_weapon_mount.position = base_pos + Vector3(0.0, _recoil_anim * 0.05, _recoil_anim * 0.15)
		else:
			_fp_weapon_mount.rotation = base_rot + Vector3(_recoil_anim * 0.45, 0.0, 0.0)
			_fp_weapon_mount.position = base_pos + Vector3(0.0, _recoil_anim * 0.035, _recoil_anim * 0.11)
	else:
		_fp_weapon_mount.rotation = base_rot
		_fp_weapon_mount.position = base_pos
	_fp_weapon_mount.visible = (not _menu_open) and (_my_alive or not _was_connected)

	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0:
			_muzzle_flash.visible = false
			if _muzzle_light != null:
				_muzzle_light.visible = false

	if _menu_open and _preview_pivot != null:
		_preview_pivot.rotation.y = PI - 0.15 + sin(_ocean_time * 0.85) * 0.52
		if _preview_avatar != null and is_instance_valid(_preview_avatar):
			_preview_slash_timer = maxf(0.0, _preview_slash_timer - delta)
			BlacktideModels.drive_avatar_animation(
				_preview_avatar,
				delta,
				Vector3.ZERO,
				false,
				false,
				0.0,
				_selected_weapon,
				0.0,
				_preview_slash_timer,
				true,
				_preview_slash_retrigger,
				_preview_slash_step
			)
			_preview_slash_retrigger = false

	var connected := _client.is_connected_to_server()
	if connected and not _was_connected:
		_was_connected = true
		_spawn_yaw_initialized = false
		_reset_local_movement_state()
		if not _pending_connect_addr.is_empty() and not _pending_connect_from_launch:
			_save_user_pref("network", "last_server", _pending_connect_addr)
		_pending_connect_from_launch = false
		_connect_btn.text = "Abandon Ship (Disconnect)"
		_resume_btn.visible = true
		_status_label.text = "Aboard as Pirate #%d" % _client.get_player_id()
		_sync_loadout()
		_apply_bots()
		_audio.set_menu_mode(false)
		_audio.play_kill()
		_set_menu_open(false)
	elif not connected and _was_connected:
		_was_connected = false
		_spawn_yaw_initialized = false
		_cancel_map_download(true)
		_clear_map_warning()
		_my_team = 0
		_reset_local_movement_state()
		_equip_weapon_visual(_selected_weapon)
		_connect_btn.text = "Board Ship (Connect)"
		_resume_btn.visible = false
		_status_label.text = _client.get_status_text()
		_clear_avatars()
		_audio.set_menu_mode(true)
		_set_menu_open(true)

	if not connected:
		_my_alive = false
		_stats_label.text = _client.get_status_text()
		_respawn_label.visible = false
		_update_viewmodel(delta)
		return

	if not _menu_open:
		_push_fps_input(delta)

	_sync_entities(delta)
	_update_viewmodel(delta)


func _push_fps_input(delta: float) -> void:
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

	var held_fire := (_recapture_fire_suppress <= 0.0) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var fire := _fire_queued or held_fire
	var jump := _jump_queued or Input.is_physical_key_pressed(KEY_SPACE)
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT)
	var hold_crouch := Input.is_physical_key_pressed(KEY_CTRL)
	_want_crouch = (_crouch_toggled or hold_crouch) and not jump
	if sprint and _want_crouch:
		sprint = false

	var horiz_speed := Vector2(_my_vel.x, _my_vel.z).length()
	var has_move_key := absf(forward) > 0.01 or absf(strafe) > 0.01
	var eff_crouch := _my_server_crouched or _want_crouch
	if _my_alive and _local_grounded and horiz_speed > 0.42 and has_move_key:
		var stride_len := 1.02 if eff_crouch else (2.22 if sprint else 2.05)
		var step_rate := minf(horiz_speed, 6.5) / stride_len
		_walk_bob += PI * step_rate * delta
		_local_step_phase += step_rate * delta
		if _local_step_phase >= 1.0:
			_local_step_phase = fmod(_local_step_phase, 1.0)
			_audio.play_footstep(sprint and not eff_crouch, eff_crouch)
	elif not _my_alive or (_local_grounded and horiz_speed <= 0.42):
		_local_step_phase = 0.58

	if _my_alive and fire and _local_fire_cd <= 0.0:
		_fire_local_fx()
		_local_fire_cd_max = float(WEAPON_COOLDOWNS[_selected_weapon])
		_local_fire_cd = _local_fire_cd_max
	_fire_queued = false
	_jump_queued = false

	if _client.has_method("set_fps_crouch"):
		_client.set_fps_crouch(_want_crouch)
	_client.set_fps_input(forward, strafe, _yaw, _pitch, fire, jump, sprint)


func _fire_local_fx() -> void:
	_last_local_shot_age = 0.0
	var eye_origin := _camera.global_position
	var dir := -_camera.global_transform.basis.z.normalized()
	_last_local_shot_origin = eye_origin
	_last_local_shot_dir = dir
	_last_local_shot_weapon = _selected_weapon
	var right := _camera.global_transform.basis.x.normalized()
	var up := _camera.global_transform.basis.y.normalized()
	var rung_bells := {}

	if _selected_weapon == WEAPON_CUTLASS:
		if _cutlass_combo_idle > CUTLASS_COMBO_RESET:
			_cutlass_combo_step = 0
		else:
			_cutlass_combo_step = (_cutlass_combo_step + 1) % 3
		_cutlass_combo_idle = 0.0
		_cutlass_swing_t = 0.42
		_recoil_anim = 0.0
		_audio.play_weapon_fire(WEAPON_CUTLASS, true, _cutlass_combo_step)
		if _cutlass_combo_step == 0:
			_cam_kick = -0.028
			_cam_roll_kick = 0.022
		elif _cutlass_combo_step == 1:
			_cam_kick = 0.026
			_cam_roll_kick = -0.024
		else:
			_cam_kick = 0.018
			_cam_roll_kick = 0.012
		_cast_melee_world_fx(eye_origin, dir, CUTLASS_RANGE, rung_bells)
		return

	_recoil_anim = 1.0
	_audio.play_weapon_fire(_selected_weapon, true)
	_cam_kick = 0.11 if _selected_weapon == WEAPON_BLUNDERBUSS else 0.055
	_muzzle_flash.visible = true
	_muzzle_flash.scale = Vector3.ONE * (1.65 if _selected_weapon == WEAPON_BLUNDERBUSS else 1.05)
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_light.light_energy = 11.0 if _selected_weapon == WEAPON_BLUNDERBUSS else 7.2
	_muzzle_timer = 0.075

	var start := eye_origin + dir * 0.68 + right * 0.18 - up * 0.14
	var puff_count := 5 if _selected_weapon == WEAPON_BLUNDERBUSS else 3
	for k in range(puff_count):
		var jitter := right * randf_range(-0.10, 0.10) + up * randf_range(-0.06, 0.10)
		_spawn_smoke_puff(
			start + dir * (0.18 + float(k) * 0.14) + jitter,
			dir * randf_range(0.8, 2.2) + Vector3(0.0, randf_range(0.7, 1.4), 0.0),
			0.11 if _selected_weapon == WEAPON_BLUNDERBUSS else 0.08,
			0.65
		)

	if _selected_weapon == WEAPON_BLUNDERBUSS:
		for pellet: Vector2 in BLUNDERBUSS_PELLETS:
			var p_dir := (dir + right * pellet.x + up * pellet.y).normalized()
			_cast_shot_ray(eye_origin, start, p_dir, BLUNDERBUSS_RANGE, 0.54, rung_bells)
	else:
		_cast_shot_ray(eye_origin, start, dir, FLINTLOCK_RANGE, 0.42, rung_bells)


func _fire_remote_fx(eid: int, avatar: Node3D, pos: Vector3, yaw: float, pitch: float, weapon: int, ent_crouched: bool, combo_step: int = 0) -> void:
	var cos_p := cos(pitch)
	var dir := Vector3(-sin(yaw) * cos_p, sin(pitch), -cos(yaw) * cos_p).normalized()
	var eye_h := CROUCH_EYE_HEIGHT if ent_crouched else EYE_HEIGHT
	var eye := pos + Vector3(0.0, eye_h, 0.0)
	var muzzle := pos + Vector3(0.0, eye_h - 0.14, 0.0) + dir * 0.55
	var right := dir.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(dir).normalized()
	var rung_bells := {}
	_audio.play_weapon_fire_3d(weapon, muzzle, combo_step)

	if weapon == WEAPON_CUTLASS:
		_cast_melee_world_fx(eye, dir, CUTLASS_RANGE, rung_bells)
		return

	_spawn_smoke_puff(muzzle + dir * 0.25, dir * 1.2 + Vector3(0.0, 0.9, 0.0), 0.11, 0.55)
	if weapon == WEAPON_BLUNDERBUSS:
		for pellet: Vector2 in BLUNDERBUSS_PELLETS:
			var p_dir := (dir + right * pellet.x + up * pellet.y).normalized()
			_cast_shot_ray(eye, muzzle, p_dir, BLUNDERBUSS_RANGE, 0.50, rung_bells)
	else:
		_cast_shot_ray(eye, muzzle, dir, FLINTLOCK_RANGE, 0.38, rung_bells)

	var flash: MeshInstance3D = avatar.get_node_or_null("MuzzleFlash")
	if flash != null:
		flash.position.y = 0.78 if ent_crouched else 1.24
		flash.visible = true
		_avatar_muzzle_timers[eid] = 0.075


func _spawn_smoke_puff(origin: Vector3, velocity: Vector3, start_radius: float, lifetime: float) -> void:
	var puff := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(start_radius * 2.6, start_radius * 2.6)
	var mat := _mat_smoke.duplicate() as StandardMaterial3D
	quad.material = mat
	puff.mesh = quad
	add_child(puff)
	puff.global_position = origin
	_vfx_puffs.append({
		"node": puff,
		"mat": mat,
		"base_alpha": 0.56,
		"vel": velocity,
		"ttl": lifetime,
		"max_ttl": lifetime,
		"grow": 3.8,
	})


static func _slerp_compat(q_a: Quaternion, q_b: Quaternion, t: float) -> Quaternion:
	var b := q_b if q_a.dot(q_b) >= 0.0 else -q_b
	return q_a.slerp(b, clampf(t, 0.0, 1.0)).normalized()


func _apply_fp_cutlass_pose(base_pos: Vector3, base_rot: Vector3, combo_step: int, u: float) -> void:
	# 4-phase boarding cutlass choreography in viewmodel space: chamber -> apex -> follow-through -> guard.
	var bob_ofs := base_pos - Vector3(0.27, -0.26, -0.42)
	var q_base := Quaternion.from_euler(base_rot)
	var q_chamber: Quaternion
	var q_apex: Quaternion
	var q_follow: Quaternion
	var p_chamber: Vector3
	var p_apex: Vector3
	var p_follow: Vector3
	var step := posmod(combo_step, 3)
	if step == 0:
		# Strike 1: Forehand Diagonal Cleave (high-right Tierce -> diagonal cut across crosshair -> low-left Quarte).
		q_chamber = Quaternion.from_euler(Vector3(0.30, -0.24, -0.45))
		q_apex = Quaternion.from_euler(Vector3(-0.10, 0.28, -0.72))
		q_follow = Quaternion.from_euler(Vector3(-0.38, 0.62, -0.95))
		p_chamber = Vector3(0.30, -0.05, -0.38) + bob_ofs
		p_apex = Vector3(0.10, -0.14, -0.46) + bob_ofs
		p_follow = Vector3(-0.24, -0.26, -0.42) + bob_ofs
	elif step == 1:
		# Strike 2: Rising Backhand Riposte (supinated wrist so keen cutting edge sweeps up-right in full blade profile).
		q_chamber = Quaternion.from_euler(Vector3(-0.08, 0.56, 1.72))
		q_apex = Quaternion.from_euler(Vector3(0.22, -0.48, 1.68))
		q_follow = Quaternion.from_euler(Vector3(0.38, -0.78, 1.58))
		p_chamber = Vector3(-0.24, -0.26, -0.44) + bob_ofs
		p_apex = Vector3(-0.06, -0.21, -0.52) + bob_ofs
		p_follow = Vector3(0.24, -0.10, -0.46) + bob_ofs
	else:
		# Strike 3: Boarding Lunge Point Thrust (coil back -> drive clipped point horizontally into crosshair).
		q_chamber = Quaternion.from_euler(Vector3(-0.34, 0.24, -0.28))
		q_apex = Quaternion.from_euler(Vector3(-0.42, 0.17, -0.48))
		q_follow = Quaternion.from_euler(Vector3(-0.18, 0.16, -0.22))
		p_chamber = Vector3(0.26, -0.24, -0.32) + bob_ofs
		p_apex = Vector3(0.11, -0.16, -0.60) + bob_ofs
		p_follow = Vector3(0.19, -0.21, -0.45) + bob_ofs

	var q_cur := q_base
	var p_cur := base_pos
	if u < 0.13:
		var k := smoothstep(0.0, 1.0, u / 0.13)
		q_cur = _slerp_compat(q_base, q_chamber, k)
		p_cur = base_pos.lerp(p_chamber, k)
	elif u < 0.27:
		var k := smoothstep(0.0, 1.0, (u - 0.13) / 0.14)
		q_cur = _slerp_compat(q_chamber, q_apex, k)
		p_cur = p_chamber.lerp(p_apex, k)
	elif u < 0.56:
		var k := 1.0 - pow(1.0 - (u - 0.27) / 0.29, 2.0)
		q_cur = _slerp_compat(q_apex, q_follow, k)
		p_cur = p_apex.lerp(p_follow, k)
	else:
		var k := smoothstep(0.0, 1.0, (u - 0.56) / 0.44)
		q_cur = _slerp_compat(q_follow, q_base, k)
		p_cur = p_follow.lerp(base_pos, k)

	_fp_weapon_mount.basis = Basis(q_cur)
	_fp_weapon_mount.position = p_cur


func _spawn_impact_sparks(origin: Vector3, count: int) -> void:
	for _i in range(count):
		var spark := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.035, 0.035, 0.10)
		box.material = _mat_spark
		spark.mesh = box
		add_child(spark)
		spark.global_position = origin
		var vel := Vector3(randf_range(-3.2, 3.2), randf_range(0.8, 3.6), randf_range(-3.2, 3.2))
		_vfx_puffs.append({
			"node": spark,
			"vel": vel,
			"ttl": 0.24,
			"max_ttl": 0.24,
			"grow": -0.6,
		})


func _spawn_wood_splinters(origin: Vector3, count: int) -> void:
	for _i in range(count):
		var chip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.018, 0.012, 0.085)
		box.material = _mat_splinter
		chip.mesh = box
		add_child(chip)
		chip.global_position = origin
		chip.rotation = Vector3(randf_range(-1.5, 1.5), randf_range(-3.14, 3.14), randf_range(-1.5, 1.5))
		var vel := Vector3(randf_range(-2.2, 2.2), randf_range(0.5, 2.6), randf_range(-2.2, 2.2))
		_vfx_puffs.append({
			"node": chip,
			"vel": vel,
			"ttl": 0.28,
			"max_ttl": 0.28,
			"grow": -0.35,
		})


func _cast_melee_world_fx(origin: Vector3, dir: Vector3, max_len: float, rung_bells: Dictionary) -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var end_pt := origin + dir * max_len
	var solid_q := PhysicsRayQueryParameters3D.create(
		origin,
		end_pt,
		BlacktideMap.SOLID_LAYER | BlacktideMap.BELL_LAYER
	)
	var hit := space.intersect_ray(solid_q)
	if not hit.is_empty():
		end_pt = hit["position"]
		var hit_bell := false
		var col_obj: Object = hit.get("collider")
		if col_obj is CollisionObject3D:
			var col := col_obj as CollisionObject3D
			if (col.collision_layer & BlacktideMap.BELL_LAYER) != 0:
				hit_bell = true
				var iid := col.get_instance_id()
				if not rung_bells.has(iid):
					rung_bells[iid] = true
					_ring_ship_bell(col, end_pt, dir, 0.44)
		var contact_pt := end_pt - dir * 0.05
		if hit_bell:
			_spawn_impact_sparks(contact_pt, 5)
		else:
			_spawn_impact_sparks(contact_pt, 2)
			_spawn_wood_splinters(contact_pt, 3)
	_shatter_glass_along_segment(space, origin, end_pt, dir)


func _cast_shot_ray(
	ray_origin: Vector3,
	tracer_start: Vector3,
	dir: Vector3,
	max_len: float,
	bell_amp: float,
	rung_bells: Dictionary
) -> void:
	var end_pt := ray_origin + dir * max_len
	var did_hit := false
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(
			ray_origin,
			end_pt,
			BlacktideMap.SOLID_LAYER | BlacktideMap.BELL_LAYER
		)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			end_pt = hit["position"]
			did_hit = true
			var col_obj: Object = hit.get("collider")
			if col_obj is CollisionObject3D:
				var col := col_obj as CollisionObject3D
				if (col.collision_layer & BlacktideMap.BELL_LAYER) != 0:
					var iid := col.get_instance_id()
					if not rung_bells.has(iid):
						rung_bells[iid] = true
						_ring_ship_bell(col, end_pt, dir, bell_amp)
		_shatter_glass_along_segment(space, ray_origin, end_pt, dir)

	var seg := end_pt - tracer_start
	var length := seg.length()
	if length >= 0.08:
		var seg_dir := seg / length
		_spawn_smoke_puff(tracer_start + seg_dir * 0.18, seg_dir * 0.9 + Vector3(0.0, 0.45, 0.0), 0.06, 0.30)
		var seg_len := minf(0.85, length * 0.45)
		var beam := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.022, 0.022, seg_len)
		box.material = _mat_ball_streak
		beam.mesh = box
		add_child(beam)
		beam.global_position = tracer_start + seg_dir * (seg_len * 0.5)
		var up_ref := Vector3.UP if absf(seg_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		beam.look_at(end_pt, up_ref)
		_tracers.append({
			"node": beam,
			"dir": seg_dir,
			"speed": 145.0,
			"traveled": seg_len,
			"total_dist": length,
			"ttl": 0.22,
		})
	if did_hit:
		_spawn_impact_sparks(end_pt - dir * 0.06, 3)


func _shatter_glass_along_segment(
	space: PhysicsDirectSpaceState3D,
	from_pt: Vector3,
	to_pt: Vector3,
	shot_dir: Vector3
) -> void:
	var excluded: Array[RID] = []
	for _step in range(4):
		var gq := PhysicsRayQueryParameters3D.create(from_pt, to_pt, BlacktideMap.GLASS_LAYER)
		gq.exclude = excluded
		var ghit := space.intersect_ray(gq)
		if ghit.is_empty():
			break
		var pane_obj: Object = ghit.get("collider")
		if not (pane_obj is StaticBody3D):
			break
		var pane := pane_obj as StaticBody3D
		excluded.append(pane.get_rid())
		if not pane.visible or (pane.collision_layer & BlacktideMap.GLASS_LAYER) == 0:
			continue
		pane.visible = false
		pane.collision_layer = 0
		PhysicsServer3D.body_set_collision_layer(pane.get_rid(), 0)
		_broken_panes.append({"pane": pane, "ttl": GLASS_RESPAWN_SECONDS})
		var hit_pos: Vector3 = ghit["position"]
		_audio.play_glass_shatter_3d(hit_pos)
		_spawn_glass_shards(hit_pos, shot_dir)


func _spawn_glass_shards(origin: Vector3, shot_dir: Vector3) -> void:
	for _i in range(9):
		var shard := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.05, 0.12), randf_range(0.05, 0.12), 0.014)
		box.material = _mat_glass_shard
		shard.mesh = box
		add_child(shard)
		shard.global_position = origin + Vector3(randf_range(-0.14, 0.14), randf_range(-0.14, 0.14), randf_range(-0.14, 0.14))
		shard.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
		var vel := shot_dir * randf_range(1.6, 4.2) + Vector3(randf_range(-2.0, 2.0), randf_range(-1.4, 2.2), randf_range(-2.0, 2.0))
		_vfx_puffs.append({
			"node": shard,
			"vel": vel,
			"ttl": 0.46,
			"max_ttl": 0.46,
			"grow": -0.75,
		})


func _ring_ship_bell(bell_body: CollisionObject3D, hit_pos: Vector3, shot_dir: Vector3, amp: float) -> void:
	_audio.play_bell_3d(hit_pos)
	_spawn_impact_sparks(hit_pos - shot_dir * 0.05, 7)
	if not bell_body.has_meta("bell_pivot"):
		return
	var pivot_var: Variant = bell_body.get_meta("bell_pivot")
	if not (pivot_var is Node3D):
		return
	var pivot := pivot_var as Node3D
	if not is_instance_valid(pivot):
		return
	var fwd_dot := shot_dir.dot(pivot.global_transform.basis.z)
	var swing_dir := -1.0 if fwd_dot >= 0.0 else 1.0
	var clapper: Node3D = null
	if bell_body.has_meta("bell_clapper"):
		var clapper_var: Variant = bell_body.get_meta("bell_clapper")
		if clapper_var is Node3D and is_instance_valid(clapper_var):
			clapper = clapper_var as Node3D
	for entry: Dictionary in _bell_swings:
		if entry["pivot"] == pivot:
			entry["time"] = 0.0
			entry["amp"] = minf(0.68, float(entry["amp"]) * 0.45 + amp)
			entry["dir"] = swing_dir
			entry["clapper"] = clapper
			return
	_bell_swings.append({
		"pivot": pivot,
		"clapper": clapper,
		"time": 0.0,
		"amp": amp,
		"dir": swing_dir,
	})


func _update_bell_swings(delta: float) -> void:
	var i := _bell_swings.size() - 1
	while i >= 0:
		var entry: Dictionary = _bell_swings[i]
		var pivot: Node3D = entry["pivot"]
		if not is_instance_valid(pivot):
			_bell_swings.remove_at(i)
			i -= 1
			continue
		var t := float(entry["time"]) + delta
		entry["time"] = t
		var clapper: Node3D = entry.get("clapper") as Node3D
		var has_clapper := clapper != null and is_instance_valid(clapper)
		if t >= 3.2:
			pivot.rotation.x = 0.0
			if has_clapper:
				clapper.rotation.x = 0.0
			_bell_swings.remove_at(i)
		else:
			var amp := float(entry["amp"])
			var dir_s := float(entry["dir"])
			pivot.rotation.x = sin(t * 9.2) * amp * exp(-t * 1.45) * dir_s
			if has_clapper:
				clapper.rotation.x = sin(t * 13.8 - 0.55) * minf(amp * 0.62, 0.36) * exp(-t * 1.30) * dir_s
		i -= 1


func _update_broken_panes(delta: float) -> void:
	var i := _broken_panes.size() - 1
	while i >= 0:
		var entry: Dictionary = _broken_panes[i]
		var rem := float(entry["ttl"]) - delta
		entry["ttl"] = rem
		var pane: StaticBody3D = entry["pane"]
		if not is_instance_valid(pane):
			_broken_panes.remove_at(i)
		elif rem <= 0.0:
			pane.visible = true
			pane.collision_layer = BlacktideMap.GLASS_LAYER
			PhysicsServer3D.body_set_collision_layer(pane.get_rid(), BlacktideMap.GLASS_LAYER)
			_broken_panes.remove_at(i)
		i -= 1


func _update_tracers(delta: float) -> void:
	var i := _tracers.size() - 1
	while i >= 0:
		var entry: Dictionary = _tracers[i]
		var node: Node3D = entry["node"] as Node3D
		var ttl: float = float(entry["ttl"]) - delta
		entry["ttl"] = ttl
		var step: float = float(entry["speed"]) * delta
		var traveled: float = float(entry["traveled"]) + step
		entry["traveled"] = traveled
		var total_dist: float = float(entry["total_dist"])
		if ttl <= 0.0 or traveled >= total_dist or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_tracers.remove_at(i)
		else:
			var dir: Vector3 = entry["dir"]
			node.global_position += dir * step
		i -= 1


func _update_vfx_puffs(delta: float) -> void:
	var i := _vfx_puffs.size() - 1
	while i >= 0:
		var item: Dictionary = _vfx_puffs[i]
		item["ttl"] = float(item["ttl"]) - delta
		var node: Node3D = item["node"]
		if float(item["ttl"]) <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_vfx_puffs.remove_at(i)
		else:
			var vel: Vector3 = item["vel"]
			node.global_position += vel * delta
			item["vel"] = vel * (1.0 - minf(delta * 2.4, 0.5))
			var progress := 1.0 - (float(item["ttl"]) / maxf(float(item["max_ttl"]), 0.01))
			var scale_f := maxf(0.15, 1.0 + progress * float(item["grow"]))
			node.scale = Vector3.ONE * scale_f
			if item.has("mat"):
				var mat: StandardMaterial3D = item["mat"]
				mat.albedo_color.a = float(item.get("base_alpha", 0.55)) * (1.0 - progress) * (1.0 - progress)
		i -= 1


func _update_avatar_muzzles(delta: float) -> void:
	for eid in _avatar_muzzle_timers.keys():
		var rem: float = float(_avatar_muzzle_timers[eid]) - delta
		if rem <= 0.0:
			var avatar: Node3D = _avatars.get(eid)
			if avatar != null and is_instance_valid(avatar):
				var flash: MeshInstance3D = avatar.get_node_or_null("MuzzleFlash")
				if flash != null:
					flash.visible = false
			_avatar_muzzle_timers.erase(eid)
		else:
			_avatar_muzzle_timers[eid] = rem


func _sync_entities(delta: float) -> void:
	var entities: Array = _client.get_entities()
	var my_id: int = _client.get_player_id()
	var seen := {}
	var my_hp := 0
	var my_armor := 0
	var my_team := 0
	var my_alive := false
	var my_pos := Vector3(0.0, 3.6, 12.0)
	var prev_my_team := _my_team
	for ent in entities:
		if int(ent["owner"]) == my_id:
			_my_team = int(ent["team"])
	if _my_team != prev_my_team:
		_equip_weapon_visual(_selected_weapon)
	var ally_aimed := false
	var aim_origin := _camera.global_position
	var aim_dir := -_camera.global_transform.basis.z.normalized()

	for ent in entities:
		var eid: int = int(ent["id"])
		var owner: int = int(ent["owner"])
		var pos := Vector3(float(ent["x"]), float(ent["y"]), float(ent["z"]))
		var alive: bool = bool(ent["alive"])
		var hp: int = int(ent["hp"])
		var team: int = int(ent["team"])
		var weapon: int = clampi(int(ent.get("weapon", 0)), 0, 2)
		var character: int = clampi(int(ent.get("character", 0)), 0, BlacktideModels.CHARACTERS.size() - 1)

		if owner == my_id:
			var was_alive := _my_alive
			var my_crouched: bool = bool(ent.get("crouched", false))
			_my_server_crouched = my_crouched
			if alive and hp < _my_prev_hp and _my_prev_hp > 0:
				_damage_flash = 1.0
				_cam_kick = maxf(_cam_kick, 0.045)
			_my_prev_hp = hp if alive else 0
			my_hp = hp
			my_armor = int(float(ent["shield"]))
			my_team = team
			my_alive = alive
			my_pos = pos
			var just_spawned := (alive and not _spawn_yaw_initialized) or (alive and not was_alive)
			if just_spawned:
				_spawn_yaw_initialized = true
				if pos.x * pos.x + pos.z * pos.z > 0.01:
					_yaw = atan2(pos.x, pos.z)
				_pitch = 0.0
				_camera_rig.rotation.y = _yaw
				_camera.rotation.x = _pitch
				_eye_height_cur = CROUCH_EYE_HEIGHT if my_crouched else EYE_HEIGHT

			_my_snap_age += delta
			var my_teleported := (not _my_spawn_pos_initialized) or just_spawned or pos.distance_to(_my_prev_snap_pos) > 6.0
			if my_teleported:
				_my_vel = Vector3.ZERO
				_my_prev_snap_pos = pos
				_my_snap_age = 0.0
				_my_spawn_pos_initialized = true
			elif pos.distance_squared_to(_my_prev_snap_pos) > 0.000001:
				var inst_my_vel := (pos - _my_prev_snap_pos) / maxf(_my_snap_age, delta)
				if inst_my_vel.length() > 8.5:
					inst_my_vel = inst_my_vel.normalized() * 8.5
				_my_vel = _my_vel.lerp(inst_my_vel, 0.62)
				_my_prev_snap_pos = pos
				_my_snap_age = 0.0
			elif _my_snap_age > 0.14:
				_my_vel = _my_vel.move_toward(Vector3.ZERO, delta * 28.0)

			var floor_hit := {}
			var space_state := get_world_3d().direct_space_state
			if alive and space_state != null:
				var floor_q := PhysicsRayQueryParameters3D.create(
					pos + Vector3(0.0, 0.35, 0.0),
					pos - Vector3(0.0, 0.48, 0.0),
					BlacktideMap.SOLID_LAYER
				)
				floor_hit = space_state.intersect_ray(floor_q)
			_local_grounded = alive and (not floor_hit.is_empty()) and absf(_my_vel.y) < 1.85
			if alive:
				if not _local_grounded:
					_local_air_time += delta
				else:
					if _local_air_time > 0.15 and not my_teleported:
						_audio.play_land()
						_local_step_phase = 0.18
					_local_air_time = 0.0
				var eff_crouch := _my_server_crouched or (_want_crouch and _local_grounded)
				if not just_spawned:
					_eye_height_cur = lerpf(
						_eye_height_cur,
						CROUCH_EYE_HEIGHT if eff_crouch else EYE_HEIGHT,
						1.0 - exp(-delta * 14.0)
					)
				_camera_rig.position = Vector3(pos.x, pos.y + _eye_height_cur, pos.z)
			else:
				_local_air_time = 0.0
				_crouch_toggled = false
				_want_crouch = false
				_cutlass_swing_t = -1.0
				_cam_roll_kick = 0.0
				if _is_in_sea_kill_zone(pos) or pos.y < -3.2:
					_camera_rig.position = Vector3(pos.x, maxf(pos.y, -0.8) + 1.9, pos.z)
				else:
					var desired_y := pos.y + 1.25
					if space_state != null:
						var up_q := PhysicsRayQueryParameters3D.create(
							pos + Vector3(0.0, 0.45, 0.0),
							pos + Vector3(0.0, 2.6, 0.0),
							BlacktideMap.SOLID_LAYER
						)
						var up_hit := space_state.intersect_ray(up_q)
						if not up_hit.is_empty():
							var hit_pt: Vector3 = up_hit["position"]
							desired_y = minf(desired_y, hit_pt.y - 0.35)
					_camera_rig.position = Vector3(pos.x, maxf(desired_y, pos.y + 0.55), pos.z)
			continue

		seen[eid] = true
		var ent_crouched: bool = bool(ent.get("crouched", false))
		var avatar: Node3D = _avatars.get(eid)
		var meta: Dictionary = _avatar_meta.get(eid, {})
		var created_now := false
		if avatar == null or int(meta.get("team", -1)) != team or int(meta.get("character", -1)) != character or int(meta.get("weapon", -1)) != weapon:
			if avatar != null and is_instance_valid(avatar):
				avatar.queue_free()
			avatar = _create_avatar(character, team, weapon)
			_avatars_root.add_child(avatar)
			_avatars[eid] = avatar
			_avatar_meta[eid] = {"team": team, "character": character, "weapon": weapon}
			created_now = true

		_update_name_tag(avatar, team)
		if alive and _my_team != 0 and team == _my_team and not ally_aimed:
			ally_aimed = _is_ally_aimed(aim_origin, aim_dir, pos + Vector3(0.0, 0.90 if ent_crouched else 1.30, 0.0))

		var yaw := float(ent["yaw"])
		var pitch := float(ent["pitch"])
		var shot_seq := int(ent.get("shot_seq", 0))
		var prev_seq := int(_entity_shot_seq.get(eid, -1))
		_entity_shot_seq[eid] = shot_seq

		var prev_hp := int(_entity_prev_hp.get(eid, hp))
		_entity_prev_hp[eid] = hp
		var is_enemy_target := (_my_team == 0 or team != _my_team)
		var local_hit := (
			hp < prev_hp
			and is_enemy_target
			and _last_local_shot_age <= 0.30
			and _local_shot_could_hit(pos, ent_crouched)
			and not _is_in_sea_kill_zone(pos)
		)
		if local_hit:
			var killed := (hp <= 0 or not alive)
			_spawn_impact_sparks(pos + Vector3(0.0, 0.85 if ent_crouched else 1.28, 0.0), 8 if killed else 5)
			if _crosshair != null:
				_crosshair.trigger_hitmarker(killed)
			if killed:
				_audio.play_kill()
				var victim_role := str(BlacktideModels.CHARACTERS[character]["role"])
				_push_killfeed("You  [%s]  %s" % [WEAPON_NAMES[_last_local_shot_weapon], victim_role])
			else:
				_audio.play_hit(prev_hp - hp >= 50)

		var prev_alive: bool = bool(_entity_prev_alive.get(eid, alive))
		_entity_prev_alive[eid] = alive
		if prev_alive and not alive:
			if team == 1:
				_team2_score += 1
			elif team == 2:
				_team1_score += 1
			if not local_hit:
				var victim_role := str(BlacktideModels.CHARACTERS[character]["role"])
				if _is_in_sea_kill_zone(pos):
					_push_killfeed("%s  lost at sea" % victim_role)
				else:
					_push_killfeed("%s  eliminated" % victim_role)
		var snap_pos: Vector3 = _entity_prev_pos.get(eid, pos)
		var snap_age: float = float(_entity_snap_age.get(eid, 0.0)) + delta
		var vel: Vector3 = _entity_vel.get(eid, Vector3.ZERO)
		var teleported := created_now or (not prev_alive and alive) or pos.distance_to(snap_pos) > 6.0
		if teleported:
			vel = Vector3.ZERO
			snap_pos = pos
			snap_age = 0.0
			avatar.position = pos
			avatar.rotation.y = yaw
		elif pos.distance_squared_to(snap_pos) > 0.000001:
			var inst_vel := (pos - snap_pos) / maxf(snap_age, delta)
			if inst_vel.length() > 8.5:
				inst_vel = inst_vel.normalized() * 8.5
			vel = vel.lerp(inst_vel, 0.62)
			snap_pos = pos
			snap_age = 0.0
		elif snap_age > 0.14:
			vel = vel.move_toward(Vector3.ZERO, delta * 28.0)

		_entity_prev_pos[eid] = snap_pos
		_entity_snap_age[eid] = snap_age
		_entity_vel[eid] = vel

		var horiz_speed := Vector2(vel.x, vel.z).length()

		var fire_t := maxf(0.0, float(_avatar_fire_timers.get(eid, 0.0)) - delta)
		var slash_t := maxf(0.0, float(_avatar_slash_timers.get(eid, 0.0)) - delta)
		var slash_idle := float(_avatar_slash_idle.get(eid, 99.0)) + delta
		var slash_step := int(_avatar_slash_step.get(eid, 0))
		var shot_retrigger := false
		if alive and prev_seq != -1 and shot_seq != prev_seq:
			shot_retrigger = true
			if weapon == WEAPON_CUTLASS:
				slash_step = 0 if slash_idle > CUTLASS_COMBO_RESET else ((slash_step + 1) % 3)
				slash_idle = 0.0
				slash_t = 0.44
			else:
				fire_t = 0.32
			_fire_remote_fx(eid, avatar, pos, yaw, pitch, weapon, ent_crouched, slash_step)
		_avatar_fire_timers[eid] = fire_t
		_avatar_slash_timers[eid] = slash_t
		_avatar_slash_idle[eid] = slash_idle
		_avatar_slash_step[eid] = slash_step

		var bar: MeshInstance3D = avatar.get_node_or_null("HpBar")
		var tag: Label3D = avatar.get_node_or_null("NameTag") as Label3D
		var cam_dist := _camera.global_position.distance_to(pos + Vector3(0.0, 1.4, 0.0))
		var show_tag := alive and cam_dist > 1.15 and cam_dist < 28.0
		if tag != null:
			tag.visible = show_tag
		if alive:
			var blend_t := 1.0 - exp(-delta * 20.0)
			if not teleported:
				avatar.position = avatar.position.lerp(pos, blend_t)
				avatar.rotation.y = lerp_angle(avatar.rotation.y, yaw, blend_t)
			var r_floor_hit := {}
			var r_space := get_world_3d().direct_space_state
			if r_space != null:
				var r_floor_q := PhysicsRayQueryParameters3D.create(
					avatar.position + Vector3(0.0, 0.35, 0.0),
					avatar.position - Vector3(0.0, 0.48, 0.0),
					BlacktideMap.SOLID_LAYER
				)
				r_floor_hit = r_space.intersect_ray(r_floor_q)
			var ent_grounded := (not r_floor_hit.is_empty()) and absf(vel.y) <= 1.85
			var airborne := not ent_grounded
			if airborne:
				_entity_air_time[eid] = float(_entity_air_time.get(eid, 0.0)) + delta
			else:
				if float(_entity_air_time.get(eid, 0.0)) > 0.16 and not teleported and cam_dist < 24.0:
					_audio.play_land_3d(avatar.position, _camera.global_position)
				_entity_air_time[eid] = 0.0

			var horiz_cam := Vector2(avatar.position.x - _camera.global_position.x, avatar.position.z - _camera.global_position.z).length()
			var vert_overlap := (_camera.global_position.y >= avatar.position.y - 0.25 and _camera.global_position.y <= avatar.position.y + 2.15)
			avatar.visible = not (horiz_cam < 0.58 and vert_overlap)
			if bar != null:
				bar.visible = show_tag and avatar.visible
				bar.scale.x = clampf(float(hp) / 100.0, 0.05, 1.0)
				bar.position.y = lerpf(bar.position.y, 1.56 if ent_crouched else 2.14, blend_t)
			if tag != null:
				tag.visible = show_tag and avatar.visible
				tag.position.y = lerpf(tag.position.y, 1.78 if ent_crouched else 2.36, blend_t)
			var local_vel := avatar.global_transform.basis.inverse() * vel
			var cur_phase := BlacktideModels.drive_avatar_animation(
				avatar, delta, local_vel, airborne, ent_crouched, pitch, weapon, fire_t, slash_t, true, shot_retrigger, slash_step
			)
			var prev_phase := float(_entity_step_phase.get(eid, -1.0))
			_entity_step_phase[eid] = cur_phase
			if cur_phase >= 0.0 and prev_phase >= 0.0 and not teleported and cam_dist < 24.0 and horiz_speed > 0.35:
				var crossed_half := prev_phase < 0.5 and cur_phase >= 0.5 and (cur_phase - prev_phase) < 0.45
				var crossed_wrap := cur_phase < prev_phase and (1.0 - prev_phase + cur_phase) < 0.45
				if crossed_half or crossed_wrap:
					_audio.play_footstep_3d(
						avatar.position,
						_camera.global_position,
						horiz_speed > 4.9 and not ent_crouched,
						ent_crouched
					)
		else:
			var corpse_pos := pos
			var down_space := get_world_3d().direct_space_state
			if down_space != null:
				var down_q := PhysicsRayQueryParameters3D.create(
					pos + Vector3(0.0, 0.55, 0.0),
					pos - Vector3(0.0, 5.5, 0.0),
					BlacktideMap.SOLID_LAYER
				)
				var down_hit := down_space.intersect_ray(down_q)
				if not down_hit.is_empty():
					var floor_pt: Vector3 = down_hit["position"]
					corpse_pos = Vector3(pos.x, floor_pt.y, pos.z)
			avatar.position = corpse_pos
			var corpse_cam_dist := _camera.global_position.distance_to(avatar.position + Vector3(0.0, 0.35, 0.0))
			avatar.visible = pos.y > -4.2 and corpse_cam_dist >= 0.35
			if bar != null:
				bar.visible = false
			var flash: MeshInstance3D = avatar.get_node_or_null("MuzzleFlash")
			if flash != null:
				flash.visible = false
			_entity_step_phase[eid] = -1.0
			_entity_air_time[eid] = 0.0
			BlacktideModels.drive_avatar_animation(avatar, delta, Vector3.ZERO, false, false, 0.0, weapon, 0.0, 0.0, false, false)

	for eid in _avatars.keys():
		if not seen.has(eid):
			var node: Node = _avatars[eid]
			if is_instance_valid(node):
				node.queue_free()
			_avatars.erase(eid)
			_avatar_meta.erase(eid)
			_entity_shot_seq.erase(eid)
			_entity_prev_hp.erase(eid)
			_entity_prev_pos.erase(eid)
			_entity_snap_age.erase(eid)
			_entity_vel.erase(eid)
			_entity_prev_alive.erase(eid)
			_entity_air_time.erase(eid)
			_entity_step_phase.erase(eid)
			_avatar_muzzle_timers.erase(eid)
			_avatar_fire_timers.erase(eid)
			_avatar_slash_timers.erase(eid)
			_avatar_slash_step.erase(eid)
			_avatar_slash_idle.erase(eid)

	var prev_alive_state := _my_alive
	if _my_alive and not my_alive:
		_death_in_water = _is_in_sea_kill_zone(my_pos)
		if my_team == 1:
			_team2_score += 1
		elif my_team == 2:
			_team1_score += 1
	_my_alive = my_alive
	if _my_alive != prev_alive_state:
		_refresh_hud_visibility()
	if _team_score_label != null:
		_team_score_label.text = "BLUE CREW  %d — %d  RED CREW" % [_team1_score, _team2_score]
		_team_score_label.visible = _was_connected and not _menu_open
	_respawn_label.text = (
		"LOST AT SEA — RESPAWNING..." if _death_in_water else "KILLED IN ACTION — RESPAWNING..."
	)
	_respawn_label.visible = (not _menu_open) and _was_connected and (not my_alive)
	var show_ally := ally_aimed and my_alive and not _menu_open
	_ally_label.visible = show_ally
	_crosshair.set_ally_aim(show_ally)
	var stats: Dictionary = _client.get_net_stats()
	var team_label := "BLUE CREW" if my_team == 1 else ("RED CREW" if my_team == 2 else "FREEBOOTER")
	var deck_label := _deck_room_label(my_pos)
	if _hp_label != null:
		_hp_label.text = "HP %d / 100  ·  COAT %d" % [my_hp, my_armor]
	if _hp_bar != null:
		_hp_bar.value = clampf(float(my_hp), 0.0, 100.0)
	var crouch_tag := "  [CROUCH]" if (my_alive and (_my_server_crouched or (_want_crouch and _local_grounded))) else ""
	_stats_label.text = (
		"%s  ·  %s%s  |  Crew %d  Tick %d  RTT %dms"
		% [
			team_label,
			deck_label,
			crouch_tag,
			entities.size(),
			int(stats.get("snapshot_tick", 0)),
			int(stats.get("rtt_ms", 0)),
		]
	)


func _is_in_sea_kill_zone(p: Vector3) -> bool:
	return p.y < -4.45 or (p.y < -1.15 and (absf(p.x) > 8.15 or absf(p.z) > 18.65))


func _local_shot_could_hit(target_feet_pos: Vector3, crouched: bool = false) -> bool:
	if _last_local_shot_weapon == WEAPON_CUTLASS:
		var chest := target_feet_pos + Vector3(0.0, 0.72 if crouched else 1.0, 0.0)
		var to_target := chest - _last_local_shot_origin
		var dist := to_target.length()
		if dist > 3.0:
			return false
		return dist < 0.001 or _last_local_shot_dir.dot(to_target / dist) >= 0.35
	var center := target_feet_pos + Vector3(0.0, 0.68 if crouched else 0.95, 0.0)
	var t := (center - _last_local_shot_origin).dot(_last_local_shot_dir)
	if t <= 0.0:
		return false
	var closest := _last_local_shot_origin + _last_local_shot_dir * t
	var max_perp := 1.65 if _last_local_shot_weapon == WEAPON_BLUNDERBUSS else 0.85
	return closest.distance_to(center) <= max_perp


func _deck_room_label(pos: Vector3) -> String:
	if _is_in_sea_kill_zone(pos) or absf(pos.x) > 7.9 or absf(pos.z) > 18.4:
		return "Overboard · Open Sea"
	if pos.y >= 5.5:
		return "Forecastle" if pos.z < 0.0 else "Quarterdeck · Helm"
	if pos.y >= 2.8:
		if pos.z < -13.3 and pos.x > -3.7:
			return "Kambuz (Galley)"
		if pos.z > 13.3 and pos.x < 3.7:
			return "Captain's Cabin"
		return "Main Weather Deck"
	if pos.y >= -1.4:
		if pos.z < -13.5 and pos.x > 0.7:
			return "Armory & Surgeon"
		if pos.z > 13.5 and pos.x < -0.7:
			return "Crew Mess (Kubryk)"
		return "Gun Deck"
	if pos.z < -12.5 and pos.x < -1.7:
		return "Ship's Brig (Karcer)"
	if pos.z > 12.5 and pos.x > 1.7:
		return "Powder Magazine"
	return "Orlop Cargo Hold"


func _create_avatar(character: int, team: int, weapon: int) -> Node3D:
	var root := BlacktideModels.build_pirate_avatar(character, team, false)
	var weapon_mount := BlacktideModels.get_weapon_mount(root)
	if weapon_mount != null:
		BlacktideModels.attach_weapon_mesh(weapon_mount, weapon, false, character, team)

	var flash := MeshInstance3D.new()
	flash.name = "MuzzleFlash"
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.11
	flash_mesh.height = 0.22
	flash_mesh.material = _mat_tracer
	flash.mesh = flash_mesh
	flash.position = Vector3(0.32, 1.24, -0.82)
	flash.visible = false
	root.add_child(flash)

	var hp_bar := MeshInstance3D.new()
	hp_bar.name = "HpBar"
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.58, 0.046, 0.012)
	bar_mesh.material = _mat_hp_team1 if team == 1 else (_mat_hp_team2 if team == 2 else _mat_hp_ffa)
	hp_bar.mesh = bar_mesh
	hp_bar.position = Vector3(0.0, 2.14, 0.0)
	root.add_child(hp_bar)

	var tag := Label3D.new()
	tag.name = "NameTag"
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.00075
	tag.font_size = 28
	tag.outline_size = 6
	tag.position = Vector3(0.0, 2.36, 0.0)
	root.add_child(tag)

	return root


func _update_name_tag(avatar: Node3D, team: int) -> void:
	var tag := avatar.get_node_or_null("NameTag") as Label3D
	if tag == null:
		return
	var crew := "BLUE CREW" if team == 1 else ("RED CREW" if team == 2 else "FREEBOOTER")
	if _my_team != 0 and team == _my_team:
		tag.text = "⚓ ALLY · %s" % crew
		tag.modulate = Color(0.55, 1.0, 0.74)
	else:
		tag.text = "⚔ ENEMY · %s" % crew
		tag.modulate = Color(1.0, 0.52, 0.44)


func _is_ally_aimed(origin: Vector3, dir: Vector3, chest: Vector3) -> bool:
	var along := (chest - origin).dot(dir)
	if along <= 0.0 or along > ALLY_AIM_RANGE:
		return false
	if (chest - (origin + dir * along)).length() > ALLY_AIM_RADIUS:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * along, BlacktideMap.SOLID_LAYER)
	return _camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _clear_avatars() -> void:
	for node in _avatars.values():
		if is_instance_valid(node):
			node.queue_free()
	_avatars.clear()
	_avatar_meta.clear()
	_entity_shot_seq.clear()
	_entity_prev_hp.clear()
	_entity_prev_pos.clear()
	_entity_snap_age.clear()
	_entity_vel.clear()
	_entity_prev_alive.clear()
	_entity_air_time.clear()
	_entity_step_phase.clear()
	_avatar_muzzle_timers.clear()
	_avatar_fire_timers.clear()
	_avatar_slash_timers.clear()
	_avatar_slash_step.clear()
	_avatar_slash_idle.clear()
	_team1_score = 0
	_team2_score = 0
	if _team_score_label != null:
		_team_score_label.text = "BLUE CREW  0 — 0  RED CREW"
		_team_score_label.visible = false


func _get_prefs_path() -> String:
	var override_path := OS.get_environment("POPGUN_PREFS_PATH").strip_edges()
	return override_path if not override_path.is_empty() else PREFS_PATH


func _should_persist_prefs() -> bool:
	if not OS.get_environment("POPGUN_PREFS_PATH").strip_edges().is_empty():
		return true
	return DisplayServer.get_name() != "headless"


func _load_user_prefs() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_get_prefs_path()) != OK:
		return
	var saved_addr := _sanitize_server_addr(str(cfg.get_value("network", "last_server", "")))
	if not saved_addr.is_empty():
		if _addr_edit != null:
			_addr_edit.text = saved_addr
		if _client != null:
			_client.server_addr = saved_addr
	if cfg.has_section_key("audio", "music_muted"):
		_audio.set_muted(bool(cfg.get_value("audio", "music_muted", false)))
		_refresh_mute_ui()


func _save_user_pref(section: String, key: String, value: Variant) -> void:
	if not _should_persist_prefs():
		return
	var path := _get_prefs_path()
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return
	cfg.set_value(section, key, value)
	cfg.save(path)


func _apply_launch_args() -> void:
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
		elif _is_popgun_uri(arg):
			parsed_addr = _parse_popgun_uri(arg)
			from_uri = not parsed_addr.is_empty()
		i += 1

	if parsed_addr.is_empty():
		for raw_arg in OS.get_cmdline_args():
			var arg := str(raw_arg).strip_edges()
			if _is_popgun_uri(arg):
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
	if _client != null and _client.is_connected_to_server():
		_client.disconnect_from_server()
		_was_connected = false
		_spawn_yaw_initialized = false
		_cancel_map_download(true)
		_clear_map_warning()
		_my_team = 0
		_reset_local_movement_state()
		_equip_weapon_visual(_selected_weapon)
		_connect_btn.text = "Board Ship (Connect)"
		_resume_btn.visible = false
		_clear_avatars()
		_refresh_hud_visibility()
	_addr_edit.text = addr
	if connect_now:
		call_deferred("_connect_from_launch")


func _is_popgun_uri(uri: String) -> bool:
	var lower := uri.to_lower()
	return lower.begins_with("popgun-fps://") or lower.begins_with("popgun://")


func _parse_popgun_uri(uri: String) -> String:
	var sep := uri.find("://")
	if sep == -1:
		return ""
	var rest := uri.substr(sep + 3)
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
	var cleaned := raw.strip_edges()
	if cleaned.is_empty() or cleaned.length() > 255:
		return ""
	for idx in range(cleaned.length()):
		var c := cleaned.unicode_at(idx)
		var ok := (
			(c >= 48 and c <= 57)
			or (c >= 65 and c <= 90)
			or (c >= 97 and c <= 122)
			or c == 46 or c == 58 or c == 45 or c == 91 or c == 93
		)
		if not ok:
			return ""
	return cleaned


class _Crosshair extends Control:
	var _hit_timer := 0.0
	var _hit_kill := false
	var _ally_aim := false

	func set_ally_aim(on: bool) -> void:
		if on != _ally_aim:
			_ally_aim = on
			queue_redraw()

	func trigger_hitmarker(is_kill: bool) -> void:
		_hit_timer = 0.22 if is_kill else 0.14
		_hit_kill = is_kill
		queue_redraw()

	func tick_hitmarker(delta: float) -> void:
		if _hit_timer > 0.0:
			_hit_timer = maxf(0.0, _hit_timer - delta)
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(0.50, 1.0, 0.70, 0.95) if _ally_aim else Color(1.0, 0.96, 0.88, 0.88)
		draw_line(c + Vector2(-9, 0), c + Vector2(-3, 0), col, 2.0)
		draw_line(c + Vector2(3, 0), c + Vector2(9, 0), col, 2.0)
		draw_line(c + Vector2(0, -9), c + Vector2(0, -3), col, 2.0)
		draw_line(c + Vector2(0, 3), c + Vector2(0, 9), col, 2.0)
		if _hit_timer > 0.0:
			var alpha := clampf(_hit_timer / 0.18, 0.0, 1.0)
			var hcol := Color(1.0, 0.24, 0.18, alpha) if _hit_kill else Color(1.0, 0.88, 0.32, alpha)
			var w := 3.0 if _hit_kill else 2.2
			draw_line(c + Vector2(-12, -12), c + Vector2(-5, -5), hcol, w)
			draw_line(c + Vector2(12, -12), c + Vector2(5, -5), hcol, w)
			draw_line(c + Vector2(-12, 12), c + Vector2(-5, 5), hcol, w)
			draw_line(c + Vector2(12, 12), c + Vector2(5, 5), hcol, w)
