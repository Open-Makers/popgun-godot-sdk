extends RefCounted
class_name BlacktideModels

## 6 original 18th-century pirate crew characters + detailed PBR Flintlock / Cutlass / Blunderbuss.
## 100% original Open Makers geometry and procedural PBR materials (zero third-party assets).

const BlacktideAssets := preload("res://addons/popgun/games/fps/blacktide_assets.gd")

const CHARACTERS := [
	{
		"name": "Capt. Ironwake",
		"role": "Galleon Commander",
		"coat": Color(0.11, 0.16, 0.27),
		"waistcoat": Color(0.38, 0.22, 0.11),
		"sash": Color(0.66, 0.14, 0.16),
		"trim": Color(0.88, 0.68, 0.24),
		"skin": Color(0.82, 0.65, 0.52),
		"hair": Color(0.16, 0.13, 0.11),
		"hat": "tricorn",
		"beard": "full",
		"eyepatch": true,
		"accent": Color(0.74, 0.16, 0.18),
	},
	{
		"name": "Anne Redhand",
		"role": "Boarding Master",
		"coat": Color(0.46, 0.12, 0.15),
		"waistcoat": Color(0.30, 0.17, 0.10),
		"sash": Color(0.70, 0.11, 0.14),
		"trim": Color(0.90, 0.76, 0.42),
		"skin": Color(0.88, 0.72, 0.60),
		"hair": Color(0.42, 0.16, 0.09),
		"hat": "bandana",
		"beard": "none",
		"eyepatch": false,
		"accent": Color(0.16, 0.16, 0.20),
	},
	{
		"name": "Boatswain Flint",
		"role": "Deck Striker",
		"coat": Color(0.21, 0.28, 0.20),
		"waistcoat": Color(0.42, 0.27, 0.14),
		"sash": Color(0.74, 0.36, 0.12),
		"trim": Color(0.72, 0.54, 0.28),
		"skin": Color(0.68, 0.48, 0.34),
		"hair": Color(0.12, 0.10, 0.09),
		"hat": "cap",
		"beard": "mustache",
		"eyepatch": false,
		"accent": Color(0.84, 0.56, 0.16),
	},
	{
		"name": "Quartermaster Vale",
		"role": "Duelist",
		"coat": Color(0.18, 0.15, 0.24),
		"waistcoat": Color(0.23, 0.22, 0.27),
		"sash": Color(0.14, 0.44, 0.52),
		"trim": Color(0.82, 0.84, 0.90),
		"skin": Color(0.78, 0.61, 0.49),
		"hair": Color(0.24, 0.18, 0.13),
		"hat": "plumed",
		"beard": "goatee",
		"eyepatch": false,
		"accent": Color(0.20, 0.56, 0.64),
	},
	{
		"name": "Gunner Graves",
		"role": "Cannoneer",
		"coat": Color(0.32, 0.20, 0.12),
		"waistcoat": Color(0.36, 0.15, 0.11),
		"sash": Color(0.68, 0.20, 0.11),
		"trim": Color(0.78, 0.56, 0.24),
		"skin": Color(0.46, 0.31, 0.21),
		"hair": Color(0.08, 0.07, 0.07),
		"hat": "bandana",
		"beard": "full",
		"eyepatch": true,
		"accent": Color(0.82, 0.34, 0.12),
	},
	{
		"name": "Navigator Soren",
		"role": "Marksman",
		"coat": Color(0.12, 0.28, 0.32),
		"waistcoat": Color(0.44, 0.29, 0.16),
		"sash": Color(0.68, 0.48, 0.16),
		"trim": Color(0.88, 0.74, 0.36),
		"skin": Color(0.85, 0.69, 0.57),
		"hair": Color(0.58, 0.44, 0.26),
		"hat": "tricorn",
		"beard": "goatee",
		"eyepatch": false,
		"accent": Color(0.90, 0.76, 0.32),
	},
]

const WEAPON_NAMES := [
	"Flintlock Pistol",
	"Boarding Cutlass",
	"Brass Blunderbuss",
]


const FP_BLUNDERBUSS_YAW := 0.24
const MODELS_DIR := "res://addons/popgun/games/fps/models/"
const UPPER_ARM_BONES: Array[String] = [
	"UpperArm_L", "Forearm_L", "Hand_L",
	"UpperArm_R", "Forearm_R", "Hand_R",
]
const PITCH_BONE_SHARES := {
	"Spine": 0.20,
	"Chest": 0.35,
	"Head": 0.35,
}
const LOOP_ANIMS: Array[String] = [
	"idle", "walk", "run", "walk_back", "strafe_l", "strafe_r",
	"crouch_idle", "crouch_walk", "jump",
]
const ONESHOT_ANIMS: Array[String] = [
	"fire", "slash", "slash_2", "slash_3", "death", "pose_cutlass", "pose_blunderbuss",
]
const MOVING_LOCO_CLIPS: Array[String] = [
	"walk", "run", "walk_back", "strafe_l", "strafe_r", "crouch_walk",
]
const STANDING_LOCO_CLIPS: Array[String] = [
	"walk", "run", "walk_back", "strafe_l", "strafe_r",
]
const OVERLAY_ANIMS: Array[String] = [
	"pose_cutlass", "pose_blunderbuss", "fire", "slash", "slash_2", "slash_3",
]
const SLASH_CLIP_NAMES: Array[String] = [
	"slash", "slash_2", "slash_3",
]

static var _glb_scene_cache: Dictionary = {}
static var _glb_bytes_cache: Dictionary = {}
static var _cached_aux_mats: Dictionary = {}


static func instantiate_glb(filename: String) -> Node3D:
	var path := MODELS_DIR + filename
	if _glb_scene_cache.has(path):
		var cached_scene: PackedScene = _glb_scene_cache[path] as PackedScene
		if cached_scene != null:
			var inst := cached_scene.instantiate()
			if inst is Node3D:
				return inst as Node3D
	elif ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path)
		if loaded is PackedScene:
			var ps := loaded as PackedScene
			_glb_scene_cache[path] = ps
			var inst := ps.instantiate()
			if inst is Node3D:
				return inst as Node3D

	var bytes: PackedByteArray
	if _glb_bytes_cache.has(path):
		bytes = _glb_bytes_cache[path]
	else:
		if not FileAccess.file_exists(path):
			push_warning("BlacktideModels: missing GLB %s" % path)
			return Node3D.new()
		bytes = FileAccess.get_file_as_bytes(path)
		_glb_bytes_cache[path] = bytes
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_warning("BlacktideModels: failed to parse %s (%d)" % [path, err])
		return Node3D.new()
	var scene := doc.generate_scene(state)
	if scene is Node3D:
		_convert_importer_meshes(scene)
		return scene as Node3D
	var wrapper := Node3D.new()
	if scene != null:
		_convert_importer_meshes(scene)
		wrapper.add_child(scene)
	return wrapper


static func _convert_importer_meshes(node: Node) -> void:
	for child in node.get_children():
		_convert_importer_meshes(child)
	if node.get_class() == "ImporterMeshInstance3D":
		var n3d := node as Node3D
		var imp_mesh: Object = node.get("mesh")
		var real_mi := MeshInstance3D.new()
		real_mi.name = n3d.name
		real_mi.transform = n3d.transform
		real_mi.visible = n3d.visible
		if imp_mesh != null and imp_mesh.has_method("get_mesh"):
			real_mi.mesh = imp_mesh.call("get_mesh")
		var sk: Variant = node.get("skin")
		if sk is Skin:
			real_mi.skin = sk
		var sk_path: Variant = node.get("skeleton_path")
		if sk_path is NodePath:
			real_mi.skeleton = sk_path
		node.replace_by(real_mi)
		node.free()


static func _instantiate_glb(filename: String) -> Node3D:
	return instantiate_glb(filename)


static func apply_surface_materials(node: Node, overrides: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				var smat := mesh.surface_get_material(s)
				if smat != null and overrides.has(smat.resource_name):
					mi.set_surface_override_material(s, overrides[smat.resource_name])
	for child in node.get_children():
		apply_surface_materials(child, overrides)


static func resolve_coat_color(char_idx: int, team: int) -> Color:
	var idx := clampi(char_idx, 0, CHARACTERS.size() - 1)
	var base_coat: Color = CHARACTERS[idx]["coat"]
	if team == 1:
		return Color(0.08, 0.22, 0.48).lerp(base_coat, 0.18)
	if team == 2:
		return Color(0.56, 0.10, 0.12).lerp(base_coat, 0.18)
	return base_coat


static func resolve_sash_color(char_idx: int, team: int, is_bot: bool) -> Color:
	var idx := clampi(char_idx, 0, CHARACTERS.size() - 1)
	var base_sash: Color = CHARACTERS[idx].get("sash", CHARACTERS[idx]["trim"])
	if team == 1:
		return Color(0.20, 0.56, 0.92).lerp(base_sash, 0.18)
	if team == 2:
		return Color(0.90, 0.24, 0.18).lerp(base_sash, 0.18)
	return Color(0.76, 0.20, 0.16) if is_bot else base_sash


static func build_pirate_avatar(character_idx: int = 0, team: int = 0, is_bot: bool = false) -> Node3D:
	var idx := clampi(character_idx, 0, CHARACTERS.size() - 1)
	var spec: Dictionary = CHARACTERS[idx]
	var coat_color := resolve_coat_color(idx, team)
	var sash_color := resolve_sash_color(idx, team, is_bot)

	var root := Node3D.new()
	root.set_meta("character", idx)
	root.set_meta("team", team)

	var glb := _instantiate_glb("pirate_crew.glb")
	glb.name = "PirateModel"
	root.add_child(glb)

	const IRIS_COLORS: Array[Color] = [
		Color(0.36, 0.24, 0.12),
		Color(0.24, 0.42, 0.34),
		Color(0.28, 0.19, 0.11),
		Color(0.22, 0.34, 0.46),
		Color(0.46, 0.32, 0.14),
		Color(0.38, 0.48, 0.44),
	]
	var skin_col: Color = spec["skin"]
	var lip_col := Color(
		clampf(skin_col.r * 0.78 + 0.08, 0.0, 1.0),
		clampf(skin_col.g * 0.58, 0.0, 1.0),
		clampf(skin_col.b * 0.56, 0.0, 1.0)
	)
	var trim_col: Color = spec["trim"]
	var waistcoat_col: Color = spec.get("waistcoat", Color(0.36, 0.22, 0.12))
	var trim_gold_mat := BlacktideAssets.get_carved_relief(
		"trim_bullion_%d" % idx,
		trim_col,
		trim_col.darkened(0.56),
		0.28,
		0.88,
		Vector3(3.4, 3.4, 3.4),
		false
	)
	var brass_mat := BlacktideAssets.get_metal("trim_brass_%d" % idx, trim_col, 0.26, 0.91, Vector3(2.2, 2.2, 2.2), false)
	var mat_overrides := {
		"Mat_Coat": BlacktideAssets.get_fabric("coat_uv_%d_t%d" % [idx, team], coat_color, 0.80, Vector3(2.4, 2.4, 2.4), false, true),
		"Mat_Waistcoat": BlacktideAssets.get_brocade_leather("waistcoat_%d" % idx, waistcoat_col),
		"Mat_BeltRope": BlacktideAssets.get_rope("pirate_belt_rope", Color(0.64, 0.51, 0.33), 0.86, Vector3(3.2, 3.2, 3.2), false),
		"Mat_Brass": brass_mat,
		"Mat_Gold": trim_gold_mat,
		"Mat_Steel": BlacktideAssets.get_etched_steel("pirate_steel", Color(0.66, 0.70, 0.76), 0.26),
		"Mat_Wood": BlacktideAssets.get_gunstock_walnut("holster_walnut", Color(0.28, 0.15, 0.08)),
		"Mat_Leather": BlacktideAssets.get_leather(Color(0.15, 0.085, 0.048)),
		"Mat_Skin": BlacktideAssets.get_skin("skin_%d" % idx, skin_col, 0.54, Vector3(3.0, 3.0, 3.0)),
		"Mat_Lips": _lip_mat("lips_%d" % idx, lip_col),
		"Mat_Hair": BlacktideAssets.get_hair_strands("hair_%d" % idx, spec["hair"]),
		"Mat_Pants": BlacktideAssets.get_fabric("trouser_uv", Color(0.14, 0.12, 0.11), 0.62, Vector3(2.8, 2.8, 2.8), false, false),
		"Mat_Sash": BlacktideAssets.get_silk_damask("sash_uv_%d_t%d_%d" % [idx, team, 1 if is_bot else 0], sash_color, true),
		"Mat_Shirt": BlacktideAssets.get_fabric("linen_shirt_uv", Color(0.90, 0.85, 0.76), 0.84, Vector3(3.0, 3.0, 3.0), false, false),
		"Mat_Eye": BlacktideAssets.get_eye(),
		"Mat_EyeWhite": _wet_mat("eye_white", Color(0.92, 0.90, 0.86), 0.16),
		"Mat_EyeIris": _wet_mat("eye_iris_%d" % idx, IRIS_COLORS[idx % IRIS_COLORS.size()], 0.10),
		"Mat_EyePupil": _wet_mat("eye_pupil", Color(0.02, 0.02, 0.03), 0.06),
	}

	var hat_style: String = str(spec.get("hat", "tricorn"))
	var beard_style: String = str(spec.get("beard", "none"))
	var has_eyepatch: bool = bool(spec.get("eyepatch", false))
	_customize_pirate_tree(glb, mat_overrides, hat_style, beard_style, has_eyepatch)

	var anim_player := _find_anim_player(glb)
	if anim_player != null:
		for loop_name: String in LOOP_ANIMS:
			if anim_player.has_animation(loop_name):
				anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
		for oneshot_name: String in ONESHOT_ANIMS:
			if anim_player.has_animation(oneshot_name):
				anim_player.get_animation(oneshot_name).loop_mode = Animation.LOOP_NONE
		if anim_player.has_animation("idle"):
			anim_player.play("idle")
		root.set_meta("anim_player", anim_player)

	var skel := _find_skeleton(glb)
	if skel != null:
		root.set_meta("skeleton", skel)
	var w_mount := Node3D.new()
	w_mount.name = "WeaponMount"
	if skel != null and skel.find_bone("Hand_R") != -1:
		var hand_att := BoneAttachment3D.new()
		hand_att.bone_name = "Hand_R"
		skel.add_child(hand_att)
		w_mount.position = Vector3(0.0, 0.05, 0.01)
		w_mount.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		hand_att.add_child(w_mount)
		root.set_meta("weapon_mount", w_mount)
	else:
		w_mount.position = Vector3(0.30, 1.15, -0.36)
		root.add_child(w_mount)
		root.set_meta("weapon_mount", w_mount)

	attach_weapon_mesh(w_mount, 0, false, idx, team)

	if is_bot:
		var pip := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.038
		sm.height = 0.076
		pip.mesh = sm
		pip.material_override = mat_overrides["Mat_Sash"]
		pip.position = Vector3(0.0, 2.02, 0.0)
		root.add_child(pip)
		root.set_meta("bot_pip", pip)

	return root


static func get_weapon_mount(avatar: Node3D) -> Node3D:
	if avatar.has_meta("weapon_mount"):
		var m: Variant = avatar.get_meta("weapon_mount")
		if m is Node3D and is_instance_valid(m):
			return m as Node3D
	return avatar.get_node_or_null("WeaponMount")


static func drive_avatar_animation(
	avatar: Node3D,
	delta: float,
	local_vel: Vector3,
	airborne: bool,
	crouched: bool,
	pitch: float,
	weapon: int,
	fire_timer: float,
	slash_timer: float,
	alive: bool,
	shot_retrigger: bool = false,
	slash_step: int = 0
) -> float:
	var _retrigger := shot_retrigger
	var wm := get_weapon_mount(avatar)
	if wm != null:
		wm.visible = alive
	if avatar.has_meta("bot_pip"):
		var pip: Node3D = avatar.get_meta("bot_pip") as Node3D
		if pip != null and is_instance_valid(pip):
			var pip_y := 1.46 if crouched else 2.02
			pip.position.y = lerpf(pip.position.y, pip_y, 1.0 - exp(-delta * 16.0))
	if not avatar.has_meta("anim_player"):
		return -1.0
	var ap: AnimationPlayer = avatar.get_meta("anim_player") as AnimationPlayer
	if ap == null or not is_instance_valid(ap):
		return -1.0

	if ap.callback_mode_process != AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	var fwd_v := -local_vel.z
	var right_v := local_vel.x
	var horiz_speed := Vector2(local_vel.x, local_vel.z).length()
	var prev_clip := str(avatar.get_meta("loco_clip", "idle"))

	var target := "idle"
	var speed_scale := 1.0
	var blend := 0.18

	if not alive and ap.has_animation("death"):
		target = "death"
		speed_scale = 1.0
		blend = 0.10
	elif airborne and ap.has_animation("jump"):
		target = "jump"
		speed_scale = 1.0
		blend = 0.12
	elif crouched:
		var crouch_thresh := 0.22 if prev_clip == "crouch_walk" else 0.28
		if horiz_speed > crouch_thresh:
			target = "crouch_walk"
			speed_scale = clampf(horiz_speed / 2.45, 0.50, 1.15)
		else:
			target = "crouch_idle"
			speed_scale = 1.0
		blend = 0.16
	else:
		var move_thresh := 0.24 if (prev_clip in STANDING_LOCO_CLIPS) else 0.32
		if horiz_speed > move_thresh:
			var strafe_bias := 0.92 if (prev_clip == "strafe_l" or prev_clip == "strafe_r") else 1.15
			var back_thresh := -0.15 if prev_clip == "walk_back" else -0.28
			var run_thresh := 2.85 if prev_clip == "run" else 3.25
			if absf(right_v) > absf(fwd_v) * strafe_bias:
				target = "strafe_r" if right_v >= 0.0 else "strafe_l"
				speed_scale = clampf(horiz_speed / 4.85, 0.58, 1.28)
			elif fwd_v < back_thresh:
				target = "walk_back"
				speed_scale = clampf(horiz_speed / 4.45, 0.58, 1.28)
			elif horiz_speed < run_thresh:
				target = "walk"
				speed_scale = clampf(horiz_speed / 2.4, 0.65, 1.40)
			else:
				target = "run"
				speed_scale = clampf(horiz_speed / 5.05, 0.72, 1.30)
			blend = 0.16
		else:
			target = "idle"
			speed_scale = 1.0
			blend = 0.18

	if not ap.has_animation(target):
		if target in MOVING_LOCO_CLIPS and ap.has_animation("run"):
			target = "run"
		elif ap.has_animation("idle"):
			target = "idle"
		else:
			return -1.0

	avatar.set_meta("loco_clip", target)
	if ap.assigned_animation != target:
		ap.play(target, blend)
	elif not ap.is_playing() and target != "death":
		ap.play(target, blend)
	ap.speed_scale = speed_scale
	ap.advance(delta)

	if alive and avatar.has_meta("skeleton"):
		var skel: Skeleton3D = avatar.get_meta("skeleton") as Skeleton3D
		if skel != null and is_instance_valid(skel):
			_apply_upper_body_layers(avatar, skel, ap, delta, pitch, weapon, fire_timer, slash_timer, slash_step)

	if (
		alive
		and not airborne
		and (target in MOVING_LOCO_CLIPS)
		and ap.current_animation == target
		and ap.current_animation_length > 0.01
	):
		return fposmod(ap.current_animation_position / ap.current_animation_length, 1.0)
	return -1.0


static func _get_or_build_rig_cache(avatar: Node3D, skel: Skeleton3D, ap: AnimationPlayer) -> Dictionary:
	if avatar.has_meta("rig_cache"):
		return avatar.get_meta("rig_cache") as Dictionary

	var bones: Dictionary = {}
	for bname: String in UPPER_ARM_BONES:
		var bi := skel.find_bone(bname)
		if bi != -1:
			bones[bname] = bi
	var pitch_axes: Dictionary = {}
	for bname: String in PITCH_BONE_SHARES.keys():
		var bi := skel.find_bone(bname)
		if bi != -1:
			bones[bname] = bi
			var rest_basis := skel.get_bone_global_rest(bi).basis.orthonormalized()
			pitch_axes[bname] = (rest_basis.inverse() * Vector3.RIGHT).normalized()

	var overlays: Dictionary = {}
	for clip_name: String in OVERLAY_ANIMS:
		if not ap.has_animation(clip_name):
			continue
		var anim := ap.get_animation(clip_name)
		var tracks: Dictionary = {}
		for t in range(anim.get_track_count()):
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var sub := anim.track_get_path(t).get_concatenated_subnames()
			if bones.has(sub):
				tracks[sub] = t
		overlays[clip_name] = {"anim": anim, "tracks": tracks}

	var cache := {
		"bones": bones,
		"pitch_axes": pitch_axes,
		"overlays": overlays,
	}
	avatar.set_meta("rig_cache", cache)
	return cache


static func _blend_overlay_tracks(
	skel: Skeleton3D,
	bones: Dictionary,
	overlay: Dictionary,
	sample_time: float,
	arm_weight: float,
	chest_weight: float,
	spine_weight: float = 0.0
) -> void:
	var anim: Animation = overlay["anim"] as Animation
	var tracks: Dictionary = overlay["tracks"] as Dictionary
	var clamped_t := clampf(sample_time, 0.0, maxf(anim.length, 0.0))
	for bname: String in UPPER_ARM_BONES:
		if not tracks.has(bname) or not bones.has(bname):
			continue
		var bi: int = int(bones[bname])
		var target_q: Quaternion = anim.rotation_track_interpolate(int(tracks[bname]), clamped_t)
		var cur_q := skel.get_bone_pose_rotation(bi)
		skel.set_bone_pose_rotation(bi, cur_q.slerp(target_q, arm_weight).normalized())
	if chest_weight > 0.0 and tracks.has("Chest") and bones.has("Chest"):
		var ci: int = int(bones["Chest"])
		var chest_q: Quaternion = anim.rotation_track_interpolate(int(tracks["Chest"]), clamped_t)
		skel.set_bone_pose_rotation(ci, skel.get_bone_pose_rotation(ci).slerp(chest_q, chest_weight).normalized())
	if spine_weight > 0.0 and tracks.has("Spine") and bones.has("Spine"):
		var si: int = int(bones["Spine"])
		var spine_q: Quaternion = anim.rotation_track_interpolate(int(tracks["Spine"]), clamped_t)
		skel.set_bone_pose_rotation(si, skel.get_bone_pose_rotation(si).slerp(spine_q, spine_weight).normalized())


static func _apply_upper_body_layers(
	avatar: Node3D,
	skel: Skeleton3D,
	ap: AnimationPlayer,
	delta: float,
	pitch: float,
	weapon: int,
	fire_timer: float,
	slash_timer: float,
	slash_step: int = 0
) -> void:
	var cache := _get_or_build_rig_cache(avatar, skel, ap)
	var bones: Dictionary = cache["bones"]
	var pitch_axes: Dictionary = cache["pitch_axes"]
	var overlays: Dictionary = cache["overlays"]

	# Step A: Weapon stance overlay (Flintlock uses base locomotion arm pose).
	if weapon == 1 and overlays.has("pose_cutlass"):
		_blend_overlay_tracks(skel, bones, overlays["pose_cutlass"], 0.0, 0.88, 0.45)
	elif weapon == 2 and overlays.has("pose_blunderbuss"):
		_blend_overlay_tracks(skel, bones, overlays["pose_blunderbuss"], 0.0, 0.88, 0.45)

	# Step B: Fire / Slash action overlay (3-hit boarding cutlass combo).
	if slash_timer > 0.0:
		var clip_name: String = SLASH_CLIP_NAMES[posmod(slash_step, SLASH_CLIP_NAMES.size())]
		if not overlays.has(clip_name):
			clip_name = "slash"
		if overlays.has(clip_name):
			var slash_ov: Dictionary = overlays[clip_name]
			var slash_anim: Animation = slash_ov["anim"] as Animation
			var progress := clampf(1.0 - slash_timer / 0.42, 0.0, 1.0)
			var w := 0.96 * sin(minf(progress * 4.5, 1.0) * PI * 0.5) * clampf((1.0 - progress) * 3.0, 0.0, 1.0)
			_blend_overlay_tracks(skel, bones, slash_ov, progress * slash_anim.length, w, w * 0.72, w * 0.65)
	elif fire_timer > 0.0 and overlays.has("fire"):
		var fire_ov: Dictionary = overlays["fire"]
		var fire_anim: Animation = fire_ov["anim"] as Animation
		var progress := clampf(1.0 - fire_timer / 0.32, 0.0, 1.0)
		var w := 0.92 * clampf((1.0 - progress) * 2.8, 0.0, 1.0)
		_blend_overlay_tracks(skel, bones, fire_ov, progress * fire_anim.length, w, w * 0.55, w * 0.55)

	# Step C: Aim pitch distribution across Spine, Chest, and Head.
	var prev_pitch := float(avatar.get_meta("smooth_pitch", 0.0))
	var smooth_pitch := lerpf(prev_pitch, clampf(pitch, -1.1, 1.1), 1.0 - exp(-delta * 16.0))
	avatar.set_meta("smooth_pitch", smooth_pitch)
	if absf(smooth_pitch) > 0.001:
		for bname: String in PITCH_BONE_SHARES.keys():
			if not bones.has(bname) or not pitch_axes.has(bname):
				continue
			var bi: int = int(bones[bname])
			var local_right: Vector3 = pitch_axes[bname]
			var share: float = float(PITCH_BONE_SHARES[bname])
			var cur_rot := skel.get_bone_pose_rotation(bi)
			skel.set_bone_pose_rotation(bi, (Quaternion(local_right, smooth_pitch * share) * cur_rot).normalized())


static func attach_weapon_mesh(mount: Node3D, weapon_idx: int, first_person: bool = false, character_idx: int = 0, team: int = 0) -> void:
	for child in mount.get_children():
		child.queue_free()

	var filename := "weapon_flintlock.glb"
	if weapon_idx == 1:
		filename = "weapon_cutlass.glb"
	elif weapon_idx == 2:
		filename = "weapon_blunderbuss.glb"

	var glb := _instantiate_glb(filename)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * (1.08 if (first_person and weapon_idx == 2) else (0.96 if first_person else 0.88))
	holder.add_child(glb)
	if first_person and weapon_idx == 2:
		# Angle buttstock to right shoulder (+X, +Z) and muzzle inward-left toward crosshair, keeping left support hand in clear foreground view.
		holder.rotation = Vector3(0.05, FP_BLUNDERBUSS_YAW, -0.04)
		holder.position = Vector3(0.04, 0.03, 0.04)
	mount.add_child(holder)

	var idx := clampi(character_idx, 0, CHARACTERS.size() - 1)
	var coat_color := resolve_coat_color(idx, team)
	var w_mats := {
		"Mat_Walnut": BlacktideAssets.get_gunstock_walnut("weapon_walnut", Color(0.26, 0.13, 0.06)),
		"Mat_Grip": BlacktideAssets.get_leather(Color(0.20, 0.11, 0.06)),
		"Mat_Steel": BlacktideAssets.get_etched_steel("weapon_steel", Color(0.62, 0.67, 0.74), 0.25),
		"Mat_Blade": BlacktideAssets.get_etched_steel("cutlass_blade", Color(0.84, 0.88, 0.94), 0.17),
		"Mat_Brass": BlacktideAssets.get_metal("weapon_brass", Color(0.84, 0.61, 0.23), 0.26, 0.91, Vector3(2.4, 2.4, 2.4), false),
		"Mat_Bore": _mat(Color(0.02, 0.02, 0.02), 0.96, 0.0),
		"Mat_Glove": BlacktideAssets.get_leather(Color(0.38, 0.24, 0.14)),
		"Mat_Sleeve": BlacktideAssets.get_fabric("coat_uv_%d_t%d" % [idx, team], coat_color, 0.80, Vector3(2.4, 2.4, 2.4), false, true),
		"Mat_Shirt": BlacktideAssets.get_fabric("linen_shirt_uv", Color(0.90, 0.85, 0.76), 0.84, Vector3(3.0, 3.0, 3.0), false, false),
	}
	_customize_weapon_tree(glb, first_person, w_mats)


static func _customize_pirate_tree(
	node: Node,
	overrides: Dictionary,
	hat_style: String,
	beard_style: String,
	has_eyepatch: bool
) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm := mi.name
		if nm.contains("Mesh_Tricorne"):
			mi.visible = (hat_style == "tricorn" or hat_style == "plumed")
		elif nm.contains("Mesh_Plume"):
			mi.visible = (hat_style == "plumed")
		elif nm.contains("Mesh_Bandana"):
			mi.visible = (hat_style == "bandana")
		elif nm.contains("Mesh_Cap"):
			mi.visible = (hat_style == "cap")
		elif nm.contains("Mesh_Eyepatch"):
			mi.visible = has_eyepatch
		elif nm.contains("Mesh_Beard_Full"):
			mi.visible = (beard_style == "full")
		elif nm.contains("Mesh_Beard_Mustache"):
			mi.visible = (beard_style == "mustache")
		elif nm.contains("Mesh_Beard_Goatee"):
			mi.visible = (beard_style == "goatee")

		var mesh := mi.mesh
		if mesh != null:
			var is_waistcoat := nm.contains("Mesh_Waistcoat")
			var is_belt := nm.contains("Mesh_Belt")
			for s in range(mesh.get_surface_count()):
				var smat := mesh.surface_get_material(s)
				if smat == null:
					continue
				var rname := smat.resource_name
				if is_waistcoat and rname == "Mat_Shirt" and overrides.has("Mat_Waistcoat"):
					mi.set_surface_override_material(s, overrides["Mat_Waistcoat"])
				elif is_belt and rname == "Mat_Shirt" and overrides.has("Mat_BeltRope"):
					mi.set_surface_override_material(s, overrides["Mat_BeltRope"])
				elif overrides.has(rname):
					mi.set_surface_override_material(s, overrides[rname])
	for child in node.get_children():
		_customize_pirate_tree(child, overrides, hat_style, beard_style, has_eyepatch)


static func _customize_weapon_tree(node: Node, first_person: bool, w_mats: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if not first_person and mi.name.contains("HandArm"):
			mi.visible = false
			return
		var mesh := mi.mesh
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				var smat := mesh.surface_get_material(s)
				if smat != null and w_mats.has(smat.resource_name):
					mi.set_surface_override_material(s, w_mats[smat.resource_name])
	for child in node.get_children():
		_customize_weapon_tree(child, first_person, w_mats)


static func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


static func _wet_mat(key: String, color: Color, roughness: float) -> StandardMaterial3D:
	if _cached_aux_mats.has(key):
		return _cached_aux_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = 0.0
	m.clearcoat_enabled = true
	m.clearcoat = 0.82
	m.clearcoat_roughness = 0.06
	_cached_aux_mats[key] = m
	return m


static func _lip_mat(key: String, color: Color) -> StandardMaterial3D:
	if _cached_aux_mats.has(key):
		return _cached_aux_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.48
	m.metallic = 0.0
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.18
	_cached_aux_mats[key] = m
	return m


static func _mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m
