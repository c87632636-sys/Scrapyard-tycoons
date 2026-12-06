class_name Interior
extends RefCounted
## The room behind a customer's door. It is built in a free slot far from the town when a job starts and
## thrown away when it ends. One side is cut away like a dolls' house so the camera can look in.

const W := 18.0           # x from -9 to 9
const D := 14.0           # z from -7 (back) to +7 (front)
const SLOT_SPACING := 80.0
const SLOT_Z := 4000.0

const POOLS := {
	"sink": [Vector2(-0.3, -6.1), Vector2(-4.7, -6.1), Vector2(7.2, 0.45)],
	"toilet": [Vector2(-8.2, -3.2)],
	"pipe": [Vector2(8.3, 1.8), Vector2(8.3, 4.2)],
	"boiler": [Vector2(5.0, 0.4)],
}
const FALLBACK := {"sink": ["pipe", "toilet"], "toilet": ["sink", "pipe"], "pipe": ["sink", "toilet"], "boiler": ["pipe", "sink"]}
const VALVE := Vector2(8.3, 6.2)
const FLOOR := 0.45      # height of the floor above the street, so the room sits on the lot


## Collision boxes are written in room coordinates; this turns them into world boxes for the house's spot in the street.
class Frame extends Solids:
	var target: Solids
	var centre: Vector3
	var yaw: float

	func _init(t: Solids, c: Vector3, y: float) -> void:
		target = t
		centre = c
		yaw = y

	func world(local: Vector3) -> Vector3:
		return centre + local.rotated(Vector3.UP, yaw)

	func add(rect: Rect2, group := "") -> int:
		var w := world(Vector3(rect.get_center().x, 0, rect.get_center().y))
		var size := rect.size
		if absf(sin(yaw)) > 0.5:
			size = Vector2(size.y, size.x)
		return target.add(Rect2(Vector2(w.x, w.z) - size * 0.5, size), group)


static func origin_for(job_id: int) -> Vector3:
	return Vector3(1000.0 + (job_id % 8) * SLOT_SPACING, 0.0, SLOT_Z)


static func group_for(job_id: int) -> String:
	return "room%d" % job_id


## Builds the house for `job`; returns {root, origin, spawn, exit, valve, spots, label_nodes, drips, puddle}.
## `centre` and `yaw` place it on the ground where the house stands, with the front door (+z) facing the street.
## Plan (x across, z deep):  back row: bathroom | kitchen | bedroom;  front row: living room (front door) | utility room.
static func build(parent: Node3D, job: Dictionary, city_solids: Solids, palette_seed := 0, centre := Vector3.ZERO, yaw := 0.0) -> Dictionary:
	var origin := Vector3.ZERO                       # everything below is in the house's own coordinates
	var solids := Frame.new(city_solids, centre, yaw)
	var group := group_for(int(job.id))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(job.id) * 77 + palette_seed
	var root := Node3D.new()
	root.name = group
	root.position = centre
	root.rotation.y = yaw
	parent.add_child(root)
	var batch := Batch.new()
	_shell(batch, solids, group, rng)
	_decorate(root, solids, group, origin, rng)
	batch.commit(root, true)
	_lights(root)

	# fixtures: each fault takes the next free spot in the pool for its kind
	var used := {}
	var spots: Array = []
	var visuals: Array = []
	var fixture_batch := Batch.new()
	for i in (job.faults as Array).size():
		var fault: Dictionary = job.faults[i]
		var pool: String = Biz.FAULTS[fault.type].where
		var spot_kind := ""
		var spot := Vector2.ZERO
		for kind: String in [pool] + FALLBACK[pool]:
			for candidate: Vector2 in POOLS[kind]:
				if not used.has(candidate):
					used[candidate] = true
					spot = candidate
					spot_kind = kind
					break
			if spot_kind != "":
				break
		if spot_kind == "":
			spot = Vector2(-6.0 + i * 1.5, 5.8)
			spot_kind = "sink"
		_fixture(fixture_batch, solids, group, origin, spot_kind, spot)
		var facing := Vector3(0, 0, 1)
		if spot_kind == "toilet":
			facing = Vector3(1, 0, 0)
		elif spot.x > 6.0 and spot_kind == "pipe":
			facing = Vector3(-1, 0, 0)
		var stand := Vector3(spot.x, 0, spot.y) + facing * 1.7
		if spot_kind == "boiler":
			stand = Vector3(spot.x, 0, spot.y + 1.8)
		var node := Node3D.new()
		node.position = Vector3(spot.x, 0, spot.y)
		root.add_child(node)
		var visual := _fault_visual(node, fault, spot_kind, facing)
		visuals.append(visual)
		spots.append({"pos": solids.world(stand), "kind": spot_kind, "node": node})
	fixture_batch.commit(root, false)
	# the main valve in the utility room
	var valve_node := Node3D.new()
	valve_node.position = Vector3(VALVE.x, 0, VALVE.y)
	root.add_child(valve_node)
	LP.box(valve_node, Vector3(0.3, 1.6, 0.3), Color(0.55, 0.57, 0.6), Vector3(0, 0.8, 0))
	var wheel := LP.prism(valve_node, 8, 0.45, 0.45, 0.12, Color(0.85, 0.15, 0.15), Vector3(-0.3, 1.5, 0), Vector3(0, 0, PI * 0.5))
	wheel.name = "wheel"
	var sign_ := Label3D.new()
	sign_.text = "MAIN VALVE"
	sign_.pixel_size = 0.01
	sign_.position = Vector3(0, 2.3, 0)
	sign_.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_.outline_size = 6
	valve_node.add_child(sign_)
	solids.add(Rect2(Vector2(origin.x + VALVE.x - 0.3, origin.z + VALVE.y - 0.3), Vector2(0.6, 0.6)), group)
	# the water on the floor
	var puddle := LP.prism(root, 10, 1.0, 1.0, 0.04, Color(0.35, 0.65, 0.95, 0.65), Vector3(0.0, 0.17, 1.0))
	puddle.scale = Vector3(0.01, 1, 0.01)
	puddle.name = "puddle"
	return {"root": root, "origin": centre, "yaw": yaw, "spawn": solids.world(Vector3(0, 0, D * 0.5 - 2.2)), "exit": solids.world(Vector3(0, 0, D * 0.5 + 0.9)),
			"valve": solids.world(Vector3(VALVE.x - 1.4, 0, VALVE.y)), "valve_node": valve_node, "spots": spots, "visuals": visuals,
			"puddle": puddle, "group": group}


const H := 3.25           # ceiling height
const WALL := 0.3
const ROOMS := {
	"bath": Rect2(-9.0, -7.0, 6.0, 6.5),
	"kitchen": Rect2(-3.0, -7.0, 6.5, 6.5),
	"bed": Rect2(3.5, -7.0, 5.5, 6.5),
	"living": Rect2(-9.0, -0.5, 12.5, 7.5),
	"utility": Rect2(3.5, -0.5, 5.5, 7.5),
}
const WALL_COL := {
	"bath": Color(0.86, 0.93, 0.94), "kitchen": Color(0.95, 0.88, 0.66), "bed": Color(0.68, 0.78, 0.9),
	"living": Color(0.9, 0.8, 0.64), "utility": Color(0.74, 0.77, 0.8),
}
const OUTSIDE := Color(0.72, 0.48, 0.38)


## A wall along x (`along_x`, at z = c) or along z (at x = c) between a0 and a1, painted `lo` on the low side and `hi` on the other.
## `holes` are Vector4(from, to, sill, top) along the wall; a hole that starts above the floor is a window and still blocks the player.
static func _wall(batch: Batch, solids: Solids, group: String, along_x: bool, c: float, a0: float, a1: float, th: float, lo: Color, hi: Color, holes: Array = []) -> void:
	var sorted := holes.duplicate()
	sorted.sort_custom(func(p: Vector4, q: Vector4) -> bool: return p.x < q.x)
	var spans: Array = []                      # [from, to, sill, top]
	var at := a0
	for h: Vector4 in sorted:
		if h.x > at:
			spans.append([at, h.x, 0.0, H])
		spans.append([h.x, h.y, h.z, h.w])
		at = h.y
	if at < a1:
		spans.append([at, a1, 0.0, H])
	for sp: Array in spans:
		var f: float = sp[0]
		var t: float = sp[1]
		var sill: float = sp[2]
		var top: float = sp[3]
		var len_ := t - f
		var mid := (f + t) * 0.5
		var parts: Array = []                  # [y from, y to]
		if sill <= 0.0 and top >= H:
			parts.append([0.0, H])
		else:
			if sill > 0.0:
				parts.append([0.0, sill])
			if top < H:
				parts.append([top, H])
		for part: Array in parts:
			var y0: float = part[0]
			var y1: float = part[1]
			for side in 2:
				var off := (-0.25 if side == 0 else 0.25) * th
				var colour := lo if side == 0 else hi
				var size := Vector3(len_, y1 - y0, th * 0.5) if along_x else Vector3(th * 0.5, y1 - y0, len_)
				var pos := Vector3(mid, (y0 + y1) * 0.5, c + off) if along_x else Vector3(c + off, (y0 + y1) * 0.5, mid)
				batch.box(size, pos, colour)
		# skirting boards on the full-height pieces and a frame round every window
		if sill <= 0.0 and top >= H:
			for side in 2:
				var off2 := (-0.5 if side == 0 else 0.5) * th + (-0.04 if side == 0 else 0.04)
				var sk := Vector3(len_, 0.18, 0.08) if along_x else Vector3(0.08, 0.18, len_)
				var sp2 := Vector3(mid, 0.19, c + off2) if along_x else Vector3(c + off2, 0.19, mid)
				batch.box(sk, sp2, Color(0.97, 0.95, 0.9))
		elif sill > 0.0:
			var white := Color(0.97, 0.96, 0.92)
			var ft := th + 0.14
			var fz := Vector3(len_ + 0.2, 0.1, ft) if along_x else Vector3(ft, 0.1, len_ + 0.2)
			batch.box(fz, Vector3(mid, sill, c) if along_x else Vector3(c, sill, mid), white)
			batch.box(fz, Vector3(mid, top, c) if along_x else Vector3(c, top, mid), white)
			for e in [f, t]:
				var fs := Vector3(0.1, top - sill, ft) if along_x else Vector3(ft, top - sill, 0.1)
				batch.box(fs, Vector3(e, (sill + top) * 0.5, c) if along_x else Vector3(c, (sill + top) * 0.5, e), white)
			var pane := Vector3(len_, top - sill, th * 0.2) if along_x else Vector3(th * 0.2, top - sill, len_)
			batch.box(pane, Vector3(mid, (sill + top) * 0.5, c) if along_x else Vector3(c, (sill + top) * 0.5, mid), Color(0.74, 0.88, 1.0))
			var mullion := Vector3(0.07, top - sill, 0.08) if along_x else Vector3(0.08, top - sill, 0.07)
			batch.box(mullion, Vector3(mid, (sill + top) * 0.5, c) if along_x else Vector3(c, (sill + top) * 0.5, mid), white)
		# collision: everything but real doorways
		if sill > 0.0 or (sill <= 0.0 and top >= H):
			var box := Rect2(Vector2(f, c - 0.45), Vector2(len_, 0.9)) if along_x else Rect2(Vector2(c - 0.45, f), Vector2(0.9, len_))
			solids.add(box, group)


static func _floor(batch: Batch, room: Rect2, colour: Color, plank := false, rng: RandomNumberGenerator = null, checker := 0.0, colour2 := Color.WHITE) -> void:
	var c := room.get_center()
	batch.box(Vector3(room.size.x, 0.03, room.size.y), Vector3(c.x, 0.095, c.y), colour.darkened(0.35) if plank else colour)
	if plank:
		var x := room.position.x + 0.03
		while x < room.end.x - 0.05:
			var w := minf(0.56, room.end.x - x - 0.03)
			var tone := 0.88 + rng.randf() * 0.24
			batch.box(Vector3(w, 0.03, room.size.y - 0.04), Vector3(x + w * 0.5, 0.105, c.y), Color(colour.r * tone, colour.g * tone, colour.b * tone))
			x += w + 0.04
	elif checker > 0.0:
		var nx := int(ceil(room.size.x / checker))
		var nz := int(ceil(room.size.y / checker))
		for i in nx:
			for j in nz:
				if (i + j) % 2 == 0:
					var w := minf(checker, room.end.x - (room.position.x + i * checker))
					var d := minf(checker, room.end.y - (room.position.y + j * checker))
					batch.box(Vector3(w, 0.03, d), Vector3(room.position.x + i * checker + w * 0.5, 0.105, room.position.y + j * checker + d * 0.5), colour2)


static func _shell(batch: Batch, solids: Solids, group: String, rng: RandomNumberGenerator) -> void:
	var door := Vector4(-0.9, 0.9, 0.0, 2.4)
	# foundation and the dark ground the house stands on
	batch.box(Vector3(W + 1.0, 0.3, D + 1.0), Vector3(0, -0.05, 0), Color(0.45, 0.43, 0.42))
	_floor(batch, ROOMS.living, Color(0.62, 0.42, 0.26), true, rng)
	_floor(batch, ROOMS.bed, Color(0.7, 0.5, 0.32), true, rng)
	_floor(batch, ROOMS.kitchen, Color(0.93, 0.9, 0.82), false, null, 0.8, Color(0.55, 0.38, 0.3))
	_floor(batch, ROOMS.bath, Color(0.94, 0.96, 0.96), false, null, 0.75, Color(0.45, 0.72, 0.76))
	_floor(batch, ROOMS.utility, Color(0.55, 0.56, 0.58))
	# outside walls: brick on the street side, room colour inside
	_wall(batch, solids, group, true, -D * 0.5 - WALL * 0.5, -W * 0.5 - WALL, -3.0, WALL, OUTSIDE, WALL_COL.bath, [Vector4(-7.9, -6.1, 1.3, 2.4)])
	_wall(batch, solids, group, true, -D * 0.5 - WALL * 0.5, -3.0, 3.5, WALL, OUTSIDE, WALL_COL.kitchen, [Vector4(-1.2, 0.6, 1.3, 2.4)])
	_wall(batch, solids, group, true, -D * 0.5 - WALL * 0.5, 3.5, W * 0.5 + WALL, WALL, OUTSIDE, WALL_COL.bed, [Vector4(5.2, 7.2, 0.9, 2.4)])
	_wall(batch, solids, group, true, D * 0.5 + WALL * 0.5, -W * 0.5 - WALL, 3.5, WALL, WALL_COL.living, OUTSIDE, [Vector4(-7.2, -4.2, 0.9, 2.4), Vector4(-1.5, 1.5, 0.0, 2.45)])
	_wall(batch, solids, group, true, D * 0.5 + WALL * 0.5, 3.5, W * 0.5 + WALL, WALL, WALL_COL.utility, OUTSIDE, [Vector4(5.6, 7.4, 0.9, 2.4)])
	_wall(batch, solids, group, false, -W * 0.5 - WALL * 0.5, -D * 0.5, -0.5, WALL, OUTSIDE, WALL_COL.bath)
	_wall(batch, solids, group, false, -W * 0.5 - WALL * 0.5, -0.5, D * 0.5, WALL, OUTSIDE, WALL_COL.living, [Vector4(2.6, 4.8, 0.9, 2.4)])
	_wall(batch, solids, group, false, W * 0.5 + WALL * 0.5, -D * 0.5, -0.5, WALL, WALL_COL.bed, OUTSIDE, [Vector4(-5.2, -3.0, 0.9, 2.4)])
	_wall(batch, solids, group, false, W * 0.5 + WALL * 0.5, -0.5, D * 0.5, WALL, WALL_COL.utility, OUTSIDE)
	# the rooms inside
	_wall(batch, solids, group, true, -0.5, -W * 0.5, -3.0, 0.24, WALL_COL.bath, WALL_COL.living, [Vector4(-6.9, -5.1, 0.0, 2.4)])
	_wall(batch, solids, group, true, -0.5, -3.0, 3.5, 0.24, WALL_COL.kitchen, WALL_COL.living, [door])
	_wall(batch, solids, group, true, -0.5, 3.5, W * 0.5, 0.24, WALL_COL.bed, WALL_COL.utility)
	_wall(batch, solids, group, false, -3.0, -D * 0.5, -0.5, 0.24, WALL_COL.bath, WALL_COL.kitchen)
	_wall(batch, solids, group, false, 3.5, -D * 0.5, -0.5, 0.24, WALL_COL.kitchen, WALL_COL.bed, [Vector4(-4.9, -3.1, 0.0, 2.4)])
	_wall(batch, solids, group, false, 3.5, -0.5, D * 0.5, 0.24, WALL_COL.living, WALL_COL.utility, [Vector4(2.3, 4.1, 0.0, 2.4)])
	# bathroom tiling to shoulder height
	var tile := Color(0.5, 0.76, 0.8)
	batch.box(Vector3(6.0, 1.3, 0.04), Vector3(-6.0, 0.75, -D * 0.5 + 0.02), tile)
	batch.box(Vector3(0.04, 1.3, 6.5), Vector3(-W * 0.5 + 0.02, 0.75, -3.75), tile)
	batch.box(Vector3(0.04, 1.3, 6.5), Vector3(-3.0 - 0.14, 0.75, -3.75), tile)
	batch.box(Vector3(2.0, 1.3, 0.04), Vector3(-7.9, 0.75, -0.5 - 0.14), tile)
	batch.box(Vector3(1.9, 1.3, 0.04), Vector3(-4.05, 0.75, -0.5 - 0.14), tile)
	# ceiling, and the roof seen from the street
	batch.box(Vector3(W + 0.6, 0.2, D + 0.6), Vector3(0, H + 0.1, 0), Color(0.96, 0.94, 0.9))
	batch.box(Vector3(W + 1.8, 0.3, D + 1.8), Vector3(0, H + 0.35, 0), Color(0.34, 0.27, 0.26))
	# the door frame at the front
	var white := Color(0.97, 0.96, 0.92)
	batch.box(Vector3(0.14, 2.45, WALL + 0.1), Vector3(-1.5, 1.22, D * 0.5 + WALL * 0.5), white)
	batch.box(Vector3(0.14, 2.45, WALL + 0.1), Vector3(1.5, 1.22, D * 0.5 + WALL * 0.5), white)
	batch.box(Vector3(3.14, 0.14, WALL + 0.1), Vector3(0, 2.45, D * 0.5 + WALL * 0.5), white)
	batch.box(Vector3(3.0, 0.1, 1.0), Vector3(0, 0.1, D * 0.5 + 0.6), Color(0.6, 0.6, 0.62))     # the step


static func _lights(root: Node3D) -> void:
	var spots := {"living": Vector2(-2.7, 3.2), "kitchen": Vector2(0.25, -3.7), "bed": Vector2(6.25, -3.7), "bath": Vector2(-6.0, -3.7), "utility": Vector2(6.25, 3.2)}
	for key: String in spots:
		var at: Vector2 = spots[key]
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(at.x, 2.7, at.y)
		lamp.light_color = Color(1.0, 0.82, 0.58) if key != "bath" and key != "utility" else Color(1.0, 0.94, 0.84)
		lamp.light_energy = 0.6
		lamp.omni_range = 9.0
		lamp.shadow_enabled = false
		root.add_child(lamp)
		LP.prism(root, 8, 0.28, 0.28, 0.06, Color(1.0, 0.96, 0.8), Vector3(at.x, H - 0.05, at.y))


## Puts one model in the room. `at` is on the floor plan, `yaw` in degrees (0 faces the front of the room, +z).
## `solid` makes it block the player; `lift` raises it off the floor (pictures, lamps on tables).
static func _put(root: Node3D, solids: Solids, group: String, origin: Vector3, path: String, at: Vector2, yaw := 0.0, solid := true, lift := 0.0, scale_ := 1.0) -> Vector2:
	scale_ *= 0.55 if path.contains("/kitchen/") else 0.75
	var n := Kit.node(path, scale_)
	n.position = Vector3(at.x, 0.1 + lift, at.y)
	n.rotation_degrees.y = yaw
	root.add_child(n)
	var box: AABB = Kit.bounds(path)
	var size := Vector2(box.size.x, box.size.z) * scale_
	if absf(fposmod(yaw, 180.0) - 90.0) < 1.0:
		size = Vector2(size.y, size.x)
	if solid:
		solids.add(Rect2(Vector2(origin.x + at.x, origin.z + at.y) - size * 0.5, size), group)
	return size


static func _decorate(root: Node3D, solids: Solids, group: String, origin: Vector3, rng: RandomNumberGenerator) -> void:
	var F := Kit.FURNITURE
	var K := Kit.KITCHEN
	var pick := func(list: Array) -> String: return list[rng.randi() % list.size()]
	# living room: rug, sofa facing the shelves, coffee table, two armchairs, lamp, plants, books
	var rug: String = pick.call(["rug_rectangle_A", "rug_rectangle_B", "rug_rectangle_stripes_A", "rug_rectangle_stripes_B", "rug_oval_A", "rug_oval_B"])
	_put(root, solids, group, origin, F % rug, Vector2(-3.8, 3.4), 0.0, false, -0.05, 1.8)
	_put(root, solids, group, origin, F % "couch_pillows", Vector2(-3.8, 5.7), 180.0)
	_put(root, solids, group, origin, F % pick.call(["table_low", "table_small"]), Vector2(-3.8, 3.2))
	_put(root, solids, group, origin, F % pick.call(["armchair", "armchair_pillows"]), Vector2(-6.8, 3.2), 90.0)
	_put(root, solids, group, origin, F % "armchair_pillows", Vector2(-0.9, 3.2), -90.0)
	_put(root, solids, group, origin, F % "lamp_standing", Vector2(-6.6, 6.2))
	_put(root, solids, group, origin, F % pick.call(["cactus_medium_A", "cactus_medium_B"]), Vector2(2.6, 6.2))
	_put(root, solids, group, origin, F % pick.call(["shelf_B_large_decorated", "shelf_A_big"]), Vector2(-8.5, 0.9), 90.0)
	_put(root, solids, group, origin, F % pick.call(["shelf_B_small_decorated", "cabinet_medium_decorated"]), Vector2(-8.5, 5.6), 90.0)
	_put(root, solids, group, origin, F % "cabinet_small_decorated", Vector2(3.0, 0.9), -90.0)
	_put(root, solids, group, origin, F % "pictureframe_large_A", Vector2(-4.0, -0.25), 180.0, false, 1.8)
	_put(root, solids, group, origin, F % "pictureframe_medium", Vector2(-8.85, 3.2), 90.0, false, 1.7)
	# kitchen: fridge, stove with a hood, table and two chairs (the sink is the fixture on the back wall)
	_put(root, solids, group, origin, K % "fridge_B", Vector2(-2.2, -6.3), 0.0)
	_put(root, solids, group, origin, K % "stove_single", Vector2(1.9, -6.3), 0.0)
	_put(root, solids, group, origin, K % "extractorhood", Vector2(1.9, -6.5), 0.0, false, 2.2)
	_put(root, solids, group, origin, K % "kitchentable_A", Vector2(0.2, -2.9))
	_put(root, solids, group, origin, K % "chair_A", Vector2(-1.1, -2.9), 90.0)
	_put(root, solids, group, origin, K % "chair_B", Vector2(1.5, -2.9), -90.0)
	# bedroom: double bed, bedside lamp, wardrobe, rug
	_put(root, solids, group, origin, F % "rug_rectangle_stripes_B", Vector2(6.3, -3.2), 0.0, false, -0.05, 1.4)
	_put(root, solids, group, origin, F % pick.call(["bed_double_A", "bed_double_B"]), Vector2(6.3, -5.6), 0.0)
	_put(root, solids, group, origin, F % "lamp_table", Vector2(4.4, -6.5), 0.0, true, 0.0)
	_put(root, solids, group, origin, F % "cabinet_medium_decorated", Vector2(8.5, -1.5), -90.0)
	_put(root, solids, group, origin, F % "pictureframe_large_B", Vector2(8.85, -4.0), -90.0, false, 2.0)
	# utility room: shelves, a cabinet and crates
	_put(root, solids, group, origin, F % "shelf_A_big", Vector2(6.0, 6.6), 180.0)
	_put(root, solids, group, origin, F % "cabinet_small_decorated", Vector2(4.4, 6.4), 180.0)
	var crates := Batch.new()
	crates.box(Vector3(0.9, 0.7, 0.9), Vector3(5.2, 0.45, 4.6), Color(0.72, 0.55, 0.32))
	crates.box(Vector3(0.8, 0.6, 0.8), Vector3(5.3, 1.1, 4.6), Color(0.66, 0.5, 0.3))
	crates.box(Vector3(0.9, 0.7, 0.9), Vector3(6.3, 0.45, 4.8), Color(0.72, 0.55, 0.32))
	crates.commit(root, false)
	solids.add(Rect2(Vector2(4.7, 4.1), Vector2(2.1, 1.4)), group)
	# bathroom: a bath along the back wall, a mirror over the basin
	_bath(root, solids, group, origin)


static func _bath(root: Node3D, solids: Solids, group: String, origin: Vector3) -> void:
	var batch := Batch.new()
	var white := Color(0.97, 0.97, 0.99)
	batch.box(Vector3(2.7, 0.75, 1.4), Vector3(-7.5, 0.4, -6.25), white)
	batch.box(Vector3(2.3, 0.1, 1.0), Vector3(-7.5, 0.8, -6.25), Color(0.62, 0.82, 0.92))
	batch.box(Vector3(0.1, 0.35, 0.1), Vector3(-8.7, 1.0, -6.25), Color(0.75, 0.77, 0.8))
	batch.box(Vector3(1.4, 1.0, 0.05), Vector3(-4.7, 1.95, -6.95), Color(0.8, 0.9, 0.95))                 # mirror
	batch.box(Vector3(1.5, 1.1, 0.03), Vector3(-4.7, 1.95, -6.97), Color(0.9, 0.9, 0.9))
	batch.commit(root, false)
	solids.add(Rect2(Vector2(origin.x - 8.9, origin.z - 7.0), Vector2(2.8, 1.5)), group)


static func _sofa(batch: Batch, solids: Solids, group: String, origin: Vector3, at: Vector2, colour: Color) -> void:
	batch.box(Vector3(3.6, 0.7, 1.3), Vector3(at.x, 0.5, at.y), colour)
	batch.box(Vector3(3.6, 0.9, 0.35), Vector3(at.x, 1.0, at.y + 0.5), colour.darkened(0.15))
	for s: float in [-1.0, 1.0]:
		batch.box(Vector3(0.35, 0.9, 1.3), Vector3(at.x + s * 1.8, 0.8, at.y), colour.darkened(0.15))
	solids.add(Rect2(Vector2(origin.x + at.x - 1.9, origin.z + at.y - 0.65), Vector2(3.8, 1.3)), group)


## The thing that is wrong lives on a fixture: a sink unit, a toilet, a pipe in the wall, or a boiler.
static func _fixture(batch: Batch, solids: Solids, group: String, origin: Vector3, kind: String, p: Vector2) -> void:
	var steel := Color(0.72, 0.74, 0.78)
	var white := Color(0.96, 0.96, 0.98)
	var pipe := Color(0.85, 0.52, 0.28)
	match kind:
		"sink":
			batch.box(Vector3(2.8, 1.0, 1.1), Vector3(p.x, 0.5, p.y), Color(0.55, 0.38, 0.25))
			batch.box(Vector3(2.9, 0.1, 1.2), Vector3(p.x, 1.05, p.y), Color(0.85, 0.85, 0.88))
			batch.box(Vector3(1.1, 0.12, 0.7), Vector3(p.x, 1.1, p.y), Color(0.55, 0.62, 0.7))
			batch.box(Vector3(0.12, 0.5, 0.12), Vector3(p.x, 1.35, p.y - 0.35), steel)
			batch.box(Vector3(0.12, 0.1, 0.35), Vector3(p.x, 1.55, p.y - 0.2), steel)
			batch.box(Vector3(0.14, 1.2, 0.14), Vector3(p.x + 0.7, 0.55, p.y - 0.4), pipe)
			solids.add(Rect2(Vector2(origin.x + p.x - 1.5, origin.z + p.y - 0.6), Vector2(3.0, 1.2)), group)
		"toilet":
			batch.box(Vector3(0.9, 0.55, 0.7), Vector3(p.x, 0.3, p.y), white)
			batch.box(Vector3(0.5, 0.8, 0.8), Vector3(p.x - 0.5, 0.75, p.y), white)
			batch.box(Vector3(0.7, 0.1, 0.65), Vector3(p.x + 0.1, 0.62, p.y), steel)
			solids.add(Rect2(Vector2(origin.x + p.x - 0.9, origin.z + p.y - 0.5), Vector2(1.6, 1.0)), group)
		"pipe":
			batch.box(Vector3(0.3, 3.0, 0.3), Vector3(p.x - 0.1, 1.5, p.y), pipe)
			batch.box(Vector3(0.3, 0.3, 2.0), Vector3(p.x - 0.1, 2.7, p.y + 0.9), pipe)
			batch.box(Vector3(0.45, 0.45, 0.45), Vector3(p.x - 0.1, 1.6, p.y), steel)
			batch.box(Vector3(1.0, 0.6, 2.4), Vector3(p.x + 0.5, 0.4, p.y), Color(0.75, 0.7, 0.62))     # a radiator under it
			solids.add(Rect2(Vector2(origin.x + p.x - 0.4, origin.z + p.y - 1.1), Vector2(1.2, 2.2)), group)
		"boiler":
			batch.box(Vector3(1.5, 2.6, 1.3), Vector3(p.x, 1.3, p.y), Color(0.85, 0.85, 0.88))
			batch.box(Vector3(0.6, 0.5, 0.05), Vector3(p.x, 1.8, p.y + 0.68), Color(0.2, 0.2, 0.25))
			batch.box(Vector3(0.25, 0.25, 0.06), Vector3(p.x - 0.35, 1.0, p.y + 0.68), Color(0.8, 0.2, 0.15))
			batch.box(Vector3(0.25, 0.25, 0.06), Vector3(p.x + 0.35, 1.0, p.y + 0.68), Color(0.2, 0.5, 0.85))
			batch.box(Vector3(0.2, 0.5, 0.2), Vector3(p.x + 0.4, 2.85, p.y), pipe)
			solids.add(Rect2(Vector2(origin.x + p.x - 0.85, origin.z + p.y - 0.75), Vector2(1.7, 1.5)), group)


## Drips, a beacon and a note on what is needed. Returns {drip, marker, label, tick}.
static func _fault_visual(parent: Node3D, fault: Dictionary, kind: String, facing: Vector3) -> Dictionary:
	var height := {"sink": 1.0, "toilet": 0.7, "pipe": 1.6, "boiler": 1.2}[kind] as float
	var drip := CPUParticles3D.new()
	drip.position = Vector3(0, height, 0) + facing * 0.25
	drip.amount = 24
	drip.lifetime = 0.8
	drip.direction = Vector3(facing.x * 0.6, 0.4, facing.z * 0.6)
	drip.spread = 35.0
	drip.initial_velocity_min = 1.5 if fault.type != "burst" else 4.5
	drip.initial_velocity_max = 2.5 if fault.type != "burst" else 6.5
	drip.gravity = Vector3(0, -9.0, 0)
	var ball := SphereMesh.new()
	ball.radius = 0.06
	ball.height = 0.12
	ball.radial_segments = 4
	ball.rings = 2
	drip.mesh = ball
	drip.material_override = LP.mat(Color(0.4, 0.75, 1.0), 0.8)
	drip.emitting = fault.type != "clog" and fault.type != "boiler"
	parent.add_child(drip)
	var marker := Node3D.new()
	marker.position = Vector3(0, 2.4 if kind != "toilet" else 2.0, 0)
	parent.add_child(marker)
	LP.prism(marker, 4, 0.0, 0.2, 0.4, Color(1.0, 0.3, 0.25), Vector3.ZERO, Vector3(PI, 0, 0), 1.2)
	var label := Label3D.new()
	label.pixel_size = 0.0055
	label.position = Vector3(0, 0.55, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.no_depth_test = false
	marker.add_child(label)
	var smoke: CPUParticles3D = null
	if fault.type == "boiler":
		smoke = CPUParticles3D.new()
		smoke.position = Vector3(0, 2.7, 0)
		smoke.amount = 12
		smoke.lifetime = 1.6
		smoke.direction = Vector3.UP
		smoke.spread = 20.0
		smoke.initial_velocity_min = 0.8
		smoke.initial_velocity_max = 1.4
		smoke.gravity = Vector3.ZERO
		var puff := SphereMesh.new()
		puff.radius = 0.18
		puff.height = 0.36
		puff.radial_segments = 5
		puff.rings = 3
		smoke.mesh = puff
		smoke.material_override = LP.mat(Color(0.25, 0.25, 0.28, 0.6))
		parent.add_child(smoke)
	return {"drip": drip, "marker": marker, "label": label, "smoke": smoke, "node": parent}


## Brings the visuals in line with the job: broken things drip and glow, fixed things go quiet and green.
static func refresh(info: Dictionary, job: Dictionary, time: float) -> void:
	if info.is_empty():
		return
	var valve_open := not bool(job.valve)
	var wheel := (info.valve_node as Node3D).get_node_or_null("wheel") as Node3D
	if wheel:
		wheel.rotation.x = 0.0 if valve_open else PI * 0.25
	var visuals: Array = info.visuals
	for i in visuals.size():
		var fault: Dictionary = job.faults[i]
		var v: Dictionary = visuals[i]
		var broken: bool = fault.state != "fixed"
		var def: Dictionary = Biz.FAULTS[fault.type]
		(v.drip as CPUParticles3D).emitting = broken and def.valve and valve_open
		if v.smoke:
			(v.smoke as CPUParticles3D).emitting = broken
		var marker := v.marker as Node3D
		marker.visible = true
		marker.position.y = (2.4 if info.spots[i].kind != "toilet" else 2.0) + sin(time * 3.0 + i) * 0.08
		marker.rotation.y = time * 1.5
		var label := v.label as Label3D
		if not broken:
			label.text = "Fixed"
			label.modulate = Color(0.4, 1.0, 0.5)
			(marker.get_child(0) as MeshInstance3D).material_override = LP.mat(Color(0.3, 0.9, 0.4), 0.8)
		else:
			var need := ""
			if def.valve and not job.valve:
				need = "Shut the main valve first"
			elif def.part != "" and not fault.part:
				need = "Needs: %s (from the van)" % Biz.PART_NAMES[def.part]
			else:
				need = "Use the %s" % Biz.TOOLS[def.tool].name
			label.text = "%s\n%s" % [def.name, need]
			label.modulate = Color(1.0, 0.92, 0.5)
			(marker.get_child(0) as MeshInstance3D).material_override = LP.mat(Color(1.0, 0.3, 0.25), 1.2)
	var puddle := info.puddle as Node3D
	var size := lerpf(0.01, 7.0, clampf(float(job.water), 0.0, 1.0))
	puddle.scale = Vector3(size * 1.25, 1.0, size * 0.8)
