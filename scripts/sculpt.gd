class_name Sculpt
extends RefCounted
## Small mesh builder for shaped metal: extruded side profiles with chamfered edges, bent tube,
## and parts turned on a lathe. Pieces sharing a material are merged into one mesh.

var _tools := {}   # material -> SurfaceTool


## Adds the finished meshes under `parent`.
func commit(parent: Node3D) -> void:
	for material: Material in _tools:
		var instance := MeshInstance3D.new()
		instance.mesh = (_tools[material] as SurfaceTool).commit()
		instance.material_override = material
		parent.add_child(instance)
	_tools.clear()


func _tool(material: Material) -> SurfaceTool:
	if not _tools.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[material] = tool
	return _tools[material]


## One triangle, wound so that it faces the way its normals point.
func tri(material: Material, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb := Vector3.ZERO,
		nc := Vector3.ZERO) -> void:
	if nb == Vector3.ZERO:
		nb = na
		nc = na
	if (c - a).cross(b - a).dot(na + nb + nc) < 0.0:
		var p := b
		b = c
		c = p
		var n := nb
		nb = nc
		nc = n
	var tool := _tool(material)
	for corner: Array in [[a, na], [b, nb], [c, nc]]:
		tool.set_normal(corner[1])
		tool.add_vertex(corner[0])


func quad(material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	var normal := (c - a).cross(d - b).normalized()
	if normal.dot(outward) < 0.0:
		normal = -normal
	tri(material, a, b, c, normal)
	tri(material, a, c, d, normal)


## A side silhouette (points are Vector2(z, y)) pushed out across the vehicle, with bevelled edges.
func slab(material: Material, outline: Array, left: float, right: float, bevel := 0.04) -> void:
	var points := PackedVector2Array(outline)
	var area := 0.0
	for i in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	if area < 0.0:
		points.reverse()
	var count := points.size()
	var inset := PackedVector2Array()
	var normals: Array[Vector2] = []
	for i in count:
		var edge := points[(i + 1) % count] - points[i]
		normals.append(Vector2(edge.y, -edge.x).normalized())
	for i in count:
		var before := normals[(i - 1 + count) % count]
		var after := normals[i]
		var miter := (before + after) / maxf(1.0 + before.dot(after), 0.4)
		inset.append(points[i] - miter * bevel)
	var faces := Geometry2D.triangulate_polygon(inset)
	if faces.is_empty():
		inset = points
		faces = Geometry2D.triangulate_polygon(points)
	var at := func(p: Vector2, x: float) -> Vector3: return Vector3(x, p.y, p.x)
	for end: Array in [[left, -1.0], [right, 1.0]]:
		var x: float = end[0]
		var way := Vector3(end[1], 0, 0)
		for i in range(0, faces.size(), 3):
			tri(material, at.call(inset[faces[i]], x), at.call(inset[faces[i + 1]], x), at.call(inset[faces[i + 2]], x), way)
		var inner_x: float = x - end[1] * bevel
		for i in count:
			var j := (i + 1) % count
			var out := Vector3(0, normals[i].y, normals[i].x)
			quad(material, at.call(inset[i], x), at.call(inset[j], x), at.call(points[j], inner_x),
					at.call(points[i], inner_x), way + out)
	for i in count:
		var j := (i + 1) % count
		quad(material, at.call(points[i], left + bevel), at.call(points[j], left + bevel),
				at.call(points[j], right - bevel), at.call(points[i], right - bevel), Vector3(0, normals[i].y, normals[i].x))


## A box with all its edges knocked off.
func block(material: Material, size: Vector3, at: Vector3, turn := Basis.IDENTITY, bevel := 0.03) -> void:
	bevel = minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.3)
	var half := size * 0.5
	var inner := half - Vector3.ONE * bevel
	var place := Transform3D(turn, at)
	# six faces
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var corners: Array[Vector3] = []
			for pair: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var p := Vector3.ZERO
				p[axis] = half[axis] * side
				p[u] = inner[u] * pair[0]
				p[v] = inner[v] * pair[1]
				corners.append(place * p)
			var n := Vector3.ZERO
			n[axis] = side
			quad(material, corners[0], corners[1], corners[2], corners[3], turn * n)
	# twelve edges
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				var corners: Array[Vector3] = []
				for step: Array in [[-1, true], [1, true], [1, false], [-1, false]]:
					var p := Vector3.ZERO
					p[axis] = inner[axis] * step[0]
					p[u] = (half[u] if step[1] else inner[u]) * su
					p[v] = (inner[v] if step[1] else half[v]) * sv
					corners.append(place * p)
				var n := Vector3.ZERO
				n[u] = su
				n[v] = sv
				quad(material, corners[0], corners[1], corners[2], corners[3], turn * n)
	# eight corners
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var s := Vector3(sx, sy, sz)
				var a := place * (Vector3(half.x, inner.y, inner.z) * s)
				var b := place * (Vector3(inner.x, half.y, inner.z) * s)
				var c := place * (Vector3(inner.x, inner.y, half.z) * s)
				tri(material, a, b, c, (turn * s).normalized())


## Round bar through the points, with the corners bent smoothly.
func tube(material: Material, path: Array, radius: float, sides := 8, fillet := 0.12) -> void:
	var points: Array[Vector3] = [path[0]]
	for i in range(1, path.size() - 1):
		var here: Vector3 = path[i]
		var before: Vector3 = path[i - 1]
		var after: Vector3 = path[i + 1]
		var a := here + (before - here).limit_length(minf(fillet, before.distance_to(here) * 0.45))
		var b := here + (after - here).limit_length(minf(fillet, after.distance_to(here) * 0.45))
		for k in 6:
			var t := k / 5.0
			points.append(a.lerp(here, t).lerp(here.lerp(b, t), t))
	points.append(path[-1])
	var rings: Array = []
	var side := Vector3.ZERO
	for i in points.size():
		var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - along * side.dot(along)).normalized()
		var other := along.cross(side)
		var ring: Array = []
		for k in sides:
			var angle := TAU * k / sides
			var normal := side * cos(angle) + other * sin(angle)
			ring.append([points[i] + normal * radius, normal])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in sides:
			var n := (k + 1) % sides
			var a: Array = rings[i][k]
			var b: Array = rings[i][n]
			var c: Array = rings[i + 1][n]
			var d: Array = rings[i + 1][k]
			tri(material, a[0], b[0], c[0], a[1], b[1], c[1])
			tri(material, a[0], c[0], d[0], a[1], c[1], d[1])
	for end: Array in [[0, points[0] - points[1]], [rings.size() - 1, points[-1] - points[-2]]]:
		var centre: Vector3 = points[0] if end[0] == 0 else points[-1]
		for k in sides:
			tri(material, centre, rings[end[0]][k][0], rings[end[0]][(k + 1) % sides][0], (end[1] as Vector3).normalized())


## A shape spun about an axis. `profile` points are Vector2(distance along the axis, radius), listed so
## that the outside is on the left as you walk them (from the inner side, over the top, to the far side).
func lathe(material: Material, profile: Array, centre: Vector3, axis := Vector3.RIGHT, segments := 28) -> void:
	var forward := axis.normalized()
	var u := forward.cross(Vector3.UP if absf(forward.y) < 0.9 else Vector3.FORWARD).normalized()
	var v := forward.cross(u)
	for i in profile.size() - 1:
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[i + 1]
		var edge := q - p
		var flat := Vector2(-edge.y, edge.x).normalized()
		for s in segments:
			var corners: Array = []
			for step: int in [s, s + 1]:
				var angle := TAU * step / segments
				var radial := u * cos(angle) + v * sin(angle)
				var normal := forward * flat.x + radial * flat.y
				corners.append([centre + forward * p.x + radial * p.y, centre + forward * q.x + radial * q.y, normal])
			var a: Array = corners[0]
			var b: Array = corners[1]
			if p.y > 0.0001:
				tri(material, a[0], b[0], b[1], a[2], b[2], b[2])
			if q.y > 0.0001:
				tri(material, a[0], b[1], a[1], a[2], b[2], a[2])


func disc(material: Material, centre: Vector3, axis: Vector3, radius: float, thick: float, segments := 16) -> void:
	var h := thick * 0.5
	lathe(material, [Vector2(-h, 0.0), Vector2(-h, radius), Vector2(h, radius), Vector2(h, 0.0)], centre, axis, segments)
