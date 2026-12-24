extends RefCounted
class_name BlacktideAssets

## 100% Original Open Makers procedural PBR material & texture generator.
## Synthesizes seamless albedo, OpenGL normal, roughness, and ambient-occlusion maps in-engine.

static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


static func get_wood_planks(
	key: String,
	base_col: Color,
	dark_col: Color,
	roughness: float = 0.80,
	uv_scale: Vector3 = Vector3(0.45, 0.45, 0.45),
	triplanar: bool = true,
	planks_count: int = 8,
	fore_aft: bool = false
) -> StandardMaterial3D:
	var mat_key := "%s_%d" % [key, int(fore_aft)]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_plank_maps(key, base_col, dark_col, planks_count, fore_aft)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.55
	mat.roughness_texture = maps["roughness"]
	# Godot multiplies the roughness texture (mean ~0.8) by this scalar; divide so the effective value matches `roughness`.
	mat.roughness = clampf(roughness / 0.8, 0.0, 1.0)
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.16
	mat.metallic = 0.0
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_spar_wood(
	tint: Color = Color(0.50, 0.34, 0.19),
	roughness_val: float = 0.62
) -> StandardMaterial3D:
	var mat_key := "spar_wood_%s_%.2f" % [tint.to_html(), roughness_val]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_spar_maps(mat_key, tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.45
	mat.roughness_texture = maps["roughness"]
	mat.roughness = clampf(roughness_val / 0.78, 0.0, 1.0)
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.14
	mat.metallic = 0.0
	mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_bulkhead_wood(
	tint: Color = Color(0.46, 0.30, 0.16),
	roughness_val: float = 0.68
) -> StandardMaterial3D:
	var mat_key := "bulkhead_wood_%s_%.2f" % [tint.to_html(), roughness_val]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_bulkhead_maps(mat_key, tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.50
	mat.roughness_texture = maps["roughness"]
	mat.roughness = clampf(roughness_val / 0.80, 0.0, 1.0)
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.16
	mat.metallic = 0.0
	mat.uv1_scale = Vector3(0.48, 0.48, 0.48)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_sail_cloth(
	tint: Color = Color(0.87, 0.81, 0.70),
	roughness_val: float = 0.94,
	uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0)
) -> StandardMaterial3D:
	var mat_key := "sail_cloth_%s_%.2f_%s" % [tint.to_html(), roughness_val, str(uv_scale)]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_sail_maps(mat_key, tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.85
	mat.roughness_texture = maps["roughness"]
	mat.roughness = roughness_val
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.14
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_rope(
	key: String,
	base_col: Color = Color(0.66, 0.53, 0.34),
	roughness: float = 0.88,
	uv_scale: Vector3 = Vector3.ONE,
	triplanar: bool = false
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var maps := _get_or_build_rope_maps(key, base_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.75
	mat.roughness_texture = maps["roughness"]
	mat.roughness = roughness
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.20
	mat.metallic = 0.0
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = mat
	return mat


static func get_carved_relief(
	key: String,
	peak_col: Color,
	recess_col: Color,
	roughness: float = 0.34,
	metallic: float = 0.82,
	uv_scale: Vector3 = Vector3.ONE,
	triplanar: bool = true
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var maps := _get_or_build_relief_maps(key, peak_col, recess_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.65 if metallic > 0.3 else 1.15
	mat.roughness_texture = maps["roughness"]
	mat.roughness = roughness
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.18
	mat.metallic = metallic
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = mat
	return mat


static func get_metal(
	key: String,
	base_col: Color,
	roughness: float = 0.36,
	metallic: float = 0.90,
	uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0),
	triplanar: bool = true
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var eff_roughness := maxf(roughness, 0.16)
	var maps := _get_or_build_metal_maps(key, base_col, eff_roughness)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.28
	mat.roughness_texture = maps["roughness"]
	mat.roughness = eff_roughness
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.15
	mat.metallic = metallic
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = mat
	return mat


static func get_fabric(
	key: String,
	base_col: Color,
	roughness: float = 0.84,
	uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0),
	triplanar: bool = false,
	double_sided: bool = false
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var maps := _get_or_build_fabric_maps(key, base_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.42
	mat.roughness_texture = maps["roughness"]
	mat.roughness = roughness
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.34
	mat.metallic = 0.0
	mat.metallic_specular = 0.44
	mat.rim_enabled = true
	mat.rim = 0.38
	mat.rim_tint = 0.58
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = mat
	return mat


static func get_cloth(
	key: String,
	base_col: Color,
	roughness: float = 0.90,
	uv_scale: Vector3 = Vector3(2.0, 2.0, 2.0),
	double_sided: bool = false,
	triplanar: bool = false
) -> StandardMaterial3D:
	return get_fabric(key, base_col, roughness, uv_scale, double_sided, triplanar)


static func get_skin(
	key: String,
	base_col: Color,
	roughness: float = 0.54,
	uv_scale: Vector3 = Vector3(3.2, 3.2, 3.2)
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var maps := _get_or_build_shared_skin_maps()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_col
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.72
	mat.roughness_texture = maps["roughness"]
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.metallic_specular = 0.46
	mat.subsurf_scatter_enabled = true
	mat.subsurf_scatter_strength = 0.30
	mat.rim_enabled = true
	mat.rim = 0.18
	mat.rim_tint = 0.35
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = mat
	return mat


static func get_leather(tint: Color = Color(0.20, 0.12, 0.07)) -> StandardMaterial3D:
	var mat_key := "leather_" + tint.to_html()
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_shared_leather_maps()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.28
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.44
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.35
	mat.metallic = 0.0
	mat.metallic_specular = 0.62
	mat.uv1_scale = Vector3(3.6, 3.6, 3.6)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_brocade_leather(key: String, base_col: Color) -> StandardMaterial3D:
	var mat_key := "brocade_leather_%s_%s" % [key, base_col.to_html()]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_brocade_leather_maps(key, base_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.35
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.68
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.38
	mat.metallic = 0.0
	mat.metallic_specular = 0.48
	mat.rim_enabled = true
	mat.rim = 0.22
	mat.rim_tint = 0.55
	mat.uv1_scale = Vector3(3.4, 3.4, 3.4)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_silk_damask(key: String, base_col: Color, double_sided: bool = true) -> StandardMaterial3D:
	var mat_key := "silk_damask_%s_%s" % [key, base_col.to_html()]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_silk_damask_maps(key, base_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.25
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.48
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.30
	mat.metallic = 0.0
	mat.metallic_specular = 0.60
	mat.rim_enabled = true
	mat.rim = 0.34
	mat.rim_tint = 0.72
	mat.uv1_scale = Vector3(3.2, 3.2, 3.2)
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_hair_strands(key: String, base_col: Color) -> StandardMaterial3D:
	var mat_key := "hair_strands_%s_%s" % [key, base_col.to_html()]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_hair_maps(key, base_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.45
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.46
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.42
	mat.metallic = 0.0
	mat.metallic_specular = 0.56
	mat.anisotropy_enabled = true
	mat.anisotropy = 0.68
	mat.rim_enabled = true
	mat.rim = 0.24
	mat.rim_tint = 0.65
	mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_etched_steel(key: String, base_col: Color, roughness: float = 0.22) -> StandardMaterial3D:
	var mat_key := "etched_steel_%s_%s" % [key, base_col.to_html()]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_etched_steel_maps(key, base_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.95
	mat.roughness_texture = maps["roughness"]
	mat.roughness = roughness
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.35
	mat.metallic = 0.95
	mat.uv1_scale = Vector3(3.4, 3.4, 3.4)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_eye() -> StandardMaterial3D:
	var mat_key := "pirate_eye_gloss"
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.06, 0.05, 0.05)
	mat.roughness = 0.08
	mat.metallic = 0.0
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.85
	mat.clearcoat_roughness = 0.06
	_mat_cache[mat_key] = mat
	return mat


static func get_brick_masonry(
	cache_key: String = "galley_brick",
	brick_tint: Color = Color(0.52, 0.23, 0.16),
	uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0)
) -> StandardMaterial3D:
	var mat_key := "brick_%s_%s_%s" % [cache_key, brick_tint.to_html(), str(uv_scale)]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_brick_maps(cache_key, brick_tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.0
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 1.0
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_light_affect = 0.3
	mat.metallic = 0.0
	mat.metallic_specular = 0.2
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func get_gunstock_walnut(
	cache_key: String = "gunstock_walnut",
	tint: Color = Color(0.30, 0.17, 0.09)
) -> StandardMaterial3D:
	var mat_key := "walnut_%s_%s" % [cache_key, tint.to_html()]
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key]
	var maps := _get_or_build_walnut_maps(cache_key, tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.35
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.uv1_scale = Vector3(2.4, 2.4, 2.4)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_triplanar_sharpness = 2.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[mat_key] = mat
	return mat


static func _seamless_noise_bytes(
	seed_val: int,
	freq: float,
	octaves: int,
	sz: int,
	noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = noise_type
	n.frequency = freq
	n.fractal_octaves = octaves
	var img := n.get_seamless_image(sz, sz)
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img.get_data()


static func _wrap_delta(a: float, b: float, period: float) -> float:
	return fposmod(a - b + period * 0.5, period) - period * 0.5


static func _get_or_build_plank_maps(
	key: String,
	base_col: Color,
	dark_col: Color,
	planks_count: int,
	fore_aft: bool
) -> Dictionary:
	var cache_key := "plank_%s_%d" % [key, int(fore_aft)]
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 384
	var grain_b := _seamless_noise_bytes(key.hash(), 0.022, 3, sz)
	var fine_b := _seamless_noise_bytes(key.hash() ^ 0x5A3C, 0.095, 2, sz, FastNoiseLite.TYPE_PERLIN)
	var stain_b := _seamless_noise_bytes(key.hash() ^ 0x2F91, 0.012, 2, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	var fsz := float(sz)
	var plank_w := fsz / float(maxi(planks_count, 2))

	for y in range(sz):
		for x in range(sz):
			var along := float(y) if fore_aft else float(x)
			var across := float(x) if fore_aft else float(y)
			var plank_idx := int(floor(across / plank_w)) % maxi(planks_count, 2)
			var local_across := fposmod(across, plank_w)

			var p_hash := fposmod(sin(float(plank_idx) * 12.9898 + float(key.hash() & 255) * 0.13) * 43758.5453, 1.0)
			var plank_shade := 0.84 + 0.28 * p_hash
			var joint_pos := fposmod(float(plank_idx * 137 + 53) * (fsz / 256.0), fsz)

			# Toroidally wrapped wood knot (every second plank) so tile seams never clip a knot
			var knot_pull := 0.0
			var knot_dark := 0.0
			if (plank_idx % 2) == 0:
				var knot_along := fposmod(joint_pos + fsz * (0.37 + 0.23 * p_hash), fsz)
				var knot_across := plank_w * (0.32 + 0.36 * fposmod(p_hash * 7.13, 1.0))
				var da := _wrap_delta(along, knot_along, fsz) * 0.42
				var dc := (local_across - knot_across) * 1.15
				var kd := sqrt(da * da + dc * dc)
				knot_pull = 5.2 * exp(-kd * 0.14)
				knot_dark = clampf(1.0 - kd / 7.5, 0.0, 1.0)

			var s_along := int(along * 0.35) % sz
			var s_across := (int(across * 1.85) + plank_idx * 47) % sz
			var g := float(grain_b[s_across * sz + s_along]) / 255.0 - 0.5
			var f := float(fine_b[((int(across * 2.0) + plank_idx * 19) % sz) * sz + (int(along) % sz)]) / 255.0 - 0.5
			var weather := float(stain_b[y * sz + x]) / 255.0

			var ring_phase := (local_across * 0.48 + g * 8.5 + knot_pull) * 1.45
			var ring := sin(ring_phase) * 0.5 + 0.5
			var pores := sin(local_across * 3.4 + f * 6.0) * 0.5 + 0.5
			var h := 0.56 + ring * 0.10 + f * 0.06 - pores * 0.05 - knot_dark * 0.12

			var dist_edge := minf(local_across, plank_w - local_across)
			var dist_joint := absf(_wrap_delta(along, joint_pos, fsz))
			var seam_min := minf(dist_edge, dist_joint)

			var nail_d1 := absf(_wrap_delta(along, joint_pos + 13.0, fsz))
			var nail_d2 := absf(_wrap_delta(along, joint_pos - 13.0, fsz))
			var nail_along := minf(nail_d1, nail_d2)
			var nail_across := minf(
				absf(local_across - plank_w * 0.27),
				absf(local_across - plank_w * 0.73)
			)
			var nail_r := sqrt(nail_along * nail_along + nail_across * nail_across)

			var c: Color
			var r_val := 0.80 - ring * 0.16 + f * 0.10 + (1.0 - weather) * 0.08
			var ao_val := 0.86 + ring * 0.10 - knot_dark * 0.18

			if seam_min < 2.5:
				c = dark_col * (0.14 + 0.06 * weather)
				h = 0.03 + 0.04 * (seam_min / 2.5)
				r_val = 0.96
				ao_val = 0.14
			elif seam_min < 6.0:
				var bevel_t := (seam_min - 2.5) / 3.5
				var base_wood := dark_col.lerp(base_col, clampf(0.32 + ring * 0.50 + f * 0.20 - knot_dark * 0.38, 0.0, 1.0)) * plank_shade
				c = (dark_col * 0.34).lerp(base_wood, bevel_t)
				h = lerpf(0.18, h, bevel_t)
				ao_val = lerpf(0.38, ao_val, bevel_t)
			elif nail_r < 3.0:
				var rim := smoothstep(1.6, 2.9, nail_r)
				c = dark_col.lerp(base_col, 0.28) * lerpf(0.76, 0.56, rim)
				h = lerpf(0.48, 0.30, rim)
				r_val = 0.68
				ao_val = lerpf(0.80, 0.58, rim)
			else:
				var mix_t := clampf(0.30 + ring * 0.52 + f * 0.22 - knot_dark * 0.45 + (weather - 0.5) * 0.16, 0.0, 1.0)
				c = dark_col.lerp(base_col, mix_t) * plank_shade * (0.90 + 0.18 * weather)

			var idx := y * sz + x
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			rough_bytes[idx] = clampi(int(clampf(0.80 + (r_val - 0.80) * 0.35, 0.60, 0.98) * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(ao_val, 0.12, 1.0) * 255.0), 0, 255)
			heights[idx] = h

	var alb := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)
	var rough := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)
	var ao := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes)
	var norm := _height_to_normal(heights, sz, 1.6)
	var out := {
		"albedo": _to_tex(alb),
		"normal": _to_tex(norm),
		"roughness": _to_tex(rough),
		"ao": _to_tex(ao),
	}
	_tex_cache[cache_key] = out
	return out


static func _pack_pbr_maps(
	sz: int,
	alb_bytes: PackedByteArray,
	rough_bytes: PackedByteArray,
	ao_bytes: PackedByteArray,
	heights: PackedFloat32Array,
	normal_strength: float
) -> Dictionary:
	var out := {
		"albedo": _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)),
		"normal": _to_tex(_height_to_normal(heights, sz, normal_strength)),
		"roughness": _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)),
	}
	if not ao_bytes.is_empty():
		out["ao"] = _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes))
	return out


static func _get_or_build_brick_maps(key: String, brick_tint: Color) -> Dictionary:
	var cache_key := "brick_%s_%s" % [key, brick_tint.to_html()]
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var rows := 8
	var per_row := 4
	var row_h := float(sz) / float(rows)
	var brick_w := float(sz) / float(per_row)
	var mortar := 3.0
	var seed_val := key.hash()
	var pit_b := _seamless_noise_bytes(seed_val, 0.09, 3, sz)
	var soot_b := _seamless_noise_bytes(seed_val ^ 0x51F1, 0.02, 2, sz)
	var chip_b := _seamless_noise_bytes(seed_val ^ 0x7A3D, 0.22, 2, sz, FastNoiseLite.TYPE_PERLIN)
	var mortar_col := Color(0.62, 0.60, 0.54)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		var row := int(floor(float(y) / row_h))
		var ly := fposmod(float(y), row_h)
		var shift := brick_w * 0.5 if (row % 2) == 1 else 0.0
		for x in range(sz):
			var idx := y * sz + x
			var ux := fposmod(float(x) - shift, float(sz))
			var col := int(floor(ux / brick_w))
			var lx := fposmod(ux, brick_w)
			var pit := float(pit_b[idx]) / 255.0
			var soot := float(soot_b[idx]) / 255.0
			var chip := float(chip_b[idx]) / 255.0
			var b_hash := fposmod(sin(float(row * 31 + col * 17) * 12.9898 + float(seed_val & 255)) * 43758.5453, 1.0)

			# Distance to the nearest brick edge; mortar joints are recessed below it.
			var edge := minf(minf(lx, brick_w - lx), minf(ly, row_h - ly))
			var edge_noisy := edge + (chip - 0.5) * 3.2
			var c: Color
			var h: float
			var r_val: float
			var ao_val: float
			if edge_noisy < mortar:
				c = mortar_col * (0.82 + 0.28 * pit)
				h = 0.10 + 0.05 * pit
				r_val = 0.96
				ao_val = 0.45
			else:
				var bevel := smoothstep(mortar, mortar + 4.0, edge_noisy)
				var tone := 0.80 + 0.40 * b_hash
				c = brick_tint * tone * (0.88 + 0.22 * pit)
				c = c.lerp(Color(0.16, 0.10, 0.08), clampf((soot - 0.55) * 0.9, 0.0, 0.4))
				c = c.lerp(Color(c.r * 1.15, c.g * 1.05, c.b * 0.95), b_hash * 0.2)
				h = 0.30 + 0.50 * bevel + pit * 0.08
				r_val = 0.88 + 0.06 * pit
				ao_val = lerpf(0.55, 1.0, bevel)

			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			rough_bytes[idx] = clampi(int(clampf(r_val, 0.86, 0.96) * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(ao_val * 255.0), 0, 255)
			heights[idx] = h

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 3.0)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_walnut_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "walnut_%s_%s" % [key, base_col.to_html()]
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var seed_val := key.hash()
	var warp_b := _seamless_noise_bytes(seed_val, 0.012, 3, sz)
	var burl_b := _seamless_noise_bytes(seed_val ^ 0x33C1, 0.03, 2, sz)
	var pore_b := _seamless_noise_bytes(seed_val ^ 0x6B2E, 0.35, 1, sz, FastNoiseLite.TYPE_PERLIN)
	var light_col := base_col.lerp(Color(0.62, 0.38, 0.19), 0.55)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var fsz := float(sz)

	for y in range(sz):
		var v := float(y) / fsz
		for x in range(sz):
			var idx := y * sz + x
			var u := float(x) / fsz
			var warp := float(warp_b[idx]) / 255.0 - 0.5
			var burl := float(burl_b[idx]) / 255.0
			var pore := float(pore_b[idx]) / 255.0
			# Integer cycle counts keep the flowing cathedral grain seamless in both axes.
			var flow := sin(TAU * (v * 11.0 + warp * 2.6 + sin(TAU * u) * 0.10))
			var fine := sin(TAU * (v * 47.0 + warp * 5.0)) * 0.5 + 0.5
			var grain := flow * 0.5 + 0.5
			var tone := clampf(grain * 0.55 + fine * 0.15 + burl * 0.30, 0.0, 1.0)
			var c := base_col.lerp(light_col, tone) * (0.92 + 0.14 * fine)
			var pit := clampf((pore - 0.62) * 3.0, 0.0, 1.0)
			c *= 1.0 - pit * 0.35
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			# Oiled finish: effective roughness (texture x 1.0) stays within 0.38-0.52.
			rough_bytes[idx] = clampi(int(clampf(0.40 + pit * 0.10 + (1.0 - grain) * 0.04, 0.38, 0.52) * 255.0), 0, 255)
			heights[idx] = 0.6 + grain * 0.08 - pit * 0.12

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, PackedByteArray(), heights, 1.2)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_rope_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "rope_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var fiber_b := _seamless_noise_bytes(key.hash() ^ 0x7712, 0.08, 3, sz, FastNoiseLite.TYPE_PERLIN)
	var tar_b := _seamless_noise_bytes(key.hash() ^ 0x3C09, 0.025, 2, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	var dark_tar := base_col * 0.34
	var sun_bleach := base_col.lerp(Color(0.86, 0.77, 0.58), 0.38)
	var fsz := float(sz)

	for y in range(sz):
		var v := float(y) / fsz
		for x in range(sz):
			var u := float(x) / fsz
			var idx := y * sz + x
			var fib := float(fiber_b[idx]) / 255.0 - 0.5
			var tar := float(tar_b[idx]) / 255.0

			# 3-strand helical hawser twist (integer frequencies -> seamless in u and v)
			var strand_t := fposmod(u * 3.0 + v * 3.0 + fib * 0.04, 1.0)
			var ply := sin(strand_t * PI)
			var ply_round := sqrt(maxf(ply, 0.0))
			var yarn := sin((u * 21.0 - v * 15.0 + fib * 0.6) * TAU) * 0.5 + 0.5
			var h := ply_round * 0.78 + yarn * 0.14 * ply_round + fib * 0.10

			var groove := clampf((ply - 0.12) / 0.88, 0.0, 1.0)
			var c := dark_tar.lerp(base_col, groove)
			c = c.lerp(sun_bleach, clampf((ply_round - 0.55) * 1.4 + (yarn - 0.5) * 0.25, 0.0, 0.65))
			c *= 0.86 + 0.24 * tar

			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			var rv := clampf(0.95 - ply_round * 0.14 + fib * 0.08, 0.68, 0.98)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			var ao_v := clampf(0.18 + 0.82 * pow(ply_round, 0.75), 0.15, 1.0)
			ao_bytes[idx] = clampi(int(ao_v * 255.0), 0, 255)
			heights[idx] = h

	var alb := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)
	var rough := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)
	var ao := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes)
	var norm := _height_to_normal(heights, sz, 3.8)
	var out := {
		"albedo": _to_tex(alb),
		"normal": _to_tex(norm),
		"roughness": _to_tex(rough),
		"ao": _to_tex(ao),
	}
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_relief_maps(key: String, peak_col: Color, recess_col: Color) -> Dictionary:
	var cache_key := "relief_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var pat_b := _seamless_noise_bytes(key.hash() ^ 0x91B4, 0.055, 3, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	var fsz := float(sz)
	for y in range(sz):
		var v := float(y) / fsz
		var border_d := minf(v, 1.0 - v)
		var border_h := 0.0
		if border_d < 0.08:
			border_h = 0.75 + 0.22 * sin((border_d / 0.08) * PI)
		elif border_d < 0.13:
			border_h = 0.45 * sin(((border_d - 0.08) / 0.05) * PI)

		for x in range(sz):
			var u := float(x) / fsz
			var idx := y * sz + x
			var pat := float(pat_b[idx]) / 255.0

			var cell_u := fposmod(u * 2.0, 1.0) - 0.5
			var cv := (v - 0.5) * 1.45
			var r_med := sqrt(cell_u * cell_u * 1.35 + cv * cv)
			var ang := atan2(cv, cell_u)

			var petal := 0.5 + 0.5 * cos(ang * 8.0)
			var med_outer := clampf(1.0 - absf(r_med - (0.21 + 0.035 * petal)) / 0.055, 0.0, 1.0)
			var med_boss := clampf(1.0 - r_med / 0.11, 0.0, 1.0)
			var med_h := maxf(med_outer * 0.78, sin(med_boss * PI * 0.5) * 0.95)

			var sx := absf(cell_u) - 0.33
			var scroll_wave := 0.16 * sin(sx * 14.0)
			var scroll_spine := clampf(1.0 - absf(cv - scroll_wave) / 0.085, 0.0, 1.0) * _step_range(absf(cell_u), 0.16, 0.49)
			var vx := absf(cell_u) - 0.39
			var vy := absf(cv) - 0.21
			var vr := sqrt(vx * vx + vy * vy)
			var vang := atan2(vy, vx)
			var volute := clampf(1.0 - absf(vr - 0.095) / 0.042, 0.0, 1.0) * (0.65 + 0.35 * cos(vang * 3.0))
			var bead := 0.0
			if absf(border_d - 0.145) < 0.022:
				bead = 0.62 * maxf(sin(u * 32.0 * PI), 0.0)

			var motif_h := maxf(med_h, maxf(scroll_spine * 0.82, maxf(volute * 0.80, bead)))
			var h := clampf(maxf(border_h, motif_h) + (pat - 0.5) * 0.08, 0.0, 1.0)

			var gilt_t := smoothstep(0.18, 0.72, h)
			var c := recess_col.lerp(peak_col, gilt_t) * (0.86 + 0.24 * pat)
			if h > 0.76:
				c = c.lerp(Color(1.0, 0.93, 0.70), (h - 0.76) * 1.1)

			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			var rv := clampf(lerpf(0.80, 0.22, gilt_t) + (0.5 - pat) * 0.12, 0.16, 0.92)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			var ao_v := clampf(0.22 + 0.78 * smoothstep(0.0, 0.58, h), 0.18, 1.0)
			ao_bytes[idx] = clampi(int(ao_v * 255.0), 0, 255)
			heights[idx] = h

	var alb := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)
	var rough := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)
	var ao := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes)
	var norm := _height_to_normal(heights, sz, 4.2)
	var out := {
		"albedo": _to_tex(alb),
		"normal": _to_tex(norm),
		"roughness": _to_tex(rough),
		"ao": _to_tex(ao),
	}
	_tex_cache[cache_key] = out
	return out


static func _step_range(val: float, lo: float, hi: float) -> float:
	if val < lo or val > hi:
		return 0.0
	return smoothstep(lo, lo + 0.04, val) * (1.0 - smoothstep(hi - 0.04, hi, val))


static func _get_or_build_metal_maps(key: String, base_col: Color, base_roughness: float = 0.36) -> Dictionary:
	var cache_key := "metal_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var pit_b := _seamless_noise_bytes(key.hash(), 0.065, 3, sz)
	var fine_b := _seamless_noise_bytes(key.hash() ^ 0x44E1, 0.16, 2, sz, FastNoiseLite.TYPE_CELLULAR)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	# The material multiplies this texture by `base_roughness`, so the effective per-texel floor is
	# maxf(0.16, base_roughness * 0.78); mirror-like texels would otherwise bloom into HDR fireflies.
	var tex_floor := minf(1.0, maxf(0.16, base_roughness * 0.78) / maxf(base_roughness, 0.01))
	var is_dark_iron := base_col.s < 0.25 and base_col.v < 0.48
	var lum := base_col.get_luminance()
	var neutral := Color(lum, lum, lum * 1.03)

	for i in range(sz * sz):
		var v := float(pit_b[i]) / 255.0
		var cell := float(fine_b[i]) / 255.0
		var h := v * 0.62 + cell * 0.38
		var shade := 0.74 + h * 0.44
		var rgb := i * 3
		var c: Color
		if is_dark_iron:
			c = neutral * (0.62 + h * 0.76)
		else:
			var patina := clampf((0.42 - h) * 0.35, 0.0, 0.14)
			c = Color(
				base_col.r * shade - patina * 0.3,
				base_col.g * shade + patina * 0.25,
				base_col.b * shade + patina * 0.10
			)
		alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
		alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
		alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
		var rv := clampf(0.78 + (1.0 - h) * 0.22, tex_floor, 1.0)
		rough_bytes[i] = clampi(int(rv * 255.0), 0, 255)
		ao_bytes[i] = clampi(int(clampf(0.45 + h * 0.55, 0.25, 1.0) * 255.0), 0, 255)
		heights[i] = h

	var alb := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)
	var rough := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)
	var ao := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes)
	var norm := _height_to_normal(heights, sz, 2.3)
	var out := {
		"albedo": _to_tex(alb),
		"normal": _to_tex(norm),
		"roughness": _to_tex(rough),
		"ao": _to_tex(ao),
	}
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_spar_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "spar_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 512
	var grain_b := _seamless_noise_bytes(key.hash() ^ 0x31A7, 0.018, 3, sz)
	var fine_b := _seamless_noise_bytes(key.hash() ^ 0x6D23, 0.085, 2, sz, FastNoiseLite.TYPE_PERLIN)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	var dark_col := base_col * 0.62
	var light_col := base_col.lerp(Color(0.76, 0.58, 0.36), 0.22)
	var fsz := float(sz)

	for y in range(sz):
		var v := float(y) / fsz
		for x in range(sz):
			var u := float(x) / fsz
			var idx := y * sz + x
			var g := float(grain_b[(int(y * 0.25) % sz) * sz + x]) / 255.0 - 0.5
			var f := float(fine_b[idx]) / 255.0 - 0.5
			# Smooth vertical turned-timber grain with no horizontal plank seams or bolt holes.
			var ring := sin(TAU * (u * 14.0 + g * 2.2 + sin(TAU * v) * 0.06)) * 0.5 + 0.5
			var fiber := sin(TAU * (u * 56.0 + f * 3.0)) * 0.5 + 0.5
			var mix_t := clampf(ring * 0.58 + fiber * 0.18 + (g + 0.5) * 0.24, 0.0, 1.0)
			var c := dark_col.lerp(light_col, mix_t) * (0.92 + 0.14 * f)
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			rough_bytes[idx] = clampi(int(clampf(0.74 + (1.0 - ring) * 0.12 + f * 0.06, 0.62, 0.90) * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(0.84 + ring * 0.14, 0.72, 1.0) * 255.0), 0, 255)
			heights[idx] = 0.55 + ring * 0.14 + fiber * 0.06 + f * 0.05

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 1.3)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_bulkhead_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "bulkhead_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 512
	var grain_b := _seamless_noise_bytes(key.hash() ^ 0x4B89, 0.020, 3, sz)
	var fine_b := _seamless_noise_bytes(key.hash() ^ 0x19E5, 0.090, 2, sz, FastNoiseLite.TYPE_PERLIN)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	var dark_col := base_col * 0.54
	var plank_count := 8
	var plank_h := float(sz) / float(plank_count)

	for y in range(sz):
		var plank_idx := int(floor(float(y) / plank_h)) % plank_count
		var local_y := fposmod(float(y), plank_h)
		var dist_seam := minf(local_y, plank_h - local_y)
		var p_hash := fposmod(sin(float(plank_idx) * 19.31 + float(key.hash() & 255) * 0.17) * 43758.5453, 1.0)
		var plank_shade := 0.88 + 0.22 * p_hash
		for x in range(sz):
			var idx := y * sz + x
			var g := float(grain_b[((int(y * 1.6) + plank_idx * 37) % sz) * sz + (int(x * 0.30) % sz)]) / 255.0 - 0.5
			var f := float(fine_b[idx]) / 255.0 - 0.5
			var ring := sin((local_y * 0.42 + g * 7.5) * 1.35) * 0.5 + 0.5
			var h := 0.58 + ring * 0.10 + f * 0.05
			var c: Color
			var r_val := 0.78 - ring * 0.10 + f * 0.08
			var ao_val := 0.88 + ring * 0.08

			# Clean horizontal tongue-and-groove V-groove without floorboard butt-bolts.
			if dist_seam < 2.0:
				c = dark_col * 0.42
				h = 0.14 + 0.10 * (dist_seam / 2.0)
				r_val = 0.92
				ao_val = 0.38
			elif dist_seam < 5.5:
				var bevel := (dist_seam - 2.0) / 3.5
				var wood := dark_col.lerp(base_col, clampf(0.45 + ring * 0.40 + f * 0.15, 0.0, 1.0)) * plank_shade
				c = (dark_col * 0.62).lerp(wood, bevel)
				h = lerpf(0.32, h, bevel)
				ao_val = lerpf(0.58, ao_val, bevel)
			else:
				c = dark_col.lerp(base_col, clampf(0.44 + ring * 0.42 + f * 0.14, 0.0, 1.0)) * plank_shade

			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(c.r * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(c.b * 255.0), 0, 255)
			rough_bytes[idx] = clampi(int(clampf(r_val, 0.62, 0.96) * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(ao_val, 0.28, 1.0) * 255.0), 0, 255)
			heights[idx] = h

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 1.6)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_sail_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "sail_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 512
	var cloth_b := _seamless_noise_bytes(key.hash() ^ 0x91D3, 0.024, 3, sz)
	var slub_b := _seamless_noise_bytes(key.hash() ^ 0x52C7, 0.11, 2, sz, FastNoiseLite.TYPE_PERLIN)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var idx := y * sz + x
			var cloth := float(cloth_b[idx]) / 255.0
			var slub := float(slub_b[idx]) / 255.0 - 0.5
			# Fine 2 px plain-weave flax linen (warp & weft), never giant chevron bands.
			var warp := sin(float(x) * (TAU / 3.0)) * 0.5 + 0.5
			var weft := sin(float(y) * (TAU / 3.0)) * 0.5 + 0.5
			var weave := warp * 0.52 + weft * 0.48
			# Vertical stitched sail-panel cloth seams every 64 px with double-stitch lines.
			var panel_x := x % 64
			var seam_d := minf(float(panel_x), float(64 - panel_x))
			var in_groove := seam_d < 1.5
			var on_stitch := (absf(seam_d - 3.5) < 0.9 or absf(seam_d - 6.0) < 0.9) and ((y % 6) < 3)
			var h := 0.24 if in_groove else (0.72 if on_stitch else (0.48 + weave * 0.20 + slub * 0.12))
			var shade := 0.80 if in_groove else (0.94 if on_stitch else (0.89 + weave * 0.08 + (cloth - 0.5) * 0.14 + slub * 0.06))
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(base_col.r * shade * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(base_col.g * shade * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(base_col.b * shade * 255.0), 0, 255)
			rough_bytes[idx] = clampi(int(clampf(0.92 + (1.0 - weave) * 0.06, 0.86, 0.99) * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int((0.68 if in_groove else (0.90 + weave * 0.08)) * 255.0), 0, 255)
			heights[idx] = h

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 1.5)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_fabric_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "fabric_" + key
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var h_seed := key.hash()
	var nap_b := _seamless_noise_bytes(h_seed, 0.016, 3, sz)
	var cloth_b := _seamless_noise_bytes(h_seed ^ 0x4A91, 0.052, 3, sz)
	var fold_b := _seamless_noise_bytes(h_seed ^ 0x1E67, 0.028, 2, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var idx := y * sz + x
			var nap := float(nap_b[idx]) / 255.0
			var cloth := float(cloth_b[idx]) / 255.0
			var fold_w := float(fold_b[idx]) / 255.0
			var drape := sin((float(y) * 0.085 + float(x) * 0.035 + fold_w * 5.2)) * 0.5 + 0.5
			var warp := sin(float(x) * (TAU / 3.5)) * 0.5 + 0.5
			var weft := sin(float(y) * (TAU / 3.5)) * 0.5 + 0.5
			var twill := sin(float(x + y * 2) * (TAU / 4.5)) * 0.5 + 0.5
			var weave := warp * 0.34 + weft * 0.26 + twill * 0.40
			var seam_d := minf(float(x % 64), float(64 - (x % 64)))
			var seam := seam_d < 1.5
			var seam_wear := clampf(1.0 - absf(seam_d - 2.6) / 3.2, 0.0, 1.0) * (0.45 + 0.55 * cloth)
			var stitch := (absf(seam_d - 3.6) < 0.95) and ((y % 6) < 3)
			var h := 0.16 if seam else (0.82 if stitch else (0.34 + drape * 0.26 + weave * 0.24 + cloth * 0.16))
			var crushed := (nap - 0.5) * 0.34 + (drape - 0.5) * 0.18 + (cloth - 0.5) * 0.16
			var shade := 0.68 if seam else (1.10 if stitch else clampf(0.88 + weave * 0.12 + crushed + seam_wear * 0.16, 0.58, 1.24))
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(clampf(base_col.r * shade + seam_wear * 0.035, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(clampf(base_col.g * shade + seam_wear * 0.030, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(clampf(base_col.b * shade + seam_wear * 0.024, 0.0, 1.0) * 255.0), 0, 255)
			var rv := clampf(0.88 - nap * 0.22 - drape * 0.08 + (1.0 - weave) * 0.08, 0.56, 0.97)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			var ao_v := 0.34 if seam else (0.58 + drape * 0.18 + weave * 0.24)
			ao_bytes[idx] = clampi(int(clampf(ao_v, 0.28, 1.0) * 255.0), 0, 255)
			heights[idx] = clampf(h, 0.0, 1.0)

	var alb := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)
	var rough := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)
	var ao := Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes)
	var norm := _height_to_normal(heights, sz, 3.2)
	var out := {
		"albedo": _to_tex(alb),
		"normal": _to_tex(norm),
		"roughness": _to_tex(rough),
		"ao": _to_tex(ao),
	}
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_shared_skin_maps() -> Dictionary:
	if _tex_cache.has("skin_shared_detail"):
		return {
			"albedo": _tex_cache["skin_shared_detail"],
			"normal": _tex_cache["skin_shared_n"],
			"roughness": _tex_cache["skin_shared_r"],
		}
	var sz := 512
	var pores_b := _seamless_noise_bytes(0x51A7 ^ 0x19A7, 0.14, 2, sz, FastNoiseLite.TYPE_CELLULAR)
	var micro_b := _seamless_noise_bytes(0x51A7 ^ 0x77D3, 0.34, 2, sz, FastNoiseLite.TYPE_CELLULAR)
	var grain_b := _seamless_noise_bytes(0x51A7, 0.026, 3, sz)
	var crease_b := _seamless_noise_bytes(0x9C31, 0.055, 3, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for i in range(sz * sz):
		var p := float(pores_b[i]) / 255.0
		var mp := float(micro_b[i]) / 255.0
		var g := float(grain_b[i]) / 255.0
		var c := float(crease_b[i]) / 255.0
		var freckle := -0.085 if (g < 0.24 and p > 0.58) else 0.0
		var shade := clampf(0.90 + p * 0.09 + mp * 0.04 + (g - 0.5) * 0.11 + freckle, 0.72, 1.04)
		var rgb := i * 3
		alb_bytes[rgb] = clampi(int(clampf(shade + (0.5 - g) * 0.048, 0.0, 1.0) * 255.0), 0, 255)
		alb_bytes[rgb + 1] = clampi(int(clampf(shade - absf(g - 0.5) * 0.016, 0.0, 1.0) * 255.0), 0, 255)
		alb_bytes[rgb + 2] = clampi(int(clampf(shade - (0.5 - g) * 0.036, 0.0, 1.0) * 255.0), 0, 255)
		var rv := clampf(0.45 + (1.0 - p) * 0.22 + (1.0 - mp) * 0.08 + (c - 0.5) * 0.12, 0.28, 0.84)
		rough_bytes[i] = clampi(int(rv * 255.0), 0, 255)
		heights[i] = clampf(0.46 + p * 0.26 + mp * 0.16 + c * 0.12 + g * 0.05, 0.0, 1.0)

	var alb_tex := _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes))
	var rough_tex := _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes))
	var norm_tex := _to_tex(_height_to_normal(heights, sz, 2.05))
	_tex_cache["skin_shared_detail"] = alb_tex
	_tex_cache["skin_shared_n"] = norm_tex
	_tex_cache["skin_shared_r"] = rough_tex
	return {
		"albedo": alb_tex,
		"normal": norm_tex,
		"roughness": rough_tex,
	}


static func _get_or_build_shared_leather_maps() -> Dictionary:
	var cache_key := "leather_shared"
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var pebble_b := _seamless_noise_bytes(0x4E47, 0.17, 2, sz, FastNoiseLite.TYPE_CELLULAR)
	var crease_b := _seamless_noise_bytes(0x4E47 ^ 0x3F21, 0.042, 3, sz)
	var wear_b := _seamless_noise_bytes(0x4E47 ^ 0x7A13, 0.018, 3, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var i := y * sz + x
			var peb := float(pebble_b[i]) / 255.0
			var cr := float(crease_b[i]) / 255.0
			var wr := float(wear_b[i]) / 255.0
			var fold := 1.0 - absf(cr * 2.0 - 1.0)
			var h_wrinkle := sin(float(y) * 0.16 + cr * 4.2) * 0.5 + 0.5
			var crease_cut := maxf(0.0, fold - 0.66) * 2.9 + maxf(0.0, 0.36 - h_wrinkle) * 0.65
			var scuff := maxf(0.0, wr - 0.56) * 1.45
			var shade := clampf(0.78 + peb * 0.18 + scuff * 0.42 - crease_cut * 0.28, 0.42, 1.35)
			var rgb := i * 3
			alb_bytes[rgb] = clampi(int(clampf(shade * 1.08 + scuff * 0.10, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(clampf(shade * 0.99 + scuff * 0.05, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(clampf(shade * 0.90, 0.0, 1.0) * 255.0), 0, 255)
			var rv := clampf(0.36 + (1.0 - peb) * 0.22 + crease_cut * 0.26 + scuff * 0.16, 0.22, 0.86)
			rough_bytes[i] = clampi(int(rv * 255.0), 0, 255)
			ao_bytes[i] = clampi(int(clampf(0.88 + peb * 0.10 - crease_cut * 0.36, 0.32, 1.0) * 255.0), 0, 255)
			heights[i] = clampf(0.56 + peb * 0.30 + h_wrinkle * 0.12 - crease_cut * 0.38, 0.0, 1.0)

	var out := {
		"albedo": _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, alb_bytes)),
		"normal": _to_tex(_height_to_normal(heights, sz, 2.85)),
		"roughness": _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_L8, rough_bytes)),
		"ao": _to_tex(Image.create_from_data(sz, sz, false, Image.FORMAT_L8, ao_bytes)),
	}
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_brocade_leather_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "brocade_lth_" + key + "_" + base_col.to_html()
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var h_seed := key.hash()
	var suede_b := _seamless_noise_bytes(h_seed ^ 0x227B, 0.022, 3, sz)
	var grain_b := _seamless_noise_bytes(h_seed ^ 0x6D19, 0.14, 2, sz, FastNoiseLite.TYPE_CELLULAR)
	var stain_b := _seamless_noise_bytes(h_seed ^ 0x91C3, 0.048, 3, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var idx := y * sz + x
			var su := float(suede_b[idx]) / 255.0
			var gr := float(grain_b[idx]) / 255.0
			var st := float(stain_b[idx]) / 255.0
			var motif := (sin(float(x + y) * (TAU / 16.0)) * sin(float(x - y) * (TAU / 16.0))) * 0.5 + 0.5
			var seam_d := minf(float(x % 64), float(64 - (x % 64)))
			var seam := seam_d < 1.5
			var edge_scuff := clampf(1.0 - absf(seam_d - 3.2) / 4.0, 0.0, 1.0) * (0.4 + 0.6 * su)
			var mottling := (su - 0.5) * 0.44 + (st - 0.5) * 0.24 + (gr - 0.5) * 0.14
			var shade := 0.58 if seam else clampf(0.86 + mottling + motif * 0.10 + edge_scuff * 0.24, 0.48, 1.32)
			var warm_scuff := maxf(0.0, su - 0.58) * 0.12 + edge_scuff * 0.08
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(clampf(base_col.r * shade + warm_scuff, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(clampf(base_col.g * shade + warm_scuff * 0.68, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(clampf(base_col.b * shade + warm_scuff * 0.34, 0.0, 1.0) * 255.0), 0, 255)
			var rv := clampf(0.76 - su * 0.24 + (1.0 - gr) * 0.14 - motif * 0.06, 0.44, 0.92)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(0.38 if seam else (0.68 + gr * 0.18 + motif * 0.12), 0.32, 1.0) * 255.0), 0, 255)
			heights[idx] = 0.18 if seam else clampf(0.44 + gr * 0.26 + motif * 0.18 + st * 0.12, 0.0, 1.0)

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 3.1)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_silk_damask_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "silk_damask_" + key + "_" + base_col.to_html()
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var h_seed := key.hash()
	var fold_b := _seamless_noise_bytes(h_seed ^ 0x55C1, 0.026, 3, sz)
	var floral_b := _seamless_noise_bytes(h_seed ^ 0x8A43, 0.075, 2, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var idx := y * sz + x
			var fl := float(fold_b[idx]) / 255.0
			var dm := float(floral_b[idx]) / 255.0
			var ripple := sin(float(y) * 0.22 + float(x) * 0.07 + fl * 5.8) * 0.5 + 0.5
			var damask := smoothstep(0.46, 0.62, (sin(float(x) * (TAU / 24.0) + dm * 2.2) * cos(float(y) * (TAU / 24.0) - dm * 2.0)) * 0.5 + 0.5)
			var sheen := (ripple - 0.5) * 0.34 + damask * 0.14 + (fl - 0.5) * 0.18
			var shade := clampf(0.86 + sheen, 0.52, 1.28)
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(clampf(base_col.r * shade + damask * 0.04, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(clampf(base_col.g * shade + damask * 0.03, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(clampf(base_col.b * shade + damask * 0.02, 0.0, 1.0) * 255.0), 0, 255)
			var rv := clampf(0.58 - damask * 0.20 - ripple * 0.14 + fl * 0.12, 0.28, 0.78)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(0.64 + ripple * 0.26 + damask * 0.08, 0.45, 1.0) * 255.0), 0, 255)
			heights[idx] = clampf(0.36 + ripple * 0.40 + damask * 0.14 + fl * 0.10, 0.0, 1.0)

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 3.0)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_hair_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "hair_maps_" + key + "_" + base_col.to_html()
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var h_seed := key.hash()
	var lock_b := _seamless_noise_bytes(h_seed ^ 0x33D9, 0.035, 2, sz)
	var strand_b := _seamless_noise_bytes(h_seed ^ 0x771E, 0.14, 2, sz, FastNoiseLite.TYPE_PERLIN)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var idx := y * sz + x
			var sy := int(y / 4) * sz + x
			var lk := float(lock_b[idx]) / 255.0
			var st := float(strand_b[sy]) / 255.0
			var fine := sin(float(x) * (TAU / 3.2) + lk * 4.5) * 0.5 + 0.5
			var clump := sin(float(x) * (TAU / 14.0) + lk * 3.0) * 0.5 + 0.5
			var fiber := fine * 0.58 + clump * 0.42
			var shade := clampf(0.72 + fiber * 0.42 + (st - 0.5) * 0.24, 0.45, 1.32)
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(clampf(base_col.r * shade + fiber * 0.025, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(clampf(base_col.g * shade + fiber * 0.018, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(clampf(base_col.b * shade + fiber * 0.010, 0.0, 1.0) * 255.0), 0, 255)
			var rv := clampf(0.58 - fiber * 0.22 + lk * 0.08, 0.30, 0.72)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(0.46 + clump * 0.34 + fine * 0.20, 0.35, 1.0) * 255.0), 0, 255)
			heights[idx] = clampf(0.24 + clump * 0.40 + fine * 0.36, 0.0, 1.0)

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 3.6)
	_tex_cache[cache_key] = out
	return out


static func _get_or_build_etched_steel_maps(key: String, base_col: Color) -> Dictionary:
	var cache_key := "etched_steel_" + key + "_" + base_col.to_html()
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var sz := 256
	var h_seed := key.hash()
	var swirl_b := _seamless_noise_bytes(h_seed ^ 0x61A5, 0.034, 3, sz)
	var scratch_b := _seamless_noise_bytes(h_seed ^ 0xB419, 0.15, 2, sz)

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(sz * sz * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(sz * sz)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(sz * sz)
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in range(sz):
		for x in range(sz):
			var idx := y * sz + x
			var sw := float(swirl_b[idx]) / 255.0
			var sc := float(scratch_b[(y * sz + ((x + y * 2) % sz)) % (sz * sz)]) / 255.0
			var damascus := sin(float(y) * 0.14 + sw * 9.5) * 0.5 + 0.5
			var scratch := maxf(0.0, sc - 0.72) * 2.4
			var shade := clampf(0.66 + damascus * 0.38 + scratch * 0.22, 0.42, 1.18)
			var rgb := idx * 3
			alb_bytes[rgb] = clampi(int(clampf(base_col.r * shade, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 1] = clampi(int(clampf(base_col.g * shade, 0.0, 1.0) * 255.0), 0, 255)
			alb_bytes[rgb + 2] = clampi(int(clampf(base_col.b * shade, 0.0, 1.0) * 255.0), 0, 255)
			var rv := clampf(0.38 - damascus * 0.18 + scratch * 0.16, 0.12, 0.54)
			rough_bytes[idx] = clampi(int(rv * 255.0), 0, 255)
			ao_bytes[idx] = clampi(int(clampf(0.68 + damascus * 0.28 - scratch * 0.14, 0.45, 1.0) * 255.0), 0, 255)
			heights[idx] = clampf(0.45 + damascus * 0.24 - scratch * 0.32, 0.0, 1.0)

	var out := _pack_pbr_maps(sz, alb_bytes, rough_bytes, ao_bytes, heights, 2.4)
	_tex_cache[cache_key] = out
	return out


static func _height_to_normal(heights: PackedFloat32Array, sz: int, strength: float) -> Image:
	var norm_bytes := PackedByteArray()
	norm_bytes.resize(sz * sz * 3)
	for y in range(sz):
		var ym := (y - 1 + sz) % sz
		var yp := (y + 1) % sz
		var row := y * sz
		var row_m := ym * sz
		var row_p := yp * sz
		for x in range(sz):
			var xm := (x - 1 + sz) % sz
			var xp := (x + 1) % sz
			var hl := heights[row + xm]
			var hr := heights[row + xp]
			var hu := heights[row_m + x]
			var hd := heights[row_p + x]
			# OpenGL tangent space: +X right, +Y up (toward y = 0)
			var dx := (hl - hr) * strength
			var dy := (hd - hu) * strength
			var inv_len := 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			var rgb := (row + x) * 3
			norm_bytes[rgb] = clampi(int((dx * inv_len * 0.5 + 0.5) * 255.0), 0, 255)
			norm_bytes[rgb + 1] = clampi(int((dy * inv_len * 0.5 + 0.5) * 255.0), 0, 255)
			norm_bytes[rgb + 2] = clampi(int((inv_len * 0.5 + 0.5) * 255.0), 0, 255)
	var norm_img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, norm_bytes)
	norm_img.generate_mipmaps(true)
	return norm_img


static func get_smoke_texture() -> ImageTexture:
	if _tex_cache.has("soft_smoke"):
		return _tex_cache["soft_smoke"]
	var sz := 64
	var n := FastNoiseLite.new()
	n.seed = 1718
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.08
	n.fractal_octaves = 3
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var dist := sqrt(dx * dx + dy * dy)
			var radial := clampf(1.0 - dist, 0.0, 1.0)
			radial = radial * radial * (3.0 - 2.0 * radial)
			var wisp := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var alpha := clampf(radial * (0.45 + 0.75 * wisp), 0.0, 1.0) * 0.72
			var shade := 0.74 + 0.20 * wisp
			img.set_pixel(x, y, Color(shade, shade * 0.98, shade * 0.94, alpha))
	var tex := _to_tex(img)
	_tex_cache["soft_smoke"] = tex
	return tex


static func _to_tex(img: Image) -> ImageTexture:
	if not img.has_mipmaps():
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
