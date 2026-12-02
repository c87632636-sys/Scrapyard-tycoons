class_name Yard
extends Stage
## The walkable junkyard: your character on foot, people to talk to, and vehicles to drive.

signal pause_requested
signal drive_out(index: int)   # an owned vehicle went through the south gate
signal workshop_requested

const HALF := 28.0   # the fence stands this far from the middle
const WALK := 1.45
const NPC_WALK := 1.05
const RUN := 3.9
const BLUE := Color(0.1, 0.5, 0.85)
## kind, name, colour, parking spot, heading, upgrade level, top speed, acceleration
const PARKED := [
	["buggy", "Buggy", Color(0.1, 0.5, 0.85), Vector2(3.5, 2.0), 0.35, 3, 20.0, 9.0],
	["hauler", "Iron Hauler", Color(0.93, 0.66, 0.06), Vector2(-9.0, 6.0), -0.7, 5, 17.0, 7.0],
	["rig", "War Rig", Color(0.1, 0.38, 0.7), Vector2(11.0, -9.0), 2.5, 8, 14.0, 5.0],
	["rival", "Viper Buggy", Color(0.75, 0.1, 0.06), Vector2(-13.0, -8.0), -2.2, 2, 21.0, 9.5],
]
const FEMALE := ["Mags", "Juno", "Birdie"]
## face and outfit for each of the regulars
const CAST := {
	"Mags": ["Female_Adult_04", "Female_Adult_04"], "Dutch": ["Delivery_Male_01", "Delivery_Male_01"],
	"Sparks": ["Male_Adult_05", "Gardener_Male_01"], "Juno": ["Female_Adult_12", "Female_Adult_12"],
	"Rook": ["Wood_Male_01", "Male_Adult_05"], "Ash": ["Male_Adult_12", "Male_Adult_18"],
	"Birdie": ["Female_Adult_08", "Female_Adult_07"],
}
const PEOPLE := [
	# name, where, wander radius (0 stands still), facing, lines
	["Mags", Vector2(-2.6, -3.4), 0.0, 0.8, [
		"New face. Take something you own out the south gate, strip scrap, bring it home. That's the whole trade.",
		"The Iron Hauler's slower than the Buggy, but it takes a hit better. Or so I tell people.",
		"Sit by the fire as long as you like. Fuel's rationed, heat isn't."]],
	["Dutch", Vector2(2.0, -5.2), 0.0, -0.6, [
		"Rust Vipers fly red. If you see red coming, have your engine warm.",
		"That red buggy over there? Won it off a Viper. They'd like it back.",
		"Supply train comes every week, stops at the water tower. Wagons are full. Guards are too."]],
	["Sparks", Vector2(-6.0, -17.0), 0.0, 0.2, [
		"Workshop's mine. Come to the bench, press E, and we'll talk upgrades. I also sell bigger rigs.",
		"Armour plates, blowers, twin guns. All scrap once, all scrap again one day."]],
	["Juno", Vector2(17.5, 4.0), 0.0, -1.5, [
		"That wagon came off the supply train. Nobody's claimed it, so I'm claiming the view.",
		"The Dust Kings paint everything yellow. Makes them easy to count."]],
	["Rook", Vector2(6.0, 12.0), 7.0, 0.0, [
		"Walking the fence. Somebody has to.",
		"Chrome Jackals wear purple and come at night. Mostly."]],
	["Ash", Vector2(-14.0, 2.0), 6.0, 0.0, [
		"I count tyres. Yesterday there were more.",
		"Hold Shift if you're in a hurry. Nobody here is."]],
	["Birdie", Vector2(4.0, -13.0), 5.0, 0.0, [
		"Found a whole door today. Good day.",
		"Mind the paint. It's the only thing holding the rust together."]],
]

var career: Career
var hud: Hud
var look: Dictionary
var player: Person
var rides: Array = []       # each: {parts, node, kind, name, half, pos, yaw, speed, steer, top, accel, radius}
var npcs: Array = []        # each: {person, name, home, radius, lines, said, goal, wait, face, talk}
var obstacles: Array = []   # each: {at: Vector2, half: Vector2, turn: float}
var driving := -1
var active := true
var sensitivity := 1.0
var played := 0.0
var position_ := Vector2(0.0, 5.0)
var heading := PI

var _sun: DirectionalLight3D
var _yaw := 0.0
var _pitch := -0.16
var _orbit := 0.0
var _idle_look := 10.0
var _hud: CanvasLayer
var _speech: PanelContainer
var _speaker: Label
var _words: Label
var _speech_left := 0.0
var _flames: Array[Node3D] = []
var _fire_light: OmniLight3D
var _time := 0.0
var _dust: Array[CPUParticles3D] = []
var _rng := RandomNumberGenerator.new()
var _ready_to_play := false
var _leaving := false


## Builds the people and vehicles, spread over several frames so the loading screen stays alive.
func build(data: Dictionary, career_: Career) -> void:
	career = career_
	_rng.seed = 5
	look = Looks.clean(data.get("look", {}))
	played = _number(data.get("played"), 0.0)
	for child in get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			_sun = child
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_sun.directional_shadow_max_distance = 45.0
	var saved: Variant = data.get("vehicles")
	for i in PARKED.size():
		_add_ride(i, saved[i] if saved is Array and i < saved.size() else null)
		await get_tree().process_frame
	player = Person.new()
	add_child(player)
	player.build(look)
	var at: Variant = data.get("position")
	if at is Array and at.size() == 2:
		position_ = Vector2(_number(at[0], 0.0), _number(at[1], 5.0)).clampf(-HALF + 1.0, HALF - 1.0)
	heading = _number(data.get("yaw"), PI)
	_yaw = heading + PI
	for i in PEOPLE.size():
		_add_npc(i)
		await get_tree().process_frame
	position_ = _push_out(position_, 0.35, -1)
	_place_player()
	var seat := int(_number(data.get("driving"), -1.0))
	if seat >= 0 and seat < rides.size():
		enter(seat)
	_make_hud()
	_ready_to_play = true
	_move_camera(1.0, true)
	camera.fov = 55.0
	camera.current = true


## Rebuilds the parked vehicles after the workshop changed them.
func refresh_vehicles() -> void:
	var saved: Array = save_data().vehicles
	for ride: Dictionary in rides:
		ride.node.queue_free()
	rides.clear()
	_dust.clear()
	for i in PARKED.size():
		_add_ride(i, saved[i])


func save_data() -> Dictionary:
	var vehicles: Array = []
	for ride: Dictionary in rides:
		vehicles.append([snappedf(ride.pos.x, 0.01), snappedf(ride.pos.y, 0.01), snappedf(ride.yaw, 0.001)])
	return {"look": look.duplicate(), "played": played, "position": [snappedf(position_.x, 0.01), snappedf(position_.y, 0.01)],
			"yaw": snappedf(heading, 0.001), "vehicles": vehicles, "driving": driving}


## Rebuilds your character with new looks. The yard must be in the scene tree.
func set_look(new_look: Dictionary) -> void:
	look = Looks.clean(new_look)
	player.build(look)
	if driving >= 0:
		Rides.seat_person(rides[driving].parts, player)


func set_active(on: bool) -> void:
	active = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if _hud:
		_hud.visible = on
	if hud:
		hud.visible = on


func set_shadows(on: bool) -> void:
	if _sun:
		_sun.shadow_enabled = on


static func _number(value: Variant, otherwise: float) -> float:
	if (value is float or value is int) and is_finite(value):
		return value
	return otherwise


# ------------------------------------------------------------------ the place

func _solid(at: Vector2, size: Vector2, turn := 0.0) -> void:
	obstacles.append({"at": at, "half": size * 0.5, "turn": turn})


func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var ground := PlaneMesh.new()
	ground.size = Vector2(400, 400)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = ground
	floor_.material_override = _surface("sand_diff.jpg", "sand_nor.jpg", 0.32, Color(1.0, 0.86, 0.72))
	add_child(floor_)
	var iron := _surface("iron_diff.jpg", "iron_nor.jpg", 0.55)
	var pale := _surface("iron_diff.jpg", "iron_nor.jpg", 0.55, Color(0.75, 0.8, 0.85))
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.16, 0.09, 0.05)
	var steel := Rides.paint(Color(0.2, 0.185, 0.17), 0.8, 0.65)

	# corrugated fence all the way round
	var sheets := [[], []]
	var count := int(HALF * 2.0 / 1.18) + 1
	for side in 4:
		var turn := side * PI / 2.0
		var basis := Basis(Vector3.UP, turn)
		for i in count:
			var along := -HALF + i * 1.18
			if side == 2 and absf(along) < 4.2:
				continue   # the south gate
			var tall := rng.randf_range(2.0, 2.8)
			var at := basis * Vector3(along, tall * 0.5, -HALF + rng.randf_range(-0.08, 0.08))
			var place := Transform3D(Basis(Vector3.UP, turn + rng.randf_range(-0.05, 0.05)).scaled_local(Vector3(1, tall, 1)), at)
			sheets[0 if rng.randf() < 0.7 else 1].append(place)
			if i % 3 == 0 and not (side == 2 and absf(along - 0.6) < 4.2):
				_box(Vector3(0.14, 3.0, 0.14), basis * Vector3(along - 0.6, 1.5, -HALF + 0.12), wood, turn)
	for k in 2:
		var panel := BoxMesh.new()
		panel.size = Vector3(1.14, 1.0, 0.04)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = panel
		many.instance_count = sheets[k].size()
		for i in sheets[k].size():
			many.set_instance_transform(i, sheets[k][i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = many
		instance.material_override = iron if k == 0 else pale
		add_child(instance)

	# the workshop: posts, tin roof, back wall and a bench
	for x: float in [-11.0, -7.0, -3.0, 1.0]:
		for z: float in [-22.0, -16.4]:
			var tall := 3.5 if z < -20.0 else 3.1
			_box(Vector3(0.18, tall, 0.18), Vector3(x, tall * 0.5, z), wood)
			_solid(Vector2(x, z), Vector2(0.3, 0.3))
	var roof := _box(Vector3(13.2, 0.06, 6.8), Vector3(-5.0, 3.36, -19.2), iron)
	roof.rotation.x = 0.07
	_box(Vector3(12.2, 3.0, 0.08), Vector3(-5.0, 1.5, -22.2), pale)
	_solid(Vector2(-5.0, -22.2), Vector2(12.4, 0.4))
	_box(Vector3(3.2, 0.1, 0.9), Vector3(-8.6, 0.92, -21.4), wood)
	for x: float in [-10.0, -7.2]:
		_box(Vector3(0.12, 0.9, 0.7), Vector3(x, 0.45, -21.4), steel)
	_solid(Vector2(-8.6, -21.4), Vector2(3.2, 0.9))
	for i in 7:
		_box(Vector3(rng.randf_range(0.12, 0.45), rng.randf_range(0.08, 0.3), rng.randf_range(0.1, 0.35)),
				Vector3(-9.9 + i * 0.42, 1.08, -21.4), steel, rng.randf() * 3.0)
	for p: Vector2 in [Vector2(-0.4, -21.2), Vector2(0.5, -21.0), Vector2(-1.2, -21.4)]:
		_drum(p, rng.randf() * 6.0)

	# piles of stripped hulks
	var hulk_colours := [Color(0.34, 0.2, 0.12), Color(0.22, 0.28, 0.24), Color(0.4, 0.3, 0.14), Color(0.28, 0.3, 0.34)]
	for pile: Array in [[Vector2(-22.0, -21.0), 0.6, 3], [Vector2(21.0, -21.5), -0.8, 3], [Vector2(-22.5, 15.0), 1.9, 2],
			[Vector2(-20.5, 22.0), 0.4, 3], [Vector2(10.0, 22.5), 3.0, 2], [Vector2(15.5, -22.0), 1.4, 2]]:
		var at: Vector2 = pile[0]
		var turn: float = pile[1]
		for level: int in pile[2]:
			var kind: String = "hauler" if level == 0 else ["buggy", "hauler"][rng.randi() % 2]
			var wreck := Rides.build(kind, {"wreck": true, "wear": 0.95, "armour": rng.randi() % 3},
					hulk_colours[rng.randi() % hulk_colours.size()])
			add_child(wreck.root)
			wreck.root.position = Vector3(at.x + rng.randf_range(-0.4, 0.4), -0.45 + level * 1.35, at.y + rng.randf_range(-0.4, 0.4))
			wreck.root.rotation = Vector3(rng.randf_range(-0.1, 0.1), turn + rng.randf_range(-0.5, 0.5), rng.randf_range(-0.16, 0.16))
		_solid(at, Vector2(3.0, 5.2), turn)

	# tyre stacks, drums and sheeted cars
	for p: Vector2 in [Vector2(7.5, -4.0), Vector2(8.2, -3.4), Vector2(-18.0, -2.0), Vector2(-6.5, 20.0), Vector2(-5.6, 20.4),
			Vector2(14.0, 14.0), Vector2(-25.0, -9.0), Vector2(25.5, 21.0)]:
		for k in rng.randi_range(3, 5):
			var tyre := _prop("tyre/old_tyre_1k.gltf", Vector3(p.x, 0.1 + k * 0.21, p.y), rng.randf() * 6.0)
			tyre.rotation.x = PI / 2.0
		_solid(p, Vector2(0.75, 0.75))
	for p: Vector2 in [Vector2(12.5, 7.0), Vector2(13.3, 7.6), Vector2(-16.0, 13.0), Vector2(-4.2, -8.8),
			Vector2(25.0, -13.0), Vector2(24.2, -12.4), Vector2(-3.5, 25.5)]:
		_drum(p, rng.randf() * 6.0)
	for car: Array in [[Vector2(-21.0, 6.0), 0.4], [Vector2(-13.0, 21.0), 1.8], [Vector2(11.5, -18.5), -0.3]]:
		var at: Vector2 = car[0]
		_prop("car/covered_car_1k.gltf", Vector3(at.x, 0.0, at.y), car[1])
		_solid(at, Vector2(2.1, 4.6), car[1])

	_gate(wood, steel)
	_railway(wood, steel, rng)
	_campfire(Vector2(0.0, -2.8), wood)


## Two posts, a beam and a sign where the south fence is open.
func _gate(wood: Material, steel: Material) -> void:
	for x: float in [-4.5, 4.5]:
		_box(Vector3(0.4, 4.4, 0.4), Vector3(x, 2.2, HALF - 0.1), wood)
		_box(Vector3(0.7, 0.3, 0.7), Vector3(x, 0.15, HALF - 0.1), steel)
		_solid(Vector2(x, HALF - 0.1), Vector2(0.5, 0.5))
	_box(Vector3(9.8, 0.34, 0.3), Vector3(0, 4.3, HALF - 0.1), steel)
	for i in 5:
		_box(Vector3(0.1, 0.5, 0.1), Vector3(-3.6 + i * 1.8, 3.9, HALF - 0.1), steel)
	var words := Scenery.sign_(self, "WASTELAND", Vector3(0, 3.55, HALF - 0.4), PI, 0.85, Color(0.95, 0.55, 0.2))
	words.name = "GateSign"


func _drum(at: Vector2, turn: float) -> void:
	_prop("barrel/barrel_03_1k.gltf", Vector3(at.x, 0.0, at.y), turn)
	_solid(at, Vector2(0.65, 0.65))


## A length of track along the east side with one wagon left on it.
func _railway(wood: Material, steel: Material, rng: RandomNumberGenerator) -> void:
	var s := Sculpt.new()
	for x: float in [20.6, 22.0]:
		s.block(steel, Vector3(0.09, 0.13, HALF * 2.0), Vector3(x, 0.11, 0.0), Basis.IDENTITY, 0.02)
	for i in 75:
		s.block(wood, Vector3(2.3, 0.08, 0.26), Vector3(21.3, 0.03, -HALF + 0.4 + i * 0.75),
				Basis(Vector3.UP, rng.randf_range(-0.04, 0.04)), 0.015)
	var red := Rides.paint(Color(0.42, 0.14, 0.08), 0.75)
	var dark := Rides.plain(Color(0.05, 0.047, 0.045), 0.6, 0.5)
	var centre := Vector3(21.3, 0.0, 5.0)
	s.block(dark, Vector3(2.2, 0.28, 7.4), centre + Vector3(0, 0.86, 0), Basis.IDENTITY, 0.05)
	s.block(red, Vector3(2.4, 2.1, 7.2), centre + Vector3(0, 2.05, 0), Basis.IDENTITY, 0.06)
	s.block(steel, Vector3(2.55, 0.14, 7.35), centre + Vector3(0, 3.16, 0), Basis.IDENTITY, 0.05)
	for z in 13:
		for side: float in [-1.0, 1.0]:
			s.block(red, Vector3(0.07, 2.04, 0.1), centre + Vector3(side * 1.22, 2.05, -3.45 + z * 0.575), Basis.IDENTITY, 0.02)
	for side: float in [-1.0, 1.0]:
		s.block(steel, Vector3(0.08, 1.86, 1.7), centre + Vector3(side * 1.27, 1.96, 0.3), Basis.IDENTITY, 0.02)
		s.block(dark, Vector3(0.06, 0.07, 3.9), centre + Vector3(side * 1.28, 2.96, 1.0), Basis.IDENTITY, 0.01)
		s.block(dark, Vector3(0.09, 0.34, 0.08), centre + Vector3(side * 1.33, 1.9, -0.35), Basis.IDENTITY, 0.02)
	for z: float in [-2.9, -1.8, 1.8, 2.9]:
		for x: float in [-0.7, 0.7]:
			s.disc(dark, centre + Vector3(x, 0.62, z), Vector3.RIGHT, 0.46, 0.16, 20)
			s.disc(steel, centre + Vector3(x * 1.13, 0.62, z), Vector3.RIGHT, 0.14, 0.1, 10)
	s.commit(self)
	_solid(Vector2(21.3, 5.0), Vector2(2.7, 7.6))


func _campfire(at: Vector2, wood: Material) -> void:
	var s := Sculpt.new()
	var stone := Rides.plain(Color(0.16, 0.13, 0.11), 1.0)
	var here := Vector3(at.x, 0.0, at.y)
	for i in 10:
		var a := TAU * i / 10.0
		s.block(stone, Vector3(0.24, 0.17, 0.2), here + Vector3(cos(a) * 0.55, 0.07, sin(a) * 0.55), Basis(Vector3.UP, -a), 0.06)
	for i in 5:
		var a := TAU * i / 5.0
		s.tube(wood, [here + Vector3(cos(a) * 0.42, 0.06, sin(a) * 0.42), here + Vector3(-cos(a) * 0.05, 0.3, -sin(a) * 0.05)], 0.055, 7)
	s.commit(self)
	for i in 5:
		var flame := Node3D.new()
		flame.position = here + Vector3(sin(i * 2.4) * 0.13, 0.14, cos(i * 2.4) * 0.13)
		add_child(flame)
		var shape := Sculpt.new()
		shape.lathe(Rides.plain(Color(1.0, 0.62 - i * 0.07, 0.08, 0.7), 1.0, 0.0, 2.2),
				[Vector2(0.0, 0.0), Vector2(0.09, 0.1), Vector2(0.22, 0.075), Vector2(0.48 - i * 0.04, 0.0)],
				Vector3.ZERO, Vector3.UP, 10)
		shape.commit(flame)
		for mesh: MeshInstance3D in flame.get_children():
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flames.append(flame)
	_fire_light = OmniLight3D.new()
	_fire_light.position = here + Vector3(0, 0.75, 0)
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.light_energy = 1.6
	_fire_light.omni_range = 6.0
	add_child(_fire_light)
	_solid(at, Vector2(1.2, 1.2))


# ------------------------------------------------------------------ vehicles and people

func _add_ride(index: int, saved: Variant) -> void:
	var spec: Array = PARKED[index]
	var kind: String = spec[0]
	var level: int = spec[5]
	var levels := {"armour": level, "engine": level, "gun": level}
	if kind != "rival":
		levels = career.levels[kind].duplicate()
	var parts := Rides.build(kind, levels, spec[2])
	add_child(parts.root)
	var size: Vector2 = {"buggy": Vector2(2.3, 4.1), "hauler": Vector2(2.7, 5.2), "rig": Vector2(3.0, 7.4),
			"rival": Vector2(2.3, 4.1)}[kind]
	var pos: Vector2 = spec[3]
	var yaw: float = spec[4]
	if saved is Array and saved.size() == 3:
		pos = Vector2(_number(saved[0], pos.x), _number(saved[1], pos.y)).clampf(-HALF + 2.0, HALF - 2.0)
		yaw = _number(saved[2], yaw)
	var ride := {"parts": parts, "node": parts.root, "kind": kind, "name": spec[1], "half": size * 0.5, "pos": pos,
			"yaw": yaw, "speed": 0.0, "steer": 0.0, "top": spec[6], "accel": spec[7],
			"radius": (parts.wheels[0] as Node3D).get_parent().position.y}
	if kind != "rival":
		var stats := career.vehicle_stats(kind)
		ride.top = stats.top * 0.8
		ride.accel = stats.accel
	rides.append(ride)
	_place_ride(ride)
	if kind != "rival" and not career.owned[kind]:
		var price: Array = Career.VEHICLES[kind].price
		var tag := Scenery.sign_(parts.root, "FOR SALE\n%d scrap + %d parts\nask Sparks" % price,
				Vector3(0, 2.8 if kind != "rig" else 3.8, 0), 0.0, 0.8)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var dust := _make_dust()
	parts.root.add_child(dust)
	dust.position = Vector3(0, 0.15, size.y * 0.42)
	_dust.append(dust)


func _make_dust() -> CPUParticles3D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.72, 0.53, 0.35, 0.55))
	gradient.set_color(1, Color(0.72, 0.53, 0.35, 0.0))
	var soft := GradientTexture2D.new()
	soft.gradient = gradient
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = soft
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.85))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var dust := CPUParticles3D.new()
	dust.mesh = quad
	dust.amount = 36
	dust.lifetime = 1.3
	dust.emitting = false
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.9, 0.05, 0.2)
	dust.direction = Vector3.UP
	dust.spread = 50.0
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.3
	dust.gravity = Vector3(0, 0.15, 0)
	dust.scale_amount_min = 0.8
	dust.scale_amount_max = 2.2
	dust.color_ramp = fade
	return dust


func _add_npc(index: int) -> void:
	var spec: Array = PEOPLE[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 101 + index * 17
	var person := Person.new()
	add_child(person)
	var look_ := Looks.random(rng, "female" if spec[0] in FEMALE else "male")
	if CAST.has(spec[0]):
		look_.face = CAST[spec[0]][0]
		look_.outfit = CAST[spec[0]][1]
		look_.top_colour = ""
		look_.legs_colour = ""
		look_.shoes_colour = ""
	person.build(look_)
	var home: Vector2 = spec[1]
	person.position = Vector3(home.x, 0.0, home.y)
	person.rotation.y = spec[3]
	# so that people standing together don't breathe in step
	person.animator.advance(rng.randf() * 3.0)
	npcs.append({"person": person, "name": spec[0], "home": home, "radius": spec[2], "lines": spec[4], "said": 0,
			"goal": home, "wait": rng.randf_range(1.0, 4.0), "face": spec[3], "talk": 0.0})


# ------------------------------------------------------------------ collision

## Moves a circle out of every solid thing. `skip` is a vehicle to ignore (the one being driven).
func _push_out(at: Vector2, radius: float, skip: int) -> Vector2:
	for pass_ in 2:
		for box: Dictionary in obstacles:
			at = _push_box(at, radius, box.at, box.half, box.turn)
		for i in rides.size():
			if i != skip:
				at = _push_box(at, radius, rides[i].pos, rides[i].half, rides[i].yaw)
	var limit := HALF - radius - 0.15
	return at.clamp(Vector2(-limit, -limit), Vector2(limit, limit))


static func _push_box(at: Vector2, radius: float, centre: Vector2, half: Vector2, turn: float) -> Vector2:
	if at.distance_squared_to(centre) > pow(half.length() + radius, 2.0):
		return at
	# a turn about the up axis is the opposite way round on the flat (x, z) plane
	var local := (at - centre).rotated(turn)
	var near := local.clamp(-half, half)
	var away := local - near
	var far := away.length()
	if far >= radius:
		return at
	if far > 0.0001:
		local = near + away / far * radius
	elif half.x - absf(local.x) < half.y - absf(local.y):
		local.x = (half.x + radius) * (1.0 if local.x >= 0.0 else -1.0)
	else:
		local.y = (half.y + radius) * (1.0 if local.y >= 0.0 else -1.0)
	return centre + local.rotated(-turn)


# ------------------------------------------------------------------ getting in and out

## The vehicle close enough to climb into, or -1.
func nearby_ride() -> int:
	var best := -1
	var closest := 1.4
	for i in rides.size():
		var ride: Dictionary = rides[i]
		if not can_drive(i):
			continue
		var local: Vector2 = (position_ - ride.pos).rotated(ride.yaw)
		var gap := local.distance_to(local.clamp(-ride.half, ride.half))
		if gap < closest:
			closest = gap
			best = i
	return best


## You can drive what you own; the red buggy is somebody else's.
func can_drive(index: int) -> bool:
	var kind: String = rides[index].kind
	return kind != "rival" and career.owned[kind]


func near_bench() -> bool:
	return driving < 0 and position_.distance_to(Vector2(-8.6, -20.4)) < 3.2


func nearby_npc() -> int:
	var best := -1
	var closest := 2.1
	for i in npcs.size():
		var gap: float = position_.distance_to(Vector2(npcs[i].person.position.x, npcs[i].person.position.z))
		if gap < closest:
			closest = gap
			best = i
	return best


func enter(index: int) -> void:
	if driving >= 0:
		return
	driving = index
	var ride: Dictionary = rides[index]
	remove_child(player)
	ride.parts.seat.add_child(player)
	Rides.seat_person(ride.parts, player)
	player.visible = not ride.parts.has("enclosed")
	_orbit = 0.0
	_pitch = -0.24
	_speech_left = 0.0


func leave() -> void:
	if driving < 0:
		return
	var ride: Dictionary = rides[driving]
	ride.speed = 0.0
	_dust[driving].emitting = false
	# step out of whichever side has room: driver's door, other door, behind, in front
	var half: Vector2 = ride.half
	var best := Vector2.ZERO
	var least := INF
	for offset: Vector2 in [Vector2(half.x + 0.6, 0.2), Vector2(-half.x - 0.6, 0.2), Vector2(0, half.y + 0.7),
			Vector2(0, -half.y - 0.7)]:
		var spot: Vector2 = ride.pos + offset.rotated(-ride.yaw)
		var moved := _push_out(spot, 0.35, -1)
		var shove := moved.distance_to(spot)
		if shove < least:
			least = shove
			best = moved
		if shove < 0.05:
			break
	ride.parts.seat.remove_child(player)
	add_child(player)
	driving = -1
	position_ = best
	heading = ride.yaw + PI
	player.visible = true
	player.position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.skeleton.reset_bone_poses()
	player.current = ""
	player.play("idle", 1.0, 0.0)
	_place_player()
	_yaw = ride.yaw
	_pitch = -0.16


func talk(index: int) -> void:
	var npc: Dictionary = npcs[index]
	_speaker.text = String(npc.name).to_upper()
	_words.text = npc.lines[npc.said % npc.lines.size()]
	npc.said += 1
	npc.talk = 5.0
	_speech_left = 5.0


# ------------------------------------------------------------------ every frame

func _unhandled_input(event: InputEvent) -> void:
	if not active or not _ready_to_play:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_by(event.relative * 0.0028 * sensitivity)
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif event.is_action_pressed("vehicle"):
		if driving >= 0:
			if absf(rides[driving].speed) < 6.0:
				leave()
		elif nearby_ride() >= 0:
			enter(nearby_ride())
	elif event.is_action_pressed("interact") and driving < 0:
		if near_bench() or (nearby_npc() >= 0 and npcs[nearby_npc()].name == "Sparks"):
			workshop_requested.emit()
		elif nearby_npc() >= 0:
			talk(nearby_npc())


func _look_by(amount: Vector2) -> void:
	if driving >= 0:
		_orbit = wrapf(_orbit - amount.x, -PI, PI)
		_idle_look = 0.0
	else:
		_yaw = wrapf(_yaw - amount.x, -PI, PI)
	_pitch = clampf(_pitch - amount.y, -1.0, 0.25)


func _process(delta: float) -> void:
	if not _ready_to_play:
		return
	delta = minf(delta, 0.05)
	played += delta
	_time += delta
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick != Vector2.ZERO:
		_look_by(stick * delta * 2.6 * sensitivity)
	if driving >= 0:
		_drive(delta)
	else:
		_walk(delta)
	for news: String in career.advance(delta):
		hud.tell(news)
	_move_people(delta)
	_flicker()
	_move_camera(delta, false)
	_update_hud(delta)


func _walk(delta: float) -> void:
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var pace := 0.0
	if move.length() > 0.1:
		var way := Basis(Vector3.UP, _yaw) * Vector3(move.x, 0.0, move.y)
		var running := Input.is_action_pressed("run")
		pace = (RUN if running else WALK) * minf(move.length(), 1.0)
		var step := Vector2(way.x, way.z).normalized() * pace * delta
		var next := _push_out(position_ + step, 0.35, -1)
		for npc: Dictionary in npcs:
			var other := Vector2(npc.person.position.x, npc.person.position.z)
			if next.distance_to(other) < 0.62:
				next = other + (next - other).normalized() * 0.62
		position_ = next
		heading = lerp_angle(heading, atan2(way.x, way.z), minf(delta * 12.0, 1.0))
		var gait := "run" if running else "walk"
		player.play(gait, pace / player.natural_speed(gait), 0.22)
	else:
		player.play("idle", 1.0, 0.25)
	_place_player()


func _place_player() -> void:
	player.position = Vector3(position_.x, 0.0, position_.y)
	player.rotation.y = heading


func _drive(delta: float) -> void:
	var ride: Dictionary = rides[driving]
	var gas := Input.get_axis("move_back", "move_forward")
	var turn := Input.get_axis("move_right", "move_left")
	var speed: float = ride.speed
	if Input.is_action_pressed("brake"):
		speed = move_toward(speed, 0.0, 22.0 * delta)
	elif gas > 0.05:
		speed = move_toward(speed, ride.top * gas, (ride.accel if speed >= 0.0 else 18.0) * delta)
	elif gas < -0.05:
		speed = move_toward(speed, 6.5 * gas, (ride.accel * 0.7 if speed <= 0.0 else 18.0) * delta)
	else:
		speed = move_toward(speed, 0.0, 4.0 * delta)
	ride.steer = move_toward(ride.steer, turn * lerpf(0.58, 0.2, clampf(absf(speed) / ride.top, 0.0, 1.0)), 1.8 * delta)
	var wheelbase: float = ride.half.y * 1.2
	ride.yaw = wrapf(ride.yaw + speed / wheelbase * tan(ride.steer) * delta, -PI, PI)
	var ahead := Vector2(-sin(ride.yaw), -cos(ride.yaw))
	ride.pos += ahead * speed * delta

	# bump against the world with a few circles down the length of the body
	var radius: float = ride.half.x
	var reach: float = ride.half.y - radius
	var shove := Vector2.ZERO
	for along: float in [1.0, 0.0, -1.0]:
		var spot: Vector2 = ride.pos + ahead * reach * along
		var fix := _push_out(spot, radius * 0.92, driving) - spot
		if fix.length() > shove.length():
			shove = fix
	if shove.length() > 0.001:
		ride.pos += shove
		var head_on := clampf(-shove.normalized().dot(ahead * signf(speed)), 0.0, 1.0)
		speed *= 1.0 - head_on * minf(delta * 14.0 + shove.length(), 1.0)
	ride.speed = speed
	position_ = ride.pos
	_place_ride(ride)
	for spinner: Node3D in ride.parts.wheels:
		spinner.rotate_x(-speed * delta / ride.radius)
	for pivot: Node3D in ride.parts.steering:
		pivot.rotation.y = ride.steer
	_dust[driving].emitting = absf(speed) > 3.0
	if ride.pos.y > HALF - 4.6 and absf(ride.pos.x) < 3.6 and speed > 2.0 and not _leaving:
		_leaving = true
		drive_out.emit(driving)


func _place_ride(ride: Dictionary) -> void:
	ride.node.position = Vector3(ride.pos.x, 0.0, ride.pos.y)
	ride.node.rotation.y = ride.yaw


func _move_people(delta: float) -> void:
	for npc: Dictionary in npcs:
		var person: Person = npc.person
		var at := Vector2(person.position.x, person.position.z)
		var want: float = npc.face
		var walking := false
		npc.talk = maxf(npc.talk - delta, 0.0)
		if npc.talk > 0.0:
			want = atan2(position_.x - at.x, position_.y - at.y)
		elif npc.radius > 0.0:
			if npc.wait > 0.0:
				npc.wait -= delta
				if npc.wait <= 0.0:
					npc.goal = npc.home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, npc.radius)
			else:
				var gap: Vector2 = npc.goal - at
				if gap.length() < 0.25:
					npc.wait = _rng.randf_range(2.0, 6.0)
				else:
					var next := at + gap.normalized() * NPC_WALK * delta
					var fixed := _push_out(next, 0.35, -1)
					if fixed.distance_to(next) > 0.01 or (driving < 0 and fixed.distance_to(position_) < 0.7):
						npc.wait = _rng.randf_range(0.5, 2.0)   # blocked: think again
					else:
						at = fixed
						walking = true
						want = atan2(gap.x, gap.y)
						npc.face = want
		# nobody gets run over: people hop out of the way of a vehicle
		if driving >= 0:
			var ride: Dictionary = rides[driving]
			at = _push_box(at, 0.6, ride.pos, ride.half, ride.yaw)
		person.position = Vector3(at.x, 0.0, at.y)
		person.rotation.y = lerp_angle(person.rotation.y, want, minf(delta * 6.0, 1.0))
		var doing := "walk" if walking else ("talk" if npc.talk > 0.0 else "idle")
		person.play(doing, NPC_WALK / person.natural_speed("walk") if walking else 1.0, 0.35)


func _flicker() -> void:
	for i in _flames.size():
		var swell := 1.0 + sin(_time * (9.0 + i * 2.3) + i) * 0.22 + sin(_time * 23.0 + i * 5.0) * 0.1
		_flames[i].scale = Vector3(1.0, swell, 1.0)
		_flames[i].rotation = Vector3(sin(_time * 5.0 + i) * 0.14, _time * 1.3 + i, cos(_time * 6.0 + i) * 0.14)
	if _fire_light:
		_fire_light.light_energy = 1.5 + sin(_time * 13.0) * 0.2 + sin(_time * 31.0) * 0.12


func _move_camera(delta: float, snap: bool) -> void:
	var target: Vector3
	var offset: Vector3
	var yaw := _yaw
	if driving >= 0:
		var ride: Dictionary = rides[driving]
		_idle_look += delta
		if _idle_look > 1.6 and absf(ride.speed) > 1.0:
			_orbit = lerp_angle(_orbit, 0.0, minf(delta * 2.0, 1.0))
		yaw = ride.yaw + _orbit
		target = ride.node.position + Vector3(0, ride.half.y * 0.55, 0)
		offset = Vector3(0, 0.4, ride.half.y * 2.5 + 1.2)
		_yaw = yaw
	else:
		target = Vector3(position_.x, 1.5 * float(look.height), position_.y)
		offset = Vector3(0.42, 0.12, 3.3)
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch)
	var from := target + turn * offset
	from.y = maxf(from.y, 0.35)
	var limit := HALF - 0.4
	from.x = clampf(from.x, -limit, limit)
	from.z = clampf(from.z, -limit, limit)
	var goal := Transform3D(turn, from)
	camera.global_transform = goal if snap else camera.global_transform.interpolate_with(goal, minf(delta * 14.0, 1.0))
	camera.h_offset = 0.0


# ------------------------------------------------------------------ on screen

func _make_hud() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.status(career)
	_hud = CanvasLayer.new()
	add_child(_hud)
	var root_ := Control.new()
	root_.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root_)

	var help := VBoxContainer.new()
	help.position = Vector2(24, 140)
	help.add_theme_constant_override("separation", 6)
	root_.add_child(help)
	for row: Array in [["W A S D", "Walk / drive"], ["SHIFT", "Run"], ["MOUSE", "Look"], ["E", "Talk"],
			["F", "Get in / out"], ["SPACE", "Handbrake"], ["ESC", "Menu"]]:
		var hint := Ui.key_hint(row[0], row[1])
		help.add_child(hint)

	_speech = PanelContainer.new()
	var style := Ui.box(Color(0.03, 0.03, 0.035, 0.85), Color(0.8, 0.8, 0.8, 0.4), 1)
	style.set_content_margin_all(16)
	_speech.add_theme_stylebox_override("panel", style)
	root_.add_child(_speech)
	_speech.anchor_left = 0.22
	_speech.anchor_right = 0.78
	_speech.anchor_top = 0.72
	_speech.anchor_bottom = 0.72
	var column := VBoxContainer.new()
	_speech.add_child(column)
	_speaker = Ui.label("", 24, Color(1.0, 0.78, 0.4), Ui.heading())
	column.add_child(_speaker)
	_words = Ui.label("", 20, Color(0.92, 0.92, 0.92))
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_words)
	_speech.visible = false

	_hud.visible = active


func _anchor_row(node: Control, from_top: float, height: float) -> void:
	node.anchor_left = 0.0
	node.anchor_right = 1.0
	node.anchor_top = from_top
	node.anchor_bottom = from_top
	node.offset_bottom = height


## What the F and E keys would do right now, as [key, meaning] pairs.
func prompts() -> Array:
	var list: Array = []
	if driving >= 0:
		if absf(rides[driving].speed) < 6.0:
			list.append(["F", "Get out of the %s" % rides[driving].name])
		if position_.y > HALF - 22.0 and absf(position_.x) < 14.0:
			list.append(["SOUTH GATE", "Drive through to the wasteland"])
	else:
		if near_bench() or (nearby_npc() >= 0 and npcs[nearby_npc()].name == "Sparks"):
			list.append(["E", "Workshop: upgrades and vehicles"])
		elif nearby_npc() >= 0:
			list.append(["E", "Talk to %s" % npcs[nearby_npc()].name])
		if nearby_ride() >= 0:
			list.append(["F", "Drive the %s" % rides[nearby_ride()].name])
	return list


func _update_hud(delta: float) -> void:
	hud.prompts(prompts())
	hud.status(career)
	_speech_left = maxf(_speech_left - delta, 0.0)
	_speech.visible = _speech_left > 0.0
	hud.speed(roundi(absf(rides[driving].speed) * 2.237) if driving >= 0 else -1)
