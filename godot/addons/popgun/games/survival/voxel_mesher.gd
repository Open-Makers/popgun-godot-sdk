class_name PopgunVoxelMesher
extends RefCounted

## Pure GDScript voxel chunk mesher and 3D DDA raycaster for `rules-survival`.
##
## Chunk layout matches `rules_survival::chunks::local_index`:
##   `index = (ly * 16 + lz) * 16 + lx`, `CHUNK_SIZE = 16`, `CHUNK_HEIGHT = 128`.

const CHUNK_SIZE := 16
const CHUNK_HEIGHT := 128
const SEA_LEVEL := 63
const CHUNK_VOLUME := 16 * 16 * 128
const BOULDER_EMBED_Y := 0.16


const BLOCK_AIR := 0
const BLOCK_DIRT := 1
const BLOCK_STONE := 2
const BLOCK_WOOD := 3
const BLOCK_ORE := 4
const BLOCK_WALL := 5
const BLOCK_WORKBENCH := 6
const BLOCK_GRASS := 7
const BLOCK_WATER := 8
const BLOCK_LEAVES := 9
const BLOCK_PLANKS := 10
const BLOCK_TORCH := 11
const BLOCK_SAND := 12
const BLOCK_CORAL := 13
const BLOCK_COCONUT := 14
const BLOCK_THATCH := 15
const BLOCK_SAIL := 16
const BLOCK_CHEST := 17
const BLOCK_CANNON := 18
const BLOCK_BEDROCK := 19


static func is_opaque(block_id: int) -> bool:
	return (
		block_id != BLOCK_AIR
		and block_id != BLOCK_WATER
		and block_id != BLOCK_TORCH
		and block_id != BLOCK_COCONUT
		and block_id != BLOCK_CHEST
		and block_id != BLOCK_CANNON
	)


static func is_solid(block_id: int) -> bool:
	return block_id != BLOCK_AIR and block_id != BLOCK_WATER and block_id != BLOCK_TORCH


static func is_targetable(block_id: int) -> bool:
	return block_id != BLOCK_AIR and block_id != BLOCK_WATER


static func _idx(lx: int, ly: int, lz: int) -> int:
	return (ly * CHUNK_SIZE + lz) * CHUNK_SIZE + lx


static func _neighbor_block(
	blocks: PackedByteArray,
	nx_neg: PackedByteArray,
	nx_pos: PackedByteArray,
	nz_neg: PackedByteArray,
	nz_pos: PackedByteArray,
	lx: int,
	ly: int,
	lz: int,
) -> int:
	if ly < 0:
		return BLOCK_BEDROCK
	if ly >= CHUNK_HEIGHT:
		return BLOCK_AIR
	if lx < 0:
		return nx_neg[_idx(CHUNK_SIZE - 1, ly, lz)] if nx_neg.size() == CHUNK_VOLUME else BLOCK_AIR
	if lx >= CHUNK_SIZE:
		return nx_pos[_idx(0, ly, lz)] if nx_pos.size() == CHUNK_VOLUME else BLOCK_AIR
	if lz < 0:
		return nz_neg[_idx(lx, ly, CHUNK_SIZE - 1)] if nz_neg.size() == CHUNK_VOLUME else BLOCK_AIR
	if lz >= CHUNK_SIZE:
		return nz_pos[_idx(lx, ly, 0)] if nz_pos.size() == CHUNK_VOLUME else BLOCK_AIR
	return blocks[_idx(lx, ly, lz)]


const MAT_KEYS_ORDER := [
	"island_terrain",
	"palm_bark",
	"beach_sand",
	"soil",
	"grass_top",
	"reef",
	"coral",
	"palm",
	"coconut",
	"gold",
	"fort",
	"bench",
	"leaves",
	"deck",
	"thatch",
	"sail",
	"chest_wood",
	"iron",
	"torch_wood",
	"torch_flame",
]

const EXT_MIN := -2
const EXT_MAX := 17
const EXT_SPAN := 20 # -2..=17


static func is_terrain_block(block_id: int) -> bool:
	return (
		block_id == BLOCK_SAND
		or block_id == BLOCK_DIRT
		or block_id == BLOCK_GRASS
		or block_id == BLOCK_STONE
		or block_id == BLOCK_ORE
		or block_id == BLOCK_CORAL
		or block_id == BLOCK_BEDROCK
	)


static func _ext_idx(ix: int, iz: int) -> int:
	return (iz - EXT_MIN) * EXT_SPAN + (ix - EXT_MIN)


static func _ext_block(
	blocks: PackedByteArray,
	nx_neg: PackedByteArray,
	nx_pos: PackedByteArray,
	nz_neg: PackedByteArray,
	nz_pos: PackedByteArray,
	diag_chunks: Array,
	lx: int,
	ly: int,
	lz: int,
) -> int:
	if ly < 0:
		return BLOCK_BEDROCK
	if ly >= CHUNK_HEIGHT:
		return BLOCK_AIR
	if lx >= 0 and lx < CHUNK_SIZE and lz >= 0 and lz < CHUNK_SIZE:
		return blocks[_idx(lx, ly, lz)]

	if lx < 0 and lz >= 0 and lz < CHUNK_SIZE:
		if nx_neg.size() == CHUNK_VOLUME:
			return nx_neg[_idx(lx + CHUNK_SIZE, ly, lz)]
		return blocks[_idx(0, ly, lz)]
	if lx >= CHUNK_SIZE and lz >= 0 and lz < CHUNK_SIZE:
		if nx_pos.size() == CHUNK_VOLUME:
			return nx_pos[_idx(lx - CHUNK_SIZE, ly, lz)]
		return blocks[_idx(CHUNK_SIZE - 1, ly, lz)]
	if lz < 0 and lx >= 0 and lx < CHUNK_SIZE:
		if nz_neg.size() == CHUNK_VOLUME:
			return nz_neg[_idx(lx, ly, lz + CHUNK_SIZE)]
		return blocks[_idx(lx, ly, 0)]
	if lz >= CHUNK_SIZE and lx >= 0 and lx < CHUNK_SIZE:
		if nz_pos.size() == CHUNK_VOLUME:
			return nz_pos[_idx(lx, ly, lz - CHUNK_SIZE)]
		return blocks[_idx(lx, ly, CHUNK_SIZE - 1)]

	# Diagonal corners: [nn (-x,-z), pn (+x,-z), np (-x,+z), pp (+x,+z)]
	if diag_chunks.size() >= 4:
		if lx < 0 and lz < 0:
			var c_nn: PackedByteArray = diag_chunks[0]
			if c_nn.size() == CHUNK_VOLUME:
				return c_nn[_idx(lx + CHUNK_SIZE, ly, lz + CHUNK_SIZE)]
		elif lx >= CHUNK_SIZE and lz < 0:
			var c_pn: PackedByteArray = diag_chunks[1]
			if c_pn.size() == CHUNK_VOLUME:
				return c_pn[_idx(lx - CHUNK_SIZE, ly, lz + CHUNK_SIZE)]
		elif lx < 0 and lz >= CHUNK_SIZE:
			var c_np: PackedByteArray = diag_chunks[2]
			if c_np.size() == CHUNK_VOLUME:
				return c_np[_idx(lx + CHUNK_SIZE, ly, lz - CHUNK_SIZE)]
		elif lx >= CHUNK_SIZE and lz >= CHUNK_SIZE:
			var c_pp: PackedByteArray = diag_chunks[3]
			if c_pp.size() == CHUNK_VOLUME:
				return c_pp[_idx(lx - CHUNK_SIZE, ly, lz - CHUNK_SIZE)]

	# Smooth clamped fallback when diagonal neighbor has not streamed in yet.
	if lx < 0 and nx_neg.size() == CHUNK_VOLUME:
		return nx_neg[_idx(lx + CHUNK_SIZE, ly, clampi(lz, 0, CHUNK_SIZE - 1))]
	if lx >= CHUNK_SIZE and nx_pos.size() == CHUNK_VOLUME:
		return nx_pos[_idx(lx - CHUNK_SIZE, ly, clampi(lz, 0, CHUNK_SIZE - 1))]
	if lz < 0 and nz_neg.size() == CHUNK_VOLUME:
		return nz_neg[_idx(clampi(lx, 0, CHUNK_SIZE - 1), ly, lz + CHUNK_SIZE)]
	if lz >= CHUNK_SIZE and nz_pos.size() == CHUNK_VOLUME:
		return nz_pos[_idx(clampi(lx, 0, CHUNK_SIZE - 1), ly, lz - CHUNK_SIZE)]
	return blocks[_idx(clampi(lx, 0, CHUNK_SIZE - 1), ly, clampi(lz, 0, CHUNK_SIZE - 1))]


static func _hash2(wx: int, wz: int) -> int:
	var h := (wx * 374761393) ^ (wz * 668265263) ^ 0x5BF03635
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7FFFFFFF


static func _hash_unit(wx: int, wz: int, salt: int = 0) -> float:
	return float(_hash2(wx + salt * 131, wz - salt * 97) & 0xFFFF) / 65535.0


static func _biome_color(block_id: int, y: int, wx: int, wz: int) -> Color:
	var v := _hash_unit(wx, wz, 3) * 0.08 - 0.04
	match block_id:
		BLOCK_SAND:
			if y <= SEA_LEVEL:
				return Color(0.66 + v, 0.58 + v, 0.42 + v * 0.7)
			if y <= SEA_LEVEL + 2:
				return Color(0.91 + v * 0.6, 0.84 + v * 0.6, 0.65 + v * 0.5)
			return Color(0.84 + v, 0.76 + v, 0.57 + v)
		BLOCK_GRASS:
			if y <= SEA_LEVEL + 5:
				return Color(0.30 + v * 0.7, 0.56 + v, 0.21 + v * 0.5)
			return Color(0.18 + v * 0.5, 0.43 + v * 0.9, 0.15 + v * 0.4)
		BLOCK_DIRT:
			return Color(0.39 + v, 0.28 + v * 0.8, 0.18 + v * 0.5)
		BLOCK_STONE:
			var peak_lift := clampf(float(y - (SEA_LEVEL + 9)) / 22.0, 0.0, 1.0) * 0.10
			return Color(0.36 + peak_lift + v, 0.35 + peak_lift + v, 0.32 + peak_lift + v)
		BLOCK_ORE:
			return Color(0.60 + v, 0.44 + v * 0.8, 0.22 + v * 0.5)
		BLOCK_BEDROCK:
			return Color(0.11 + v * 0.4, 0.11 + v * 0.4, 0.13 + v * 0.4)
		BLOCK_CORAL:
			var pick := _hash2(wx, wz) % 3
			if pick == 0:
				return Color(0.85, 0.40, 0.46)
			if pick == 1:
				return Color(0.86, 0.58, 0.26)
			return Color(0.60, 0.38, 0.68)
		_:
			return Color(0.45, 0.43, 0.39)


static func _subsurface_color(block_id: int, y: int, top_y: int, wx: int, wz: int) -> Color:
	var col := _biome_color(block_id, y, wx, wz)
	var depth := maxi(top_y - y, 0)
	var shade := (
		clampf(1.0 - float(depth) * 0.02, 0.65, 1.0)
		if block_id == BLOCK_ORE
		else clampf(1.0 - float(depth) * 0.035, 0.42, 1.0)
	)
	return Color(col.r * shade, col.g * shade, col.b * shade)


static func _bucket(buckets: Dictionary, mat_key: String) -> SurfaceTool:
	var st: SurfaceTool = buckets.get(mat_key)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		buckets[mat_key] = st
	return st


## Emits a single triangle guaranteed to wind front-facing toward `outward_hint` in Godot 4.
static func _emit_tri_facing(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward_hint: Vector3,
	uv_a: Vector2 = Vector2.ZERO,
	uv_b: Vector2 = Vector2(1.0, 0.0),
	uv_c: Vector2 = Vector2(0.5, 1.0),
) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(outward_hint) < 0.0:
		var tmp := b
		b = c
		c = tmp
		var tuv := uv_b
		uv_b = uv_c
		uv_c = tuv
		n = -n
	n = n.normalized()
	st.set_normal(n)
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(uv_b)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(uv_c)
	st.add_vertex(c)


static func _emit_tri_colored(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ca: Color,
	cb: Color,
	cc: Color,
	na: Vector3,
	nb: Vector3,
	nc: Vector3,
) -> void:
	var face_n := (c - a).cross(b - a)
	if face_n.length_squared() < 1e-10:
		return
	if face_n.y < 0.0:
		var tv := b
		b = c
		c = tv
		var tc := cb
		cb = cc
		cc = tc
		var tn := nb
		nb = nc
		nc = tn
		face_n = -face_n
	face_n = face_n.normalized()
	# Blend steep slopes naturally toward volcanic cliff rock so cliffs never look like stretched grass.
	var cliff_blend := clampf((0.76 - face_n.y) / 0.34, 0.0, 0.88)
	var cliff_col := Color(0.34, 0.32, 0.29)
	var fa := ca.lerp(cliff_col, cliff_blend)
	var fb := cb.lerp(cliff_col, cliff_blend)
	var fc := cc.lerp(cliff_col, cliff_blend)

	st.set_color(fa)
	st.set_normal(na.lerp(face_n, 0.45).normalized())
	st.set_uv(Vector2(a.x * 0.25, a.z * 0.25))
	st.add_vertex(a)
	st.set_color(fb)
	st.set_normal(nb.lerp(face_n, 0.45).normalized())
	st.set_uv(Vector2(b.x * 0.25, b.z * 0.25))
	st.add_vertex(b)
	st.set_color(fc)
	st.set_normal(nc.lerp(face_n, 0.45).normalized())
	st.set_uv(Vector2(c.x * 0.25, c.z * 0.25))
	st.add_vertex(c)


static func _emit_quad_facing(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	outward_hint: Vector3,
) -> void:
	_emit_tri_facing(st, v0, v1, v2, outward_hint, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0))
	_emit_tri_facing(st, v0, v2, v3, outward_hint, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))


## Emits a vertex-colored quad facing `outward_hint` (including downward `-Y` cave ceilings)
## onto the `island_terrain` SurfaceTool without flipping downward normals.
static func _emit_quad_colored(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	outward_hint: Vector3,
	col: Color,
) -> void:
	var n := outward_hint.normalized()
	var uv0: Vector2
	var uv1: Vector2
	var uv2: Vector2
	var uv3: Vector2
	if absf(n.y) > 0.5:
		uv0 = Vector2(v0.x * 0.25, v0.z * 0.25)
		uv1 = Vector2(v1.x * 0.25, v1.z * 0.25)
		uv2 = Vector2(v2.x * 0.25, v2.z * 0.25)
		uv3 = Vector2(v3.x * 0.25, v3.z * 0.25)
	elif absf(n.x) > 0.5:
		uv0 = Vector2(v0.z * 0.25, v0.y * 0.25)
		uv1 = Vector2(v1.z * 0.25, v1.y * 0.25)
		uv2 = Vector2(v2.z * 0.25, v2.y * 0.25)
		uv3 = Vector2(v3.z * 0.25, v3.y * 0.25)
	else:
		uv0 = Vector2(v0.x * 0.25, v0.y * 0.25)
		uv1 = Vector2(v1.x * 0.25, v1.y * 0.25)
		uv2 = Vector2(v2.x * 0.25, v2.y * 0.25)
		uv3 = Vector2(v3.x * 0.25, v3.y * 0.25)
	for tri in [[v0, v1, v2, uv0, uv1, uv2], [v0, v2, v3, uv0, uv2, uv3]]:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var ua: Vector2 = tri[3]
		var ub: Vector2 = tri[4]
		var uc: Vector2 = tri[5]
		var fn := (c - a).cross(b - a)
		if fn.length_squared() < 1e-10:
			continue
		if fn.dot(outward_hint) < 0.0:
			var tv := b
			b = c
			c = tv
			var tu := ub
			ub = uc
			uc = tu
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(ua)
		st.add_vertex(a)
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(ub)
		st.add_vertex(b)
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uc)
		st.add_vertex(c)


static func _emit_box(
	st: SurfaceTool,
	x0: float,
	y0: float,
	z0: float,
	x1: float,
	y1: float,
	z1: float,
) -> void:
	_emit_quad_facing(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP)
	_emit_quad_facing(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN)
	_emit_quad_facing(st, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3.RIGHT)
	_emit_quad_facing(st, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT)
	_emit_quad_facing(st, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.BACK)
	_emit_quad_facing(st, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3.FORWARD)


## Tapered cylinder/frustum between arbitrary 3D endpoints `p0` and `p1` (for palm trunks, logs, barrels, spars).
static func _emit_tube(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	sides: int = 8,
	cap_ends: bool = true,
	v_start: float = 0.0,
	v_end: float = 1.0,
) -> void:
	var axis := p1 - p0
	var seg_len := axis.length()
	if seg_len < 1e-4:
		return
	var up := axis / seg_len
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var tangent := up.cross(ref).normalized()
	var bitangent := up.cross(tangent).normalized()

	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	var dirs: Array[Vector3] = []
	for s in range(sides):
		var a := float(s) / float(sides) * TAU
		var d := tangent * cos(a) + bitangent * sin(a)
		dirs.append(d)
		ring0.append(p0 + d * r0)
		ring1.append(p1 + d * r1)

	for s in range(sides):
		var sn := (s + 1) % sides
		var u0 := float(s) / float(sides)
		var u1 := float(s + 1) / float(sides)
		var out_n := (dirs[s] + dirs[sn]).normalized()
		_emit_tri_facing(st, ring0[s], ring0[sn], ring1[sn], out_n, Vector2(u0, v_start), Vector2(u1, v_start), Vector2(u1, v_end))
		_emit_tri_facing(st, ring0[s], ring1[sn], ring1[s], out_n, Vector2(u0, v_start), Vector2(u1, v_end), Vector2(u0, v_end))
		if cap_ends:
			if r0 > 0.01:
				_emit_tri_facing(st, p0, ring0[sn], ring0[s], -up)
			if r1 > 0.01:
				_emit_tri_facing(st, p1, ring1[s], ring1[sn], up)


## Organic faceted 3D boulder / ore outcrop / coconut ellipsoid (zero cubes).
static func _emit_ellipsoid(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	jitter: float,
	seed_x: int,
	seed_z: int,
	rings: int = 4,
	sectors: int = 7,
) -> void:
	var pts: Array[Vector3] = []
	for r in range(rings + 1):
		var v := float(r) / float(rings)
		var phi := v * PI
		var sin_p := sin(phi)
		var cos_p := cos(phi)
		for s in range(sectors):
			var u := float(s) / float(sectors)
			var theta := u * TAU
			var dir := Vector3(sin_p * cos(theta), cos_p, sin_p * sin(theta))
			var n_scale := 1.0
			if jitter > 0.001 and r > 0 and r < rings:
				n_scale = 1.0 + (_hash_unit(seed_x + r * 17, seed_z + s * 31, r + s) * 2.0 - 1.0) * jitter
			pts.append(center + Vector3(dir.x * radii.x, dir.y * radii.y, dir.z * radii.z) * n_scale)

	for r in range(rings):
		for s in range(sectors):
			var sn := (s + 1) % sectors
			var i00 := r * sectors + s
			var i10 := r * sectors + sn
			var i01 := (r + 1) * sectors + s
			var i11 := (r + 1) * sectors + sn
			var p00 := pts[i00]
			var p10 := pts[i10]
			var p01 := pts[i01]
			var p11 := pts[i11]
			var out_dir := ((p00 + p10 + p01 + p11) * 0.25 - center)
			if out_dir.length_squared() < 1e-6:
				out_dir = Vector3.UP
			if r > 0:
				_emit_tri_facing(st, p00, p10, p11, out_dir)
			if r < rings - 1:
				_emit_tri_facing(st, p00, p11, p01, out_dir)


## Emits a curved, ringed Caribbean coconut palm with arched drooping pinnate fronds and round coconuts.
static func _emit_palm_tree(
	buckets: Dictionary,
	fx: float,
	base_surface_y: float,
	top_y: int,
	fz: float,
	wx: int,
	wz: int,
	coconut_count: int,
) -> void:
	var st_bark := _bucket(buckets, "palm_bark")
	var st_leaf := _bucket(buckets, "leaves")

	var crown_y := float(top_y) + 0.85
	var total_h := maxf(crown_y - (base_surface_y - 0.22), 2.8)
	var lean_angle := _hash_unit(wx, wz, 11) * TAU
	# Gently bias coastal lean outward from island center so palms lean over the beach & lagoon.
	var radial := Vector2(float(wx), float(wz))
	var lean_dir := Vector2(cos(lean_angle), sin(lean_angle))
	if radial.length() > 8.0:
		lean_dir = (lean_dir * 0.55 + radial.normalized() * 0.45).normalized()
	var lean_mag := 0.45 + _hash_unit(wx, wz, 19) * 0.50

	var segs := 6
	var prev_p := Vector3(fx + 0.5, base_surface_y - 0.24, fz + 0.5)
	var prev_r := 0.30
	# Root flare collar anchored into the sand/soil.
	_emit_tube(
		st_bark,
		prev_p - Vector3(0.0, 0.16, 0.0),
		prev_p + Vector3(0.0, 0.26, 0.0),
		0.37,
		0.29,
		7,
		false,
		0.0,
		0.3,
	)

	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var curve := t * t * lean_mag
		var cur_p := Vector3(
			fx + 0.5 + lean_dir.x * curve,
			(base_surface_y - 0.22) + total_h * t,
			fz + 0.5 + lean_dir.y * curve,
		)
		var cur_r := lerpf(0.28, 0.135, pow(t, 0.78))
		_emit_tube(st_bark, prev_p, cur_p, prev_r, cur_r, 7, i == segs, float(i - 1) * 0.45, float(i) * 0.45)
		prev_p = cur_p
		prev_r = cur_r

	var crown := prev_p
	if coconut_count > 0:
		var st_coco := _bucket(buckets, "coconut")
		var nuts := clampi(coconut_count + 2, 3, 5)
		for c_idx in range(nuts):
			var ca := float(c_idx) / float(nuts) * TAU + lean_angle * 0.5
			var c_pos := crown + Vector3(cos(ca) * 0.23, -0.14 - float(c_idx % 2) * 0.08, sin(ca) * 0.23)
			_emit_ellipsoid(st_coco, c_pos, Vector3(0.14, 0.16, 0.14), 0.05, wx + c_idx, wz - c_idx, 4, 6)

	# 9 arched, drooping pinnate fronds + 3 young upper fronds.
	var frond_count := 9
	for f_idx in range(frond_count):
		var fa := float(f_idx) / float(frond_count) * TAU + _hash_unit(wx, wz, 31 + f_idx) * 0.28
		var fdir := Vector3(cos(fa), 0.0, sin(fa))
		var side := Vector3(-fdir.z, 0.0, fdir.x)
		var frond_len := 2.15 + _hash_unit(wx, wz, 51 + f_idx) * 0.55
		var lift := 0.58 + (0.28 if (f_idx % 3 == 0) else 0.0)
		var droop := 0.95 + _hash_unit(wx, wz, 71 + f_idx) * 0.35

		var f_segs := 4
		var p_prev := crown + Vector3(0.0, 0.06, 0.0)
		for fs in range(1, f_segs + 1):
			var u0 := float(fs - 1) / float(f_segs)
			var u1 := float(fs) / float(f_segs)
			var y1 := crown.y + 0.06 + sin(u1 * PI * 0.62) * lift - u1 * u1 * droop
			var p_cur := Vector3(
				crown.x + fdir.x * frond_len * u1,
				y1,
				crown.z + fdir.z * frond_len * u1,
			)
			var w0 := sin(maxf(u0, 0.12) * PI) * 0.46
			var w1 := sin(minf(u1, 0.94) * PI) * 0.46
			var drop0 := w0 * 0.34
			var drop1 := w1 * 0.42
			# V-shaped arched frond leaflets on left and right of central spine.
			var l0 := p_prev - side * w0 - Vector3(0.0, drop0, 0.0)
			var l1 := p_cur - side * w1 - Vector3(0.0, drop1, 0.0)
			var r0 := p_prev + side * w0 - Vector3(0.0, drop0, 0.0)
			var r1 := p_cur + side * w1 - Vector3(0.0, drop1, 0.0)
			_emit_quad_facing(st_leaf, p_prev, p_cur, l1, l0, Vector3.UP)
			_emit_quad_facing(st_leaf, p_prev, r0, r1, p_cur, Vector3.UP)
			p_prev = p_cur


static func _emit_jungle_bush(buckets: Dictionary, fx: float, fy: float, fz: float, wx: int, wz: int) -> void:
	var st_leaf := _bucket(buckets, "leaves")
	var cx := fx + 0.5
	var cz := fz + 0.5
	for i in range(5):
		var a := float(i) / 5.0 * TAU + _hash_unit(wx, wz, 90 + i) * 0.4
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var base := Vector3(cx, fy + 0.05, cz)
		var mid := Vector3(cx + dir.x * 0.38, fy + 0.62, cz + dir.z * 0.38)
		var tip := Vector3(cx + dir.x * 0.68, fy + 0.42, cz + dir.z * 0.68)
		_emit_tri_facing(st_leaf, base - side * 0.12, mid + side * 0.24, mid - side * 0.24, Vector3.UP)
		_emit_tri_facing(st_leaf, mid - side * 0.24, mid + side * 0.24, tip, Vector3.UP)


static func _emit_coral_polyp(buckets: Dictionary, fx: float, base_y: float, fz: float, wx: int, wz: int) -> void:
	var st_coral := _bucket(buckets, "coral")
	var c := Vector3(fx + 0.5, base_y + 0.16, fz + 0.5)
	_emit_ellipsoid(st_coral, c, Vector3(0.34, 0.24, 0.32), 0.18, wx, wz, 4, 6)
	for b in range(3):
		var a := float(b) / 3.0 * TAU + _hash_unit(wx, wz, 120 + b)
		var tip := c + Vector3(cos(a) * 0.28, 0.28 + _hash_unit(wx, wz, 130 + b) * 0.16, sin(a) * 0.28)
		_emit_tube(st_coral, c, tip, 0.09, 0.05, 5, true)


## Non-palm timber (wreck ribs, placed logs): full-voxel flush timber block so stacked/adjacent logs leave zero gaps.
static func _emit_timber_beam(
	buckets: Dictionary,
	fx: float,
	fy: float,
	fz: float,
	_has_x: bool,
	_has_z: bool,
) -> void:
	var st_wood := _bucket(buckets, "palm")
	_emit_box(st_wood, fx, fy, fz, fx + 1.0, fy + 1.0, fz + 1.0)


## Ship & dock carpentry planks: flush full-cell plank block with recessed trim only on exposed outer faces.
static func _emit_plank_structure(
	buckets: Dictionary,
	fx: float,
	fy: float,
	fz: float,
	open_top: bool,
	open_xn: bool,
	open_xp: bool,
	open_zn: bool,
	open_zp: bool,
) -> void:
	var st_deck := _bucket(buckets, "deck")
	var st_beam := _bucket(buckets, "fort")
	var x0 := fx + (0.02 if open_xn else 0.0)
	var x1 := fx + (0.98 if open_xp else 1.0)
	var z0 := fz + (0.02 if open_zn else 0.0)
	var z1 := fz + (0.98 if open_zp else 1.0)
	if open_top:
		_emit_box(st_deck, fx, fy + 0.78, fz, fx + 1.0, fy + 1.0, fz + 1.0)
		if open_xn or open_xp or open_zn or open_zp:
			_emit_box(st_beam, x0, fy, z0, x1, fy + 0.78, z1)
	elif open_xn or open_xp or open_zn or open_zp:
		_emit_box(st_deck, x0, fy, z0, x1, fy + 1.0, z1)
		_emit_box(st_beam, fx, fy + 0.04, fz, fx + 1.0, fy + 0.32, fz + 1.0)
		_emit_box(st_deck, fx, fy + 0.36, fz, fx + 1.0, fy + 0.65, fz + 1.0)
		_emit_box(st_beam, fx, fy + 0.69, fz, fx + 1.0, fy + 0.97, fz + 1.0)


## Colonial wooden fort palisade: vertical round logs lashed with horizontal cross-rails.
static func _emit_palisade_wall(
	buckets: Dictionary,
	fx: float,
	fy: float,
	fz: float,
	open_top: bool,
	connect_x: bool,
	connect_z: bool,
) -> void:
	var st_fort := _bucket(buckets, "fort")
	var st_rail := _bucket(buckets, "deck")
	var top_h := fy + (1.06 if open_top else 1.0)
	var tip_r := 0.06 if open_top else 0.13
	if connect_z and not connect_x:
		for i in range(4):
			var oz := fz + 0.125 + float(i) * 0.25
			_emit_tube(st_fort, Vector3(fx + 0.5, fy, oz), Vector3(fx + 0.5, top_h, oz), 0.135, tip_r, 7, open_top)
		_emit_box(st_rail, fx + 0.33, fy + 0.22, fz, fx + 0.67, fy + 0.34, fz + 1.0)
		_emit_box(st_rail, fx + 0.33, fy + 0.68, fz, fx + 0.67, fy + 0.80, fz + 1.0)
	else:
		for i in range(4):
			var ox := fx + 0.125 + float(i) * 0.25
			_emit_tube(st_fort, Vector3(ox, fy, fz + 0.5), Vector3(ox, top_h, fz + 0.5), 0.135, tip_r, 7, open_top)
		_emit_box(st_rail, fx, fy + 0.22, fz + 0.33, fx + 1.0, fy + 0.34, fz + 0.67)
		_emit_box(st_rail, fx, fy + 0.68, fz + 0.33, fx + 1.0, fy + 0.80, fz + 0.67)


## Layered tropical palm-thatch roof with rustic overhanging eaves and ridgepole.
static func _emit_thatch_roof(buckets: Dictionary, fx: float, fy: float, fz: float) -> void:
	var st_thatch := _bucket(buckets, "thatch")
	var st_spar := _bucket(buckets, "palm")
	var p00 := Vector3(fx - 0.10, fy + 0.10, fz - 0.10)
	var p10 := Vector3(fx + 1.10, fy + 0.10, fz - 0.10)
	var p11 := Vector3(fx + 1.10, fy + 0.10, fz + 1.10)
	var p01 := Vector3(fx - 0.10, fy + 0.10, fz + 1.10)
	var apex0 := Vector3(fx + 0.18, fy + 0.96, fz + 0.50)
	var apex1 := Vector3(fx + 0.82, fy + 0.96, fz + 0.50)
	_emit_quad_facing(st_thatch, p00, p10, apex1, apex0, Vector3(0.0, 1.0, -0.6))
	_emit_quad_facing(st_thatch, apex0, apex1, p11, p01, Vector3(0.0, 1.0, 0.6))
	_emit_tri_facing(st_thatch, p00, apex0, p01, Vector3(-1.0, 0.6, 0.0))
	_emit_tri_facing(st_thatch, p10, p11, apex1, Vector3(1.0, 0.6, 0.0))
	_emit_quad_facing(st_thatch, p00, p01, p11, p10, Vector3.DOWN)
	_emit_tube(st_spar, Vector3(fx - 0.04, fy + 0.96, fz + 0.50), Vector3(fx + 1.04, fy + 0.96, fz + 0.50), 0.06, 0.06, 6, true)


## Billowing canvas sail / sun-awning lashed to a timber yardarm spar.
static func _emit_sail_canvas(buckets: Dictionary, fx: float, fy: float, fz: float) -> void:
	var st_sail := _bucket(buckets, "sail")
	var st_spar := _bucket(buckets, "palm")
	_emit_tube(st_spar, Vector3(fx - 0.04, fy + 0.92, fz + 0.50), Vector3(fx + 1.04, fy + 0.92, fz + 0.50), 0.055, 0.055, 6, true)
	var t0 := Vector3(fx + 0.02, fy + 0.90, fz + 0.50)
	var t1 := Vector3(fx + 0.98, fy + 0.90, fz + 0.50)
	var m0 := Vector3(fx + 0.04, fy + 0.46, fz + 0.72)
	var m1 := Vector3(fx + 0.96, fy + 0.46, fz + 0.72)
	var b0 := Vector3(fx + 0.06, fy + 0.04, fz + 0.54)
	var b1 := Vector3(fx + 0.94, fy + 0.04, fz + 0.54)
	_emit_quad_facing(st_sail, t0, t1, m1, m0, Vector3(0.0, 0.2, 1.0))
	_emit_quad_facing(st_sail, m0, m1, b1, b0, Vector3(0.0, -0.2, 1.0))


## 4-legged shipwright's carpenter workbench with vise and iron anvil plate.
static func _emit_workbench(buckets: Dictionary, fx: float, fy: float, fz: float) -> void:
	var st_bench := _bucket(buckets, "bench")
	var st_wood := _bucket(buckets, "fort")
	var st_iron := _bucket(buckets, "iron")
	_emit_box(st_bench, fx + 0.04, fy + 0.74, fz + 0.08, fx + 0.96, fy + 0.90, fz + 0.92)
	_emit_box(st_wood, fx + 0.10, fy + 0.26, fz + 0.16, fx + 0.90, fy + 0.34, fz + 0.84)
	for lx_off in [0.12, 0.88]:
		for lz_off in [0.16, 0.84]:
			_emit_tube(st_wood, Vector3(fx + lx_off, fy, fz + lz_off), Vector3(fx + lx_off, fy + 0.76, fz + lz_off), 0.065, 0.065, 6, false)
	# Side carpenter's vise + top iron plate.
	_emit_box(st_iron, fx + 0.62, fy + 0.90, fz + 0.22, fx + 0.86, fy + 0.94, fz + 0.52)
	_emit_box(st_wood, fx + 0.24, fy + 0.64, fz + 0.01, fx + 0.54, fy + 0.88, fz + 0.08)
	_emit_tube(st_iron, Vector3(fx + 0.39, fy + 0.75, fz - 0.06), Vector3(fx + 0.39, fy + 0.75, fz + 0.12), 0.025, 0.025, 6, true)


static func _emit_torch(buckets: Dictionary, fx: float, fy: float, fz: float) -> void:
	var st_flame := _bucket(buckets, "torch_flame")
	var st_stick := _bucket(buckets, "palm")
	var st_iron := _bucket(buckets, "iron")
	var base := Vector3(fx + 0.5, fy, fz + 0.5)
	var head := Vector3(fx + 0.5, fy + 0.62, fz + 0.5)
	_emit_tube(st_stick, base, head, 0.055, 0.045, 6, true)
	_emit_tube(st_iron, head - Vector3(0.0, 0.08, 0.0), head + Vector3(0.0, 0.04, 0.0), 0.075, 0.095, 6, true)
	_emit_ellipsoid(st_flame, head + Vector3(0.0, 0.14, 0.0), Vector3(0.085, 0.16, 0.085), 0.0, 0, 0, 4, 6)


static func _emit_chest(buckets: Dictionary, fx: float, fy: float, fz: float) -> void:
	var st_wood := _bucket(buckets, "chest_wood")
	var st_brass := _bucket(buckets, "torch_wood")
	# Hollow sea-chest hull; the vaulted lid is a separate hinged node (see build_chest_lid).
	var x0 := fx + 0.10
	var x1 := fx + 0.90
	var z0 := fz + 0.18
	var z1 := fz + 0.82
	var wall := 0.07
	_emit_box(st_wood, x0, fy, z0, x1, fy + 0.10, z1)
	_emit_box(st_wood, x0, fy + 0.10, z0, x1, fy + 0.42, z0 + wall)
	_emit_box(st_wood, x0, fy + 0.10, z1 - wall, x1, fy + 0.42, z1)
	_emit_box(st_wood, x0, fy + 0.10, z0 + wall, x0 + wall, fy + 0.42, z1 - wall)
	_emit_box(st_wood, x1 - wall, fy + 0.10, z0 + wall, x1, fy + 0.42, z1 - wall)
	for bx in [0.22, 0.71]:
		_emit_box(st_brass, fx + bx, fy, z0 - 0.012, fx + bx + 0.07, fy + 0.42, z1 + 0.012)


const CHEST_LID_RADIUS := 0.32
const CHEST_LID_HALF_WIDTH := 0.40
const CHEST_LID_ARC_STEPS := 8


## Arc point of the lid's vault in hinge-local space (hinge at the back edge, vault extends toward -Z).
static func _lid_arc(angle: float, radius: float, x: float) -> Vector3:
	return Vector3(x, radius * sin(angle), -CHEST_LID_RADIUS + radius * cos(angle))


static func _emit_lid_strip(st: SurfaceTool, x0: float, x1: float, radius: float) -> void:
	for i in range(CHEST_LID_ARC_STEPS):
		var a0 := PI * float(i) / float(CHEST_LID_ARC_STEPS)
		var a1 := PI * float(i + 1) / float(CHEST_LID_ARC_STEPS)
		var hint := Vector3(0.0, sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5))
		_emit_quad_facing(st, _lid_arc(a0, radius, x0), _lid_arc(a1, radius, x0), _lid_arc(a1, radius, x1), _lid_arc(a0, radius, x1), hint)


## Vaulted lid with brass bands and a front latch, hinge axis along local X at the origin; rotation.x > 0 opens it.
static func build_chest_lid(materials: Dictionary = {}) -> Node3D:
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new()
	st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := CHEST_LID_HALF_WIDTH
	_emit_lid_strip(st_wood, -hw, hw, CHEST_LID_RADIUS)
	for side in [-1.0, 1.0]:
		var cap_x: float = hw * side
		var center := Vector3(cap_x, 0.0, -CHEST_LID_RADIUS)
		for i in range(CHEST_LID_ARC_STEPS):
			var a0 := PI * float(i) / float(CHEST_LID_ARC_STEPS)
			var a1 := PI * float(i + 1) / float(CHEST_LID_ARC_STEPS)
			_emit_tri_facing(st_wood, center, _lid_arc(a0, CHEST_LID_RADIUS, cap_x), _lid_arc(a1, CHEST_LID_RADIUS, cap_x), Vector3(side, 0.0, 0.0), Vector2(0.5, 0.5), Vector2(0.0, 0.0), Vector2(1.0, 0.0))
	# Underside plank so the opened lid is not see-through.
	_emit_quad_facing(st_wood, Vector3(-hw, 0.0, 0.0), Vector3(hw, 0.0, 0.0), Vector3(hw, 0.0, -2.0 * CHEST_LID_RADIUS), Vector3(-hw, 0.0, -2.0 * CHEST_LID_RADIUS), Vector3.DOWN)
	for bx in [-0.24, 0.17]:
		_emit_lid_strip(st_brass, bx, bx + 0.07, CHEST_LID_RADIUS + 0.014)
	_emit_box(st_brass, -0.05, -0.04, -2.0 * CHEST_LID_RADIUS - 0.03, 0.05, 0.12, -2.0 * CHEST_LID_RADIUS + 0.01)
	_emit_tube(st_brass, Vector3(-hw, 0.0, 0.0), Vector3(hw, 0.0, 0.0), 0.03, 0.03, 8, true)
	var mesh := ArrayMesh.new()
	for pair in [["chest_wood", st_wood], ["torch_wood", st_brass]]:
		var st: SurfaceTool = pair[1]
		var surf := mesh.get_surface_count()
		st.commit(mesh)
		if mesh.get_surface_count() > surf and materials.has(pair[0]):
			mesh.surface_set_material(surf, materials[pair[0]])
	var lid := Node3D.new()
	lid.name = "ChestLid"
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	lid.add_child(mi)
	return lid


## Hinge world position for a chest block (back edge, top of the hull).
static func chest_hinge_position(block: Vector3i) -> Vector3:
	return Vector3(float(block.x) + 0.5, float(block.y) + 0.42, float(block.z) + 0.82)


## Terrain height of the rendered 4-triangle fans at chunk-local (x, z); NAN when the column has no terrain.
static func terrain_y_at(corner_h: PackedFloat32Array, column_center_y: PackedFloat32Array, x: float, z: float) -> float:
	var lx := clampi(int(floor(x)), 0, CHUNK_SIZE - 1)
	var lz := clampi(int(floor(z)), 0, CHUNK_SIZE - 1)
	var center_y := column_center_y[lz * CHUNK_SIZE + lx]
	if center_y < 0.0 or corner_h.size() < 17 * 17:
		return NAN
	var u := clampf(x - float(lx), 0.0, 1.0) - 0.5
	var v := clampf(z - float(lz), 0.0, 1.0) - 0.5
	var ya: float
	var yb: float
	var pa: Vector2
	var pb: Vector2
	var h00 := corner_h[lz * 17 + lx]
	var h10 := corner_h[lz * 17 + lx + 1]
	var h01 := corner_h[(lz + 1) * 17 + lx]
	var h11 := corner_h[(lz + 1) * 17 + lx + 1]
	if absf(v) >= absf(u):
		if v < 0.0:
			ya = h00; yb = h10; pa = Vector2(-0.5, -0.5); pb = Vector2(0.5, -0.5)
		else:
			ya = h11; yb = h01; pa = Vector2(0.5, 0.5); pb = Vector2(-0.5, 0.5)
	elif u > 0.0:
		ya = h10; yb = h11; pa = Vector2(0.5, -0.5); pb = Vector2(0.5, 0.5)
	else:
		ya = h01; yb = h00; pa = Vector2(-0.5, 0.5); pb = Vector2(-0.5, -0.5)
	var det := pa.x * pb.y - pb.x * pa.y
	var s := (u * pb.y - pb.x * v) / det
	var t := (pa.x * v - u * pa.y) / det
	return center_y + s * (ya - center_y) + t * (yb - center_y)


static func _emit_cannon(buckets: Dictionary, fx: float, fy: float, fz: float) -> void:
	var st_wood := _bucket(buckets, "deck")
	var st_iron := _bucket(buckets, "iron")
	var st_brass := _bucket(buckets, "torch_wood")
	# 4 round wooden naval carriage trucks (wheels) + stepped oak cheeks + tapered 12-pounder barrel.
	for wz_off in [0.22, 0.78]:
		_emit_tube(st_wood, Vector3(fx + 0.12, fy + 0.12, fz + wz_off), Vector3(fx + 0.88, fy + 0.12, fz + wz_off), 0.12, 0.12, 8, true)
	_emit_box(st_wood, fx + 0.20, fy + 0.12, fz + 0.14, fx + 0.80, fy + 0.44, fz + 0.86)
	_emit_box(st_wood, fx + 0.22, fy + 0.44, fz + 0.16, fx + 0.78, fy + 0.56, fz + 0.62)
	var breech := Vector3(fx + 0.50, fy + 0.58, fz + 0.90)
	var muzzle := Vector3(fx + 0.50, fy + 0.62, fz - 0.04)
	_emit_tube(st_iron, breech, muzzle, 0.17, 0.115, 10, true)
	_emit_tube(st_brass, muzzle + Vector3(0.0, 0.0, 0.06), muzzle, 0.135, 0.14, 10, true)
	_emit_ellipsoid(st_iron, breech + Vector3(0.0, 0.0, 0.06), Vector3(0.08, 0.08, 0.08), 0.0, 0, 0, 3, 6)


## Builds smooth continuous 3D Caribbean island terrain, 3D underground caves/tunnels,
## sloped stream ribbons, curved palms, and colonial carpentry/props for one 16x128x16 chunk.
static func build_chunk(
	blocks: PackedByteArray,
	nx_neg: PackedByteArray,
	nx_pos: PackedByteArray,
	nz_neg: PackedByteArray,
	nz_pos: PackedByteArray,
	materials: Dictionary = {},
	chunk_coord: Vector2i = Vector2i.ZERO,
	diag_chunks: Array = [],
) -> Dictionary:
	if blocks.size() != CHUNK_VOLUME:
		push_error("PopgunVoxelMesher.build_chunk: expected %d bytes, got %d" % [CHUNK_VOLUME, blocks.size()])
		return {"opaque": null, "water": null, "torches": [], "chests": []}

	var max_y := -1
	for ly in range(CHUNK_HEIGHT - 1, -1, -1):
		var layer_base := ly * CHUNK_SIZE * CHUNK_SIZE
		var found := false
		for i in range(layer_base, layer_base + CHUNK_SIZE * CHUNK_SIZE):
			if blocks[i] != BLOCK_AIR:
				found = true
				break
		if found:
			max_y = ly
			break

	if max_y < 0:
		return {"opaque": null, "water": null, "torches": [], "chests": []}

	var scan_top := mini(CHUNK_HEIGHT - 1, max_y + 8)
	var col_count := EXT_SPAN * EXT_SPAN
	var raw_ground_y := PackedInt32Array()
	raw_ground_y.resize(col_count)
	var raw_ground_id := PackedByteArray()
	raw_ground_id.resize(col_count)
	var ground_y := PackedInt32Array()
	ground_y.resize(col_count)
	var ground_id := PackedByteArray()
	ground_id.resize(col_count)
	var below_top_id := PackedByteArray()
	below_top_id.resize(col_count)
	var water_top_y := PackedInt32Array()
	water_top_y.resize(col_count)
	var has_cavity := PackedByteArray()
	has_cavity.resize(col_count)
	var is_hard_col := PackedByteArray()
	is_hard_col.resize(col_count)

	# Top-down column scan: finds the true surface roof even when caves or dug tunnels exist below.
	for iz in range(EXT_MIN, EXT_MAX + 1):
		for ix in range(EXT_MIN, EXT_MAX + 1):
			var ci := _ext_idx(ix, iz)
			var gy := -1
			var gid := BLOCK_STONE
			var prev_id := BLOCK_STONE
			var wy := -1
			var above_b := BLOCK_AIR
			for ly in range(scan_top, -1, -1):
				var b := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, ix, ly, iz)
				if gy < 0 and is_terrain_block(b):
					gy = ly
					gid = b
					prev_id = _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, ix, ly - 1, iz) if ly > 0 else BLOCK_BEDROCK
				if wy < 0 and b == BLOCK_WATER and above_b == BLOCK_AIR:
					wy = ly
				above_b = b
				if gy >= 0 and wy >= 0:
					break
			raw_ground_y[ci] = gy
			raw_ground_id[ci] = gid
			below_top_id[ci] = prev_id
			water_top_y[ci] = wy

	# Separate isolated 1-block boulders (STONE/ORE sitting on GRASS/SAND/DIRT) from the smooth ground sheet
	# so they render as crisp 3D boulders instead of tent spikes.
	for iz in range(EXT_MIN, EXT_MAX + 1):
		for ix in range(EXT_MIN, EXT_MAX + 1):
			var ci := _ext_idx(ix, iz)
			var gy := raw_ground_y[ci]
			var gid := raw_ground_id[ci]
			var under := below_top_id[ci]
			if gy > 1 and (gid == BLOCK_STONE or gid == BLOCK_ORE) and (under == BLOCK_GRASS or under == BLOCK_SAND or under == BLOCK_DIRT):
				var higher_or_equal := 0
				for dz in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if dx == 0 and dz == 0:
							continue
						var nix := clampi(ix + dx, EXT_MIN, EXT_MAX)
						var niz := clampi(iz + dz, EXT_MIN, EXT_MAX)
						if raw_ground_y[_ext_idx(nix, niz)] >= gy:
							higher_or_equal += 1
				if higher_or_equal <= 1:
					gy -= 1
					gid = under
			ground_y[ci] = gy
			ground_id[ci] = gid

	# Detect subsurface cavities (caves, dug tunnels) in -1..=16 so cave mouths & tunnel roofs
	# switch cleanly to flat tops + crisp 3D rock walls without slanted 2.5D curtains.
	for iz in range(-1, CHUNK_SIZE + 1):
		for ix in range(-1, CHUNK_SIZE + 1):
			var ci := _ext_idx(ix, iz)
			var gy := ground_y[ci]
			if gy <= 1:
				continue
			for ly in range(gy - 1, 0, -1):
				var b := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, ix, ly, iz)
				if not is_opaque(b):
					has_cavity[ci] = 1
					break

	for iz in range(-1, CHUNK_SIZE + 1):
		for ix in range(-1, CHUNK_SIZE + 1):
			var ci := _ext_idx(ix, iz)
			var gy := ground_y[ci]
			if has_cavity[ci] != 0:
				is_hard_col[ci] = 1
				continue
			for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nix := clampi(ix + d.x, EXT_MIN, EXT_MAX)
				var niz := clampi(iz + d.y, EXT_MIN, EXT_MAX)
				var nci := _ext_idx(nix, niz)
				if has_cavity[nci] != 0 or absi(ground_y[nci] - gy) >= 2:
					is_hard_col[ci] = 1
					break

	var base_wx := chunk_coord.x * CHUNK_SIZE
	var base_wz := chunk_coord.y * CHUNK_SIZE

	# Compute 17x17 shared corner heights & biome colors (gx, gz in 0..=16) for seamless chunk borders.
	# Smooth corners average only non-hard columns when available so they meet adjacent hard columns cleanly.
	var corner_h := PackedFloat32Array()
	corner_h.resize(17 * 17)
	var corner_col: Array[Color] = []
	corner_col.resize(17 * 17)
	var corner_norm: Array[Vector3] = []
	corner_norm.resize(17 * 17)

	for gz in range(17):
		for gx in range(17):
			var smooth_h := 0.0
			var smooth_cnt := 0
			var all_h := 0.0
			var sum_r := 0.0
			var sum_g := 0.0
			var sum_b := 0.0
			var has_struct := false
			for oz: int in [-1, 0]:
				for ox: int in [-1, 0]:
					var ci := _ext_idx(gx + ox, gz + oz)
					var gy := maxi(ground_y[ci], 0)
					var gid := ground_id[ci]
					var wx := base_wx + gx + ox
					var wz := base_wz + gz + oz
					var h_val := float(gy + 1)
					all_h += h_val
					if is_hard_col[ci] == 0:
						smooth_h += h_val
						smooth_cnt += 1
					var col := _biome_color(gid, gy, wx, wz)
					sum_r += col.r
					sum_g += col.g
					sum_b += col.b
					var ab := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, gx + ox, gy + 1, gz + oz)
					if ab == BLOCK_PLANKS or ab == BLOCK_WALL or ab == BLOCK_WORKBENCH or ab == BLOCK_CHEST or ab == BLOCK_CANNON:
						has_struct = true
			var avg_h := (smooth_h / float(smooth_cnt)) if smooth_cnt > 0 else (all_h * 0.25)
			if not has_struct and smooth_cnt == 4 and avg_h > float(SEA_LEVEL) + 1.2:
				avg_h += (_hash_unit(base_wx + gx, base_wz + gz, 7) * 2.0 - 1.0) * 0.065
			var idx17 := gz * 17 + gx
			corner_h[idx17] = avg_h
			corner_col[idx17] = Color(sum_r * 0.25, sum_g * 0.25, sum_b * 0.25)

	# Smooth vertex normals across the 17x17 corner grid using central differences on extended columns.
	for gz in range(17):
		for gx in range(17):
			var hl := float(ground_y[_ext_idx(gx - 1, gz)] + ground_y[_ext_idx(gx - 1, gz - 1)]) * 0.5
			var hr := float(ground_y[_ext_idx(gx, gz)] + ground_y[_ext_idx(gx, gz - 1)]) * 0.5
			var hd := float(ground_y[_ext_idx(gx, gz - 1)] + ground_y[_ext_idx(gx - 1, gz - 1)]) * 0.5
			var hu := float(ground_y[_ext_idx(gx, gz)] + ground_y[_ext_idx(gx - 1, gz)]) * 0.5
			corner_norm[gz * 17 + gx] = Vector3(hl - hr, 1.35, hd - hu).normalized()

	var buckets: Dictionary = {}
	var st_terrain := _bucket(buckets, "island_terrain")

	# Smoothed terrain centre per column, so detached boulders sit on the rendered ground, not the voxel top.
	var column_center_y := PackedFloat32Array()
	column_center_y.resize(CHUNK_SIZE * CHUNK_SIZE)
	column_center_y.fill(-1.0)

	# Emit top surface: smooth 4-triangle fan for natural slopes, flat cap for hard/cavity columns.
	for lz in range(CHUNK_SIZE):
		for lx in range(CHUNK_SIZE):
			var ci := _ext_idx(lx, lz)
			var gy := ground_y[ci]
			if gy < 0:
				continue
			var gid := ground_id[ci]
			var wx := base_wx + lx
			var wz := base_wz + lz
			var fx := float(lx)
			var fz := float(lz)
			var cc := _biome_color(gid, gy, wx, wz)
			var center_y: float

			if is_hard_col[ci] != 0:
				center_y = float(gy + 1)
				column_center_y[lz * CHUNK_SIZE + lx] = center_y
				_emit_quad_colored(
					st_terrain,
					Vector3(fx, center_y, fz),
					Vector3(fx + 1.0, center_y, fz),
					Vector3(fx + 1.0, center_y, fz + 1.0),
					Vector3(fx, center_y, fz + 1.0),
					Vector3.UP,
					cc,
				)
			else:
				var i00 := lz * 17 + lx
				var i10 := lz * 17 + (lx + 1)
				var i01 := (lz + 1) * 17 + lx
				var i11 := (lz + 1) * 17 + (lx + 1)

				var p00 := Vector3(fx, corner_h[i00], fz)
				var p10 := Vector3(fx + 1.0, corner_h[i10], fz)
				var p11 := Vector3(fx + 1.0, corner_h[i11], fz + 1.0)
				var p01 := Vector3(fx, corner_h[i01], fz + 1.0)

				var avg_ch := (p00.y + p10.y + p11.y + p01.y) * 0.25
				center_y = float(gy + 1) * 0.52 + avg_ch * 0.48
				var ab := blocks[_idx(lx, gy + 1, lz)] if (gy + 1) < CHUNK_HEIGHT else BLOCK_AIR
				if ab == BLOCK_PLANKS or ab == BLOCK_WORKBENCH or ab == BLOCK_CHEST or ab == BLOCK_CANNON:
					center_y = minf(center_y, float(gy + 1) + 0.02)

				column_center_y[lz * CHUNK_SIZE + lx] = center_y
				var pc := Vector3(fx + 0.5, center_y, fz + 0.5)
				var nc := ((corner_norm[i00] + corner_norm[i10] + corner_norm[i11] + corner_norm[i01]) * 0.25).normalized()

				_emit_tri_colored(st_terrain, pc, p00, p10, cc, corner_col[i00], corner_col[i10], nc, corner_norm[i00], corner_norm[i10])
				_emit_tri_colored(st_terrain, pc, p10, p11, cc, corner_col[i10], corner_col[i11], nc, corner_norm[i10], corner_norm[i11])
				_emit_tri_colored(st_terrain, pc, p11, p01, cc, corner_col[i11], corner_col[i01], nc, corner_norm[i11], corner_norm[i01])
				_emit_tri_colored(st_terrain, pc, p01, p00, cc, corner_col[i01], corner_col[i00], nc, corner_norm[i01], corner_norm[i00])

			# Add organic 3D reef polyps on coral tops & mineral rock crags on ore veins.
			if gid == BLOCK_CORAL and (_hash2(wx, wz) % 2 == 0):
				_emit_coral_polyp(buckets, fx, center_y, fz, wx, wz)
			elif gid == BLOCK_ORE:
				_emit_ellipsoid(_bucket(buckets, "gold"), Vector3(fx + 0.5, center_y + 0.08, fz + 0.5), Vector3(0.42, 0.26, 0.38), 0.22, wx, wz, 4, 6)

	# Sparse 3D subsurface face pass: emits cave ceilings (-Y), cave floors (+Y), cave walls,
	# dug tunnel walls, and sheer shaft/cliff faces on hard columns.
	for lz in range(CHUNK_SIZE):
		var fz := float(lz)
		for lx in range(CHUNK_SIZE):
			var fx := float(lx)
			var ci := _ext_idx(lx, lz)
			var gy := ground_y[ci]
			var col_hard := is_hard_col[ci] != 0
			var col_has_cav := has_cavity[ci] != 0
			var n_max_gy := gy
			if col_hard:
				n_max_gy = maxi(
					n_max_gy,
					maxi(
						maxi(ground_y[_ext_idx(lx - 1, lz)], ground_y[_ext_idx(lx + 1, lz)]),
						maxi(ground_y[_ext_idx(lx, lz - 1)], ground_y[_ext_idx(lx, lz + 1)]),
					),
				)
			if not col_has_cav and n_max_gy <= gy:
				continue
			var y_start := 1 if col_has_cav else maxi(gy + 1, 1)
			var y_end := mini(n_max_gy, CHUNK_HEIGHT - 1)
			for ly in range(y_start, y_end + 1):
				var b := blocks[_idx(lx, ly, lz)]
				if is_opaque(b):
					continue
				var fy := float(ly)
				var is_underground := ly < gy
				# Ceiling (+Y neighbor) and floor (-Y neighbor) inside caves/tunnels.
				if is_underground:
					var b_up := blocks[_idx(lx, ly + 1, lz)] if (ly + 1) < CHUNK_HEIGHT else BLOCK_AIR
					if is_terrain_block(b_up):
						var col_up := _subsurface_color(b_up, ly + 1, gy, base_wx + lx, base_wz + lz)
						_emit_quad_colored(
							st_terrain,
							Vector3(fx, fy + 1.0, fz),
							Vector3(fx + 1.0, fy + 1.0, fz),
							Vector3(fx + 1.0, fy + 1.0, fz + 1.0),
							Vector3(fx, fy + 1.0, fz + 1.0),
							Vector3.DOWN,
							col_up,
						)
					var b_dn := blocks[_idx(lx, ly - 1, lz)] if ly > 0 else BLOCK_BEDROCK
					if is_terrain_block(b_dn):
						var col_dn := _subsurface_color(b_dn, ly - 1, gy, base_wx + lx, base_wz + lz)
						_emit_quad_colored(
							st_terrain,
							Vector3(fx, fy, fz),
							Vector3(fx + 1.0, fy, fz),
							Vector3(fx + 1.0, fy, fz + 1.0),
							Vector3(fx, fy, fz + 1.0),
							Vector3.UP,
							col_dn,
						)
				# Horizontal walls facing into this non-opaque cell (caves, tunnels, shafts, cliff mouths).
				var b_xn := _neighbor_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, lx - 1, ly, lz)
				if is_terrain_block(b_xn) and (is_underground or (col_hard and ly <= ground_y[_ext_idx(lx - 1, lz)])):
					var col_xn := _subsurface_color(b_xn, ly, ground_y[_ext_idx(lx - 1, lz)], base_wx + lx - 1, base_wz + lz)
					_emit_quad_colored(
						st_terrain,
						Vector3(fx, fy, fz),
						Vector3(fx, fy + 1.0, fz),
						Vector3(fx, fy + 1.0, fz + 1.0),
						Vector3(fx, fy, fz + 1.0),
						Vector3.RIGHT,
						col_xn,
					)
				var b_xp := _neighbor_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, lx + 1, ly, lz)
				if is_terrain_block(b_xp) and (is_underground or (col_hard and ly <= ground_y[_ext_idx(lx + 1, lz)])):
					var col_xp := _subsurface_color(b_xp, ly, ground_y[_ext_idx(lx + 1, lz)], base_wx + lx + 1, base_wz + lz)
					_emit_quad_colored(
						st_terrain,
						Vector3(fx + 1.0, fy, fz + 1.0),
						Vector3(fx + 1.0, fy + 1.0, fz + 1.0),
						Vector3(fx + 1.0, fy + 1.0, fz),
						Vector3(fx + 1.0, fy, fz),
						Vector3.LEFT,
						col_xp,
					)
				var b_zn := _neighbor_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, lx, ly, lz - 1)
				if is_terrain_block(b_zn) and (is_underground or (col_hard and ly <= ground_y[_ext_idx(lx, lz - 1)])):
					var col_zn := _subsurface_color(b_zn, ly, ground_y[_ext_idx(lx, lz - 1)], base_wx + lx, base_wz + lz - 1)
					_emit_quad_colored(
						st_terrain,
						Vector3(fx + 1.0, fy, fz),
						Vector3(fx + 1.0, fy + 1.0, fz),
						Vector3(fx, fy + 1.0, fz),
						Vector3(fx, fy, fz),
						Vector3.BACK,
						col_zn,
					)
				var b_zp := _neighbor_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, lx, ly, lz + 1)
				if is_terrain_block(b_zp) and (is_underground or (col_hard and ly <= ground_y[_ext_idx(lx, lz + 1)])):
					var col_zp := _subsurface_color(b_zp, ly, ground_y[_ext_idx(lx, lz + 1)], base_wx + lx, base_wz + lz + 1)
					_emit_quad_colored(
						st_terrain,
						Vector3(fx, fy, fz + 1.0),
						Vector3(fx, fy + 1.0, fz + 1.0),
						Vector3(fx + 1.0, fy + 1.0, fz + 1.0),
						Vector3(fx + 1.0, fy, fz + 1.0),
						Vector3.FORWARD,
						col_zp,
					)

	# Detect natural coconut palms in (-2..=17) so overhanging leaves/coconuts across chunk borders
	# are claimed cleanly and never emit cubic voxels.
	var palm_claimed := PackedByteArray()
	palm_claimed.resize(CHUNK_VOLUME)

	for tz in range(EXT_MIN, EXT_MAX + 1):
		for tx in range(EXT_MIN, EXT_MAX + 1):
			var tci := _ext_idx(tx, tz)
			var t_gy := ground_y[tci]
			if t_gy < 0 or t_gy + 3 >= CHUNK_HEIGHT:
				continue
			var base_ly := t_gy + 1
			if _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, tx, base_ly, tz) != BLOCK_WOOD:
				continue
			var top_ly := base_ly
			while top_ly + 1 < CHUNK_HEIGHT and _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, tx, top_ly + 1, tz) == BLOCK_WOOD:
				top_ly += 1
			if top_ly - base_ly + 1 < 3:
				continue
			var has_crown_leaves := false
			var coco_cnt := 0
			for dy in range(-2, 3):
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						var cb := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, tx + dx, top_ly + dy, tz + dz)
						if cb == BLOCK_LEAVES and abs(dx) <= 1 and abs(dz) <= 1 and abs(dy) <= 1:
							has_crown_leaves = true
						elif cb == BLOCK_COCONUT and abs(dx) <= 1 and abs(dz) <= 1:
							coco_cnt += 1
			if not has_crown_leaves:
				continue

			# Claim trunk and crown voxels inside this chunk (0..15).
			if tx >= 0 and tx < CHUNK_SIZE and tz >= 0 and tz < CHUNK_SIZE:
				for y_claim in range(base_ly, top_ly + 1):
					palm_claimed[_idx(tx, y_claim, tz)] = 1
			for dy in range(-2, 3):
				var ly_c := top_ly + dy
				if ly_c < 0 or ly_c >= CHUNK_HEIGHT:
					continue
				for dz in range(-2, 3):
					var lz_c := tz + dz
					if lz_c < 0 or lz_c >= CHUNK_SIZE:
						continue
					for dx in range(-2, 3):
						var lx_c := tx + dx
						if lx_c < 0 or lx_c >= CHUNK_SIZE:
							continue
						var vb := blocks[_idx(lx_c, ly_c, lz_c)]
						if vb == BLOCK_LEAVES or vb == BLOCK_COCONUT:
							palm_claimed[_idx(lx_c, ly_c, lz_c)] = 1

			# Emit the complete 3D curved coconut palm from the chunk that owns its trunk base.
			if tx >= 0 and tx < CHUNK_SIZE and tz >= 0 and tz < CHUNK_SIZE:
				var surf_h := (
					corner_h[tz * 17 + tx]
					+ corner_h[tz * 17 + tx + 1]
					+ corner_h[(tz + 1) * 17 + tx]
					+ corner_h[(tz + 1) * 17 + tx + 1]
				) * 0.25
				_emit_palm_tree(buckets, float(tx), surf_h, top_ly, float(tz), base_wx + tx, base_wz + tz, coco_cnt)

	var st_water := SurfaceTool.new()
	st_water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_water := false
	var torches: Array[Vector3i] = []
	var chests: Array[Vector3i] = []

	# Emit water (lagoon + sloped mountain stream), detached boulders, shipwreck timbers, and carpentry props.
	for lz in range(CHUNK_SIZE):
		var fz := float(lz)
		for lx in range(CHUNK_SIZE):
			var fx := float(lx)
			var ci := _ext_idx(lx, lz)
			var gy := ground_y[ci]
			var wx := base_wx + lx
			var wz := base_wz + lz

			var wy := water_top_y[ci]
			if wy >= 0:
				var ocean_surface := float(SEA_LEVEL) + 0.86
				var is_stream := wy > SEA_LEVEL
				var near_stream := is_stream
				if not near_stream and wy == SEA_LEVEL:
					for dz: int in [-1, 0, 1]:
						for dx: int in [-1, 0, 1]:
							if water_top_y[_ext_idx(lx + dx, lz + dz)] > SEA_LEVEL:
								near_stream = true
				var wh: Array[float] = [ocean_surface, ocean_surface, ocean_surface, ocean_surface] # c00, c10, c11, c01
				var c_offsets: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
				for c_i in range(4):
					var gx: int = lx + c_offsets[c_i].x
					var gz: int = lz + c_offsets[c_i].y
					var touches_elevated := false
					var w_sum := 0.0
					var w_cnt := 0
					for oz: int in [-1, 0]:
						for ox: int in [-1, 0]:
							var nw := water_top_y[_ext_idx(gx + ox, gz + oz)]
							if nw > SEA_LEVEL:
								touches_elevated = true
							if nw >= SEA_LEVEL:
								w_sum += (float(nw) + 0.72) if nw > SEA_LEVEL else ocean_surface
								w_cnt += 1
					if touches_elevated and w_cnt > 0:
						wh[c_i] = w_sum / float(w_cnt)

				var dx_h: float = -((wh[1] - wh[0]) + (wh[2] - wh[3])) * 0.5
				var dz_h: float = -((wh[3] - wh[0]) + (wh[2] - wh[1])) * 0.5
				var grad := Vector2(dx_h, dz_h)
				var flow_dir := grad.normalized() if grad.length() > 0.015 else Vector2(0.0, -1.0)
				var perp_dir := Vector2(-flow_dir.y, flow_dir.x)
				var stream_mask := 1.0 if is_stream else (0.68 if near_stream else 0.0)
				var cascade := clampf(grad.length() * 1.45, 0.10, 1.0) if stream_mask > 0.0 else 0.0
				var w_col := Color(stream_mask, cascade, 0.0, 1.0)

				var wv0 := Vector3(fx, wh[0], fz)
				var wv1 := Vector3(fx + 1.0, wh[1], fz)
				var wv2 := Vector3(fx + 1.0, wh[2], fz + 1.0)
				var wv3 := Vector3(fx, wh[3], fz + 1.0)
				var wverts: Array[Vector3] = [wv0, wv1, wv2, wv3]
				var wuvs: Array[Vector2] = []
				for wv: Vector3 in wverts:
					var gwx: float = float(base_wx) + wv.x
					var gwz: float = float(base_wz) + wv.z
					wuvs.append(Vector2(gwx * perp_dir.x + gwz * perp_dir.y, gwx * flow_dir.x + gwz * flow_dir.y))

				var wn1 := (wv2 - wv0).cross(wv1 - wv0).normalized()
				if wn1.y < 0.0:
					wn1 = -wn1
				for tri: Array in [[0, 1, 2], [0, 2, 3]]:
					var ia: int = tri[0]
					var ib: int = tri[1]
					var ic: int = tri[2]
					var n_chk: Vector3 = (wverts[ic] - wverts[ia]).cross(wverts[ib] - wverts[ia])
					if n_chk.y < 0.0:
						var t_swap := ib
						ib = ic
						ic = t_swap
					for vi: int in [ia, ib, ic]:
						st_water.set_color(w_col)
						st_water.set_normal(wn1)
						st_water.set_uv(wuvs[vi])
						st_water.add_vertex(wverts[vi])
				has_water = true

			for ly in range(1, max_y + 1):
				var idx := _idx(lx, ly, lz)
				var b := blocks[idx]
				if b == BLOCK_AIR or b == BLOCK_WATER or palm_claimed[idx] != 0:
					continue
				if is_terrain_block(b):
					# Only emit detached surface boulders strictly above the terrain sheet;
					# underground terrain blocks are meshed by the sparse 3D subsurface pass.
					if ly <= gy:
						continue
					var fy := float(ly)
					var bmat := "gold" if b == BLOCK_ORE else ("coral" if b == BLOCK_CORAL else "reef")
					# Anchor to the smoothed ground centre and embed so no gap shows on slopes.
					var anchor_y := fy + 0.36
					var ground_center := column_center_y[lz * CHUNK_SIZE + lx]
					if ground_center >= 0.0:
						anchor_y = ground_center + float(ly - (gy + 1)) + BOULDER_EMBED_Y
					_emit_ellipsoid(
						_bucket(buckets, bmat),
						Vector3(fx + 0.5, anchor_y, fz + 0.5),
						Vector3(0.56, 0.46, 0.52),
						0.24,
						wx + ly * 7,
						wz - ly * 11,
						4,
						7,
					)
					continue
				var fy := float(ly)
				if b == BLOCK_TORCH:
					_emit_torch(buckets, fx, fy, fz)
					torches.append(Vector3i(lx, ly, lz))
				elif b == BLOCK_COCONUT:
					_emit_ellipsoid(_bucket(buckets, "coconut"), Vector3(fx + 0.5, fy + 0.22, fz + 0.5), Vector3(0.20, 0.22, 0.20), 0.06, wx, wz, 4, 6)
				elif b == BLOCK_LEAVES:
					_emit_jungle_bush(buckets, fx, fy, fz, wx, wz)
				elif b == BLOCK_WOOD:
					var hx := (
						_ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx - 1, ly, lz) == BLOCK_WOOD
						or _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx + 1, ly, lz) == BLOCK_WOOD
					)
					var hz := (
						_ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly, lz - 1) == BLOCK_WOOD
						or _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly, lz + 1) == BLOCK_WOOD
					)
					_emit_timber_beam(buckets, fx, fy, fz, hx, hz)
				elif b == BLOCK_PLANKS:
					var ab := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly + 1, lz)
					var open_top := ab != BLOCK_PLANKS and ab != BLOCK_WALL and ab != BLOCK_THATCH
					var oxn := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx - 1, ly, lz) != BLOCK_PLANKS
					var oxp := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx + 1, ly, lz) != BLOCK_PLANKS
					var ozn := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly, lz - 1) != BLOCK_PLANKS
					var ozp := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly, lz + 1) != BLOCK_PLANKS
					_emit_plank_structure(buckets, fx, fy, fz, open_top, oxn, oxp, ozn, ozp)
				elif b == BLOCK_WALL:
					var ab := _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly + 1, lz)
					var cx_w := (
						_ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx - 1, ly, lz) == BLOCK_WALL
						or _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx + 1, ly, lz) == BLOCK_WALL
					)
					var cz_w := (
						_ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly, lz - 1) == BLOCK_WALL
						or _ext_block(blocks, nx_neg, nx_pos, nz_neg, nz_pos, diag_chunks, lx, ly, lz + 1) == BLOCK_WALL
					)
					_emit_palisade_wall(buckets, fx, fy, fz, ab != BLOCK_WALL, cx_w, cz_w)
				elif b == BLOCK_THATCH:
					_emit_thatch_roof(buckets, fx, fy, fz)
				elif b == BLOCK_SAIL:
					_emit_sail_canvas(buckets, fx, fy, fz)
				elif b == BLOCK_WORKBENCH:
					_emit_workbench(buckets, fx, fy, fz)
				elif b == BLOCK_CHEST:
					_emit_chest(buckets, fx, fy, fz)
					chests.append(Vector3i(lx, ly, lz))
				elif b == BLOCK_CANNON:
					_emit_cannon(buckets, fx, fy, fz)

	var opaque_mesh: ArrayMesh = null
	if not buckets.is_empty():
		opaque_mesh = ArrayMesh.new()
		for mat_key in MAT_KEYS_ORDER:
			if not buckets.has(mat_key):
				continue
			var st: SurfaceTool = buckets[mat_key]
			var surf_idx := opaque_mesh.get_surface_count()
			st.commit(opaque_mesh)
			if opaque_mesh.get_surface_count() > surf_idx:
				opaque_mesh.surface_set_name(surf_idx, mat_key)
				if materials.has(mat_key):
					opaque_mesh.surface_set_material(surf_idx, materials[mat_key])
		if opaque_mesh.get_surface_count() == 0:
			opaque_mesh = null

	return {
		"opaque": opaque_mesh,
		"water": st_water.commit() if has_water else null,
		"torches": torches,
		"chests": chests,
		"corner_h": corner_h,
		"column_center_y": column_center_y,
	}


## Amanatides & Woo 3D voxel DDA raycast.
## Returns `{hit: bool, pos: Vector3i, normal: Vector3i, block: int}`.
static func raycast_voxel(
	origin: Vector3,
	dir: Vector3,
	max_dist: float,
	get_block_fn: Callable,
) -> Dictionary:
	var d := dir.normalized()
	if d.length_squared() < 1e-6:
		return {"hit": false}

	var x := int(floor(origin.x))
	var y := int(floor(origin.y))
	var z := int(floor(origin.z))

	var step_x := 1 if d.x > 0.0 else (-1 if d.x < 0.0 else 0)
	var step_y := 1 if d.y > 0.0 else (-1 if d.y < 0.0 else 0)
	var step_z := 1 if d.z > 0.0 else (-1 if d.z < 0.0 else 0)

	var t_delta_x := absf(1.0 / d.x) if step_x != 0 else INF
	var t_delta_y := absf(1.0 / d.y) if step_y != 0 else INF
	var t_delta_z := absf(1.0 / d.z) if step_z != 0 else INF

	var t_max_x := ((float(x + 1) - origin.x) / d.x) if step_x > 0 else (((float(x) - origin.x) / d.x) if step_x < 0 else INF)
	var t_max_y := ((float(y + 1) - origin.y) / d.y) if step_y > 0 else (((float(y) - origin.y) / d.y) if step_y < 0 else INF)
	var t_max_z := ((float(z + 1) - origin.z) / d.z) if step_z > 0 else (((float(z) - origin.z) / d.z) if step_z < 0 else INF)

	var normal := Vector3i.ZERO
	var t := 0.0
	for _i in range(64):
		if t > max_dist:
			break
		if y >= 0 and y < CHUNK_HEIGHT:
			var blk: int = get_block_fn.call(x, y, z)
			if is_targetable(blk) and t > 0.0:
				return {
					"hit": true,
					"pos": Vector3i(x, y, z),
					"normal": normal,
					"block": blk,
				}
		if t_max_x < t_max_y and t_max_x < t_max_z:
			t = t_max_x
			t_max_x += t_delta_x
			x += step_x
			normal = Vector3i(-step_x, 0, 0)
		elif t_max_y < t_max_z:
			t = t_max_y
			t_max_y += t_delta_y
			y += step_y
			normal = Vector3i(0, -step_y, 0)
		else:
			t = t_max_z
			t_max_z += t_delta_z
			z += step_z
			normal = Vector3i(0, 0, -step_z)

	return {"hit": false}
