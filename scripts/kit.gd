class_name Kit
extends RefCounted
## Places the CC0 model packs (Kenney City Kit Suburban, KayKit City Builder / Furniture / Restaurant Bits).
## Pieces are collected per model and drawn as MultiMeshes, so hundreds of houses and trees cost a few draw calls.

const SUBURBAN := "res://assets/kit/suburban/%s.glb"
const CITY := "res://assets/kit/city/%s.gltf"
const FURNITURE := "res://assets/kit/furniture/%s.gltf"
const KITCHEN := "res://assets/kit/kitchen/%s.gltf"

static var _parts := {}      # path -> Array of {mesh, local}
static var _bounds := {}     # path -> AABB

var _items := {}             # path -> Array[Transform3D]


static func _load(path: String) -> Array:
	if _parts.has(path):
		return _parts[path]
	var out: Array = []
	var scene: PackedScene = load(path)
	if scene == null:
		push_warning("Missing model " + path)
		_parts[path] = out
		return out
	var inst: Node = scene.instantiate()
	var box := AABB()
	var first := true
	_collect(inst, Transform3D.IDENTITY, out)
	for part: Dictionary in out:
		var a: AABB = (part.local as Transform3D) * (part.mesh as Mesh).get_aabb()
		box = a if first else box.merge(a)
		first = false
	_bounds[path] = box
	inst.free()
	_parts[path] = out
	return out


static func _collect(node: Node, xf: Transform3D, out: Array) -> void:
	var here := xf
	if node is Node3D:
		here = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"mesh": (node as MeshInstance3D).mesh, "local": here})
	for child in node.get_children():
		_collect(child, here, out)


## The model's own bounding box (unscaled).
static func bounds(path: String) -> AABB:
	_load(path)
	return _bounds.get(path, AABB())


## Puts a model down. `at` is where the middle of its footprint (and its base) goes.
func put(path: String, at: Vector3, yaw := 0.0, scale_ := 1.0, centred := true) -> void:
	_load(path)
	var box: AABB = _bounds.get(path, AABB())
	var shift := Vector3.ZERO
	if centred:
		shift = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_), at) * Transform3D(Basis.IDENTITY, shift)
	if not _items.has(path):
		_items[path] = []
	(_items[path] as Array).append(xf)


func commit(parent: Node3D, shadows := true) -> void:
	for path: String in _items:
		var transforms: Array = _items[path]
		for part: Dictionary in _load(path):
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = part.mesh
			multi.instance_count = transforms.size()
			for i in transforms.size():
				multi.set_instance_transform(i, (transforms[i] as Transform3D) * (part.local as Transform3D))
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			if not shadows:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(node)
	_items.clear()


## One model as an ordinary node (for things that move or get removed: traffic, furniture in a room).
static func node(path: String, scale_ := 1.0, centred := true) -> Node3D:
	_load(path)
	var holder := Node3D.new()
	var box: AABB = _bounds.get(path, AABB())
	var shift := Vector3.ZERO
	if centred:
		shift = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	for part: Dictionary in _load(path):
		var mi := MeshInstance3D.new()
		mi.mesh = part.mesh
		mi.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_), shift * scale_) * (part.local as Transform3D)
		holder.add_child(mi)
	return holder
