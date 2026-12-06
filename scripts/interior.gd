class_name Interior
extends RefCounted
## The room behind a customer's door. It is built in a free slot far from the town when a job starts and
## thrown away when it ends. One side is cut away like a dolls' house so the camera can look in.

const W := 18.0           # x from -9 to 9
const D := 14.0           # z from -7 (back) to +7 (front)
const SLOT_SPACING := 80.0
const SLOT_Z := 4000.0

const POOLS := {
	"sink": [Vector2(-5.0, -5.6), Vector2(0.0, -5.6), Vector2(5.0, -5.6)],
	"toilet": [Vector2(-7.7, -1.5), Vector2(-7.7, 2.8)],
	"pipe": [Vector2(8.0, -2.5), Vector2(8.0, 1.8)],
	"boiler": [Vector2(6.8, -5.4), Vector2(-7.2, -5.4)],
}
const FALLBACK := {"sink": ["pipe", "toilet"], "toilet": ["sink", "pipe"], "pipe": ["sink", "toilet"], "boiler": ["pipe", "sink"]}
const VALVE := Vector2(8.2, 5.2)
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


## Builds the room for `job`; returns {root, origin, spawn, exit, valve, spots, label_nodes, drips, puddle}.
## `centre` and `yaw` place the room on the ground where the house stands, with the room's front (+z) facing the street.
static func build(parent: Node3D, job: Dictionary, city_solids: Solids, palette_seed := 0, centre := Vector3.ZERO, yaw := 0.0) -> Dictionary:
	var origin := Vector3.ZERO                       # everything below is in the room's own coordinates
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
	var wall_colour: Color = [Color(0.93, 0.88, 0.76), Color(0.75, 0.85, 0.9), Color(0.9, 0.78, 0.8), Color(0.8, 0.9, 0.78)][rng.randi() % 4]
	var floor_colour: Color = [Color(0.72, 0.55, 0.38), Color(0.8, 0.8, 0.82), Color(0.55, 0.6, 0.7)][rng.randi() % 3]
	var tile := Color(0.9, 0.93, 0.95)
	# floor, back and side walls, the low front wall with a doorway, and a surrounding dark void
	batch.box(Vector3(W + 6.0, 0.3, D + 6.0), Vector3(0, -0.2, 0), Color(0.12, 0.12, 0.16))
	batch.tex = "wood" if floor_colour.r > floor_colour.b + 0.1 else "tiles"
	batch.box(Vector3(W, 0.2, D), Vector3(0, 0.0, 0), floor_colour.lightened(0.15))
	batch.tex = "plaster"
	batch.box(Vector3(W, 0.05, 6.0), Vector3(0, 0.13, -4.0), tile)           # a tiled strip along the back, where the water is
	batch.box(Vector3(W + 0.6, 3.6, 0.5), Vector3(0, 1.8, -D * 0.5 - 0.25), wall_colour)
	batch.box(Vector3(0.5, 3.6, D + 0.5), Vector3(-W * 0.5 - 0.25, 1.8, 0), wall_colour)
	batch.box(Vector3(0.5, 3.6, D + 0.5), Vector3(W * 0.5 + 0.25, 1.8, 0), wall_colour)
	batch.box(Vector3(W * 0.5 - 1.5, 0.9, 0.5), Vector3(-(W * 0.25 + 0.75), 0.45, D * 0.5 + 0.25), wall_colour.darkened(0.15))
	batch.box(Vector3(W * 0.5 - 1.5, 0.9, 0.5), Vector3(W * 0.25 + 0.75, 0.45, D * 0.5 + 0.25), wall_colour.darkened(0.15))
	batch.box(Vector3(W, 0.18, 0.2), Vector3(0, 3.5, -D * 0.5 + 0.1), wall_colour.darkened(0.25))
	batch.tex = ""
	# a window with a view of the sky, and a picture
	batch.box(Vector3(3.2, 1.8, 0.1), Vector3(-1.5, 2.2, -D * 0.5 + 0.03), Color(0.65, 0.85, 1.0))
	batch.box(Vector3(1.6, 1.2, 0.1), Vector3(-5.0, 2.4, -D * 0.5 + 0.03), Color(0.9, 0.6, 0.3))
	solids.add(Rect2(Vector2(origin.x - W * 0.5 - 1.0, origin.z - D * 0.5 - 1.0), Vector2(W + 2.0, 1.0)), group)
	solids.add(Rect2(Vector2(origin.x - W * 0.5 - 1.0, origin.z - D * 0.5), Vector2(1.0, D + 1.0)), group)
	solids.add(Rect2(Vector2(origin.x + W * 0.5, origin.z - D * 0.5), Vector2(1.0, D + 1.0)), group)
	solids.add(Rect2(Vector2(origin.x - W * 0.5, origin.z + D * 0.5), Vector2(W * 0.5 - 1.5, 1.0)), group)
	solids.add(Rect2(Vector2(origin.x + 1.5, origin.z + D * 0.5), Vector2(W * 0.5 - 1.5, 1.0)), group)
	# furniture that does not matter: real models from the CC0 furniture and kitchen packs
	batch.box(Vector3(1.6, 1.2, 0.1), Vector3(-5.0, 2.4, -D * 0.5 + 0.03), wall_colour.darkened(0.08))
	_decorate(root, solids, group, origin, rng)
	batch.commit(root, false)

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
			spot = Vector2(-7.7 + i, 5.0)
			spot_kind = "sink"
		_fixture(fixture_batch, solids, group, origin, spot_kind, spot)
		var facing := Vector3(0, 0, 1)
		if spot.x < -6.0:
			facing = Vector3(1, 0, 0)
		elif spot.x > 6.0 and spot_kind == "pipe":
			facing = Vector3(-1, 0, 0)
		var stand := Vector3(spot.x, 0, spot.y) + facing * 1.7
		if spot_kind == "boiler":
			stand = Vector3(spot.x - (1.0 if spot.x > 0 else -1.0) * 0.0, 0, spot.y + 1.8)
		var node := Node3D.new()
		node.position = Vector3(spot.x, 0, spot.y)
		root.add_child(node)
		var visual := _fault_visual(node, fault, spot_kind, facing)
		visuals.append(visual)
		spots.append({"pos": solids.world(stand), "kind": spot_kind, "node": node})
	fixture_batch.commit(root, false)
	# the main valve by the door
	var valve_node := Node3D.new()
	valve_node.position = Vector3(VALVE.x, 0, VALVE.y)
	root.add_child(valve_node)
	LP.box(valve_node, Vector3(0.3, 1.6, 0.3), Color(0.55, 0.57, 0.6), Vector3(0, 0.8, 0))
	var wheel := LP.prism(valve_node, 8, 0.45, 0.45, 0.12, Color(0.85, 0.15, 0.15), Vector3(-0.3, 1.5, 0), Vector3(0, 0, PI * 0.5))
	wheel.name = "wheel"
	var sign_ := Label3D.new()
	sign_.text = "MAIN VALVE"
	sign_.pixel_size = 0.012
	sign_.position = Vector3(0, 2.2, 0)
	sign_.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_.outline_size = 6
	valve_node.add_child(sign_)
	solids.add(Rect2(Vector2(origin.x + VALVE.x - 0.3, origin.z + VALVE.y - 0.3), Vector2(0.6, 0.6)), group)
	# the water on the floor
	var puddle := LP.prism(root, 10, 1.0, 1.0, 0.04, Color(0.35, 0.65, 0.95, 0.65), Vector3(0.0, 0.17, -2.0))
	puddle.scale = Vector3(0.01, 1, 0.01)
	puddle.name = "puddle"
	return {"root": root, "origin": centre, "yaw": yaw, "spawn": solids.world(Vector3(0, 0, D * 0.5 - 2.2)), "exit": solids.world(Vector3(0, 0, D * 0.5 + 0.9)),
			"valve": solids.world(Vector3(VALVE.x - 1.4, 0, VALVE.y)), "valve_node": valve_node, "spots": spots, "visuals": visuals,
			"puddle": puddle, "group": group}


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
	# living corner: rug, sofa with cushions, coffee table, armchair, lamp
	var rug: String = pick.call(["rug_rectangle_A", "rug_rectangle_B", "rug_rectangle_stripes_A", "rug_rectangle_stripes_B", "rug_oval_A", "rug_oval_B"])
	_put(root, solids, group, origin, F % rug, Vector2(1.5, 1.2), 0.0, false, -0.05, 1.6)
	_put(root, solids, group, origin, F % "couch_pillows", Vector2(1.5, 3.7), 180.0)
	_put(root, solids, group, origin, F % pick.call(["table_low", "table_small"]), Vector2(1.5, 1.2))
	_put(root, solids, group, origin, F % pick.call(["armchair", "armchair_pillows"]), Vector2(-2.5, 1.3), 90.0)
	_put(root, solids, group, origin, F % "lamp_standing", Vector2(-3.4, 3.8))
	_put(root, solids, group, origin, F % pick.call(["cactus_medium_A", "cactus_medium_B"]), Vector2(5.4, 5.8))
	# along the walls
	_put(root, solids, group, origin, F % pick.call(["shelf_B_large_decorated", "shelf_A_big"]), Vector2(8.5, -0.35), -90.0)
	_put(root, solids, group, origin, F % pick.call(["shelf_B_small_decorated", "cabinet_medium_decorated"]), Vector2(-8.5, 0.6), 90.0)
	_put(root, solids, group, origin, F % "cabinet_small_decorated", Vector2(-2.6, -6.5))
	_put(root, solids, group, origin, F % "cabinet_medium_decorated", Vector2(2.6, -6.4))
	_put(root, solids, group, origin, F % "pictureframe_large_A", Vector2(-5.0, -6.85), 0.0, false, 2.0)
	_put(root, solids, group, origin, F % "pictureframe_medium", Vector2(2.6, -6.85), 0.0, false, 2.6)
	_put(root, solids, group, origin, F % "pictureframe_small_B", Vector2(-8.85, -3.3), 90.0, false, 2.4)
	_put(root, solids, group, origin, F % "pictureframe_large_B", Vector2(8.85, -5.0), -90.0, false, 2.4)
	# the front-left corner is a kitchen run or a bedroom, depending on the house
	if rng.randf() < 0.65:
		var x := -8.4
		for part: String in ["fridge_B", "kitchencounter_straight_A", "stove_single", "kitchencounter_sink", "kitchencabinet"]:
			var sz := _put(root, solids, group, origin, K % part, Vector2(x, 6.2), 180.0)
			x += sz.x * 0.5
			# step along by this piece's half width and the next one's (approximated by this one's)
			x += sz.x * 0.5
		_put(root, solids, group, origin, K % "extractorhood", Vector2(-4.9, 6.45), 180.0, false, 2.6)
		_put(root, solids, group, origin, K % "kitchentable_A", Vector2(-5.2, 4.2))
		_put(root, solids, group, origin, K % "chair_A", Vector2(-6.4, 4.2), 90.0)
		_put(root, solids, group, origin, K % "chair_B", Vector2(-4.0, 4.2), -90.0)
	else:
		_put(root, solids, group, origin, F % pick.call(["bed_double_A", "bed_double_B"]), Vector2(-5.6, 5.4), 180.0)
		_put(root, solids, group, origin, F % "lamp_table", Vector2(-3.7, 6.2), 0.0, true, 0.0)
		_put(root, solids, group, origin, F % "chair_stool", Vector2(-3.2, 4.6))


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
			batch.box(Vector3(0.2, 0.8, 0.2), Vector3(p.x + 0.4, 3.0, p.y), pipe)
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
	marker.position = Vector3(0, 3.0 if kind != "toilet" else 2.4, 0)
	parent.add_child(marker)
	LP.prism(marker, 4, 0.0, 0.35, 0.7, Color(1.0, 0.3, 0.25), Vector3.ZERO, Vector3(PI, 0, 0), 1.2)
	var label := Label3D.new()
	label.pixel_size = 0.011
	label.position = Vector3(0, 0.9, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.no_depth_test = true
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
		marker.position.y = (3.0 if info.spots[i].kind != "toilet" else 2.4) + sin(time * 3.0 + i) * 0.12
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
