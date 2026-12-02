class_name Wasteland
extends Stage
## The open country outside the gate: scrap to strip, three gangs to fight, their garages to raid
## and, once a week, the supply train.

signal pause_requested
signal went_home(report: Dictionary)   # {scrap, parts, wrecked}

const HALF := 150.0
const HOME := Vector2(0.0, 128.0)
const RAIL_Z := -34.0
const GARAGE_AT := [Vector2(-96.0, -94.0), Vector2(98.0, -90.0), Vector2(104.0, 50.0)]
const GARAGE_HALF := 15.0
const PILES := 26
const TRAIN_HALT := 8.0           # where the locomotive stands
const WALK := 1.45
const RUN := 3.9
const MAP_SIZE := 230.0
## what each gang's drivers wear
const DRIVERS := [
	{"face": "Male_Adult_04", "outfit": "Male_Adult_04"},
	{"face": "Delivery_Male_01", "outfit": "Delivery_Male_01"},
	{"face": "Male_Adult_05", "outfit": "Male_Adult_20"},
]

var career: Career
var look: Dictionary
var active := true
var sensitivity := 1.0
var played := 0.0
var done := false                 # wrecked, or already on the way home

var car: Car                      # yours
var foes: Array[Car] = []
var walker: Person
var on_foot := false
var foot := Vector2.ZERO
var heading := 0.0
var health := 100.0
var load_scrap := 0
var load_parts := 0

var walls: Array = []             # {at, half, turn}
var rounds: Array = []            # {at, r}
var piles: Array = []             # {pos, scrap, parts, node, marker, solid}
var crates: Array = []            # {pos, scrap, parts, node, age}
var garages: Array = []           # {gang, at, towers, stash, flag, sign, held, spawn_wait, gate}
var wagons: Array = []            # {node, door, head, at, hp, most, cooldown, index}
var shots: Array = []             # {at, velocity, damage, owner, life, node}
var locked: Variant = null        # what the guns are on: a Car, tower or wagon
var aim_point := Vector3.ZERO
var hold := 0.0                   # progress of holding E, 0..1

var hud: Hud
var fx: Fx
var sfx: Sfx

var _yaw := 0.0
var _orbit := 0.0
var _pitch := -0.2
var _idle_look := 10.0
var _time := 0.0
var _shake := 0.0
var _leaving := -1.0
var _since_hit := 10.0
var _pile_wait := 25.0
var _stride := 0.0
var _car_dust: Dictionary = {}    # car -> particles
var _locomotive: Node3D
var _rng := RandomNumberGenerator.new()
var _ready_to_play := false


# ------------------------------------------------------------------ setting up

## `run` is empty for a fresh trip, or what run_state() saved. The wasteland must be in the tree.
func setup(career_: Career, look_: Dictionary, kind: String, run := {}) -> void:
	career = career_
	look = Looks.clean(look_)
	_rng.randomize()
	for child in get_children():
		if child is WorldEnvironment:
			child.environment.fog_density = 0.0024
		elif child is DirectionalLight3D and child.shadow_enabled:
			child.directional_shadow_max_distance = 60.0
	fx = Fx.new()
	add_child(fx)
	sfx = Sfx.new()
	add_child(sfx)
	hud = Hud.new()
	add_child(hud)
	hud.wasteland = self

	for gang in Career.GANGS.size():
		_build_garage(gang)
	var attempts := 0
	while piles.size() < PILES and attempts < 600:
		attempts += 1
		_add_pile()

	var at := HOME + Vector2(0.0, -7.0)
	var yaw := 0.0
	var saved: Variant = run.get("pos")
	if saved is Array and saved.size() == 2:
		at = Vector2(float(saved[0]), float(saved[1])).clamp(Vector2(-HALF, -HALF), Vector2(HALF, HALF))
		yaw = float(run.get("yaw", 0.0))
	car = _make_car(kind, -1, Career.GANGS[0].colour, career.levels[kind], career.vehicle_stats(kind), at, yaw)
	car.node.name = "Yours"
	var colour: Color = {"buggy": Color(0.1, 0.5, 0.85), "hauler": Color(0.93, 0.66, 0.06), "rig": Color(0.1, 0.38, 0.7)}[kind]
	_repaint(car, colour)
	car.hp = clampf(float(run.get("hp", car.stats.hp)), 1.0, car.stats.hp)
	load_scrap = int(run.get("scrap", 0))
	load_parts = int(run.get("parts", 0))
	walker = Person.new()
	car.parts.seat.add_child(walker)
	walker.build(look)
	Rides.seat_person(car.parts, walker)
	walker.visible = not car.parts.has("enclosed")
	_push_car(car)
	car.place(0.0)
	_yaw = car.yaw

	for gang in Career.GANGS.size():
		if career.is_held(gang):
			continue
		var count := 1 if career.stats.wrecked == 0 else 2
		for i in count:
			var towards: Vector2 = (-GARAGE_AT[gang]).normalized()
			var spot: Vector2 = GARAGE_AT[gang] + towards.rotated(_rng.randf_range(-0.7, 0.7)) * _rng.randf_range(26.0, 48.0)
			if spot.distance_to(car.pos) > 55.0:
				_spawn_foe(gang, spot)
	_ready_to_play = true
	camera.fov = 62.0
	camera.current = true
	_move_camera(1.0, true)
	hud.status(career)
	hud.banner("THE WASTELAND", "Strip scrap, watch for gangs, and get back through the south gate to bank it", 4.0)


## The built vehicle keeps its gang's palette; yours is rebuilt in your own colours.
func _repaint(vehicle: Car, colour: Color) -> void:
	var old: Node3D = vehicle.node
	vehicle.parts = Rides.build(vehicle.kind, career.levels[vehicle.kind], colour)
	vehicle.node = vehicle.parts.root
	add_child(vehicle.node)
	if _car_dust.has(vehicle):
		_car_dust[vehicle] = fx.dust(vehicle.node, Vector3(0, 0.15, vehicle.half.y * 0.85))
	remove_child(old)
	old.queue_free()


func _make_car(kind: String, gang: int, colour: Color, levels: Dictionary, stats_: Dictionary, at: Vector2,
		yaw: float) -> Car:
	var vehicle := Car.new(kind, colour, levels, stats_, self)
	vehicle.gang = gang
	vehicle.pos = at
	vehicle.yaw = yaw
	vehicle.aim = yaw
	vehicle.place(0.0)
	_car_dust[vehicle] = fx.dust(vehicle.node, Vector3(0, 0.15, vehicle.half.y * 0.85))
	return vehicle


func _spawn_foe(gang: int, at: Vector2) -> Car:
	var tier := career.gang_tier(gang)
	var kind := "rival"
	if tier >= 9 and _rng.randf() < 0.3:
		kind = "rig"
	elif tier >= 5 and _rng.randf() < 0.6:
		kind = "hauler"
	var bulk: float = {"rival": 1.0, "hauler": 1.5, "rig": 2.4}[kind]
	var stats_ := {"hp": (55.0 + 27.0 * tier) * bulk, "top": minf(14.0 + 0.55 * tier, 21.0), "accel": 8.0,
			"damage": (2.0 + 0.7 * tier) * (1.3 if kind == "rig" else 1.0), "gap": 0.46, "turn": 0.58, "grip": 1.1}
	var foe := _make_car(kind, gang, Career.GANGS[gang].colour,
			{"armour": mini(tier, 9), "engine": tier, "gun": 5 if tier >= 7 else 0}, stats_, at,
			_rng.randf() * TAU - PI)
	foe.goal = at
	foe.circling = 1.0 if _rng.randf() < 0.5 else -1.0
	foe.raider = _rng.randf() < 0.65
	var dress: Dictionary = DRIVERS[gang].duplicate()
	dress.mask = "bandana"
	dress.mask_colour = "#" + (Career.GANGS[gang].colour as Color).darkened(0.25).to_html(false)
	dress.bag = "none"
	dress.legs_colour = ""
	foe.driver = Rides.seat_driver(foe.parts, Looks.clean(dress))
	foe.driver.visible = not foe.parts.has("enclosed")
	foes.append(foe)
	return foe


# ------------------------------------------------------------------ the land

func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var ground := PlaneMesh.new()
	ground.size = Vector2(1100, 1100)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = ground
	floor_.material_override = Scenery.surface("sand_diff.jpg", "sand_nor.jpg", 0.28, Color(1.0, 0.85, 0.7))
	add_child(floor_)

	# worn tracks from the gate to the crossing and on to each garage
	var track := Scenery.surface("sand_diff.jpg", "sand_nor.jpg", 0.55, Color(0.62, 0.48, 0.38))
	var roads := [[HOME, Vector2(0, RAIL_Z - 14.0)]]
	for at: Vector2 in GARAGE_AT:
		roads.append([Vector2(0, RAIL_Z - 14.0) if at.y < RAIL_Z else Vector2(0, 44.0), at + _gate_way(at) * GARAGE_HALF])
	for i in roads.size():
		var from: Vector2 = roads[i][0]
		var to: Vector2 = roads[i][1]
		var strip := PlaneMesh.new()
		strip.size = Vector2(6.5, from.distance_to(to))
		var node := MeshInstance3D.new()
		node.mesh = strip
		node.material_override = track
		node.position = Vector3((from.x + to.x) * 0.5, 0.006 + i * 0.002, (from.y + to.y) * 0.5)
		node.rotation.y = atan2(to.x - from.x, to.y - from.y)
		add_child(node)

	_rocks(rng)
	_rails(rng)
	_home()
	# stripped hulks lying where they died
	var colours := [Color(0.34, 0.2, 0.12), Color(0.22, 0.28, 0.24), Color(0.4, 0.3, 0.14), Color(0.28, 0.3, 0.34)]
	var placed := 0
	while placed < 16:
		var at := Vector2(rng.randf_range(-HALF + 8, HALF - 8), rng.randf_range(-HALF + 8, HALF - 8))
		if not _open_ground(at, 6.0):
			continue
		placed += 1
		var hulk := Rides.build(["buggy", "hauler"][rng.randi() % 2], {"wreck": true, "wear": 0.97}, colours[rng.randi() % 4])
		add_child(hulk.root)
		hulk.root.position = Vector3(at.x, -0.5, at.y)
		hulk.root.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		rounds.append({"at": at, "r": 1.8})
	for i in 40:
		var at := Vector2(rng.randf_range(-HALF + 6, HALF - 6), rng.randf_range(-HALF + 6, HALF - 6))
		if not _open_ground(at, 3.0):
			continue
		if i % 2 == 0:
			_prop("barrel/barrel_03_1k.gltf", Vector3(at.x, 0.0, at.y), rng.randf() * TAU)
			rounds.append({"at": at, "r": 0.4})
		else:
			var tyre := _prop("tyre/old_tyre_1k.gltf", Vector3(at.x, 0.12, at.y), rng.randf() * TAU)
			tyre.rotation.x = PI / 2.0


static func _gate_way(at: Vector2) -> Vector2:
	# each garage opens on whichever side faces the middle of the map
	var inward := -at
	if absf(inward.x) > absf(inward.y):
		return Vector2(signf(inward.x), 0.0)
	return Vector2(0.0, signf(inward.y))


## True where scenery may stand without blocking a road, the railway, a garage or home.
func _open_ground(at: Vector2, room: float) -> bool:
	if absf(at.y - RAIL_Z) < 5.0 + room:
		return false
	if absf(at.x) < 5.0 + room and at.y > RAIL_Z - 20.0:
		return false
	if at.distance_to(HOME) < 18.0 + room:
		return false
	for centre: Vector2 in GARAGE_AT:
		if at.distance_to(centre) < GARAGE_HALF + 9.0 + room:
			return false
		var from := Vector2(0, RAIL_Z - 14.0) if centre.y < RAIL_Z else Vector2(0, 44.0)
		var near := Geometry2D.get_closest_point_to_segment(at, from, centre + _gate_way(centre) * GARAGE_HALF)
		if at.distance_to(near) < 3.5 + room:
			return false
	for solid: Dictionary in rounds:
		if at.distance_to(solid.at) < solid.r + room:
			return false
	return true


func _rocks(rng: RandomNumberGenerator) -> void:
	var stone := Scenery.surface("sand_diff.jpg", "rust_nor.jpg", 0.5, Color(0.55, 0.36, 0.27))
	var shapes := [Scenery.rock(3), Scenery.rock(8), Scenery.rock(15), Scenery.rock(27)]
	var places := [[], [], [], []]
	# pebbles and stones to drive over
	for i in 900:
		var at := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		if absf(at.y - RAIL_Z) < 4.0:
			continue
		var size := rng.randf_range(0.07, 0.28)
		places[i % 4].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size),
				Vector3(at.x, size * 0.1, at.y)))
	# boulders that stop you, singly and in huddles
	var clusters := 0
	var tries := 0
	while clusters < 34 and tries < 500:
		tries += 1
		var middle := Vector2(rng.randf_range(-HALF + 5, HALF - 5), rng.randf_range(-HALF + 5, HALF - 5))
		if not _open_ground(middle, 6.0):
			continue
		clusters += 1
		for i in rng.randi_range(1, 4):
			var at := middle + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			var size := rng.randf_range(0.8, 2.6)
			places[rng.randi() % 4].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size,
					size * rng.randf_range(0.7, 1.3), size)), Vector3(at.x, size * 0.15, at.y)))
			rounds.append({"at": at, "r": size * 0.95})
	# the mesas that wall the basin in
	for i in 74:
		var side := i % 4
		var along := lerpf(-HALF - 20.0, HALF + 20.0, float(i / 4) / 18.0) + rng.randf_range(-6.0, 6.0)
		var out := HALF + rng.randf_range(15.0, 32.0)
		var at: Vector2 = [Vector2(along, -out), Vector2(out, along), Vector2(along, out), Vector2(-out, along)][side]
		if absf(at.y - RAIL_Z) < 20.0 and absf(at.x) > HALF:
			continue
		var size := rng.randf_range(10.0, 19.0)
		places[rng.randi() % 4].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size,
				size * rng.randf_range(0.6, 1.5), size)), Vector3(at.x, size * 0.12, at.y)))
	for k in 4:
		Scenery.many(self, shapes[k], stone, places[k])


func _rails(rng: RandomNumberGenerator) -> void:
	var steel := Rides.paint(Color(0.2, 0.185, 0.17), 0.8, 0.65)
	var wood := Rides.plain(Color(0.13, 0.08, 0.05), 0.95)
	for z: float in [-0.72, 0.72]:
		_box(Vector3(640.0, 0.13, 0.09), Vector3(0.0, 0.12, RAIL_Z + z), steel)
	var sleeper := BoxMesh.new()
	sleeper.size = Vector3(0.28, 0.09, 2.3)
	var places := []
	for i in 640:
		places.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.04, 0.04)), Vector3(-320.0 + i, 0.035, RAIL_Z)))
	Scenery.many(self, sleeper, wood, places, false)
	# water tower where the train stops
	var at := Vector3(20.0, 0.0, RAIL_Z - 9.0)
	var s := Sculpt.new()
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			s.tube(steel, [at + Vector3(x * 1.25, 0, z * 1.25), at + Vector3(x, 5.2, z)], 0.14, 8)
		s.tube(steel, [at + Vector3(x, 1.0, -1.7), at + Vector3(x, 4.6, 1.5)], 0.06, 6)
		s.tube(steel, [at + Vector3(-1.7, 1.0, x), at + Vector3(1.5, 4.6, x)], 0.06, 6)
	var tank := Rides.paint(Color(0.5, 0.3, 0.16), 0.9)
	s.disc(tank, at + Vector3(0, 6.5, 0), Vector3.UP, 2.3, 2.8, 20)
	s.lathe(steel, [Vector2(0.0, 2.5), Vector2(1.0, 0.0)], at + Vector3(0, 7.9, 0), Vector3.UP, 20)
	for y: float in [5.5, 6.5, 7.5]:
		s.disc(steel, at + Vector3(0, y, 0), Vector3.UP, 2.34, 0.1, 20)
	s.tube(steel, [at + Vector3(0, 5.2, 1.8), at + Vector3(0, 4.4, 4.2), at + Vector3(0, 3.8, 5.6)], 0.14, 8)
	s.commit(self)
	Scenery.sign_(self, "WATER STOP", at + Vector3(0, 6.5, 2.38), 0.0, 0.55)
	rounds.append({"at": Vector2(at.x, at.z), "r": 2.2})


func _home() -> void:
	var iron := Scenery.surface("iron_diff.jpg", "iron_nor.jpg", 0.55)
	var wood := Rides.plain(Color(0.14, 0.08, 0.045), 0.95)
	var sheet := BoxMesh.new()
	sheet.size = Vector3(1.14, 1.0, 0.06)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var places := []
	var z := HOME.y + 8.0
	for i in 40:
		var x := -23.4 + i * 1.2
		if absf(x) < 5.2:
			continue
		var tall := rng.randf_range(2.4, 3.3)
		places.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)).scaled_local(Vector3(1, tall, 1)),
				Vector3(x, tall * 0.5, z)))
	Scenery.many(self, sheet, iron, places)
	walls.append({"at": Vector2(-14.5, z), "half": Vector2(9.4, 0.25), "turn": 0.0})
	walls.append({"at": Vector2(14.5, z), "half": Vector2(9.4, 0.25), "turn": 0.0})
	walls.append({"at": Vector2(0.0, z + 1.0), "half": Vector2(5.2, 0.25), "turn": 0.0})
	for x: float in [-5.0, 5.0]:
		_box(Vector3(0.4, 5.2, 0.4), Vector3(x, 2.6, z), wood)
	_box(Vector3(10.6, 0.35, 0.3), Vector3(0, 5.1, z), wood)
	Scenery.sign_(self, "HOME YARD", Vector3(0, 4.35, z - 0.2), PI, 1.2)
	_box(Vector3(10.0, 3.0, 0.1), Vector3(0, 1.5, z + 1.0), Scenery.surface("iron_diff.jpg", "iron_nor.jpg", 0.55,
			Color(0.55, 0.62, 0.7)))
	for x: float in [-6.0, 6.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(x, 3.6, z - 1.0)
		lamp.light_color = Color(0.5, 0.75, 1.0)
		lamp.light_energy = 2.0
		lamp.omni_range = 9.0
		add_child(lamp)


func _build_garage(gang: int) -> void:
	var at: Vector2 = GARAGE_AT[gang]
	var colour: Color = Career.GANGS[gang].colour
	var iron := Scenery.surface("iron_diff.jpg", "iron_nor.jpg", 0.55)
	var banner := Rides.paint(colour, 0.6)
	var way := _gate_way(at)
	var rng := RandomNumberGenerator.new()
	rng.seed = 200 + gang
	var sheet := BoxMesh.new()
	sheet.size = Vector3(1.2, 1.0, 0.08)
	var plain_places := []
	var painted := []
	for side: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		var along := Vector2(-side.y, side.x)
		var middle := at + side * GARAGE_HALF
		var turn := atan2(side.x, side.y)
		var open := side == way
		for i in 26:
			var offset := -GARAGE_HALF + 0.6 + i * 1.19
			if open and absf(offset) < 5.5:
				continue
			var spot := middle + along * offset
			var tall := rng.randf_range(2.3, 3.0)
			var place := Transform3D(Basis(Vector3.UP, turn + rng.randf_range(-0.05, 0.05)).scaled_local(Vector3(1, tall, 1)),
					Vector3(spot.x, tall * 0.5, spot.y))
			(painted if i % 6 == 2 else plain_places).append(place)
		var thick := 0.25
		var segments := [[-GARAGE_HALF, -5.5], [5.5, GARAGE_HALF]] if open else [[-GARAGE_HALF, GARAGE_HALF]]
		for segment: Array in segments:
			var centre: Vector2 = middle + along * ((segment[0] + segment[1]) * 0.5)
			var long: float = (segment[1] - segment[0]) * 0.5
			var half := Vector2(long, thick) if side.x == 0.0 else Vector2(thick, long)
			walls.append({"at": centre, "half": half, "turn": 0.0})
	Scenery.many(self, sheet, iron, plain_places)
	Scenery.many(self, sheet, banner, painted)

	# gate posts and name board
	var gate := at + way * GARAGE_HALF
	var across := Vector2(-way.y, way.x)
	var wood := Rides.plain(Color(0.14, 0.08, 0.045), 0.95)
	for k: float in [-5.7, 5.7]:
		var post := gate + across * k
		_box(Vector3(0.35, 5.6, 0.35), Vector3(post.x, 2.8, post.y), wood)
	var beam := _box(Vector3(11.6, 0.3, 0.25), Vector3(gate.x, 5.5, gate.y), wood)
	beam.rotation.y = atan2(way.x, way.y)
	var facing := atan2(way.x, way.y)
	var sign_at := gate + way * 0.25
	var board := Scenery.sign_(self, String(Career.GANGS[gang].name).to_upper(), Vector3(sign_at.x, 4.65, sign_at.y), facing,
			1.05, colour.lightened(0.15))

	# flag on a tall pole at the back
	var pole := at - way * (GARAGE_HALF - 2.0) + across * 5.0
	_box(Vector3(0.16, 9.0, 0.16), Vector3(pole.x, 4.5, pole.y), wood)
	var cloth := _box(Vector3(2.8, 1.7, 0.05), Vector3(pole.x + 1.45, 8.0, pole.y), Rides.plain(colour, 0.9))

	# the storeroom: crates under a lean-to in the middle
	var stash := Node3D.new()
	stash.position = Vector3(at.x, 0.0, at.y)
	add_child(stash)
	var s := Sculpt.new()
	var timber := Rides.paint(Color(0.38, 0.24, 0.12), 0.8)
	for crate: Array in [[Vector3(-0.8, 0.5, 0.0), 1.0, 0.2], [Vector3(0.55, 0.45, 0.3), 0.9, -0.35],
			[Vector3(-0.1, 1.32, 0.05), 0.65, 0.6], [Vector3(0.3, 0.35, -0.9), 0.7, 0.1]]:
		var turn := Basis(Vector3.UP, crate[2])
		var size: float = crate[1]
		s.block(timber, Vector3.ONE * size, crate[0], turn, 0.04)
		s.block(banner, Vector3(size * 1.03, size * 0.12, size * 1.03), crate[0], turn, 0.01)
	s.commit(stash)
	var beacon := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.1
	beam_mesh.bottom_radius = 0.45
	beam_mesh.height = 14.0
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	beacon.mesh = beam_mesh
	beacon.material_override = Rides.plain(Color(1.0, 0.8, 0.25, 0.28), 1.0, 0.0, 2.0)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.position.y = 8.5
	stash.add_child(beacon)
	rounds.append({"at": at, "r": 1.5})
	var garage := {"gang": gang, "at": at, "towers": [], "stash": stash, "beacon": beacon, "flag": cloth, "sign": board,
			"held": false, "spawn_wait": 20.0, "gate": gate + way * 6.0}
	garages.append(garage)
	_man_towers(garage)


## Puts up whatever towers a garage should have right now.
func _man_towers(garage: Dictionary) -> void:
	var gang: int = garage.gang
	for tower: Dictionary in garage.towers:
		rounds.erase(tower.solid)
		tower.node.queue_free()
	garage.towers.clear()
	garage.held = career.is_held(gang)
	var colour: Color = Color(0.1, 0.5, 0.85) if garage.held else Career.GANGS[gang].colour
	(garage.flag as MeshInstance3D).material_override = Rides.plain(colour, 0.9)
	var title: String = "YOURS" if garage.held else String(Career.GANGS[gang].name).to_upper()
	(garage.sign as Label3D).text = title
	(garage.sign as Label3D).modulate = colour.lightened(0.15)
	garage.stash.visible = not garage.held
	if garage.held:
		return
	var tier := career.gang_tier(gang)
	var count := 2 + (1 if tier >= 4 else 0) + (1 if tier >= 8 else 0)
	var way := _gate_way(garage.at)
	var across := Vector2(-way.y, way.x)
	var spots := [way * 10.5 + across * 9.5, way * 10.5 - across * 9.5, -way * 10.5 + across * 9.5, -way * 10.5 - across * 9.5]
	var record: Array = career.garages[gang].towers
	while record.size() < count:
		record.append(false)
	for i in count:
		var spot: Vector2 = garage.at + spots[i]
		var built := Scenery.gun_tower(self, spot, colour)
		var most := 120.0 + 60.0 * tier
		var tower := {"gang": gang, "index": i, "pos": spot, "node": built.node, "head": built.head, "hp": most, "most": most,
				"cooldown": _rng.randf(), "alive": true, "solid": {"at": spot, "r": 1.6}}
		rounds.append(tower.solid)
		garage.towers.append(tower)
		if record[i]:
			_fell_tower(tower, false)


func towers_left(gang: int) -> int:
	return garages[gang].towers.filter(func(t: Dictionary) -> bool: return t.alive).size()


func _fell_tower(tower: Dictionary, loudly: bool) -> void:
	tower.alive = false
	tower.hp = 0.0
	(tower.head as Node3D).visible = false
	fx.smoke(tower.node, Vector3(0, 4.6, 0))
	career.garages[tower.gang].towers[tower.index] = true
	if loudly:
		var at := Vector3(tower.pos.x, 5.0, tower.pos.y)
		fx.explosion(at, 1.2)
		_sound("boom", at)
		var left := towers_left(tower.gang)
		hud.tell("Tower down. %d to go." % left if left > 0 else "The %s storeroom is open. Strip it!" % Career.GANGS[tower.gang].name)


# ------------------------------------------------------------------ scrap and crates

func _add_pile() -> void:
	var at := Vector2(_rng.randf_range(-HALF + 8, HALF - 8), _rng.randf_range(-HALF + 8, HALF - 8))
	if not _open_ground(at, 3.5) or at.distance_to(HOME) < 34.0:
		return
	if car and at.distance_to(car.pos) < 60.0:
		return
	for pile: Dictionary in piles:
		if pile.pos.distance_to(at) < 15.0:
			return
	var node := Scenery.scrap_heap(_rng)
	node.position = Vector3(at.x, 0.0, at.y)
	add_child(node)
	var marker := _marker(Color(1.0, 0.75, 0.15), 0.32)
	node.add_child(marker)
	marker.position.y = 2.6
	# the further from home, the richer the heap
	var far := clampf(at.distance_to(HOME) / 250.0, 0.0, 1.0)
	var solid := {"at": at, "r": 1.25}
	rounds.append(solid)
	piles.append({"pos": at, "scrap": int(22 + 40 * far + _rng.randi() % 16), "parts": 1 if _rng.randf() < 0.18 + far * 0.45 else 0,
			"node": node, "marker": marker, "solid": solid})


func _marker(colour: Color, size: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.6
	mesh.height = size * 1.8
	mesh.radial_segments = 4
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Rides.plain(colour, 0.4, 0.0, 2.2)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func drop_crate(at: Vector2, scrap: int, parts_: int) -> void:
	var node := Node3D.new()
	node.position = Vector3(at.x, 0.0, at.y)
	add_child(node)
	var s := Sculpt.new()
	var timber := Rides.paint(Color(0.38, 0.24, 0.12), 0.8)
	var band := Rides.paint(Color(0.8, 0.58, 0.08), 0.5)
	s.block(timber, Vector3(0.8, 0.6, 0.8), Vector3(0, 0.3, 0), Basis(Vector3.UP, _rng.randf() * TAU), 0.05)
	s.block(band, Vector3(0.85, 0.12, 0.3), Vector3(0, 0.46, 0), Basis(Vector3.UP, _rng.randf() * TAU), 0.02)
	s.commit(node)
	var marker := _marker(Color(0.35, 0.95, 0.55), 0.24)
	node.add_child(marker)
	marker.position.y = 1.6
	crates.append({"pos": at, "scrap": scrap, "parts": parts_, "node": node, "marker": marker, "age": 0.0})


## Puts as much into the cargo space as will fit; returns the scrap that did.
func take(scrap: int, parts_: int) -> int:
	var room: int = maxi(int(car.stats.cargo) - load_scrap, 0)
	var got := mini(scrap, room)
	load_scrap += got
	load_parts += parts_
	if got < scrap:
		hud.tell("Cargo full. Get home through the south gate to bank it.")
	return got


# ------------------------------------------------------------------ the frame

func _process(delta: float) -> void:
	if _ready_to_play and active:
		step(minf(delta, 0.05))


## Everything that happens in `delta` seconds.
func step(delta: float) -> void:
	_time += delta
	played += delta
	_since_hit += delta
	for line in career.advance(delta):
		hud.tell(line)
		if line.begins_with("THE SUPPLY"):
			hud.banner("SUPPLY TRAIN", "Break open the wagons before the gangs do", 4.0)
	for garage: Dictionary in garages:
		if garage.held != career.is_held(garage.gang):
			_man_towers(garage)
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick != Vector2.ZERO:
		_look_by(stick * delta * 2.6 * sensitivity)
	if not done:
		if on_foot:
			_walk(delta)
		else:
			_drive(delta)
	else:
		car.drive(0.0, 0.0, true, delta)
	_move_train(delta)
	_move_foes(delta)
	_collide_cars()
	_move_towers(delta)
	_move_shots(delta)
	_move_loot(delta)
	_reinforce(delta)
	car.place(delta)
	_dust_for(car)
	_move_camera(delta, false)
	_aim()
	_use(delta)
	if not done and on_foot and _since_hit > 6.0:
		health = minf(health + 6.0 * delta, 100.0)
	_update_hud()
	if _leaving >= 0.0:
		_leaving -= delta
		if _leaving < 0.0:
			went_home.emit({"scrap": load_scrap / 2, "parts": load_parts / 2, "wrecked": true})


func _drive(delta: float) -> void:
	var gas := Input.get_axis("move_back", "move_forward")
	var turn := Input.get_axis("move_right", "move_left")
	car.drive(gas, turn, Input.is_action_pressed("brake"), delta)
	var struck := _push_car(car)
	if struck > 9.0:
		hurt_car(car, (struck - 9.0) * 1.2, null)
		sfx.play("hurt", 0.9, 0.6)
		_shake = minf(_shake + struck * 0.02, 0.5)
	car.cooldown -= delta
	if Input.is_action_pressed("fire") and car.cooldown <= 0.0:
		car.cooldown = car.stats.gap
		_idle_look = 0.0
		for muzzle in car.muzzles():
			_shoot(muzzle, aim_point, car.stats.damage / (1.0 if car.parts.turrets.size() < 2 else 1.5), car, 0.012)
		sfx.play("shot", 0.55, _rng.randf_range(0.92, 1.08))


func _walk(delta: float) -> void:
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if move.length() > 0.1:
		var way := Basis(Vector3.UP, _yaw) * Vector3(move.x, 0.0, move.y)
		var running := Input.is_action_pressed("run")
		var pace := (RUN if running else WALK) * minf(move.length(), 1.0)
		foot = _push(foot + Vector2(way.x, way.z).normalized() * pace * delta, 0.35, null)
		heading = lerp_angle(heading, atan2(way.x, way.z), minf(delta * 12.0, 1.0))
		var gait := "run" if running else "walk"
		walker.play(gait, pace / walker.natural_speed(gait), 0.22)
		_stride += pace * delta
		if _stride > (1.25 if running else 0.75):
			_stride = 0.0
			sfx.play("step", 0.4, _rng.randf_range(0.8, 1.2))
	else:
		walker.play("idle", 1.0, 0.25)
	walker.position = Vector3(foot.x, 0.0, foot.y)
	walker.rotation.y = heading
	car.drive(0.0, 0.0, true, delta)


# ------------------------------------------------------------------ collision

## Moves a circle out of everything solid. `skip` is a vehicle to ignore.
func _push(at: Vector2, radius: float, skip: Car) -> Vector2:
	for pass_ in 2:
		for box: Dictionary in walls:
			at = Yard._push_box(at, radius, box.at, box.half, box.turn)
		for wagon: Dictionary in wagons:
			at = Yard._push_box(at, radius, wagon.at, Vector2(4.2, 1.35), 0.0)
		for solid: Dictionary in rounds:
			var gap: Vector2 = at - solid.at
			var least: float = solid.r + radius
			if gap.length_squared() < least * least:
				at = solid.at + (gap.normalized() if gap.length_squared() > 0.0001 else Vector2.RIGHT) * least
		if skip == null and car:
			at = Yard._push_box(at, radius, car.pos, car.half, car.yaw)
	return at.clamp(Vector2(-HALF, -HALF), Vector2(HALF, HALF))


## Keeps a vehicle out of the scenery and returns how hard it hit.
func _push_car(vehicle: Car) -> float:
	var radius := vehicle.half.x
	var reach := vehicle.half.y - radius
	var ahead := vehicle.ahead()
	var shove := Vector2.ZERO
	for along: float in [1.0, 0.0, -1.0]:
		var spot := vehicle.pos + ahead * reach * along
		var fix := _push(spot, radius * 0.92, vehicle) - spot
		if fix.length() > shove.length():
			shove = fix
	if shove.length() < 0.001:
		return 0.0
	vehicle.pos += shove
	var head_on := clampf(-shove.normalized().dot(ahead * signf(vehicle.speed)), 0.0, 1.0)
	var struck := absf(vehicle.speed) * head_on
	vehicle.speed *= 1.0 - head_on * minf(0.2 + shove.length(), 1.0)
	return struck


func _collide_cars() -> void:
	var all: Array[Car] = [car]
	all.append_array(foes)
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a := all[i]
			var b := all[j]
			var gap := b.pos - a.pos
			var least := a.radius() + b.radius()
			var far := gap.length()
			if far >= least or far < 0.001:
				continue
			var way := gap / far
			var closing := (a.ahead() * a.speed - b.ahead() * b.speed).dot(way)
			var heavy: float = b.half.y / (a.half.y + b.half.y)
			a.pos -= way * (least - far) * heavy
			b.pos += way * (least - far) * (1.0 - heavy)
			if closing > 7.0:
				var blow := (closing - 7.0) * 3.0
				hurt_car(a, blow * heavy, b)
				hurt_car(b, blow * (1.0 - heavy) * 1.6, a)
				a.speed *= 0.45
				b.speed *= 0.45
				var at := Vector3((a.pos.x + b.pos.x) * 0.5, 1.0, (a.pos.y + b.pos.y) * 0.5)
				fx.sparks(at)
				_sound("hurt", at)


# ------------------------------------------------------------------ the gangs

func _player_spot() -> Vector2:
	return foot if on_foot else car.pos


func _pick_target(foe: Car) -> Variant:
	var best: Variant = null
	var score := INF
	var to_player := foe.pos.distance_to(_player_spot())
	if not done and (to_player < 46.0 or (foe.provoked > 0.0 and to_player < 85.0)):
		best = "player"
		score = to_player * (0.5 if foe.provoked > 0.0 else 0.8)
	for other in foes:
		if other.gang != foe.gang and not other.dead:
			var far := foe.pos.distance_to(other.pos)
			if far < 30.0 and far < score:
				best = other
				score = far
	if foe.raider:
		for wagon: Dictionary in wagons:
			if not career.train_opened[wagon.index]:
				var far: float = foe.pos.distance_to(wagon.at)
				if far * 0.7 < score:
					best = wagon
					score = far * 0.7
	return best


func _spot_of(target: Variant) -> Vector2:
	if target is Car:
		return target.pos
	if target is Dictionary:
		return target.at
	return _player_spot()


func _still_there(target: Variant) -> bool:
	if target is Car:
		return not target.dead and foes.has(target)
	if target is Dictionary:
		return wagons.has(target) and not career.train_opened[target.index]
	return target is String and not done


func _move_foes(delta: float) -> void:
	for i in range(foes.size() - 1, -1, -1):
		var foe := foes[i]
		if foe.dead:
			foe.wreck_time += delta
			foe.speed = move_toward(foe.speed, 0.0, 12.0 * delta)
			foe.pos += foe.ahead() * foe.speed * delta
			_push_car(foe)
			foe.place(delta)
			if foe.wreck_time > 22.0:
				_car_dust.erase(foe)
				foes.remove_at(i)
				foe.node.queue_free()
			continue
		foe.think -= delta
		foe.provoked = maxf(foe.provoked - delta, 0.0)
		if foe.think <= 0.0:
			foe.think = 0.4 + _rng.randf() * 0.3
			foe.target = _pick_target(foe)
		if foe.target != null and not _still_there(foe.target):
			foe.target = null
		var gas := 1.0
		if foe.target != null:
			var spot := _spot_of(foe.target)
			var away := foe.pos - spot
			var far := away.length()
			# close in, then circle with the gun trained
			if far > 24.0:
				foe.goal = spot
			else:
				foe.goal = spot + away.normalized().rotated(foe.circling * 0.75) * 17.0
				gas = 0.75
			var at := Vector3(spot.x, 1.1 if not (foe.target is Dictionary) else 2.2, spot.y)
			foe.aim = lerp_angle(foe.aim, Car.yaw_towards(spot - foe.pos), minf(delta * 5.0, 1.0))
			foe.cooldown -= delta
			if far < 34.0 and foe.cooldown <= 0.0 and absf(angle_difference(foe.aim, Car.yaw_towards(spot - foe.pos))) < 0.25:
				foe.cooldown = foe.stats.gap * _rng.randf_range(0.85, 1.5)
				for muzzle in foe.muzzles():
					_shoot(muzzle, at, foe.stats.damage, foe, 0.05)
				_sound("shot", Vector3(foe.pos.x, 1.0, foe.pos.y), 0.5, 0.8)
		else:
			foe.aim = lerp_angle(foe.aim, foe.yaw, minf(delta * 2.0, 1.0))
			foe.wander -= delta
			if foe.wander <= 0.0 or foe.pos.distance_to(foe.goal) < 6.0:
				foe.wander = _rng.randf_range(6.0, 14.0)
				var home: Vector2 = GARAGE_AT[foe.gang]
				if _rng.randf() < 0.25:
					foe.goal = Vector2(_rng.randf_range(-80, 80), _rng.randf_range(-60, 80))
				else:
					foe.goal = home + (-home).normalized().rotated(_rng.randf_range(-1.1, 1.1)) * _rng.randf_range(24.0, 60.0)
			gas = 0.55
		_steer_foe(foe, gas, delta)
		foe.place(delta)
		_dust_for(foe)


func _steer_foe(foe: Car, gas: float, delta: float) -> void:
	var want := (foe.goal - foe.pos).normalized()
	var look_ahead := 5.0 + absf(foe.speed) * 0.55
	var forward := foe.ahead()
	# lean away from whatever is in front
	for solid: Dictionary in rounds:
		var gap: Vector2 = solid.at - foe.pos
		var along := gap.dot(forward)
		if along < 0.0 or along > look_ahead + solid.r:
			continue
		var across := gap.dot(Vector2(-forward.y, forward.x))
		if absf(across) < solid.r + foe.half.x + 0.8:
			want += Vector2(-forward.y, forward.x) * (-signf(across) if across != 0.0 else foe.circling) \
					* (2.2 - along / (look_ahead + solid.r))
	var probe := foe.pos + forward * look_ahead
	var fix := _push(probe, foe.half.x + 0.4, foe) - probe
	if fix.length() > 0.05:
		want += fix.normalized() * 1.6
	var difference := angle_difference(foe.yaw, Car.yaw_towards(want))
	var turn := clampf(difference * 2.2, -1.0, 1.0)
	if absf(difference) > 1.8:
		gas *= 0.5
	if foe.backing > 0.0:
		foe.backing -= delta
		gas = -1.0
		turn = -turn
	elif absf(foe.speed) < 1.6:
		foe.stuck += delta
		if foe.stuck > 1.4:
			foe.stuck = 0.0
			foe.backing = 1.2
	else:
		foe.stuck = 0.0
	foe.drive(gas, turn, false, delta)
	_push_car(foe)


func _reinforce(delta: float) -> void:
	for garage: Dictionary in garages:
		var gang: int = garage.gang
		if garage.held:
			continue
		var out := foes.filter(func(f: Car) -> bool: return f.gang == gang and not f.dead).size()
		var wanted := 3 if career.gang_tier(gang) >= 6 else 2
		if towers_left(gang) == 0:
			wanted = 1
		if out >= wanted:
			garage.spawn_wait = 22.0
			continue
		garage.spawn_wait -= delta * (2.0 if career.train_time >= 0.0 else 1.0)
		if garage.spawn_wait <= 0.0 and _player_spot().distance_to(garage.gate) > 48.0:
			garage.spawn_wait = 22.0
			_spawn_foe(gang, garage.gate)


# ------------------------------------------------------------------ guns

func _move_towers(delta: float) -> void:
	for garage: Dictionary in garages:
		for tower: Dictionary in garage.towers:
			if not tower.alive:
				continue
			var best: Variant = null
			var closest := 40.0
			if not done and _player_spot().distance_to(tower.pos) < closest:
				best = _player_spot()
				closest = _player_spot().distance_to(tower.pos)
			for foe in foes:
				if foe.gang != tower.gang and not foe.dead and foe.pos.distance_to(tower.pos) < closest:
					best = foe.pos
					closest = foe.pos.distance_to(tower.pos)
			tower.cooldown -= delta
			if best == null:
				continue
			_train_gun(tower.head, Vector3(best.x, 1.1, best.y), delta)
			if tower.cooldown <= 0.0:
				var tier := career.gang_tier(tower.gang)
				tower.cooldown = _rng.randf_range(0.65, 0.95)
				var muzzle: Vector3 = (tower.head as Node3D).global_transform * Vector3(0.0, 0.16, -1.55)
				_shoot(muzzle, Vector3(best.x, 1.1, best.y), 2.6 + 0.8 * tier, tower, 0.035)
				_sound("shot", muzzle, 0.5, 0.65)


## Swings a turret head towards a point.
func _train_gun(head: Node3D, at: Vector3, delta: float) -> void:
	var from := head.global_position
	var flat := Vector2(at.x - from.x, at.z - from.z)
	head.global_rotation.y = lerp_angle(head.global_rotation.y, Car.yaw_towards(flat), minf(delta * 6.0, 1.0))
	head.rotation.x = clampf(atan2(at.y - from.y, flat.length()), -0.5, 0.3)


func _shoot(from: Vector3, at: Vector3, damage: float, owner_: Variant, spread: float) -> void:
	var way := (at - from).normalized()
	way = way.rotated(Vector3.UP, _rng.randf_range(-spread, spread))
	way.y += _rng.randf_range(-spread, spread) * 0.35
	way = way.normalized()
	var enemy: bool = not (owner_ is Car and owner_ == car)
	var node := fx.streak(enemy)
	node.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP), from + way * 0.9)
	shots.append({"at": from, "velocity": way * 105.0, "damage": damage, "owner": owner_, "life": 0.85, "node": node})
	fx.muzzle(from)


## How far along the step a-b passes within `reach` of a point on the ground, or -1.
static func _passes(a: Vector3, b: Vector3, centre: Vector2, reach: float, low: float, high: float) -> float:
	var from := Vector2(a.x, a.z)
	var step_ := Vector2(b.x, b.z) - from
	var length := step_.length_squared()
	var t := clampf((centre - from).dot(step_) / length, 0.0, 1.0) if length > 0.0001 else 0.0
	if (from + step_ * t).distance_to(centre) > reach:
		return -1.0
	var y := lerpf(a.y, b.y, t)
	return t if y >= low and y <= high else -1.0


## What a bullet meets first on its way from a to b: {t, thing} or {}.
func _first_hit(a: Vector3, b: Vector3, owner_: Variant) -> Dictionary:
	var found := {}
	var consider := func(t: float, thing: Variant) -> void:
		if t >= 0.0 and (found.is_empty() or t < found.t):
			found.t = t
			found.thing = thing
	var by_player: bool = owner_ is Car and owner_ == car
	var side := -2
	if owner_ is Car:
		side = owner_.gang
	elif owner_ is Dictionary:
		side = owner_.get("gang", -3)
	if not by_player and not done:
		if on_foot:
			consider.call(_passes(a, b, foot, 0.5, 0.0, 2.0), "walker")
		consider.call(_passes(a, b, car.pos, car.radius(), 0.1, 3.4), car)
	for foe in foes:
		if foe.gang != side and not foe.dead:
			consider.call(_passes(a, b, foe.pos, foe.radius(), 0.1, 3.4), foe)
	if by_player:
		for garage: Dictionary in garages:
			for tower: Dictionary in garage.towers:
				if tower.alive:
					consider.call(_passes(a, b, tower.pos, 1.5, 3.6, 6.2), tower)
	# the wagon guards don't shoot their own train
	if not (owner_ is Dictionary and owner_.has("door")):
		for wagon: Dictionary in wagons:
			for k in [0.25, 0.5, 0.75, 1.0]:
				var p := a.lerp(b, k)
				if absf(p.x - wagon.at.x) < 4.1 and absf(p.z - wagon.at.y) < 1.35 and p.y > 0.5 and p.y < 3.9:
					consider.call(k, wagon)
					break
	# cover: walls and boulders (shots from up a tower or a wagon pass over)
	for k in [0.2, 0.4, 0.6, 0.8, 1.0]:
		var p := a.lerp(b, k)
		var flat := Vector2(p.x, p.z)
		var blocked := p.y < 0.03
		if p.y < 2.5:
			for box: Dictionary in walls:
				var local: Vector2 = flat - box.at
				blocked = blocked or (absf(local.x) < box.half.x and absf(local.y) < box.half.y)
		if p.y < 1.5:
			for solid: Dictionary in rounds:
				blocked = blocked or (solid.r > 1.5 and flat.distance_to(solid.at) < solid.r * 0.8)
		if blocked:
			consider.call(k, "cover")
			break
	return found


func _move_shots(delta: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var shot: Dictionary = shots[i]
		var next: Vector3 = shot.at + shot.velocity * delta
		shot.life -= delta
		var hit := _first_hit(shot.at, next, shot.owner)
		if not hit.is_empty():
			var at: Vector3 = (shot.at as Vector3).lerp(next, hit.t)
			_land(shot, hit.thing, at)
			shot.life = 0.0
		else:
			shot.at = next
			(shot.node as Node3D).global_position = next
		if shot.life <= 0.0:
			fx.retire(shot.node)
			shots.remove_at(i)


func _land(shot: Dictionary, thing: Variant, at: Vector3) -> void:
	if thing is String and thing == "cover":
		fx.dirt(at)
		return
	fx.sparks(at)
	var mine: bool = shot.owner is Car and shot.owner == car
	if thing is String:
		hurt_walker(shot.damage * 1.3)
	elif thing is Car:
		var friendly_fire: float = 1.0 if mine or thing == car else 0.45
		hurt_car(thing, shot.damage * friendly_fire, shot.owner)
		if mine:
			sfx.play("hit", 0.5)
	elif thing.has("door"):
		hurt_wagon(thing, shot.damage * (1.0 if mine else 0.3), mine)
		if mine:
			sfx.play("hit", 0.5, 0.8)
	elif thing.alive:
		thing.hp -= shot.damage
		sfx.play("hit", 0.5, 0.7)
		for foe in foes:
			if foe.gang == thing.gang:
				foe.provoked = 15.0
		if thing.hp <= 0.0:
			_fell_tower(thing, true)


func hurt_car(vehicle: Car, amount: float, by: Variant) -> void:
	if vehicle.dead or amount <= 0.0:
		return
	if vehicle == car:
		if done:
			return
		car.hp -= amount
		_since_hit = 0.0
		hud.hurt(amount / car.stats.hp * 1.6)
		_shake = minf(_shake + amount * 0.008, 0.4)
		sfx.play("hurt", clampf(amount / 12.0, 0.25, 0.8))
		if car.hp <= 0.0:
			car.hp = 0.0
			_lose("WRECKED", "Mags drags what is left of you home. Half the load is gone.")
		return
	var mine: bool = by is Car and by == car
	vehicle.hp -= amount
	if mine:
		vehicle.provoked = 14.0
		vehicle.target = "player"
	if vehicle.hp <= 0.0:
		_wreck(vehicle, mine)


func _wreck(foe: Car, mine: bool) -> void:
	foe.dead = true
	foe.hp = 0.0
	var at := foe.centre()
	fx.explosion(at, 1.0 if foe.half.y < 3.0 else 1.5)
	_sound("boom", at)
	var burnt := Rides.plain(Color(0.035, 0.028, 0.024), 0.9, 0.3)
	for mesh: Node in foe.node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = burnt
	if is_instance_valid(foe.driver):
		foe.driver.queue_free()
	fx.smoke(foe.node, Vector3(0, 1.2, -0.6))
	var tier := career.gang_tier(foe.gang)
	if mine:
		career.stats.wrecked += 1
		hud.tell("You wrecked a %s vehicle. Grab the crate." % Career.GANGS[foe.gang].name.trim_suffix("s"))
	var side := Vector2(-foe.ahead().y, foe.ahead().x)
	drop_crate((foe.pos + side * (foe.half.x + 1.1)).clamp(Vector2(-HALF, -HALF), Vector2(HALF, HALF)),
			18 + 11 * tier + _rng.randi() % 12, (1 if _rng.randf() < 0.65 else 0) + tier / 5)


func hurt_walker(amount: float) -> void:
	if done:
		return
	health -= amount
	_since_hit = 0.0
	hud.hurt(amount / 60.0)
	sfx.play("hurt", 0.8, 1.3)
	if health <= 0.0:
		health = 0.0
		_lose("KNOCKED OUT", "You wake up back at the yard, lighter by half the load.")


func _lose(words: String, under: String) -> void:
	done = true
	hold = 0.0
	_leaving = 4.0
	hud.banner(words, under, 4.0)
	if car.hp <= 0.0:
		fx.explosion(car.centre(), 1.4)
		fx.smoke(car.node, Vector3(0, 1.2, -0.6))
		sfx.play("boom")


# ------------------------------------------------------------------ the supply train

func _train_x() -> float:
	var t := career.train_time
	var stop: Array = Career.TRAIN_STOP
	if t < stop[0]:
		return lerpf(-250.0, TRAIN_HALT, ease(t / stop[0], 0.45))
	if t < stop[1]:
		return TRAIN_HALT
	return TRAIN_HALT + pow(t - stop[1], 2.0) * 0.62


func _move_train(delta: float) -> void:
	if career.train_time < 0.0:
		if _locomotive:
			_locomotive.queue_free()
			_locomotive = null
			for wagon: Dictionary in wagons:
				wagon.node.queue_free()
			wagons.clear()
			sfx.play("horn", 0.5, 0.9)
		return
	if _locomotive == null:
		_locomotive = Scenery.rail_car(-1).node
		add_child(_locomotive)
		for i in 3:
			var built := Scenery.rail_car(i)
			add_child(built.node)
			var most := 220.0 + 90.0 * career.week()
			var wagon := {"index": i, "node": built.node, "door": built.door, "head": built.head,
					"at": Vector2.ZERO, "hp": most, "most": most, "cooldown": _rng.randf() + 0.5, "gang": -3}
			wagons.append(wagon)
			if career.train_opened[i]:
				_open_wagon(wagon)
		sfx.play("horn", 0.9)
	var x := _train_x()
	_locomotive.position = Vector3(x, 0.0, RAIL_Z)
	for wagon: Dictionary in wagons:
		var at := Vector2(x - 9.0 * (wagon.index + 1), RAIL_Z)
		var moved: float = at.x - wagon.at.x
		wagon.at = at
		wagon.node.position = Vector3(at.x, 0.0, at.y)
		if career.train_opened[wagon.index]:
			continue
		# a guard on the roof
		var best: Variant = null
		var closest := 36.0
		if not done and _player_spot().distance_to(at) < closest:
			best = _player_spot()
			closest = _player_spot().distance_to(at)
		for foe in foes:
			if not foe.dead and foe.pos.distance_to(at) < closest:
				best = foe.pos
				closest = foe.pos.distance_to(at)
		wagon.cooldown -= delta
		if best != null and absf(moved) < 1.0:
			_train_gun(wagon.head, Vector3(best.x, 1.1, best.y), delta)
			if wagon.cooldown <= 0.0:
				wagon.cooldown = _rng.randf_range(0.8, 1.2)
				var muzzle: Vector3 = (wagon.head as Node3D).global_transform * Vector3(0.0, 0.08, -1.2)
				_shoot(muzzle, Vector3(best.x, 1.1, best.y), 3.0 + 1.1 * career.week(), wagon, 0.04)
				_sound("shot", muzzle, 0.5, 0.7)
	# nothing stays inside a moving train
	_push_car(car)


func hurt_wagon(wagon: Dictionary, amount: float, mine: bool) -> void:
	if career.train_opened[wagon.index]:
		return
	wagon.hp -= amount
	if wagon.hp > 0.0:
		return
	career.train_opened[wagon.index] = true
	if mine:
		career.stats.wagons += 1
	_open_wagon(wagon)
	var at := Vector3(wagon.at.x, 2.0, wagon.at.y)
	fx.explosion(at, 1.1)
	_sound("boom", at)
	hud.tell("A wagon is open. Grab the crates!" if mine else "The gangs have cracked a wagon open!")
	var week := career.week()
	for i in 6:
		var side := 1.0 if i % 2 == 0 else -1.0
		var spot: Vector2 = wagon.at + Vector2((i / 2 - 1) * 2.6 + _rng.randf_range(-0.6, 0.6),
				side * _rng.randf_range(3.2, 6.0))
		drop_crate(spot, 38 + 16 * week + _rng.randi() % 10, 1 + (1 if week >= 2 and i % 3 == 0 else 0))


func _open_wagon(wagon: Dictionary) -> void:
	wagon.hp = 0.0
	(wagon.door as Node3D).visible = false
	(wagon.head as Node3D).visible = false


# ------------------------------------------------------------------ picking things up

func _move_loot(delta: float) -> void:
	for pile: Dictionary in piles:
		(pile.marker as Node3D).rotation.y += delta * 1.8
		(pile.marker as Node3D).position.y = 2.6 + sin(_time * 2.4 + pile.pos.x) * 0.16
	for i in range(crates.size() - 1, -1, -1):
		var crate: Dictionary = crates[i]
		crate.age += delta
		(crate.marker as Node3D).rotation.y += delta * 2.4
		var mine: bool = not done and crate.age > 0.5 and crate.pos.distance_to(_player_spot()) < (2.0 if on_foot else car.radius() + 1.6)
		var gone := false
		if mine and (load_scrap < int(car.stats.cargo) or crate.parts > 0):
			var got := take(crate.scrap, crate.parts)
			sfx.play("pickup")
			hud.tell("+%d scrap%s" % [got, "  +%d parts" % crate.parts if crate.parts > 0 else ""])
			crate.scrap -= got
			crate.parts = 0
			gone = crate.scrap <= 0
		elif crate.age > 3.0:
			for foe in foes:
				if not foe.dead and foe.raider and foe.pos.distance_to(crate.pos) < foe.radius() + 1.0:
					gone = true
		if gone or crate.age > 150.0:
			crate.node.queue_free()
			crates.remove_at(i)
	_pile_wait -= delta
	if _pile_wait <= 0.0:
		_pile_wait = 20.0
		if piles.size() < PILES:
			_add_pile()


## What holding E would do right now: {kind, thing, name, seconds} or {}.
func usable() -> Dictionary:
	if done:
		return {}
	var spot := _player_spot()
	if not on_foot and spot.distance_to(HOME) < 12.0:
		return {"kind": "home", "name": "Head home and bank %d scrap, %d parts" % [load_scrap, load_parts], "seconds": 0.6}
	if not on_foot and absf(car.speed) > 3.0:
		return {}
	var slower := 1.0 if on_foot else 1.8
	for garage: Dictionary in garages:
		if garage.held or spot.distance_to(garage.at) > (3.8 if on_foot else 6.0):
			continue
		if towers_left(garage.gang) > 0:
			return {"kind": "blocked", "name": "Knock out the towers first", "seconds": 0.0}
		return {"kind": "raid", "thing": garage, "name": "Strip the storeroom (%d scrap)" % career.stash(garage.gang).stash_scrap,
				"seconds": 2.2 * slower}
	for pile: Dictionary in piles:
		if spot.distance_to(pile.pos) < (3.2 if on_foot else 5.4):
			return {"kind": "pile", "thing": pile, "name": "Strip the scrap heap (%d)" % pile.scrap, "seconds": 1.1 * slower}
	return {}


func _use(delta: float) -> void:
	var can := usable()
	if can.is_empty() or can.seconds <= 0.0 or not Input.is_action_pressed("interact"):
		hold = 0.0
		return
	if can.kind != "home" and load_scrap >= int(car.stats.cargo):
		if hold == 0.0:
			hud.tell("Cargo full. Get home through the south gate to bank it.")
		hold = 0.001
		return
	hold += delta / can.seconds
	if hold < 1.0:
		return
	hold = 0.0
	finish_use(can)


func finish_use(can: Dictionary) -> void:
	match can.kind:
		"home":
			done = true
			went_home.emit({"scrap": load_scrap, "parts": load_parts, "wrecked": false})
		"pile":
			var pile: Dictionary = can.thing
			var got := take(pile.scrap, pile.parts)
			hud.tell("+%d scrap%s" % [got, "  +%d parts" % pile.parts if pile.parts > 0 else ""])
			pile.scrap -= got
			pile.parts = 0
			sfx.play("pickup")
			if pile.scrap <= 0:
				rounds.erase(pile.solid)
				piles.erase(pile)
				pile.node.queue_free()
		"raid":
			var garage: Dictionary = can.thing
			var stash := career.stash(garage.gang)
			var got := take(stash.stash_scrap, stash.stash_parts)
			hud.tell("+%d scrap  +%d parts" % [got, stash.stash_parts])
			stash.stash_scrap -= got
			stash.stash_parts = 0
			sfx.play("buy")
			if stash.stash_scrap <= 0:
				career.raided(garage.gang)
				_man_towers(garage)
				hud.banner("GARAGE CAPTURED", "It will send you scrap every day until the %s take it back"
						% Career.GANGS[garage.gang].name, 4.0)


# ------------------------------------------------------------------ in and out of the vehicle

func get_out() -> void:
	if on_foot or done or absf(car.speed) > 5.0:
		return
	car.speed = 0.0
	var best := car.pos
	var least := INF
	for offset: Vector2 in [Vector2(car.half.x + 0.6, 0.2), Vector2(-car.half.x - 0.6, 0.2), Vector2(0, car.half.y + 0.7),
			Vector2(0, -car.half.y - 0.7)]:
		var spot := car.pos + offset.rotated(-car.yaw)
		var moved := _push(spot, 0.35, null)
		if moved.distance_to(spot) < least:
			least = moved.distance_to(spot)
			best = moved
		if least < 0.05:
			break
	car.parts.seat.remove_child(walker)
	add_child(walker)
	on_foot = true
	foot = best
	heading = car.yaw + PI
	walker.visible = true
	walker.position = Vector3(foot.x, 0.0, foot.y)
	walker.rotation = Vector3(0, heading, 0)
	walker.skeleton.reset_bone_poses()
	walker.current = ""
	walker.play("idle", 1.0, 0.0)
	_yaw = car.yaw + _orbit
	_pitch = -0.16


func near_car() -> bool:
	var local := (foot - car.pos).rotated(car.yaw)
	return local.distance_to(local.clamp(-car.half, car.half)) < 1.5


func get_in() -> void:
	if not on_foot or done or not near_car():
		return
	remove_child(walker)
	car.parts.seat.add_child(walker)
	Rides.seat_person(car.parts, walker)
	walker.visible = not car.parts.has("enclosed")
	on_foot = false
	_orbit = 0.0
	_pitch = -0.2


## Rebuilds your character, wherever you are.
func set_look(new_look: Dictionary) -> void:
	look = Looks.clean(new_look)
	walker.build(look)


# ------------------------------------------------------------------ camera, sound, screen

func _unhandled_input(event: InputEvent) -> void:
	if not active or not _ready_to_play:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_by(event.relative * 0.0028 * sensitivity)
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif event.is_action_pressed("vehicle"):
		if on_foot:
			get_in()
		else:
			get_out()


func _look_by(amount: Vector2) -> void:
	if on_foot:
		_yaw = wrapf(_yaw - amount.x, -PI, PI)
	else:
		_orbit = wrapf(_orbit - amount.x, -PI, PI)
		_idle_look = 0.0
	_pitch = clampf(_pitch - amount.y, -0.9, 0.2)


func _move_camera(delta: float, snap: bool) -> void:
	var target: Vector3
	var offset: Vector3
	var yaw := _yaw
	if not on_foot:
		_idle_look += delta
		if _idle_look > 2.5 and absf(car.speed) > 2.0:
			_orbit = lerp_angle(_orbit, 0.0, minf(delta * 1.6, 1.0))
		yaw = car.yaw + _orbit
		target = car.node.position + Vector3(0, car.half.y * 0.55 + 1.0, 0)
		offset = Vector3(0, 0.5, car.half.y * 2.4 + 2.4)
		_yaw = yaw
	else:
		target = Vector3(foot.x, 1.5 * float(look.height), foot.y)
		offset = Vector3(0.45, 0.14, 3.5)
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch)
	var from := target + turn * offset
	from.y = maxf(from.y, 0.45)
	var goal := Transform3D(turn, from)
	camera.global_transform = goal if snap else camera.global_transform.interpolate_with(goal, minf(delta * 14.0, 1.0))
	_shake = move_toward(_shake, 0.0, delta * 1.6)
	camera.h_offset = _rng.randf_range(-1.0, 1.0) * _shake * 0.25
	camera.v_offset = _rng.randf_range(-1.0, 1.0) * _shake * 0.25


## Finds what the guns should be on: whatever hostile thing is nearest the middle of the view.
func _aim() -> void:
	var forward := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	var flat := Vector2(forward.x, forward.z)
	locked = null
	if on_foot or done:
		return
	var candidates: Array = []   # [thing, point, size]
	for foe in foes:
		if not foe.dead:
			var lead := foe.ahead() * foe.speed * (foe.pos.distance_to(car.pos) / 105.0)
			candidates.append([foe, foe.centre() + Vector3(lead.x, 0.0, lead.y), foe.radius()])
	for garage: Dictionary in garages:
		for tower: Dictionary in garage.towers:
			if tower.alive:
				candidates.append([tower, Vector3(tower.pos.x, 4.9, tower.pos.y), 1.4])
	for wagon: Dictionary in wagons:
		if not career.train_opened[wagon.index]:
			candidates.append([wagon, Vector3(wagon.at.x, 2.1, wagon.at.y), 3.0])
	var best := INF
	for item: Array in candidates:
		var gap: Vector2 = Vector2(item[1].x, item[1].z) - car.pos
		var far := gap.length()
		if far > 75.0 or far < 0.5:
			continue
		var off := absf(flat.angle_to(gap))
		if off > 0.2 + atan(item[2] / far):
			continue
		var score := off + far * 0.002
		if score < best:
			best = score
			locked = item[0]
			aim_point = item[1]
	if locked == null:
		var ahead := car.pos + flat.normalized() * 38.0
		aim_point = Vector3(ahead.x, 1.3, ahead.y)
	car.aim = Car.yaw_towards(Vector2(aim_point.x, aim_point.z) - car.pos)


func _dust_for(vehicle: Car) -> void:
	if _car_dust.has(vehicle):
		(_car_dust[vehicle] as CPUParticles3D).emitting = absf(vehicle.speed) > 3.5 and not vehicle.dead


func _sound(name_: String, at: Vector3, loud := 1.0, pitch := 1.0) -> void:
	var far := at.distance_to(camera.global_position)
	sfx.play(name_, loud * clampf(1.15 - far / 110.0, 0.0, 1.0), pitch * _rng.randf_range(0.93, 1.07))


func prompts() -> Array:
	var list: Array = []
	var can := usable()
	if not can.is_empty():
		list.append(["E" if can.seconds > 0.0 else "!", ("Hold: " if can.seconds > 0.0 else "") + can.name])
	if done:
		return list
	if on_foot:
		if near_car():
			list.append(["F", "Get in"])
	elif absf(car.speed) <= 5.0:
		list.append(["F", "Get out"])
	return list


func _update_hud() -> void:
	hud.status(career)
	hud.prompts(prompts())
	hud.bars("ON FOOT" if on_foot else String(Career.VEHICLES[car.kind].name).to_upper(), health if on_foot else car.hp,
			100.0 if on_foot else float(car.stats.hp), load_scrap, int(car.stats.cargo))
	hud.speed(-1 if on_foot else roundi(absf(car.speed) * 2.237))
	var idle := done or on_foot
	sfx.loop("engine", 0.0 if idle else 0.22 + absf(car.speed) / car.stats.top * 0.22,
			(0.62 + absf(car.speed) / car.stats.top * 0.95) * (1.0 if car.half.y < 2.5 else 0.78))


func map_point(at: Vector2, corner: Vector2) -> Vector2:
	return corner + (at / HALF * 0.5 + Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2.ONE) * MAP_SIZE


func _bar_over(on: Control, at: Vector3, share: float, colour: Color) -> void:
	if camera.is_position_behind(at) or at.distance_to(camera.global_position) > 85.0:
		return
	var p := camera.unproject_position(at)
	on.draw_rect(Rect2(p + Vector2(-33, -4), Vector2(66, 8)), Color(0, 0, 0, 0.65))
	on.draw_rect(Rect2(p + Vector2(-31, -2), Vector2(62.0 * clampf(share, 0.0, 1.0), 4)), colour)


## Draws the aim, the health over enemies and the map. Called by the HUD.
func draw_overlay(on: Control) -> void:
	if not _ready_to_play:
		return
	for foe in foes:
		if not foe.dead and (foe.hp < foe.stats.hp or is_same(locked, foe)):
			_bar_over(on, foe.centre() + Vector3(0, 1.8, 0), foe.hp / foe.stats.hp, Career.GANGS[foe.gang].colour)
	for garage: Dictionary in garages:
		for tower: Dictionary in garage.towers:
			if tower.alive and (tower.hp < tower.most or is_same(locked, tower)):
				_bar_over(on, Vector3(tower.pos.x, 6.6, tower.pos.y), tower.hp / tower.most, Career.GANGS[tower.gang].colour)
	for wagon: Dictionary in wagons:
		if not career.train_opened[wagon.index]:
			_bar_over(on, Vector3(wagon.at.x, 4.6, wagon.at.y), wagon.hp / wagon.most, Color(1.0, 0.8, 0.3))
	if not on_foot and not done and not camera.is_position_behind(aim_point):
		var p := camera.unproject_position(aim_point)
		var colour := Color(1.0, 0.25, 0.15) if locked != null else Color(1, 1, 1, 0.85)
		var r := 20.0 if locked != null else 11.0
		on.draw_arc(p, r, 0.0, TAU, 32, colour, 2.0, true)
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			on.draw_line(p + way * (r - 5.0), p + way * (r + 6.0), colour, 2.0, true)
	if hold > 0.01:
		var middle := Vector2(on.size.x * 0.5, on.size.y * 0.8)
		on.draw_arc(middle, 26.0, 0.0, TAU, 40, Color(0, 0, 0, 0.6), 8.0, true)
		on.draw_arc(middle, 26.0, -PI * 0.5, -PI * 0.5 + TAU * minf(hold, 1.0), 40, Color(1.0, 0.8, 0.3), 5.0, true)

	var corner := Vector2(on.size.x - MAP_SIZE - 20.0, 18.0)
	on.draw_rect(Rect2(corner, Vector2.ONE * MAP_SIZE), Color(0.07, 0.05, 0.035, 0.72))
	on.draw_rect(Rect2(corner, Vector2.ONE * MAP_SIZE), Color(0.85, 0.8, 0.7, 0.6), false, 1.0)
	on.draw_line(map_point(Vector2(-HALF, RAIL_Z), corner), map_point(Vector2(HALF, RAIL_Z), corner), Color(0.6, 0.58, 0.55), 1.5)
	for pile: Dictionary in piles:
		on.draw_circle(map_point(pile.pos, corner), 2.2, Color(0.95, 0.72, 0.2))
	for crate: Dictionary in crates:
		on.draw_circle(map_point(crate.pos, corner), 2.6, Color(0.35, 0.95, 0.55))
	for garage: Dictionary in garages:
		var colour: Color = Color(0.15, 0.6, 1.0) if garage.held else Career.GANGS[garage.gang].colour
		var square := Rect2(map_point(garage.at, corner) - Vector2(9, 9), Vector2(18, 18))
		on.draw_rect(square, Color(colour.r, colour.g, colour.b, 0.35))
		on.draw_rect(square, colour, false, 2.0)
	var home := map_point(HOME, corner)
	on.draw_rect(Rect2(home - Vector2(11, 5), Vector2(22, 10)), Color(0.15, 0.6, 1.0))
	on.draw_string(Ui.body(700), home + Vector2(-18, -9), "HOME", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	if _locomotive:
		on.draw_rect(Rect2(map_point(Vector2(_locomotive.position.x - 4.0, RAIL_Z), corner) - Vector2(0, 4), Vector2(8, 8)),
				Color(0.4, 1.0, 0.7))
		for wagon: Dictionary in wagons:
			on.draw_rect(Rect2(map_point(wagon.at, corner) - Vector2(3, 3), Vector2(6, 6)),
					Color(0.6, 0.6, 0.6) if career.train_opened[wagon.index] else Color(1.0, 0.95, 0.8))
	for foe in foes:
		if not foe.dead:
			_arrow(on, map_point(foe.pos, corner), foe.ahead(), 5.0, Career.GANGS[foe.gang].colour)
	if on_foot:
		on.draw_circle(map_point(foot, corner), 3.5, Color(0.4, 0.8, 1.0))
	_arrow(on, map_point(car.pos, corner), car.ahead(), 7.5, Color.WHITE)


static func _arrow(on: Control, at: Vector2, way: Vector2, size: float, colour: Color) -> void:
	var side := Vector2(-way.y, way.x)
	on.draw_colored_polygon(PackedVector2Array([at + way * size, at - way * size * 0.7 + side * size * 0.65,
			at - way * size * 0.7 - side * size * 0.65]), colour)


# ------------------------------------------------------------------ saving

func set_active(on: bool) -> void:
	active = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if hud:
		hud.visible = on
	if sfx and not on:
		sfx.loop("engine", 0.0)


func set_shadows(on: bool) -> void:
	for child in get_children():
		if child is DirectionalLight3D and child.directional_shadow_max_distance < 100.0:
			child.shadow_enabled = on


## Enough to put you back where you were.
func run_state() -> Dictionary:
	var lost := done and _leaving >= 0.0
	return {"kind": car.kind, "pos": [snappedf(car.pos.x, 0.01), snappedf(car.pos.y, 0.01)], "yaw": snappedf(car.yaw, 0.001),
			"hp": 0.0 if lost else snappedf(car.hp, 0.1), "scrap": load_scrap / (2 if lost else 1),
			"parts": load_parts / (2 if lost else 1), "lost": lost}
