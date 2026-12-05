class_name City
extends RefCounted
## The town: a grid of 60 m blocks with 14 m streets, ringed by hills. Houses, shops and flats stand round
## the edge of each block and every one of them could have a leak. Built once from a seed, so every player
## in a game makes the identical town without sending any of it over the network.

const BLOCK := 60.0
const ROAD := 14.0
const CELL := BLOCK + ROAD
const HALF := 3                      # blocks run from -3 to +3 in each direction
const STREETS := ["Maple", "Oak", "Cedar", "Elm", "Pine", "Birch", "Willow", "Ash"]
const AVENUES := ["First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth"]
const WALLS := [Color(0.93, 0.85, 0.7), Color(0.85, 0.6, 0.5), Color(0.7, 0.8, 0.85), Color(0.9, 0.9, 0.78), Color(0.75, 0.85, 0.7),
		Color(0.95, 0.75, 0.55), Color(0.8, 0.75, 0.9), Color(0.9, 0.7, 0.75)]
const ROOFS := [Color(0.65, 0.25, 0.2), Color(0.35, 0.3, 0.4), Color(0.45, 0.3, 0.2), Color(0.25, 0.4, 0.35), Color(0.55, 0.2, 0.15)]

var seed_ := 1
var solids := Solids.new()                   # everything solid at ground level
var addresses: Array = []                    # {id, name, door: Vector3, face: Vector3, kind, block}
var depot := Vector3.ZERO                    # where the crew van lives
var depot_door := Vector3.ZERO
var shop_door := Vector3.ZERO
var shop_pos := Vector3.ZERO
var parking: Array[Vector3] = []
var root: Node3D
var _rng := RandomNumberGenerator.new()


static func extent() -> float:
	return HALF * CELL + BLOCK * 0.5 + ROAD


## The x or z of the middle of the street after block i (i from -HALF-1 to HALF).
static func street_at(i: int) -> float:
	return i * CELL + CELL * 0.5


func build(parent: Node3D, new_seed: int) -> void:
	seed_ = new_seed
	_rng.seed = new_seed
	root = Node3D.new()
	root.name = "City"
	parent.add_child(root)
	var walls := Batch.new()
	var roofs := Batch.new()
	var detail := Batch.new()
	var ground := Batch.new()
	_ground(ground)
	for bx in range(-HALF, HALF + 1):
		for bz in range(-HALF, HALF + 1):
			_block(Vector2i(bx, bz), walls, roofs, detail)
	_scenery(detail)
	ground.commit(root, false)
	walls.commit(root)
	roofs.commit(root)
	detail.commit(root)


# ------------------------------------------------------------------ the ground

func _ground(b: Batch) -> void:
	var size := extent() * 2.0 + 400.0
	b.tex = "grass"
	b.box(Vector3(size, 0.2, size), Vector3(0, -0.1, 0), Color(0.62, 0.78, 0.5))
	var reach := (HALF + 1) * CELL + 20.0
	for i in range(-HALF - 1, HALF + 1):
		var at := street_at(i)
		b.tex = "asphalt"
		b.box(Vector3(ROAD, 0.06, reach * 2.0), Vector3(at, 0.03, 0), Color(0.42, 0.43, 0.46))
		b.box(Vector3(reach * 2.0, 0.06, ROAD), Vector3(0, 0.035, at), Color(0.42, 0.43, 0.46))
		b.tex = ""
		# lane lines, in dashes
		var d := -reach
		while d < reach:
			b.box(Vector3(0.25, 0.02, 3.0), Vector3(at, 0.07, d), Color(0.95, 0.85, 0.35))
			b.box(Vector3(3.0, 0.02, 0.25), Vector3(d, 0.075, at), Color(0.95, 0.85, 0.35))
			d += 8.0
	# the pavement round each block, a step up
	b.tex = "concrete"
	for bx in range(-HALF, HALF + 1):
		for bz in range(-HALF, HALF + 1):
			b.box(Vector3(BLOCK, 0.14, BLOCK), Vector3(bx * CELL, 0.07, bz * CELL), Color(0.8, 0.8, 0.78))
	b.tex = ""


# ------------------------------------------------------------------ one block

func _block(cell: Vector2i, walls: Batch, roofs: Batch, detail: Batch) -> void:
	var centre := Vector3(cell.x * CELL, 0, cell.y * CELL)
	if cell == Vector2i(0, 0):
		_depot(centre, walls, roofs, detail)
		return
	if cell == Vector2i(1, 0):
		_hardware(centre, walls, roofs, detail)
		return
	if (cell.x + cell.y * 3) % 7 == 2 and absi(cell.x) + absi(cell.y) > 2:
		_park(centre, detail)
		return
	# eight lots round the edge; the middle is a back yard of trees
	var lot := 18.0
	var offsets := [Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0)]
	for k in offsets.size():
		var o: Vector2 = offsets[k]
		var at := centre + Vector3(o.x * 20.0, 0, o.y * 20.0)
		# which way the front faces: the nearest street side
		var face := Vector3.ZERO
		if absf(o.y) > absf(o.x) or (absf(o.y) == absf(o.x) and (cell.x + cell.y + k) % 2 == 0):
			face = Vector3(0, 0, o.y)
		else:
			face = Vector3(o.x, 0, 0)
		var kind: String = ["house", "house", "shop", "flat", "house", "flat", "shop", "house"][(cell.x * 5 + cell.y * 3 + k + seed_) % 8]
		_building(kind, at, face, lot, walls, roofs, detail, cell, k)
	for i in 3:
		var p := centre + Vector3(_rng.randf_range(-7, 7), 0, _rng.randf_range(-7, 7))
		_tree(detail, p, _rng.randf_range(0.9, 1.5))


func _building(kind: String, at: Vector3, face: Vector3, lot: float, walls: Batch, roofs: Batch, detail: Batch, cell: Vector2i, k: int) -> void:
	var wall: Color = WALLS[_rng.randi() % WALLS.size()]
	var roof: Color = ROOFS[_rng.randi() % ROOFS.size()]
	var right := Vector3(-face.z, 0, face.x)
	var w := 12.0
	var d := 12.0
	var h := 5.0
	match kind:
		"house":
			w = _rng.randf_range(10.0, 13.0)
			d = _rng.randf_range(10.0, 12.0)
			h = _rng.randf_range(4.2, 6.5)
		"shop":
			w = 14.5
			d = 13.0
			h = 4.8
		"flat":
			w = 13.0
			d = 13.0
			h = _rng.randf_range(10.0, 17.0)
	var turn := atan2(face.x, face.z)       # the yaw that points the local +z at `face`
	var local := func(p: Vector3) -> Vector3: return at + Vector3(p.x, 0, p.z).rotated(Vector3.UP, turn) + Vector3(0, p.y, 0)
	# the body, and a plinth
	walls.tex = "brick" if (k + cell.x * 3 + cell.y * 5) % 3 == 0 else "plaster"
	if walls.tex == "brick":
		wall = Color(0.78, 0.45, 0.36).lerp(wall, 0.25)
	walls.box(Vector3(w, h, d), local.call(Vector3(0, h * 0.5 + 0.14, 0)), wall, turn)
	walls.box(Vector3(w + 0.3, 0.5, d + 0.3), local.call(Vector3(0, 0.4, 0)), wall.darkened(0.2), turn)
	walls.tex = ""
	if kind == "house":
		var rise := w * 0.32
		var base := Transform3D(Basis(Vector3.UP, turn), local.call(Vector3(0, h + 0.14, 0)))
		roofs.tex = "roof"
		roofs.add(Batch._gable_mesh(w + 1.2, d + 1.2, rise), base, roof)
		roofs.tex = ""
		detail.box(Vector3(1.0, 2.4, 1.0), local.call(Vector3(w * 0.25, h + rise * 0.6, -d * 0.2)), Color(0.55, 0.3, 0.25), turn)
	elif kind == "shop":
		roofs.box(Vector3(w + 0.6, 0.5, d + 0.6), local.call(Vector3(0, h + 0.4, 0)), roof.darkened(0.3), turn)
		# an awning over the shop window
		var awning_colour: Color = [Color(0.9, 0.25, 0.25), Color(0.2, 0.55, 0.85), Color(0.25, 0.7, 0.4)][(cell.x + cell.y + k + 9) % 3]
		detail.box(Vector3(w * 0.9, 0.2, 2.2), local.call(Vector3(0, 3.0, d * 0.5 + 1.0)), awning_colour, turn)
	else:
		roofs.box(Vector3(w + 0.4, 0.5, d + 0.4), local.call(Vector3(0, h + 0.4, 0)), Color(0.4, 0.4, 0.42), turn)
		detail.box(Vector3(2.5, 1.8, 2.5), local.call(Vector3(w * 0.25, h + 1.4, 0)), Color(0.6, 0.6, 0.62), turn)
	# windows in rows across the front and sides
	var floors := maxi(1, int(h / 3.2))
	var glass := Color(0.55, 0.78, 0.9)
	for f in floors:
		var y := 2.3 + f * 3.2 if kind != "shop" else 2.4
		if y > h - 0.8:
			continue
		var columns := int(w / 3.6)
		for c in columns:
			var x := (c - (columns - 1) * 0.5) * 3.4
			if f == 0 and absf(x) < 1.8 and kind != "shop":
				continue
			var big := kind == "shop" and f == 0
			detail.box(Vector3(2.0 if not big else 3.0, 1.4 if not big else 1.8, 0.2), local.call(Vector3(x * (1.0 if not big else 1.3), y, d * 0.5 + 0.02)), glass, turn)
		for side: float in [-1.0, 1.0]:
			for z in [-d * 0.2, d * 0.2]:
				detail.box(Vector3(0.2, 1.4, 1.8), local.call(Vector3(side * (w * 0.5 + 0.02), y, z)), glass, turn)
	# door, step and a lamp
	var door_colour := Color(0.5, 0.25, 0.2) if kind != "shop" else Color(0.2, 0.2, 0.25)
	detail.box(Vector3(1.6, 2.5, 0.3), local.call(Vector3(0, 1.4, d * 0.5 + 0.03)), door_colour, turn)
	detail.box(Vector3(2.4, 0.2, 1.6), local.call(Vector3(0, 0.2, d * 0.5 + 0.8)), Color(0.6, 0.6, 0.58), turn)
	detail.box(Vector3(0.3, 0.3, 0.3), local.call(Vector3(1.4, 2.9, d * 0.5 + 0.2)), Color(1.0, 0.9, 0.5), turn)
	if kind == "house":
		for side: float in [-1.0, 1.0]:
			_tree(detail, local.call(Vector3(side * (w * 0.5 + 2.2), 0, d * 0.5 + 2.0)), 0.8)
		detail.box(Vector3(w + 3.0, 0.6, 0.15), local.call(Vector3(0, 0.5, d * 0.5 + 3.4)), Color(0.95, 0.95, 0.9), turn)
	# a name over the shop door and over each block's flat entrance is added by the world as a label
	var rect_centre := Vector2(at.x, at.z)
	var size := Vector2(w, d) if absf(face.z) > 0.5 else Vector2(d, w)
	_add_box(Rect2(rect_centre - size * 0.5, size))
	var door := local.call(Vector3(0, 0, d * 0.5 + 2.2)) as Vector3
	var number := 2 * (1 + int((absf(at.x) + absf(at.z)) / 10.0) % 90) + (0 if face.x + face.z > 0 else 1)
	var street := ""
	if absf(face.z) > 0.5:
		street = "%d %s Street" % [number, STREETS[posmod(cell.x + HALF, STREETS.size())]]
	else:
		street = "%d %s Avenue" % [number, AVENUES[posmod(cell.y + HALF, AVENUES.size())]]
	addresses.append({"id": addresses.size(), "name": street, "door": door, "face": face, "kind": kind, "block": cell})


func _park(centre: Vector3, detail: Batch) -> void:
	detail.box(Vector3(BLOCK - 4.0, 0.04, BLOCK - 4.0), centre + Vector3(0, 0.16, 0), Color(0.4, 0.75, 0.35))
	detail.box(Vector3(30, 0.1, 3), centre + Vector3(0, 0.18, 0), Color(0.82, 0.76, 0.6))
	detail.box(Vector3(3, 0.1, 30), centre + Vector3(0, 0.19, 0), Color(0.82, 0.76, 0.6))
	for i in 18:
		_tree(detail, centre + Vector3(_rng.randf_range(-24, 24), 0.2, _rng.randf_range(-24, 24)), _rng.randf_range(1.0, 1.8))
	# a fountain: two stacked basins, so there is a pipe the crew can look at
	detail.prism(8, 3.4, 3.4, 0.9, centre + Vector3(0, 0.6, 0), Color(0.75, 0.75, 0.78))
	detail.prism(8, 3.0, 3.0, 0.5, centre + Vector3(0, 1.0, 0), Color(0.4, 0.7, 0.95))
	detail.prism(6, 0.4, 0.25, 2.2, centre + Vector3(0, 1.8, 0), Color(0.75, 0.75, 0.78))
	_add_box(Rect2(Vector2(centre.x, centre.z) - Vector2(3.4, 3.4), Vector2(6.8, 6.8)))


func _tree(detail: Batch, p: Vector3, size: float) -> void:
	var leaf := Color(0.22 + _rng.randf() * 0.1, 0.5 + _rng.randf() * 0.2, 0.25)
	detail.prism(5, 0.18 * size, 0.14 * size, 1.2 * size, p + Vector3(0, 0.6 * size, 0), Color(0.4, 0.26, 0.15))
	detail.prism(6, 1.1 * size, 0.0, 1.6 * size, p + Vector3(0, 1.8 * size, 0), leaf)
	detail.prism(6, 0.8 * size, 0.0, 1.3 * size, p + Vector3(0, 2.7 * size, 0), leaf.lightened(0.1))


# ------------------------------------------------------------------ the special blocks

func _depot(centre: Vector3, walls: Batch, roofs: Batch, detail: Batch) -> void:
	# a yard with a long garage on the north side; the van parks in front of it
	walls.box(Vector3(BLOCK - 6.0, 0.04, BLOCK - 6.0), centre + Vector3(0, 0.16, 0), Color(0.55, 0.55, 0.57))
	var gz := centre.z - 18.0
	walls.box(Vector3(34, 6.0, 14), Vector3(centre.x, 3.2, gz), Color(0.9, 0.9, 0.86))
	roofs.box(Vector3(35, 0.6, 15), Vector3(centre.x, 6.5, gz), Color(0.2, 0.35, 0.65))
	for i in 3:
		detail.box(Vector3(7.0, 4.6, 0.3), Vector3(centre.x - 10.0 + i * 10.0, 2.5, gz + 7.05), Color(0.25, 0.4, 0.75))
		for s in 4:
			detail.box(Vector3(6.4, 0.12, 0.12), Vector3(centre.x - 10.0 + i * 10.0, 1.2 + s * 1.0, gz + 7.2), Color(0.8, 0.85, 0.9))
	detail.box(Vector3(30, 0.8, 0.3), Vector3(centre.x, 5.5, gz + 7.3), Color(0.95, 0.75, 0.15))
	# the office: a small box with a window, where the job board stands
	walls.box(Vector3(10, 4.4, 8), Vector3(centre.x + 20.0, 2.4, centre.z + 14.0), Color(0.85, 0.7, 0.5))
	roofs.box(Vector3(10.8, 0.5, 8.8), Vector3(centre.x + 20.0, 4.8, centre.z + 14.0), Color(0.5, 0.2, 0.2))
	detail.box(Vector3(1.6, 2.5, 0.2), Vector3(centre.x + 20.0, 1.4, centre.z + 9.9), Color(0.4, 0.25, 0.2))
	detail.box(Vector3(3.0, 1.5, 0.2), Vector3(centre.x + 23.0, 2.6, centre.z + 9.9), Color(0.55, 0.78, 0.9))
	# a pipe stack, barrels and a sign
	for i in 4:
		detail.prism(8, 0.7, 0.7, 5.0, centre + Vector3(-22.0, 0.9 + (i / 2) * 1.2, 12.0 + (i % 2) * 1.4 - (i / 2) * 0.7), Color(0.9, 0.5, 0.2), 0.0, Vector3.ONE)
	detail.box(Vector3(0.3, 4.0, 0.3), centre + Vector3(-6, 2.1, 27.0), Color(0.3, 0.3, 0.3))
	detail.box(Vector3(8, 2.2, 0.3), centre + Vector3(-6, 5.0, 27.0), Color(0.15, 0.3, 0.7))
	_add_box(Rect2(Vector2(centre.x - 17.0, gz - 7.0), Vector2(34, 14)))
	_add_box(Rect2(Vector2(centre.x + 15.0, centre.z + 10.0), Vector2(10, 8)))
	_add_box(Rect2(Vector2(centre.x - 25.0, centre.z + 9.0), Vector2(7, 7)))
	depot = centre + Vector3(0, 0.3, 4.0)
	depot_door = centre + Vector3(20.0, 0, 9.0)
	for i in 4:
		parking.append(centre + Vector3(-12.0 + i * 8.0, 0.3, -5.0))


func _hardware(centre: Vector3, walls: Batch, roofs: Batch, detail: Batch) -> void:
	walls.box(Vector3(BLOCK - 6.0, 0.04, BLOCK - 6.0), centre + Vector3(0, 0.16, 0), Color(0.62, 0.62, 0.6))
	var shop_z := centre.z - 10.0
	walls.box(Vector3(36, 7.0, 18), Vector3(centre.x, 3.7, shop_z), Color(0.9, 0.55, 0.15))
	roofs.box(Vector3(37, 0.6, 19), Vector3(centre.x, 7.4, shop_z), Color(0.3, 0.3, 0.33))
	detail.box(Vector3(30, 0.3, 3), Vector3(centre.x, 4.0, shop_z + 10.4), Color(0.2, 0.2, 0.25))
	detail.box(Vector3(6, 4.0, 0.3), Vector3(centre.x, 2.1, shop_z + 9.1), Color(0.4, 0.75, 0.95))
	for i in 2:
		detail.box(Vector3(9, 3.0, 0.3), Vector3(centre.x - 11.0 + i * 22.0, 3.0, shop_z + 9.1), Color(0.55, 0.78, 0.9))
	detail.box(Vector3(26, 1.6, 0.3), Vector3(centre.x, 6.0, shop_z + 9.2), Color(0.95, 0.95, 0.9))
	for i in 5:
		detail.prism(8, 0.5, 0.5, 4.0, centre + Vector3(-20.0, 0.9 + (i / 3) * 1.0, 14.0 + (i % 3) * 1.2), Color(0.7, 0.7, 0.74), 0.0, Vector3.ONE)
	for i in 6:
		detail.box(Vector3(1.4, 1.2, 1.4), centre + Vector3(14.0 + (i % 3) * 1.6, 0.9, 12.0 + (i / 3) * 1.6), Color(0.6, 0.42, 0.25))
	_add_box(Rect2(Vector2(centre.x - 18.0, shop_z - 9.0), Vector2(36, 18)))
	shop_pos = centre + Vector3(0, 0.3, 4.0)
	shop_door = Vector3(centre.x, 0, shop_z + 12.5)


func _scenery(detail: Batch) -> void:
	# hills and trees beyond the town
	var edge := extent()
	for i in 46:
		var a := TAU * i / 46.0
		var dist := edge + 70.0 + _rng.randf() * 70.0
		var size := _rng.randf_range(40.0, 90.0)
		detail.prism(5, size, 0.0, size * 0.8, Vector3(cos(a) * dist, size * 0.4, sin(a) * dist), Color(0.38 + _rng.randf() * 0.1, 0.55, 0.38), _rng.randf() * TAU)
	for i in 80:
		var a := _rng.randf() * TAU
		var dist := edge + _rng.randf_range(2.0, 55.0)
		_tree(detail, Vector3(cos(a) * dist, 0, sin(a) * dist), _rng.randf_range(1.2, 2.2))


# ------------------------------------------------------------------ the solid things

func _add_box(rect: Rect2) -> void:
	solids.add(rect, "city")


func push_out(p: Vector2, r: float) -> Vector2:
	return solids.push_out(p, r)
