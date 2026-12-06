class_name Plumber
extends Node3D
## A bean-shaped, floppy plumber in the style of party brawlers: a squashy body, a big head, noodle arms and
## a goofy face, all built from smooth primitives and animated with springs so it wobbles when it runs,
## turns and stops. The look is a handful of small numbers (cheap to save, send and validate):
##   body colour, face, outfit, hat, accessory.

const BODIES := ["#e8453c", "#f28c28", "#f2c230", "#7cc242", "#2fb59a", "#3a8fe0", "#7a5ce0", "#d95fb3", "#f0e6d6", "#8a6a4a", "#5b6470", "#ff8fa3"]
const OUTFITS := [
	{"name": "Blue overalls", "pants": "#2b4f9c", "top": ""},
	{"name": "Green overalls", "pants": "#2f7d4a", "top": ""},
	{"name": "Red overalls", "pants": "#b83232", "top": ""},
	{"name": "Black overalls", "pants": "#2a2a30", "top": ""},
	{"name": "Work shirt", "pants": "#4a4a52", "top": "#d9d3c0"},
	{"name": "Hi-vis", "pants": "#3b3b44", "top": "#f2a81c"},
]
const HATS := ["None", "Cap", "Hard hat", "Beanie", "Top hat", "Bandana", "Plunger"]
const ACCESSORIES := ["None", "Moustache", "Beard", "Glasses", "Shades"]
const FACES := ["Happy", "Grin", "Whoa", "Meh", "Tongue", "Grumpy", "Derp", "Wink"]

# row key, menu name, how many choices
const ROWS := [["body", "Colour", 12], ["hat", "Hat", 7]]

var look := {"body": 5, "face": 0, "overall": 0, "hat": 0, "acc": 0, "kind": 3}
var carrying := false

var _mode := ""
var _visual: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _phase := 0.0
var _last_yaw := 0.0
var _turn := 0.0          # smoothed turning speed, drives the sway
var _lean := Vector2.ZERO      # springy lean (x = forward, y = sideways)
var _lean_v := Vector2.ZERO
var _head_lag := Vector2.ZERO
var _head_v := Vector2.ZERO
var _t := 0.0


static func choice_name(key: String, index: int) -> String:
	match key:
		"kind":
			return ["Person", "Bear", "Robot", "Wolf"][index]
		"face":
			return FACES[index]
		"overall":
			return OUTFITS[index].name
		"hat":
			return HATS[index]
		"acc":
			return ACCESSORIES[index]
	return "%d / %d" % [index + 1, BODIES.size()]


static func crew(index: int) -> Dictionary:
	# everyone is the robot
	return [{"body": 5, "face": 0, "overall": 0, "hat": 2, "acc": 0, "kind": 3},
			{"body": 0, "face": 0, "overall": 1, "hat": 1, "acc": 0, "kind": 3},
			{"body": 3, "face": 0, "overall": 2, "hat": 3, "acc": 0, "kind": 3},
			{"body": 2, "face": 0, "overall": 3, "hat": 6, "acc": 0, "kind": 3}][index % 4].duplicate()


static func clean(raw: Variant) -> Dictionary:
	var out := crew(0)
	if raw is Dictionary:
		var src: Dictionary = raw.duplicate()
		if src.has("cap") and not src.has("hat"):        # saves from the older look
			src["hat"] = int(src["cap"])
		for row: Array in ROWS:
			var key: String = row[0]
			if src.has(key) and typeof(src[key]) in [TYPE_INT, TYPE_FLOAT]:
				out[key] = clampi(int(src[key]), 0, int(row[2]) - 1)
	return out


# ------------------------------------------------------------------ building

func build(new_look: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	look = clean(new_look)
	var skin := Color.html(BODIES[int(look.body)])
	var outfit: Dictionary = OUTFITS[int(look.overall)]
	_visual = Node3D.new()
	add_child(_visual)
	_hips = Node3D.new()                       # the pivot everything bends around
	_hips.position = Vector3(0, 0.7, 0)
	_visual.add_child(_hips)
	# torso: a fat bean
	_torso = Node3D.new()
	_hips.add_child(_torso)
	var torso_colour := Color.html(outfit.top) if outfit.top != "" else skin
	# a pear: narrow shoulders, a big round bottom
	_capsule(_torso, 0.3, 0.95, torso_colour, Vector3(0, 0.66, 0))
	var seat := _sphere(_torso, 0.56, torso_colour, Vector3(0, 0.1, 0))
	seat.scale = Vector3(1.0, 0.85, 0.92)
	# the trousers or dungarees over the lower half
	var pants := Color.html(outfit.pants)
	var pants_seat := _sphere(_torso, 0.575, pants, Vector3(0, 0.05, 0))
	pants_seat.scale = Vector3(1.0, 0.8, 0.92)
	if outfit.top == "":
		# bib with a pocket and two straps
		_box(_torso, Vector3(0.5, 0.45, 0.12), pants, Vector3(0, 0.62, 0.3))
		_box(_torso, Vector3(0.22, 0.14, 0.05), pants.lightened(0.15), Vector3(0, 0.66, 0.37))
		for side: float in [-1.0, 1.0]:
			_box(_torso, Vector3(0.09, 0.5, 0.09), pants, Vector3(side * 0.19, 0.95, 0.12), Vector3(-0.35, 0, side * 0.15))
			_sphere(_torso, 0.05, Color(0.9, 0.78, 0.3), Vector3(side * 0.2, 0.84, 0.35))     # brass buttons
	else:
		_box(_torso, Vector3(0.5, 0.06, 0.1), Color(0.15, 0.15, 0.18), Vector3(0, 0.1, 0.34))  # belt
	# tool belt with pouches and a wrench
	var leather := Color(0.4, 0.27, 0.16)
	_cylinder(_torso, 0.5, 0.5, 0.09, leather, Vector3(0, 0.3, 0))
	_box(_torso, Vector3(0.14, 0.04, 0.06), Color(0.85, 0.75, 0.3), Vector3(0, 0.3, 0.5))
	for side: float in [-1.0, 1.0]:
		_box(_torso, Vector3(0.2, 0.2, 0.12), leather.lightened(0.1), Vector3(side * 0.46, 0.2, 0.3), Vector3(0, side * 0.9, 0))
	_box(_torso, Vector3(0.06, 0.36, 0.05), Color(0.75, 0.77, 0.8), Vector3(0.3, 0.12, 0.5), Vector3(0, 0, 0.1))     # wrench handle
	_box(_torso, Vector3(0.13, 0.08, 0.05), Color(0.75, 0.77, 0.8), Vector3(0.31, 0.32, 0.5), Vector3(0, 0, 0.1))
	# head: a big round one
	_head = Node3D.new()
	_head.position = Vector3(0, 1.2, 0)
	_head.scale = Vector3.ONE * 0.82
	_torso.add_child(_head)
	var head := _sphere(_head, 0.46, skin, Vector3(0, 0.3, 0))
	head.scale = Vector3(1.08, 1.0, 1.0)
	for side: float in [-1.0, 1.0]:
		if int(look.kind) == 0:
			_sphere(_head, 0.1, skin.darkened(0.08), Vector3(side * 0.48, 0.3, 0))      # ears
		_box(_head, Vector3(0.17, 0.035, 0.04), Color(0.2, 0.14, 0.1), Vector3(side * 0.18, 0.55, 0.4), Vector3(0, 0, side * -0.18))      # brows
	if int(look.kind) == 1:
		# an original bear: round ears with pink insides, a lighter muzzle and a big nose
		for side: float in [-1.0, 1.0]:
			_sphere(_head, 0.19, skin, Vector3(side * 0.34, 0.72, -0.02))
			_sphere(_head, 0.11, skin.lightened(0.45), Vector3(side * 0.34, 0.72, 0.1))
		var muzzle := _sphere(_head, 0.22, skin.lightened(0.35), Vector3(0, 0.16, 0.36))
		muzzle.scale = Vector3(1.2, 0.9, 0.8)
		_sphere(_head, 0.07, Color(0.15, 0.1, 0.1), Vector3(0, 0.24, 0.5))
	_face(_head, int(look.face))
	_accessory(_head, int(look.acc), skin)
	_hat(_head, int(look.hat), pants)
	# arms: noodles that hang from the shoulders
	_arm_l = _soft_arm(_torso, Vector3(-0.36, 1.08, 0), skin if outfit.top == "" else torso_colour, skin, -1.0)
	_arm_r = _soft_arm(_torso, Vector3(0.36, 1.08, 0), skin if outfit.top == "" else torso_colour, skin, 1.0)
	# legs
	_leg_l = _limb(_hips, Vector3(-0.2, 0.0, 0), pants, 0.19, 0.62, false)
	_leg_r = _limb(_hips, Vector3(0.2, 0.0, 0), pants, 0.19, 0.62, false)
	_build_wolf(skin)
	_mode = ""
	_phase = 0.0
	_last_yaw = rotation.y
	_lean = Vector2.ZERO
	_lean_v = Vector2.ZERO


## The screen-faced robot from assets/robot: its own head and body, with long floppy arms and big gloves in place of its stubby ones.
func _build_robot(skin: Color) -> void:
	for child in _visual.get_children():
		child.free()
	_hips = Node3D.new()
	_hips.position = Vector3(0, 0.7, 0)
	_visual.add_child(_hips)
	_torso = Node3D.new()
	_hips.add_child(_torso)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.0, 0)
	_torso.add_child(_head)
	var holder := Node3D.new()
	var k := 0.6
	holder.scale = Vector3.ONE * k
	holder.position = Vector3(0, -0.1 - 0.012 * k, 0)
	_torso.add_child(holder)
	var rb: Node3D = (load("res://assets/robot/robot.fbx") as PackedScene).instantiate()
	holder.add_child(rb)
	for gone: String in ["AnimationPlayer"]:
		var node := rb.get_node_or_null(gone)
		if node:
			node.free()
	var shell := Color(skin.r * 0.55 + 0.3, skin.g * 0.55 + 0.3, skin.b * 0.55 + 0.3)
	for part: String in ["Cube", "Cube_004", "Cube/Cube_007"]:
		var mi := rb.get_node_or_null(part) as MeshInstance3D
		if mi and mi.mesh:
			var m := mi.get_active_material(0)
			var painted := (m.duplicate() if m else StandardMaterial3D.new()) as StandardMaterial3D
			painted.albedo_color = shell
			painted.roughness = 0.45
			painted.metallic = 0.25
			mi.set_surface_override_material(0, painted)
	var head_node := rb.get_node_or_null("Cube")
	if head_node:
		head_node.reparent(_head, true)
		(head_node as Node3D).scale *= 0.8
		(head_node as Node3D).position.y -= 0.12
		var hn := head_node as MeshInstance3D
		var top_y := (hn.transform * hn.mesh.get_aabb()).end.y
		var hat_holder := Node3D.new()
		hat_holder.position = Vector3(0, top_y - 0.58, 0)
		_head.add_child(hat_holder)
		_hat(hat_holder, int(look.hat), Color(0.85, 0.2, 0.2).lerp(Color.html(BODIES[int(look.body)]), 0.5))
	var steel := Color(0.62, 0.66, 0.72)
	# the robot keeps its own stubby arms, hung from pivots so they still swing
	var stubs: Array[Node3D] = []
	for pair: Array in [["Cube_005", -1.0], ["Cube_006", 1.0]]:
		var pivot := Node3D.new()
		pivot.position = Vector3(float(pair[1]) * 0.32, 0.45, 0)
		_torso.add_child(pivot)
		var stub := rb.get_node_or_null(str(pair[0])) as Node3D
		if stub:
			stub.reparent(pivot, true)
			var mi := stub as MeshInstance3D
			if mi and mi.mesh:
				var m := mi.get_active_material(0)
				var painted := (m.duplicate() if m else StandardMaterial3D.new()) as StandardMaterial3D
				painted.albedo_color = shell
				painted.roughness = 0.45
				painted.metallic = 0.25
				mi.set_surface_override_material(0, painted)
		stubs.append(pivot)
	_arm_l = stubs[0]
	_arm_r = stubs[1]
	_cylinder(_torso, 0.36, 0.36, 0.08, Color(0.4, 0.27, 0.16), Vector3(0, 0.05, 0))
	_box(_torso, Vector3(0.18, 0.2, 0.1), Color(0.5, 0.35, 0.2), Vector3(0.3, -0.02, 0.2), Vector3(0, 0.6, 0))
	_leg_l = _limb(_hips, Vector3(-0.17, 0.0, 0), steel.darkened(0.25), 0.13, 0.6, false)
	_leg_r = _limb(_hips, Vector3(0.17, 0.0, 0), steel.darkened(0.25), 0.13, 0.6, false)


## The wolf from assets/wolf: one solid mesh (no skeleton), so the whole body leans, bobs and squashes as one springy piece.
func _build_wolf(skin: Color) -> void:
	for child in _visual.get_children():
		child.free()
	_hips = Node3D.new()
	_hips.position = Vector3(0, 0.7, 0)
	_visual.add_child(_hips)
	_torso = Node3D.new()
	_hips.add_child(_torso)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.0, 0)
	_torso.add_child(_head)
	_arm_l = Node3D.new()
	_arm_r = Node3D.new()
	_leg_l = Node3D.new()
	_leg_r = Node3D.new()
	_torso.add_child(_arm_l)
	_torso.add_child(_arm_r)
	_hips.add_child(_leg_l)
	_hips.add_child(_leg_r)
	var holder := Node3D.new()
	var k := 2.0
	holder.scale = Vector3.ONE * k
	holder.position = Vector3(0, -0.7, 0)
	holder.rotation.y = -PI / 2.0              # the model faces +X; the game faces +Z
	_hips.add_child(holder)
	var wolf: Node3D = (load("res://assets/wolf/wolf.fbx") as PackedScene).instantiate()
	holder.add_child(wolf)
	for extra in wolf.find_children("*", "Light3D", true, false) + wolf.find_children("*", "Camera3D", true, false):
		extra.free()
	var fur := skin.lerp(Color.WHITE, 0.3)
	for mi in wolf.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var m := StandardMaterial3D.new()
		m.albedo_color = fur
		m.roughness = 0.85
		inst.set_surface_override_material(0, m)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var hat_holder := Node3D.new()
	hat_holder.position = Vector3(0, -0.13, 0.05)
	hat_holder.scale = Vector3.ONE * 0.6
	_head.add_child(hat_holder)
	_hat(hat_holder, int(look.hat), Color(0.85, 0.2, 0.2).lerp(skin, 0.5))


## A soft floppy arm: thick at the shoulder, tapering to the wrist, with a slight bend at the elbow and a hand with a thumb and fingers.
func _soft_arm(parent: Node3D, pos: Vector3, upper: Color, skin: Color, side: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	_sphere(pivot, 0.16, upper, Vector3(0, 0, 0))                                            # the shoulder blends into the body
	_capsule(pivot, 0.14, 0.62, upper, Vector3(0, -0.28, 0))                                # upper arm
	var elbow := Node3D.new()
	elbow.position = Vector3(0, -0.52, 0)
	elbow.rotation = Vector3(-0.18, 0, side * 0.06)
	pivot.add_child(elbow)
	_sphere(elbow, 0.125, upper, Vector3.ZERO)
	_capsule(elbow, 0.1, 0.56, skin, Vector3(0, -0.26, 0))                                  # forearm, narrower
	var hand := Node3D.new()
	hand.position = Vector3(0, -0.56, 0)
	elbow.add_child(hand)
	var palm := _sphere(hand, 0.12, skin, Vector3(0, -0.07, 0))
	palm.scale = Vector3(1.0, 1.1, 0.75)
	for i in 4:
		var finger := _capsule(hand, 0.032, 0.17, skin, Vector3((i - 1.5) * 0.058, -0.2 - (0.01 if i in [1, 2] else 0.0), 0.0), Vector3(-0.2, 0, 0))
		finger.scale = Vector3.ONE
	_capsule(hand, 0.034, 0.15, skin, Vector3(-side * 0.13, -0.1, 0.03), Vector3(0, 0, side * 0.9))     # thumb
	return pivot


## A limb hangs from `pos` and ends in a hand or a boot.
func _limb(parent: Node3D, pos: Vector3, colour: Color, radius: float, length: float, arm: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	_capsule(pivot, radius, length, colour, Vector3(0, -length * 0.5 + 0.05, 0))
	if arm:
		_sphere(pivot, radius * 1.3, Color(0.9, 0.78, 0.45), Vector3(0, -length + 0.02, 0))      # work glove
		_cylinder(pivot, radius * 1.1, radius * 1.1, 0.07, Color(0.9, 0.78, 0.45).darkened(0.15), Vector3(0, -length + 0.14, 0))
	else:
		_box(pivot, Vector3(0.4, 0.24, 0.62), Color(0.32, 0.22, 0.15), Vector3(0, -length + 0.02, 0.14))    # boot
		_box(pivot, Vector3(0.4, 0.06, 0.64), Color(0.12, 0.12, 0.13), Vector3(0, -length - 0.1, 0.14))
	return pivot


func _face(head: Node3D, kind: int) -> void:
	var white := Color(0.97, 0.97, 0.95)
	var dark := Color(0.08, 0.07, 0.09)
	var eye_y := 0.38
	var eye_r := 0.105
	var pupil_off := Vector3(0, 0, 0.07)
	for side: float in [-1.0, 1.0]:
		var pos := Vector3(side * 0.18, eye_y, 0.37)
		_sphere(head, eye_r, white, pos)
		var look_at := pupil_off
		if kind == 6:                                     # derp: eyes pointing different ways
			look_at += Vector3(side * 0.04, 0.03 * side, 0)
		_sphere(head, 0.05 if kind != 2 else 0.035, dark, pos + look_at)
		if kind == 5:                                     # grumpy eyebrows
			_box(head, Vector3(0.2, 0.05, 0.05), dark, Vector3(side * 0.18, eye_y + 0.15, 0.42), Vector3(0, 0, -side * 0.45))
		if kind == 7 and side > 0:                        # wink: a lid over one eye
			_box(head, Vector3(0.24, 0.12, 0.06), Color.html(BODIES[int(look.body)]), Vector3(side * 0.18, eye_y + 0.02, 0.45))
			_box(head, Vector3(0.2, 0.03, 0.04), dark, Vector3(side * 0.18, eye_y - 0.02, 0.48))
	var mouth_y := 0.1
	match kind:
		0, 7:   # a smile: small beads along a curve
			for i in 7:
				var x := (i - 3) * 0.07
				_sphere(head, 0.03, dark, Vector3(x, mouth_y + 0.002 + (x * x) * 3.2, 0.44))
		1:      # a big open grin
			var m := _sphere(head, 0.15, dark, Vector3(0, mouth_y + 0.03, 0.41))
			m.scale = Vector3(1.2, 0.8, 0.5)
			_box(head, Vector3(0.22, 0.04, 0.03), white, Vector3(0, mouth_y + 0.09, 0.455))
		2:      # whoa
			var o := _sphere(head, 0.09, dark, Vector3(0, mouth_y, 0.43))
			o.scale = Vector3(0.9, 1.2, 0.5)
		3:      # meh
			_box(head, Vector3(0.22, 0.04, 0.04), dark, Vector3(0, mouth_y, 0.45))
		4:      # tongue out
			for i in 7:
				var x := (i - 3) * 0.07
				_sphere(head, 0.03, dark, Vector3(x, mouth_y + 0.01 + (x * x) * 2.6, 0.44))
			_sphere(head, 0.07, Color(0.95, 0.4, 0.5), Vector3(0.06, mouth_y - 0.06, 0.43)).scale = Vector3(0.9, 1.3, 0.5)
		5:      # frown
			for i in 7:
				var x := (i - 3) * 0.06
				_sphere(head, 0.028, dark, Vector3(x, mouth_y - 0.01 - (x * x) * 2.4, 0.44))
		6:      # derp: wobbly line mouth with a drool drop
			_box(head, Vector3(0.18, 0.04, 0.04), dark, Vector3(0.03, mouth_y, 0.45), Vector3(0, 0, 0.2))
			_sphere(head, 0.035, Color(0.6, 0.85, 1.0), Vector3(0.1, mouth_y - 0.08, 0.44))
	# a little nose
	var nose := _sphere(head, 0.06, Color.html(BODIES[int(look.body)]).darkened(0.12), Vector3(0, 0.26, 0.45))
	nose.scale = Vector3(1, 0.85, 0.8)


func _accessory(head: Node3D, kind: int, skin: Color) -> void:
	var dark := Color(0.12, 0.09, 0.07)
	match kind:
		1:      # big moustache
			for side: float in [-1.0, 1.0]:
				var m := _capsule(head, 0.05, 0.3, dark, Vector3(side * 0.11, 0.185, 0.46), Vector3(0, 0, PI * 0.5 + side * 0.25))
				m.scale = Vector3(1, 1, 0.9)
		2:      # a beard that wraps the chin
			var b := _sphere(head, 0.34, dark, Vector3(0, -0.02, 0.2))
			b.scale = Vector3(1.0, 0.8, 0.95)
			var m := _capsule(head, 0.05, 0.28, dark, Vector3(0, 0.19, 0.47), Vector3(0, 0, PI * 0.5))
			m.scale = Vector3(1, 1, 0.9)
		3:      # round glasses
			for side: float in [-1.0, 1.0]:
				_ring(head, 0.14, 0.018, Color(0.15, 0.15, 0.18), Vector3(side * 0.18, 0.38, 0.45))
			_box(head, Vector3(0.1, 0.02, 0.02), Color(0.15, 0.15, 0.18), Vector3(0, 0.4, 0.47))
		4:      # dark shades
			for side: float in [-1.0, 1.0]:
				_box(head, Vector3(0.25, 0.17, 0.05), Color(0.05, 0.05, 0.07), Vector3(side * 0.18, 0.38, 0.45))
			_box(head, Vector3(0.12, 0.03, 0.03), Color(0.05, 0.05, 0.07), Vector3(0, 0.42, 0.46))


func _hat(head: Node3D, kind: int, accent: Color) -> void:
	var top := Vector3(0, 0.68, 0)
	match kind:
		1:      # cap with a peak
			var dome := _sphere(head, 0.49, accent, top + Vector3(0, -0.06, 0))
			dome.scale = Vector3(1.05, 0.62, 1.05)
			_box(head, Vector3(0.5, 0.04, 0.3), accent.darkened(0.15), top + Vector3(0, -0.02, 0.46), Vector3(0.12, 0, 0))
		2:      # yellow hard hat
			var yellow := Color(0.98, 0.8, 0.12)
			var dome := _sphere(head, 0.5, yellow, top + Vector3(0, -0.08, 0))
			dome.scale = Vector3(1.05, 0.72, 1.05)
			_cylinder(head, 0.6, 0.6, 0.06, yellow.darkened(0.08), top + Vector3(0, -0.12, 0.02))
			_box(head, Vector3(0.1, 0.06, 0.8), yellow.darkened(0.1), top + Vector3(0, 0.2, 0))
		3:      # bobble beanie
			var dome := _sphere(head, 0.5, Color(0.9, 0.3, 0.3), top + Vector3(0, -0.1, 0))
			dome.scale = Vector3(1.04, 0.8, 1.04)
			_cylinder(head, 0.52, 0.52, 0.12, Color(0.95, 0.95, 0.95), top + Vector3(0, -0.16, 0))
			_sphere(head, 0.12, Color(0.95, 0.95, 0.95), top + Vector3(0, 0.3, 0))
		4:      # top hat
			_cylinder(head, 0.6, 0.6, 0.05, Color(0.1, 0.1, 0.12), top + Vector3(0, -0.12, 0))
			_cylinder(head, 0.34, 0.34, 0.5, Color(0.1, 0.1, 0.12), top + Vector3(0, 0.15, 0))
			_cylinder(head, 0.345, 0.345, 0.1, Color(0.7, 0.15, 0.15), top + Vector3(0, -0.02, 0))
		5:      # bandana knotted at the side
			_cylinder(head, 0.48, 0.48, 0.14, Color(0.85, 0.2, 0.2), top + Vector3(0, -0.18, 0))
			_box(head, Vector3(0.2, 0.2, 0.05), Color(0.85, 0.2, 0.2), Vector3(0.4, 0.45, -0.1), Vector3(0, 0, -0.7))
		6:      # a plunger stuck on top: the plumber's crown
			_cylinder(head, 0.04, 0.04, 0.55, Color(0.7, 0.5, 0.3), top + Vector3(0, 0.3, 0))
			var cup := _sphere(head, 0.2, Color(0.85, 0.12, 0.12), top + Vector3(0, 0.0, 0))
			cup.scale = Vector3(1.0, 0.55, 1.0)


# ------------------------------------------------------------------ primitives

func _mat(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.62
	m.metallic_specular = 0.35
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.5
	return m


func _mesh(parent: Node3D, mesh: Mesh, colour: Color, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(colour)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, radius: float, colour: Color, pos: Vector3) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 20
	s.rings = 10
	return _mesh(parent, s, colour, pos)


func _capsule(parent: Node3D, radius: float, height: float, colour: Color, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(height, radius * 2.0)
	c.radial_segments = 18
	c.rings = 6
	return _mesh(parent, c, colour, pos, rot)


func _cylinder(parent: Node3D, top_r: float, bottom_r: float, height: float, colour: Color, pos: Vector3) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bottom_r
	c.height = height
	c.radial_segments = 22
	return _mesh(parent, c, colour, pos)


func _box(parent: Node3D, size: Vector3, colour: Color, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, colour, pos, rot)


func _ring(parent: Node3D, radius: float, thickness: float, colour: Color, pos: Vector3) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = radius - thickness
	t.outer_radius = radius
	t.rings = 18
	t.ring_segments = 6
	return _mesh(parent, t, colour, pos, Vector3(PI * 0.5, 0, 0))


# ------------------------------------------------------------------ moving

func pose(mode: String) -> void:
	_mode = mode


## Springy motion: legs and arms swing with the speed, the body leans into a run and lags behind turns, the
## head trails the body and settles with a wobble, and everything squashes a little at each step.
func animate(delta: float, speed: float) -> void:
	if _hips == null:
		return
	delta = minf(delta, 0.05)
	_t += delta
	var yaw_rate := wrapf(rotation.y - _last_yaw, -PI, PI) / maxf(delta, 0.0001)
	_last_yaw = rotation.y
	_turn = lerpf(_turn, clampf(yaw_rate, -8.0, 8.0), minf(delta * 8.0, 1.0))
	var moving := clampf(speed / 6.0, 0.0, 1.4)
	var sitting := _mode == "sit"
	if not sitting:
		_phase += delta * (4.0 + speed * 1.6) * (1.0 if speed > 0.3 else 0.0)
	var swing := sin(_phase) * minf(speed * 0.18, 0.95)
	var bounce := absf(sin(_phase)) * minf(speed * 0.02, 0.1)
	var idle := sin(_t * 1.7) * 0.012
	# spring the lean (forward with speed, sideways against turns) and the head behind it
	var want_lean := Vector2(moving * 0.32 + (0.34 if _mode == "work" else 0.0), -_turn * 0.035)
	_lean_v += (want_lean - _lean) * 90.0 * delta
	_lean_v *= maxf(0.0, 1.0 - 9.0 * delta)
	_lean += _lean_v * delta
	var head_want := -_lean * 0.9 + Vector2(0.0, -_turn * 0.02)
	_head_v += (head_want - _head_lag) * 70.0 * delta
	_head_v *= maxf(0.0, 1.0 - 6.0 * delta)
	_head_lag += _head_v * delta
	_hips.rotation = Vector3(_lean.x, 0, _lean.y)
	_head.rotation = Vector3(_head_lag.x + sin(_t * 2.1) * 0.02, sin(_t * 0.9) * 0.05 * (1.0 - moving), _head_lag.y)
	_hips.position.y = 0.7 + bounce * 2.0 + idle - (0.4 if sitting else 0.0)
	_torso.scale = Vector3(1.0 + bounce * 0.4, 1.0 - bounce * 0.5 + idle, 1.0 + bounce * 0.4)
	if sitting:
		_leg_l.rotation = Vector3(-1.45, 0.12, 0)
		_leg_r.rotation = Vector3(-1.45, -0.12, 0)
		_arm_l.rotation = Vector3(-0.7, 0, -0.25)
		_arm_r.rotation = Vector3(-1.15, 0, 0.25)
		return
	_leg_l.rotation = Vector3(swing, 0, 0.03)
	_leg_r.rotation = Vector3(-swing, 0, -0.03)
	if carrying:
		_arm_l.rotation = Vector3(-1.2 + swing * 0.1, 0, -0.35)
		_arm_r.rotation = Vector3(-1.2 - swing * 0.1, 0, 0.35)
	elif _mode == "work":
		var jig := sin(_t * 9.0) * 0.35
		_arm_l.rotation = Vector3(-1.1 + jig, 0, -0.2)
		_arm_r.rotation = Vector3(-1.1 - jig, 0, 0.2)
	else:
		# loose noodle arms that fly out sideways when running and sway when idle
		var fling := minf(speed * 0.07, 0.6)
		_arm_l.rotation = Vector3(-swing * 1.1, 0, -0.1 - fling - _turn * 0.03 + sin(_t * 1.3) * 0.04)
		_arm_r.rotation = Vector3(swing * 1.1, 0, 0.1 + fling - _turn * 0.03 - sin(_t * 1.3) * 0.04)


func head_node() -> Node3D:
	return _head
