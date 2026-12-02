class_name Rides
extends RefCounted
## The scrapyard vehicles: Buggy, Iron Hauler, War Rig and the rivals' cut-downs.
## All face -Z with the wheels resting on y = 0. Upgrade levels change what is bolted on.
##
## build() returns {root, wheels, steering, turrets, deck, bed, seat, radius}:
##   wheels spin about X, steering pivots turn about Y, turrets turn about Y,
##   seat is where the driver's hips go.

const PAINT := preload("res://shaders/paint.gdshader")

static var _materials := {}


static func paint(colour: Color, wear := 0.5, metallic := 0.25) -> ShaderMaterial:
	var key := "paint %s %.2f" % [colour.to_html(), wear]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = PAINT
		material.set_shader_parameter("paint", colour)
		material.set_shader_parameter("wear", wear)
		material.set_shader_parameter("metallic", metallic)
		material.set_shader_parameter("rust_tex", load("res://assets/scene/rust_diff.jpg"))
		material.set_shader_parameter("rust_normal", load("res://assets/scene/rust_nor.jpg"))
		_materials[key] = material
	return _materials[key]


static func plain(colour: Color, rough := 0.8, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := "plain %s %.2f %.2f %.2f" % [colour.to_html(), rough, metal, glow]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.roughness = rough
		material.metallic = metal
		if colour.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = colour
			material.emission_energy_multiplier = glow
		_materials[key] = material
	return _materials[key]


static func _palette(colour: Color, wear := 0.46) -> Dictionary:
	return {
		"paint": paint(colour, wear),
		"trim": paint(colour.darkened(0.45), 0.6),
		"iron": paint(Color(0.2, 0.185, 0.17), 0.8, 0.65),
		"rust": paint(Color(0.34, 0.2, 0.12), 1.0, 0.35),
		"frame": plain(Color(0.055, 0.052, 0.05), 0.55, 0.55),
		"steel": plain(Color(0.5, 0.47, 0.43), 0.34, 0.85),
		"rubber": plain(Color(0.045, 0.038, 0.033), 0.96),
		"black": plain(Color(0.015, 0.015, 0.015), 0.9),
		"leather": plain(Color(0.12, 0.065, 0.035), 0.7),
		"glass": plain(Color(0.1, 0.17, 0.2, 0.42), 0.04, 0.6),
		"lamp": plain(Color(1.0, 0.88, 0.62), 0.2, 0.0, 0.8),
		"tail": plain(Color(0.8, 0.05, 0.02), 0.3, 0.0, 0.7),
		"canvas": plain(Color(0.28, 0.22, 0.13), 0.95),
		"red": paint(Color(0.55, 0.07, 0.04), 0.4),
		"flag": plain(colour, 0.9),
	}


static func build(kind: String, levels := {}, colour := Color(0.1, 0.55, 0.85)) -> Dictionary:
	var parts := {"root": Node3D.new(), "wheels": [], "steering": [], "turrets": []}
	var m := _palette(colour, levels.get("wear", 0.46))
	var s := Sculpt.new()
	match kind:
		"hauler": _hauler(parts, s, m, levels)
		"rig": _rig(parts, s, m, levels)
		"rival": _buggy(parts, s, m, levels, true)
		_: _buggy(parts, s, m, levels, false)
	s.commit(parts.root)
	if levels.get("wreck", false):
		# a stripped hulk for the scrap piles: no wheels, no gun
		for turret: Node3D in parts.turrets:
			turret.free()
		for spinner: Node3D in parts.wheels:
			spinner.free()
		parts.turrets.clear()
		parts.wheels.clear()
		parts.steering.clear()
	return parts


## Puts a person behind the wheel. The vehicle must already be in the scene tree.
static func seat_driver(ride: Dictionary, look: Dictionary) -> Person:
	var person := Person.new()
	ride.seat.add_child(person)
	person.build(look)
	seat_person(ride, person)
	return person


## Sits a person who is already built and is a child of the seat.
static func seat_person(ride: Dictionary, person: Person) -> void:
	person.position = Vector3.ZERO
	person.rotation = Vector3(0, PI, 0)
	person.sit()
	person.position -= ride.seat.to_local(person.hips())
	if ride.has("grip"):
		var grip: Node3D = ride.grip
		for hand: Array in [["l", -1.0], ["r", 1.0]]:
			person.reach(hand[0], grip.to_global(Vector3(hand[1] * 0.16, 0.0, 0.07)))


static func _node(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


# ------------------------------------------------------------------ shared parts

## One wheel as a node that spins about X. `side` is +1 for the right of the vehicle.
static func wheel(radius: float, width: float, side: float, m: Dictionary) -> Node3D:
	var node := Node3D.new()
	var s := Sculpt.new()
	var r := radius
	var w := width
	s.lathe(m.rubber, [Vector2(-w * 0.36, r * 0.58), Vector2(-w * 0.5, r * 0.68), Vector2(-w * 0.5, r * 0.82),
			Vector2(-w * 0.43, r * 0.91), Vector2(-w * 0.3, r * 0.935), Vector2(w * 0.3, r * 0.935),
			Vector2(w * 0.43, r * 0.91), Vector2(w * 0.5, r * 0.82), Vector2(w * 0.5, r * 0.68),
			Vector2(w * 0.36, r * 0.58)], Vector3.ZERO, Vector3.RIGHT, 32)
	# chunky chevron tread
	var lugs := 20
	for k in lugs:
		for half: float in [-1.0, 1.0]:
			var angle := TAU * (k + (0.25 if half > 0.0 else 0.0)) / lugs
			var radial := Vector3(0.0, cos(angle), sin(angle))
			var basis := Basis(Vector3.RIGHT, radial, Vector3.RIGHT.cross(radial))
			basis = Basis(radial, 0.42 * half) * basis
			s.block(m.rubber, Vector3(w * 0.5, r * 0.11, TAU * r / lugs * 0.46),
					Vector3(half * w * 0.22, 0, 0) + radial * r * 0.945, basis, 0.012)
	# dished rim, spokes, hub and nuts on the outer face
	var dish := [Vector2(side * w * 0.36, r * 0.6), Vector2(side * w * 0.52, r * 0.62), Vector2(side * w * 0.52, r * 0.54),
			Vector2(side * w * 0.22, r * 0.47), Vector2(side * w * 0.2, 0.0)]
	if side < 0.0:
		dish.reverse()
	s.lathe(m.iron, dish, Vector3.ZERO)
	s.disc(m.black, Vector3(-side * w * 0.3, 0, 0), Vector3.RIGHT, r * 0.6, 0.02, 20)
	for k in 6:
		var angle := TAU * k / 6.0
		var radial := Vector3(0.0, cos(angle), sin(angle))
		var basis := Basis(Vector3.RIGHT, radial, Vector3.RIGHT.cross(radial))
		s.block(m.steel, Vector3(w * 0.12, r * 0.36, r * 0.11), Vector3(side * w * 0.3, 0, 0) + radial * r * 0.31, basis, 0.014)
		s.disc(m.steel, Vector3(side * w * 0.44, 0, 0) + radial.rotated(Vector3.RIGHT, 0.5) * r * 0.1,
				Vector3.RIGHT, r * 0.024, w * 0.08, 8)
	for k in 14:
		var angle := TAU * k / 14.0
		s.disc(m.steel, Vector3(side * w * 0.535, cos(angle) * r * 0.58, sin(angle) * r * 0.58), Vector3.RIGHT,
				r * 0.022, 0.025, 8)
	s.disc(m.iron, Vector3(side * w * 0.38, 0, 0), Vector3.RIGHT, r * 0.16, w * 0.14)
	s.disc(m.steel, Vector3(side * w * 0.47, 0, 0), Vector3.RIGHT, r * 0.065, w * 0.12, 12)
	s.commit(node)
	return node


static func _axle(parts: Dictionary, s: Sculpt, m: Dictionary, z: float, x: float, radius: float, width: float,
		steers: bool) -> void:
	for side: float in [-1.0, 1.0]:
		var pivot := _node(parts.root, Vector3(side * x, radius, z))
		var spinner := wheel(radius, width, side, m)
		pivot.add_child(spinner)
		parts.wheels.append(spinner)
		if steers:
			parts.steering.append(pivot)
		# coil spring and damper
		var top := Vector3(side * (x - width * 0.85), radius + 0.42, z + 0.1)
		var bottom := Vector3(side * (x - width * 0.62), radius, z)
		s.tube(m.steel, [bottom, top], 0.03, 6)
		for coil in 6:
			var at := bottom.lerp(top, 0.22 + coil * 0.12)
			s.disc(m.red, at, (top - bottom).normalized(), 0.065, 0.022, 10)
		s.tube(m.frame, [Vector3(0, radius * 0.85, z - 0.22), Vector3(side * (x - width * 0.6), radius, z)], 0.04, 6)
		s.tube(m.frame, [Vector3(0, radius * 0.85, z + 0.22), Vector3(side * (x - width * 0.6), radius, z)], 0.04, 6)
	s.tube(m.frame, [Vector3(-x + width * 0.55, radius, z), Vector3(x - width * 0.55, radius, z)], 0.065, 8)
	s.disc(m.iron, Vector3(0, radius, z), Vector3.FORWARD, 0.16, 0.24, 12)


## A curved wheel guard.
static func _fender(s: Sculpt, material: Material, z: float, y: float, radius: float, inner: float, outer: float,
		from := 0.3, to := PI - 0.3, thick := 0.045) -> void:
	var outline: Array = []
	var steps := 10
	for i in steps + 1:
		var a := lerpf(from, to, float(i) / steps)
		outline.append(Vector2(z + cos(a) * (radius + thick), y + sin(a) * (radius + thick)))
	for i in steps + 1:
		var a := lerpf(to, from, float(i) / steps)
		outline.append(Vector2(z + cos(a) * radius, y + sin(a) * radius))
	for side: float in [-1.0, 1.0]:
		s.slab(material, outline, minf(side * inner, side * outer), maxf(side * inner, side * outer), 0.016)


static func _headlight(s: Sculpt, m: Dictionary, at: Vector3, radius := 0.11) -> void:
	s.disc(m.frame, at + Vector3(0, 0, 0.05), Vector3.BACK, radius * 1.22, 0.14, 16)
	s.disc(m.lamp, at + Vector3(0, 0, -0.025), Vector3.BACK, radius * 0.86, 0.02, 16)
	s.tube(m.steel, [at + Vector3(-radius, 0, -0.07), at + Vector3(radius, 0, -0.07)], 0.009, 5)
	s.tube(m.steel, [at + Vector3(0, -radius, -0.07), at + Vector3(0, radius, -0.07)], 0.009, 5)


static func _rivets(s: Sculpt, m: Dictionary, from: Vector3, to: Vector3, count: int, out: Vector3) -> void:
	for i in count:
		s.disc(m.steel, from.lerp(to, float(i) / maxi(count - 1, 1)), out, 0.022, 0.025, 7)


static func _spike(s: Sculpt, material: Material, base: Vector3, way: Vector3, length := 0.28, radius := 0.05) -> void:
	s.lathe(material, [Vector2(0.0, radius), Vector2(length, 0.0)], base, way, 8)


static func _jerrycan(s: Sculpt, m: Dictionary, at: Vector3, material: Material) -> void:
	s.block(material, Vector3(0.17, 0.44, 0.34), at, Basis.IDENTITY, 0.05)
	s.tube(m.frame, [at + Vector3(0, 0.2, -0.1), at + Vector3(0, 0.29, -0.08), at + Vector3(0, 0.29, 0.06),
			at + Vector3(0, 0.2, 0.08)], 0.018, 6, 0.05)
	s.disc(m.steel, at + Vector3(0, 0.25, 0.12), Vector3.UP, 0.04, 0.07, 10)


static func _barrel(s: Sculpt, material: Material, at: Vector3, radius := 0.24, tall := 0.62) -> void:
	var h := tall * 0.5
	s.lathe(material, [Vector2(-h, 0.0), Vector2(-h, radius), Vector2(-h * 0.45, radius), Vector2(-h * 0.4, radius * 1.07),
			Vector2(-h * 0.32, radius), Vector2(h * 0.32, radius), Vector2(h * 0.4, radius * 1.07),
			Vector2(h * 0.45, radius), Vector2(h, radius), Vector2(h, radius * 0.9), Vector2(h * 0.94, 0.0)], at, Vector3.UP, 18)


static func _seat(s: Sculpt, m: Dictionary, at: Vector3) -> void:
	s.block(m.leather, Vector3(0.44, 0.12, 0.46), at, Basis.IDENTITY, 0.05)
	var back := Basis(Vector3.RIGHT, 0.16)
	s.block(m.leather, Vector3(0.46, 0.62, 0.12), at + Vector3(0, 0.32, 0.27), back, 0.05)
	for x: float in [-0.1, 0.1]:
		s.block(m.black, Vector3(0.05, 0.5, 0.02), at + Vector3(x, 0.32, 0.2), back, 0.008)


static func _steering_wheel(parts: Dictionary, s: Sculpt, m: Dictionary, at: Vector3) -> void:
	var tilt := Basis(Vector3.RIGHT, -0.5)
	parts.grip = _node(parts.root, at)
	parts.grip.basis = tilt
	var ring: Array = []
	for i in 17:
		var a := TAU * i / 16.0
		ring.append(at + tilt * Vector3(cos(a) * 0.17, sin(a) * 0.17, 0.0))
	s.tube(m.black, ring, 0.022, 6, 0.02)
	for a: float in [0.0, PI, PI * 1.5]:
		s.tube(m.frame, [at, at + tilt * Vector3(cos(a) * 0.16, sin(a) * 0.16, 0.0)], 0.014, 5)
	s.tube(m.frame, [at, at + tilt * Vector3(0, 0, -0.28)], 0.025, 6)


static func _turret(parts: Dictionary, m: Dictionary, at: Vector3, twin: bool, scale_ := 1.0) -> void:
	var base := Sculpt.new()
	base.disc(m.frame, at, Vector3.UP, 0.3 * scale_, 0.07, 18)
	base.commit(parts.root)
	var yaw := _node(parts.root, at + Vector3(0, 0.05, 0))
	yaw.scale = Vector3.ONE * scale_
	var s := Sculpt.new()
	s.disc(m.iron, Vector3(0, 0.04, 0), Vector3.UP, 0.23, 0.08, 16)
	s.tube(m.frame, [Vector3(0, 0.05, 0), Vector3(0, 0.24, 0)], 0.055, 8)
	s.block(m.iron, Vector3(0.24 if twin else 0.15, 0.15, 0.46), Vector3(0, 0.3, 0.02), Basis.IDENTITY, 0.025)
	for x: float in ([-0.075, 0.075] if twin else [0.0]):
		s.tube(m.frame, [Vector3(x, 0.31, -0.18), Vector3(x, 0.31, -0.98)], 0.027, 8)
		s.tube(m.iron, [Vector3(x, 0.31, -0.22), Vector3(x, 0.31, -0.62)], 0.048, 10)
		s.disc(m.steel, Vector3(x, 0.31, -0.98), Vector3.BACK, 0.042, 0.1, 10)
	for side: float in [-1.0, 1.0]:
		s.slab(m.paint, [Vector2(-0.25, 0.14), Vector2(-0.19, 0.56), Vector2(-0.14, 0.55), Vector2(-0.2, 0.14)],
				minf(side * 0.15, side * 0.42), maxf(side * 0.15, side * 0.42), 0.012)
	s.block(m.trim, Vector3(0.17, 0.16, 0.26), Vector3(0.24, 0.24, 0.1), Basis.IDENTITY, 0.025)
	s.tube(m.frame, [Vector3(-0.07, 0.3, 0.24), Vector3(-0.1, 0.24, 0.38)], 0.018, 6)
	s.tube(m.frame, [Vector3(0.07, 0.3, 0.24), Vector3(0.1, 0.24, 0.38)], 0.018, 6)
	s.commit(yaw)
	parts.turrets.append(yaw)


static func _flag(s: Sculpt, m: Dictionary, foot: Vector3, tall: float) -> void:
	var top := foot + Vector3(0, tall, 0.14)
	s.tube(m.frame, [foot, top], 0.012, 5)
	for i in 6:
		var a := top + Vector3(0, -0.02, i * 0.085)
		var b := top + Vector3(0, -0.02, (i + 1) * 0.085)
		var drop := Vector3(0, -0.3 + i * 0.028, 0)
		var next := Vector3(0, -0.3 + (i + 1) * 0.028, 0)
		var wave := Vector3(sin(i * 1.4) * 0.035, 0, 0)
		var wave_next := Vector3(sin((i + 1) * 1.4) * 0.035, 0, 0)
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT]:
			s.quad(m.flag, a + wave, b + wave_next, b + next + wave_next, a + drop + wave, side)


# ------------------------------------------------------------------ buggy

static func _buggy(parts: Dictionary, s: Sculpt, m: Dictionary, levels: Dictionary, rival: bool) -> void:
	var armour: int = levels.get("armour", 0)
	var engine: int = levels.get("engine", 0)
	var gun: int = levels.get("gun", 0)
	_axle(parts, s, m, -1.2, 0.9, 0.46, 0.36, true)
	_axle(parts, s, m, 1.16, 0.92, 0.49, 0.42, false)
	for x: float in [-0.5, 0.5]:
		s.tube(m.frame, [Vector3(x, 0.45, -1.75), Vector3(x, 0.4, -0.7), Vector3(x, 0.4, 0.8), Vector3(x, 0.52, 1.75)], 0.06, 8)
	# nose and bonnet, floor, rear deck
	s.slab(m.paint, [Vector2(-1.84, 0.56), Vector2(-1.86, 0.78), Vector2(-1.7, 0.9), Vector2(-1.2, 0.99),
			Vector2(-0.58, 1.08), Vector2(-0.5, 1.02), Vector2(-0.5, 0.56), Vector2(-1.7, 0.46)], -0.56, 0.56, 0.07)
	s.slab(m.frame, [Vector2(-0.52, 0.46), Vector2(-0.52, 0.58), Vector2(0.86, 0.58), Vector2(0.86, 0.46)], -0.6, 0.6, 0.03)
	s.slab(m.paint, [Vector2(0.82, 0.48), Vector2(0.82, 1.06), Vector2(0.94, 1.12), Vector2(1.12, 0.94),
			Vector2(1.74, 0.9), Vector2(1.84, 0.76), Vector2(1.8, 0.56), Vector2(1.55, 0.48)], -0.55, 0.55, 0.06)
	# half doors with a swept top edge
	for side: float in [-1.0, 1.0]:
		var left := minf(side * 0.57, side * 0.65)
		s.slab(m.trim if rival else m.paint, [Vector2(-0.62, 0.5), Vector2(-0.62, 1.07), Vector2(-0.38, 1.1),
				Vector2(-0.12, 0.88), Vector2(0.4, 0.86), Vector2(0.78, 1.08), Vector2(0.92, 1.06),
				Vector2(0.92, 0.5)], left, left + 0.08, 0.022)
		_rivets(s, m, Vector3(side * 0.655, 0.58, -0.54), Vector3(side * 0.655, 0.58, 0.84), 9, Vector3.RIGHT)
		s.tube(m.frame, [Vector3(side * 0.62, 0.5, -0.7), Vector3(side * 0.88, 0.42, -0.55),
				Vector3(side * 0.88, 0.42, 0.55), Vector3(side * 0.62, 0.5, 0.7)], 0.038, 7)
	_fender(s, m.paint, -1.2, 0.46, 0.56, 0.6, 1.1, 0.45, PI - 0.4)
	_fender(s, m.paint, 1.16, 0.49, 0.6, 0.6, 1.17, 0.35, PI - 0.5)
	# bonnet scoop and vents
	s.slab(m.trim, [Vector2(-1.38, 0.95), Vector2(-1.32, 1.1), Vector2(-0.86, 1.12), Vector2(-0.82, 1.02)], -0.2, 0.2, 0.035)
	s.block(m.black, Vector3(0.3, 0.07, 0.03), Vector3(0, 1.045, -1.355), Basis(Vector3.RIGHT, 0.4), 0.008)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			s.block(m.black, Vector3(0.16, 0.012, 0.045), Vector3(side * 0.38, 0.952 + i * 0.0135, -1.38 + i * 0.12),
					Basis(Vector3.RIGHT, -0.15), 0.004)
	# grille, lamps and bull bar
	s.block(m.black, Vector3(0.52, 0.24, 0.05), Vector3(0, 0.69, -1.865), Basis.IDENTITY, 0.012)
	for i in 7:
		s.block(m.steel, Vector3(0.028, 0.23, 0.03), Vector3(-0.21 + i * 0.07, 0.69, -1.895), Basis.IDENTITY, 0.008)
	for side: float in [-1.0, 1.0]:
		_headlight(s, m, Vector3(side * 0.41, 0.72, -1.9), 0.1)
	s.tube(m.frame, [Vector3(-0.86, 0.5, -1.72), Vector3(-0.68, 0.5, -2.08), Vector3(0.68, 0.5, -2.08),
			Vector3(0.86, 0.5, -1.72)], 0.055, 9)
	s.tube(m.frame, [Vector3(-0.6, 0.5, -2.08), Vector3(-0.54, 0.9, -2.0), Vector3(0.54, 0.9, -2.0),
			Vector3(0.6, 0.5, -2.08)], 0.042, 8)
	for x: float in [-0.18, 0.18]:
		s.tube(m.frame, [Vector3(x, 0.5, -2.08), Vector3(x, 0.9, -2.0)], 0.032, 7)
	# roll cage
	for side: float in [-1.0, 1.0]:
		s.tube(m.frame, [Vector3(side * 0.6, 1.02, -0.6), Vector3(side * 0.54, 1.82, -0.18), Vector3(side * 0.54, 1.84, 0.7),
				Vector3(side * 0.56, 1.02, 1.12)], 0.048, 9, 0.2)
		s.tube(m.frame, [Vector3(side * 0.54, 1.82, 0.5), Vector3(side * 0.5, 0.92, 1.5)], 0.034, 7)
		s.tube(m.frame, [Vector3(side * 0.6, 0.98, 0.82), Vector3(side * 0.54, 1.82, 0.62)], 0.036, 7)
		# mirror
		s.tube(m.frame, [Vector3(side * 0.61, 1.12, -0.55), Vector3(side * 0.86, 1.24, -0.6)], 0.018, 6)
		s.block(m.paint, Vector3(0.18, 0.14, 0.07), Vector3(side * 0.9, 1.27, -0.6), Basis.IDENTITY, 0.025)
		s.block(m.glass, Vector3(0.14, 0.1, 0.006), Vector3(side * 0.9, 1.27, -0.558), Basis.IDENTITY, 0.001)
	for z: float in [-0.18, 0.7]:
		s.tube(m.frame, [Vector3(-0.54, 1.83, z), Vector3(0.54, 1.83, z)], 0.045, 8)
	s.tube(m.frame, [Vector3(-0.6, 1.08, -0.58), Vector3(0.6, 1.08, -0.58)], 0.032, 7)
	s.quad(m.glass, Vector3(-0.54, 1.11, -0.57), Vector3(0.54, 1.11, -0.57), Vector3(0.49, 1.76, -0.23),
			Vector3(-0.49, 1.76, -0.23), Vector3(0, 0.4, -1))
	if rival:
		s.slab(m.rust, [Vector2(-0.24, 1.86), Vector2(-0.22, 1.91), Vector2(0.76, 1.93), Vector2(0.78, 1.88)], -0.6, 0.6, 0.015)
		_rivets(s, m, Vector3(-0.5, 1.925, -0.1), Vector3(0.5, 1.925, -0.1), 7, Vector3.UP)
	# lamp bar
	s.tube(m.frame, [Vector3(-0.44, 1.94, -0.18), Vector3(0.44, 1.94, -0.18)], 0.022, 6)
	for x: float in [-0.33, -0.11, 0.11, 0.33]:
		_headlight(s, m, Vector3(x, 1.96, -0.22), 0.058)
	# cockpit (right-hand drive)
	s.block(m.black, Vector3(1.06, 0.18, 0.18), Vector3(0, 0.98, -0.46), Basis.IDENTITY, 0.05)
	for x: float in [0.16, 0.3, 0.44]:
		s.disc(m.steel, Vector3(x, 1.01, -0.365), Vector3.BACK, 0.045, 0.02, 12)
	_steering_wheel(parts, s, m, Vector3(0.3, 1.1, -0.1))
	for x: float in [-0.3, 0.3]:
		_seat(s, m, Vector3(x, 0.66, 0.3))
	parts.seat = _node(parts.root, Vector3(0.3, 0.82, 0.36))
	# engine out in the open behind the seats
	s.block(m.iron, Vector3(0.62, 0.24, 0.56), Vector3(0, 1.07, 1.4), Basis.IDENTITY, 0.05)
	for side: float in [-1.0, 1.0]:
		var bank := Basis(Vector3.BACK, -side * 0.5)
		s.block(m.steel, Vector3(0.18, 0.13, 0.52), Vector3(side * 0.2, 1.24, 1.4), bank, 0.04)
		for i in 4:
			var z := 1.2 + i * 0.135
			s.tube(m.rust, [Vector3(side * 0.3, 1.2, z), Vector3(side * 0.48, 1.1, z), Vector3(side * 0.5, 0.92, z + 0.1)], 0.028, 7, 0.08)
		s.tube(m.rust, [Vector3(side * 0.5, 0.92, 1.25), Vector3(side * 0.52, 0.78, 1.75), Vector3(side * 0.52, 0.78, 2.12)], 0.06, 9)
		s.disc(m.black, Vector3(side * 0.52, 0.78, 2.13), Vector3.BACK, 0.043, 0.01, 10)
	s.disc(m.black, Vector3(0, 1.34, 1.4), Vector3.UP, 0.17, 0.1, 18)
	s.disc(m.steel, Vector3(0, 1.41, 1.4), Vector3.UP, 0.19, 0.035, 18)
	if engine >= 2:
		for side: float in [-1.0, 1.0]:
			s.tube(m.steel, [Vector3(side * 0.5, 0.95, 1.1), Vector3(side * 0.68, 1.15, 1.05), Vector3(side * 0.68, 2.0, 1.15)], 0.05, 9)
			s.disc(m.black, Vector3(side * 0.68, 2.01, 1.152), Vector3.UP, 0.035, 0.01, 10)
	if engine >= 5:
		s.block(m.steel, Vector3(0.34, 0.2, 0.42), Vector3(0, 1.5, 1.4), Basis.IDENTITY, 0.06)
		s.slab(m.red, [Vector2(1.2, 1.6), Vector2(1.18, 1.76), Vector2(1.5, 1.78), Vector2(1.62, 1.6)], -0.14, 0.14, 0.035)
	# spare wheel, cans, tail lamps, flag
	var spare := wheel(0.4, 0.28, 1.0, m)
	spare.position = Vector3(-0.12, 0.98, 2.02)
	spare.rotation.y = -PI / 2.0
	parts.root.add_child(spare)
	_jerrycan(s, m, Vector3(0.72, 0.98, 0.5 + 0.02), m.red)
	for side: float in [-1.0, 1.0]:
		s.block(m.tail, Vector3(0.14, 0.07, 0.03), Vector3(side * 0.38, 0.72, 1.85), Basis.IDENTITY, 0.012)
	if not levels.get("wreck", false):
		_flag(s, m, Vector3(-0.5, 0.92, 1.66), 1.6)
	parts.deck = _node(parts.root, Vector3(0, 1.45, 1.4))
	parts.bed = parts.deck
	# bolted-on armour
	if armour >= 1:
		for side: float in [-1.0, 1.0]:
			var left := minf(side * 0.66, side * 0.7)
			s.slab(m.iron, [Vector2(-0.46, 0.56), Vector2(-0.4, 0.84), Vector2(0.58, 0.8), Vector2(0.66, 0.54)], left, left + 0.04, 0.012)
			_rivets(s, m, Vector3(side * 0.705, 0.76, -0.36), Vector3(side * 0.705, 0.74, 0.54), 5, Vector3.RIGHT)
	if armour >= 2 or rival:
		for x: float in [-0.3, 0.0, 0.3]:
			s.tube(m.iron, [Vector3(x, 1.1, -0.62), Vector3(x * 0.92, 1.8, -0.26)], 0.02, 6)
	if armour >= 4:
		s.slab(m.iron, [Vector2(-0.82, 1.075), Vector2(-0.8, 1.105), Vector2(-0.58, 1.12), Vector2(-0.58, 1.085)], -0.5, 0.5, 0.01)
		_fender(s, m.iron, -1.2, 0.46, 0.612, 0.74, 1.04, 0.8, PI - 0.75, 0.03)
		_fender(s, m.iron, 1.16, 0.49, 0.652, 0.74, 1.1, 0.7, PI - 0.85, 0.03)
	if armour >= 6:
		for side: float in [-1.0, 1.0]:
			s.block(m.iron, Vector3(0.06, 0.2, 1.1), Vector3(side * 0.93, 0.47, 0.0), Basis.IDENTITY, 0.015)
	if armour >= 8:
		for x: float in [-0.5, -0.17, 0.17, 0.5]:
			_spike(s, m.steel, Vector3(x, 0.5, -2.12), Vector3.FORWARD, 0.3)
		for side: float in [-1.0, 1.0]:
			for z: float in [-0.35, 0.0, 0.35]:
				_spike(s, m.steel, Vector3(side * 0.96, 0.48, z), Vector3(side, 0, 0), 0.22)
	_turret(parts, m, Vector3(0, 1.89 if not rival else 1.95, 0.34), gun >= 5, 0.92)


# ------------------------------------------------------------------ Iron Hauler

static func _hauler(parts: Dictionary, s: Sculpt, m: Dictionary, levels: Dictionary) -> void:
	var armour: int = levels.get("armour", 0)
	var engine: int = levels.get("engine", 0)
	var gun: int = levels.get("gun", 0)
	_axle(parts, s, m, -1.55, 1.04, 0.58, 0.44, true)
	_axle(parts, s, m, 1.5, 1.04, 0.58, 0.46, false)
	for x: float in [-0.6, 0.6]:
		s.block(m.frame, Vector3(0.14, 0.2, 4.5), Vector3(x, 0.7, 0.05), Basis.IDENTITY, 0.03)
	# bonnet
	s.slab(m.paint, [Vector2(-2.32, 0.76), Vector2(-2.34, 1.34), Vector2(-2.16, 1.5), Vector2(-1.5, 1.6),
			Vector2(-0.92, 1.62), Vector2(-0.92, 0.72), Vector2(-2.2, 0.66)], -0.76, 0.76, 0.09)
	s.slab(m.trim, [Vector2(-1.98, 1.51), Vector2(-1.86, 1.69), Vector2(-1.08, 1.72), Vector2(-1.0, 1.6)], -0.28, 0.28, 0.05)
	s.block(m.black, Vector3(0.42, 0.1, 0.03), Vector3(0, 1.62, -1.945), Basis(Vector3.RIGHT, 0.58), 0.01)
	# cab: doors, pillars, glass and roof
	s.slab(m.paint, [Vector2(-0.96, 0.72), Vector2(-0.96, 1.66), Vector2(0.62, 1.66), Vector2(0.66, 0.72)], -0.96, 0.96, 0.07)
	s.slab(m.paint, [Vector2(-0.58, 2.32), Vector2(-0.5, 2.46), Vector2(0.5, 2.48), Vector2(0.62, 2.34)], -0.9, 0.9, 0.07)
	for side: float in [-1.0, 1.0]:
		s.tube(m.paint, [Vector3(side * 0.88, 1.64, -0.92), Vector3(side * 0.83, 2.38, -0.52)], 0.065, 8)
		s.tube(m.paint, [Vector3(side * 0.88, 1.64, 0.06), Vector3(side * 0.84, 2.38, 0.06)], 0.05, 8)
		s.tube(m.paint, [Vector3(side * 0.88, 1.64, 0.56), Vector3(side * 0.83, 2.38, 0.52)], 0.075, 8)
		s.quad(m.glass, Vector3(side * 0.89, 1.67, -0.86), Vector3(side * 0.89, 1.67, 0.5), Vector3(side * 0.85, 2.34, 0.48),
				Vector3(side * 0.85, 2.34, -0.5), Vector3(side, 0, 0))
		# door seam, handle and mirror
		s.block(m.black, Vector3(0.012, 0.8, 0.018), Vector3(side * 0.962, 1.18, 0.1), Basis.IDENTITY, 0.002)
		s.block(m.steel, Vector3(0.03, 0.045, 0.17), Vector3(side * 0.975, 1.43, -0.06), Basis.IDENTITY, 0.012)
		s.tube(m.frame, [Vector3(side * 0.92, 1.62, -0.82), Vector3(side * 1.22, 1.78, -0.92), Vector3(side * 1.22, 2.05, -0.92)], 0.024, 6)
		s.block(m.frame, Vector3(0.2, 0.34, 0.09), Vector3(side * 1.24, 1.94, -0.92), Basis.IDENTITY, 0.03)
		s.tube(m.frame, [Vector3(side * 0.9, 0.62, -0.85), Vector3(side * 1.16, 0.52, -0.7), Vector3(side * 1.16, 0.52, 0.5),
				Vector3(side * 0.9, 0.62, 0.65)], 0.05, 7)
	s.quad(m.glass, Vector3(-0.86, 1.68, -0.91), Vector3(0.86, 1.68, -0.91), Vector3(0.81, 2.36, -0.54),
			Vector3(-0.81, 2.36, -0.54), Vector3(0, 0.45, -1))
	s.quad(m.glass, Vector3(-0.82, 1.7, 0.58), Vector3(0.82, 1.7, 0.58), Vector3(0.8, 2.32, 0.55),
			Vector3(-0.8, 2.32, 0.55), Vector3(0, 0, 1))
	s.tube(m.frame, [Vector3(0, 1.67, -0.935), Vector3(0, 2.37, -0.555)], 0.028, 6)
	_seat(s, m, Vector3(0.42, 1.22, 0.1))
	_steering_wheel(parts, s, m, Vector3(0.42, 1.72, -0.3))
	parts.seat = _node(parts.root, Vector3(0.42, 1.38, 0.12))
	# load bed
	s.block(m.iron, Vector3(1.9, 0.14, 1.74), Vector3(0, 0.88, 1.5), Basis.IDENTITY, 0.03)
	for side: float in [-1.0, 1.0]:
		var left := minf(side * 0.88, side * 0.98)
		s.slab(m.paint, [Vector2(0.7, 0.92), Vector2(0.7, 1.5), Vector2(1.0, 1.52), Vector2(1.14, 1.34),
				Vector2(2.34, 1.34), Vector2(2.36, 0.92)], left, left + 0.1, 0.025)
		_rivets(s, m, Vector3(side * 0.985, 1.24, 0.82), Vector3(side * 0.985, 1.24, 2.24), 10, Vector3.RIGHT)
	s.block(m.paint, Vector3(1.86, 0.44, 0.09), Vector3(0, 1.13, 2.34), Basis.IDENTITY, 0.025)
	for x: float in [-0.5, 0.0, 0.5]:
		s.block(m.trim, Vector3(0.1, 0.34, 0.03), Vector3(x, 1.13, 2.395), Basis.IDENTITY, 0.01)
	for side: float in [-1.0, 1.0]:
		s.block(m.tail, Vector3(0.11, 0.2, 0.04), Vector3(side * 0.83, 1.12, 2.4), Basis.IDENTITY, 0.015)
	_barrel(s, m.rust, Vector3(-0.55, 1.28, 2.0), 0.24, 0.64)
	_barrel(s, m.trim, Vector3(-0.52, 1.28, 1.46), 0.22, 0.62)
	_jerrycan(s, m, Vector3(0.7, 1.17, 2.05), m.red)
	s.block(m.canvas, Vector3(0.7, 0.34, 0.6), Vector3(0.38, 1.12, 1.12), Basis(Vector3.UP, 0.25), 0.1)
	_fender(s, m.paint, -1.55, 0.58, 0.71, 0.7, 1.29, 0.4, PI - 0.42, 0.07)
	_fender(s, m.paint, 1.5, 0.58, 0.71, 0.92, 1.3, 0.42, PI - 0.42, 0.07)
	# face
	s.block(m.black, Vector3(1.0, 0.5, 0.06), Vector3(0, 1.08, -2.35), Basis.IDENTITY, 0.02)
	for i in 5:
		s.block(m.steel, Vector3(1.04, 0.035, 0.05), Vector3(0, 0.89 + i * 0.095, -2.39), Basis.IDENTITY, 0.012)
	for side: float in [-1.0, 1.0]:
		_headlight(s, m, Vector3(side * 0.66, 1.2, -2.4), 0.13)
	s.block(m.iron, Vector3(2.1, 0.26, 0.24), Vector3(0, 0.68, -2.48), Basis.IDENTITY, 0.06)
	s.tube(m.frame, [Vector3(-0.98, 0.7, -2.6), Vector3(-0.84, 1.4, -2.58), Vector3(0.84, 1.4, -2.58),
			Vector3(0.98, 0.7, -2.6)], 0.065, 9, 0.2)
	for x: float in [-0.46, 0.46]:
		s.tube(m.frame, [Vector3(x, 0.7, -2.62), Vector3(x, 1.4, -2.58)], 0.042, 7)
	# stacks, roof rack, lamps
	for side: float in [-1.0, 1.0]:
		s.tube(m.rust, [Vector3(side * 0.5, 0.75, 0.55), Vector3(side * 0.84, 1.0, 0.76), Vector3(side * 0.84, 2.85, 0.76)], 0.085, 10, 0.2)
		s.tube(m.steel, [Vector3(side * 0.84, 1.75, 0.76), Vector3(side * 0.84, 2.35, 0.76)], 0.115, 12)
		s.disc(m.black, Vector3(side * 0.84, 2.86, 0.76), Vector3.UP, 0.062, 0.012, 12)
		s.tube(m.frame, [Vector3(side * 0.74, 2.47, -0.46), Vector3(side * 0.76, 2.66, -0.4), Vector3(side * 0.76, 2.66, 0.46),
				Vector3(side * 0.74, 2.47, 0.52)], 0.03, 7)
	s.tube(m.frame, [Vector3(-0.76, 2.66, -0.4), Vector3(0.76, 2.66, -0.4)], 0.03, 7)
	for x: float in [-0.5, -0.17, 0.17, 0.5]:
		_headlight(s, m, Vector3(x, 2.66, -0.47), 0.08)
	if not levels.get("wreck", false):
		_flag(s, m, Vector3(-0.9, 1.4, 2.28), 1.7)
	parts.deck = _node(parts.root, Vector3(0, 1.4, 1.55))
	parts.bed = parts.deck
	if armour >= 1:
		for side: float in [-1.0, 1.0]:
			var left := minf(side * 0.97, side * 1.02)
			s.slab(m.iron, [Vector2(-0.84, 0.78), Vector2(-0.84, 1.52), Vector2(0.0, 1.56), Vector2(0.02, 0.76)], left, left + 0.05, 0.014)
			_rivets(s, m, Vector3(side * 1.025, 1.45, -0.76), Vector3(side * 1.025, 1.48, -0.08), 6, Vector3.RIGHT)
	if armour >= 2:
		for y: float in [1.86, 2.08]:
			var z := -1.0 + (y - 1.68) * 0.52
			s.tube(m.iron, [Vector3(-0.87, y, z), Vector3(0.87, y, z)], 0.025, 6)
		for x: float in [-0.87, 0.87]:
			s.tube(m.iron, [Vector3(x, 1.66, -0.95), Vector3(x, 2.2, -0.73), Vector3(x * 0.96, 2.22, -0.62)], 0.025, 6)
	if armour >= 4:
		for side: float in [-1.0, 1.0]:
			s.block(m.iron, Vector3(0.07, 0.46, 1.4), Vector3(side * 1.04, 1.28, 1.56), Basis(Vector3.BACK, side * 0.05), 0.016)
			_rivets(s, m, Vector3(side * 1.09, 1.44, 0.96), Vector3(side * 1.09, 1.44, 2.16), 7, Vector3.RIGHT)
	if armour >= 6:
		s.slab(m.iron, [Vector2(-0.9, 1.63), Vector2(-0.9, 1.67), Vector2(-1.6, 1.66), Vector2(-1.6, 1.62)], -0.66, -0.34, 0.01)
		s.slab(m.iron, [Vector2(-0.9, 1.63), Vector2(-0.9, 1.67), Vector2(-1.6, 1.66), Vector2(-1.6, 1.62)], 0.34, 0.66, 0.01)
	if armour >= 8:
		for x: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
			_spike(s, m.steel, Vector3(x, 0.68, -2.62), Vector3.FORWARD, 0.36, 0.065)
	if engine >= 5:
		s.block(m.steel, Vector3(0.4, 0.24, 0.5), Vector3(0, 1.84, -1.45), Basis.IDENTITY, 0.07)
		s.slab(m.red, [Vector2(-1.68, 1.94), Vector2(-1.72, 2.1), Vector2(-1.36, 2.12), Vector2(-1.26, 1.94)], -0.17, 0.17, 0.04)
	elif engine >= 2:
		s.tube(m.frame, [Vector3(0.7, 1.5, -1.1), Vector3(1.0, 1.7, -1.0), Vector3(0.98, 2.62, -0.62)], 0.07, 9)
		s.block(m.frame, Vector3(0.22, 0.2, 0.24), Vector3(0.98, 2.68, -0.62), Basis.IDENTITY, 0.06)
	_turret(parts, m, Vector3(0, 2.52, 0.1), gun >= 5, 1.05)


# ------------------------------------------------------------------ War Rig

static func _rig(parts: Dictionary, s: Sculpt, m: Dictionary, levels: Dictionary) -> void:
	var armour: int = levels.get("armour", 0)
	var engine: int = levels.get("engine", 0)
	var gun: int = levels.get("gun", 0)
	_axle(parts, s, m, -2.25, 1.2, 0.68, 0.5, true)
	_axle(parts, s, m, 0.95, 1.2, 0.68, 0.56, false)
	_axle(parts, s, m, 2.45, 1.2, 0.68, 0.56, false)
	for x: float in [-0.65, 0.65]:
		s.block(m.frame, Vector3(0.2, 0.3, 6.1), Vector3(x, 0.84, 0.1), Basis.IDENTITY, 0.04)
	# long bonnet
	s.slab(m.paint, [Vector2(-3.06, 0.96), Vector2(-3.1, 1.76), Vector2(-2.86, 1.96), Vector2(-1.32, 2.06),
			Vector2(-1.32, 0.9), Vector2(-2.9, 0.82)], -0.82, 0.82, 0.12)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			s.block(m.black, Vector3(0.02, 0.4, 0.07), Vector3(side * 0.825, 1.45, -2.5 + i * 0.19), Basis(Vector3.RIGHT, 0.3), 0.005)
	# cab with slit windows
	s.slab(m.paint, [Vector2(-1.36, 0.9), Vector2(-1.38, 2.18), Vector2(-1.06, 2.96), Vector2(-0.86, 3.06),
			Vector2(0.34, 3.06), Vector2(0.48, 2.9), Vector2(0.5, 0.9)], -1.1, 1.1, 0.1)
	var face := func(y: float) -> float: return -1.38 + (y - 2.18) * 0.41
	for side: float in [-1.0, 1.0]:
		var a := side * 0.08
		var b := side * 0.86
		s.quad(m.black, Vector3(a, 2.34, face.call(2.34) - 0.015), Vector3(b, 2.34, face.call(2.34) - 0.015),
				Vector3(b, 2.74, face.call(2.74) - 0.015), Vector3(a, 2.74, face.call(2.74) - 0.015), Vector3(0, 0.4, -1))
		s.quad(m.glass, Vector3(a, 2.36, face.call(2.36) - 0.03), Vector3(b, 2.36, face.call(2.36) - 0.03),
				Vector3(b, 2.72, face.call(2.72) - 0.03), Vector3(a, 2.72, face.call(2.72) - 0.03), Vector3(0, 0.4, -1))
		for x: float in [0.28, 0.48, 0.68]:
			s.tube(m.iron, [Vector3(side * x, 2.3, face.call(2.3) - 0.07), Vector3(side * x, 2.8, face.call(2.8) - 0.07)], 0.024, 6)
		s.block(m.black, Vector3(0.02, 0.44, 0.82), Vector3(side * 1.101, 2.4, -0.55), Basis.IDENTITY, 0.004)
		s.block(m.glass, Vector3(0.012, 0.36, 0.74), Vector3(side * 1.115, 2.4, -0.55), Basis.IDENTITY, 0.002)
		for z: float in [-0.75, -0.55, -0.35]:
			s.tube(m.iron, [Vector3(side * 1.14, 2.18, z), Vector3(side * 1.14, 2.62, z)], 0.024, 6)
		s.block(m.black, Vector3(0.012, 1.1, 0.02), Vector3(side * 1.102, 1.56, 0.02), Basis.IDENTITY, 0.002)
		s.block(m.steel, Vector3(0.035, 0.06, 0.2), Vector3(side * 1.115, 1.84, -0.18), Basis.IDENTITY, 0.012)
		_rivets(s, m, Vector3(side * 1.105, 2.02, -1.22), Vector3(side * 1.105, 2.02, 0.4), 12, Vector3.RIGHT)
		_rivets(s, m, Vector3(side * 1.105, 1.02, -1.22), Vector3(side * 1.105, 1.02, 0.4), 12, Vector3.RIGHT)
		# fuel tank and step
		s.tube(m.iron, [Vector3(side * 1.02, 0.78, -1.28), Vector3(side * 1.02, 0.78, -0.02)], 0.34, 16)
		for z: float in [-1.0, -0.3]:
			s.tube(m.steel, [Vector3(side * 1.02, 0.78, z - 0.03), Vector3(side * 1.02, 0.78, z + 0.03)], 0.356, 16)
		s.disc(m.steel, Vector3(side * 1.02, 1.12, -0.66), Vector3.UP, 0.07, 0.06, 10)
		s.block(m.frame, Vector3(0.34, 0.07, 1.0), Vector3(side * 1.3, 0.5, -0.65), Basis.IDENTITY, 0.02)
		# stacks
		s.tube(m.rust, [Vector3(side * 0.7, 1.0, 0.45), Vector3(side * 0.96, 1.3, 0.72), Vector3(side * 0.96, 3.55, 0.72)], 0.115, 12, 0.25)
		s.tube(m.steel, [Vector3(side * 0.96, 2.1, 0.72), Vector3(side * 0.96, 2.95, 0.72)], 0.155, 14)
		for y: float in [2.3, 2.5, 2.7]:
			s.disc(m.frame, Vector3(side * 0.96, y, 0.72), Vector3.UP, 0.168, 0.05, 14)
		s.disc(m.black, Vector3(side * 0.96, 3.56, 0.72), Vector3.UP, 0.085, 0.014, 12)
	# gun deck
	s.block(m.iron, Vector3(2.2, 0.2, 2.6), Vector3(0, 1.28, 1.86), Basis.IDENTITY, 0.05)
	for side: float in [-1.0, 1.0]:
		var left := minf(side * 1.02, side * 1.14)
		s.slab(m.paint, [Vector2(0.9, 1.34), Vector2(0.9, 1.9), Vector2(1.4, 1.92), Vector2(1.56, 1.72),
				Vector2(2.7, 1.72), Vector2(2.86, 1.92), Vector2(3.16, 1.9), Vector2(3.18, 1.34)], left, left + 0.12, 0.03)
		_rivets(s, m, Vector3(side * 1.145, 1.5, 1.02), Vector3(side * 1.145, 1.5, 3.04), 14, Vector3.RIGHT)
		s.block(m.tail, Vector3(0.14, 0.22, 0.05), Vector3(side * 0.92, 1.28, 3.2), Basis.IDENTITY, 0.02)
	s.block(m.paint, Vector3(2.06, 0.54, 0.12), Vector3(0, 1.62, 3.14), Basis.IDENTITY, 0.03)
	_barrel(s, m.rust, Vector3(-0.68, 1.72, 1.3), 0.26, 0.7)
	_barrel(s, m.trim, Vector3(0.68, 1.72, 1.28), 0.26, 0.7)
	_jerrycan(s, m, Vector3(-0.84, 1.62, 2.86), m.red)
	_fender(s, m.paint, -2.25, 0.68, 0.84, 0.76, 1.5, 0.38, PI - 0.35, 0.09)
	_fender(s, m.iron, 0.95, 0.68, 0.8, 1.14, 1.5, 0.75, PI - 0.55, 0.06)
	_fender(s, m.iron, 2.45, 0.68, 0.8, 1.14, 1.5, 0.55, PI - 0.75, 0.06)
	# nose: grille, lamps and wedge ram
	s.block(m.black, Vector3(1.1, 0.7, 0.07), Vector3(0, 1.38, -3.11), Basis.IDENTITY, 0.02)
	for i in 9:
		s.block(m.steel, Vector3(0.045, 0.68, 0.06), Vector3(-0.48 + i * 0.12, 1.38, -3.16), Basis.IDENTITY, 0.014)
	for side: float in [-1.0, 1.0]:
		_headlight(s, m, Vector3(side * 0.7, 1.52, -3.17), 0.13)
		var tip := Vector3(0, 0.34, -4.02)
		var tip_top := Vector3(0, 1.0, -3.58)
		var wing := Vector3(side * 1.5, 0.34, -3.22)
		var wing_top := Vector3(side * 1.4, 0.96, -3.05)
		s.quad(m.iron, tip, wing, wing_top, tip_top, Vector3(side * 0.5, 0.5, -1))
		s.quad(m.frame, tip, wing, wing_top, tip_top, Vector3(-side * 0.5, -0.5, 1))
		for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			s.tube(m.steel, [tip.lerp(wing, t) + Vector3(0, -0.02, -0.04), tip_top.lerp(wing_top, t) + Vector3(0, 0.03, -0.02)], 0.035, 7)
		s.tube(m.frame, [tip_top, wing_top, Vector3(side * 0.8, 0.9, -2.8)], 0.06, 8)
	# roof furniture
	for x: float in [-0.75, -0.45, 0.45, 0.75]:
		_headlight(s, m, Vector3(x, 3.18, -0.88), 0.095)
	s.tube(m.frame, [Vector3(-0.9, 3.1, -0.84), Vector3(0.9, 3.1, -0.84)], 0.03, 7)
	_seat(s, m, Vector3(0.5, 1.7, -0.3))
	parts.seat = _node(parts.root, Vector3(0.5, 1.87, -0.26))
	parts.enclosed = true
	_flag(s, m, Vector3(-1.06, 1.86, 3.1), 2.0)
	parts.deck = _node(parts.root, Vector3(0, 1.4, 1.9))
	parts.bed = parts.deck
	if engine >= 2:
		s.block(m.steel, Vector3(0.6, 0.3, 0.8), Vector3(0, 2.14, -2.1), Basis.IDENTITY, 0.08)
		for side: float in [-1.0, 1.0]:
			for i in 4:
				var z := -2.4 + i * 0.2
				s.tube(m.rust, [Vector3(side * 0.28, 2.1, z), Vector3(side * 0.72, 2.2, z), Vector3(side * 0.9, 1.7, z + 0.16)], 0.05, 8, 0.15)
	if engine >= 5:
		s.slab(m.red, [Vector2(-2.38, 2.28), Vector2(-2.46, 2.54), Vector2(-1.9, 2.58), Vector2(-1.76, 2.28)], -0.24, 0.24, 0.06)
		s.block(m.black, Vector3(0.38, 0.16, 0.03), Vector3(0, 2.43, -2.45), Basis(Vector3.RIGHT, -0.3), 0.01)
	if armour >= 1:
		for side: float in [-1.0, 1.0]:
			var left := minf(side * 1.1, side * 1.16)
			s.slab(m.iron, [Vector2(-1.22, 1.14), Vector2(-1.24, 1.94), Vector2(-0.2, 1.96), Vector2(-0.16, 1.1)], left, left + 0.06, 0.016)
			_rivets(s, m, Vector3(side * 1.17, 1.84, -1.14), Vector3(side * 1.17, 1.86, -0.28), 7, Vector3.RIGHT)
	if armour >= 4:
		for side: float in [-1.0, 1.0]:
			s.block(m.rust, Vector3(0.08, 0.62, 1.8), Vector3(side * 1.18, 1.78, 2.1), Basis(Vector3.BACK, side * 0.08), 0.02)
			_rivets(s, m, Vector3(side * 1.24, 2.0, 1.34), Vector3(side * 1.24, 2.0, 2.86), 9, Vector3.RIGHT)
	if armour >= 6:
		s.slab(m.iron, [Vector2(-1.42, 2.2), Vector2(-1.2, 2.34), Vector2(-1.72, 2.3), Vector2(-1.78, 2.2)], -0.8, 0.8, 0.02)
	if armour >= 8:
		for side: float in [-1.0, 1.0]:
			for z: float in [1.2, 1.7, 2.2, 2.7]:
				_spike(s, m.steel, Vector3(side * 1.22, 1.62, z), Vector3(side, 0, 0), 0.36, 0.07)
			for t: float in [0.15, 0.45, 0.75]:
				var at := Vector3(0, 0.6, -3.84).lerp(Vector3(side * 1.45, 0.6, -3.14), t)
				_spike(s, m.steel, at, Vector3(side * 0.4, 0.1, -1).normalized(), 0.4, 0.07)
	_turret(parts, m, Vector3(0, 3.08, -0.2), gun >= 5, 1.2)
	_turret(parts, m, Vector3(0, 1.4, 2.25), gun >= 5, 1.2)
