extends RefCounted
## FreeSpace 2 style aspect-seeking lock & homing missile system for Space Arena.
##
## Tuned to match authoritative server `SpaceConfig` (`crates/rules-space/src/lib.rs`):
## cooldown=1.5s, speed=220 m/s, turn_rate=2.8 rad/s, ttl=6.0s, range=400m,
## damage=80, max_ammo=24, reload=2.5s.
##
## Client aspect-lock gates launch behind a 20° seeker cone (strictly inside the
## server's 60° cone) and triggers `PopgunClient.set_missile_input(true)` so the
## server spawns and simulates the authoritative missile. Visual missiles here
## render smooth homing flight, exhaust plumes, and explosions, and only apply
## local demo HP damage against client-side bots.

const LOCK_CONE_DEG := 20.0
const LOCK_RANGE := 400.0
const LOCK_TIME := 1.4
const LOCK_DECAY_RATE := 1.8

const MISSILE_COOLDOWN := 1.5
const MISSILE_MAX_AMMO := 24
const MISSILE_RELOAD_SECS := 2.5
const MISSILE_SPEED := 220.0
const MISSILE_TURN_RATE := 2.8
const MISSILE_TTL := 6.0
const MISSILE_DAMAGE := 80
const MISSILE_HIT_RADIUS := 3.8
const TRAIL_STEP_SECS := 0.025
const TRAIL_LIFE_SECS := 0.48

var lock_target_id := -1
var lock_progress := 0.0
var is_locked := false
var ammo := MISSILE_MAX_AMMO
var cooldown := 0.0
var reload_timer := 0.0

var _beep_timer := 0.0
var _denied_cooldown := 0.0
var _wing_side := 1.0
var _missiles: Array[Dictionary] = []
var _trails: Array[Dictionary] = []

var _missile_body_mesh: CylinderMesh
var _missile_nose_mesh: CylinderMesh
var _missile_plume_mesh: SphereMesh
var _trail_mesh: SphereMesh
var _body_mat: StandardMaterial3D
var _plume_mat: StandardMaterial3D


func _init() -> void:
	_missile_body_mesh = CylinderMesh.new()
	_missile_body_mesh.top_radius = 0.10
	_missile_body_mesh.bottom_radius = 0.12
	_missile_body_mesh.height = 1.45
	_missile_body_mesh.radial_segments = 8

	_missile_nose_mesh = CylinderMesh.new()
	_missile_nose_mesh.top_radius = 0.01
	_missile_nose_mesh.bottom_radius = 0.10
	_missile_nose_mesh.height = 0.42
	_missile_nose_mesh.radial_segments = 8

	_missile_plume_mesh = SphereMesh.new()
	_missile_plume_mesh.radius = 0.24
	_missile_plume_mesh.height = 0.48
	_missile_plume_mesh.radial_segments = 8
	_missile_plume_mesh.rings = 4

	_trail_mesh = SphereMesh.new()
	_trail_mesh.radius = 0.22
	_trail_mesh.height = 0.44
	_trail_mesh.radial_segments = 6
	_trail_mesh.rings = 4

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.92, 0.96, 1.0)
	_body_mat.metallic = 0.72
	_body_mat.roughness = 0.25
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.35, 0.85, 1.0)
	_body_mat.emission_energy_multiplier = 0.6

	_plume_mat = StandardMaterial3D.new()
	_plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_plume_mat.albedo_color = Color(1.0, 0.72, 0.24)
	_plume_mat.emission_enabled = true
	_plume_mat.emission = Color(1.0, 0.56, 0.16)
	_plume_mat.emission_energy_multiplier = 3.2


func reset_on_respawn() -> void:
	ammo = MISSILE_MAX_AMMO
	cooldown = 0.0
	reload_timer = 0.0
	lock_target_id = -1
	lock_progress = 0.0
	is_locked = false
	_beep_timer = 0.0


func clear_all() -> void:
	reset_on_respawn()
	for m in _missiles:
		var node: Node3D = m.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_missiles.clear()
	for tr in _trails:
		var node: Node3D = tr.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_trails.clear()


func update_lock(
	delta: float,
	own_pos: Vector3,
	own_fwd: Vector3,
	enemies: Array[Dictionary],
	can_lock: bool,
	audio: Node,
) -> void:
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
	if _denied_cooldown > 0.0:
		_denied_cooldown = maxf(0.0, _denied_cooldown - delta)
	if reload_timer > 0.0:
		reload_timer = maxf(0.0, reload_timer - delta)
		if reload_timer <= 0.0:
			ammo = MISSILE_MAX_AMMO

	if not can_lock or enemies.is_empty():
		_decay_lock(delta)
		return

	var min_cos := cos(deg_to_rad(LOCK_CONE_DEG))
	var keep_cos := cos(deg_to_rad(LOCK_CONE_DEG + 3.0))
	var best_id := -1
	var best_score := -1.0

	for e in enemies:
		var eid := int(e.get("id", -1))
		var epos: Vector3 = e.get("pos", Vector3.ZERO)
		var to_e := epos - own_pos
		var dist := to_e.length()
		if dist < 4.0 or dist > LOCK_RANGE:
			continue
		var dot := own_fwd.dot(to_e / dist)
		var threshold := keep_cos if eid == lock_target_id else min_cos
		if dot < threshold:
			continue
		# Hysteresis bonus keeps the current seeker target steady while inside the cone.
		var score := dot + (0.06 if eid == lock_target_id else 0.0)
		if score > best_score:
			best_score = score
			best_id = eid

	if best_id == -1:
		_decay_lock(delta)
		return

	if best_id != lock_target_id:
		lock_target_id = best_id
		lock_progress = 0.0
		is_locked = false
		_beep_timer = 0.0

	var was_locked := is_locked
	lock_progress = minf(1.0, lock_progress + delta / LOCK_TIME)
	if lock_progress >= 1.0:
		is_locked = true
		if not was_locked and audio != null and audio.has_method("play_lock_acquired"):
			audio.play_lock_acquired()
	else:
		_beep_timer -= delta
		if _beep_timer <= 0.0:
			if audio != null and audio.has_method("play_lock_beep"):
				audio.play_lock_beep(lock_progress)
			_beep_timer = lerpf(0.36, 0.095, lock_progress)


func _decay_lock(delta: float) -> void:
	is_locked = false
	_beep_timer = 0.0
	if lock_progress > 0.0:
		lock_progress = maxf(0.0, lock_progress - delta * LOCK_DECAY_RATE)
		if lock_progress <= 0.0:
			lock_target_id = -1
	else:
		lock_target_id = -1


func try_fire(
	own_pos: Vector3,
	own_fwd: Vector3,
	own_right: Vector3,
	own_up: Vector3,
	own_vel: Vector3,
	audio: Node,
	parent_node: Node3D,
) -> bool:
	if not is_locked or lock_target_id == -1 or cooldown > 0.0 or reload_timer > 0.0 or ammo <= 0:
		if _denied_cooldown <= 0.0 and audio != null and audio.has_method("play_lock_denied"):
			audio.play_lock_denied()
			_denied_cooldown = 0.35
		return false

	ammo -= 1
	cooldown = MISSILE_COOLDOWN
	if ammo <= 0:
		reload_timer = MISSILE_RELOAD_SECS

	_wing_side = -_wing_side
	var spawn_pos := own_pos + own_fwd * 2.2 + own_right * (_wing_side * 1.45) - own_up * 0.35
	var init_dir := own_fwd.normalized()
	var init_vel := init_dir * maxf(MISSILE_SPEED * 0.85, own_vel.length() + 65.0)

	var node := _create_missile_node(spawn_pos, init_dir)
	parent_node.add_child(node)
	_missiles.append({
		"node": node,
		"pos": spawn_pos,
		"vel": init_vel,
		"target_id": lock_target_id,
		"ttl": MISSILE_TTL,
		"trail_acc": 0.0,
	})

	if audio != null and audio.has_method("play_missile_launch"):
		audio.play_missile_launch()
	return true


func step_missiles(
	delta: float,
	target_positions: Dictionary,
	target_is_bot: Dictionary,
	obstacles: Array,
	parent_node: Node3D,
	on_impact: Callable,
) -> void:
	for i in range(_missiles.size() - 1, -1, -1):
		var m: Dictionary = _missiles[i]
		var node: Node3D = m["node"]
		var pos: Vector3 = m["pos"]
		var vel: Vector3 = m["vel"]
		var tid := int(m["target_id"])
		var ttl := float(m["ttl"]) - delta

		var cur_dir := vel.normalized() if vel.length_squared() > 0.01 else Vector3.FORWARD
		if target_positions.has(tid):
			var tpos: Vector3 = target_positions[tid]
			var to_t := tpos - pos
			if to_t.length_squared() > 0.01:
				var desired_dir := to_t.normalized()
				var angle := cur_dir.angle_to(desired_dir)
				var max_step := MISSILE_TURN_RATE * delta
				if angle > 0.0005:
					cur_dir = cur_dir.slerp(desired_dir, minf(1.0, max_step / angle)).normalized()

		vel = cur_dir * MISSILE_SPEED
		var next_pos := pos + vel * delta

		# Swept hit check against locked target (plus any enemy within radius)
		var hit_id := -1
		var hit_pos := next_pos
		if target_positions.has(tid):
			var tpos: Vector3 = target_positions[tid]
			if _segment_point_dist_sq(pos, next_pos, tpos) <= MISSILE_HIT_RADIUS * MISSILE_HIT_RADIUS:
				hit_id = tid
				hit_pos = tpos

		var hit_obstacle := false
		if hit_id == -1:
			for obs in obstacles:
				var center: Vector3 = obs["center"]
				var rad := float(obs["radius"])
				if _segment_point_dist_sq(pos, next_pos, center) <= rad * rad:
					hit_obstacle = true
					hit_pos = next_pos
					break

		if hit_id != -1 or hit_obstacle or ttl <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_missiles.remove_at(i)
			var is_bot := bool(target_is_bot.get(hit_id, false)) if hit_id != -1 else false
			if on_impact.is_valid():
				on_impact.call(hit_pos, hit_id, is_bot)
			continue

		m["pos"] = next_pos
		m["vel"] = vel
		m["ttl"] = ttl
		if is_instance_valid(node):
			var up_hint := Vector3.UP if absf(cur_dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
			node.look_at_from_position(next_pos, next_pos + cur_dir, up_hint)

		var t_acc := float(m["trail_acc"]) + delta
		if t_acc >= TRAIL_STEP_SECS:
			t_acc = 0.0
			_spawn_trail_puff(parent_node, next_pos - cur_dir * 0.9)
		m["trail_acc"] = t_acc
		_missiles[i] = m

	# Decay exhaust trail puffs
	for i in range(_trails.size() - 1, -1, -1):
		var tr: Dictionary = _trails[i]
		var age := float(tr["age"]) + delta
		var node: MeshInstance3D = tr["node"]
		if age >= TRAIL_LIFE_SECS or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_trails.remove_at(i)
			continue
		tr["age"] = age
		var frac := age / TRAIL_LIFE_SECS
		var sc := lerpf(0.85, 2.6, frac)
		node.scale = Vector3.ONE * sc
		var mat: StandardMaterial3D = tr["mat"]
		mat.albedo_color.a = (1.0 - frac) * 0.72
		mat.emission_energy_multiplier = (1.0 - frac) * 1.8
		_trails[i] = tr


func get_hud_state(camera: Camera3D, viewport_size: Vector2, target_positions: Dictionary) -> Dictionary:
	var has_screen := false
	var screen_pos := viewport_size * 0.5
	if lock_target_id != -1 and target_positions.has(lock_target_id) and camera != null:
		var world_pos: Vector3 = target_positions[lock_target_id]
		if not camera.is_position_behind(world_pos):
			screen_pos = camera.unproject_position(world_pos)
			has_screen = true
	return {
		"active": lock_target_id != -1 and lock_progress > 0.0,
		"locked": is_locked,
		"progress": lock_progress,
		"has_screen": has_screen,
		"screen_pos": screen_pos,
		"ammo": ammo,
		"max_ammo": MISSILE_MAX_AMMO,
		"cooldown": cooldown,
		"reloading": reload_timer > 0.0,
		"reload_timer": reload_timer,
		"cone_deg": LOCK_CONE_DEG,
	}


func _create_missile_node(pos: Vector3, dir: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos

	var body := MeshInstance3D.new()
	body.mesh = _missile_body_mesh
	body.material_override = _body_mat
	body.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(body)

	var nose := MeshInstance3D.new()
	nose.mesh = _missile_nose_mesh
	nose.material_override = _plume_mat
	nose.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	nose.position = Vector3(0.0, 0.0, -0.92)
	root.add_child(nose)

	var plume := MeshInstance3D.new()
	plume.mesh = _missile_plume_mesh
	plume.material_override = _plume_mat
	plume.position = Vector3(0.0, 0.0, 0.85)
	root.add_child(plume)

	var up_hint := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	root.look_at_from_position(pos, pos + dir, up_hint)
	return root


func _spawn_trail_puff(parent_node: Node3D, pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.72, 0.36, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.50, 0.14)
	mat.emission_energy_multiplier = 1.8

	var puff := MeshInstance3D.new()
	puff.mesh = _trail_mesh
	puff.material_override = mat
	puff.position = pos
	parent_node.add_child(puff)
	_trails.append({
		"node": puff,
		"mat": mat,
		"age": 0.0,
	})


static func _segment_point_dist_sq(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.00001:
		return a.distance_squared_to(p)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	var closest := a + ab * t
	return closest.distance_squared_to(p)
