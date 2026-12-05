class_name VanModel
extends RefCounted
## Low-poly vehicles: the crew van and the other cars on the street. `build` returns the parts the game animates.

const KINDS := {
	"van": {"len": 4.6, "wid": 2.0, "colour": Color(0.95, 0.95, 0.92), "cost": 0, "top": 20.0, "seats": 4, "cargo": 6, "name": "Old Van"},
	"big": {"len": 5.4, "wid": 2.1, "colour": Color(0.95, 0.95, 0.92), "cost": 9000, "top": 24.0, "seats": 4, "cargo": 10, "name": "Big Van"},
	"truck": {"len": 6.2, "wid": 2.2, "colour": Color(0.95, 0.95, 0.92), "cost": 26000, "top": 28.0, "seats": 4, "cargo": 16, "name": "Service Truck"},
}
const KIND_ORDER := ["van", "big", "truck"]


## `colour` is the body paint; `stripe` the company stripe; kind may be "van", "big", "truck", "car", "cab", "bus".
static func build(kind: String, colour: Color, stripe := Color(0.2, 0.45, 0.9)) -> Dictionary:
	var root := Node3D.new()
	var wheels: Array[Node3D] = []
	var steer: Array[Node3D] = []
	var seats: Array[Node3D] = []
	var half := Vector2(1.0, 2.3)
	var glass := Color(0.5, 0.75, 0.9, 1.0)
	var dark := Color(0.1, 0.1, 0.12)
	match kind:
		"van", "big", "truck":
			var spec: Dictionary = KINDS[kind]
			var length: float = spec.len
			var width: float = spec.wid
			half = Vector2(width * 0.5, length * 0.5)
			var tall := 1.55 if kind == "van" else (1.75 if kind == "big" else 1.85)
			# cargo box, cab, bumpers, stripe
			LP.box(root, Vector3(width, tall, length * 0.64), colour, Vector3(0, 0.55 + tall * 0.5, -length * 0.18))
			LP.box(root, Vector3(width * 1.01, 0.22, length * 0.64), stripe, Vector3(0, 0.95, -length * 0.18))
			LP.box(root, Vector3(width, 1.0, length * 0.32), colour, Vector3(0, 0.55 + 0.5, length * 0.33))
			LP.box(root, Vector3(width * 0.94, 0.6, 0.08), glass, Vector3(0, 1.75, length * 0.5 - 0.05), Vector3(-0.35, 0, 0))
			LP.box(root, Vector3(0.06, 0.5, length * 0.24), glass, Vector3(width * 0.5 + 0.01, 1.7, length * 0.34))
			LP.box(root, Vector3(0.06, 0.5, length * 0.24), glass, Vector3(-width * 0.5 - 0.01, 1.7, length * 0.34))
			LP.box(root, Vector3(width * 1.04, 0.28, 0.35), dark, Vector3(0, 0.62, length * 0.5 + 0.02))
			LP.box(root, Vector3(width * 1.04, 0.28, 0.35), dark, Vector3(0, 0.62, -length * 0.5 - 0.02))
			LP.box(root, Vector3(0.3, 0.2, 0.06), Color(1.0, 0.95, 0.7), Vector3(-width * 0.34, 0.8, length * 0.5 + 0.03), Vector3.ZERO, 1.0)
			LP.box(root, Vector3(0.3, 0.2, 0.06), Color(1.0, 0.95, 0.7), Vector3(width * 0.34, 0.8, length * 0.5 + 0.03), Vector3.ZERO, 1.0)
			LP.box(root, Vector3(0.3, 0.2, 0.06), Color(0.9, 0.1, 0.1), Vector3(-width * 0.38, 0.85, -length * 0.5 - 0.03), Vector3.ZERO, 0.8)
			LP.box(root, Vector3(0.3, 0.2, 0.06), Color(0.9, 0.1, 0.1), Vector3(width * 0.38, 0.85, -length * 0.5 - 0.03), Vector3.ZERO, 0.8)
			# a pipe rack and a giant toilet-roll-looking pipe on the roof, because we are plumbers
			LP.box(root, Vector3(width * 0.8, 0.06, 0.06), dark, Vector3(0, 0.55 + tall + 0.35, -length * 0.3))
			LP.box(root, Vector3(width * 0.8, 0.06, 0.06), dark, Vector3(0, 0.55 + tall + 0.35, -length * 0.05))
			for i in 3:
				LP.prism(root, 8, 0.1, 0.1, length * 0.55, Color(0.8, 0.5, 0.25) if i != 1 else Color(0.85, 0.85, 0.88),
						Vector3(-0.3 + i * 0.3, 0.55 + tall + 0.46, -length * 0.18), Vector3(PI / 2, 0, 0))
			# a van with a name on the side: a blue box standing for letters
			LP.box(root, Vector3(0.04, 0.4, length * 0.34), Color(0.12, 0.2, 0.5), Vector3(width * 0.5 + 0.01, 1.8, -length * 0.2))
			LP.box(root, Vector3(0.04, 0.4, length * 0.34), Color(0.12, 0.2, 0.5), Vector3(-width * 0.5 - 0.01, 1.8, -length * 0.2))
			_wheels(root, wheels, steer, width * 0.5 - 0.1, [length * 0.32, -length * 0.3], 0.45)
			# four seats: two in the cab, two in the back with the tools
			for p: Vector3 in [Vector3(-0.45, 0.95, length * 0.3), Vector3(0.45, 0.95, length * 0.3),
					Vector3(-0.5, 0.85, -length * 0.12), Vector3(0.5, 0.85, -length * 0.12)]:
				var seat := Node3D.new()
				seat.position = p
				root.add_child(seat)
				seats.append(seat)
		"bus":
			half = Vector2(1.3, 5.0)
			LP.box(root, Vector3(2.6, 2.4, 10.0), colour, Vector3(0, 1.8, 0))
			LP.box(root, Vector3(2.62, 0.8, 9.4), glass, Vector3(0, 2.3, 0))
			LP.box(root, Vector3(2.62, 0.35, 10.0), stripe, Vector3(0, 1.1, 0))
			_wheels(root, wheels, steer, 1.15, [3.3, -3.0], 0.55)
		"cab":
			half = Vector2(0.95, 2.1)
			LP.box(root, Vector3(1.9, 0.8, 4.2), Color(0.98, 0.8, 0.12), Vector3(0, 0.85, 0))
			LP.box(root, Vector3(1.7, 0.7, 2.2), Color(0.98, 0.8, 0.12), Vector3(0, 1.55, -0.2))
			LP.box(root, Vector3(1.72, 0.45, 2.0), glass, Vector3(0, 1.58, -0.2))
			LP.box(root, Vector3(0.5, 0.2, 0.3), Color(1, 1, 1), Vector3(0, 2.0, -0.2), Vector3.ZERO, 0.6)
			_wheels(root, wheels, steer, 0.85, [1.3, -1.3], 0.4)
		_:
			half = Vector2(0.95, 2.1)
			LP.box(root, Vector3(1.9, 0.75, 4.2), colour, Vector3(0, 0.85, 0))
			LP.box(root, Vector3(1.65, 0.65, 2.0), colour.lightened(0.05), Vector3(0, 1.55, -0.2))
			LP.box(root, Vector3(1.67, 0.45, 1.8), glass, Vector3(0, 1.58, -0.2))
			LP.box(root, Vector3(0.3, 0.18, 0.06), Color(1.0, 0.95, 0.7), Vector3(-0.65, 0.9, 2.12), Vector3.ZERO, 0.9)
			LP.box(root, Vector3(0.3, 0.18, 0.06), Color(1.0, 0.95, 0.7), Vector3(0.65, 0.9, 2.12), Vector3.ZERO, 0.9)
			_wheels(root, wheels, steer, 0.85, [1.3, -1.3], 0.4)
	return {"root": root, "wheels": wheels, "steer": steer, "seats": seats, "half": half}


static func _wheels(root: Node3D, wheels: Array[Node3D], steer: Array[Node3D], x: float, zs: Array, radius: float) -> void:
	for z: float in zs:
		for side: float in [-1.0, 1.0]:
			var hub := Node3D.new()
			hub.position = Vector3(side * x, radius, z)
			root.add_child(hub)
			var spin := Node3D.new()
			hub.add_child(spin)
			LP.prism(spin, 8, radius, radius, 0.3, Color(0.1, 0.1, 0.11), Vector3.ZERO, Vector3(0, 0, PI / 2))
			LP.prism(spin, 6, radius * 0.5, radius * 0.5, 0.32, Color(0.75, 0.75, 0.78), Vector3.ZERO, Vector3(0, 0, PI / 2))
			wheels.append(spin)
			if z == zs[0]:
				steer.append(hub)
