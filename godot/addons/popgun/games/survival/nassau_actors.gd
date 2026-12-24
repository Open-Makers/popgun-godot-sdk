class_name PopgunNassauActors
extends RefCounted

## 3D actor, fauna, held-item, and anchored pirate ship builder for "PopGun — New Nassau".
##
## Entity kind IDs match `crates/rules-survival/src/lib.rs`:
##   0 = Player, 1 = Fish, 2 = Crab, 3 = Wild Boar, 4 = Wild Goat,
##   5 = Parrot, 6 = Island Native, 7 = Pirate Crew NPC, 8 = 18th-Century Lady NPC.

const ENTITY_PLAYER := 0
const ENTITY_FISH := 1
const ENTITY_CRAB := 2
const ENTITY_BOAR := 3
const ENTITY_GOAT := 4
const ENTITY_PARROT := 5
const ENTITY_NATIVE := 6
const ENTITY_PIRATE_NPC := 7
const ENTITY_LADY_NPC := 8

const ITEM_CUTLASS := 101
const ITEM_FLINTLOCK := 102
const ITEM_TOOL := 103
const ITEM_PROVISIONS := 104
const FP_HAND_SCENE := preload("res://addons/popgun/games/fps/models/weapon_cutlass.glb")
const FP_FIST_CENTER := Vector3(0.017, -0.021, -0.006)
const FP_HAND_SCALE := 1.3
const FP_GRIP_TILT := Vector3(-22.0, 0.0, 10.0)
const ITEM_SHOVEL := 105
const ITEM_PICKAXE := 106

const SHIP_CANNON_GLB := "res://addons/popgun/games/fps/models/ship_cannon.glb"
const NassauMaterials = preload("res://addons/popgun/games/survival/nassau_materials.gd")


static func entity_label(kind: int) -> String:
	match kind:
		ENTITY_FISH: return "Reef Fish"
		ENTITY_CRAB: return "Land Crab"
		ENTITY_BOAR: return "Wild Boar"
		ENTITY_GOAT: return "Mountain Goat"
		ENTITY_PARROT: return "Caribbean Macaw"
		ENTITY_NATIVE: return "Island Warrior"
		ENTITY_PIRATE_NPC: return "Nassau Buccaneer"
		ENTITY_LADY_NPC: return "Nassau Lady"
		_: return "Pirate"


static func is_huntable_or_hostile(kind: int) -> bool:
	return kind in [ENTITY_FISH, ENTITY_CRAB, ENTITY_BOAR, ENTITY_GOAT, ENTITY_PARROT, ENTITY_NATIVE]


static func _mat(col: Color, rough: float = 0.78, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func _add_capsule(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = maxf(height, radius * 2.02)
	cm.radial_segments = 12
	cm.rings = 4
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func _add_ellipsoid(
	parent: Node3D,
	radii: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	seg: int = 12,
	rings: int = 6,
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = seg
	sm.rings = rings
	sm.material = mat
	mi.mesh = sm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = radii * 2.0
	parent.add_child(mi)
	return mi


static func _add_prism(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	pm.material = mat
	mi.mesh = pm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, seg: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = seg
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func build_actor(kind: int, seed_id: int, pirate_models: GDScript) -> Node3D:
	match kind:
		ENTITY_FISH:
			return _build_fish(seed_id)
		ENTITY_CRAB:
			return _build_crab(seed_id)
		ENTITY_BOAR:
			return _build_boar()
		ENTITY_GOAT:
			return _build_goat()
		ENTITY_PARROT:
			return _build_parrot(seed_id)
		ENTITY_NATIVE:
			return _build_native(seed_id)
		ENTITY_LADY_NPC:
			return _build_lady(seed_id)
		ENTITY_PIRATE_NPC:
			return _build_pirate(seed_id, true, pirate_models)
		_:
			return _build_pirate(seed_id, false, pirate_models)


static func _build_pirate(seed_id: int, is_npc: bool, pirate_models: GDScript) -> Node3D:
	if pirate_models != null:
		var rigged: Node3D = pirate_models.call("build_pirate_avatar", posmod(seed_id, 6), 0, false)
		if rigged != null and rigged.has_meta("skeleton"):
			rigged.set_meta("actor_kind", ENTITY_PIRATE_NPC if is_npc else ENTITY_PLAYER)
			var mount: Node3D = pirate_models.call("get_weapon_mount", rigged)
			if mount != null:
				if is_npc:
					pirate_models.call("attach_weapon_mesh", mount, 1, false, posmod(seed_id, 6), 0)
					rigged.set_meta("shown_weapon", ITEM_CUTLASS)
				else:
					for c in mount.get_children():
						mount.remove_child(c)
						c.queue_free()
					rigged.set_meta("shown_weapon", 0)
			return rigged
		if rigged != null:
			rigged.queue_free()

	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_PIRATE_NPC if is_npc else ENTITY_PLAYER)
	var hue := fmod(float(posmod(seed_id * 73, 360)) / 360.0, 1.0)
	var coat := _mat(Color.from_hsv(hue, 0.58, 0.60))
	var skin := _mat(Color(0.86, 0.68, 0.52))
	var pants := _mat(Color(0.18, 0.14, 0.11))
	var hat := _mat(Color(0.11, 0.09, 0.07))
	var sash := _mat(Color(0.78, 0.14, 0.14))

	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.13, 0.76, 0.0)
	_add_capsule(leg_l, 0.095, 0.76, Vector3(0.0, -0.38, 0.0), pants)
	root.add_child(leg_l)
	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.13, 0.76, 0.0)
	_add_capsule(leg_r, 0.095, 0.76, Vector3(0.0, -0.38, 0.0), pants)
	root.add_child(leg_r)

	_add_cyl(root, 0.24, 0.20, 0.66, Vector3(0.0, 1.08, 0.0), coat)
	_add_cyl(root, 0.22, 0.22, 0.11, Vector3(0.0, 0.80, 0.0), sash)
	_add_capsule(root, 0.075, 0.58, Vector3(-0.30, 1.12, 0.0), coat, Vector3(0.0, 0.0, 10.0))
	_add_capsule(root, 0.075, 0.58, Vector3(0.30, 1.12, 0.0), coat, Vector3(0.0, 0.0, -10.0))
	_add_ellipsoid(root, Vector3(0.17, 0.20, 0.18), Vector3(0.0, 1.60, 0.0), skin)
	_add_cyl(root, 0.34, 0.36, 0.05, Vector3(0.0, 1.80, 0.0), hat, Vector3(-5.0, 0.0, 0.0), 3)
	_add_cyl(root, 0.16, 0.19, 0.16, Vector3(0.0, 1.88, 0.0), hat)
	root.set_meta("legs", [leg_l, leg_r])
	return root


static func _build_native(seed_id: int) -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_NATIVE)
	var skin := _mat(Color(0.62, 0.40, 0.24), 0.74)
	var cloth := _mat(Color(0.72, 0.56, 0.32), 0.86)
	var paint := _mat(Color(0.86, 0.18, 0.12), 0.70)
	var wood := _mat(Color(0.42, 0.27, 0.14), 0.80)
	var stone := _mat(Color(0.68, 0.66, 0.62), 0.60)
	var plume_a := _mat(Color(0.10, 0.74, 0.70) if seed_id % 2 == 0 else Color(0.92, 0.24, 0.18), 0.65)
	var plume_b := _mat(Color(0.96, 0.78, 0.18), 0.65)

	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.13, 0.76, 0.0)
	_add_capsule(leg_l, 0.088, 0.76, Vector3(0.0, -0.38, 0.0), skin)
	root.add_child(leg_l)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.13, 0.76, 0.0)
	_add_capsule(leg_r, 0.088, 0.76, Vector3(0.0, -0.38, 0.0), skin)
	root.add_child(leg_r)

	# Woven loincloth + athletic tapered torso + war-paint bands
	_add_cyl(root, 0.20, 0.24, 0.26, Vector3(0.0, 0.78, 0.0), cloth)
	_add_cyl(root, 0.23, 0.18, 0.60, Vector3(0.0, 1.16, 0.0), skin)
	_add_cyl(root, 0.235, 0.225, 0.05, Vector3(0.0, 1.28, 0.0), paint)
	_add_cyl(root, 0.215, 0.205, 0.04, Vector3(0.0, 1.14, 0.0), plume_b)

	# Sculpted oval head + feathered Caribbean crown
	_add_ellipsoid(root, Vector3(0.16, 0.19, 0.17), Vector3(0.0, 1.66, 0.0), skin)
	_add_cyl(root, 0.175, 0.175, 0.05, Vector3(0.0, 1.77, 0.0), paint)
	_add_ellipsoid(root, Vector3(0.035, 0.18, 0.02), Vector3(0.0, 1.98, 0.03), plume_a)
	_add_ellipsoid(root, Vector3(0.03, 0.15, 0.02), Vector3(-0.11, 1.94, 0.03), plume_b, Vector3(0.0, 0.0, 16.0))
	_add_ellipsoid(root, Vector3(0.03, 0.15, 0.02), Vector3(0.11, 1.94, 0.03), plume_b, Vector3(0.0, 0.0, -16.0))

	# Left arm + curved painted hide oval shield
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.29, 1.40, 0.0)
	_add_capsule(arm_l, 0.068, 0.54, Vector3(0.0, -0.22, -0.06), skin, Vector3(24.0, 0.0, 8.0))
	_add_ellipsoid(arm_l, Vector3(0.045, 0.32, 0.21), Vector3(-0.09, -0.26, -0.18), wood)
	_add_ellipsoid(arm_l, Vector3(0.050, 0.13, 0.09), Vector3(-0.10, -0.26, -0.18), paint)
	root.add_child(arm_l)

	# Right arm + stone-tipped hunting spear (-Z is forward)
	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.29, 1.40, 0.0)
	_add_capsule(arm_r, 0.068, 0.54, Vector3(0.0, -0.22, -0.08), skin, Vector3(34.0, 0.0, -8.0))
	_add_cyl(arm_r, 0.022, 0.026, 1.90, Vector3(0.02, -0.26, -0.44), wood, Vector3(76.0, 0.0, 0.0))
	_add_cyl(arm_r, 0.003, 0.052, 0.26, Vector3(0.02, -0.03, -1.38), stone, Vector3(-104.0, 0.0, 0.0), 6)
	root.add_child(arm_r)

	root.set_meta("legs", [leg_l, leg_r])
	root.set_meta("spear_arm", arm_r)
	return root


static func _build_lady(seed_id: int) -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_LADY_NPC)
	var dress_colors := [
		Color(0.58, 0.11, 0.20), # Burgundy velvet
		Color(0.11, 0.42, 0.34), # Caribbean emerald silk
		Color(0.16, 0.26, 0.56), # Royal sapphire brocade
		Color(0.74, 0.52, 0.18), # Amber gold satin
	]
	var gown_col: Color = dress_colors[posmod(seed_id, dress_colors.size())]
	var gown := _mat(gown_col, 0.62)
	var lace := _mat(Color(0.96, 0.93, 0.87), 0.72)
	var gold := _mat(Color(0.90, 0.74, 0.28), 0.34, 0.75)
	var skin := _mat(Color(0.92, 0.76, 0.64), 0.70)
	var hair_cols := [Color(0.22, 0.12, 0.06), Color(0.58, 0.28, 0.12), Color(0.76, 0.62, 0.32)]
	var hair := _mat(hair_cols[posmod(seed_id, hair_cols.size())], 0.76)

	var skirt_pivot := Node3D.new()
	skirt_pivot.position = Vector3(0.0, 0.88, 0.0)
	# Tiered 18th-century petticoat & pannier gown
	_add_cyl(skirt_pivot, 0.22, 0.50, 0.88, Vector3(0.0, -0.44, 0.02), gown, Vector3.ZERO, 16)
	_add_ellipsoid(skirt_pivot, Vector3(0.42, 0.28, 0.34), Vector3(0.0, -0.22, 0.05), gown)
	_add_cyl(skirt_pivot, 0.16, 0.28, 0.78, Vector3(0.0, -0.43, -0.18), lace, Vector3.ZERO, 12)
	root.add_child(skirt_pivot)

	# Corseted bodice + chemise neckline + gold locket
	_add_cyl(root, 0.20, 0.15, 0.50, Vector3(0.0, 1.12, 0.0), gown)
	_add_ellipsoid(root, Vector3(0.18, 0.09, 0.15), Vector3(0.0, 1.31, -0.02), lace)
	_add_ellipsoid(root, Vector3(0.04, 0.04, 0.02), Vector3(0.0, 1.33, -0.16), gold)

	# Oval head + 18th-century updo curls + wide-brim feathered sun hat
	_add_ellipsoid(root, Vector3(0.145, 0.175, 0.155), Vector3(0.0, 1.58, 0.0), skin)
	_add_ellipsoid(root, Vector3(0.165, 0.15, 0.175), Vector3(0.0, 1.66, 0.04), hair)
	_add_cyl(root, 0.40, 0.42, 0.035, Vector3(0.0, 1.79, 0.0), gown, Vector3(-8.0, 0.0, 0.0), 16)
	_add_cyl(root, 0.17, 0.19, 0.13, Vector3(0.0, 1.86, 0.0), gown, Vector3(-8.0, 0.0, 0.0), 14)
	_add_ellipsoid(root, Vector3(0.035, 0.13, 0.09), Vector3(0.14, 1.93, 0.04), lace, Vector3(-18.0, 0.0, -18.0))

	# Draped sleeves + curved lace fan in right hand
	_add_capsule(root, 0.062, 0.46, Vector3(-0.24, 1.16, -0.04), gown, Vector3(14.0, 0.0, 10.0))
	var fan_arm := Node3D.new()
	fan_arm.position = Vector3(0.24, 1.30, -0.04)
	_add_capsule(fan_arm, 0.062, 0.42, Vector3(0.0, -0.16, -0.10), gown, Vector3(38.0, 0.0, -10.0))
	_add_cyl(fan_arm, 0.15, 0.02, 0.02, Vector3(-0.04, -0.20, -0.28), lace, Vector3(78.0, 20.0, -14.0), 10)
	root.add_child(fan_arm)

	root.set_meta("skirt", skirt_pivot)
	root.set_meta("fan_arm", fan_arm)
	return root


static func _build_fish(seed_id: int) -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_FISH)
	var body_col := Color(0.12, 0.76, 0.84) if seed_id % 2 == 0 else Color(0.96, 0.56, 0.18)
	var fin_col := Color(0.98, 0.84, 0.22)
	var body_mat := _mat(body_col, 0.28, 0.18)
	var fin_mat := _mat(fin_col, 0.42)
	var eye_mat := _mat(Color(0.06, 0.06, 0.08), 0.18)

	var body := Node3D.new()
	body.position = Vector3(0.0, 0.22, 0.0)
	_add_ellipsoid(body, Vector3(0.075, 0.135, 0.26), Vector3.ZERO, body_mat)
	_add_prism(body, Vector3(0.025, 0.14, 0.20), Vector3(0.0, 0.14, 0.03), fin_mat, Vector3(-18.0, 0.0, 0.0))
	_add_ellipsoid(body, Vector3(0.016, 0.018, 0.018), Vector3(-0.058, 0.03, -0.16), eye_mat)
	_add_ellipsoid(body, Vector3(0.016, 0.018, 0.018), Vector3(0.058, 0.03, -0.16), eye_mat)
	var tail := Node3D.new()
	tail.position = Vector3(0.0, 0.0, 0.23)
	_add_prism(tail, Vector3(0.025, 0.24, 0.18), Vector3(0.0, 0.0, 0.08), fin_mat, Vector3(90.0, 0.0, 0.0))
	body.add_child(tail)
	root.add_child(body)
	root.set_meta("tail", tail)
	root.set_meta("body", body)
	return root


static func _build_crab(_seed_id: int) -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_CRAB)
	var shell := _mat(Color(0.84, 0.24, 0.12), 0.52)
	var claw_m := _mat(Color(0.94, 0.36, 0.16), 0.46)
	var eye_m := _mat(Color(0.08, 0.08, 0.08), 0.25)

	# Domed oval carapace + eye stalks
	_add_ellipsoid(root, Vector3(0.22, 0.085, 0.17), Vector3(0.0, 0.13, 0.0), shell)
	_add_cyl(root, 0.014, 0.016, 0.07, Vector3(-0.09, 0.21, -0.12), shell)
	_add_cyl(root, 0.014, 0.016, 0.07, Vector3(0.09, 0.21, -0.12), shell)
	_add_ellipsoid(root, Vector3(0.022, 0.022, 0.022), Vector3(-0.09, 0.25, -0.12), eye_m)
	_add_ellipsoid(root, Vector3(0.022, 0.022, 0.022), Vector3(0.09, 0.25, -0.12), eye_m)

	var claws: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var cp := Node3D.new()
		cp.position = Vector3(side * 0.20, 0.14, -0.12)
		_add_ellipsoid(cp, Vector3(0.065, 0.05, 0.10), Vector3(side * 0.06, 0.01, -0.09), claw_m, Vector3(0.0, -side * 18.0, 0.0))
		root.add_child(cp)
		claws.append(cp)
		for li in range(3):
			_add_capsule(
				root,
				0.018,
				0.20,
				Vector3(side * 0.24, 0.08, -0.08 + float(li) * 0.085),
				shell,
				Vector3(0.0, 0.0, -side * 58.0),
			)
	root.set_meta("claws", claws)
	return root


static func _build_boar() -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_BOAR)
	var fur := _mat(Color(0.24, 0.17, 0.12), 0.88)
	var snout_m := _mat(Color(0.48, 0.33, 0.28), 0.78)
	var tusk := _mat(Color(0.94, 0.91, 0.82), 0.40)

	# Heavy barrel torso + sloped head + snout + curved ivory tusks
	_add_ellipsoid(root, Vector3(0.27, 0.25, 0.48), Vector3(0.0, 0.50, 0.05), fur)
	_add_ellipsoid(root, Vector3(0.20, 0.19, 0.23), Vector3(0.0, 0.53, -0.46), fur, Vector3(12.0, 0.0, 0.0))
	_add_cyl(root, 0.095, 0.115, 0.18, Vector3(0.0, 0.46, -0.69), snout_m, Vector3(82.0, 0.0, 0.0), 10)
	_add_ellipsoid(root, Vector3(0.035, 0.075, 0.025), Vector3(-0.14, 0.68, -0.40), fur, Vector3(-12.0, 0.0, 26.0))
	_add_ellipsoid(root, Vector3(0.035, 0.075, 0.025), Vector3(0.14, 0.68, -0.40), fur, Vector3(-12.0, 0.0, -26.0))
	_add_cyl(root, 0.005, 0.028, 0.16, Vector3(-0.12, 0.51, -0.68), tusk, Vector3(26.0, 0.0, 22.0), 8)
	_add_cyl(root, 0.005, 0.028, 0.16, Vector3(0.12, 0.51, -0.68), tusk, Vector3(26.0, 0.0, -22.0), 8)

	var legs: Array[Node3D] = []
	for offset in [Vector3(-0.17, 0.32, -0.26), Vector3(0.17, 0.32, -0.26), Vector3(-0.17, 0.32, 0.30), Vector3(0.17, 0.32, 0.30)]:
		var lp := Node3D.new()
		lp.position = offset
		_add_capsule(lp, 0.058, 0.34, Vector3(0.0, -0.15, 0.0), fur)
		root.add_child(lp)
		legs.append(lp)
	root.set_meta("legs", legs)
	return root


static func _build_goat() -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_GOAT)
	var coat := _mat(Color(0.78, 0.70, 0.56), 0.84)
	var dark := _mat(Color(0.32, 0.24, 0.17), 0.86)
	var horn := _mat(Color(0.44, 0.39, 0.31), 0.60)

	# Lean torso + arched neck + tapered head + beard + swept-back curved horns
	_add_ellipsoid(root, Vector3(0.21, 0.22, 0.43), Vector3(0.0, 0.62, 0.04), coat)
	_add_capsule(root, 0.10, 0.38, Vector3(0.0, 0.86, -0.34), coat, Vector3(24.0, 0.0, 0.0))
	_add_ellipsoid(root, Vector3(0.12, 0.12, 0.20), Vector3(0.0, 1.04, -0.48), coat, Vector3(14.0, 0.0, 0.0))
	_add_cyl(root, 0.035, 0.008, 0.16, Vector3(0.0, 0.90, -0.58), dark, Vector3(14.0, 0.0, 0.0), 8)
	_add_cyl(root, 0.012, 0.034, 0.30, Vector3(-0.08, 1.22, -0.40), horn, Vector3(-42.0, 0.0, 14.0), 8)
	_add_cyl(root, 0.012, 0.034, 0.30, Vector3(0.08, 1.22, -0.40), horn, Vector3(-42.0, 0.0, -14.0), 8)

	var legs: Array[Node3D] = []
	for offset in [Vector3(-0.14, 0.44, -0.25), Vector3(0.14, 0.44, -0.25), Vector3(-0.14, 0.44, 0.28), Vector3(0.14, 0.44, 0.28)]:
		var lp := Node3D.new()
		lp.position = offset
		_add_capsule(lp, 0.044, 0.46, Vector3(0.0, -0.22, 0.0), dark)
		root.add_child(lp)
		legs.append(lp)
	root.set_meta("legs", legs)
	return root


static func _build_parrot(seed_id: int) -> Node3D:
	var root := Node3D.new()
	root.set_meta("actor_kind", ENTITY_PARROT)
	var red := _mat(Color(0.90, 0.16, 0.14) if seed_id % 2 == 0 else Color(0.14, 0.64, 0.26), 0.68)
	var wing_m := _mat(Color(0.12, 0.44, 0.86), 0.64)
	var gold := _mat(Color(0.96, 0.80, 0.16), 0.64)
	var beak := _mat(Color(0.18, 0.16, 0.14), 0.42)

	var body := Node3D.new()
	_add_ellipsoid(body, Vector3(0.095, 0.12, 0.16), Vector3(0.0, 0.18, 0.0), red)
	_add_ellipsoid(body, Vector3(0.082, 0.085, 0.085), Vector3(0.0, 0.32, -0.10), red)
	_add_prism(body, Vector3(0.055, 0.085, 0.09), Vector3(0.0, 0.30, -0.20), beak, Vector3(-70.0, 0.0, 0.0))
	_add_ellipsoid(body, Vector3(0.045, 0.02, 0.20), Vector3(0.0, 0.10, 0.28), wing_m, Vector3(-16.0, 0.0, 0.0))
	_add_ellipsoid(body, Vector3(0.075, 0.03, 0.11), Vector3(0.0, 0.21, 0.03), gold)

	var wing_l := Node3D.new()
	wing_l.position = Vector3(-0.09, 0.22, 0.0)
	_add_ellipsoid(wing_l, Vector3(0.17, 0.02, 0.11), Vector3(-0.15, 0.0, 0.02), wing_m)
	body.add_child(wing_l)

	var wing_r := Node3D.new()
	wing_r.position = Vector3(0.09, 0.22, 0.0)
	_add_ellipsoid(wing_r, Vector3(0.17, 0.02, 0.11), Vector3(0.15, 0.0, 0.02), wing_m)
	body.add_child(wing_r)

	root.add_child(body)
	root.set_meta("wings", [wing_l, wing_r])
	return root


static func carcass_y_offset(kind: int) -> float:
	match kind:
		ENTITY_BOAR:
			return -0.22
		ENTITY_GOAT:
			return -0.34
		ENTITY_FISH:
			return -0.08
		ENTITY_CRAB:
			return 0.04
		ENTITY_PARROT:
			return -0.06
		_:
			return -0.15


static func set_actor_carcass(actor: Node3D, is_carcass: bool, kind: int) -> void:
	actor.set_meta("is_carcass", is_carcass)
	if is_carcass:
		# Tip hunted animal onto its side (or belly-up for crabs) on the sand/jungle floor.
		actor.rotation.z = PI * 0.92 if kind == ENTITY_CRAB else PI * 0.47
		actor.rotation.x = 0.08
	else:
		actor.rotation.z = 0.0
		actor.rotation.x = 0.0


static func animate_actor(
	actor: Node3D,
	kind: int,
	delta: float,
	vel: Vector3,
	weapon_id: int,
	action_timer: float,
	pirate_models: GDScript,
	seed_id: int = 0,
) -> void:
	if bool(actor.get_meta("is_carcass", false)):
		if actor.has_meta("legs"):
			for leg in actor.get_meta("legs"):
				(leg as Node3D).rotation.x = 0.18
		if actor.has_meta("wings"):
			var cwings: Array = actor.get_meta("wings")
			if cwings.size() >= 2:
				(cwings[0] as Node3D).rotation.z = 0.15
				(cwings[1] as Node3D).rotation.z = -0.15
		return

	var phase := float(actor.get_meta("anim_phase", float(seed_id) * 0.7)) + delta * (3.2 + Vector2(vel.x, vel.z).length() * 1.9)
	actor.set_meta("anim_phase", phase)
	var speed := Vector2(vel.x, vel.z).length()

	if pirate_models != null and actor.has_meta("skeleton"):
		var mount: Node3D = pirate_models.call("get_weapon_mount", actor)
		var shown_w: int = int(actor.get_meta("shown_weapon", -1))
		if mount != null and shown_w != weapon_id:
			attach_held_item(mount, weapon_id, false, pirate_models)
			actor.set_meta("shown_weapon", weapon_id)

		var w_idx := 1 if weapon_id in [ITEM_CUTLASS, ITEM_TOOL] else 0
		var fire_t := action_timer if weapon_id == ITEM_FLINTLOCK else 0.0
		var slash_t := action_timer if weapon_id != ITEM_FLINTLOCK else 0.0
		var local_vel := actor.global_transform.basis.inverse() * vel
		pirate_models.call(
			"drive_avatar_animation",
			actor,
			delta,
			local_vel,
			false,
			false,
			0.0,
			w_idx,
			fire_t,
			slash_t,
			true,
		)
		return

	if actor.has_meta("legs"):
		var legs: Array = actor.get_meta("legs")
		var swing := sin(phase * 2.1) * clampf(speed * 0.22, 0.0, 0.65)
		for i in range(legs.size()):
			var leg: Node3D = legs[i]
			var sign_dir := 1.0 if (i % 2 == 0) else -1.0
			leg.rotation.x = swing * sign_dir

	if kind == ENTITY_NATIVE and actor.has_meta("spear_arm"):
		var sa: Node3D = actor.get_meta("spear_arm")
		var thrust := sin(clampf(1.0 - action_timer / 0.38, 0.0, 1.0) * PI) * 0.85 if action_timer > 0.0 else 0.0
		sa.rotation.x = -thrust + sin(phase) * 0.08
	elif kind == ENTITY_LADY_NPC:
		if actor.has_meta("skirt"):
			var sk: Node3D = actor.get_meta("skirt")
			sk.rotation.z = sin(phase * 0.8) * clampf(0.02 + speed * 0.02, 0.02, 0.07)
		if actor.has_meta("fan_arm"):
			var fa: Node3D = actor.get_meta("fan_arm")
			fa.rotation.z = sin(phase * 1.4) * 0.16
	elif kind == ENTITY_FISH and actor.has_meta("tail"):
		var tail: Node3D = actor.get_meta("tail")
		tail.rotation.y = sin(phase * 2.8) * 0.45
	elif kind == ENTITY_CRAB and actor.has_meta("claws"):
		var claws: Array = actor.get_meta("claws")
		if claws.size() >= 2:
			(claws[0] as Node3D).rotation.x = sin(phase * 2.0) * 0.20
			(claws[1] as Node3D).rotation.x = -sin(phase * 2.0) * 0.20
	elif kind == ENTITY_PARROT and actor.has_meta("wings"):
		var wings: Array = actor.get_meta("wings")
		var flap := sin(phase * 4.2) * 0.58
		if wings.size() >= 2:
			(wings[0] as Node3D).rotation.z = flap
			(wings[1] as Node3D).rotation.z = -flap


## Pirate hands: authored glove, cuff and sleeve mesh (the FPS cutlass hand, mirrored for the left), kept across item swaps.
static func build_first_person_hands() -> Node3D:
	var hands := Node3D.new()
	hands.name = "PirateHands"
	hands.set_meta("fp_hands", true)
	var source := FP_HAND_SCENE.instantiate()
	var hand_mesh := source.find_child("Right_HandArm", true, false) as MeshInstance3D
	if hand_mesh == null or hand_mesh.mesh == null:
		push_error("Pirate hand mesh Right_HandArm missing in weapon_cutlass.glb")
		source.free()
		return hands
	# Right hand only: the left fist is never shown.
	var pivot := Node3D.new()
	pivot.rotation_degrees = Vector3(FP_GRIP_TILT.x, 0.0, FP_GRIP_TILT.z)
	pivot.scale = Vector3.ONE * FP_HAND_SCALE
	hands.add_child(pivot)
	var arm := MeshInstance3D.new()
	arm.mesh = hand_mesh.mesh
	arm.position = -FP_FIST_CENTER
	pivot.add_child(arm)
	source.free()
	return hands


static func attach_held_item(
	mount: Node3D,
	item_id: int,
	first_person: bool,
	pirate_models: GDScript,
	block_materials: Dictionary = {},
) -> void:
	var hands: Node = null
	for c in mount.get_children():
		if c.has_meta("fp_hands"):
			hands = c
			continue
		mount.remove_child(c)
		c.queue_free()

	if hands != null:
		hands.visible = true
	if item_id <= 0:
		return

	var weapon_idx := 1 if item_id == ITEM_CUTLASS else (0 if item_id == ITEM_FLINTLOCK else -1)
	if weapon_idx >= 0 and pirate_models != null:
		# The weapon models carry their own hands and the loader frees every mount child, so park ours.
		if hands != null:
			mount.remove_child(hands)
		pirate_models.call("attach_weapon_mesh", mount, weapon_idx, first_person, 0, 0)
		if hands != null:
			hands.visible = false
			mount.add_child(hands)
		return

	var holder := Node3D.new()
	var sc := 1.0 if first_person else 0.85
	holder.scale = Vector3.ONE * sc
	mount.add_child(holder)

	var wood := _mat(Color(0.46, 0.30, 0.16), 0.76)
	var iron := _mat(Color(0.26, 0.28, 0.31), 0.38, 0.85)
	var brass := _mat(Color(0.84, 0.66, 0.26), 0.32, 0.85)

	if item_id == ITEM_CUTLASS:
		_add_cyl(holder, 0.020, 0.022, 0.16, Vector3(0.0, -0.04, 0.06), wood)
		_add_ellipsoid(holder, Vector3(0.045, 0.03, 0.065), Vector3(0.0, 0.04, 0.02), brass)
		_add_prism(holder, Vector3(0.018, 0.055, 0.62), Vector3(0.0, 0.08, -0.30), iron)
	elif item_id == ITEM_FLINTLOCK:
		_add_capsule(holder, 0.028, 0.18, Vector3(0.0, -0.05, 0.06), wood, Vector3(-58.0, 0.0, 0.0))
		_add_cyl(holder, 0.020, 0.025, 0.34, Vector3(0.0, 0.03, -0.14), iron, Vector3(90.0, 0.0, 0.0))
	elif item_id == ITEM_TOOL:
		# Salvage boarding hatchet / pickaxe
		_add_cyl(holder, 0.020, 0.024, 0.56, Vector3(0.0, 0.06, -0.10), wood, Vector3(68.0, 0.0, 0.0))
		_add_prism(holder, Vector3(0.032, 0.18, 0.14), Vector3(0.0, 0.16, -0.32), iron, Vector3(22.0, 0.0, 0.0))
		_add_cyl(holder, 0.004, 0.024, 0.16, Vector3(0.0, 0.16, -0.16), iron, Vector3(-68.0, 0.0, 0.0), 6)
	elif item_id == ITEM_SHOVEL:
		# Shaft upright through the fist, blade raised and facing the camera.
		holder.rotation_degrees = FP_GRIP_TILT
		_add_cyl(holder, 0.018, 0.022, 0.66, Vector3(0.0, 0.31, 0.0), wood)
		_add_box(holder, Vector3(0.15, 0.24, 0.02), Vector3(0.0, 0.76, 0.0), iron, Vector3(-8.0, 0.0, 0.0))
		_add_box(holder, Vector3(0.05, 0.04, 0.05), Vector3(0.0, 0.62, 0.0), brass)
	elif item_id == ITEM_PICKAXE:
		# Shaft upright through the fist, double-pointed head across the top.
		holder.rotation_degrees = FP_GRIP_TILT
		_add_cyl(holder, 0.018, 0.022, 0.64, Vector3(0.0, 0.30, 0.0), wood)
		_add_cyl(holder, 0.004, 0.030, 0.17, Vector3(-0.10, 0.64, 0.0), iron, Vector3(0.0, 0.0, 90.0), 8)
		_add_cyl(holder, 0.004, 0.030, 0.17, Vector3(0.10, 0.64, 0.0), iron, Vector3(0.0, 0.0, -90.0), 8)
		_add_box(holder, Vector3(0.05, 0.05, 0.05), Vector3(0.0, 0.64, 0.0), brass)
	elif item_id == ITEM_PROVISIONS or item_id == 14:
		# Husked coconut & brass rum flask
		var coco := _mat(Color(0.42, 0.28, 0.14), 0.84)
		_add_ellipsoid(holder, Vector3(0.095, 0.11, 0.095), Vector3(0.0, 0.02, -0.14), coco)
		_add_cyl(holder, 0.024, 0.028, 0.05, Vector3(0.0, 0.13, -0.14), brass)
	else:
		# Natural 3D material/carpentry prop in hand (no Minecraft cube)
		var mat_key: String = NassauMaterials._block_id_to_preview_key(item_id)
		var bmat: Material = block_materials.get(mat_key, wood)
		match item_id:
			3, 5: # Timber log / palisade post
				_add_cyl(holder, 0.065, 0.072, 0.44, Vector3(0.0, 0.03, -0.18), bmat, Vector3(72.0, 18.0, 0.0), 10)
			10: # Chamfered ship planks
				_add_box(holder, Vector3(0.11, 0.03, 0.42), Vector3(-0.04, 0.02, -0.18), bmat, Vector3(14.0, 16.0, 6.0))
				_add_box(holder, Vector3(0.11, 0.03, 0.40), Vector3(0.05, 0.05, -0.17), bmat, Vector3(14.0, 22.0, -4.0))
			9, 15: # Bundled palm fronds / thatch sheaf
				_add_cyl(holder, 0.05, 0.09, 0.42, Vector3(0.0, 0.03, -0.18), bmat, Vector3(68.0, 14.0, 0.0), 8)
			16: # Rolled sailcloth bolt
				_add_cyl(holder, 0.055, 0.055, 0.46, Vector3(0.0, 0.03, -0.18), bmat, Vector3(12.0, 24.0, 78.0), 12)
			11: # Pitch torch
				var flame_mat: Material = block_materials.get("torch_flame", bmat)
				_add_cyl(holder, 0.022, 0.018, 0.42, Vector3(0.0, 0.06, -0.14), wood, Vector3(24.0, 0.0, 0.0), 8)
				_add_ellipsoid(holder, Vector3(0.045, 0.065, 0.045), Vector3(0.0, 0.24, -0.22), flame_mat)
			6, 17, 18: # Carpenter's mallet + brass fitting for deployable structures
				_add_cyl(holder, 0.018, 0.022, 0.38, Vector3(0.0, 0.04, -0.12), wood, Vector3(64.0, 0.0, 0.0), 8)
				_add_cyl(holder, 0.052, 0.052, 0.15, Vector3(0.0, 0.14, -0.28), bmat, Vector3(0.0, 18.0, 90.0), 10)
			_: # Irregular faceted rock / coral / soil clod (low-segment rock polyhedron)
				_add_ellipsoid(holder, Vector3(0.11, 0.09, 0.12), Vector3(0.0, 0.02, -0.18), bmat, Vector3(16.0, 28.0, 8.0), 7, 4)


## Builds an 18th-century anchored pirate brigantine/sloop for Second Nassau harbor progression.
static func build_anchored_ship(slot_idx: int, block_mats: Dictionary) -> Node3D:
	var ship := Node3D.new()
	ship.name = "PirateShip_%d" % slot_idx

	var hull_mat: Material = block_mats.get("fort", _mat(Color(0.32, 0.20, 0.11), 0.80))
	var deck_mat: Material = block_mats.get("deck", _mat(Color(0.50, 0.34, 0.20), 0.74))
	var spar_mat: Material = block_mats.get("palm", _mat(Color(0.48, 0.33, 0.18), 0.72))
	var sail_mat: Material = block_mats.get("sail", _mat(Color(0.92, 0.88, 0.78), 0.82))
	var gold_mat: Material = block_mats.get("gold", _mat(Color(0.90, 0.74, 0.24), 0.34, 0.76))
	var iron_mat: Material = block_mats.get("iron", _mat(Color(0.18, 0.19, 0.21), 0.45, 0.85))
	var flag_mat := _mat(Color(0.08, 0.08, 0.09), 0.86)
	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color(1.0, 0.82, 0.40)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(1.0, 0.64, 0.20)
	lantern_mat.emission_energy_multiplier = 2.4

	# Rounded galleon bilge hull, planked weather deck, curved gunwales & quarterdeck
	_add_ellipsoid(ship, Vector3(3.2, 2.1, 9.6), Vector3(0.0, 1.15, -0.2), hull_mat, Vector3.ZERO, 16, 8)
	_add_box(ship, Vector3(5.6, 0.24, 15.6), Vector3(0.0, 2.45, 0.0), deck_mat)
	_add_box(ship, Vector3(0.30, 0.88, 14.8), Vector3(-2.9, 2.90, 0.2), hull_mat)
	_add_box(ship, Vector3(0.30, 0.88, 14.8), Vector3(2.9, 2.90, 0.2), hull_mat)

	# Stern captain's cabin with sloped transom, brass trim & glowing stern lanterns
	_add_box(ship, Vector3(5.4, 2.1, 4.6), Vector3(0.0, 3.45, 6.1), hull_mat, Vector3(-4.0, 0.0, 0.0))
	_add_box(ship, Vector3(5.7, 0.22, 4.9), Vector3(0.0, 4.58, 6.1), deck_mat)
	_add_cyl(ship, 0.09, 0.09, 4.6, Vector3(0.0, 4.35, 8.48), gold_mat, Vector3(0.0, 0.0, 90.0))
	for wx in [-1.35, 0.0, 1.35]:
		_add_ellipsoid(ship, Vector3(0.30, 0.36, 0.10), Vector3(wx, 3.55, 8.46), lantern_mat)

	# Cutwater prow + tapered bowsprit
	_add_prism(ship, Vector3(3.6, 2.2, 3.8), Vector3(0.0, 1.95, -9.2), hull_mat, Vector3(-90.0, 0.0, 0.0))
	_add_cyl(ship, 0.12, 0.24, 6.6, Vector3(0.0, 3.25, -12.1), spar_mat, Vector3(72.0, 0.0, 0.0))

	# Foremast & Mainmast + yards + billowed curved canvas sails
	for m_cfg in [
		{"z": -3.6, "h": 12.5, "yw": 6.8},
		{"z": 2.0, "h": 14.2, "yw": 7.6},
	]:
		var mz: float = m_cfg["z"]
		var mh: float = m_cfg["h"]
		var yw: float = m_cfg["yw"]
		_add_cyl(ship, 0.16, 0.30, mh, Vector3(0.0, 2.4 + mh * 0.5, mz), spar_mat)
		_add_cyl(ship, 0.10, 0.10, yw, Vector3(0.0, 2.4 + mh * 0.58, mz), spar_mat, Vector3(0.0, 0.0, 90.0))
		_add_cyl(ship, 0.08, 0.08, yw * 0.82, Vector3(0.0, 2.4 + mh * 0.84, mz), spar_mat, Vector3(0.0, 0.0, 90.0))
		_add_ellipsoid(ship, Vector3(yw * 0.46, mh * 0.14, 0.42), Vector3(0.0, 2.4 + mh * 0.45, mz - 0.30), sail_mat)
		_add_ellipsoid(ship, Vector3(yw * 0.38, mh * 0.11, 0.34), Vector3(0.0, 2.4 + mh * 0.73, mz - 0.24), sail_mat)

	# Pennant Jolly Roger at mainmast peak
	_add_prism(ship, Vector3(0.06, 2.2, 0.95), Vector3(0.0, 16.4, 3.1), flag_mat, Vector3(90.0, 0.0, 0.0))
	_add_ellipsoid(ship, Vector3(0.07, 0.18, 0.18), Vector3(0.0, 16.42, 2.65), sail_mat)

	# Broadside deck cannons
	var cannon_scene: PackedScene = null
	if ResourceLoader.exists(SHIP_CANNON_GLB):
		var res := ResourceLoader.load(SHIP_CANNON_GLB)
		if res is PackedScene:
			cannon_scene = res as PackedScene

	for cz in [-4.5, -1.2, 2.2]:
		for side in [-1.0, 1.0]:
			if cannon_scene != null:
				var inst := cannon_scene.instantiate() as Node3D
				if inst != null:
					inst.position = Vector3(side * 2.35, 2.55, cz)
					inst.rotation_degrees = Vector3(0.0, 90.0 if side > 0.0 else -90.0, 0.0)
					inst.scale = Vector3.ONE * 0.65
					ship.add_child(inst)
					continue
			_add_cyl(ship, 0.14, 0.18, 1.4, Vector3(side * 2.6, 2.85, cz), iron_mat, Vector3(0.0, 0.0, 90.0))

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 4.8, 6.2)
	light.light_color = Color(1.0, 0.76, 0.36)
	light.light_energy = 2.0
	light.omni_range = 18.0
	ship.add_child(light)

	return ship
