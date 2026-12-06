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
	_suburban = path.contains("/suburban/")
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
		_grade((node as MeshInstance3D).mesh)
		out.append({"mesh": (node as MeshInstance3D).mesh, "local": here})
	for child in node.get_children():
		_collect(child, here, out)


static var _suburban := false
static var _graded := {}      # texture/material ids already toned down
const SATURATION := 1.05


## Tones the packs' candy palette towards natural colours: less saturation, a touch darker, matte surfaces.
static func _grade(mesh: Mesh) -> void:
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as BaseMaterial3D
		if m == null or _graded.has(m.get_instance_id()):
			continue
		_graded[m.get_instance_id()] = true
		var copy := m.duplicate() as BaseMaterial3D
		copy.roughness = 0.88
		copy.metallic = 0.0
		copy.metallic_specular = 0.25
		var tex := copy.albedo_texture
		if tex != null:
			var img := tex.get_image()
			if img != null:
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGBA8)
				for y in img.get_height():
					for x in img.get_width():
						var c := img.get_pixel(x, y)
						var l := c.get_luminance()
						c = Color(lerpf(l, c.r, SATURATION), lerpf(l, c.g, SATURATION), lerpf(l, c.b, SATURATION), c.a)
						img.set_pixel(x, y, c.darkened(0.1))
				copy.albedo_texture = ImageTexture.create_from_image(img)
		else:
			var c := copy.albedo_color
			if _suburban:
				c = _real_house_colour(c)
			var l := c.get_luminance()
			copy.albedo_color = Color(lerpf(l, c.r, SATURATION), lerpf(l, c.g, SATURATION), lerpf(l, c.b, SATURATION), c.a).darkened(0.1)
		_graded[copy.get_instance_id()] = true
		mesh.surface_set_material(i, copy)


## Kenney's houses come in pastel pink and mint; swap those for brick and slate so the street reads as a real one.
static func _real_house_colour(c: Color) -> Color:
	if c.s > 0.12 or c.get_luminance() < 0.7:
		if c.h > 0.35 and c.h < 0.6 and c.v > 0.7:      # mint / pale blue roofs and trim -> slate
			return Color(0.32, 0.3, 0.32)
		if (c.h < 0.08 or c.h > 0.93) and c.v > 0.8:     # pink walls -> brick
			return Color(0.62, 0.34, 0.26)
	if c.v > 0.93 and c.s < 0.15:                         # white trim -> cream
		return Color(0.9, 0.87, 0.8)
	return c


## The model's own bounding box (unscaled).
static func bounds(path: String) -> AABB:
	_load(path)
	return _bounds.get(path, AABB())


## Puts a model down. `at` is where the middle of its footprint (and its base) goes.
## Returns the index of the instance, so it can be hidden and shown again with `set_shown`.
func put(path: String, at: Vector3, yaw := 0.0, scale_ := 1.0, centred := true) -> int:
	_load(path)
	var box: AABB = _bounds.get(path, AABB())
	var shift := Vector3.ZERO
	if centred:
		shift = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_), at) * Transform3D(Basis.IDENTITY, shift)
	if not _items.has(path):
		_items[path] = []
	(_items[path] as Array).append(xf)
	return (_items[path] as Array).size() - 1


var _live := {}      # path -> Array of {multi, local, xfs}


func commit(parent: Node3D, shadows := true) -> void:
	for path: String in _items:
		var transforms: Array = _items[path]
		_live[path] = []
		for part: Dictionary in _load(path):
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = part.mesh
			multi.instance_count = transforms.size()
			for i in transforms.size():
				multi.set_instance_transform(i, (transforms[i] as Transform3D) * (part.local as Transform3D))
			(_live[path] as Array).append({"multi": multi, "local": part.local, "xfs": transforms.duplicate()})
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			if not shadows:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(node)
	_items.clear()


## Hides or shows one placed model (a house a plumber is standing inside, say).
func set_shown(path: String, index: int, shown: bool) -> void:
	for part: Dictionary in _live.get(path, []):
		var multi: MultiMesh = part.multi
		if index >= multi.instance_count:
			continue
		if shown:
			multi.set_instance_transform(index, ((part.xfs as Array)[index] as Transform3D) * (part.local as Transform3D))
		else:
			multi.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))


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
