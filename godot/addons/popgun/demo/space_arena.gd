class_name PopgunSpaceArena
extends Node3D
## 3D space arena (6 km diameter) organized around a wide open central dogfight space:
## - North (-Z): Orbital relay station + 2 flanking repair energy beacons
## - South (+Z): Deep space research outpost + 1 repair energy beacon
## - East (+X): 5 Overdrive Jump Gates aligned in a 2.2 km hyperspace lane
## - West/SW (-X) & NE/SE: Wide 16-asteroid cover field (matching rules-space default_arena_obstacles)

const ARENA_DIR := "res://addons/popgun/demo/models/arena/"
const GATE_TRIGGER_RADIUS := 22.0
const GATE_COOLDOWN := 10.0
const BEACON_TRIGGER_RADIUS := 20.0
const BEACON_COOLDOWN := 15.0

var _glb_cache: Dictionary = {} # filename -> Node3D prototype
var _asteroids: Array[Dictionary] = [] # {node, axis, speed}
var _obstacles: Array[Dictionary] = [] # {pos, radius} matching rules-space collision spheres
var _gates: Array[Dictionary] = [] # {pos, ring_mat, light, cooldown}
var _beacons: Array[Dictionary] = [] # {pos, node, core_mat, cooldown}
var _station_rotators: Array[Node3D] = []
var _pulse_time: float = 0.0
var _collision_sfx_cd: float = 0.0


func build() -> void:
	_build_orbital_station()
	_build_south_outpost()
	_build_overdrive_gates()
	_build_repair_beacons()
	_build_asteroid_field()


func _process(delta: float) -> void:
	_pulse_time += delta
	for a in _asteroids:
		var n: Node3D = a["node"]
		n.rotate(a["axis"] as Vector3, float(a["speed"]) * delta)
	for rot in _station_rotators:
		rot.rotate_y(0.18 * delta)
	for g in _gates:
		var cd := maxf(0.0, float(g["cooldown"]) - delta)
		g["cooldown"] = cd
		var mat: StandardMaterial3D = g["ring_mat"]
		if cd > 0.0:
			mat.albedo_color = Color(0.95, 0.45, 0.12, 0.45)
			mat.emission = Color(0.95, 0.40, 0.10)
			mat.emission_energy_multiplier = 0.8
		else:
			var pulse := 1.9 + 0.55 * sin(_pulse_time * 3.4)
			mat.albedo_color = Color(0.15, 0.92, 1.0, 0.85)
			mat.emission = Color(0.15, 0.90, 1.0)
			mat.emission_energy_multiplier = pulse
	for b in _beacons:
		var cd := maxf(0.0, float(b["cooldown"]) - delta)
		b["cooldown"] = cd
		var n: Node3D = b["node"]
		n.rotate_y(0.55 * delta)
		var mat: StandardMaterial3D = b["core_mat"]
		if cd > 0.0:
			mat.albedo_color = Color(0.35, 0.45, 0.45, 0.45)
			mat.emission = Color(0.25, 0.35, 0.35)
			mat.emission_energy_multiplier = 0.5
		else:
			var pulse := 2.0 + 0.65 * sin(_pulse_time * 4.2)
			mat.albedo_color = Color(0.18, 1.0, 0.58, 0.9)
			mat.emission = Color(0.15, 1.0, 0.55)
			mat.emission_energy_multiplier = pulse


## Checks if the player bounced off any solid arena obstacle (station/asteroid).
## Returns estimated impact speed (> 0.0) once per bounce, or 0.0 if no impact occurred.
func check_collision_impact(pos: Vector3, prev_vel: Vector3, curr_vel: Vector3, delta: float) -> float:
	_collision_sfx_cd = maxf(0.0, _collision_sfx_cd - delta)
	if _collision_sfx_cd > 0.0:
		return 0.0
	for obs in _obstacles:
		var center: Vector3 = obs["pos"]
		var contact_r := float(obs["radius"]) + 11.0
		var offset := pos - center
		if offset.length_squared() > contact_r * contact_r:
			continue
		var normal := offset.normalized()
		var vn_prev := prev_vel.dot(normal)
		var dv_n := (curr_vel - prev_vel).dot(normal)
		if dv_n > 8.0 or vn_prev < -8.0:
			_collision_sfx_cd = 0.28
			return maxf(-vn_prev, dv_n * 0.85)
	return 0.0


func is_near_obstacle(pos: Vector3) -> bool:
	for obs in _obstacles:
		var center: Vector3 = obs["pos"]
		var contact_r := float(obs["radius"]) + 14.0
		if (pos - center).length_squared() <= contact_r * contact_r:
			return true
	return false


## Returns the earliest contact Vector3 along [from_pos, to_pos] with any solid arena obstacle,
## or null if the segment does not intersect an obstacle.
func raycast_obstacle(from_pos: Vector3, to_pos: Vector3) -> Variant:
	var ab := to_pos - from_pos
	var a_len_sq := ab.length_squared()
	var best_t := 2.0
	for obs in _obstacles:
		var center: Vector3 = obs["pos"]
		var r := float(obs["radius"])
		var r_sq := r * r
		var oc := from_pos - center
		if oc.length_squared() <= r_sq:
			return from_pos
		if a_len_sq <= 1e-8:
			continue
		var half_b := oc.dot(ab)
		var c := oc.length_squared() - r_sq
		var disc := half_b * half_b - a_len_sq * c
		if disc < 0.0:
			continue
		var t := (-half_b - sqrt(disc)) / a_len_sq
		if t >= 0.0 and t <= 1.0 and t < best_t:
			best_t = t
	if best_t <= 1.0:
		return from_pos + ab * best_t
	return null


func try_consume_collision_sfx() -> bool:
	if _collision_sfx_cd > 0.0:
		return false
	_collision_sfx_cd = 0.28
	return true


## Checks if the player flew through any ready Overdrive Gate or Repair Beacon.
## Returns {"overdrive": bool, "repair": bool}.
func check_player_triggers(player_pos: Vector3) -> Dictionary:
	var result := {"overdrive": false, "repair": false}
	for g in _gates:
		if float(g["cooldown"]) <= 0.0 and player_pos.distance_to(g["pos"] as Vector3) <= GATE_TRIGGER_RADIUS:
			g["cooldown"] = GATE_COOLDOWN
			result["overdrive"] = true
			break
	for b in _beacons:
		if float(b["cooldown"]) <= 0.0 and player_pos.distance_to(b["pos"] as Vector3) <= BEACON_TRIGGER_RADIUS:
			b["cooldown"] = BEACON_COOLDOWN
			result["repair"] = true
			break
	return result


func _exit_tree() -> void:
	for cached in _glb_cache.values():
		if cached is Node and is_instance_valid(cached):
			(cached as Node).free()
	_glb_cache.clear()


func _load_arena_glb(file_name: String) -> Node3D:
	if _glb_cache.has(file_name):
		var cached: Variant = _glb_cache[file_name]
		if cached is PackedScene:
			var inst := (cached as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
		elif cached is Node3D:
			return (cached as Node3D).duplicate()
	var path := ARENA_DIR + file_name
	if ResourceLoader.exists(path):
		var packed := ResourceLoader.load(path)
		if packed is PackedScene:
			_glb_cache[file_name] = packed
			var inst := (packed as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		return null
	var scene := doc.generate_scene(state)
	if scene is Node3D:
		_glb_cache[file_name] = scene
		return (scene as Node3D).duplicate()
	return null


func _add_prop(parent: Node3D, file_name: String, pos: Vector3, scl: float, rot_deg: Vector3 = Vector3.ZERO, center_children: bool = false) -> Node3D:
	var node := _load_arena_glb(file_name)
	if node == null:
		return null
	if center_children:
		# Kenney Space Kit GLBs bake grid offsets into child nodes; center them so visual mesh matches collision sphere.
		for child in node.get_children():
			if child is Node3D:
				(child as Node3D).position = Vector3.ZERO
	node.position = pos
	node.scale = Vector3.ONE * scl
	node.rotation_degrees = rot_deg
	parent.add_child(node)
	return node


func _build_orbital_station() -> void:
	var station := Node3D.new()
	station.name = "OrbitalRelayStation"
	station.position = Vector3(0.0, 180.0, -1850.0)
	add_child(station)
	_obstacles.append({"pos": station.position, "radius": 42.0})
	_obstacles.append({"pos": station.position + Vector3(-62.0, 4.0, 0.0), "radius": 28.0})
	_obstacles.append({"pos": station.position + Vector3(62.0, 4.0, 0.0), "radius": 28.0})
	_obstacles.append({"pos": station.position + Vector3(0.0, 44.0, 0.0), "radius": 16.0})

	_add_prop(station, "hangar_roundGlass.glb", Vector3(0.0, 0.0, 0.0), 26.0, Vector3.ZERO, true)
	_add_prop(station, "hangar_largeA.glb", Vector3(-62.0, 4.0, 0.0), 22.0, Vector3(0.0, 90.0, 0.0), true)
	_add_prop(station, "hangar_largeA.glb", Vector3(62.0, 4.0, 0.0), 22.0, Vector3(0.0, -90.0, 0.0), true)
	_add_prop(station, "structure_detailed.glb", Vector3(0.0, 34.0, 0.0), 22.0, Vector3.ZERO, true)
	_add_prop(station, "turret_double.glb", Vector3(-44.0, 26.0, 20.0), 18.0, Vector3.ZERO, true)
	_add_prop(station, "turret_double.glb", Vector3(44.0, 26.0, 20.0), 18.0, Vector3.ZERO, true)

	var rotator := Node3D.new()
	rotator.position = Vector3(0.0, 56.0, 0.0)
	station.add_child(rotator)
	_add_prop(rotator, "satelliteDish_large.glb", Vector3.ZERO, 24.0, Vector3.ZERO, true)
	_station_rotators.append(rotator)

	var beacon_light := OmniLight3D.new()
	beacon_light.light_color = Color(0.28, 0.85, 1.0)
	beacon_light.light_energy = 5.0
	beacon_light.omni_range = 320.0
	beacon_light.position = Vector3(0.0, 42.0, 25.0)
	station.add_child(beacon_light)


func _build_south_outpost() -> void:
	var outpost := Node3D.new()
	outpost.name = "SouthResearchOutpost"
	outpost.position = Vector3(120.0, -160.0, 1780.0)
	add_child(outpost)
	_obstacles.append({"pos": outpost.position, "radius": 36.0})
	_obstacles.append({"pos": outpost.position + Vector3(0.0, 42.0, 0.0), "radius": 16.0})

	_add_prop(outpost, "hangar_roundGlass.glb", Vector3.ZERO, 23.0, Vector3(0.0, 180.0, 0.0), true)
	_add_prop(outpost, "structure_detailed.glb", Vector3(0.0, 32.0, 0.0), 20.0, Vector3(0.0, 45.0, 0.0), true)
	_add_prop(outpost, "turret_double.glb", Vector3(-30.0, 20.0, -18.0), 16.0, Vector3(0.0, 180.0, 0.0), true)
	_add_prop(outpost, "turret_double.glb", Vector3(30.0, 20.0, -18.0), 16.0, Vector3(0.0, 180.0, 0.0), true)

	var rotator := Node3D.new()
	rotator.position = Vector3(0.0, 52.0, 0.0)
	outpost.add_child(rotator)
	_add_prop(rotator, "satelliteDish_large.glb", Vector3.ZERO, 22.0, Vector3.ZERO, true)
	_station_rotators.append(rotator)

	var beacon_light := OmniLight3D.new()
	beacon_light.light_color = Color(1.0, 0.65, 0.25)
	beacon_light.light_energy = 5.0
	beacon_light.omni_range = 320.0
	beacon_light.position = Vector3(0.0, 38.0, -24.0)
	outpost.add_child(beacon_light)


func _build_overdrive_gates() -> void:
	# East hyperspace jump lane: 5 gates aligned in a straight 2.2 km line along Z at X = +1150, Y = 0.
	var placements := [
		{"pos": Vector3(1150.0, 0.0, 1100.0), "yaw": 0.0},
		{"pos": Vector3(1150.0, 0.0, 550.0), "yaw": 0.0},
		{"pos": Vector3(1150.0, 0.0, 0.0), "yaw": 0.0},
		{"pos": Vector3(1150.0, 0.0, -550.0), "yaw": 0.0},
		{"pos": Vector3(1150.0, 0.0, -1100.0), "yaw": 0.0},
	]
	for p in placements:
		var root := Node3D.new()
		root.position = p["pos"] as Vector3
		root.rotation_degrees = Vector3(0.0, float(p["yaw"]), 0.0)
		add_child(root)

		_add_prop(root, "gate_complex.glb", Vector3(0.0, -15.0, 0.0), 30.0, Vector3.ZERO, true)

		var torus := TorusMesh.new()
		torus.inner_radius = 13.0
		torus.outer_radius = 14.8
		torus.rings = 24
		torus.ring_segments = 10
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color(0.15, 0.92, 1.0, 0.85)
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(0.15, 0.90, 1.0)
		ring_mat.emission_energy_multiplier = 2.1
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		torus.material = ring_mat

		var ring_mi := MeshInstance3D.new()
		ring_mi.mesh = torus
		ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		root.add_child(ring_mi)

		_gates.append({
			"pos": p["pos"] as Vector3,
			"ring_mat": ring_mat,
			"cooldown": 0.0,
		})
		var gate_pos: Vector3 = p["pos"]
		_obstacles.append({"pos": gate_pos + Vector3(-16.0, -6.0, 0.0), "radius": 6.5})
		_obstacles.append({"pos": gate_pos + Vector3(16.0, -6.0, 0.0), "radius": 6.5})


func _build_repair_beacons() -> void:
	# Support installations flanking the North station (2) and South outpost (1).
	var positions := [
		Vector3(-420.0, 110.0, -1520.0),
		Vector3(420.0, 110.0, -1520.0),
		Vector3(-260.0, -110.0, 1520.0),
	]
	for pos in positions:
		var root := Node3D.new()
		root.position = pos
		add_child(root)

		_add_prop(root, "machine_generatorLarge.glb", Vector3(0.0, -5.0, 0.0), 11.0, Vector3.ZERO, true)
		_add_prop(root, "satelliteDish_large.glb", Vector3(0.0, 4.0, 0.0), 9.0, Vector3.ZERO, true)

		var core := SphereMesh.new()
		core.radius = 4.2
		core.height = 8.4
		var core_mat := StandardMaterial3D.new()
		core_mat.albedo_color = Color(0.18, 1.0, 0.58, 0.9)
		core_mat.emission_enabled = true
		core_mat.emission = Color(0.15, 1.0, 0.55)
		core_mat.emission_energy_multiplier = 2.2
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core.material = core_mat

		var core_mi := MeshInstance3D.new()
		core_mi.mesh = core
		core_mi.position = Vector3(0.0, 12.0, 0.0)
		root.add_child(core_mi)

		_beacons.append({
			"pos": pos,
			"node": root,
			"core_mat": core_mat,
			"cooldown": 0.0,
		})
		_obstacles.append({"pos": pos, "radius": 9.0})


func _build_asteroid_field() -> void:
	# Wide West/SW asteroid belt (12) + 4 lone NE/SE cover asteroids — exact match with rules-space.
	var placements := [
		{"pos": Vector3(-980.0, 120.0, -960.0), "r": 26.0, "model": "meteor_detailed.glb"},
		{"pos": Vector3(-1480.0, -140.0, -1120.0), "r": 32.0, "model": "rock_crystalsLargeA.glb"},
		{"pos": Vector3(-1120.0, -90.0, -340.0), "r": 28.0, "model": "meteor.glb"},
		{"pos": Vector3(-1680.0, 210.0, -480.0), "r": 34.0, "model": "rock_largeA.glb"},
		{"pos": Vector3(-960.0, 260.0, 260.0), "r": 25.0, "model": "rock_crystalsLargeB.glb"},
		{"pos": Vector3(-1460.0, -240.0, 220.0), "r": 36.0, "model": "meteor_detailed.glb"},
		{"pos": Vector3(-2060.0, 40.0, 80.0), "r": 38.0, "model": "rock_largeA.glb"},
		{"pos": Vector3(-1180.0, 90.0, 860.0), "r": 30.0, "model": "rock_crystalsLargeB.glb"},
		{"pos": Vector3(-1740.0, -160.0, 780.0), "r": 35.0, "model": "meteor.glb"},
		{"pos": Vector3(-1360.0, 310.0, 1340.0), "r": 29.0, "model": "rock_crystalsLargeA.glb"},
		{"pos": Vector3(-860.0, -280.0, 1180.0), "r": 27.0, "model": "meteor_detailed.glb"},
		{"pos": Vector3(-2140.0, -80.0, -680.0), "r": 34.0, "model": "rock_largeA.glb"},
		{"pos": Vector3(1550.0, 260.0, -1450.0), "r": 34.0, "model": "rock_crystalsLargeA.glb"},
		{"pos": Vector3(1950.0, -180.0, -650.0), "r": 36.0, "model": "meteor_detailed.glb"},
		{"pos": Vector3(1650.0, -240.0, 1350.0), "r": 35.0, "model": "rock_largeA.glb"},
		{"pos": Vector3(950.0, 320.0, 1650.0), "r": 30.0, "model": "rock_crystalsLargeB.glb"},
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 42421337
	for p in placements:
		var pos: Vector3 = p["pos"]
		_obstacles.append({"pos": pos, "radius": float(p["r"])})
		var scl := float(p["r"]) * 1.45
		var rot := Vector3(rng.randf_range(0.0, 360.0), rng.randf_range(0.0, 360.0), rng.randf_range(0.0, 360.0))
		var node := _add_prop(self, String(p["model"]), pos, scl, rot, true)
		if node != null:
			var axis := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			if axis.length_squared() < 0.01:
				axis = Vector3.UP
			_asteroids.append({
				"node": node,
				"axis": axis,
				"speed": rng.randf_range(0.04, 0.16),
			})
