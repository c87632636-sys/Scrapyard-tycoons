class_name LP
extends RefCounted
## The low-poly toolbox: flat-shaded boxes, prisms, cones and rocks in plain colours. Every face has its own
## normal, so the model looks cut from paper. Materials are shared by colour.

static var _mats := {}
static var _meshes := {}


## How many metres one tile of each surface texture covers.
const TEX_SIZE := {"brick": 4.0, "plaster": 3.0, "roof": 3.0, "asphalt": 6.0, "concrete": 4.0, "grass": 5.0, "wood": 2.5, "tiles": 1.6, "rough": 3.0, "ph_sand": 4.0, "ph_gsand": 7.0, "ph_iron": 3.0, "ph_rust": 3.0}


## Flat clean colours are the house style; set true to put the generated surface textures back.
static var textured := false


## Real CC0 PBR scans (ambientCG): name -> [folder set, metres per tile].
const PBR := {"pbr_floor": ["WoodFloor010", 2.2], "pbr_tile": ["Marble001", 1.6], "pbr_brick": ["Bricks012", 3.0], "pbr_road": ["Asphalt009", 5.0],
		"pbr_pave": ["PavingStones014", 3.0], "pbr_roof": ["RoofingTiles011A", 3.0], "pbr_plaster": ["Plaster003", 2.5], "pbr_lawn": ["Grass005", 4.0],
		"pbr_carpet": ["Carpet012", 2.0], "pbr_concrete": ["Concrete012", 3.0]}


static func mat(colour: Color, glow := 0.0, rough := 0.9, tex_ := "") -> StandardMaterial3D:
	var tex := tex_ if (textured or tex_.begins_with("ph_") or tex_.begins_with("pbr_")) else ""
	var key := "%s %.2f %.2f %s" % [colour.to_html(true), glow, rough, tex]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = rough
		if tex != "":
			if tex.begins_with("pbr_"):
				var set_: String = PBR[tex][0]
				var base := "res://assets/tex/%s_1K-PNG_" % set_
				m.albedo_texture = load(base + "Color.ktx2")
				m.normal_enabled = true
				m.normal_texture = load(base + "NormalGL.ktx2")
				m.normal_scale = 0.8
				m.albedo_color = colour.lerp(Color.WHITE, 0.3 if tex == "pbr_plaster" else 0.7)
			elif tex.begins_with("ph_"):      # Poly Haven scans shipped with the project
				m.albedo_texture = load("res://assets/scene/%s_diff.jpg" % tex.trim_prefix("ph_"))
				m.normal_enabled = true
				m.normal_texture = load("res://assets/scene/%s_nor.jpg" % tex.trim_prefix("ph_"))
				m.normal_scale = 1.0
			else:
				m.albedo_texture = load("res://assets/tex/%s.png" % tex)
				m.normal_enabled = true
				m.normal_texture = load("res://assets/tex/%s_n.png" % tex)
				m.normal_scale = 0.3
			m.roughness = 1.0
			m.metallic_specular = 0.05
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE / float(PBR[tex][1] if tex.begins_with("pbr_") else TEX_SIZE.get(tex, 3.0))
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.metallic_specular = 0.25
		if colour.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = colour
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


## Adds one flat-shaded piece. `mesh` is any ArrayMesh from this class.
static func piece(parent: Node3D, mesh: Mesh, colour: Color, at := Vector3.ZERO, turn := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat(colour, glow)
	node.position = at
	node.rotation = turn
	parent.add_child(node)
	return node


static func box_mesh(size: Vector3) -> ArrayMesh:
	var key := "box %s" % size
	if not _meshes.has(key):
		var h := size * 0.5
		var v := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
				Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
		var faces := [[4, 5, 6, 7], [1, 0, 3, 2], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2], [0, 1, 5, 4]]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f: Array in faces:
			_tri(tool, v[f[0]], v[f[1]], v[f[2]])
			_tri(tool, v[f[0]], v[f[2]], v[f[3]])
		_meshes[key] = tool.commit()
	return _meshes[key]


static func box(parent: Node3D, size: Vector3, colour: Color, at := Vector3.ZERO, turn := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	return piece(parent, box_mesh(size), colour, at, turn, glow)


## A prism with `sides` sides standing on the y axis; `top` < `bottom` gives a cone-ish taper.
static func prism_mesh(sides: int, bottom: float, top: float, height: float) -> ArrayMesh:
	var key := "prism %d %.3f %.3f %.3f" % [sides, bottom, top, height]
	if not _meshes.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var h := height * 0.5
		var low: Array[Vector3] = []
		var high: Array[Vector3] = []
		for i in sides:
			var a := TAU * i / sides
			low.append(Vector3(cos(a) * bottom, -h, sin(a) * bottom))
			high.append(Vector3(cos(a) * top, h, sin(a) * top))
		for i in sides:
			var j := (i + 1) % sides
			_tri(tool, low[j], low[i], high[i])
			if top > 0.0001:
				_tri(tool, low[j], high[i], high[j])
			if bottom > 0.0001:
				_tri(tool, Vector3(0, -h, 0), low[j], low[i])
			if top > 0.0001:
				_tri(tool, Vector3(0, h, 0), high[i], high[j])
		_meshes[key] = tool.commit()
	return _meshes[key]


static func prism(parent: Node3D, sides: int, bottom: float, top: float, height: float, colour: Color, at := Vector3.ZERO,
		turn := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	return piece(parent, prism_mesh(sides, bottom, top, height), colour, at, turn, glow)


## A faceted ball: a few rings of a few sides.
static func ball_mesh(radius: float, sides := 7, rings := 4) -> ArrayMesh:
	var key := "ball %.3f %d %d" % [radius, sides, rings]
	if not _meshes.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var grid: Array = []
		for r in rings + 1:
			var phi := PI * r / rings
			var row: Array[Vector3] = []
			for s in sides:
				var a := TAU * s / sides + (0.0 if r % 2 == 0 else PI / sides)
				row.append(Vector3(cos(a) * sin(phi), cos(phi), sin(a) * sin(phi)) * radius)
			grid.append(row)
		for r in rings:
			for s in sides:
				var t := (s + 1) % sides
				var a: Vector3 = grid[r][s]
				var b: Vector3 = grid[r][t]
				var c: Vector3 = grid[r + 1][s]
				var d: Vector3 = grid[r + 1][t]
				if r > 0:
					_tri(tool, a, c, b)
				if r < rings - 1:
					_tri(tool, b, c, d)
		_meshes[key] = tool.commit()
	return _meshes[key]


static func ball(parent: Node3D, radius: float, colour: Color, at := Vector3.ZERO, squash := Vector3.ONE, sides := 7, rings := 4) -> MeshInstance3D:
	var node := piece(parent, ball_mesh(radius, sides, rings), colour, at)
	node.scale = squash
	return node


## A tree: a faceted trunk and two stacked cones.
static func tree(parent: Node3D, at: Vector3, size: float, leaf: Color) -> Node3D:
	var root := Node3D.new()
	root.position = at
	parent.add_child(root)
	prism(root, 5, 0.18 * size, 0.14 * size, 1.2 * size, Color(0.4, 0.26, 0.15), Vector3(0, 0.6 * size, 0))
	prism(root, 6, 1.1 * size, 0.0, 1.6 * size, leaf, Vector3(0, 1.8 * size, 0))
	prism(root, 6, 0.8 * size, 0.0, 1.3 * size, leaf.lightened(0.1), Vector3(0, 2.7 * size, 0))
	return root


static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	for p: Vector3 in [a, b, c]:
		tool.set_normal(n)
		tool.add_vertex(p)
