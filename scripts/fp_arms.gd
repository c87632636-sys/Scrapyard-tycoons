class_name FPArms
extends Node3D
## The plumber's own arms as you see them in first person. They hang from the camera, lag behind the mouse so they swing as
## you look around, bob as you walk, reach for whatever you are aiming at and push forward when you use it (right mouse button).

var hand: Node3D                # the right hand: carried things are attached here
var _arm_l: Node3D
var _arm_r: Node3D
var _sway := Vector2.ZERO
var _reach := 0.0
var _use := 0.0
var _bob := 0.0


func setup(look: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	var skin: Color = Color(Plumber.BODIES[clampi(int(look.get("body", 5)), 0, Plumber.BODIES.size() - 1)])
	var outfit: Dictionary = Plumber.OUTFITS[clampi(int(look.get("overall", 0)), 0, Plumber.OUTFITS.size() - 1)]
	var sleeve: Color = Color(outfit.top) if str(outfit.top) != "" else Color(outfit.pants).lightened(0.05)
	_arm_l = _make_arm(-1.0, skin, sleeve, false)
	_arm_r = _make_arm(1.0, skin, sleeve, true)


func _make_arm(side: float, skin: Color, sleeve: Color, right: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(0.3 * side, -0.33, -0.05)
	add_child(pivot)
	var upper := _capsule(0.085, 0.62, sleeve)
	upper.position = Vector3(0, 0, -0.3)
	upper.rotation.x = PI * 0.5
	pivot.add_child(upper)
	var cuff := _capsule(0.092, 0.14, sleeve.darkened(0.2))
	cuff.position = Vector3(0, 0, -0.58)
	cuff.rotation.x = PI * 0.5
	pivot.add_child(cuff)
	var palm := Node3D.new()
	palm.position = Vector3(0, 0, -0.7)
	pivot.add_child(palm)
	var glove := Color(0.9, 0.78, 0.45) if right else Color(0.9, 0.78, 0.45)
	var blob := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.095
	sphere.height = 0.17
	blob.mesh = sphere
	blob.material_override = LP.mat(glove, 0.0, 0.8)
	palm.add_child(blob)
	for i in 3:
		var finger := _capsule(0.026, 0.12, glove.darkened(0.05))
		finger.position = Vector3((i - 1) * 0.045, 0.0, -0.1)
		finger.rotation.x = PI * 0.5
		palm.add_child(finger)
	var thumb := _capsule(0.03, 0.1, glove.darkened(0.05))
	thumb.position = Vector3(-0.09 * side, 0.0, -0.03)
	thumb.rotation = Vector3(PI * 0.5, 0, 0.8 * side)
	palm.add_child(thumb)
	if right:
		hand = Node3D.new()
		hand.position = Vector3(0, 0.05, -0.08)
		palm.add_child(hand)
	return pivot


func _capsule(radius: float, length: float, colour: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length
	node.mesh = mesh
	node.material_override = LP.mat(colour, 0.0, 0.85)
	return node


## `mouse` is how far the mouse moved this frame; `aiming` is true when there is something to use right in front of you.
func animate(delta: float, mouse: Vector2, speed: float, aiming: bool, using: bool, working: bool, time: float) -> void:
	if _arm_r == null:
		return
	_sway = _sway.lerp(_sway + mouse * 0.012, 0.6).limit_length(0.5)
	_sway = _sway.lerp(Vector2.ZERO, minf(delta * 7.0, 1.0))
	_reach = move_toward(_reach, 1.0 if aiming else 0.0, delta * 4.0)
	if using:
		_use = 1.0
	_use = maxf(_use - delta * 3.2, 0.0)
	_bob += delta * speed * 1.6
	var walk := clampf(speed / 5.0, 0.0, 1.0)
	var punch := sin((1.0 - _use) * PI) if _use > 0.0 else 0.0
	# right arm: lags the mouse, lifts towards what you aim at, jabs forward when used, saws away while you work
	var work := sin(time * 11.0) * 0.28 if working else 0.0
	_arm_r.rotation = Vector3(-0.28 + _reach * 0.18 - _sway.y * 1.1 + work + punch * 0.0, -0.1 + _sway.x * 1.4 - _reach * 0.1, 0.0)
	_arm_r.position = Vector3(0.3 - _reach * 0.06, -0.33 + _reach * 0.07 + sin(_bob) * 0.012 * walk - punch * 0.0, -0.05 - punch * 0.32 + cos(_bob * 0.5) * 0.01 * walk)
	# left arm follows more loosely, a beat behind, and swings opposite while walking
	_arm_l.rotation = Vector3(-0.3 - _sway.y * 0.8 + sin(_bob + PI) * 0.04 * walk, 0.12 + _sway.x * 1.0, 0.0)
	_arm_l.position = Vector3(-0.3, -0.33 + sin(_bob + PI) * 0.012 * walk, -0.05)
