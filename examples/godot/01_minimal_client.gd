extends Node3D
## Example 1: Minimal authoritative multiplayer client with custom meshes.
##
## Attach to a Node3D with a Camera3D and DirectionalLight3D.
## Sets `render_default_cubes = false` and renders replicated entities from `get_entities()`.

@export var server_addr := "127.0.0.1:7777"

var _client: PopgunClient
var _nodes: Dictionary = {} # entity_id (int) -> MeshInstance3D


func _ready() -> void:
	_client = PopgunClient.new()
	_client.auto_connect = false
	_client.render_default_cubes = false
	add_child(_client)
	_client.connect_to(server_addr)


func _process(delta: float) -> void:
	if not _client.is_connected_to_server():
		return

	var seen: Dictionary = {}
	for e in _client.get_entities():
		var id: int = int(e["id"])
		seen[id] = true
		var mesh_node: MeshInstance3D = _nodes.get(id)
		if mesh_node == null:
			mesh_node = _spawn_ship_mesh(bool(e["is_own"]), bool(e["is_bot"]))
			_nodes[id] = mesh_node
			add_child(mesh_node)
		var target := Vector3(float(e["x"]), 0.0, float(e["z"]))
		mesh_node.position = mesh_node.position.lerp(target, minf(1.0, delta * 18.0))
		mesh_node.visible = bool(e["alive"])

	for id in _nodes.keys():
		if not seen.has(id):
			_nodes[id].queue_free()
			_nodes.erase(id)


func _spawn_ship_mesh(is_own: bool, is_bot: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.2, 0.5, 1.8)
	var mat := StandardMaterial3D.new()
	if is_own:
		mat.albedo_color = Color(0.18, 0.95, 1.0)
	elif is_bot:
		mat.albedo_color = Color(1.0, 0.35, 0.75)
	else:
		mat.albedo_color = Color(1.0, 0.78, 0.25)
	box.material = mat
	mi.mesh = box
	return mi
