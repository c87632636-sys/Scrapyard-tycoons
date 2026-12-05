class_name Plumber
extends Node3D
## A realistic plumber: a photo-textured Rocketbox man in a work shirt, trousers and bib overalls.
## The crew look is saved as small numbers (face, overall colour, cap), so it is cheap to send and to validate.

const FACE_FILES := ["Male_Adult_05", "Male_Adult_12", "Male_Adult_04", "Male_Adult_20", "Male_Adult_01", "Male_Adult_11", "Male_Adult_17", "Delivery_Male_01"]
const OVERALLS := ["#2b4270", "#3a5a3a", "#6b2a2a", "#3d3d45", "#7a5a1e", "#4a2f6b"]
const SHIRTS := ["#8b8d90", "#b5b0a2", "#6d7f8f", "#8a6a55", "#7c8a73", "#a0a0a0"]

var look := {"face": 0, "overall": 0, "cap": 0}
var carrying := false
var person: Person
var _mode := ""
var _clip := ""


static func crew(index: int) -> Dictionary:
	return [{"face": 0, "overall": 0, "cap": 0},
			{"face": 1, "overall": 1, "cap": 0},
			{"face": 2, "overall": 2, "cap": 0},
			{"face": 3, "overall": 3, "cap": 0}][index % 4].duplicate()


static func clean(raw: Variant) -> Dictionary:
	var out := crew(0)
	if raw is Dictionary:
		for key: String in ["face", "overall", "cap"]:
			if raw.has(key) and typeof(raw[key]) in [TYPE_INT, TYPE_FLOAT]:
				out[key] = clampi(int(raw[key]), 0, 7 if key == "face" else (5 if key == "overall" else 1))
	return out


func build(new_look: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	look = clean(new_look)
	var l := Looks.standard()
	l.face = FACE_FILES[int(look.face)]
	l.outfit = "Male_Adult_11"
	l.top_colour = SHIRTS[int(look.overall) % SHIRTS.size()]
	l.legs_colour = OVERALLS[int(look.overall) % OVERALLS.size()]
	l.shoes_colour = "#4a3526"
	l.overalls = "bib"
	l.bag = "none"
	l.hat = "cap" if int(look.cap) == 1 and "cap" in Looks.CHOICES.hat else "none"
	l.hat_colour = OVERALLS[int(look.overall) % OVERALLS.size()]
	person = Person.new()
	add_child(person)
	person.build(l)
	_mode = ""
	_clip = ""


func pose(mode: String) -> void:
	_mode = mode


func animate(delta: float, speed: float) -> void:
	if person == null:
		return
	if _mode == "sit":
		if _clip != "sit":
			_clip = "sit"
			person.sit()
		return
	if _clip == "sit":
		person.skeleton.reset_bone_poses()
		person.current = ""
	var want := "idle"
	var scale := 1.0
	if speed > 0.4:
		want = "run" if speed > 4.5 else "walk"
		scale = clampf(speed / person.natural_speed(want), 0.5, 1.6)
	if want != _clip or _clip == "sit":
		_clip = want
		person.play(want, scale, 0.2)
	else:
		person.animator.speed_scale = scale
	var lean := 0.3 if _mode == "work" else 0.0
	person.rotation.x = lerpf(person.rotation.x, lean, minf(delta * 6.0, 1.0))


func head_node() -> Node3D:
	return person


func _ready() -> void:
	pass
