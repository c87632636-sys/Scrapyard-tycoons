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
const WALLS := [Color(0.98, 0.93, 0.78), Color(0.95, 0.62, 0.5), Color(0.45, 0.65, 0.92), Color(0.98, 0.85, 0.4), Color(0.8, 0.92, 0.75),
		Color(0.98, 0.78, 0.55), Color(0.9, 0.88, 0.95), Color(0.96, 0.7, 0.72)]
const ROOFS := [Color(0.55, 0.57, 0.64), Color(0.88, 0.32, 0.26), Color(0.35, 0.5, 0.82), Color(0.68, 0.45, 0.33), Color(0.3, 0.62, 0.62)]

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
	_lamps(detail)
	ground.commit(root, false)
	walls.commit(root)
	roofs.commit(root)
	detail.commit(root)


# ------------------------------------------------------------------ the ground

func _ground(b: Batch) -> void:
	var size := extent() * 2.0 + 400.0
	b.box(Vector3(size, 0.2, size), Vector3(0, -0.1, 0), Color(0.42, 0.74, 0.28))
	var reach := (HALF + 1) * CELL + 20.0
	var asphalt := Color(0.27, 0.28, 0.32)
	var white := Color(0.96, 0.96, 0.94)
	for i in range(-HALF - 1, HALF + 1):
		var at := street_at(i)
		b.box(Vector3(ROAD, 0.06, reach * 2.0), Vector3(at, 0.03, 0), asphalt)
		b.box(Vector3(reach * 2.0, 0.065, ROAD), Vector3(0, 0.033, at), asphalt)
	for i in range(-HALF - 1, HALF + 1):
		var at := street_at(i)
		var d := -reach
		while d < reach:
			var cross_x := false
			var cross_z := false
			for j in range(-HALF - 1, HALF + 1):
				if absf(d - street_at(j)) < ROAD * 0.5 + 2.5:
					cross_x = true
				if absf(d - street_at(j)) < ROAD * 0.5 + 2.5:
					cross_z = true
			if not cross_x:
				b.box(Vector3(0.25, 0.02, 3.0), Vector3(at, 0.07, d), white)
				b.box(Vector3(3.0, 0.02, 0.25), Vector3(d, 0.075, at), white)
			d += 7.0
	# zebra crossings on each arm of every junction
	for i in range(-HALF - 1, HALF + 1):
		for j in range(-HALF - 1, HALF + 1):
			var cx := street_at(i)
			var cz := street_at(j)
			var arm := ROAD * 0.5 + 1.8
			for k in 6:
				var o := -ROAD * 0.5 + 1.2 + k * 2.2
				b.box(Vector3(1.0, 0.02, 2.6), Vector3(cx + o, 0.085, cz - arm), white)
				b.box(Vector3(1.0, 0.02, 2.6), Vector3(cx + o, 0.085, cz + arm), white)
				b.box(Vector3(2.6, 0.02, 1.0), Vector3(cx - arm, 0.09, cz + o), white)
				b.box(Vector3(2.6, 0.02, 1.0), Vector3(cx + arm, 0.09, cz + o), white)
	# the pavement round each block, a step up, with a lawn inside
	for bx in range(-HALF, HALF + 1):
		for bz in range(-HALF, HALF + 1):
			var c := Vector3(bx * CELL, 0, bz * CELL)
			b.box(Vector3(BLOCK, 0.14, BLOCK), c + Vector3(0, 0.07, 0), Color(0.9, 0.9, 0.92))
			b.box(Vector3(BLOCK + 0.5, 0.12, BLOCK + 0.5), c + Vector3(0, 0.06, 0), Color(0.62, 0.64, 0.68))
			b.box(Vector3(BLOCK, 0.145, BLOCK), c + Vector3(0, 0.0725, 0), Color(0.9, 0.9, 0.92))
			b.box(Vector3(BLOCK - 7.0, 0.04, BLOCK - 7.0), c + Vector3(0, 0.16, 0), Color(0.38, 0.78, 0.22))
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
			var ww := 2.0 if not big else 3.0
			var wh := 1.4 if not big else 1.8
			detail.box(Vector3(ww + 0.35, wh + 0.35, 0.16), local.call(Vector3(x * (1.0 if not big else 1.3), y, d * 0.5 + 0.0)), Color(0.97, 0.97, 0.95), turn)
			detail.box(Vector3(ww, wh, 0.2), local.call(Vector3(x * (1.0 if not big else 1.3), y, d * 0.5 + 0.04)), glass, turn)
			detail.box(Vector3(0.1, wh, 0.22), local.call(Vector3(x * (1.0 if not big else 1.3), y, d * 0.5 + 0.05)), Color(0.97, 0.97, 0.95), turn)
		for side: float in [-1.0, 1.0]:
			for z in [-d * 0.2, d * 0.2]:
				detail.box(Vector3(0.2, 1.4, 1.8), local.call(Vector3(side * (w * 0.5 + 0.02), y, z)), glass, turn)
	# door, step and a lamp
	var door_colour := Color(0.5, 0.25, 0.2) if kind != "shop" else Color(0.2, 0.2, 0.25)
	detail.box(Vector3(1.6, 2.5, 0.3), local.call(Vector3(0, 1.4, d * 0.5 + 0.03)), door_colour, turn)
	detail.box(Vector3(2.4, 0.2, 1.6), local.call(Vector3(0, 0.2, d * 0.5 + 0.8)), Color(0.8, 0.8, 0.8), turn)
	# a path out to the pavement
	detail.box(Vector3(1.8, 0.05, 6.0), local.call(Vector3(0, 0.19, d * 0.5 + 4.6)), Color(0.82, 0.8, 0.76), turn)
	if kind == "house":
		# a porch roof on two white posts, and a chimney
		detail.box(Vector3(3.4, 0.22, 2.0), local.call(Vector3(0, 3.3, d * 0.5 + 1.0)), roof.darkened(0.1), turn)
		for sx: float in [-1.5, 1.5]:
			detail.box(Vector3(0.2, 3.1, 0.2), local.call(Vector3(sx, 1.7, d * 0.5 + 1.8)), Color(0.97, 0.97, 0.95), turn)
	elif kind == "flat":
		detail.box(Vector3(w + 0.1, 0.5, d + 0.1), local.call(Vector3(0, 3.1, 0)), Color(0.35, 0.35, 0.4), turn)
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


func _tree(detail: Batch, p: Vector3, size_in: float) -> void:
	var size := size_in * 1.7
	var greens := [Color(0.35, 0.72, 0.2), Color(0.45, 0.8, 0.25), Color(0.28, 0.62, 0.2), Color(0.55, 0.85, 0.3)]
	detail.prism(5, 0.22 * size, 0.16 * size, 2.4 * size, p + Vector3(0, 1.2 * size, 0), Color(0.42, 0.28, 0.18))
	var crown := p + Vector3(0, 3.3 * size, 0)
	for k in 6:
		var o := Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.3, 1.1), _rng.randf_range(-0.9, 0.9)) * size
		var r := snappedf(_rng.randf_range(1.0, 1.5) * size, 0.1)
		detail.ball(r, crown + o, greens[_rng.randi() % greens.size()], Vector3(1, 0.9, 1))
	detail.ball(snappedf(1.6 * size, 0.1), crown + Vector3(0, 0.4 * size, 0), greens[0])


func _lamps(detail: Batch) -> void:
	var dark := Color(0.2, 0.22, 0.26)
	var reach := HALF * CELL + BLOCK * 0.5
	for i in range(-HALF - 1, HALF + 1):
		var street := street_at(i)
		for j in range(-HALF, HALF + 1):
			var along := j * CELL
			for end: float in [-1.0, 1.0]:
				var off := end * (ROAD * 0.5 + 0.9)
				for pos: Vector3 in [Vector3(street + off, 0, along + 14.0), Vector3(street + off, 0, along - 14.0)]:
					_lamp(detail, pos, -signf(off), true, dark)
				for pos: Vector3 in [Vector3(along + 14.0, 0, street + off), Vector3(along - 14.0, 0, street + off)]:
					_lamp(detail, pos, -signf(off), false, dark)
	# traffic lights on the corners of each junction
	for i in range(-HALF - 1, HALF + 1):
		for j in range(-HALF - 1, HALF + 1):
			var cx := street_at(i)
			var cz := street_at(j)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var p := Vector3(cx + sx * (ROAD * 0.5 + 0.8), 0, cz + sz * (ROAD * 0.5 + 0.8))
					detail.box(Vector3(0.18, 4.0, 0.18), p + Vector3(0, 2.0, 0), dark)
					detail.box(Vector3(0.5, 1.3, 0.5), p + Vector3(0, 4.2, 0), Color(0.12, 0.12, 0.14))
					detail.box(Vector3(0.3, 0.3, 0.1), p + Vector3(0, 4.55, 0.26), Color(0.95, 0.25, 0.2))
					detail.box(Vector3(0.3, 0.3, 0.1), p + Vector3(0, 4.2, 0.26), Color(1.0, 0.8, 0.2))
					detail.box(Vector3(0.3, 0.3, 0.1), p + Vector3(0, 3.85, 0.26), Color(0.3, 0.9, 0.4))


func _lamp(detail: Batch, p: Vector3, toward: float, along_z: bool, colour: Color) -> void:
	detail.box(Vector3(0.18, 6.5, 0.18), p + Vector3(0, 3.25, 0), colour)
	var arm := Vector3(toward * 1.6, 0, 0) if along_z else Vector3(0, 0, toward * 1.6)
	detail.box(Vector3(1.8 if along_z else 0.14, 0.14, 0.14 if along_z else 1.8), p + Vector3(0, 6.5, 0) + arm * 0.5, colour)
	detail.box(Vector3(0.9 if along_z else 0.4, 0.14, 0.4 if along_z else 0.9), p + Vector3(0, 6.38, 0) + arm, Color(1.0, 0.95, 0.75))


# ------------------------------------------------------------------ the special blocks

func _depot(centre: Vector3, walls: Batch, roofs: Batch, detail: Batch) -> void:
	# a yard with a long garage on the north side; the van parks in front of it
	walls.tex = "asphalt"
	walls.box(Vector3(BLOCK - 6.0, 0.04, BLOCK - 6.0), centre + Vector3(0, 0.16, 0), Color(0.55, 0.55, 0.57))
	walls.tex = "plaster"
	var gz := centre.z - 18.0
	walls.box(Vector3(34, 6.0, 14), Vector3(centre.x, 3.2, gz), Color(0.9, 0.9, 0.86))
	walls.tex = ""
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
	walls.tex = "asphalt"
	walls.box(Vector3(BLOCK - 6.0, 0.04, BLOCK - 6.0), centre + Vector3(0, 0.16, 0), Color(0.62, 0.62, 0.6))
	walls.tex = "plaster"
	var shop_z := centre.z - 10.0
	walls.box(Vector3(36, 7.0, 18), Vector3(centre.x, 3.7, shop_z), Color(0.9, 0.55, 0.15))
	walls.tex = ""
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
	for i in 420:
		var a := _rng.randf() * TAU
		var dist := edge + _rng.randf_range(6.0, 150.0)
		_tree(detail, Vector3(cos(a) * dist, 0, sin(a) * dist), _rng.randf_range(1.2, 2.2))


# ------------------------------------------------------------------ the solid things

func _add_box(rect: Rect2) -> void:
	solids.add(rect, "city")


func push_out(p: Vector2, r: float) -> Vector2:
	return solids.push_out(p, r)
