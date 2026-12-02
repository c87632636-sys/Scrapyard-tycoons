class_name Scenery
extends RefCounted
## The things that stand about in the wasteland, built in code from the scanned textures.

static var _kept := {}


static func surface(diff: String, normal: String, scale_: float, tint := Color.WHITE) -> StandardMaterial3D:
	var key := "%s %.3f %s" % [diff, scale_, tint.to_html()]
	if not _kept.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_texture = load("res://assets/scene/" + diff)
		material.albedo_color = tint
		material.normal_enabled = true
		material.normal_texture = load("res://assets/scene/" + normal)
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE * scale_
		material.roughness = 0.93
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_kept[key] = material
	return _kept[key]


## A lumpy boulder about one metre in radius, flat-faced like broken stone.
static func rock(seed_: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 0.8
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 8
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var moved := PackedVector3Array()
	for p in points:
		var swell := 1.0 + noise.get_noise_3dv(p) * 0.75 + noise.get_noise_3dv(p * 3.1) * 0.22
		var q := p * swell
		q.y = maxf(q.y * 0.8, -0.35)
		moved.append(q)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in order:
		tool.add_vertex(moved[i])
	tool.generate_normals()
	return tool.commit()


## Many copies of one mesh drawn together.
static func many(parent: Node3D, mesh: Mesh, material: Material, places: Array, shadows := true) -> void:
	if places.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, places[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func sign_(parent: Node3D, words: String, at: Vector3, turn: float, size := 1.0, colour := Color(0.95, 0.9, 0.8)) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font = Ui.heading()
	label.font_size = 160
	label.pixel_size = 0.006 * size
	label.modulate = colour
	label.outline_size = 24
	label.outline_modulate = Color(0.06, 0.04, 0.03)
	label.position = at
	label.rotation.y = turn
	label.double_sided = true
	parent.add_child(label)
	return label


## A heap of stripped panels, pipes and engine blocks.
static func scrap_heap(rng: RandomNumberGenerator) -> Node3D:
	var node := Node3D.new()
	var s := Sculpt.new()
	var rust := Rides.paint(Color(0.34, 0.2, 0.12), 1.0, 0.35)
	var iron := Rides.paint(Color(0.2, 0.185, 0.17), 0.8, 0.65)
	var colour: Color = [Color(0.1, 0.4, 0.7), Color(0.8, 0.55, 0.06), Color(0.6, 0.1, 0.06), Color(0.3, 0.4, 0.3)][rng.randi() % 4]
	var faded := Rides.paint(colour, 0.85)
	for i in 16:
		var material: Material = [rust, rust, iron, faded][rng.randi() % 4]
		var spread := 1.5 - i * 0.07
		var at := Vector3(rng.randf_range(-spread, spread), 0.08 + i * 0.045, rng.randf_range(-spread, spread))
		var turn := Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6)))
		if i % 4 == 3:
			s.tube(material, [at, at + turn * Vector3(0.9, 0.1, 0.0), at + turn * Vector3(1.2, 0.6, 0.2)], 0.07, 7)
		elif i % 5 == 2:
			s.block(material, Vector3(0.5, 0.36, 0.62), at, turn, 0.08)
			s.disc(iron, at + turn * Vector3(0, 0.22, 0), turn * Vector3.UP, 0.16, 0.12, 12)
		else:
			s.block(material, Vector3(rng.randf_range(0.5, 1.3), 0.06, rng.randf_range(0.35, 0.9)), at, turn, 0.02)
	s.commit(node)
	for i in rng.randi_range(1, 2):
		var wheel := Rides.wheel(0.46, 0.32, 1.0, {"rubber": Rides.plain(Color(0.045, 0.038, 0.033), 0.96), "iron": iron,
				"black": Rides.plain(Color(0.015, 0.015, 0.015), 0.9), "steel": Rides.plain(Color(0.5, 0.47, 0.43), 0.34, 0.85)})
		wheel.position = Vector3(rng.randf_range(-1.4, 1.4), 0.3, rng.randf_range(-1.4, 1.4))
		wheel.rotation = Vector3(0.0, rng.randf() * TAU, rng.randf_range(0.9, 1.5))
		node.add_child(wheel)
	return node


## A watch tower with a gun on top. The returned dictionary's `head` turns to aim.
static func gun_tower(parent: Node3D, at: Vector2, colour: Color) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(at.x, 0.0, at.y)
	parent.add_child(node)
	var s := Sculpt.new()
	var iron := Rides.paint(Color(0.2, 0.185, 0.17), 0.8, 0.65)
	var paint := Rides.paint(colour, 0.55)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			s.tube(iron, [Vector3(x * 1.25, 0.0, z * 1.25), Vector3(x * 0.85, 4.1, z * 0.85)], 0.11, 8)
		s.tube(iron, [Vector3(x * 1.2, 0.5, -1.2), Vector3(x * 0.95, 3.0, 0.95)], 0.05, 6)
		s.tube(iron, [Vector3(-1.2, 0.5, x * 1.2), Vector3(0.95, 3.0, x * 0.95)], 0.05, 6)
	s.block(iron, Vector3(2.4, 0.18, 2.4), Vector3(0, 4.15, 0), Basis.IDENTITY, 0.04)
	for side: float in [-1.0, 1.0]:
		s.block(paint, Vector3(2.4, 0.62, 0.09), Vector3(0, 4.55, side * 1.16), Basis.IDENTITY, 0.025)
		s.block(paint, Vector3(0.09, 0.62, 2.4), Vector3(side * 1.16, 4.55, 0), Basis.IDENTITY, 0.025)
	s.commit(node)
	var head := Node3D.new()
	head.position = Vector3(0, 5.05, 0)
	node.add_child(head)
	var gun := Sculpt.new()
	gun.disc(iron, Vector3(0, -0.2, 0), Vector3.UP, 0.34, 0.5, 14)
	gun.block(iron, Vector3(0.5, 0.34, 0.8), Vector3(0, 0.16, 0), Basis.IDENTITY, 0.06)
	for x: float in [-0.14, 0.14]:
		gun.tube(Rides.plain(Color(0.055, 0.052, 0.05), 0.55, 0.55), [Vector3(x, 0.16, -0.3), Vector3(x, 0.16, -1.45)], 0.055, 8)
	gun.block(paint, Vector3(0.9, 0.5, 0.08), Vector3(0, 0.2, -0.46), Basis.IDENTITY, 0.02)
	gun.commit(head)
	return {"node": node, "head": head}


## The locomotive (index -1) or a cargo wagon, 8 m long and lying along the x axis.
static func rail_car(index: int) -> Dictionary:
	var node := Node3D.new()
	var s := Sculpt.new()
	var dark := Rides.plain(Color(0.05, 0.047, 0.045), 0.6, 0.5)
	var steel := Rides.paint(Color(0.2, 0.185, 0.17), 0.8, 0.65)
	var body := Rides.paint(Color(0.12, 0.2, 0.17) if index < 0 else Color(0.42, 0.14, 0.08), 0.7)
	var trim := Rides.paint(Color(0.75, 0.52, 0.08), 0.5)
	s.block(dark, Vector3(8.2, 0.34, 2.3), Vector3(0, 0.9, 0), Basis.IDENTITY, 0.06)
	var door: Node3D = null
	if index < 0:
		s.block(body, Vector3(4.6, 1.5, 1.7), Vector3(1.3, 1.85, 0), Basis.IDENTITY, 0.4)
		s.block(body, Vector3(2.5, 2.5, 2.3), Vector3(-2.4, 2.35, 0), Basis.IDENTITY, 0.18)
		s.block(dark, Vector3(2.54, 0.6, 1.9), Vector3(-2.4, 2.95, 0), Basis.IDENTITY, 0.05)
		s.block(trim, Vector3(4.65, 0.12, 1.76), Vector3(1.3, 1.5, 0), Basis.IDENTITY, 0.03)
		s.tube(steel, [Vector3(2.6, 2.5, 0), Vector3(2.6, 3.7, 0)], 0.3, 14)
		s.disc(dark, Vector3(2.6, 3.72, 0), Vector3.UP, 0.24, 0.06, 14)
		s.disc(Rides.plain(Color(1.0, 0.9, 0.6), 0.2, 0.0, 2.0), Vector3(3.65, 1.95, 0), Vector3.RIGHT, 0.2, 0.1, 14)
		for i in 5:
			s.tube(steel, [Vector3(4.15, 0.75, -1.1 + i * 0.55), Vector3(4.75, 0.2, -0.7 + i * 0.35)], 0.07, 7)
	else:
		s.block(body, Vector3(7.8, 2.1, 2.4), Vector3(0, 2.1, 0), Basis.IDENTITY, 0.08)
		s.block(steel, Vector3(7.95, 0.16, 2.55), Vector3(0, 3.2, 0), Basis.IDENTITY, 0.05)
		for k in 13:
			for side: float in [-1.0, 1.0]:
				s.block(body, Vector3(0.1, 2.05, 0.07), Vector3(-3.6 + k * 0.6, 2.1, side * 1.22), Basis.IDENTITY, 0.02)
		door = Node3D.new()
		node.add_child(door)
		var panels := Sculpt.new()
		for side: float in [-1.0, 1.0]:
			panels.block(trim, Vector3(2.2, 1.85, 0.1), Vector3(0, 2.0, side * 1.29), Basis.IDENTITY, 0.025)
			panels.block(dark, Vector3(0.14, 0.4, 0.08), Vector3(0.7, 1.9, side * 1.37), Basis.IDENTITY, 0.02)
		panels.commit(door)
	for x: float in [-3.0, -1.9, 1.9, 3.0]:
		for z: float in [-0.7, 0.7]:
			s.disc(dark, Vector3(x, 0.62, z), Vector3.BACK, 0.46, 0.16, 18)
			s.disc(steel, Vector3(x, 0.62, z * 1.14), Vector3.BACK, 0.14, 0.1, 10)
	s.commit(node)
	var head: Node3D = null
	if index >= 0:
		head = Node3D.new()
		head.position = Vector3(-2.4, 3.55, 0)
		node.add_child(head)
		var gun := Sculpt.new()
		gun.disc(steel, Vector3(0, -0.15, 0), Vector3.UP, 0.3, 0.25, 12)
		gun.block(steel, Vector3(0.36, 0.26, 0.55), Vector3(0, 0.08, 0), Basis.IDENTITY, 0.05)
		gun.tube(dark, [Vector3(0, 0.08, -0.2), Vector3(0, 0.08, -1.1)], 0.05, 8)
		gun.commit(head)
	return {"node": node, "door": door, "head": head}
