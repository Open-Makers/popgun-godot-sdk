@tool
extends EditorPlugin

const MENU_LABEL := "PopGun: Export FPS Map (TOML)..."
const MENU_LABEL_PGMAP := "PopGun: Export FPS Map (.pgmap 3D)..."
const AXIS_EPSILON := 1e-3

var _dialog: EditorFileDialog
var _pgmap_dialog: EditorFileDialog


func _enter_tree() -> void:
	add_tool_menu_item(MENU_LABEL, _on_export_pressed)
	add_tool_menu_item(MENU_LABEL_PGMAP, _on_export_pgmap_pressed)


func _exit_tree() -> void:
	remove_tool_menu_item(MENU_LABEL)
	remove_tool_menu_item(MENU_LABEL_PGMAP)
	if is_instance_valid(_dialog):
		_dialog.queue_free()
		_dialog = null
	if is_instance_valid(_pgmap_dialog):
		_pgmap_dialog.queue_free()
		_pgmap_dialog = null


func _on_export_pressed() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		push_error("PopGun FPS Map Exporter: open a 3D map scene before exporting.")
		return

	if not is_instance_valid(_dialog):
		_dialog = EditorFileDialog.new()
		_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_dialog.title = MENU_LABEL
		_dialog.filters = PackedStringArray(["*.toml ; PopGun FPS Map TOML"])
		_dialog.file_selected.connect(_export_to_path)
		EditorInterface.get_base_control().add_child(_dialog)

	var default_name := root.name.to_snake_case()
	if default_name.is_empty():
		default_name = "arena"
	_dialog.current_file = default_name + ".toml"
	_dialog.popup_centered_ratio(0.55)


func _export_to_path(path: String) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		push_error("PopGun FPS Map Exporter: no edited scene.")
		return

	var obstacles: Array[Dictionary] = []
	var spawns: Array[Dictionary] = []
	var warnings: PackedStringArray = []
	_collect(root, root, obstacles, spawns, warnings)

	for w in warnings:
		push_warning("PopGun FPS Map Exporter: " + w)

	if spawns.is_empty():
		push_error(
			"PopGun FPS Map Exporter: no spawn points found. Add Marker3D nodes to group "
			+ "'popgun_spawn' (DM/any), 'popgun_spawn_t1' (team 1), or 'popgun_spawn_t2' (team 2)."
		)
		return

	var map_name := root.name.to_snake_case()
	if map_name.is_empty():
		map_name = path.get_file().get_basename()

	var half_extent := _compute_half_extent(root, obstacles, spawns)
	var toml := _format_toml(map_name, half_extent, obstacles, spawns)

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PopGun FPS Map Exporter: cannot write '%s' (err=%d)." % [path, FileAccess.get_open_error()])
		return
	file.store_string(toml)
	file.close()

	print(
		"PopGun FPS Map Exporter: exported '%s' (%d obstacles, %d spawns, half_extent=%.1f, %d warnings) -> %s"
		% [map_name, obstacles.size(), spawns.size(), half_extent, warnings.size(), path]
	)


func _collect(
	node: Node,
	root: Node,
	obstacles: Array[Dictionary],
	spawns: Array[Dictionary],
	warnings: PackedStringArray
) -> void:
	if node is CollisionShape3D:
		var cs := node as CollisionShape3D
		if not cs.disabled and cs.shape != null:
			if cs.shape is BoxShape3D:
				var box := cs.shape as BoxShape3D
				var xform := cs.global_transform
				if not _is_axis_aligned(xform.basis):
					warnings.append(
						"%s is rotated off-axis; exported as conservative world-space AABB (align to 90-degree increments for exact server collision)."
						% [root.get_path_to(cs)]
					)
				obstacles.append(_box_world_aabb(xform, box.size))
			else:
				warnings.append(
					"%s uses unsupported shape %s (skipped; only BoxShape3D is exported to FpsMap AABBs)."
					% [root.get_path_to(cs), cs.shape.get_class()]
				)
	elif node is Marker3D:
		var team := _spawn_team(node)
		if team >= 0:
			var pos := (node as Marker3D).global_position
			spawns.append({"position": pos, "team": team})

	for child in node.get_children():
		_collect(child, root, obstacles, spawns, warnings)


func _spawn_team(node: Node) -> int:
	if node.is_in_group("popgun_spawn_t1"):
		return 1
	if node.is_in_group("popgun_spawn_t2"):
		return 2
	if node.is_in_group("popgun_spawn"):
		return 0
	return -1


func _is_axis_aligned(basis: Basis) -> bool:
	var ortho := basis.orthonormalized()
	for axis in [ortho.x, ortho.y, ortho.z]:
		var non_zero := 0
		if absf(axis.x) > AXIS_EPSILON:
			non_zero += 1
		if absf(axis.y) > AXIS_EPSILON:
			non_zero += 1
		if absf(axis.z) > AXIS_EPSILON:
			non_zero += 1
		if non_zero != 1:
			return false
	return true


func _box_world_aabb(xform: Transform3D, size: Vector3) -> Dictionary:
	var half := size * 0.5
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner := xform * Vector3(sx * half.x, sy * half.y, sz * half.z)
				min_v = min_v.min(corner)
				max_v = max_v.max(corner)
	return {"min": min_v, "max": max_v}


func _compute_half_extent(root: Node, obstacles: Array[Dictionary], spawns: Array[Dictionary]) -> float:
	if root.has_meta("popgun_half_extent"):
		var meta_val := float(root.get_meta("popgun_half_extent"))
		if meta_val > 0.0:
			return meta_val

	var extent := 40.0
	for b in obstacles:
		var mn: Vector3 = b["min"]
		var mx: Vector3 = b["max"]
		extent = maxf(extent, maxf(absf(mn.x), absf(mx.x)) + 4.0)
		extent = maxf(extent, maxf(absf(mn.z), absf(mx.z)) + 4.0)
	for s in spawns:
		var p: Vector3 = s["position"]
		extent = maxf(extent, maxf(absf(p.x), absf(p.z)) + 4.0)
	return ceilf(extent)


func _format_toml(
	map_name: String,
	half_extent: float,
	obstacles: Array[Dictionary],
	spawns: Array[Dictionary]
) -> String:
	var lines := PackedStringArray()
	lines.append("# Exported by PopGun FPS Map Exporter")
	lines.append("name = \"%s\"" % map_name.replace("\\", "\\\\").replace("\"", "\\\""))
	lines.append("half_extent = %.3f" % half_extent)
	lines.append("")

	if obstacles.is_empty():
		lines.append("obstacles = []")
		lines.append("")
	else:
		for b in obstacles:
			var mn: Vector3 = b["min"]
			var mx: Vector3 = b["max"]
			lines.append("[[obstacles]]")
			lines.append("min = [%.4f, %.4f, %.4f]" % [mn.x, mn.y, mn.z])
			lines.append("max = [%.4f, %.4f, %.4f]" % [mx.x, mx.y, mx.z])
			lines.append("")

	for s in spawns:
		var p: Vector3 = s["position"]
		lines.append("[[spawns]]")
		lines.append("position = [%.4f, %.4f, %.4f]" % [p.x, p.y, p.z])
		lines.append("team = %d" % int(s["team"]))
		lines.append("")

	return "\n".join(lines)


func _on_export_pgmap_pressed() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		push_error("PopGun FPS Map Exporter: open a 3D map scene before exporting.")
		return

	if not is_instance_valid(_pgmap_dialog):
		_pgmap_dialog = EditorFileDialog.new()
		_pgmap_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		_pgmap_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_pgmap_dialog.title = MENU_LABEL_PGMAP
		_pgmap_dialog.filters = PackedStringArray(["*.pgmap ; PopGun 3D Map (.pgmap)"])
		_pgmap_dialog.file_selected.connect(_export_pgmap_to_path)
		EditorInterface.get_base_control().add_child(_pgmap_dialog)

	var default_name := root.name.to_snake_case()
	if default_name.is_empty():
		default_name = "arena"
	_pgmap_dialog.current_file = default_name + ".pgmap"
	_pgmap_dialog.popup_centered_ratio(0.55)


func _export_pgmap_to_path(path: String) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		push_error("PopGun FPS Map Exporter: no edited scene.")
		return

	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var spawn_positions := PackedVector3Array()
	var spawn_teams := PackedInt32Array()
	var warnings: PackedStringArray = []
	_collect_pgmap(root, root, vertices, indices, spawn_positions, spawn_teams, warnings)

	for w in warnings:
		push_warning("PopGun FPS Map Exporter: " + w)

	if spawn_positions.is_empty():
		push_error(
			"PopGun FPS Map Exporter: no spawn points found. Add Marker3D nodes to group "
			+ "'popgun_spawn' (DM/any), 'popgun_spawn_t1' (team 1), or 'popgun_spawn_t2' (team 2)."
		)
		return

	var map_name := root.name.to_snake_case()
	if map_name.is_empty():
		map_name = path.get_file().get_basename()

	var half_extent := _compute_pgmap_half_extent(root, vertices, spawn_positions)
	var bytes: PackedByteArray = PopgunClient.encode_pgmap(
		map_name,
		half_extent,
		vertices,
		indices,
		spawn_positions,
		spawn_teams
	)
	if bytes.is_empty():
		push_error("PopGun FPS Map Exporter: PopgunClient.encode_pgmap failed (check output log).")
		return

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PopGun FPS Map Exporter: cannot write '%s' (err=%d)." % [path, FileAccess.get_open_error()])
		return
	file.store_buffer(bytes)
	file.close()

	var content_hash: String = PopgunClient.hash_pgmap_bytes(bytes)
	print(
		"PopGun FPS Map Exporter: exported .pgmap '%s' (%d verts, %d tris, %d spawns, half_extent=%.1f, hash=%s) -> %s"
		% [map_name, vertices.size(), indices.size() / 3, spawn_positions.size(), half_extent, content_hash, path]
	)


func _collect_pgmap(
	node: Node,
	root: Node,
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	spawn_positions: PackedVector3Array,
	spawn_teams: PackedInt32Array,
	warnings: PackedStringArray
) -> void:
	if node is CollisionShape3D:
		var cs := node as CollisionShape3D
		if not cs.disabled and cs.shape != null:
			_append_shape_triangles(cs.shape, cs.global_transform, root.get_path_to(cs), vertices, indices, warnings)
	elif node is MeshInstance3D and node.is_in_group("popgun_collider"):
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			_append_mesh_triangles(mi.mesh, mi.global_transform, vertices, indices)
	elif node is Marker3D:
		var team := _spawn_team(node)
		if team >= 0:
			spawn_positions.append((node as Marker3D).global_position)
			spawn_teams.append(team)

	for child in node.get_children():
		_collect_pgmap(child, root, vertices, indices, spawn_positions, spawn_teams, warnings)


func _append_shape_triangles(
	shape: Shape3D,
	xform: Transform3D,
	node_path: NodePath,
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	warnings: PackedStringArray
) -> void:
	if shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = (shape as BoxShape3D).size
		_append_mesh_triangles(box, xform, vertices, indices)
	elif shape is ConcavePolygonShape3D:
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		_append_face_soup(faces, xform, vertices, indices)
	else:
		var debug_mesh := shape.get_debug_mesh()
		if debug_mesh != null:
			_append_mesh_triangles(debug_mesh, xform, vertices, indices)
		else:
			warnings.append("%s uses unsupported shape %s (skipped)." % [node_path, shape.get_class()])


func _append_mesh_triangles(
	mesh: Mesh,
	xform: Transform3D,
	vertices: PackedVector3Array,
	indices: PackedInt32Array
) -> void:
	var faces := mesh.get_faces()
	_append_face_soup(faces, xform, vertices, indices)


func _append_face_soup(
	faces: PackedVector3Array,
	xform: Transform3D,
	vertices: PackedVector3Array,
	indices: PackedInt32Array
) -> void:
	var tri_count := faces.size() / 3
	for i in range(tri_count):
		var base := vertices.size()
		vertices.append(xform * faces[i * 3])
		vertices.append(xform * faces[i * 3 + 1])
		vertices.append(xform * faces[i * 3 + 2])
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)


func _compute_pgmap_half_extent(
	root: Node,
	vertices: PackedVector3Array,
	spawn_positions: PackedVector3Array
) -> float:
	if root.has_meta("popgun_half_extent"):
		var meta_val := float(root.get_meta("popgun_half_extent"))
		if meta_val > 0.0:
			return meta_val

	var extent := 40.0
	for v in vertices:
		extent = maxf(extent, maxf(absf(v.x), absf(v.z)) + 4.0)
	for p in spawn_positions:
		extent = maxf(extent, maxf(absf(p.x), absf(p.z)) + 4.0)
	return ceilf(extent)

