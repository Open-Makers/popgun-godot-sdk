extends RefCounted
class_name BlacktideMap

## Builds the 4-deck 18th-century pirate galleon "Blacktide" matching blacktide.pgmap geometry,
## using 100% original procedural PBR materials, custom 3D ship props, furnished interior rooms
## (Kambuz, Captain's Great Cabin, Armory & Surgeon's Berth, Crew Mess, Brig, Powder Magazine,
## Central Rum Hold), Grand Ship's Helm Wheel & Binnacle, shootable breakable windows,
## shootable swinging ship's bells, billowing sails, and hull-clipped ocean shader.

const BlacktideAssets := preload("res://addons/popgun/games/fps/blacktide_assets.gd")
const BlacktideModels := preload("res://addons/popgun/games/fps/blacktide_models.gd")

const SOLID_LAYER := 1
const GLASS_LAYER := 2
const BELL_LAYER := 4
const META_SOLID_BODY := "_ship_solid_body"

const OCEAN_SHADER_CODE := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.02, 0.11, 0.20);
uniform vec3 shallow_color : source_color = vec3(0.05, 0.28, 0.36);
uniform vec3 foam_color : source_color = vec3(0.86, 0.91, 0.94);

varying float v_wave_h;
varying vec3 v_world_pos;

float wave_height(vec2 p, float t) {
	float w = 0.0;
	w += sin(p.x * 0.19 + p.y * 0.12 + t * 1.15) * 0.42;
	w += sin(p.x * -0.14 + p.y * 0.23 + t * 1.48) * 0.28;
	w += sin(p.x * 0.43 + p.y * -0.37 + t * 2.15) * 0.11;
	w += cos(p.x * 0.78 + p.y * 0.64 - t * 2.85) * 0.05;
	return w;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	float h = wave_height(wp.xz, t);
	VERTEX.y += h;
	v_wave_h = h;
	v_world_pos = wp + vec3(0.0, h, 0.0);

	float eps = 0.35;
	float hx = wave_height(wp.xz + vec2(eps, 0.0), t);
	float hz = wave_height(wp.xz + vec2(0.0, eps), t);
	vec3 n = normalize(vec3(h - hx, eps, h - hz));
	NORMAL = n;
}

void fragment() {
	// Keep sea waves strictly outside the watertight hull (x = +-7.8, z = +-18.3)
	// so Orlop Hold (y = -3.2) and Gun Deck (y = 0.0) stay dry inside.
	if (abs(v_world_pos.x) < 7.8 && abs(v_world_pos.z) < 18.3) {
		discard;
	}
	float t = TIME;
	vec2 uv = v_world_pos.xz;
	float ripple = sin(uv.x * 2.4 + t * 2.2) * cos(uv.y * 2.1 - t * 1.9) * 0.08;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	float crest = smoothstep(0.32, 0.78, v_wave_h + ripple);
	vec3 col = mix(deep_color, shallow_color, clamp(v_wave_h * 0.65 + 0.45, 0.0, 1.0));
	col = mix(col, vec3(0.55, 0.48, 0.44), fresnel * 0.48);
	col = mix(col, foam_color, crest * 0.55);
	ALBEDO = col;
	ROUGHNESS = mix(0.10, 0.45, crest);
	METALLIC = 0.08;
	SPECULAR = 0.72;
}
"""


static func build_ship(root: Node3D) -> MeshInstance3D:
	var solid_body := StaticBody3D.new()
	solid_body.name = "ShipSolidBody"
	solid_body.collision_layer = SOLID_LAYER
	solid_body.collision_mask = 0
	root.add_child(solid_body)
	root.set_meta(META_SOLID_BODY, solid_body)

	var mat_deck := BlacktideAssets.get_wood_planks(
		"deck_planks", Color(0.57, 0.40, 0.24), Color(0.27, 0.16, 0.08), 0.78, Vector3(0.42, 0.42, 0.42), true, 8, true
	)
	var mat_coaming := BlacktideAssets.get_wood_planks(
		"coaming_oak", Color(0.45, 0.27, 0.14), Color(0.22, 0.12, 0.06), 0.64, Vector3(0.55, 0.55, 0.55), true, 5, false
	)
	var mat_dark_oak := BlacktideAssets.get_bulkhead_wood(Color(0.30, 0.19, 0.11), 0.82)
	var mat_rail := BlacktideAssets.get_bulkhead_wood(Color(0.45, 0.27, 0.14), 0.64)
	var mat_mahogany := BlacktideAssets.get_bulkhead_wood(Color(0.42, 0.18, 0.10), 0.58)
	var mat_spar := BlacktideAssets.get_spar_wood(Color(0.50, 0.34, 0.19), 0.62)
	var mat_brick: Material = BlacktideAssets.get_brick_masonry("galley_brick", Color(0.52, 0.23, 0.16))
	var mat_iron := BlacktideAssets.get_metal(
		"forged_iron", Color(0.22, 0.24, 0.28), 0.42, 0.88, Vector3(0.9, 0.9, 0.9), true
	)
	var mat_mast_hoop := BlacktideAssets.get_metal(
		"mast_hoop_iron", Color(0.18, 0.18, 0.20), 0.45, 0.82
	)
	var mat_brass := BlacktideAssets.get_metal(
		"naval_brass", Color(0.88, 0.69, 0.28), 0.24, 0.93, Vector3(1.1, 1.1, 1.1), true
	)
	var mat_copper := BlacktideAssets.get_metal(
		"galley_copper", Color(0.82, 0.45, 0.25), 0.28, 0.92, Vector3(1.2, 1.2, 1.2), true
	)
	var mat_frieze := BlacktideAssets.get_carved_relief(
		"gilded_frieze", Color(0.92, 0.73, 0.27), Color(0.25, 0.14, 0.06), 0.30, 0.84, Vector3(0.52, 0.95, 0.52), true
	)
	var mat_sail := BlacktideAssets.get_sail_cloth(
		Color(0.90, 0.84, 0.71), 0.92, Vector3(1.2, 1.2, 1.2)
	)
	var mat_velvet := BlacktideAssets.get_fabric(
		"crimson_velvet", Color(0.56, 0.11, 0.13), 0.86, Vector3(1.6, 1.6, 1.6), true, true
	)
	var mat_linen := BlacktideAssets.get_fabric(
		"surgeon_linen", Color(0.88, 0.85, 0.78), 0.90, Vector3(1.8, 1.8, 1.8), true, false
	)
	var mat_parchment := BlacktideAssets.get_fabric(
		"chart_parchment", Color(0.87, 0.79, 0.60), 0.88, Vector3(2.0, 2.0, 2.0), true, false
	)
	var mat_flag := BlacktideAssets.get_fabric(
		"pirate_flag", Color(0.08, 0.08, 0.10), 0.92, Vector3(1.4, 1.4, 1.4), false, true
	)
	var mat_rope := BlacktideAssets.get_rope(
		"hemp_rope_tri", Color(0.67, 0.54, 0.35), 0.88, Vector3(1.8, 1.8, 1.8), true
	)
	var mat_rope_uv := BlacktideAssets.get_rope(
		"hemp_rigging_uv", Color(0.67, 0.54, 0.35), 0.88, Vector3.ONE, false
	)
	var mat_crate := BlacktideAssets.get_bulkhead_wood(Color(0.60, 0.43, 0.25), 0.84)
	var mat_lantern := StandardMaterial3D.new()
	mat_lantern.albedo_color = Color(1.0, 0.86, 0.48)
	mat_lantern.emission_enabled = true
	mat_lantern.emission = Color(1.0, 0.68, 0.22)
	mat_lantern.emission_energy_multiplier = 4.5

	var mat_ember := StandardMaterial3D.new()
	mat_ember.albedo_color = Color(1.0, 0.42, 0.08)
	mat_ember.emission_enabled = true
	mat_ember.emission = Color(1.0, 0.34, 0.05)
	mat_ember.emission_energy_multiplier = 5.2

	var mat_window_glass := StandardMaterial3D.new()
	mat_window_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_window_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_window_glass.albedo_color = Color(0.66, 0.84, 0.90, 0.14)
	mat_window_glass.roughness = 0.06
	mat_window_glass.metallic = 0.0
	mat_window_glass.metallic_specular = 0.45

	# Shared UV-mapped PBR materials for sculpted Blender GLB ship cannons & props
	var ship_glb_mats := {
		"MatBronze": BlacktideAssets.get_metal("cannon_bronze_uv", Color(0.70, 0.53, 0.26), 0.30, 0.92, Vector3(1.8, 1.8, 1.8), false),
		"MatGold": BlacktideAssets.get_metal("gilded_gold_uv", Color(0.94, 0.76, 0.30), 0.24, 0.95, Vector3(1.8, 1.8, 1.8), false),
		"MatBrass": BlacktideAssets.get_metal("naval_brass_uv", Color(0.88, 0.70, 0.28), 0.22, 0.94, Vector3(1.8, 1.8, 1.8), false),
		"MatOak": BlacktideAssets.get_wood_planks("carriage_oak_uv", Color(0.36, 0.22, 0.12), Color(0.16, 0.09, 0.04), 0.74, Vector3(1.4, 1.4, 1.4), false, 6, false),
		"MatIron": BlacktideAssets.get_metal("prop_iron_uv", Color(0.22, 0.24, 0.28), 0.40, 0.90, Vector3(1.8, 1.8, 1.8), false),
		"MatRope": mat_rope_uv,
		"MatCanvas": BlacktideAssets.get_fabric("hammock_canvas_uv", Color(0.86, 0.79, 0.65), 0.92, Vector3(2.2, 2.2, 2.2), false, true),
		"MatBlanket": BlacktideAssets.get_fabric("hammock_blanket_uv", Color(0.58, 0.18, 0.15), 0.90, Vector3(2.4, 2.4, 2.4), false, false),
	}
	var cannon_proto := BlacktideModels.instantiate_glb("ship_cannon.glb")
	BlacktideModels.apply_surface_materials(cannon_proto, ship_glb_mats)
	var props_proto := BlacktideModels.instantiate_glb("ship_props.glb")
	BlacktideModels.apply_surface_materials(props_proto, ship_glb_mats)

	var rig_st := SurfaceTool.new()
	rig_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# =========================================================================
	# Deck 0: Orlop & Lower Hold (y = -3.2, Brig, Powder Magazine & Rum Hold)
	# =========================================================================
	_add_box(root, Vector3(-7.5, -3.45, -18.0), Vector3(7.5, -3.20, 18.0), mat_deck)
	_add_box(root, Vector3(-8.1, -3.55, -18.6), Vector3(-7.5, 0.0, 18.6), mat_dark_oak)
	_add_box(root, Vector3(7.5, -3.55, -18.6), Vector3(8.1, 0.0, 18.6), mat_dark_oak)
	_add_box(root, Vector3(-7.5, -3.55, -18.6), Vector3(7.5, 0.0, -18.0), mat_dark_oak)
	_add_box(root, Vector3(-7.5, -3.55, 18.0), Vector3(7.5, 0.0, 18.6), mat_dark_oak)

	# Heavy Orlop bilge ribs & keelson timber
	_add_box(root, Vector3(-0.32, -3.20, -17.9), Vector3(0.32, -3.06, 17.9), mat_dark_oak, false)
	for oz: float in [-15.0, -10.5, -6.0, -1.5, 3.0, 7.5, 12.0, 16.0]:
		_add_box(root, Vector3(-7.52, -3.20, oz - 0.14), Vector3(-7.28, -0.25, oz + 0.14), mat_rail, false)
		_add_box(root, Vector3(7.28, -3.20, oz - 0.14), Vector3(7.52, -0.25, oz + 0.14), mat_rail, false)

	_build_orlop_rooms(root, props_proto, mat_dark_oak, mat_rail, mat_crate, mat_iron, mat_brass, mat_copper, mat_window_glass, mat_linen)

	# =========================================================================
	# Deck 1: Gun Deck (y = 0.0, 10 slabs around Orlop stairs & cargo hatch)
	# =========================================================================
	var d1_slabs := [
		[Vector3(-7.5, -0.25, -18.0), Vector3(7.5, 0.0, -12.2)],
		[Vector3(-7.5, -0.25, -12.2), Vector3(2.0, 0.0, -6.2)],
		[Vector3(4.2, -0.25, -12.2), Vector3(7.5, 0.0, -6.2)],
		[Vector3(-7.5, -0.25, -6.2), Vector3(7.5, 0.0, -1.2)],
		[Vector3(-7.5, -0.25, -1.2), Vector3(1.8, 0.0, 1.2)],
		[Vector3(4.2, -0.25, -1.2), Vector3(7.5, 0.0, 1.2)],
		[Vector3(-7.5, -0.25, 1.2), Vector3(7.5, 0.0, 6.2)],
		[Vector3(-7.5, -0.25, 6.2), Vector3(-4.2, 0.0, 12.2)],
		[Vector3(-2.0, -0.25, 6.2), Vector3(7.5, 0.0, 12.2)],
		[Vector3(-7.5, -0.25, 12.2), Vector3(7.5, 0.0, 18.0)],
	]
	for slab in d1_slabs:
		_add_box(root, slab[0], slab[1], mat_deck)

	# Coaming around Deck 1 Midships Cargo Hatch (x in [1.8, 4.2], z in [-1.2, 1.2])
	_add_box(root, Vector3(1.68, 0.0, -1.32), Vector3(4.32, 0.18, -1.18), mat_coaming, false)
	_add_box(root, Vector3(1.68, 0.0, 1.18), Vector3(4.32, 0.18, 1.32), mat_coaming, false)
	_add_box(root, Vector3(1.68, 0.0, -1.18), Vector3(1.82, 0.18, 1.18), mat_coaming, false)
	_add_box(root, Vector3(4.18, 0.0, -1.18), Vector3(4.32, 0.18, 1.18), mat_coaming, false)

	# Outer Gun Deck hull walls with real open shootable gunports matching blacktide.pgmap
	var gunports := [
		[-10.55, -9.45, 0.85, 1.55],
		[-0.55, 0.55, 0.85, 1.55],
		[9.45, 10.55, 0.85, 1.55],
	]
	_add_wall_x(root, -8.1, -7.5, 0.0, 3.6, -18.6, 18.6, gunports, mat_dark_oak)
	_add_wall_x(root, 7.5, 8.1, 0.0, 3.6, -18.6, 18.6, gunports, mat_dark_oak)
	_add_box(root, Vector3(-7.5, 0.0, -18.6), Vector3(7.5, 3.6, -18.0), mat_dark_oak)
	_add_box(root, Vector3(-7.5, 0.0, 18.0), Vector3(7.5, 3.6, 18.6), mat_dark_oak)
	_add_box(root, Vector3(-8.18, 3.25, -18.65), Vector3(-8.06, 3.58, 18.65), mat_frieze, false)
	_add_box(root, Vector3(8.06, 3.25, -18.65), Vector3(8.18, 3.58, 18.65), mat_frieze, false)

	# Hull ribs spaced to frame the 6 broadside gunports cleanly
	for z: float in [-16.2, -12.2, -8.2, -5.0, -1.8, 1.8, 5.0, 8.2, 12.2, 16.2]:
		_add_box(root, Vector3(-7.55, 0.0, z - 0.16), Vector3(-7.30, 3.35, z + 0.16), mat_rail, false)
		_add_box(root, Vector3(7.30, 0.0, z - 0.16), Vector3(7.55, 3.35, z + 0.16), mat_rail, false)

	# Overhead transverse Gun Deck beams (split around the 4 Deck 2 stair/hatch openings)
	for bz: float in [-16.4, -14.2, -12.0, -8.2, -6.4, -4.2, -1.8, 1.8, 4.2, 6.4, 8.2, 12.0, 14.2, 16.4]:
		_add_overhead_beam(root, bz, mat_rail)

	# Slung Crew Hammock pairs in 4 berthing bays between overhead beam pairs (matching blacktide.pgmap cradles)
	var hammock_slots := [
		Vector2(-6.05, -15.30), Vector2(-4.75, -15.30),
		Vector2(6.05, -5.30), Vector2(4.75, -5.30),
		Vector2(-6.05, 5.30), Vector2(-4.75, 5.30),
		Vector2(6.05, 15.30), Vector2(4.75, 15.30),
	]
	for hs: Vector2 in hammock_slots:
		_spawn_prop(root, props_proto, "Hammock", Vector3(hs.x, 3.22, hs.y))
		_add_box(root, Vector3(hs.x - 0.34, 1.44, hs.y - 0.86), Vector3(hs.x + 0.34, 1.68, hs.y + 0.86), mat_rail, true, false)

	# 6 Ornate Sculpted 24-Pounder Broadside Naval Cannons + Open Shootable Gunport Embrasures
	for z: float in [-10.0, 0.0, 10.0]:
		_add_gunport_and_cannon(root, cannon_proto, props_proto, rig_st, Vector3(-6.32, 0.0, z), -1.0, mat_rail, mat_iron, mat_brass)
		_add_gunport_and_cannon(root, cannon_proto, props_proto, rig_st, Vector3(6.32, 0.0, z), 1.0, mat_rail, mat_iron, mat_brass)

	# Deck 1 Cargo Crates (matching blacktide.pgmap) + Rope Coils
	for pos: Vector2 in [Vector2(-2.8, -4.5), Vector2(2.8, 4.5), Vector2(-2.8, -10.8), Vector2(2.8, 10.8)]:
		_add_crate(root, Vector3(pos.x, 0.0, pos.y), Vector3(1.7, 1.35, 1.7), mat_crate, mat_iron)
	for rc: Vector2 in [Vector2(-6.6, -12.6), Vector2(6.6, -7.4), Vector2(-6.6, 2.6), Vector2(6.6, 12.6)]:
		_spawn_prop(root, props_proto, "RopeCoil", Vector3(rc.x, 0.0, rc.y))

	_build_gun_deck_rooms(root, mat_dark_oak, mat_rail, mat_mahogany, mat_crate, mat_iron, mat_brass, mat_linen, mat_window_glass)

	# =========================================================================
	# Deck 2: Main Weather Deck (y = 3.6, Kambuz + Captain's Great Cabin)
	# =========================================================================
	var d2_slabs := [
		[Vector3(-7.5, 3.35, -18.0), Vector3(7.5, 3.60, -14.0)],
		[Vector3(-7.5, 3.35, -14.0), Vector3(-6.8, 3.60, -7.0)],
		[Vector3(-4.2, 3.35, -14.0), Vector3(7.5, 3.60, -7.0)],
		[Vector3(-7.5, 3.35, -7.0), Vector3(7.5, 3.60, -4.5)],
		[Vector3(-7.5, 3.35, -4.5), Vector3(-1.6, 3.60, -1.5)],
		[Vector3(1.6, 3.35, -4.5), Vector3(7.5, 3.60, -1.5)],
		[Vector3(-7.5, 3.35, -1.5), Vector3(7.5, 3.60, 6.5)],
		[Vector3(-7.5, 3.35, 6.5), Vector3(-1.6, 3.60, 7.0)],
		[Vector3(1.6, 3.35, 6.5), Vector3(7.5, 3.60, 7.0)],
		[Vector3(-7.5, 3.35, 7.0), Vector3(-1.6, 3.60, 9.5)],
		[Vector3(1.6, 3.35, 7.0), Vector3(4.2, 3.60, 9.5)],
		[Vector3(6.8, 3.35, 7.0), Vector3(7.5, 3.60, 9.5)],
		[Vector3(-7.5, 3.35, 9.5), Vector3(4.2, 3.60, 14.0)],
		[Vector3(6.8, 3.35, 9.5), Vector3(7.5, 3.60, 14.0)],
		[Vector3(-7.5, 3.35, 14.0), Vector3(7.5, 3.60, 18.0)],
	]
	for slab in d2_slabs:
		_add_box(root, slab[0], slab[1], mat_deck)

	_add_companionway_hoods(root, mat_dark_oak, mat_rail, mat_coaming)

	# Hatch coaming frames & brass corner brackets around Fore & Aft Drop Hatches
	for hz: float in [-3.0, 8.0]:
		_add_box(root, Vector3(-1.75, 3.60, hz - 1.65), Vector3(1.75, 3.80, hz - 1.50), mat_coaming, false)
		_add_box(root, Vector3(-1.75, 3.60, hz + 1.50), Vector3(1.75, 3.80, hz + 1.65), mat_coaming, false)
		_add_box(root, Vector3(-1.75, 3.60, hz - 1.50), Vector3(-1.60, 3.80, hz + 1.50), mat_coaming, false)
		_add_box(root, Vector3(1.60, 3.60, hz - 1.50), Vector3(1.75, 3.80, hz + 1.50), mat_coaming, false)
		for cx_s: float in [-1.68, 1.68]:
			for cz_s: float in [-1.58, 1.58]:
				_add_box(root, Vector3(cx_s - 0.08, 3.60, hz + cz_s - 0.08), Vector3(cx_s + 0.08, 3.82, hz + cz_s + 0.08), mat_brass, false)

	# Deck 2 waist bulwarks (z = -12.8..12.3, chest-high so tracers clear over rail) + gilded sheer frieze
	_add_box(root, Vector3(-8.1, 3.6, -12.8), Vector3(-7.5, 4.9, 12.3), mat_dark_oak)
	_add_box(root, Vector3(7.5, 3.6, -12.8), Vector3(8.1, 4.9, 12.3), mat_dark_oak)
	_add_box(root, Vector3(-8.22, 4.88, -12.8), Vector3(-7.40, 5.06, 12.3), mat_rail, false)
	_add_box(root, Vector3(7.40, 4.88, -12.8), Vector3(8.22, 5.06, 12.3), mat_rail, false)
	_add_box(root, Vector3(-8.16, 4.50, -12.8), Vector3(-8.06, 4.86, 12.3), mat_frieze, false)
	_add_box(root, Vector3(8.06, 4.50, -12.8), Vector3(8.16, 4.86, 12.3), mat_frieze, false)
	for bz: float in [-11.5, -6.0, 0.0, 6.0, 11.0]:
		_add_cylinder(root, Vector3(-7.55, 4.35, bz), 0.14, 1.4, mat_spar)
		_add_cylinder(root, Vector3(7.55, 4.35, bz), 0.14, 1.4, mat_spar)
		_add_cylinder(root, Vector3(-7.55, 5.08, bz), 0.10, 0.08, mat_brass)
		_add_cylinder(root, Vector3(7.55, 5.08, bz), 0.10, 0.08, mat_brass)

	# Bulwark belaying pin rails + fife rails
	_add_pin_rail(root, props_proto, -7.38, -1.0, -11.4, -8.2, mat_rail, mat_brass)
	_add_pin_rail(root, props_proto, -7.38, -1.0, 1.4, 4.8, mat_rail, mat_brass)
	_add_pin_rail(root, props_proto, 7.38, 1.0, -4.8, -1.4, mat_rail, mat_brass)
	_add_pin_rail(root, props_proto, 7.38, 1.0, 1.4, 4.8, mat_rail, mat_brass)
	_add_fife_rail(root, props_proto, Vector3(0.0, 3.6, -9.0), 1.18, mat_spar, mat_brass)
	_add_fife_rail(root, props_proto, Vector3(0.0, 3.6, 3.0), 1.26, mat_spar, mat_brass)

	# Deck 2 Capstan + Rum Barrel Clusters
	_add_box(root, Vector3(-0.65, 3.6, -6.65), Vector3(0.65, 4.8, -5.35), mat_rail, true)
	_add_cylinder(root, Vector3(0.0, 4.02, -6.0), 0.72, 0.52, mat_rope)
	_add_cylinder(root, Vector3(0.0, 4.82, -6.0), 0.74, 0.14, mat_brass)
	_add_box(root, Vector3(-1.15, 4.55, -6.08), Vector3(1.15, 4.68, -5.92), mat_dark_oak, false)
	_add_box(root, Vector3(-0.08, 4.55, -7.15), Vector3(0.08, 4.68, -4.85), mat_dark_oak, false)
	_spawn_prop(root, props_proto, "RopeCoil", Vector3(0.95, 3.60, -6.05), Vector3(0.0, 25.0, 0.0), Vector3.ONE * 1.15)
	for pos: Vector2 in [Vector2(-3.2, 1.0), Vector2(3.2, -0.5), Vector2(-3.5, -5.8), Vector2(3.5, 5.5)]:
		_add_box(root, Vector3(pos.x - 0.75, 3.6, pos.y - 0.75), Vector3(pos.x + 0.75, 4.85, pos.y + 0.75), mat_crate, true, false)
		_add_barrel_cluster(root, Vector3(pos.x, 3.6, pos.y), mat_crate, mat_iron)

	# =========================================================================
	# Deck 3: Forecastle (-Z) & Quarterdeck (+Z) (y = 6.2) + Bow/Stern Castles
	# =========================================================================
	_add_box(root, Vector3(-7.5, 5.95, -18.0), Vector3(7.5, 6.20, -13.0), mat_deck)
	_add_box(root, Vector3(-7.5, 5.95, 12.5), Vector3(7.5, 6.20, 18.0), mat_deck)

	# Lower castle hull walls (y = 3.6..5.95) with shootable Kambuz & Great Cabin exterior windows!
	var port_quarter_wins := [
		[14.40, 15.12, 4.50, 5.45],
		[15.88, 16.60, 4.50, 5.45],
	]
	var stbd_galley_wins := [
		[-16.40, -15.68, 4.60, 5.45],
		[-15.52, -14.80, 4.60, 5.45],
	]
	var stern_gallery_wins := [
		[-5.80, -5.08, 4.50, 5.45],
		[-3.80, -3.08, 4.50, 5.45],
		[-1.36, -0.64, 4.50, 5.45],
		[0.64, 1.36, 4.50, 5.45],
		[3.08, 3.80, 4.50, 5.45],
	]
	_add_box(root, Vector3(-8.1, 3.6, -18.6), Vector3(-7.5, 5.95, -12.8), mat_dark_oak)
	_add_wall_x(root, 7.5, 8.1, 3.6, 5.95, -18.6, -12.8, stbd_galley_wins, mat_dark_oak)
	_add_box(root, Vector3(-7.5, 3.6, -18.6), Vector3(7.5, 5.95, -18.0), mat_dark_oak)
	_add_wall_x(root, -8.1, -7.5, 3.6, 5.95, 12.3, 18.6, port_quarter_wins, mat_dark_oak)
	_add_box(root, Vector3(7.5, 3.6, 12.3), Vector3(8.1, 5.95, 18.6), mat_dark_oak)
	_add_wall_z(root, 18.0, 18.6, 3.6, 5.95, -7.5, 7.5, stern_gallery_wins, mat_dark_oak)

	for win in stbd_galley_wins:
		_add_shootable_window_x(root, 7.80, win[0], win[1], win[2], win[3], mat_rail, mat_brass, mat_window_glass)
	for win in port_quarter_wins:
		_add_shootable_window_x(root, -7.80, win[0], win[1], win[2], win[3], mat_mahogany, mat_brass, mat_window_glass)
	for win in stern_gallery_wins:
		_add_shootable_window_z(root, 18.30, win[0], win[1], win[2], win[3], mat_mahogany, mat_brass, mat_window_glass)

	# Ornate exterior gilded stern transom moldings framing the 5 shootable stern windows
	_add_box(root, Vector3(-6.4, 5.52, 18.58), Vector3(6.4, 5.86, 18.70), mat_frieze, false)
	_add_box(root, Vector3(-6.4, 4.24, 18.58), Vector3(6.4, 4.46, 18.68), mat_frieze, false)
	for px: float in [-6.05, -4.44, -2.22, 0.0, 2.22, 4.44]:
		_add_box(root, Vector3(px - 0.10, 4.28, 18.58), Vector3(px + 0.10, 5.56, 18.69), mat_frieze, false)

	# Furnished Deck 2 Deckhouse Interiors: Ship's Galley (Kambuz) & Captain's Great Cabin
	_build_kambuz(root, mat_dark_oak, mat_rail, mat_brick, mat_iron, mat_brass, mat_copper, mat_ember, mat_window_glass)
	_build_captains_cabin(root, mat_mahogany, mat_dark_oak, mat_rail, mat_brass, mat_frieze, mat_velvet, mat_linen, mat_parchment, mat_lantern, mat_window_glass)

	# Upper Deck 3 castle bulwarks (y = 5.95..7.6) + mahogany cap rails + gilded baroque friezes
	_add_box(root, Vector3(-8.1, 5.95, -18.6), Vector3(-7.5, 7.6, -12.8), mat_dark_oak)
	_add_box(root, Vector3(7.5, 5.95, -18.6), Vector3(8.1, 7.6, -12.8), mat_dark_oak)
	_add_box(root, Vector3(-7.5, 5.95, -18.6), Vector3(7.5, 7.6, -18.0), mat_dark_oak)
	_add_box(root, Vector3(-8.1, 5.95, 12.3), Vector3(-7.5, 7.6, 18.6), mat_dark_oak)
	_add_box(root, Vector3(7.5, 5.95, 12.3), Vector3(8.1, 7.6, 18.6), mat_dark_oak)
	_add_box(root, Vector3(-7.5, 5.95, 18.0), Vector3(7.5, 7.6, 18.6), mat_dark_oak)

	_add_box(root, Vector3(-8.22, 7.56, -18.7), Vector3(-7.40, 7.74, -12.8), mat_rail, false)
	_add_box(root, Vector3(7.40, 7.56, -18.7), Vector3(8.22, 7.74, -12.8), mat_rail, false)
	_add_box(root, Vector3(-8.22, 7.56, -18.7), Vector3(8.22, 7.74, -17.92), mat_rail, false)
	_add_box(root, Vector3(-8.22, 7.56, 12.3), Vector3(-7.40, 7.74, 18.7), mat_rail, false)
	_add_box(root, Vector3(7.40, 7.56, 12.3), Vector3(8.22, 7.74, 18.7), mat_rail, false)
	_add_box(root, Vector3(-8.22, 7.56, 17.92), Vector3(8.22, 7.74, 18.7), mat_rail, false)
	for sx_f: float in [-1.0, 1.0]:
		var fx0 := -8.17 if sx_f < 0.0 else 8.07
		var fx1 := -8.07 if sx_f < 0.0 else 8.17
		_add_box(root, Vector3(fx0, 5.96, -18.65), Vector3(fx1, 6.38, -12.8), mat_frieze, false)
		_add_box(root, Vector3(fx0, 7.16, -18.65), Vector3(fx1, 7.54, -12.8), mat_frieze, false)
		_add_box(root, Vector3(fx0, 5.96, 12.3), Vector3(fx1, 6.38, 18.65), mat_frieze, false)
		_add_box(root, Vector3(fx0, 7.16, 12.3), Vector3(fx1, 7.54, 18.65), mat_frieze, false)
	_add_box(root, Vector3(-8.15, 7.14, 18.60), Vector3(8.15, 7.55, 18.70), mat_frieze, false)
	_add_box(root, Vector3(-8.15, 7.14, -18.70), Vector3(8.15, 7.55, -18.60), mat_frieze, false)

	# Overhang fascia beams + gilded relief bands + oak posts
	_add_box(root, Vector3(-7.5, 5.83, -13.18), Vector3(4.32, 5.96, -12.95), mat_dark_oak, false)
	_add_box(root, Vector3(-7.46, 5.84, -12.96), Vector3(4.28, 6.18, -12.88), mat_frieze, false)
	_add_box(root, Vector3(-4.32, 5.83, 12.45), Vector3(7.5, 5.96, 12.68), mat_dark_oak, false)
	_add_box(root, Vector3(-4.28, 5.84, 12.38), Vector3(7.46, 6.18, 12.46), mat_frieze, false)
	for post_xz: Vector2 in [
		Vector2(-4.15, -13.08),
		Vector2(4.15, -13.08),
		Vector2(-4.15, 12.56),
		Vector2(4.15, 12.56),
	]:
		_add_box(
			root,
			Vector3(post_xz.x - 0.13, 3.60, post_xz.y - 0.13),
			Vector3(post_xz.x + 0.13, 5.95, post_xz.y + 0.13),
			mat_spar,
			false
		)

	# Inner overlooking parapets with mahogany cap rails & brass finials
	_add_box(root, Vector3(-7.5, 6.2, -13.3), Vector3(4.2, 7.2, -12.95), mat_rail)
	_add_box(root, Vector3(-7.55, 7.18, -13.34), Vector3(4.26, 7.32, -12.91), mat_dark_oak, false)
	_add_box(root, Vector3(-4.2, 6.2, 12.45), Vector3(7.5, 7.2, 12.8), mat_rail)
	_add_box(root, Vector3(-4.26, 7.18, 12.41), Vector3(7.55, 7.32, 12.84), mat_dark_oak, false)
	for f_xz: Vector2 in [Vector2(4.12, -13.12), Vector2(0.0, -13.12), Vector2(-4.12, 12.62), Vector2(0.0, 12.62)]:
		_add_cylinder(root, Vector3(f_xz.x, 7.40, f_xz.y), 0.09, 0.16, mat_brass)

	# Sculpted Gilded BaroqueCrest Centerpieces
	_spawn_prop(root, props_proto, "BaroqueCrest", Vector3(-1.6, 6.70, -12.92), Vector3(0.0, 180.0, 0.0))
	_spawn_prop(root, props_proto, "BaroqueCrest", Vector3(1.6, 6.70, 12.42), Vector3(0.0, 0.0, 0.0))
	_spawn_prop(root, props_proto, "BaroqueCrest", Vector3(0.0, 6.95, 18.68), Vector3(0.0, 180.0, 0.0), Vector3.ONE * 1.25)
	_spawn_prop(root, props_proto, "BaroqueCrest", Vector3(-8.16, 6.76, 15.5), Vector3(0.0, 90.0, 0.0), Vector3.ONE * 0.92)
	_spawn_prop(root, props_proto, "BaroqueCrest", Vector3(8.16, 6.76, 15.5), Vector3(0.0, -90.0, 0.0), Vector3.ONE * 0.92)

	# 2 Shootable Swinging Ship's Bells (Forecastle Belfry + Poop Deck Watch Bell)
	_add_shootable_belfry(root, Vector3(-1.85, 6.20, -13.85), 0.0, 1.0, mat_dark_oak, mat_brass, mat_iron, mat_rope)
	_add_shootable_belfry(root, Vector3(2.35, 6.20, 13.15), 180.0, 1.0, mat_dark_oak, mat_brass, mat_iron, mat_rope)

	# Forecastle Galley Brick & Iron Smoke Stack (matching blacktide.pgmap [5.65..6.15, 6.2..7.75, -16.95..-16.45])
	_add_box(root, Vector3(5.65, 6.20, -16.95), Vector3(6.15, 7.55, -16.45), mat_brick)
	_add_box(root, Vector3(5.60, 7.52, -17.00), Vector3(6.20, 7.75, -16.40), mat_iron, false)
	for strut_x: float in [5.70, 6.10]:
		for strut_z: float in [-16.90, -16.50]:
			_add_box(root, Vector3(strut_x - 0.03, 7.72, strut_z - 0.03), Vector3(strut_x + 0.03, 7.90, strut_z + 0.03), mat_iron, false)
	_add_cylinder(root, Vector3(5.90, 7.92, -16.70), 0.34, 0.12, mat_iron)

	_spawn_prop(root, props_proto, "RopeCoil", Vector3(-6.4, 6.20, -16.8))
	_spawn_prop(root, props_proto, "RopeCoil", Vector3(6.4, 6.20, 16.8))
	for sx_a: float in [-1.0, 1.0]:
		_add_box(root, Vector3(sx_a * 7.45 - (1.25 if sx_a < 0.0 else 0.0), 7.26, -16.35), Vector3(sx_a * 7.45 + (0.0 if sx_a < 0.0 else 1.25), 7.52, -15.95), mat_dark_oak, false)
		_add_box(root, Vector3(sx_a * 8.68 - 0.08, 7.24, -16.37), Vector3(sx_a * 8.68 + 0.08, 7.54, -15.93), mat_brass, false)
		_spawn_prop(root, props_proto, "Anchor", Vector3(sx_a * 8.56, 5.85, -16.15), Vector3(0.0, 0.0, sx_a * -6.0))
		_emit_rope(rig_st, Vector3(sx_a * 8.56, 7.28, -16.15), Vector3(sx_a * 8.56, 5.95, -16.15), 0.032, 0.02, 4)
		_emit_rope(rig_st, Vector3(sx_a * 8.48, 5.82, -16.15), Vector3(sx_a * 7.95, 4.95, -17.55), 0.042, 0.14, 7)

	# Cutwater prow timber knee + Gilded Crowned Valkyrie Figurehead
	_add_box(root, Vector3(-0.26, 3.20, -19.25), Vector3(0.26, 6.45, -18.55), mat_dark_oak, false)
	_add_box(root, Vector3(-0.30, 4.80, -19.30), Vector3(0.30, 6.20, -19.18), mat_frieze, false)
	_spawn_prop(root, props_proto, "Figurehead", Vector3(0.0, 5.45, -19.25), Vector3(-12.0, 0.0, 0.0), Vector3.ONE * 1.22)

	# Quarterdeck Grand Ship's Helm Wheel (10-spoke double-rimmed wheel with grip handles) & Illuminated Binnacle
	_add_grand_helm_and_binnacle(root, rig_st, mat_mahogany, mat_rail, mat_dark_oak, mat_brass, mat_frieze, mat_rope, mat_parchment, mat_lantern)

	# --- 6 Walkable Timber Staircases (exact match to blacktide.pgmap ramps across all 4 decks) ---
	_add_ramp_stairs(root, 2.05, 4.15, -12.2, -3.2, -6.2, 0.0, mat_deck, mat_dark_oak)
	_add_ramp_stairs(root, -4.15, -2.05, 12.2, -3.2, 6.2, 0.0, mat_deck, mat_dark_oak)
	_add_ramp_stairs(root, -6.75, -4.25, -7.0, 0.0, -14.0, 3.6, mat_deck, mat_dark_oak)
	_add_ramp_stairs(root, 4.25, 6.75, 7.0, 0.0, 14.0, 3.6, mat_deck, mat_dark_oak)
	_add_ramp_stairs(root, 4.4, 7.0, -8.0, 3.6, -13.0, 6.2, mat_deck, mat_dark_oak)
	_add_ramp_stairs(root, -7.0, -4.4, 7.5, 3.6, 12.5, 6.2, mat_deck, mat_dark_oak)

	# --- Masts (extending down to Orlop Hold y = -3.2), Yards, Sails, Rigging & Bowsprit ---
	_add_box(root, Vector3(-0.7, -3.2, -9.7), Vector3(0.7, 14.0, -8.3), mat_spar, true, false)
	_add_box(root, Vector3(-0.75, -3.2, 2.25), Vector3(0.75, 16.0, 3.75), mat_spar, true, false)
	_add_cylinder(root, Vector3(0.0, -1.6, -9.0), 0.68, 3.2, mat_spar)
	_add_cylinder(root, Vector3(0.0, -1.6, 3.0), 0.74, 3.2, mat_spar)
	_add_mast(root, rig_st, Vector3(0.0, 0.0, -9.0), 0.66, 22.0, 11.8, mat_spar, mat_sail, mat_mast_hoop, null)
	_add_mast(root, rig_st, Vector3(0.0, 0.0, 3.0), 0.72, 26.0, 13.8, mat_spar, mat_sail, mat_mast_hoop, mat_flag)
	var sprit := MeshInstance3D.new()
	var sprit_mesh := CylinderMesh.new()
	sprit_mesh.top_radius = 0.14
	sprit_mesh.bottom_radius = 0.34
	sprit_mesh.height = 12.0
	sprit.mesh = sprit_mesh
	sprit.material_override = mat_spar
	sprit.position = Vector3(0.0, 8.3, -23.4)
	sprit.rotation_degrees = Vector3(-73.0, 0.0, 0.0)
	root.add_child(sprit)

	# Standing & running longitudinal stays
	_emit_rope(rig_st, Vector3(0.0, 16.9, -9.0), Vector3(0.0, 8.9, -25.2), 0.048, 0.30, 10)
	_emit_rope(rig_st, Vector3(0.0, 21.3, -9.0), Vector3(0.0, 9.8, -28.6), 0.034, 0.36, 10)
	_emit_rope(rig_st, Vector3(0.0, 19.9, 3.0), Vector3(0.0, 6.35, -13.15), 0.052, 0.34, 10)
	_emit_rope(rig_st, Vector3(0.0, 25.1, 3.0), Vector3(0.0, 16.8, -9.0), 0.036, 0.28, 10)
	_emit_rope(rig_st, Vector3(0.0, 9.5, -27.5), Vector3(0.0, 3.6, -18.85), 0.042, 0.18, 8)
	for sx_s: float in [-1.0, 1.0]:
		_emit_rope(rig_st, Vector3(0.0, 9.2, -26.5), Vector3(sx_s * 7.9, 6.8, -18.3), 0.030, 0.22, 8)
		_emit_rope(rig_st, Vector3(0.0, 24.8, 3.0), Vector3(sx_s * 7.9, 7.62, 16.8), 0.034, 0.32, 10)
		_emit_rope(rig_st, Vector3(0.0, 19.8, 3.0), Vector3(sx_s * 7.9, 7.62, 14.2), 0.038, 0.26, 10)
		_emit_rope(rig_st, Vector3(sx_s * 5.8, 10.56, -9.58), Vector3(sx_s * 7.75, 5.02, 1.8), 0.024, 0.42, 9)
		_emit_rope(rig_st, Vector3(sx_s * 4.5, 15.84, -9.58), Vector3(sx_s * 7.75, 5.02, 3.4), 0.020, 0.44, 9)
		_emit_rope(rig_st, Vector3(sx_s * 6.8, 12.48, 2.42), Vector3(sx_s * 7.85, 7.68, 15.8), 0.024, 0.46, 9)
		_emit_rope(rig_st, Vector3(sx_s * 5.3, 18.72, 2.42), Vector3(sx_s * 7.85, 7.68, 17.4), 0.020, 0.48, 9)

	rig_st.generate_normals()
	rig_st.generate_tangents()
	var rigging_mi := MeshInstance3D.new()
	rigging_mi.name = "ShipRigging"
	rigging_mi.mesh = rig_st.commit()
	rigging_mi.material_override = mat_rope_uv
	root.add_child(rigging_mi)

	cannon_proto.free()
	props_proto.free()

	# --- Warm Brass Ship Lanterns across all 4 decks & interior rooms ---
	var lantern_positions := [
		# Orlop Hold, Brig & Powder Magazine
		Vector3(-4.6, -0.65, -15.2),
		Vector3(0.0, -0.65, -8.5),
		Vector3(0.0, -0.65, 0.0),
		Vector3(0.0, -0.65, 8.5),
		Vector3(4.6, -0.65, 15.2),
		# Gun Deck, Armory & Crew Mess
		Vector3(4.2, 2.85, -15.8),
		Vector3(-2.6, 2.95, -12.5),
		Vector3(2.6, 2.95, -4.8),
		Vector3(-2.6, 2.95, 0.5),
		Vector3(2.6, 2.95, 7.5),
		Vector3(-4.2, 2.85, 15.8),
		# Main Deck, Kambuz & Great Cabin
		Vector3(-5.6, 5.45, -15.8),
		Vector3(1.8, 5.48, -15.4),
		Vector3(-2.2, 5.48, 15.6),
		Vector3(5.6, 5.45, 15.8),
		# Forecastle & Quarterdeck
		Vector3(-6.8, 7.85, 17.4),
		Vector3(6.8, 7.85, 17.4),
		Vector3(0.0, 7.85, -17.4),
	]
	for lp: Vector3 in lantern_positions:
		_add_lantern(root, lp, mat_brass, mat_lantern)

	# --- Animated Caribbean Ocean Shader Plane (clipped to exterior of hull) ---
	var sea := MeshInstance3D.new()
	sea.name = "Ocean"
	var sea_mesh := PlaneMesh.new()
	sea_mesh.size = Vector2(520.0, 520.0)
	sea_mesh.subdivide_width = 160
	sea_mesh.subdivide_depth = 160
	var sea_shader := Shader.new()
	sea_shader.code = OCEAN_SHADER_CODE
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = sea_shader
	sea.mesh = sea_mesh
	sea.material_override = sea_mat
	sea.position = Vector3(0.0, -1.35, 0.0)
	root.add_child(sea)

	return sea


static func _add_box(
	root: Node3D,
	bmin: Vector3,
	bmax: Vector3,
	mat: Material,
	solid: bool = true,
	visible_mesh: bool = true
) -> void:
	var sz := bmax - bmin
	if sz.x <= 0.002 or sz.y <= 0.002 or sz.z <= 0.002:
		return
	var center := (bmin + bmax) * 0.5
	if visible_mesh:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = mat
		mi.position = center
		root.add_child(mi)
	if solid and root.has_meta(META_SOLID_BODY):
		var sb: StaticBody3D = root.get_meta(META_SOLID_BODY)
		if sb != null:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = sz
			cs.shape = shape
			cs.position = center
			sb.add_child(cs)


static func _add_wall_z(
	root: Node3D,
	z0: float,
	z1: float,
	y0: float,
	y1: float,
	x0: float,
	x1: float,
	openings: Array,
	mat: Material
) -> void:
	var xs: Array[float] = [x0, x1]
	for op in openings:
		var ox0 := clampf(float(op[0]), x0, x1)
		var ox1 := clampf(float(op[1]), x0, x1)
		xs.append(ox0)
		xs.append(ox1)
	xs.sort()
	for i in range(xs.size() - 1):
		var sx0 := xs[i]
		var sx1 := xs[i + 1]
		if sx1 - sx0 < 0.01:
			continue
		var xm := 0.5 * (sx0 + sx1)
		var blocked: Array[Vector2] = []
		for op in openings:
			if xm > float(op[0]) and xm < float(op[1]):
				blocked.append(Vector2(clampf(float(op[2]), y0, y1), clampf(float(op[3]), y0, y1)))
		blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var cy := y0
		for seg: Vector2 in blocked:
			if seg.x - cy > 0.01:
				_add_box(root, Vector3(sx0, cy, z0), Vector3(sx1, seg.x, z1), mat)
			cy = maxf(cy, seg.y)
		if y1 - cy > 0.01:
			_add_box(root, Vector3(sx0, cy, z0), Vector3(sx1, y1, z1), mat)


static func _add_wall_x(
	root: Node3D,
	x0: float,
	x1: float,
	y0: float,
	y1: float,
	z0: float,
	z1: float,
	openings: Array,
	mat: Material
) -> void:
	var zs: Array[float] = [z0, z1]
	for op in openings:
		var oz0 := clampf(float(op[0]), z0, z1)
		var oz1 := clampf(float(op[1]), z0, z1)
		zs.append(oz0)
		zs.append(oz1)
	zs.sort()
	for i in range(zs.size() - 1):
		var sz0 := zs[i]
		var sz1 := zs[i + 1]
		if sz1 - sz0 < 0.01:
			continue
		var zm := 0.5 * (sz0 + sz1)
		var blocked: Array[Vector2] = []
		for op in openings:
			if zm > float(op[0]) and zm < float(op[1]):
				blocked.append(Vector2(clampf(float(op[2]), y0, y1), clampf(float(op[3]), y0, y1)))
		blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var cy := y0
		for seg: Vector2 in blocked:
			if seg.x - cy > 0.01:
				_add_box(root, Vector3(x0, cy, sz0), Vector3(x1, seg.x, sz1), mat)
			cy = maxf(cy, seg.y)
		if y1 - cy > 0.01:
			_add_box(root, Vector3(x0, cy, sz0), Vector3(x1, y1, sz1), mat)


static func _add_shootable_window_z(
	root: Node3D,
	z_center: float,
	x0: float,
	x1: float,
	y0: float,
	y1: float,
	frame_mat: Material,
	brass_mat: Material,
	glass_mat: Material
) -> void:
	var f := 0.07
	_add_box(root, Vector3(x0 - f, y0 - f, z_center - 0.14), Vector3(x1 + f, y0, z_center + 0.14), frame_mat, false)
	_add_box(root, Vector3(x0 - f, y1, z_center - 0.14), Vector3(x1 + f, y1 + f, z_center + 0.14), frame_mat, false)
	_add_box(root, Vector3(x0 - f, y0, z_center - 0.14), Vector3(x0, y1, z_center + 0.14), frame_mat, false)
	_add_box(root, Vector3(x1, y0, z_center - 0.14), Vector3(x1 + f, y1, z_center + 0.14), frame_mat, false)

	var w := x1 - x0
	var h := y1 - y0
	var pane_body := StaticBody3D.new()
	pane_body.name = "WindowGlassPane"
	pane_body.collision_layer = GLASS_LAYER
	pane_body.collision_mask = 0
	pane_body.position = Vector3(0.5 * (x0 + x1), 0.5 * (y0 + y1), z_center)
	root.add_child(pane_body)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, h, 0.09)
	cs.shape = shape
	pane_body.add_child(cs)

	var glass_mi := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(w, h, 0.025)
	glass_mi.mesh = gm
	glass_mi.material_override = glass_mat
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane_body.add_child(glass_mi)

	var v_bar := MeshInstance3D.new()
	var vbm := BoxMesh.new()
	vbm.size = Vector3(0.024, h, 0.036)
	v_bar.mesh = vbm
	v_bar.material_override = brass_mat
	pane_body.add_child(v_bar)

	var h_bar := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(w, 0.024, 0.036)
	h_bar.mesh = hbm
	h_bar.material_override = brass_mat
	pane_body.add_child(h_bar)


static func _add_shootable_window_x(
	root: Node3D,
	x_center: float,
	z0: float,
	z1: float,
	y0: float,
	y1: float,
	frame_mat: Material,
	brass_mat: Material,
	glass_mat: Material
) -> void:
	var f := 0.07
	_add_box(root, Vector3(x_center - 0.14, y0 - f, z0 - f), Vector3(x_center + 0.14, y0, z1 + f), frame_mat, false)
	_add_box(root, Vector3(x_center - 0.14, y1, z0 - f), Vector3(x_center + 0.14, y1 + f, z1 + f), frame_mat, false)
	_add_box(root, Vector3(x_center - 0.14, y0, z0 - f), Vector3(x_center + 0.14, y1, z0), frame_mat, false)
	_add_box(root, Vector3(x_center - 0.14, y0, z1), Vector3(x_center + 0.14, y1, z1 + f), frame_mat, false)

	var d := z1 - z0
	var h := y1 - y0
	var pane_body := StaticBody3D.new()
	pane_body.name = "WindowGlassPane"
	pane_body.collision_layer = GLASS_LAYER
	pane_body.collision_mask = 0
	pane_body.position = Vector3(x_center, 0.5 * (y0 + y1), 0.5 * (z0 + z1))
	root.add_child(pane_body)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.09, h, d)
	cs.shape = shape
	pane_body.add_child(cs)

	var glass_mi := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.025, h, d)
	glass_mi.mesh = gm
	glass_mi.material_override = glass_mat
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane_body.add_child(glass_mi)

	var v_bar := MeshInstance3D.new()
	var vbm := BoxMesh.new()
	vbm.size = Vector3(0.036, h, 0.024)
	v_bar.mesh = vbm
	v_bar.material_override = brass_mat
	pane_body.add_child(v_bar)

	var h_bar := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(0.036, 0.024, d)
	h_bar.mesh = hbm
	h_bar.material_override = brass_mat
	pane_body.add_child(h_bar)


static func _build_orlop_rooms(
	root: Node3D,
	props_proto: Node3D,
	dark_oak: Material,
	rail: Material,
	crate_mat: Material,
	iron: Material,
	brass: Material,
	copper: Material,
	glass: Material,
	linen: Material
) -> void:
	# 1. Ship's Brig / Karcer (Bow Port, x in [-7.5, -1.8], z in [-18.0, -12.6])
	var brig_z_ops := [
		[-6.80, -6.12, -2.15, -0.85],
		[-5.98, -5.30, -2.15, -0.85],
		[-5.16, -4.48, -2.15, -0.85],
		[-4.34, -3.66, -2.15, -0.85],
		[-3.52, -2.84, -2.15, -0.85],
	]
	var brig_x_ops := [
		[-17.30, -16.62, -2.15, -0.85],
		[-16.48, -15.80, -2.15, -0.85],
		[-15.40, -13.60, -3.20, -0.85],
	]
	_add_wall_z(root, -12.75, -12.55, -3.20, -0.25, -7.5, -1.8, brig_z_ops, dark_oak)
	_add_wall_x(root, -1.95, -1.75, -3.20, -0.25, -18.0, -12.55, brig_x_ops, dark_oak)
	# Two solid iron bars + horizontal crossbar (y = -1.12) per 0.68 m slot; gap at (-5.64, -1.5, -11.5) stays open
	for op in brig_z_ops:
		var slot_center := 0.5 * (float(op[0]) + float(op[1]))
		for dx: float in [-0.17, 0.17]:
			_add_box(root, Vector3(slot_center + dx - 0.025, -2.15, -12.675), Vector3(slot_center + dx + 0.025, -0.85, -12.625), iron)
		_add_box(root, Vector3(float(op[0]), -1.15, -12.69), Vector3(float(op[1]), -1.09, -12.61), iron)
	for oi in range(2):
		var op: Array = brig_x_ops[oi]
		var slot_center := 0.5 * (float(op[0]) + float(op[1]))
		for dz: float in [-0.17, 0.17]:
			_add_box(root, Vector3(-1.875, -2.15, slot_center + dz - 0.025), Vector3(-1.825, -0.85, slot_center + dz + 0.025), iron)
		_add_box(root, Vector3(-1.89, -1.15, float(op[0])), Vector3(-1.81, -1.09, float(op[1])), iron)
	# Swung-open iron-barred brig gate leaf hugging the doorway jamb (z in [-13.60, -13.52]); solid like the server
	var gate_z0 := -13.56
	for gi in range(5):
		_add_cylinder(root, Vector3(-1.68 + float(gi) * 0.22, -2.02, gate_z0), 0.022, 2.30, iron)
	_add_box(root, Vector3(-1.72, -3.12, gate_z0 - 0.04), Vector3(-0.76, -3.02, gate_z0 + 0.04), iron, false)
	_add_box(root, Vector3(-1.72, -0.96, gate_z0 - 0.04), Vector3(-0.76, -0.86, gate_z0 + 0.04), iron, false)
	_add_box(root, Vector3(-1.75, -3.20, -13.60), Vector3(-0.76, -0.86, -13.52), iron, true, false)
	# Prisoner plank bunk, straw/linen pad & forged wall shackles
	_add_box(root, Vector3(-7.3, -3.20, -17.7), Vector3(-5.4, -2.65, -15.6), rail)
	_add_box(root, Vector3(-7.15, -2.65, -17.55), Vector3(-5.55, -2.54, -15.75), linen, false)
	for sz_s: float in [-17.1, -16.2]:
		_add_cylinder(root, Vector3(-7.42, -1.75, sz_s), 0.07, 0.04, iron)

	# 2. Powder Magazine / Prochownia (Stern Starboard, x in [1.8, 7.5], z in [12.6, 18.0])
	var mag_z_ops := [
		[2.60, 4.10, -2.10, -1.05],
		[4.80, 6.30, -2.10, -1.05],
	]
	_add_wall_z(root, 12.55, 12.75, -3.20, -0.25, 1.8, 7.5, mag_z_ops, dark_oak)
	_add_wall_x(root, 1.75, 1.95, -3.20, -0.25, 12.55, 18.0, [[13.60, 15.40, -3.20, -0.85]], dark_oak)
	for op in mag_z_ops:
		_add_shootable_window_z(root, 12.65, op[0], op[1], op[2], op[3], brass, brass, glass)
	# Swung-open magazine door leaf hugging the jamb (doorway z in [13.60, 15.40] stays clear)
	_add_box(root, Vector3(1.95, -3.18, 15.40), Vector3(2.85, -1.10, 15.50), dark_oak)
	# Copper-hooped gunpowder keg rack (copper hoops used in naval magazines to prevent sparks!)
	_add_box(root, Vector3(5.5, -3.20, 15.2), Vector3(7.2, -1.95, 17.6), rail, true, false)
	_add_box(root, Vector3(5.5, -3.20, 15.2), Vector3(7.2, -2.85, 17.6), dark_oak, false)
	_add_box(root, Vector3(5.5, -2.42, 15.2), Vector3(7.2, -2.30, 17.6), dark_oak, false)
	for kz: float in [15.65, 16.40, 17.15]:
		for ky: float in [-2.58, -2.02]:
			var keg := MeshInstance3D.new()
			var km := CylinderMesh.new()
			km.top_radius = 0.24
			km.bottom_radius = 0.24
			km.height = 0.62
			keg.mesh = km
			keg.material_override = crate_mat
			keg.position = Vector3(6.35, ky, kz)
			keg.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			root.add_child(keg)
			for hx: float in [6.14, 6.56]:
				var hoop := MeshInstance3D.new()
				var hm := CylinderMesh.new()
				hm.top_radius = 0.252
				hm.bottom_radius = 0.252
				hm.height = 0.045
				hoop.mesh = hm
				hoop.material_override = copper
				hoop.position = Vector3(hx, ky, kz)
				hoop.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				root.add_child(hoop)

	# 3. Central Rum & Cargo Hold Stacks (matching blacktide.pgmap cover AABBs)
	for pos: Vector2 in [Vector2(-4.8, -4.2), Vector2(4.8, 4.8), Vector2(-5.2, 3.0), Vector2(5.2, -4.2)]:
		_add_crate(root, Vector3(pos.x, -3.20, pos.y), Vector3(1.70, 1.35, 1.70), crate_mat, iron)
	for rc: Vector2 in [Vector2(-3.2, -9.5), Vector2(3.2, 9.5)]:
		_spawn_prop(root, props_proto, "RopeCoil", Vector3(rc.x, -3.20, rc.y))
	for bc: Vector2 in [Vector2(-6.4, -0.8), Vector2(6.4, 8.2)]:
		_add_barrel_cluster(root, Vector3(bc.x, -3.20, bc.y), crate_mat, iron)


static func _build_gun_deck_rooms(
	root: Node3D,
	dark_oak: Material,
	rail: Material,
	mahogany: Material,
	crate_mat: Material,
	iron: Material,
	brass: Material,
	linen: Material,
	glass: Material
) -> void:
	# 1. Armory & Surgeon's Berth / Zbrojownia & Lazaret (Bow Starboard, x in [0.8, 7.5], z in [-18.0, -13.6])
	var armory_z_ops := [
		[1.80, 3.60, 0.0, 2.45],
		[4.40, 6.50, 1.05, 2.05],
	]
	var armory_x_ops := [
		[-16.80, -14.80, 1.05, 2.05],
	]
	_add_wall_z(root, -13.70, -13.50, 0.0, 3.35, 0.8, 7.5, armory_z_ops, dark_oak)
	_add_wall_x(root, 0.70, 0.90, 0.0, 3.35, -18.0, -13.50, armory_x_ops, dark_oak)
	_add_shootable_window_z(root, -13.60, 4.40, 6.50, 1.05, 2.05, rail, brass, glass)
	_add_shootable_window_x(root, 0.80, -16.80, -14.80, 1.05, 2.05, rail, brass, glass)

	# Swung-open armory door leaf hugging the jamb (doorway x in [1.80, 3.60] stays clear)
	_add_box(root, Vector3(3.60, 0.05, -14.60), Vector3(3.70, 2.40, -13.70), rail)

	# Surgeon's operating table ([4.8, 0.0, -17.5]..[7.1, 0.95, -15.8]) + surgical linen & apothecary bottles
	_add_box(root, Vector3(4.8, 0.0, -17.5), Vector3(7.1, 0.95, -15.8), rail, true, false)
	_add_box(root, Vector3(4.8, 0.84, -17.5), Vector3(7.1, 0.95, -15.8), mahogany, false)
	for lx: float in [4.95, 6.95]:
		for lz: float in [-17.35, -15.95]:
			_add_box(root, Vector3(lx - 0.07, 0.0, lz - 0.07), Vector3(lx + 0.07, 0.84, lz + 0.07), dark_oak, false)
	_add_box(root, Vector3(5.05, 0.95, -17.32), Vector3(6.85, 0.99, -16.05), linen, false)
	_add_cylinder(root, Vector3(6.82, 1.09, -17.28), 0.07, 0.22, brass)

	# Armory bow-wall weapon rack holding real 3D Flintlocks, Cutlasses & Blunderbuss!
	_add_box(root, Vector3(1.55, 0.95, -17.96), Vector3(4.35, 2.15, -17.82), dark_oak, false)
	_add_box(root, Vector3(1.50, 1.18, -17.92), Vector3(4.40, 1.28, -17.70), rail, false)
	_add_box(root, Vector3(1.50, 1.86, -17.92), Vector3(4.40, 1.96, -17.70), rail, false)
	for w_i in range(4):
		var slot := Node3D.new()
		slot.position = Vector3(1.92 + float(w_i) * 0.68, 1.54, -17.72)
		slot.rotation_degrees = Vector3(0.0, 90.0, 18.0)
		root.add_child(slot)
		BlacktideModels.attach_weapon_mesh(slot, w_i % 3, false, 0)

	# 2. Crew Mess / Kubryk (Stern Port, x in [-7.5, -0.8], z in [13.6, 18.0])
	var mess_z_ops := [
		[-6.50, -4.40, 1.05, 2.05],
		[-3.60, -1.80, 0.0, 2.45],
	]
	var mess_x_ops := [
		[14.80, 16.80, 1.05, 2.05],
	]
	_add_wall_z(root, 13.50, 13.70, 0.0, 3.35, -7.5, -0.8, mess_z_ops, dark_oak)
	_add_wall_x(root, -0.90, -0.70, 0.0, 3.35, 13.50, 18.0, mess_x_ops, dark_oak)
	_add_shootable_window_z(root, 13.60, -6.50, -4.40, 1.05, 2.05, rail, brass, glass)
	_add_shootable_window_x(root, -0.80, 14.80, 16.80, 1.05, 2.05, rail, brass, glass)

	# Swung-open crew mess door leaf hugging the jamb (doorway x in [-3.60, -1.80] stays clear)
	_add_box(root, Vector3(-1.80, 0.05, 13.70), Vector3(-1.70, 2.40, 14.60), rail)

	# Trestle mess table & benches ([-6.2, 0.0, 15.2]..[-3.2, 0.88, 17.2]) + pewter mugs & plates
	_add_box(root, Vector3(-6.2, 0.0, 15.2), Vector3(-3.2, 0.88, 17.2), rail, true, false)
	_add_box(root, Vector3(-6.15, 0.78, 15.55), Vector3(-3.25, 0.88, 16.85), crate_mat, false)
	_add_box(root, Vector3(-6.05, 0.44, 15.18), Vector3(-3.35, 0.52, 15.46), rail, false)
	_add_box(root, Vector3(-6.05, 0.44, 16.94), Vector3(-3.35, 0.52, 17.22), rail, false)
	for tx: float in [-5.85, -3.55]:
		_add_box(root, Vector3(tx - 0.08, 0.0, 15.65), Vector3(tx + 0.08, 0.78, 16.75), dark_oak, false)
	for mx: float in [-5.65, -4.75, -3.85]:
		_add_cylinder(root, Vector3(mx, 0.90, 15.86), 0.14, 0.025, iron)
		_add_cylinder(root, Vector3(mx + 0.22, 0.96, 16.45), 0.055, 0.14, brass)


static func _add_companionway_hoods(root: Node3D, timber: Material, trim: Material, coaming: Material) -> void:
	# Hooded Main Deck housings over the two Gun Deck stairwells.
	# Per hood: x0, x1, wall z0, wall z1, back wall z0, back wall z1, roof z0, roof z1, coaming side z0, z1, coaming entry z0, z1
	var hoods := [
		[-6.96, -4.04, -14.0, -6.84, -7.00, -6.84, -13.6, -6.84, -13.0, -7.0, -7.18, -7.0],
		[4.04, 6.96, 6.84, 14.0, 6.84, 7.00, 6.84, 13.6, 7.0, 13.0, 7.0, 7.18],
	]
	for h: Array in hoods:
		var x0: float = h[0]
		var x1: float = h[1]
		_add_box(root, Vector3(x0, 3.60, h[2]), Vector3(x0 + 0.16, 5.85, h[3]), timber)
		_add_box(root, Vector3(x1 - 0.16, 3.60, h[2]), Vector3(x1, 5.85, h[3]), timber)
		_add_box(root, Vector3(x0, 3.60, h[4]), Vector3(x1, 5.85, h[5]), timber)
		_add_box(root, Vector3(x0, 5.85, h[6]), Vector3(x1, 6.00, h[7]), timber)
		# Moulded eaves under and over the roof slab
		_add_box(root, Vector3(x0 - 0.06, 5.78, h[6]), Vector3(x1 + 0.06, 5.85, h[7]), trim, false)
		_add_box(root, Vector3(x0 - 0.06, 5.98, h[6] - 0.04), Vector3(x1 + 0.06, 6.04, h[7] + 0.04), trim, false)
		# Dark oak coaming beams framing the Gun Deck ceiling cutout (y 3.35..3.60)
		var cut_x0 := x0 + 0.16
		var cut_x1 := x1 - 0.16
		_add_box(root, Vector3(cut_x0, 3.35, minf(h[8], h[9])), Vector3(cut_x0 + 0.18, 3.60, maxf(h[8], h[9])), coaming, false)
		_add_box(root, Vector3(cut_x1 - 0.18, 3.35, minf(h[8], h[9])), Vector3(cut_x1, 3.60, maxf(h[8], h[9])), coaming, false)
		_add_box(root, Vector3(cut_x0, 3.35, h[10]), Vector3(cut_x1, 3.60, h[11]), coaming, false)


static func _build_kambuz(
	root: Node3D,
	dark_oak: Material,
	rail: Material,
	brick: Material,
	iron: Material,
	brass: Material,
	copper: Material,
	ember: Material,
	glass: Material
) -> void:
	# Ship's Galley / Kambuz (Under Forecastle, x in [-3.6, 7.5], z in [-18.0, -13.4])
	var galley_z_ops := [
		[-2.80, -0.60, 4.55, 5.45],
		[0.20, 2.00, 3.60, 5.45],
		[2.80, 4.60, 4.55, 5.45],
	]
	_add_wall_z(root, -13.50, -13.30, 3.60, 5.95, -3.6, 7.5, galley_z_ops, dark_oak)
	_add_wall_x(root, -3.70, -3.50, 3.60, 5.95, -18.0, -13.30, [[-16.60, -15.00, 3.60, 5.45]], dark_oak)
	_add_shootable_window_z(root, -13.40, -2.80, -0.60, 4.55, 5.45, rail, brass, glass)
	_add_shootable_window_z(root, -13.40, 2.80, 4.60, 4.55, 5.45, rail, brass, glass)

	# Swung-open galley door leaf hugging the jamb (doorway x in [0.20, 2.00] stays clear)
	_add_box(root, Vector3(2.00, 3.64, -14.40), Vector3(2.10, 5.44, -13.50), rail)

	# Brick hearth & cast-iron range stove ([4.6, 3.6, -17.8]..[7.2, 4.85, -15.6])
	_add_box(root, Vector3(4.6, 3.60, -17.8), Vector3(7.2, 4.85, -15.6), brick, true, false)
	_add_box(root, Vector3(4.56, 4.72, -17.84), Vector3(7.24, 4.85, -15.56), iron, false)
	# Recessed firebox: brick piers/lintel/sill frame a 0.14 m deep cavity (opening z -17.32..-16.12, y 3.82..4.38)
	_add_box(root, Vector3(4.60, 3.60, -17.80), Vector3(7.20, 4.72, -17.32), brick, false)
	_add_box(root, Vector3(4.60, 3.60, -16.12), Vector3(7.20, 4.72, -15.60), brick, false)
	_add_box(root, Vector3(4.60, 3.60, -17.32), Vector3(7.20, 3.82, -16.12), brick, false)
	_add_box(root, Vector3(4.60, 4.38, -17.32), Vector3(7.20, 4.72, -16.12), brick, false)
	_add_box(root, Vector3(4.80, 3.82, -17.32), Vector3(7.20, 4.38, -16.12), brick, false)
	_add_box(root, Vector3(4.74, 3.82, -17.32), Vector3(4.80, 4.38, -16.12), iron, false)
	# Embers and charred logs tucked inside the hearth, fire grate bars across the opening
	_add_box(root, Vector3(4.64, 3.82, -17.22), Vector3(4.74, 3.92, -16.22), ember, false)
	for log_z: float in [-16.95, -16.55]:
		_add_box(root, Vector3(4.66, 3.92, log_z - 0.06), Vector3(4.74, 4.04, log_z + 0.06), iron, false)
	for grate_y: float in [3.95, 4.10, 4.25]:
		_add_box(root, Vector3(4.58, grate_y - 0.018, -17.32), Vector3(4.64, grate_y + 0.018, -16.12), iron, false)
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.52, 0.16)
	fire_light.light_energy = 2.6
	fire_light.omni_range = 8.5
	fire_light.position = Vector3(4.15, 4.25, -16.72)
	root.add_child(fire_light)

	# Simmering copper & cast-iron cauldrons + brick smoke hood & flue rising into Forecastle stack
	_add_cylinder(root, Vector3(5.00, 5.08, -17.15), 0.34, 0.46, iron)
	_add_cylinder(root, Vector3(5.00, 5.32, -17.15), 0.36, 0.05, brass)
	_add_cylinder(root, Vector3(6.70, 5.04, -15.95), 0.28, 0.38, copper)
	# Iron corner rods carry the brick smoke hood; flue is centred on the Forecastle stack (5.90, -16.70)
	for rod_x: float in [5.48, 6.32]:
		for rod_z: float in [-17.08, -16.32]:
			_add_box(root, Vector3(rod_x - 0.035, 4.85, rod_z - 0.035), Vector3(rod_x + 0.035, 5.32, rod_z + 0.035), iron, false)
	_add_box(root, Vector3(5.36, 5.26, -17.24), Vector3(6.44, 5.32, -16.16), iron, false)
	_add_box(root, Vector3(5.40, 5.30, -17.20), Vector3(6.40, 5.65, -16.20), brick, false)
	_add_box(root, Vector3(5.65, 5.65, -16.95), Vector3(6.15, 6.28, -16.45), brick, false)

	# Cook's butcher prep table ([-0.8, 3.6, -17.6]..[2.4, 4.48, -16.3]) + overhead copper pot rack
	_add_box(root, Vector3(-0.8, 3.60, -17.6), Vector3(2.4, 4.48, -16.3), rail, true, false)
	_add_box(root, Vector3(-0.8, 4.38, -17.6), Vector3(2.4, 4.48, -16.3), rail, false)
	for lx: float in [-0.65, 2.25]:
		for lz: float in [-17.45, -16.45]:
			_add_box(root, Vector3(lx - 0.08, 3.60, lz - 0.08), Vector3(lx + 0.08, 4.38, lz + 0.08), dark_oak, false)
	_add_box(root, Vector3(-0.35, 4.48, -17.25), Vector3(0.45, 4.54, -16.65), dark_oak, false)
	_add_cylinder(root, Vector3(1.15, 4.62, -17.05), 0.18, 0.28, copper)
	_add_cylinder(root, Vector3(1.85, 4.58, -16.80), 0.14, 0.20, brass)
	# Overhead hanging copper skillets & pots
	_add_box(root, Vector3(-0.6, 5.62, -17.02), Vector3(2.2, 5.68, -16.94), iron, false)
	for px: float in [-0.2, 0.6, 1.4, 1.95]:
		_add_cylinder(root, Vector3(px, 5.42, -16.98), 0.13, 0.16, copper)


static func _build_captains_cabin(
	root: Node3D,
	mahogany: Material,
	dark_oak: Material,
	rail: Material,
	brass: Material,
	frieze: Material,
	velvet: Material,
	linen: Material,
	parchment: Material,
	glow: Material,
	glass: Material
) -> void:
	# Captain's Great Cabin / Kabina Kapitańska (Under Quarterdeck, x in [-7.5, 3.6], z in [13.4, 18.0])
	var cabin_z_ops := [
		[-4.00, -2.20, 4.50, 5.42],
		[-1.60, 0.40, 3.60, 5.50],
		[1.00, 2.90, 4.50, 5.42],
	]
	_add_wall_z(root, 13.30, 13.50, 3.60, 5.95, -7.5, 3.6, cabin_z_ops, mahogany)
	_add_wall_x(root, 3.50, 3.70, 3.60, 5.95, 13.30, 18.0, [[15.00, 16.80, 3.60, 5.45]], mahogany)
	_add_box(root, Vector3(-7.45, 5.52, 13.24), Vector3(3.55, 5.82, 13.32), frieze, false)
	_add_shootable_window_z(root, 13.40, -4.00, -2.20, 4.50, 5.42, mahogany, brass, glass)
	_add_shootable_window_z(root, 13.40, 1.00, 2.90, 4.50, 5.42, mahogany, brass, glass)

	# Swung-open paneled mahogany double doors welcoming players into the Great Cabin
	_add_box(root, Vector3(-1.70, 3.64, 13.50), Vector3(-1.60, 5.44, 14.34), mahogany)
	_add_box(root, Vector3(0.40, 3.64, 13.50), Vector3(0.50, 5.44, 14.34), mahogany)

	# 1. Mahogany Chart & War Table ([-2.6, 3.6, 15.2]..[0.4, 4.46, 16.6]) + sea chart & brass candelabra
	_add_box(root, Vector3(-2.6, 3.60, 15.2), Vector3(0.4, 4.46, 16.6), mahogany, true, false)
	_add_box(root, Vector3(-2.6, 4.36, 15.2), Vector3(0.4, 4.46, 16.6), mahogany, false)
	_add_box(root, Vector3(-2.64, 4.38, 15.16), Vector3(0.44, 4.44, 16.64), brass, false)
	for lx: float in [-2.42, 0.22]:
		for lz: float in [15.38, 16.42]:
			_add_cylinder(root, Vector3(lx, 3.98, lz), 0.09, 0.76, dark_oak)
	# Rolled sea chart parchment, brass compass & candle on the table
	_add_box(root, Vector3(-1.95, 4.46, 15.46), Vector3(-0.35, 4.49, 16.34), parchment, false)
	_add_cylinder(root, Vector3(-0.12, 4.50, 15.65), 0.11, 0.06, brass)
	_add_cylinder(root, Vector3(-2.22, 4.58, 15.62), 0.05, 0.24, brass)
	var candle := MeshInstance3D.new()
	var csm := SphereMesh.new()
	csm.radius = 0.06
	csm.height = 0.13
	candle.mesh = csm
	candle.material_override = glow
	candle.position = Vector3(-2.22, 4.74, 15.62)
	root.add_child(candle)

	# High-backed crimson-velvet Captain's Chair tucked behind chart table
	_add_box(root, Vector3(-1.45, 3.60, 16.72), Vector3(-0.75, 4.08, 17.28), mahogany, false)
	_add_box(root, Vector3(-1.42, 4.08, 16.75), Vector3(-0.78, 4.16, 17.25), velvet, false)
	_add_box(root, Vector3(-1.45, 4.08, 17.20), Vector3(-0.75, 5.05, 17.30), mahogany, false)
	_add_box(root, Vector3(-1.36, 4.20, 17.16), Vector3(-0.84, 4.94, 17.21), velvet, false)

	# 2. Four-Poster Canopy Berth ([-7.3, 3.6, 15.4]..[-5.0, 4.35, 17.7])
	_add_box(root, Vector3(-7.3, 3.60, 15.4), Vector3(-5.0, 4.18, 17.7), mahogany)
	_add_box(root, Vector3(-7.20, 4.18, 15.50), Vector3(-5.10, 4.35, 17.60), velvet, false)
	_add_box(root, Vector3(-7.12, 4.35, 17.12), Vector3(-5.18, 4.52, 17.52), linen, false)
	for px: float in [-7.24, -5.06]:
		for pz: float in [15.46, 17.64]:
			_add_cylinder(root, Vector3(px, 4.72, pz), 0.055, 2.16, mahogany)
	_add_box(root, Vector3(-7.30, 5.72, 15.40), Vector3(-5.00, 5.84, 17.70), velvet, false)

	# 3. Mahogany Bookcase & Brass-Bound Sea Chest ([-7.3, 3.6, 13.7]..[-5.8, 5.55, 14.9])
	_add_box(root, Vector3(-7.3, 3.60, 13.7), Vector3(-5.8, 5.55, 14.9), mahogany)
	for sy: float in [4.15, 4.65, 5.15]:
		_add_box(root, Vector3(-5.82, sy - 0.03, 13.76), Vector3(-5.74, sy + 0.03, 14.84), brass, false)
		_add_box(root, Vector3(-5.81, sy + 0.04, 13.84), Vector3(-5.76, sy + 0.34, 14.74), velvet, false)
	_add_box(root, Vector3(-5.45, 3.60, 13.82), Vector3(-4.45, 4.12, 14.48), rail, false)
	_add_box(root, Vector3(-5.47, 4.06, 13.80), Vector3(-4.43, 4.14, 14.50), brass, false)


static func _add_shootable_belfry(
	root: Node3D,
	base: Vector3,
	rot_y_deg: float,
	scl: float,
	wood_mat: Material,
	brass_mat: Material,
	iron_mat: Material,
	rope_mat: Material
) -> void:
	var belfry := Node3D.new()
	belfry.name = "ShipBelfry"
	belfry.position = base
	belfry.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	belfry.scale = Vector3.ONE * scl
	root.add_child(belfry)

	# Solid oak plinth & twin carved belfry posts + top arched headbeam
	_add_box(root, base + Vector3(-0.46 * scl, 0.0, -0.26 * scl), base + Vector3(0.46 * scl, 0.16 * scl, 0.26 * scl), wood_mat)
	for sx: float in [-0.36, 0.36]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.11, 1.48, 0.13)
		post.mesh = pm
		post.material_override = wood_mat
		post.position = Vector3(sx, 0.86, 0.0)
		belfry.add_child(post)
		_add_cylinder(belfry, Vector3(sx, 1.66, 0.0), 0.055, 0.12, brass_mat)
	var headbeam := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(0.96, 0.14, 0.18)
	headbeam.mesh = hbm
	headbeam.material_override = wood_mat
	headbeam.position = Vector3(0.0, 1.56, 0.0)
	belfry.add_child(headbeam)

	# Swinging bell pivot at yoke axle (rotates around X when shot!)
	var bell_pivot := Node3D.new()
	bell_pivot.name = "BellPivot"
	bell_pivot.position = Vector3(0.0, 1.42, 0.0)
	belfry.add_child(bell_pivot)

	_add_cylinder(bell_pivot, Vector3(0.0, 0.0, 0.0), 0.032, 0.68, iron_mat)
	var yoke := bell_pivot.get_child(0) as MeshInstance3D
	yoke.rotation_degrees = Vector3(0.0, 0.0, 90.0)

	# Cast naval-brass bell body (crown + waist + flared sound-bow rim + clapper + lanyard rope)
	var crown := MeshInstance3D.new()
	var crm := CylinderMesh.new()
	crm.top_radius = 0.08
	crm.bottom_radius = 0.15
	crm.height = 0.14
	crown.mesh = crm
	crown.material_override = brass_mat
	crown.position = Vector3(0.0, -0.10, 0.0)
	bell_pivot.add_child(crown)

	var waist := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.15
	wm.bottom_radius = 0.24
	wm.height = 0.28
	waist.mesh = wm
	waist.material_override = brass_mat
	waist.position = Vector3(0.0, -0.30, 0.0)
	bell_pivot.add_child(waist)

	var lip := MeshInstance3D.new()
	var lm := TorusMesh.new()
	lm.inner_radius = 0.19
	lm.outer_radius = 0.265
	lip.mesh = lm
	lip.material_override = brass_mat
	lip.position = Vector3(0.0, -0.44, 0.0)
	bell_pivot.add_child(lip)

	# Crown-hinged clapper pivot so the clapper and lanyard can swing with pendulum lag
	var clapper_pivot := Node3D.new()
	clapper_pivot.name = "ClapperPivot"
	clapper_pivot.position = Vector3(0.0, -0.06, 0.0)
	bell_pivot.add_child(clapper_pivot)

	var clapper := MeshInstance3D.new()
	var clm := SphereMesh.new()
	clm.radius = 0.055
	clm.height = 0.11
	clapper.mesh = clm
	clapper.material_override = iron_mat
	clapper.position = Vector3(0.0, -0.41, 0.0)
	clapper_pivot.add_child(clapper)

	_add_cylinder(clapper_pivot, Vector3(0.0, -0.66, 0.0), 0.016, 0.44, rope_mat)

	# Dedicated shootable StaticBody3D on BELL_LAYER (4) referencing bell_pivot via metadata
	var bell_body := StaticBody3D.new()
	bell_body.name = "ShipBellHitbox"
	bell_body.collision_layer = BELL_LAYER
	bell_body.collision_mask = 0
	bell_body.position = Vector3(0.0, 1.12, 0.0)
	bell_body.set_meta("bell_pivot", bell_pivot)
	bell_body.set_meta("bell_clapper", clapper_pivot)
	belfry.add_child(bell_body)

	var cs := CollisionShape3D.new()
	var cshape := CylinderShape3D.new()
	cshape.radius = 0.29
	cshape.height = 0.62
	cs.shape = cshape
	bell_body.add_child(cs)


static func _add_grand_helm_and_binnacle(
	root: Node3D,
	rig_st: SurfaceTool,
	mahogany: Material,
	rail: Material,
	dark_oak: Material,
	brass: Material,
	frieze: Material,
	rope: Material,
	parchment: Material,
	glow: Material
) -> void:
	# Server AABB match: [-0.85, 6.2, 14.5]..[0.85, 7.85, 16.0]
	_add_box(root, Vector3(-0.85, 6.20, 14.50), Vector3(0.85, 7.85, 16.00), mahogany, true, false)

	# Raised Quarterdeck grate/plinth under helm & binnacle
	_add_box(root, Vector3(-0.88, 6.20, 14.48), Vector3(0.88, 6.34, 16.04), dark_oak, false)
	_add_box(root, Vector3(-0.90, 6.32, 14.46), Vector3(0.90, 6.36, 16.06), brass, false)

	# Illuminated Brass-Hooded Binnacle Compass Cabinet forward of the wheel (z = 14.56..14.96)
	_add_box(root, Vector3(-0.34, 6.34, 14.56), Vector3(0.34, 7.30, 14.96), mahogany, false)
	_add_box(root, Vector3(-0.36, 7.26, 14.54), Vector3(0.36, 7.36, 14.98), frieze, false)
	_add_cylinder(root, Vector3(0.0, 7.50, 14.76), 0.24, 0.30, brass)
	_add_cylinder(root, Vector3(0.0, 7.70, 14.76), 0.10, 0.16, brass)
	_add_cylinder(root, Vector3(0.0, 7.36, 14.76), 0.16, 0.04, parchment)
	var bin_glow := MeshInstance3D.new()
	var bgm := SphereMesh.new()
	bgm.radius = 0.07
	bgm.height = 0.14
	bin_glow.mesh = bgm
	bin_glow.material_override = glow
	bin_glow.position = Vector3(0.0, 7.46, 14.76)
	root.add_child(bin_glow)

	# Twin carved mahogany helm stanchions + rope-wound oak steering barrel drum
	_add_box(root, Vector3(-0.16, 6.34, 15.16), Vector3(0.16, 7.34, 15.32), dark_oak, false)
	_add_box(root, Vector3(-0.16, 6.34, 15.80), Vector3(0.16, 7.34, 15.96), dark_oak, false)
	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.20
	dm.bottom_radius = 0.20
	dm.height = 0.50
	drum.mesh = dm
	drum.material_override = rope
	drum.position = Vector3(0.0, 7.24, 15.56)
	drum.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(drum)
	for sx_w: float in [-1.0, 1.0]:
		_emit_rope(rig_st, Vector3(sx_w * 0.20, 7.18, 15.56), Vector3(sx_w * 1.35, 6.24, 15.58), 0.024, 0.03, 5)
		_add_cylinder(root, Vector3(sx_w * 1.38, 6.24, 15.58), 0.08, 0.06, brass)

	# Grand 10-Spoke Double-Rimmed Mahogany Ship's Helm Wheel with Turned Projecting Grip Handles!
	var wheel_pivot := Node3D.new()
	wheel_pivot.name = "GrandHelmWheel"
	wheel_pivot.position = Vector3(0.0, 7.24, 15.10)
	root.add_child(wheel_pivot)

	var outer_rim := MeshInstance3D.new()
	var otm := TorusMesh.new()
	otm.inner_radius = 0.60
	otm.outer_radius = 0.72
	outer_rim.mesh = otm
	outer_rim.material_override = mahogany
	outer_rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	wheel_pivot.add_child(outer_rim)

	var inner_rim := MeshInstance3D.new()
	var itm := TorusMesh.new()
	itm.inner_radius = 0.38
	itm.outer_radius = 0.46
	inner_rim.mesh = itm
	inner_rim.material_override = rail
	inner_rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	wheel_pivot.add_child(inner_rim)

	var brass_ring := MeshInstance3D.new()
	var brm := TorusMesh.new()
	brm.inner_radius = 0.64
	brm.outer_radius = 0.68
	brass_ring.mesh = brm
	brass_ring.material_override = brass
	brass_ring.position = Vector3(0.0, 0.0, -0.055)
	brass_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	wheel_pivot.add_child(brass_ring)

	var hub := MeshInstance3D.new()
	var hbm := CylinderMesh.new()
	hbm.top_radius = 0.15
	hbm.bottom_radius = 0.15
	hbm.height = 0.22
	hub.mesh = hbm
	hub.material_override = brass
	hub.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	wheel_pivot.add_child(hub)

	for s_i in range(10):
		var ang := float(s_i) * TAU / 10.0
		var spoke_arm := Node3D.new()
		spoke_arm.rotation.z = ang
		wheel_pivot.add_child(spoke_arm)

		# Inner brass-ringed mahogany spoke
		_add_cylinder(spoke_arm, Vector3(0.0, 0.36, 0.0), 0.026, 0.72, rail)
		_add_cylinder(spoke_arm, Vector3(0.0, 0.53, 0.0), 0.034, 0.05, brass)
		# Projecting turned mahogany grip handle outside the outer rim + brass finial cap!
		_add_cylinder(spoke_arm, Vector3(0.0, 0.81, 0.0), 0.034, 0.20, mahogany)
		var tip := MeshInstance3D.new()
		var tsm := SphereMesh.new()
		tsm.radius = 0.040
		tsm.height = 0.080
		tip.mesh = tsm
		tip.material_override = brass
		tip.position = Vector3(0.0, 0.92, 0.0)
		spoke_arm.add_child(tip)


static func _add_cylinder(root: Node3D, center: Vector3, radius: float, height: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 20
	mi.mesh = cm
	mi.material_override = mat
	mi.position = center
	root.add_child(mi)


static func _find_named(node: Node, target: String) -> Node3D:
	if node is Node3D and (node.name == target or node.name.begins_with(target + "_")):
		return node as Node3D
	for child in node.get_children():
		var found := _find_named(child, target)
		if found != null:
			return found
	return null


static func _spawn_prop(
	root: Node3D,
	proto: Node3D,
	target_name: String,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	scl: Vector3 = Vector3.ONE
) -> void:
	var src := _find_named(proto, target_name)
	if src == null:
		return
	var dup := src.duplicate() as Node3D
	if dup == null:
		return
	dup.position = pos
	dup.rotation_degrees = rot_deg
	dup.scale = scl
	root.add_child(dup)


static func _add_overhead_beam(root: Node3D, bz: float, mat: Material) -> void:
	# Split transverse Gun Deck ceiling beams around Deck 2 stairwells & drop hatches
	var cuts: Array[Vector2] = []
	if bz > -14.15 and bz < -6.85:
		cuts.append(Vector2(-6.88, -4.12))
	if bz > 6.85 and bz < 14.15:
		cuts.append(Vector2(4.12, 6.88))
	if bz > -4.65 and bz < -1.35:
		cuts.append(Vector2(-1.72, 1.72))
	if bz > 6.35 and bz < 9.65:
		cuts.append(Vector2(-1.72, 1.72))
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

	var cur_x := -7.45
	for cut: Vector2 in cuts:
		if cut.x - cur_x > 0.25:
			_add_box(root, Vector3(cur_x, 3.20, bz - 0.12), Vector3(cut.x, 3.35, bz + 0.12), mat, false)
		cur_x = maxf(cur_x, cut.y)
	if 7.45 - cur_x > 0.25:
		_add_box(root, Vector3(cur_x, 3.20, bz - 0.12), Vector3(7.45, 3.35, bz + 0.12), mat, false)


static func _add_gunport_and_cannon(
	root: Node3D,
	cannon_proto: Node3D,
	props_proto: Node3D,
	rig_st: SurfaceTool,
	base: Vector3,
	side: float,
	wood: Material,
	iron: Material,
	brass: Material
) -> void:
	# Authoritative server AABB collider for cannon + gun-slide plinth
	var cx0 := -7.2 if side < 0.0 else 5.5
	var cx1 := -5.5 if side < 0.0 else 7.2
	_add_box(root, Vector3(cx0, base.y, base.z - 0.70), Vector3(cx1, base.y + 1.15, base.z + 0.70), wood, true, false)
	_add_box(root, Vector3(cx0 + 0.05, base.y, base.z - 0.58), Vector3(cx1 - 0.05, base.y + 0.30, base.z + 0.58), wood, false)

	# Open shootable gunport trim around [base.z - 0.55 .. base.z + 0.55] x [0.85 .. 1.55]
	var wx0 := -8.14 if side < 0.0 else 7.46
	var wx1 := -7.46 if side < 0.0 else 8.14
	_add_box(root, Vector3(wx0, base.y + 0.78, base.z - 0.64), Vector3(wx1, base.y + 0.85, base.z + 0.64), wood, false)
	_add_box(root, Vector3(wx0, base.y + 1.55, base.z - 0.64), Vector3(wx1, base.y + 1.63, base.z + 0.64), wood, false)
	_add_box(root, Vector3(wx0 - 0.02, base.y + 1.62, base.z - 0.62), Vector3(wx1 + 0.02, base.y + 1.67, base.z + 0.62), brass, false)
	for sz_p: float in [-0.59, 0.59]:
		_add_box(root, Vector3(wx0, base.y + 0.85, base.z + sz_p - 0.04), Vector3(wx1, base.y + 1.55, base.z + sz_p + 0.04), wood, false)

	# Raised open exterior gunport lid + lanyard rope (clear above y = 1.65 so gunport stays shootable)
	var lid := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.10, 0.82, 1.06)
	lid.mesh = lm
	lid.material_override = wood
	lid.position = Vector3(side * 8.44, base.y + 1.88, base.z)
	lid.rotation_degrees = Vector3(0.0, 0.0, side * -52.0)
	root.add_child(lid)
	_emit_rope(rig_st, Vector3(side * 8.60, base.y + 2.04, base.z), Vector3(side * 8.10, base.y + 2.52, base.z), 0.016, 0.02, 4)

	# Forged-iron hull ringbolts + breeching hawser ropes
	for rz: float in [-0.68, 0.68]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.055
		tm.outer_radius = 0.082
		ring.mesh = tm
		ring.material_override = iron
		ring.position = Vector3(side * 7.42, base.y + 0.92, base.z + rz)
		ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		root.add_child(ring)
		_emit_rope(
			rig_st,
			Vector3(side * 7.42, base.y + 0.92, base.z + rz),
			Vector3(base.x - side * 0.42, base.y + 0.78, base.z + rz * 0.45),
			0.022,
			0.06,
			5
		)

	# Sculpted ornate 24-pounder bronze cannon raised on 0.30m plinth so barrel aims out the open gunport
	_spawn_prop(root, cannon_proto, "ShipCannon", base + Vector3(0.0, 0.30, 0.0), Vector3(0.0, -90.0 * side, 0.0))
	_spawn_prop(root, props_proto, "BaroqueCrest", Vector3(side * 8.15, base.y + 2.05, base.z), Vector3(0.0, -90.0 * side, 0.0), Vector3.ONE * 0.42)


static func _add_pin_rail(
	root: Node3D,
	props_proto: Node3D,
	rx: float,
	side: float,
	z0: float,
	z1: float,
	wood: Material,
	brass: Material
) -> void:
	_add_box(root, Vector3(rx - 0.10, 4.46, z0), Vector3(rx + 0.10, 4.55, z1), wood, false)
	var count := maxi(2, int(round((z1 - z0) / 0.55)))
	for i in range(count + 1):
		var pz := lerpf(z0 + 0.18, z1 - 0.18, float(i) / float(count))
		_add_cylinder(root, Vector3(rx, 4.56, pz), 0.022, 0.30, brass)
		if i % 2 == 0:
			_spawn_prop(root, props_proto, "RopeHank", Vector3(rx - side * 0.04, 4.46, pz), Vector3(0.0, 90.0 * side, 0.0))


static func _add_fife_rail(
	root: Node3D,
	props_proto: Node3D,
	mast_base: Vector3,
	half_w: float,
	wood: Material,
	brass: Material
) -> void:
	for sx: float in [-half_w, half_w]:
		for sz: float in [-half_w, half_w]:
			_add_cylinder(root, mast_base + Vector3(sx, 0.52, sz), 0.075, 1.04, wood)
			_add_cylinder(root, mast_base + Vector3(sx, 1.06, sz), 0.055, 0.06, brass)
	_add_box(root, mast_base + Vector3(-half_w - 0.08, 0.92, -half_w - 0.08), mast_base + Vector3(half_w + 0.08, 1.02, -half_w + 0.08), wood, false)
	_add_box(root, mast_base + Vector3(-half_w - 0.08, 0.92, half_w - 0.08), mast_base + Vector3(half_w + 0.08, 1.02, half_w + 0.08), wood, false)
	for px: float in [-0.65, 0.0, 0.65]:
		_add_cylinder(root, mast_base + Vector3(px, 1.04, half_w), 0.022, 0.28, brass)
		_spawn_prop(root, props_proto, "RopeHank", mast_base + Vector3(px, 0.94, half_w + 0.04), Vector3(0.0, 180.0, 0.0))
	_spawn_prop(root, props_proto, "RopeCoil", mast_base + Vector3(half_w + 0.42, 0.0, 0.0))


static func _emit_rope(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	radius: float,
	sag: float = 0.0,
	segs: int = 6,
	sides: int = 6
) -> void:
	var length := p0.distance_to(p1)
	if length < 0.02:
		return
	var pts: Array[Vector3] = []
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var pt := p0.lerp(p1, t)
		pt.y -= sin(t * PI) * sag
		pts.append(pt)

	var v_pitch := maxf(radius, 0.014) * 14.0
	var arc := 0.0
	var prev_rings: Array[Vector3] = []
	var prev_v := 0.0
	for i in range(pts.size()):
		if i > 0:
			arc += pts[i].distance_to(pts[i - 1])
		var cur_v := arc / v_pitch
		var tang: Vector3
		if i == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			tang = (pts[i] - pts[i - 1]).normalized()
		else:
			tang = (pts[i + 1] - pts[i - 1]).normalized()
		var ref := Vector3.UP if absf(tang.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
		var nrm := tang.cross(ref).normalized()
		var binrm := tang.cross(nrm).normalized()
		var cur_rings: Array[Vector3] = []
		for s in range(sides + 1):
			var ang := TAU * float(s) / float(sides)
			cur_rings.append(pts[i] + (nrm * cos(ang) + binrm * sin(ang)) * radius)
		if i > 0:
			for s in range(sides):
				var u0 := float(s) / float(sides)
				var u1 := float(s + 1) / float(sides)
				var a0 := prev_rings[s]
				var a1 := prev_rings[s + 1]
				var b0 := cur_rings[s]
				var b1 := cur_rings[s + 1]
				st.set_uv(Vector2(u0, prev_v))
				st.add_vertex(a0)
				st.set_uv(Vector2(u1, prev_v))
				st.add_vertex(a1)
				st.set_uv(Vector2(u1, cur_v))
				st.add_vertex(b1)

				st.set_uv(Vector2(u0, prev_v))
				st.add_vertex(a0)
				st.set_uv(Vector2(u1, cur_v))
				st.add_vertex(b1)
				st.set_uv(Vector2(u0, cur_v))
				st.add_vertex(b0)
		prev_rings = cur_rings
		prev_v = cur_v


static func _add_crate(root: Node3D, base: Vector3, sz: Vector3, wood: Material, iron: Material) -> void:
	var half := Vector3(sz.x * 0.5, 0.0, sz.z * 0.5)
	_add_box(root, base - half, base + Vector3(half.x, sz.y, half.z), wood)
	# Raised timber corner battens & iron straps
	for sx: float in [-1.0, 1.0]:
		for sz_i: float in [-1.0, 1.0]:
			var cx := base.x + sx * (half.x - 0.04)
			var cz := base.z + sz_i * (half.z - 0.04)
			_add_box(root, Vector3(cx - 0.07, base.y, cz - 0.07), Vector3(cx + 0.07, base.y + sz.y + 0.02, cz + 0.07), iron, false)
	_add_box(root, base + Vector3(-half.x - 0.02, sz.y * 0.14, -half.z - 0.02), base + Vector3(half.x + 0.02, sz.y * 0.22, half.z + 0.02), iron, false)
	_add_box(root, base + Vector3(-half.x - 0.02, sz.y * 0.78, -half.z - 0.02), base + Vector3(half.x + 0.02, sz.y * 0.86, half.z + 0.02), iron, false)


static func _add_barrel_cluster(root: Node3D, base: Vector3, wood: Material, iron: Material) -> void:
	var offsets := [
		Vector3(-0.34, 0.0, -0.26),
		Vector3(0.36, 0.0, -0.14),
		Vector3(0.0, 0.0, 0.38),
	]
	for offset: Vector3 in offsets:
		# Bulged coopered rum barrel (lower half + upper half tapered) + 4 iron hoops
		var bot := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.bottom_radius = 0.29
		bm.top_radius = 0.36
		bm.height = 0.54
		bm.radial_segments = 16
		bot.mesh = bm
		bot.material_override = wood
		bot.position = base + offset + Vector3(0.0, 0.27, 0.0)
		root.add_child(bot)
		var top := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.bottom_radius = 0.36
		tm.top_radius = 0.29
		tm.height = 0.54
		tm.radial_segments = 16
		top.mesh = tm
		top.material_override = wood
		top.position = base + offset + Vector3(0.0, 0.81, 0.0)
		root.add_child(top)
		for hy: float in [0.14, 0.38, 0.70, 0.94]:
			var hr := 0.315 if (hy < 0.2 or hy > 0.85) else 0.358
			_add_cylinder(root, base + offset + Vector3(0.0, hy, 0.0), hr, 0.055, iron)


static func _add_ramp_stairs(
	root: Node3D,
	x0: float,
	x1: float,
	z_low: float,
	y_low: float,
	z_high: float,
	y_high: float,
	tread_mat: Material,
	rail_mat: Material
) -> void:
	var steps := 14
	var dz := (z_high - z_low) / float(steps)
	var dy := (y_high - y_low) / float(steps)
	for i in range(steps):
		var za := z_low + dz * float(i)
		var zb := z_low + dz * float(i + 1)
		var y_top := y_low + dy * float(i + 1)
		_add_box(
			root,
			Vector3(x0, y_top - 0.22, minf(za, zb)),
			Vector3(x1, y_top, maxf(za, zb)),
			tread_mat
		)
	var mid := Vector3((x0 + x1) * 0.5, (y_low + y_high) * 0.5, (z_low + z_high) * 0.5)
	var span_z := z_high - z_low
	var span_y := y_high - y_low
	var length := sqrt(span_z * span_z + span_y * span_y)
	var angle := atan2(span_y, absf(span_z)) * (1.0 if span_z < 0.0 else -1.0)
	for sx: float in [x0 + 0.08, x1 - 0.08]:
		# Solid sloped timber stringer supporting the steps
		var stringer := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.16, 0.34, length)
		stringer.mesh = sm
		stringer.material_override = rail_mat
		stringer.position = Vector3(sx, mid.y - 0.06, mid.z)
		stringer.rotation.x = angle
		root.add_child(stringer)
		# Top handrail beam
		var rail := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.14, length)
		rail.mesh = bm
		rail.material_override = rail_mat
		rail.position = Vector3(sx, mid.y + 0.85, mid.z)
		rail.rotation.x = angle
		root.add_child(rail)
		# Vertical balusters & newel posts connecting handrail down to stringer
		for p_i in range(5):
			var frac := float(p_i) / 4.0
			var pz := lerpf(z_low, z_high, frac)
			var py := lerpf(y_low, y_high, frac)
			var post_w := 0.13 if (p_i == 0 or p_i == 4) else 0.08
			_add_box(
				root,
				Vector3(sx - post_w * 0.5, py - 0.08, pz - post_w * 0.5),
				Vector3(sx + post_w * 0.5, py + 0.90, pz + post_w * 0.5),
				rail_mat,
				false
			)


static func _build_billowing_sail(width: float, height: float, belly: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 12
	var rows := 8
	for r in range(rows):
		var v0 := float(r) / float(rows)
		var v1 := float(r + 1) / float(rows)
		for c in range(cols):
			var u0 := float(c) / float(cols)
			var u1 := float(c + 1) / float(cols)
			var p00 := _sail_pt(u0, v0, width, height, belly)
			var p10 := _sail_pt(u1, v0, width, height, belly)
			var p01 := _sail_pt(u0, v1, width, height, belly)
			var p11 := _sail_pt(u1, v1, width, height, belly)
			st.set_uv(Vector2(u0 * 2.0, v0 * 2.0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1 * 2.0, v0 * 2.0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u1 * 2.0, v1 * 2.0))
			st.add_vertex(p11)

			st.set_uv(Vector2(u0 * 2.0, v0 * 2.0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1 * 2.0, v1 * 2.0))
			st.add_vertex(p11)
			st.set_uv(Vector2(u0 * 2.0, v1 * 2.0))
			st.add_vertex(p01)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


static func _sail_pt(u: float, v: float, width: float, height: float, belly: float) -> Vector3:
	var x := (u - 0.5) * width
	var y := -v * height
	var bulge := sin(u * PI) * sin(v * PI) * belly + sin(v * PI * 0.5) * 0.35
	return Vector3(x, y, -bulge)


static func _add_mast(
	root: Node3D,
	rig_st: SurfaceTool,
	base: Vector3,
	radius: float,
	height: float,
	yard_w: float,
	wood: Material,
	sail: Material,
	hoop_mat: Material,
	flag_mat: Material
) -> void:
	# Tapered wooden mast with forged wrought-iron woolding bands
	var mast := MeshInstance3D.new()
	var mc := CylinderMesh.new()
	mc.top_radius = radius * 0.52
	mc.bottom_radius = radius
	mc.height = height
	mc.radial_segments = 20
	mast.mesh = mc
	mast.material_override = wood
	mast.position = base + Vector3(0.0, height * 0.5, 0.0)
	root.add_child(mast)
	for band_y: float in [4.6, 8.2, 12.0, 16.0]:
		_add_cylinder(root, base + Vector3(0.0, band_y, 0.0), radius * (1.03 - band_y * 0.015), 0.16, hoop_mat)

	# Crow's nest basket + lubber's rail
	_add_cylinder(root, base + Vector3(0.0, height * 0.76, 0.0), radius * 2.15, 0.35, wood)
	_add_cylinder(root, base + Vector3(0.0, height * 0.76 + 0.55, 0.0), radius * 2.25, 0.12, hoop_mat)

	# Two cross-yards with billowing curved 3D sails, yardarm lifts & clew sheets
	for frac: float in [0.48, 0.72]:
		var y: float = height * frac
		var w: float = yard_w * (1.0 if frac < 0.6 else 0.78)
		var sail_h: float = height * (0.20 if frac < 0.6 else 0.16)
		var yard := MeshInstance3D.new()
		var ym := CylinderMesh.new()
		ym.top_radius = 0.11
		ym.bottom_radius = 0.16
		ym.height = w
		yard.mesh = ym
		yard.material_override = wood
		yard.position = base + Vector3(0.0, y, -0.58)
		yard.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		root.add_child(yard)

		var canvas := _build_billowing_sail(w * 0.92, sail_h, 1.45, sail)
		canvas.position = base + Vector3(0.0, y - 0.08, -0.62)
		root.add_child(canvas)

		# Topping lifts from masthead/top to both yardarms + sheet lines from sail clews
		var lift_top := base + Vector3(0.0, y + height * 0.18, -0.15)
		for sx_y: float in [-1.0, 1.0]:
			var yard_tip := base + Vector3(sx_y * w * 0.48, y, -0.58)
			_emit_rope(rig_st, lift_top, yard_tip, 0.022, 0.10, 6)
			var clew_pt := base + Vector3(sx_y * w * 0.45, y - sail_h - 0.08, -0.95)
			var sheet_anchor := Vector3(sx_y * 7.65, 5.02, base.z + 2.8)
			_emit_rope(rig_st, clew_pt, sheet_anchor, 0.020, 0.25, 7)

	# Black pirate pennant at mainmast peak
	if flag_mat != null:
		var flag := _build_billowing_sail(3.6, 1.35, 0.55, flag_mat)
		flag.position = base + Vector3(1.85, height - 0.4, 0.0)
		flag.rotation_degrees = Vector3(0.0, 12.0, 0.0)
		root.add_child(flag)

	# Exterior shroud channels, deadeyes, 5 standing shrouds & 16 ratline rope-ladder rungs per side
	var top_y := height * 0.76
	for side: float in [-1.0, 1.0]:
		var chan_x := side * 8.32
		_add_box(root, Vector3(side * 8.05 - (0.38 if side < 0.0 else 0.0), 4.92, base.z - 1.95), Vector3(side * 8.05 + (0.0 if side < 0.0 else 0.38), 5.08, base.z + 1.95), wood, false)
		var shroud_tops: Array[Vector3] = []
		var shroud_bots: Array[Vector3] = []
		for s_i in range(5):
			var dz := -1.60 + 0.80 * float(s_i)
			var bot := Vector3(chan_x, 5.22, base.z + dz)
			var top := base + Vector3(side * radius * 1.55, top_y, dz * 0.22)
			shroud_bots.append(bot)
			shroud_tops.append(top)
			# Deadeye blocks & chainplate strap
			_add_cylinder(root, Vector3(chan_x, 5.14, base.z + dz), 0.10, 0.08, wood)
			_add_cylinder(root, Vector3(chan_x - side * 0.04, 5.52, base.z + dz), 0.09, 0.08, wood)
			_add_box(root, Vector3(side * 8.14 - 0.04, 3.85, base.z + dz - 0.04), Vector3(side * 8.14 + 0.04, 4.96, base.z + dz + 0.04), hoop_mat, false)
			_emit_rope(rig_st, bot, top, 0.036, 0.0, 2)
			# Futtock shroud from upper shroud up to crow's nest rim
			var futtock_bot := bot.lerp(top, 0.82)
			var futtock_top := base + Vector3(side * radius * 2.18, top_y + 0.05, dz * 0.28)
			_emit_rope(rig_st, futtock_bot, futtock_top, 0.024, 0.0, 2)

		# Horizontal ratlines woven across the 5 shrouds up to crow's nest
		var rungs := 16
		for r_i in range(1, rungs + 1):
			var rf := float(r_i) / float(rungs + 1) * 0.92
			var p_fore := shroud_bots[0].lerp(shroud_tops[0], rf)
			var p_aft := shroud_bots[4].lerp(shroud_tops[4], rf)
			_emit_rope(rig_st, p_fore, p_aft, 0.015, 0.025, 4, 5)


static func _add_lantern(root: Node3D, pos: Vector3, brass: Material, glow: Material) -> void:
	# Hexagonal 18th-century brass ship lantern with top cupola, corner ribs & candle core
	_add_cylinder(root, pos + Vector3(0.0, 0.24, 0.0), 0.22, 0.10, brass)
	_add_cylinder(root, pos + Vector3(0.0, 0.34, 0.0), 0.11, 0.14, brass)
	_add_cylinder(root, pos + Vector3(0.0, -0.24, 0.0), 0.18, 0.08, brass)
	for a_i in range(4):
		var ang := float(a_i) * PI * 0.5 + PI * 0.25
		_add_cylinder(root, pos + Vector3(cos(ang) * 0.16, 0.0, sin(ang) * 0.16), 0.018, 0.48, brass)

	# Glowing candle flame core inside the lantern
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.11
	fm.height = 0.24
	flame.mesh = fm
	flame.material_override = glow
	flame.position = pos
	root.add_child(flame)

	var light := OmniLight3D.new()
	light.position = pos + Vector3(0.0, -0.15, 0.0)
	light.light_color = Color(1.0, 0.74, 0.36)
	light.light_energy = 3.4
	light.omni_range = 18.0
	light.shadow_enabled = false
	root.add_child(light)
