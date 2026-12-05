class_name Batch
extends RefCounted
## Merges many low-poly pieces into one mesh per colour, so a whole city costs a few dozen draw calls.

var _tools := {}   # colour html -> SurfaceTool
var _colours := {}
var _texs := {}
## The surface texture for pieces added from now on ("" for plain colour).
var tex := ""


func add(mesh: Mesh, at: Transform3D, colour: Color) -> void:
	var key := colour.to_html(true) + tex
	if not _tools.has(key):
		_texs[key] = tex
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
		_colours[key] = colour
	var tool: SurfaceTool = _tools[key]
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var normal_basis := at.basis.inverse().transposed()
	for i in verts.size():
		tool.set_normal((normal_basis * norms[i]).normalized())
		tool.add_vertex(at * verts[i])


func box(size: Vector3, centre: Vector3, colour: Color, turn := 0.0) -> void:
	add(LP.box_mesh(size), Transform3D(Basis(Vector3.UP, turn), centre), colour)


## A pyramid or tapered prism: `sides` 4 with a turn of PI/4 gives a square roof; squash it with `scale_`.
func prism(sides: int, bottom: float, top: float, height: float, centre: Vector3, colour: Color, turn := 0.0, scale_ := Vector3.ONE) -> void:
	add(LP.prism_mesh(sides, bottom, top, height), Transform3D(Basis(Vector3.UP, turn).scaled(scale_), centre), colour)


func ball(radius: float, centre: Vector3, colour: Color, scale_ := Vector3.ONE) -> void:
	add(LP.ball_mesh(radius), Transform3D(Basis().scaled(scale_), centre), colour)


## A gabled roof: a triangular prism along z (or x if turned).
func gable(width: float, depth: float, rise: float, base_y: float, centre_xz: Vector2, colour: Color, along_x := false) -> void:
	var mesh := _gable_mesh(width, depth, rise)
	var at := Transform3D(Basis(Vector3.UP, PI * 0.5 if along_x else 0.0), Vector3(centre_xz.x, base_y, centre_xz.y))
	add(mesh, at, colour)


static func _gable_mesh(width: float, depth: float, rise: float) -> ArrayMesh:
	var key := "gable %.2f %.2f %.2f" % [width, depth, rise]
	if not LP._meshes.has(key):
		var w := width * 0.5
		var d := depth * 0.5
		var a := Vector3(-w, 0, -d)
		var b := Vector3(w, 0, -d)
		var c := Vector3(0, rise, -d)
		var e := Vector3(-w, 0, d)
		var f := Vector3(w, 0, d)
		var g := Vector3(0, rise, d)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		LP._tri(tool, a, c, b)
		LP._tri(tool, e, f, g)
		for quad: Array in [[a, e, g, c], [b, c, g, f], [a, b, f, e]]:
			LP._tri(tool, quad[0], quad[1], quad[2])
			LP._tri(tool, quad[0], quad[2], quad[3])
		LP._meshes[key] = tool.commit()
	return LP._meshes[key]


func commit(parent: Node3D, shadows := true) -> void:
	for key: String in _tools:
		var node := MeshInstance3D.new()
		node.mesh = (_tools[key] as SurfaceTool).commit()
		node.material_override = LP.mat(_colours[key], 0.0, 0.9, _texs.get(key, ""))
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	_tools.clear()
