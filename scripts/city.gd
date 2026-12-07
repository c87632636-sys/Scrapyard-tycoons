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
var kit := Kit.new()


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
	var before := root.get_child_count()
	ground.commit(root, false)
	# flat paving and lawn take no shadow-map shading: it only shows up as moire on such big flat areas
	for i in range(before, root.get_child_count()):
		var mi := root.get_child(i) as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D:
			var m := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.disable_receive_shadows = true
			mi.material_override = m
	walls.commit(root)
	roofs.commit(root)
	detail.commit(root)
	kit.commit(root)


# ------------------------------------------------------------------ the ground

func _ground(b: Batch) -> void:
	var size := extent() * 2.0 + 400.0
	b.tex = "pbr_lawn"
	b.box(Vector3(size, 0.2, size), Vector3(0, -0.1, 0), Color(0.62, 0.8, 0.45))
	b.tex = "pbr_road"
	var reach := (HALF + 1) * CELL + 20.0
	var asphalt := Color(0.3, 0.31, 0.36)
	var white := Color(0.96, 0.96, 0.94)
	for i in range(-HALF - 1, HALF + 1):
		var at := street_at(i)
		b.box(Vector3(ROAD, 0.06, reach * 2.0), Vector3(at, 0.03, 0), asphalt)
		b.box(Vector3(reach * 2.0, 0.065, ROAD), Vector3(0, 0.033, at), asphalt)
	b.tex = ""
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
	b.tex = ""
	# the pavement round each block, a step up, with a lawn inside
	for bx in range(-HALF, HALF + 1):
		for bz in range(-HALF, HALF + 1):
			var c := Vector3(bx * CELL, 0, bz * CELL)
			b.tex = "pbr_pave"
			b.box(Vector3(BLOCK, 0.14, BLOCK), c + Vector3(0, 0.07, 0), Color(0.85, 0.84, 0.8))
			b.tex = ""
			b.box(Vector3(BLOCK + 0.5, 0.1, BLOCK + 0.5), c + Vector3(0, 0.05, 0), Color(0.6, 0.6, 0.6))
			b.tex = "pbr_lawn"
			b.box(Vector3(BLOCK - 7.0, 0.04, BLOCK - 7.0), c + Vector3(0, 0.16, 0), Color(0.62, 0.8, 0.45))
			b.tex = ""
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


const HOUSES := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21]
const SHOPS := ["building_A_withoutBase", "building_B_withoutBase"]
const FLATS := ["building_C_withoutBase", "building_D_withoutBase", "building_E_withoutBase", "building_F_withoutBase", "building_G_withoutBase", "building_H_withoutBase"]
const HOUSE_SCALE := 8.0
const BUILDING_SCALE := 6.0


func _building(kind: String, at: Vector3, face: Vector3, _lot: float, _walls: Batch, _roofs: Batch, detail: Batch, cell: Vector2i, k: int) -> void:
	var path := ""
	var scale_ := HOUSE_SCALE
	var pick := _rng.randi()
	match kind:
		"house":
			path = Kit.SUBURBAN % ("house_type%02d" % HOUSES[pick % HOUSES.size()])
		"shop":
			path = Kit.CITY % SHOPS[pick % SHOPS.size()]
			scale_ = BUILDING_SCALE
		_:
			path = Kit.CITY % FLATS[pick % FLATS.size()]
			scale_ = BUILDING_SCALE
	var box := Kit.bounds(path)
	var w := box.size.x * scale_
	var d := box.size.z * scale_
	var turn := atan2(face.x, face.z)       # the yaw that points the model's +z (its front) at `face`
	var local := func(p: Vector3) -> Vector3: return at + Vector3(p.x, 0, p.z).rotated(Vector3.UP, turn) + Vector3(0, p.y, 0)
	var kit_index := kit.put(path, Vector3(at.x, 0.17, at.z), turn, scale_)
	# a path from the door to the pavement, and a bush or two
	detail.box(Vector3(2.2, 0.05, 7.0), local.call(Vector3(0, 0.19, d * 0.5 + 3.5)), Color(0.86, 0.84, 0.8), turn)
	if kind == "house":
		for side: float in [-1.0, 1.0]:
			kit.put(Kit.CITY % "bush", local.call(Vector3(side * (w * 0.5 + 0.5), 0.17, d * 0.5 - 0.5)), _rng.randf() * TAU, 3.0)
			if _rng.randf() < 0.6:
				_tree(detail, local.call(Vector3(side * (w * 0.5 + 3.5), 0.17, d * 0.1)), _rng.randf_range(0.7, 1.0))
	else:
		kit.put(Kit.CITY % "bush", local.call(Vector3(-w * 0.5 - 1.0, 0.17, d * 0.5)), 0.0, 3.0)
	var rect_centre := Vector2(at.x, at.z)
	var size := Vector2(w, d) if absf(face.z) > 0.5 else Vector2(d, w)
	var footprint := Rect2(rect_centre - size * 0.5, size)
	solids.add(footprint, "bld%d" % addresses.size())
	var door := local.call(Vector3(0, 0, d * 0.5 + 2.2)) as Vector3
	var number := 2 * (1 + int((absf(at.x) + absf(at.z)) / 10.0) % 90) + (0 if face.x + face.z > 0 else 1)
	var street := ""
	if absf(face.z) > 0.5:
		street = "%d %s Street" % [number, STREETS[posmod(cell.x + HALF, STREETS.size())]]
	else:
		street = "%d %s Avenue" % [number, AVENUES[posmod(cell.y + HALF, AVENUES.size())]]
	addresses.append({"id": addresses.size(), "name": street, "door": door, "face": face, "kind": kind, "block": cell,
			"at": at, "turn": turn, "w": w, "d": d, "kit_path": path, "kit_index": kit_index, "footprint": footprint, "group": "bld%d" % addresses.size()})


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


func _lamps(_detail: Batch) -> void:
	for i in range(-HALF - 1, HALF + 1):
		var street := street_at(i)
		for j in range(-HALF, HALF + 1):
			var along := j * CELL
			for end: float in [-1.0, 1.0]:
				var off := end * (ROAD * 0.5 + 0.9)
				for dz: float in [-14.0, 14.0]:
					kit.put(Kit.CITY % "streetlight", Vector3(street + off, 0.14, along + dz), PI if off < 0.0 else 0.0, 6.5, false)
					kit.put(Kit.CITY % "streetlight", Vector3(along + dz, 0.14, street + off), -PI * 0.5 if off < 0.0 else PI * 0.5, 6.5, false)
	# traffic lights on two corners of each junction, facing the oncoming road
	for i in range(-HALF - 1, HALF + 1):
		for j in range(-HALF - 1, HALF + 1):
			var cx := street_at(i)
			var cz := street_at(j)
			for sx: float in [-1.0, 1.0]:
				var p := Vector3(cx + sx * (ROAD * 0.5 + 0.8), 0.14, cz + sx * (ROAD * 0.5 + 0.8))
				kit.put(Kit.CITY % "trafficlight_A", p, 0.0 if sx < 0.0 else PI, 5.5, false)
				kit.put(Kit.CITY % "trafficlight_B", Vector3(p.x, 0.14, cz - sx * (ROAD * 0.5 + 0.8)), PI * 0.5 if sx < 0.0 else -PI * 0.5, 5.5, false)
	# the odd bench, hydrant and dumpster on the pavement
	for bx in range(-HALF, HALF + 1):
		for bz in range(-HALF, HALF + 1):
			var c := Vector3(bx * CELL, 0, bz * CELL)
			var pick := (bx * 7 + bz * 3 + seed_) % 4
			if pick == 0:
				kit.put(Kit.CITY % "firehydrant", c + Vector3(-BLOCK * 0.5 + 1.2, 0.14, 8.0), 0.0, 3.2)
			elif pick == 1:
				kit.put(Kit.CITY % "bench", c + Vector3(BLOCK * 0.5 - 1.6, 0.14, -9.0), -PI * 0.5, 3.2)
			elif pick == 2:
				kit.put(Kit.CITY % "dumpster", c + Vector3(10.0, 0.14, BLOCK * 0.5 - 1.6), PI, 3.0)


# ------------------------------------------------------------------ the special blocks

func _depot(centre: Vector3, walls: Batch, roofs: Batch, detail: Batch) -> void:
	# a yard with a long garage on the north side; the van parks in front of it
	walls.tex = "pbr_road"
	walls.box(Vector3(BLOCK - 6.0, 0.04, BLOCK - 6.0), centre + Vector3(0, 0.2, 0), Color(0.55, 0.55, 0.57))
	walls.tex = "pbr_plaster"
	var gz := centre.z - 18.0
	walls.box(Vector3(34, 6.0, 14), Vector3(centre.x, 3.2, gz), Color(0.9, 0.9, 0.86))
	walls.tex = ""
	roofs.tex = "pbr_roof"
	roofs.box(Vector3(35, 0.6, 15), Vector3(centre.x, 6.5, gz), Color(0.8, 0.5, 0.45))
	roofs.tex = ""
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
	walls.tex = "pbr_road"
	walls.box(Vector3(BLOCK - 6.0, 0.04, BLOCK - 6.0), centre + Vector3(0, 0.2, 0), Color(0.62, 0.62, 0.6))
	walls.tex = "pbr_plaster"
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

## A house a plumber walks into: the model is hidden and its solid box removed while they are inside.
func set_house_open(address: int, open: bool) -> void:
	var a: Dictionary = addresses[address]
	kit.set_shown(a.kit_path, a.kit_index, not open)
	if open:
		solids.remove_group(a.group)
	elif not solids._groups.has(a.group):
		solids.add(a.footprint, a.group)


func _add_box(rect: Rect2) -> void:
	solids.add(rect, "city")


func push_out(p: Vector2, r: float) -> Vector2:
	return solids.push_out(p, r)
