class_name PopgunSpaceBackdrop
extends Node3D
## Procedural deep-space environment for the PopGun Space Arena demo.
##
## Zero external textures or models:
## - Custom Godot 4 `Sky` shader with multi-layer stars, two-tone nebulae, and a blazing sun.
## - World-fixed ringed gas giant + orbiting moon anchored to camera position for infinite parallax.
## - Perimeter 3D asteroid field + holographic sector corner brackets around `+-arena_half`.

const SUN_DIR := Vector3(0.433, 0.156, -0.888) # +26 deg azimuth, +9 deg elevation from -Z
const PLANET_DIR := Vector3(-0.438, 0.052, -0.897) # -26 deg azimuth, +3 deg elevation
const PLANET_DIST := 5040.0
const PLANET_RADIUS := 882.0
const MOON_ORBIT_RADIUS := 1736.0
const MOON_ORBIT_SPEED := TAU / 480.0 # 8-minute orbit

const SKY_SHADER_CODE := """
shader_type sky;

uniform vec3 sun_dir = vec3(0.433, 0.156, -0.888);

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 5; i++) {
		v += a * noise3(p);
		p = p * 2.05 + vec3(13.7, 7.3, 19.1);
		a *= 0.48;
	}
	return v;
}

vec3 star_layer(vec3 dir, float scale, float threshold, float brightness) {
	vec3 cell = floor(dir * scale);
	vec3 local = fract(dir * scale) - 0.5;
	float h = hash31(cell);
	if (h < threshold) {
		return vec3(0.0);
	}
	vec3 jitter = vec3(
		hash31(cell + 11.3),
		hash31(cell + 27.9),
		hash31(cell + 43.1)
	) - 0.5;
	float d = length(local - jitter * 0.55);
	float core = smoothstep(0.24, 0.0, d);
	float twinkle = 0.85 + 0.15 * sin(TIME * (1.2 + fract(h * 17.3) * 2.6) + h * 62.8);
	float temp = fract(h * 91.7);
	vec3 col = mix(vec3(0.66, 0.77, 1.0), vec3(0.85, 0.93, 1.0), smoothstep(0.0, 0.5, temp));
	col = mix(col, vec3(1.0, 0.87, 0.67), smoothstep(0.55, 1.0, temp));
	return col * pow(core, 2.6) * brightness * twinkle;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sdir = normalize(sun_dir);

	// Deep dark void base with subtle galactic band lift
	vec3 col = mix(vec3(0.002, 0.003, 0.010), vec3(0.006, 0.006, 0.018), 0.5 + 0.5 * dir.y);
	float band = exp(-pow(dot(dir, normalize(vec3(0.22, 0.82, 0.52))), 2.0) * 8.0);
	col += vec3(0.007, 0.009, 0.022) * band;

	// Two-tone nebulae: subtle deep violet/magenta upper-left, deep teal/cyan lower-right
	vec3 warp = vec3(fbm(dir * 2.4 + 3.1), fbm(dir * 2.4 + 9.4), fbm(dir * 2.4 + 15.7));
	float n1 = fbm(dir * 2.2 + warp * 0.9);
	float n2 = fbm(dir * 3.1 - warp * 0.8 + vec3(5.2, 2.8, 7.6));

	float mask_violet = smoothstep(0.50, 0.86, n1) * smoothstep(-0.25, 0.60, -dir.x * 0.65 + dir.y * 0.75);
	float mask_teal = smoothstep(0.52, 0.88, n2) * smoothstep(-0.25, 0.68, dir.x * 0.6 - dir.y * 0.55);

	// Keep central opening aim zone dark for crisp HUD/reticle & HDR laser contrast
	float center_calm = 1.0 - 0.55 * smoothstep(0.92, 0.996, max(0.0, -dir.z));
	col += mix(vec3(0.11, 0.03, 0.18), vec3(0.28, 0.07, 0.24), smoothstep(0.56, 0.86, n1)) * mask_violet * 0.24 * center_calm;
	col += mix(vec3(0.02, 0.10, 0.15), vec3(0.06, 0.22, 0.28), smoothstep(0.58, 0.88, n2)) * mask_teal * 0.20 * center_calm;

	// Multi-layer HDR starfield
	col += star_layer(dir, 95.0, 0.980, 2.4);
	col += star_layer(dir, 175.0, 0.968, 1.35);
	col += star_layer(dir, 310.0, 0.958, 0.60);

	// Blazing HDR sun: hot white-gold disc + warm corona + subtle cross glare
	float sd = max(0.0, dot(dir, sdir));
	float angle = acos(clamp(sd, -1.0, 1.0));
	float disc = smoothstep(0.020, 0.010, angle);
	float inner_corona = exp(-angle * 20.0) * 1.85;
	float outer_corona = exp(-angle * 5.2) * 0.24;
	vec3 sun_col = vec3(1.0, 0.97, 0.86) * disc * 7.5
		+ vec3(1.0, 0.72, 0.36) * inner_corona
		+ vec3(0.92, 0.44, 0.18) * outer_corona;

	// Subtle horizontal anamorphic streak near sun
	vec3 sun_right = normalize(cross(vec3(0.0, 1.0, 0.0), sdir));
	vec3 sun_up = cross(sdir, sun_right);
	float sx = dot(dir - sdir * sd, sun_right);
	float sy = dot(dir - sdir * sd, sun_up);
	float flare = exp(-abs(sy) * 120.0) * exp(-abs(sx) * 8.0) * smoothstep(0.78, 0.98, sd);
	sun_col += vec3(1.0, 0.85, 0.60) * flare * 0.65;

	COLOR = col + sun_col;
}
"""

const GAS_GIANT_SHADER_CODE := """
shader_type spatial;
render_mode unshaded;

uniform vec3 sun_dir = vec3(0.433, 0.156, -0.888);

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.1 + vec3(5.3, 1.9, 8.7);
		a *= 0.5;
	}
	return v;
}

varying vec3 v_local_pos;
varying vec3 v_world_norm;

void vertex() {
	v_local_pos = normalize(VERTEX);
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = normalize(v_local_pos);
	vec3 sdir = normalize(sun_dir);
	float spin = TIME * 0.008;
	vec3 sp = vec3(p.x * cos(spin) - p.z * sin(spin), p.y, p.x * sin(spin) + p.z * cos(spin));

	// Two-scale domain-warped latitude bands
	float w1 = fbm(sp * vec3(2.5, 6.0, 2.5));
	float w2 = fbm(sp * vec3(6.5, 14.0, 6.5) + w1 * 1.4);
	float lat = sp.y + (w1 - 0.5) * 0.16 + (w2 - 0.5) * 0.05;

	float b1 = 0.5 + 0.5 * sin(lat * 20.0 + w1 * 2.2);
	float b2 = 0.5 + 0.5 * sin(lat * 42.0 - w2 * 3.0);

	vec3 c_deep = vec3(0.31, 0.27, 0.43);   // #50456E
	vec3 c_mauve = vec3(0.53, 0.39, 0.45);  // #876473
	vec3 c_ochre = vec3(0.72, 0.49, 0.41);  // #B77C68
	vec3 c_cream = vec3(0.87, 0.76, 0.64);  // #DFC2A2

	vec3 albedo = mix(c_deep, c_mauve, smoothstep(0.15, 0.65, b1));
	albedo = mix(albedo, c_ochre, smoothstep(0.45, 0.85, b2));
	albedo = mix(albedo, c_cream, smoothstep(0.72, 0.96, b1 * 0.6 + b2 * 0.4));

	// Signature storm oval in southern hemisphere
	vec2 storm_uv = vec2(atan(sp.x, sp.z) - 0.55, sp.y + 0.22);
	float storm_d = length(vec2(storm_uv.x * 2.4, storm_uv.y * 5.2));
	float storm = smoothstep(0.42, 0.08, storm_d);
	float swirl = 0.5 + 0.5 * sin(storm_d * 18.0 + w2 * 4.0);
	albedo = mix(albedo, mix(vec3(0.82, 0.42, 0.30), vec3(0.95, 0.76, 0.58), swirl), storm * 0.85);

	// Day/night terminator + subtle readable night hemisphere
	float ndl = dot(normalize(v_world_norm), sdir);
	float lit = smoothstep(-0.18, 0.38, ndl);
	vec3 night = vec3(0.035, 0.047, 0.102) + albedo * 0.07; // #090C1A lift
	vec3 color = mix(night, albedo * vec3(1.06, 1.0, 0.92), lit);

	// Sunlit atmospheric Fresnel rim glow
	float fresnel = pow(1.0 - max(0.0, dot(NORMAL, VIEW)), 3.4);
	float sun_rim = smoothstep(-0.25, 0.55, ndl);
	color += mix(vec3(0.45, 0.68, 0.95), vec3(1.0, 0.95, 0.84), sun_rim) * fresnel * (0.22 + 0.95 * sun_rim);

	ALBEDO = color;
}
"""

const RINGS_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec3 sun_dir = vec3(0.433, 0.156, -0.888);
uniform vec3 planet_center = vec3(0.0);
uniform float planet_radius = 126.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Ring UV spans outer radius = 1.92 planet radii -> inner 1.20/1.92 = 0.625, outer 1.85/1.92 = 0.963
	if (r < 0.62 || r > 0.97) {
		discard;
	}
	float t = (r - 0.62) / (0.97 - 0.62);

	// Cassini division gap around 1.44..1.51 planet radii -> t in 0.36..0.46
	float cassini = 1.0 - smoothstep(0.35, 0.38, t) * (1.0 - smoothstep(0.44, 0.47, t)) * 0.92;
	float edge_fade = smoothstep(0.0, 0.08, t) * smoothstep(1.0, 0.90, t);

	// Fine concentric icy ringlet bands
	float bands = 0.5 + 0.5 * sin(t * 74.0) * 0.55 + 0.45 * sin(t * 190.0 + 1.3);
	vec3 c_inner = vec3(0.48, 0.45, 0.56); // #7B738F
	vec3 c_mid = vec3(0.61, 0.56, 0.68);   // #9C8FAD
	vec3 c_icy = vec3(0.85, 0.79, 0.69);   // #D9C9B0
	vec3 col = mix(c_inner, c_mid, smoothstep(0.15, 0.65, t));
	col = mix(col, c_icy, smoothstep(0.45, 0.92, bands));

	// Analytic planet shadow cast onto the back side of the rings
	vec3 rel = v_world_pos - planet_center;
	vec3 sdir = normalize(sun_dir);
	float proj = dot(rel, sdir);
	float shadow = 1.0;
	if (proj < 0.0) {
		float perp_dist = length(rel - sdir * proj);
		shadow = mix(0.14, 1.0, smoothstep(planet_radius * 0.96, planet_radius * 1.04, perp_dist));
	}

	ALBEDO = col * shadow * 1.08;
	ALPHA = edge_fade * cassini * (0.48 + 0.34 * bands);
}
"""

var _celestial_anchor: Node3D
var _rings_mat: ShaderMaterial
var _planet_node: MeshInstance3D
var _moon_node: MeshInstance3D
var _moon_angle := 0.85
var _asteroids: Array[Dictionary] = []


func build(env: Environment, _arena_half: float) -> void:
	_configure_environment(env)
	_build_lights()
	_build_celestials()


func _configure_environment(env: Environment) -> void:
	var sky_shader := Shader.new()
	sky_shader.code = SKY_SHADER_CODE
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = sky_shader
	sky_mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())

	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	env.tonemap_white = 6.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.22, 0.34)
	env.ambient_light_energy = 0.14
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = 0.55
	env.glow_strength = 0.90
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.05
	env.glow_hdr_scale = 1.8


func _build_lights() -> void:
	# Primary sun directional light aligned with sky shader sun
	var key := DirectionalLight3D.new()
	key.name = "SunKeyLight"
	key.light_color = Color(1.0, 0.953, 0.839) # #FFF3D6
	key.light_energy = 1.60
	add_child(key)
	key.look_at_from_position(SUN_DIR.normalized() * 100.0, Vector3.ZERO, Vector3.UP)

	# Cool nebula rim light from opposite side
	var rim := DirectionalLight3D.new()
	rim.name = "NebulaRimLight"
	rim.light_color = Color(0.55, 0.68, 1.0)
	rim.light_energy = 0.26
	add_child(rim)
	rim.look_at_from_position(Vector3(-0.6, 0.35, 0.75).normalized() * 100.0, Vector3.ZERO, Vector3.UP)

	# Subtle violet bounce fill from below so undersides stay legible
	var fill := DirectionalLight3D.new()
	fill.name = "DeepSpaceFill"
	fill.light_color = Color(0.42, 0.24, 0.56)
	fill.light_energy = 0.10
	add_child(fill)
	fill.look_at_from_position(Vector3(0.1, -0.8, 0.4).normalized() * 100.0, Vector3.ZERO, Vector3.UP)


func _build_celestials() -> void:
	_celestial_anchor = Node3D.new()
	_celestial_anchor.name = "CelestialAnchor"
	add_child(_celestial_anchor)

	var planet_offset := PLANET_DIR.normalized() * PLANET_DIST

	# Gas giant globe
	var planet_mesh := SphereMesh.new()
	planet_mesh.radius = PLANET_RADIUS
	planet_mesh.height = PLANET_RADIUS * 2.0
	planet_mesh.radial_segments = 64
	planet_mesh.rings = 36

	var planet_shader := Shader.new()
	planet_shader.code = GAS_GIANT_SHADER_CODE
	var planet_mat := ShaderMaterial.new()
	planet_mat.shader = planet_shader
	planet_mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())

	_planet_node = MeshInstance3D.new()
	_planet_node.name = "GasGiant"
	_planet_node.mesh = planet_mesh
	_planet_node.material_override = planet_mat
	_planet_node.position = planet_offset
	_planet_node.rotation_degrees = Vector3(13.0, 0.0, 19.0)
	_planet_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_celestial_anchor.add_child(_planet_node)

	# Planetary rings (tilted 13 deg open toward viewer, rising 19 deg right)
	var rings_mesh := PlaneMesh.new()
	var ring_diam := PLANET_RADIUS * 1.92 * 2.0
	rings_mesh.size = Vector2(ring_diam, ring_diam)

	var rings_shader := Shader.new()
	rings_shader.code = RINGS_SHADER_CODE
	_rings_mat = ShaderMaterial.new()
	_rings_mat.shader = rings_shader
	_rings_mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	_rings_mat.set_shader_parameter("planet_center", planet_offset)
	_rings_mat.set_shader_parameter("planet_radius", PLANET_RADIUS)

	var rings_node := MeshInstance3D.new()
	rings_node.name = "GasGiantRings"
	rings_node.mesh = rings_mesh
	rings_node.material_override = _rings_mat
	rings_node.position = planet_offset
	rings_node.rotation_degrees = Vector3(13.0, 0.0, 19.0)
	rings_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_celestial_anchor.add_child(rings_node)

	# Orbiting rocky moon
	var moon_mesh := SphereMesh.new()
	var moon_r := PLANET_RADIUS * 0.075
	moon_mesh.radius = moon_r
	moon_mesh.height = moon_r * 2.0
	moon_mesh.radial_segments = 24
	moon_mesh.rings = 16
	var moon_mat := StandardMaterial3D.new()
	moon_mat.albedo_color = Color(0.56, 0.58, 0.66)
	moon_mat.roughness = 0.92
	moon_mat.metallic = 0.05

	_moon_node = MeshInstance3D.new()
	_moon_node.name = "GasGiantMoon"
	_moon_node.mesh = moon_mesh
	_moon_node.material_override = moon_mat
	_moon_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_celestial_anchor.add_child(_moon_node)
	_update_moon_position()


func _build_asteroids(arena_half: float) -> void:
	var root := Node3D.new()
	root.name = "AsteroidBelt"
	add_child(root)

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.16, 0.18, 0.25) # #242838
	rock_mat.roughness = 0.9
	rock_mat.metallic = 0.12

	var rng := RandomNumberGenerator.new()
	rng.seed = 42099
	var count := 30
	for i in count:
		var angle := (float(i) / float(count)) * TAU + rng.randf_range(-0.11, 0.11)
		var ring_r := arena_half + rng.randf_range(5.0, 20.0)
		var pos := Vector3(
			cos(angle) * ring_r,
			rng.randf_range(-10.0, 9.0),
			sin(angle) * ring_r
		)
		var radius := rng.randf_range(1.0, 3.8)
		var mesh := _make_faceted_rock_mesh(radius, rng)
		var inst := MeshInstance3D.new()
		inst.mesh = mesh
		inst.material_override = rock_mat
		inst.position = pos
		inst.rotation = Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
		root.add_child(inst)
		_asteroids.append({
			"node": inst,
			"spin": Vector3(
				rng.randf_range(-0.22, 0.22),
				rng.randf_range(-0.28, 0.28),
				rng.randf_range(-0.18, 0.18)
			),
		})


func _make_faceted_rock_mesh(radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var base := SphereMesh.new()
	base.radius = radius
	base.height = radius * 2.0
	base.radial_segments = 8
	base.rings = 5
	var mdt := MeshDataTool.new()
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base.get_mesh_arrays())
	mdt.create_from_surface(arr_mesh, 0)

	# Displace vertices deterministically by direction so shared seam vertices stay welded
	var seed_vec := Vector3(rng.randf_range(1.0, 10.0), rng.randf_range(1.0, 10.0), rng.randf_range(1.0, 10.0))
	var squash := Vector3(rng.randf_range(0.75, 1.25), rng.randf_range(0.65, 1.15), rng.randf_range(0.75, 1.25))
	for v_idx in mdt.get_vertex_count():
		var v := mdt.get_vertex(v_idx)
		var n := v.normalized()
		var bump := 0.78 + 0.42 * (
			0.5 + 0.5 * sin(n.x * seed_vec.x + n.y * 3.1) * cos(n.z * seed_vec.z - n.y * seed_vec.y)
		)
		mdt.set_vertex(v_idx, v * bump * squash)

	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)
	# Recompute crisp flat-ish normals via SurfaceTool
	var st := SurfaceTool.new()
	st.create_from(arr_mesh, 0)
	st.generate_normals()
	return st.commit()


func update_backdrop(camera_pos: Vector3, _camera_yaw: float, delta: float) -> void:
	if _celestial_anchor != null:
		_celestial_anchor.position = camera_pos
		if _rings_mat != null and _planet_node != null:
			_rings_mat.set_shader_parameter("planet_center", _planet_node.global_position)
	_moon_angle = wrapf(_moon_angle + MOON_ORBIT_SPEED * delta, 0.0, TAU)
	_update_moon_position()
	for a in _asteroids:
		var node: Node3D = a["node"]
		var spin: Vector3 = a["spin"]
		node.rotation += spin * delta


func _update_moon_position() -> void:
	if _moon_node == null or _planet_node == null:
		return
	var local_orbit := Vector3(
		cos(_moon_angle) * MOON_ORBIT_RADIUS,
		sin(_moon_angle) * MOON_ORBIT_RADIUS * 0.28,
		sin(_moon_angle) * MOON_ORBIT_RADIUS * 0.92
	)
	_moon_node.position = _planet_node.position + local_orbit
