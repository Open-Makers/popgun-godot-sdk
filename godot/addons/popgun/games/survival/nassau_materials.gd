class_name PopgunNassauMaterials
extends RefCounted

## Instance-scoped PBR material provider for "PopGun — New Nassau".
##
## Dynamically reuses procedural PBR materials from `games/fps/blacktide_assets.gd`
## when present, falling back to self-contained `StandardMaterial3D` instances so
## `survival` can still run standalone without `fps/`.

const BLACKTIDE_ASSETS_PATH := "res://addons/popgun/games/fps/blacktide_assets.gd"

const LAGOON_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.05, 0.62, 0.68, 0.80);
uniform vec4 deep_color : source_color = vec4(0.02, 0.24, 0.42, 0.90);
uniform vec4 stream_color : source_color = vec4(0.10, 0.56, 0.66, 0.86);
uniform vec4 sky_tint : source_color = vec4(0.66, 0.86, 0.96, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 0.99, 1.0);
uniform float storm_factor : hint_range(0.0, 1.0) = 0.0;
uniform float daylight_factor : hint_range(0.12, 1.0) = 1.0;
uniform float base_alpha : hint_range(0.5, 1.0) = 0.82;

varying vec3 v_world_pos;
varying float v_crest;
varying float v_stream;
varying float v_cascade;
varying vec2 v_flow_uv;

void vertex() {
	v_stream = COLOR.r;
	v_cascade = COLOR.g;
	v_flow_uv = UV;

	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * mix(1.0, 2.25, storm_factor);
	float ocean_mask = 1.0 - v_stream;
	float amp = mix(1.0, 3.1, storm_factor) * mix(0.18, 1.0, ocean_mask);
	float p1 = wp.x * 0.68 + wp.z * 0.42 + t * 1.15;
	float p2 = -wp.x * 0.46 + wp.z * 0.78 + t * 0.92;
	float p3 = wp.x * 1.14 - wp.z * 1.02 + t * 1.55;

	float h1 = sin(p1) * 0.028 * amp;
	float h2 = cos(p2) * 0.018 * amp;
	float h3 = sin(p3) * 0.010 * amp;
	float stream_chop = sin(v_flow_uv.y * 9.0 - TIME * 6.2 + v_flow_uv.x * 4.0) * 0.012 * v_stream;
	float dh = h1 + h2 + h3 + stream_chop;

	VERTEX.y += dh;
	v_world_pos = wp + vec3(0.0, dh, 0.0);
	v_crest = clamp((dh + 0.056 * max(amp, 0.2)) / max(0.112 * max(amp, 0.2), 0.001), 0.0, 1.0);

	float dhdx = (cos(p1) * 0.028 * 0.68 + sin(p2) * 0.018 * 0.46 + cos(p3) * 0.010 * 1.14) * amp;
	float dhdz = (cos(p1) * 0.028 * 0.42 - sin(p2) * 0.018 * 0.78 - cos(p3) * 0.010 * 1.02) * amp;
	vec3 wave_n = normalize(vec3(-dhdx * 1.8, 1.0, -dhdz * 1.8));
	NORMAL = normalize(mix(wave_n, NORMAL, v_stream * 0.65));
}

void fragment() {
	float t = TIME * mix(1.0, 2.1, storm_factor);
	float r1 = sin(v_world_pos.x * 2.8 + v_world_pos.z * 1.9 + t * 1.7);
	float r2 = cos(v_world_pos.x * 2.1 - v_world_pos.z * 3.1 + t * 1.3);
	float ripple = (r1 + r2) * 0.5;

	// Fast downhill UV scrolling for mountain stream & waterfall cascades.
	float flow_t = TIME * (3.8 + v_cascade * 2.6);
	float s_wave1 = sin(v_flow_uv.y * 7.5 - flow_t + sin(v_flow_uv.x * 5.2) * 0.7);
	float s_wave2 = cos(v_flow_uv.y * 14.0 - flow_t * 1.45 - v_flow_uv.x * 8.5);
	float s_streak = sin(v_flow_uv.x * 16.0 + sin(v_flow_uv.y * 4.0 - flow_t * 0.6) * 1.6);
	float stream_foam = clamp(
		smoothstep(0.28, 0.88, s_wave1 * 0.55 + s_wave2 * 0.45) * (0.45 + 0.55 * max(s_streak, 0.0))
		+ v_cascade * 0.42,
		0.0,
		0.95
	) * v_stream;

	vec3 storm_shallow = vec3(0.09, 0.24, 0.30);
	vec3 storm_deep = vec3(0.03, 0.10, 0.16);
	vec3 sh_col = mix(shallow_color.rgb, storm_shallow, storm_factor * 0.82);
	vec3 dp_col = mix(deep_color.rgb, storm_deep, storm_factor * 0.85);
	vec3 st_col = mix(stream_color.rgb, storm_shallow, storm_factor * 0.65);
	vec3 sk_col = mix(vec3(0.08, 0.13, 0.24), mix(sky_tint.rgb, vec3(0.30, 0.35, 0.40), storm_factor * 0.85), daylight_factor);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	vec3 lagoon_base = mix(dp_col, sh_col, clamp(0.45 + v_crest * 0.42 + ripple * 0.12, 0.0, 1.0));
	vec3 base = mix(lagoon_base, st_col, v_stream * 0.78) * mix(0.24, 1.0, daylight_factor);

	float foam_thresh = mix(0.76, 0.52, storm_factor);
	float ocean_foam = smoothstep(foam_thresh, 0.96, v_crest + ripple * 0.20) * mix(0.34, 0.68, storm_factor) * (1.0 - v_stream * 0.7);
	float total_foam = clamp(ocean_foam + stream_foam, 0.0, 0.96);

	vec3 foam_lit = foam_color.rgb * mix(0.34, 1.0, daylight_factor);
	vec3 col = mix(base, sk_col, fresnel * 0.42);
	col = mix(col, foam_lit, total_foam);

	ALBEDO = col;
	ROUGHNESS = mix(0.07, 0.32, clamp(total_foam + storm_factor * 0.25, 0.0, 1.0));
	METALLIC = 0.04;
	SPECULAR = mix(0.42, 0.78, daylight_factor);
	ALPHA = clamp(mix(base_alpha, 0.96, fresnel * 0.55) + total_foam * 0.18, 0.76, 0.99);
}
"""

var _block_materials: Dictionary = {} # mat_key -> Material
var _water_material: ShaderMaterial
var _ocean_material: ShaderMaterial


func _init() -> void:
	_build_all()


func get_block_materials() -> Dictionary:
	return _block_materials


func get_water_material() -> ShaderMaterial:
	return _water_material


func get_ocean_material() -> ShaderMaterial:
	return _ocean_material


func set_storm_factor(factor: float) -> void:
	var f := clampf(factor, 0.0, 1.0)
	if _water_material != null:
		_water_material.set_shader_parameter("storm_factor", f)
	if _ocean_material != null:
		_ocean_material.set_shader_parameter("storm_factor", f)


func set_daylight_factor(daylight: float) -> void:
	var d := clampf(daylight, 0.12, 1.0)
	if _water_material != null:
		_water_material.set_shader_parameter("daylight_factor", d)
	if _ocean_material != null:
		_ocean_material.set_shader_parameter("daylight_factor", d)


func get_block_preview_texture(block_id: int) -> Texture2D:
	var key := _block_id_to_preview_key(block_id)
	var mat: Material = _block_materials.get(key)
	if mat is StandardMaterial3D:
		return (mat as StandardMaterial3D).albedo_texture
	return null


static func _block_id_to_preview_key(block_id: int) -> String:
	match block_id:
		1: return "soil"
		2: return "reef"
		3: return "palm"
		4: return "gold"
		5: return "fort"
		6: return "bench"
		7: return "grass_top"
		9: return "leaves"
		10: return "deck"
		11: return "torch_wood"
		12: return "beach_sand"
		13: return "coral"
		14: return "coconut"
		15: return "thatch"
		16: return "sail"
		17: return "chest_wood"
		18: return "iron"
		_: return "reef"


func _build_all() -> void:
	var bt: GDScript = null
	if ResourceLoader.exists(BLACKTIDE_ASSETS_PATH):
		var loaded := ResourceLoader.load(BLACKTIDE_ASSETS_PATH)
		if loaded is GDScript:
			bt = loaded as GDScript

	if bt != null:
		_block_materials["deck"] = bt.call(
			"get_wood_planks",
			"nassau_deck_planks",
			Color(0.50, 0.34, 0.20),
			Color(0.24, 0.14, 0.07),
			0.74,
			Vector3(0.45, 0.45, 0.45),
			true,
			6,
		)
		_block_materials["fort"] = bt.call("get_bulkhead_wood", Color(0.36, 0.23, 0.13), 0.80)
		_block_materials["palm"] = bt.call("get_spar_wood", Color(0.52, 0.36, 0.21), 0.72)

		var bench_src: StandardMaterial3D = bt.call("get_gunstock_walnut", "nassau_bench", Color(0.48, 0.31, 0.17))
		var bench_mat: StandardMaterial3D = bench_src.duplicate()
		bench_mat.uv1_world_triplanar = true
		bench_mat.uv1_scale = Vector3(0.65, 0.65, 0.65)
		_block_materials["bench"] = bench_mat

		var chest_src: StandardMaterial3D = bt.call("get_gunstock_walnut", "nassau_chest", Color(0.31, 0.18, 0.09))
		var chest_mat: StandardMaterial3D = chest_src.duplicate()
		chest_mat.uv1_world_triplanar = true
		chest_mat.uv1_scale = Vector3(0.80, 0.80, 0.80)
		_block_materials["chest_wood"] = chest_mat

		_block_materials["torch_wood"] = bt.call("get_metal", "nassau_brass", Color(0.84, 0.66, 0.26), 0.30, 0.88)
		_block_materials["iron"] = bt.call("get_metal", "nassau_iron", Color(0.19, 0.20, 0.22), 0.44, 0.88)
	else:
		_block_materials["deck"] = _fallback_mat(Color(0.52, 0.35, 0.20), 0.76)
		_block_materials["fort"] = _fallback_mat(Color(0.38, 0.24, 0.14), 0.82)
		_block_materials["palm"] = _fallback_mat(Color(0.50, 0.35, 0.20), 0.74)
		_block_materials["bench"] = _fallback_mat(Color(0.58, 0.38, 0.20), 0.66)
		_block_materials["chest_wood"] = _fallback_mat(Color(0.32, 0.19, 0.10), 0.68)
		_block_materials["torch_wood"] = _fallback_mat(Color(0.76, 0.58, 0.24), 0.35, 0.80)
		_block_materials["iron"] = _fallback_mat(Color(0.20, 0.21, 0.23), 0.46, 0.85)

	# Natural volcanic basalt / weathered tropical crag rock (never brick masonry!).
	_block_materials["reef"] = _make_terrain_pbr(
		4813, 0.072, 5,
		Color(0.22, 0.21, 0.19), Color(0.36, 0.35, 0.32), Color(0.50, 0.48, 0.43),
		0.91, 1.05, 5.2, Vector3(0.27, 0.27, 0.27),
	)
	# Natural iron/copper-veined volcanic rock (never carved relief tiles!).
	_block_materials["gold"] = _make_veined_ore_pbr()
	# Ringed coconut-palm bark for curved cylindrical palm trunks.
	_block_materials["palm_bark"] = _make_palm_bark_pbr()
	# Smooth vertex-colored continuous island ground with triplanar micro-grain detail.
	_block_materials["island_terrain"] = _make_vertex_terrain_pbr()

	var flame := StandardMaterial3D.new()
	flame.albedo_color = Color(1.0, 0.92, 0.52)
	flame.emission_enabled = true
	flame.emission = Color(1.0, 0.68, 0.16)
	flame.emission_energy_multiplier = 3.2
	flame.roughness = 0.2
	_block_materials["torch_flame"] = flame

	# Seamless procedural Caribbean island materials (128x128 for crisp look & fast startup).
	_block_materials["beach_sand"] = _make_terrain_pbr(
		4101, 0.060, 4,
		Color(0.83, 0.75, 0.56), Color(0.94, 0.88, 0.72), Color(0.99, 0.96, 0.84),
		0.84, 0.68, 2.5, Vector3(0.42, 0.42, 0.42),
	)
	_block_materials["sand"] = _block_materials["beach_sand"]
	_block_materials["soil"] = _make_terrain_pbr(
		4153, 0.080, 4,
		Color(0.26, 0.18, 0.11), Color(0.39, 0.27, 0.16), Color(0.49, 0.35, 0.22),
		0.90, 0.82, 3.6, Vector3(0.50, 0.50, 0.50),
	)
	_block_materials["grass_top"] = _make_terrain_pbr(
		4207, 0.075, 5,
		Color(0.13, 0.38, 0.14), Color(0.24, 0.53, 0.19), Color(0.38, 0.65, 0.24),
		0.82, 0.85, 4.2, Vector3(0.48, 0.48, 0.48),
	)
	var leaves_mat := _make_terrain_pbr(
		4319, 0.095, 5,
		Color(0.10, 0.35, 0.13), Color(0.20, 0.52, 0.18), Color(0.36, 0.64, 0.22),
		0.74, 0.95, 5.0, Vector3(0.58, 0.58, 0.58),
	)
	leaves_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves_mat.backlight_enabled = true
	leaves_mat.backlight = Color(0.22, 0.42, 0.14)
	_block_materials["leaves"] = leaves_mat
	_block_materials["coral"] = _make_terrain_pbr(
		4421, 0.115, 5,
		Color(0.70, 0.24, 0.29), Color(0.92, 0.47, 0.35), Color(0.98, 0.76, 0.50),
		0.78, 1.05, 5.6, Vector3(0.68, 0.68, 0.68),
	)
	_block_materials["coconut"] = _make_terrain_pbr(
		4517, 0.120, 4,
		Color(0.28, 0.18, 0.09), Color(0.44, 0.30, 0.14), Color(0.56, 0.42, 0.20),
		0.86, 0.90, 4.4, Vector3(0.90, 0.90, 0.90),
	)
	_block_materials["thatch"] = _make_terrain_pbr(
		4603, 0.110, 4,
		Color(0.56, 0.43, 0.20), Color(0.74, 0.60, 0.31), Color(0.86, 0.74, 0.44),
		0.88, 0.95, 4.8, Vector3(0.62, 0.62, 0.62),
	)
	var sail_mat := _make_terrain_pbr(
		4729, 0.090, 4,
		Color(0.76, 0.72, 0.62), Color(0.89, 0.85, 0.76), Color(0.96, 0.93, 0.86),
		0.85, 0.65, 2.8, Vector3(0.55, 0.55, 0.55),
	)
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_block_materials["sail"] = sail_mat

	var shader := Shader.new()
	shader.code = LAGOON_SHADER_CODE
	_water_material = ShaderMaterial.new()
	_water_material.shader = shader

	_ocean_material = ShaderMaterial.new()
	_ocean_material.shader = shader
	_ocean_material.set_shader_parameter("shallow_color", Color(0.03, 0.44, 0.58, 0.96))
	_ocean_material.set_shader_parameter("deep_color", Color(0.01, 0.16, 0.34, 0.99))
	_ocean_material.set_shader_parameter("base_alpha", 0.97)


static func _fallback_mat(col: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _make_terrain_pbr(
	noise_seed: int,
	frequency: float,
	octaves: int,
	col_dark: Color,
	col_mid: Color,
	col_light: Color,
	base_roughness: float,
	normal_scale: float,
	bump_strength: float,
	triplanar_scale: Vector3,
) -> StandardMaterial3D:
	const SIZE := 128
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_lacunarity = 2.1
	noise.fractal_gain = 0.52

	var detail := FastNoiseLite.new()
	detail.seed = noise_seed + 97
	detail.noise_type = FastNoiseLite.TYPE_VALUE
	detail.frequency = frequency * 3.8
	detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail.fractal_octaves = 3

	var h_img: Image = noise.get_seamless_image(SIZE, SIZE, false, false, 0.25)
	var d_img: Image = detail.get_seamless_image(SIZE, SIZE, false, false, 0.25)

	var albedo_img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var rough_img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	var height_img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)

	var h_bytes := h_img.get_data()
	var d_bytes := d_img.get_data()
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var rgh_bytes := PackedByteArray()
	rgh_bytes.resize(SIZE * SIZE)
	var hgt_bytes := PackedByteArray()
	hgt_bytes.resize(SIZE * SIZE)

	for i in range(SIZE * SIZE):
		var h := float(h_bytes[i]) / 255.0
		var d := float(d_bytes[i]) / 255.0
		var v := clampf(h * 0.72 + d * 0.28, 0.0, 1.0)
		var c: Color
		if v < 0.55:
			c = col_dark.lerp(col_mid, v / 0.55)
		else:
			c = col_mid.lerp(col_light, (v - 0.55) / 0.45)

		var o := i * 3
		alb_bytes[o] = clampi(int(c.r * 255.0), 0, 255)
		alb_bytes[o + 1] = clampi(int(c.g * 255.0), 0, 255)
		alb_bytes[o + 2] = clampi(int(c.b * 255.0), 0, 255)

		var r_val := clampf(base_roughness + (0.5 - v) * 0.14, 0.15, 0.98)
		rgh_bytes[i] = clampi(int(r_val * 255.0), 0, 255)
		hgt_bytes[i] = clampi(int(v * 255.0), 0, 255)

	albedo_img.set_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	albedo_img.generate_mipmaps()
	rough_img.set_data(SIZE, SIZE, false, Image.FORMAT_L8, rgh_bytes)
	rough_img.generate_mipmaps()
	height_img.set_data(SIZE, SIZE, false, Image.FORMAT_L8, hgt_bytes)
	height_img.bump_map_to_normal_map(bump_strength)
	height_img.generate_mipmaps()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	mat.roughness = 1.0
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(height_img)
	mat.normal_scale = normal_scale
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 3.5
	mat.uv1_scale = triplanar_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func _make_vertex_terrain_pbr() -> StandardMaterial3D:
	const SIZE := 128
	var grain := FastNoiseLite.new()
	grain.seed = 5107
	grain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grain.frequency = 0.085
	grain.fractal_type = FastNoiseLite.FRACTAL_FBM
	grain.fractal_octaves = 4

	var micro := FastNoiseLite.new()
	micro.seed = 5233
	micro.noise_type = FastNoiseLite.TYPE_CELLULAR
	micro.frequency = 0.16

	var g_img: Image = grain.get_seamless_image(SIZE, SIZE, false, false, 0.25)
	var m_img: Image = micro.get_seamless_image(SIZE, SIZE, false, false, 0.25)
	var g_bytes := g_img.get_data()
	var m_bytes := m_img.get_data()

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var hgt_bytes := PackedByteArray()
	hgt_bytes.resize(SIZE * SIZE)

	for i in range(SIZE * SIZE):
		var gv := float(g_bytes[i]) / 255.0
		var mv := float(m_bytes[i]) / 255.0
		var v := clampf(gv * 0.68 + mv * 0.32, 0.0, 1.0)
		var shade := clampi(int((0.80 + v * 0.28) * 255.0), 0, 255)
		var o := i * 3
		alb_bytes[o] = shade
		alb_bytes[o + 1] = shade
		alb_bytes[o + 2] = shade
		hgt_bytes[i] = clampi(int(v * 255.0), 0, 255)

	var albedo_img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	albedo_img.set_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	albedo_img.generate_mipmaps()

	var height_img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	height_img.set_data(SIZE, SIZE, false, Image.FORMAT_L8, hgt_bytes)
	height_img.bump_map_to_normal_map(4.2)
	height_img.generate_mipmaps()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	mat.roughness = 0.87
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(height_img)
	mat.normal_scale = 0.88
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 2.8
	mat.uv1_scale = Vector3(0.36, 0.36, 0.36)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func _make_veined_ore_pbr() -> StandardMaterial3D:
	const SIZE := 128
	var rock := FastNoiseLite.new()
	rock.seed = 6113
	rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rock.frequency = 0.075
	rock.fractal_octaves = 4

	var vein := FastNoiseLite.new()
	vein.seed = 6299
	vein.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	vein.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	vein.frequency = 0.055
	vein.fractal_octaves = 3

	var r_bytes := rock.get_seamless_image(SIZE, SIZE, false, false, 0.25).get_data()
	var v_bytes := vein.get_seamless_image(SIZE, SIZE, false, false, 0.25).get_data()

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var rgh_bytes := PackedByteArray()
	rgh_bytes.resize(SIZE * SIZE)
	var hgt_bytes := PackedByteArray()
	hgt_bytes.resize(SIZE * SIZE)

	var base_dark := Color(0.18, 0.17, 0.16)
	var base_mid := Color(0.31, 0.29, 0.27)
	var ore_col := Color(0.76, 0.50, 0.20)

	for i in range(SIZE * SIZE):
		var rv := float(r_bytes[i]) / 255.0
		var vv := float(v_bytes[i]) / 255.0
		var vein_mask := smoothstep(0.73, 0.90, vv)
		var c := base_dark.lerp(base_mid, rv).lerp(ore_col, vein_mask)
		var o := i * 3
		alb_bytes[o] = clampi(int(c.r * 255.0), 0, 255)
		alb_bytes[o + 1] = clampi(int(c.g * 255.0), 0, 255)
		alb_bytes[o + 2] = clampi(int(c.b * 255.0), 0, 255)
		rgh_bytes[i] = clampi(int(lerpf(0.90, 0.38, vein_mask) * 255.0), 0, 255)
		hgt_bytes[i] = clampi(int(clampf(rv * 0.75 + vein_mask * 0.25, 0.0, 1.0) * 255.0), 0, 255)

	var alb := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	alb.set_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	alb.generate_mipmaps()
	var rgh := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	rgh.set_data(SIZE, SIZE, false, Image.FORMAT_L8, rgh_bytes)
	rgh.generate_mipmaps()
	var hgt := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	hgt.set_data(SIZE, SIZE, false, Image.FORMAT_L8, hgt_bytes)
	hgt.bump_map_to_normal_map(5.0)
	hgt.generate_mipmaps()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(alb)
	mat.roughness_texture = ImageTexture.create_from_image(rgh)
	mat.metallic = 0.28
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(hgt)
	mat.normal_scale = 1.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func _make_palm_bark_pbr() -> StandardMaterial3D:
	const SIZE := 128
	var noise := FastNoiseLite.new()
	noise.seed = 6701
	noise.frequency = 0.09
	var n_bytes := noise.get_seamless_image(SIZE, SIZE, false, false, 0.25).get_data()

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var hgt_bytes := PackedByteArray()
	hgt_bytes.resize(SIZE * SIZE)

	var dark := Color(0.28, 0.20, 0.13)
	var light := Color(0.54, 0.43, 0.30)

	for y in range(SIZE):
		var ring := 0.5 + 0.5 * sin(float(y) / float(SIZE) * TAU * 11.0)
		for x in range(SIZE):
			var i := y * SIZE + x
			var nv := float(n_bytes[i]) / 255.0
			var v := clampf(ring * 0.58 + nv * 0.42, 0.0, 1.0)
			var c := dark.lerp(light, v)
			var o := i * 3
			alb_bytes[o] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[o + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[o + 2] = clampi(int(c.b * 255.0), 0, 255)
			hgt_bytes[i] = clampi(int(v * 255.0), 0, 255)

	var alb := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	alb.set_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	alb.generate_mipmaps()
	var hgt := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	hgt.set_data(SIZE, SIZE, false, Image.FORMAT_L8, hgt_bytes)
	hgt.bump_map_to_normal_map(4.6)
	hgt.generate_mipmaps()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(alb)
	mat.roughness = 0.86
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(hgt)
	mat.normal_scale = 0.95
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

