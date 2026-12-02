class_name Car
extends RefCounted
## One vehicle out in the wasteland, yours or a gang's: how it drives and where its guns point.

var kind: String
var gang := -1              # -1 is you
var parts: Dictionary
var node: Node3D
var stats: Dictionary       # hp, top, accel, damage, gap, turn, grip
var hp := 100.0
var pos := Vector2.ZERO     # on the (x, z) plane
var yaw := 0.0
var speed := 0.0
var steer := 0.0
var half := Vector2(1.15, 2.05)
var wheel_radius := 0.46
var cooldown := 0.0
var aim := 0.0              # the way the guns point, as a world yaw
var dead := false
var wreck_time := 0.0
var driver: Person

# what a gang driver has in mind
var target: Variant = null
var goal := Vector2.ZERO
var think := 0.0
var wander := 0.0
var stuck := 0.0
var backing := 0.0
var circling := 1.0
var provoked := 0.0
var raider := false


func _init(kind_: String, colour: Color, levels: Dictionary, stats_: Dictionary, parent: Node3D) -> void:
	kind = kind_
	stats = stats_
	hp = stats.hp
	parts = Rides.build(kind, levels, colour)
	node = parts.root
	parent.add_child(node)
	half = {"buggy": Vector2(1.15, 2.05), "rival": Vector2(1.15, 2.05), "hauler": Vector2(1.35, 2.6),
			"rig": Vector2(1.5, 3.7)}[kind]
	wheel_radius = (parts.wheels[0] as Node3D).get_parent().position.y


func ahead() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


static func yaw_towards(way: Vector2) -> float:
	return atan2(-way.x, -way.y)


## The circle used when vehicles meet each other or a bullet.
func radius() -> float:
	return lerpf(half.x, half.y, 0.5)


## gas and turn run from -1 to 1; turning left is positive.
func drive(gas: float, turn: float, brake: bool, delta: float) -> void:
	var top: float = stats.top
	if brake:
		speed = move_toward(speed, 0.0, 24.0 * delta)
	elif gas > 0.05:
		speed = move_toward(speed, top * gas, (stats.accel if speed >= 0.0 else 20.0) * delta)
	elif gas < -0.05:
		speed = move_toward(speed, 7.0 * gas, (stats.accel * 0.8 if speed <= 0.0 else 20.0) * delta)
	else:
		speed = move_toward(speed, 0.0, 4.5 * delta)
	var lock: float = lerpf(stats.turn, stats.turn * 0.4, clampf(absf(speed) / top, 0.0, 1.0))
	steer = move_toward(steer, turn * lock, 2.0 * stats.grip * delta)
	yaw = wrapf(yaw + speed / (half.y * 1.2) * tan(steer) * delta, -PI, PI)
	pos += ahead() * speed * delta


func place(delta: float) -> void:
	node.position = Vector3(pos.x, 0.0, pos.y)
	node.rotation.y = yaw
	for spinner: Node3D in parts.wheels:
		spinner.rotate_x(-speed * delta / wheel_radius)
	for pivot: Node3D in parts.steering:
		pivot.rotation.y = steer
	for turret: Node3D in parts.turrets:
		turret.rotation.y = lerp_angle(turret.rotation.y, aim - yaw, minf(delta * 14.0, 1.0))


## Where each gun's muzzle is in the world.
func muzzles() -> Array[Vector3]:
	var list: Array[Vector3] = []
	for turret: Node3D in parts.turrets:
		list.append(turret.global_transform * Vector3(0.0, 0.31, -1.05))
	return list


func centre() -> Vector3:
	return Vector3(pos.x, 1.15 if half.y < 3.0 else 1.9, pos.y)
