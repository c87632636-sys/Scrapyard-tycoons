class_name VanModel
extends RefCounted
## Low-poly vehicles: the crew van and the other cars on the street. `build` returns the parts the game animates.

const KINDS := {
	"van": {"len": 4.6, "wid": 2.0, "colour": Color(0.95, 0.95, 0.92), "cost": 0, "top": 20.0, "seats": 4, "cargo": 6, "name": "Old Van"},
	"big": {"len": 5.4, "wid": 2.1, "colour": Color(0.95, 0.95, 0.92), "cost": 9000, "top": 24.0, "seats": 4, "cargo": 10, "name": "Big Van"},
	"truck": {"len": 6.2, "wid": 2.2, "colour": Color(0.95, 0.95, 0.92), "cost": 26000, "top": 28.0, "seats": 4, "cargo": 16, "name": "Service Truck"},
}
const KIND_ORDER := ["van", "big", "truck"]


static var _mats := {}


static func _m(key: String, colour: Color, rough: float, metal: float, glow := 0.0, coat := 0.0) -> StandardMaterial3D:
	var id := "%s %s" % [key, colour.to_html()]
	if not _mats.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = rough
		m.metallic = metal
		if coat > 0.0:
			m.clearcoat_enabled = true
			m.clearcoat = coat
			m.clearcoat_roughness = 0.08
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = colour
			m.emission_energy_multiplier = glow
		_mats[id] = m
	return _mats[id]


static func _palette(colour: Color, stripe: Color) -> Dictionary:
	return {
		"paint": _m("paint", colour, 0.32, 0.45, 0.0, 1.0),
		"stripe": _m("stripe", stripe, 0.35, 0.3, 0.0, 0.8),
		"glass": _m("glass", Color(0.05, 0.09, 0.12), 0.04, 0.85),
		"rubber": _m("rubber", Color(0.03, 0.03, 0.03), 0.95, 0.0),
		"plastic": _m("plastic", Color(0.07, 0.07, 0.08), 0.6, 0.0),
		"chrome": _m("chrome", Color(0.8, 0.8, 0.82), 0.12, 1.0),
		"steel": _m("steel", Color(0.55, 0.55, 0.58), 0.35, 0.9),
		"lamp": _m("lamp", Color(1.0, 0.95, 0.8), 0.15, 0.0, 1.4),
		"tail": _m("tail", Color(0.9, 0.05, 0.03), 0.25, 0.0, 1.0),
		"copper": _m("copper", Color(0.75, 0.42, 0.25), 0.3, 0.9),
		"pvc": _m("pvc", Color(0.85, 0.85, 0.88), 0.5, 0.0),
		"amber": _m("amber", Color(1.0, 0.6, 0.1), 0.3, 0.0, 0.6),
	}


## Vehicle bodies face +z, wheels rest on y = 0. `colour` is the paint, `stripe` the company stripe.
## The back of the van stands open: doors swung wide, a pegboard of hand tools and a shelf of parts, like a real plumber's van.
static func _tool_wall(root: Node3D, l2: float, hw: float, roof: float) -> void:
	var back := -l2 - 0.03
	var steel := Color(0.72, 0.74, 0.78)
	var red := Color(0.85, 0.18, 0.14)
	var yellow := Color(0.95, 0.78, 0.15)
	var holder := Node3D.new()
	holder.name = "tool_wall"
	root.add_child(holder)
	LP.box(holder, Vector3(width_of(hw) - 0.1, roof - 0.75, 0.05), Color(0.3, 0.32, 0.36), Vector3(0, (roof + 0.5) * 0.5, back))       # the open load space
	LP.box(holder, Vector3(width_of(hw) - 0.3, 1.0, 0.04), Color(0.55, 0.42, 0.28), Vector3(0, 1.55, back - 0.05))                   # pegboard
	for side: float in [-1.0, 1.0]:
		LP.box(holder, Vector3(0.05, roof - 0.7, hw * 0.95), Color(0.92, 0.92, 0.9), Vector3(side * (hw + 0.14), (roof + 0.45) * 0.5, back - hw * 0.45), Vector3(0, side * 0.12, 0))
	# hanging tools
	LP.box(holder, Vector3(0.06, 0.5, 0.03), red, Vector3(-0.65, 1.55, back - 0.1))                          # pipe wrench handle
	LP.box(holder, Vector3(0.16, 0.12, 0.04), red.darkened(0.1), Vector3(-0.65, 1.84, back - 0.1))
	LP.box(holder, Vector3(0.05, 0.5, 0.03), steel, Vector3(-0.45, 1.55, back - 0.1))                         # adjustable spanner
	LP.box(holder, Vector3(0.13, 0.1, 0.04), steel, Vector3(-0.45, 1.83, back - 0.1))
	LP.box(holder, Vector3(0.04, 0.55, 0.03), Color(0.7, 0.5, 0.3), Vector3(-0.22, 1.5, back - 0.1))          # plunger
	LP.prism(holder, 8, 0.12, 0.05, 0.1, red, Vector3(-0.22, 1.2, back - 0.1), Vector3(PI * 0.5, 0, 0))
	LP.box(holder, Vector3(0.5, 0.04, 0.03), steel, Vector3(0.1, 1.85, back - 0.1))                           # hacksaw
	LP.box(holder, Vector3(0.5, 0.03, 0.03), Color(0.2, 0.2, 0.22), Vector3(0.1, 1.68, back - 0.1))
	LP.box(holder, Vector3(0.04, 0.2, 0.03), red, Vector3(-0.15, 1.76, back - 0.1))
	LP.box(holder, Vector3(0.12, 0.2, 0.05), steel, Vector3(0.45, 1.8, back - 0.1))                           # pipe cutter
	LP.prism(holder, 8, 0.05, 0.05, 0.03, Color(0.3, 0.3, 0.33), Vector3(0.45, 1.8, back - 0.14), Vector3(PI * 0.5, 0, 0))
	LP.prism(holder, 8, 0.1, 0.1, 0.09, Color(0.92, 0.92, 0.9), Vector3(0.62, 1.5, back - 0.1), Vector3(PI * 0.5, 0, 0))   # PTFE tape
	LP.prism(holder, 8, 0.1, 0.1, 0.09, Color(0.92, 0.92, 0.9), Vector3(0.62, 1.32, back - 0.1), Vector3(PI * 0.5, 0, 0))
	LP.prism(holder, 8, 0.05, 0.05, 0.3, yellow, Vector3(0.3, 1.45, back - 0.1))                              # blow torch
	LP.prism(holder, 8, 0.03, 0.03, 0.12, steel, Vector3(0.3, 1.66, back - 0.1))
	LP.box(holder, Vector3(0.7, 0.08, 0.04), yellow, Vector3(-0.4, 1.12, back - 0.1))                         # spirit level
	LP.prism(holder, 10, 0.19, 0.19, 0.08, Color(0.25, 0.27, 0.3), Vector3(0.05, 1.25, back - 0.1), Vector3(PI * 0.5, 0, 0))    # drain snake drum
	# shelf with parts
	LP.box(holder, Vector3(width_of(hw) - 0.3, 0.05, 0.4), Color(0.4, 0.4, 0.44), Vector3(0, 0.95, back - 0.2))
	LP.box(holder, Vector3(0.55, 0.3, 0.3), red, Vector3(-0.5, 1.12, back - 0.22))                           # toolbox
	LP.box(holder, Vector3(0.58, 0.04, 0.32), red.darkened(0.2), Vector3(-0.5, 1.28, back - 0.22))
	LP.box(holder, Vector3(0.28, 0.04, 0.05), Color(0.15, 0.15, 0.17), Vector3(-0.5, 1.33, back - 0.22))
	LP.prism(holder, 10, 0.13, 0.13, 0.22, Color(0.85, 0.85, 0.88), Vector3(0.0, 1.08, back - 0.22))        # paint tin
	LP.prism(holder, 10, 0.1, 0.1, 0.02, yellow, Vector3(0.0, 1.2, back - 0.22))
	LP.prism(holder, 8, 0.05, 0.05, 0.6, Color(0.85, 0.52, 0.28), Vector3(0.3, 1.05, back - 0.22), Vector3(0, 0, PI * 0.5))   # copper pipe
	LP.prism(holder, 8, 0.06, 0.06, 0.6, Color(0.9, 0.9, 0.85), Vector3(0.3, 1.14, back - 0.22), Vector3(0, 0, PI * 0.5))     # PVC
	LP.box(holder, Vector3(0.14, 0.1, 0.1), Color(0.8, 0.7, 0.3), Vector3(0.65, 1.03, back - 0.22))          # brass fittings
	LP.box(holder, Vector3(0.14, 0.1, 0.1), Color(0.8, 0.7, 0.3), Vector3(0.65, 1.03, back - 0.35))
	# a drawer unit below and a bucket
	LP.box(holder, Vector3(width_of(hw) - 0.3, 0.38, 0.4), Color(0.28, 0.3, 0.34), Vector3(0, 0.7, back - 0.2))
	for i in 2:
		LP.box(holder, Vector3(0.5, 0.05, 0.02), steel, Vector3(-0.4 + i * 0.8, 0.72, back - 0.42))
	LP.prism(holder, 10, 0.17, 0.2, 0.3, Color(0.2, 0.45, 0.85), Vector3(0.95, 0.65, back - 0.5))             # bucket


static func width_of(hw: float) -> float:
	return hw * 2.0


static func build(kind: String, colour: Color, stripe := Color(0.1, 0.3, 0.75)) -> Dictionary:
	var root := Node3D.new()
	var wheels: Array[Node3D] = []
	var steer: Array[Node3D] = []
	var seats: Array[Node3D] = []
	var half := Vector2(1.0, 2.3)
	var m := _palette(colour, stripe)
	var s := Sculpt.new()
	match kind:
		"van", "big", "truck":
			var spec: Dictionary = KINDS[kind]
			var length: float = spec.len
			var width: float = spec.wid
			half = Vector2(width * 0.5, length * 0.5)
			var roof := 2.1 if kind == "van" else (2.35 if kind == "big" else 2.55)
			var hw := width * 0.5
			var l2 := length * 0.5
			s.slab(m.paint, [Vector2(-l2, 0.42), Vector2(-l2, roof - 0.12), Vector2(-l2 + 0.14, roof), Vector2(l2 * 0.2, roof),
					Vector2(l2 * 0.34, roof - 0.12), Vector2(l2 * 0.62, 1.28), Vector2(l2 * 0.98, 1.1), Vector2(l2, 0.9), Vector2(l2, 0.42)],
					-hw, hw, 0.09)
			# the company stripe along both flanks
			for side: float in [-1.0, 1.0]:
				s.block(m.stripe, Vector3(0.03, 0.2, length * 0.72), Vector3(side * hw, 1.05, -length * 0.14), Basis.IDENTITY, 0.01)
				s.block(m.glass, Vector3(0.04, 0.55, length * 0.17), Vector3(side * (hw + 0.002), 1.72, l2 * 0.48), Basis.IDENTITY, 0.015)
				s.block(m.plastic, Vector3(0.05, 0.1, length * 0.9), Vector3(side * (hw - 0.01), 0.5, 0), Basis.IDENTITY, 0.02)
				s.block(m.plastic, Vector3(0.05, 0.02, 0.5), Vector3(side * (hw + 0.002), 1.3, l2 * 0.38), Basis.IDENTITY, 0.005)   # door handle
				s.block(m.chrome, Vector3(0.12, 0.2, 0.06), Vector3(side * (hw + 0.1), 1.75, l2 * 0.74), Basis.IDENTITY, 0.02)     # mirror
			# windscreen, following the slope of the cab
			var top := Vector3(0, roof - 0.14, l2 * 0.21)
			var low := Vector3(0, 1.3, l2 * 0.62)
			var dir := (low - top)
			s.block(m.glass, Vector3(width - 0.28, 0.035, dir.length() - 0.06), (top + low) * 0.5 + Vector3(0, 0.02, 0.0),
					Basis.looking_at(dir.normalized(), Vector3.UP), 0.012)
			# bumpers, grille, lights
			s.block(m.plastic, Vector3(width + 0.05, 0.3, 0.28), Vector3(0, 0.52, l2 + 0.02), Basis.IDENTITY, 0.06)
			s.block(m.plastic, Vector3(width + 0.05, 0.3, 0.28), Vector3(0, 0.52, -l2 - 0.02), Basis.IDENTITY, 0.06)
			s.block(m.plastic, Vector3(width * 0.5, 0.26, 0.05), Vector3(0, 0.88, l2 + 0.005), Basis.IDENTITY, 0.015)
			s.block(m.chrome, Vector3(width * 0.5, 0.02, 0.06), Vector3(0, 0.88, l2 + 0.02), Basis.IDENTITY, 0.005)
			s.block(m.chrome, Vector3(0.3, 0.1, 0.06), Vector3(0, 0.88, l2 + 0.03), Basis.IDENTITY, 0.02)
			for side: float in [-1.0, 1.0]:
				s.block(m.lamp, Vector3(0.34, 0.16, 0.07), Vector3(side * hw * 0.72, 0.9, l2 + 0.01), Basis.IDENTITY, 0.03)
				s.block(m.amber, Vector3(0.14, 0.1, 0.07), Vector3(side * hw * 0.93, 0.7, l2 + 0.0), Basis.IDENTITY, 0.02)
				s.block(m.tail, Vector3(0.14, 0.5, 0.06), Vector3(side * (hw - 0.06), 1.0, -l2 - 0.005), Basis.IDENTITY, 0.02)
			s.block(m.plastic, Vector3(0.5, 0.14, 0.03), Vector3(0, 0.95, -l2 - 0.01), Basis.IDENTITY, 0.01)       # number plate
			# rear doors seam
			s.block(m.plastic, Vector3(0.015, roof - 0.7, 0.02), Vector3(0, (roof + 0.45) * 0.5, -l2 - 0.005), Basis.IDENTITY, 0.004)
			# roof rack with the pipes a plumber carries
			for zz: float in [-length * 0.3, 0.0, length * 0.18]:
				s.block(m.steel, Vector3(width * 0.96, 0.04, 0.05), Vector3(0, roof + 0.13, zz), Basis.IDENTITY, 0.01)
			for side: float in [-1.0, 1.0]:
				s.block(m.steel, Vector3(0.05, 0.05, length * 0.5), Vector3(side * hw * 0.96, roof + 0.13, -length * 0.06), Basis.IDENTITY, 0.01)
				for zz: float in [-length * 0.3, length * 0.18]:
					s.block(m.steel, Vector3(0.04, 0.12, 0.04), Vector3(side * hw * 0.96, roof + 0.07, zz), Basis.IDENTITY, 0.008)
			var pipes := [[m.copper, -0.45], [m.pvc, -0.15], [m.copper, 0.15], [m.pvc, 0.45]]
			for pi: Array in pipes:
				s.disc(pi[0], Vector3(pi[1] * hw, roof + 0.25, -length * 0.06), Vector3.FORWARD, 0.055, length * 0.62, 12)
			s.commit(root)
			if kind == "van":
				_tool_wall(root, l2, hw, roof)
			var label_colour := stripe.lightened(0.0)
			for side: float in [-1.0, 1.0]:
				var text := Label3D.new()
				text.text = "PLUNGE BROS"
				text.font_size = 120
				text.pixel_size = 0.0042
				text.modulate = Color(0.08, 0.2, 0.55)
				text.outline_size = 0
				text.position = Vector3(side * (hw + 0.01), 1.62 - 0.35, -length * 0.14)
				text.rotation_degrees = Vector3(0, 90.0 * side, 0)
				root.add_child(text)
			_wheels(root, wheels, steer, hw - 0.12, [l2 * 0.62, -l2 * 0.58], 0.38, m)
			for p: Vector3 in [Vector3(-0.45, 0.95, length * 0.3), Vector3(0.45, 0.95, length * 0.3),
					Vector3(-0.5, 0.85, -length * 0.12), Vector3(0.5, 0.85, -length * 0.12)]:
				var seat := Node3D.new()
				seat.position = p
				root.add_child(seat)
				seats.append(seat)
		"bus":
			half = Vector2(1.3, 5.0)
			s.block(m.paint, Vector3(2.55, 2.6, 10.0), Vector3(0, 1.75, 0), Basis.IDENTITY, 0.18)
			s.block(m.glass, Vector3(2.58, 0.8, 9.2), Vector3(0, 2.2, 0), Basis.IDENTITY, 0.05)
			s.block(m.stripe, Vector3(2.57, 0.3, 10.01), Vector3(0, 1.15, 0), Basis.IDENTITY, 0.02)
			s.block(m.glass, Vector3(2.2, 0.9, 0.05), Vector3(0, 2.2, 5.0), Basis.IDENTITY, 0.02)
			s.commit(root)
			_wheels(root, wheels, steer, 1.05, [3.3, -3.0], 0.5, m)
		_:
			var cab := kind == "cab"
			half = Vector2(0.95, 2.1)
			var body := Color(0.98, 0.78, 0.1) if cab else colour
			var paint := _m("paint", body, 0.3, 0.5, 0.0, 1.0)
			s.slab(paint, [Vector2(-2.15, 0.45), Vector2(-2.15, 1.0), Vector2(-1.5, 1.05), Vector2(-0.85, 1.42), Vector2(0.45, 1.42),
					Vector2(1.05, 1.05), Vector2(2.1, 0.92), Vector2(2.15, 0.7), Vector2(2.1, 0.45)], -0.92, 0.92, 0.1)
			for side: float in [-1.0, 1.0]:
				s.block(m.glass, Vector3(0.04, 0.34, 1.65), Vector3(side * 0.93, 1.2, -0.2), Basis.IDENTITY, 0.015)
				s.block(m.lamp, Vector3(0.3, 0.12, 0.06), Vector3(side * 0.62, 0.84, 2.13), Basis.IDENTITY, 0.02)
				s.block(m.tail, Vector3(0.3, 0.12, 0.06), Vector3(side * 0.66, 0.9, -2.16), Basis.IDENTITY, 0.02)
			var dir2 := Vector3(0, -0.4, 0.62)
			s.block(m.glass, Vector3(1.6, 0.035, dir2.length()), Vector3(0, 1.22, 0.75), Basis.looking_at(dir2.normalized(), Vector3.UP), 0.01)
			s.block(m.glass, Vector3(1.55, 0.035, 0.7), Vector3(0, 1.22, -1.2), Basis.looking_at(Vector3(0, 0.3, -0.6).normalized(), Vector3.UP), 0.01)
			s.block(m.plastic, Vector3(1.9, 0.22, 0.2), Vector3(0, 0.5, 2.12), Basis.IDENTITY, 0.05)
			s.block(m.plastic, Vector3(1.9, 0.22, 0.2), Vector3(0, 0.5, -2.16), Basis.IDENTITY, 0.05)
			if cab:
				s.block(m.lamp, Vector3(0.5, 0.16, 0.26), Vector3(0, 1.52, -0.2), Basis.IDENTITY, 0.03)
			s.commit(root)
			_wheels(root, wheels, steer, 0.78, [1.3, -1.3], 0.34, m)
	return {"root": root, "wheels": wheels, "steer": steer, "seats": seats, "half": half}


static func _wheels(root: Node3D, wheels: Array[Node3D], steer: Array[Node3D], x: float, zs: Array, radius: float, m: Dictionary) -> void:
	var width := 0.24
	for z: float in zs:
		for side: float in [-1.0, 1.0]:
			var hub := Node3D.new()
			hub.position = Vector3(side * x, radius, z)
			root.add_child(hub)
			var spin := Node3D.new()
			hub.add_child(spin)
			var s := Sculpt.new()
			var r := radius
			var w := width
			s.lathe(m.rubber, [Vector2(-w * 0.4, r * 0.62), Vector2(-w * 0.5, r * 0.72), Vector2(-w * 0.5, r * 0.9), Vector2(-w * 0.36, r * 1.0),
					Vector2(w * 0.36, r * 1.0), Vector2(w * 0.5, r * 0.9), Vector2(w * 0.5, r * 0.72), Vector2(w * 0.4, r * 0.62)], Vector3.ZERO, Vector3.RIGHT, 28)
			var rim := [Vector2(side * w * 0.3, r * 0.64), Vector2(side * w * 0.46, r * 0.64), Vector2(side * w * 0.3, r * 0.5), Vector2(side * w * 0.2, 0.0)]
			if side < 0.0:
				rim.reverse()
			s.lathe(m.steel, rim, Vector3.ZERO, Vector3.RIGHT, 24)
			for k in 5:
				var angle := TAU * k / 5.0
				var radial := Vector3(0, cos(angle), sin(angle))
				s.disc(m.chrome, Vector3(side * w * 0.47, 0, 0) + radial * r * 0.2, Vector3.RIGHT, r * 0.045, 0.02, 8)
			s.disc(m.chrome, Vector3(side * w * 0.48, 0, 0), Vector3.RIGHT, r * 0.1, 0.02, 12)
			s.commit(spin)
			wheels.append(spin)
			if z == zs[0]:
				steer.append(hub)
