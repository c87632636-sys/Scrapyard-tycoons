extends SceneTree
## Portraits and a group picture of the characters, for showing the work.
## args: <folder>

func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1600, 900)
	await process_frame
	var stage := Stage.new()
	root.add_child(stage)

	# your character, bare faced and masked
	var pair: Array[Person] = []
	for i in 2:
		var look := Looks.standard()
		if i == 1:
			look.mask = "bandana"
		var person := _add(stage, look, Vector3(-0.55 + i * 1.1, 0.0, 0.0), 0.22 - i * 0.5, "idle", 0.4 + i)
		pair.append(person)
	await _snap(stage, folder + "/hero.png", Vector3(0.0, 1.22, 3.5), Vector3(0.0, 0.95, 0.0))
	for person in pair:
		person.free()

	# the regulars of the yard and a few choices
	var group: Array = [
		{"face": "Female_Adult_04", "outfit": "Female_Adult_04", "sex": "female"},
		{"face": "Delivery_Male_01", "outfit": "Delivery_Male_01"},
		{"face": "Male_Adult_05", "outfit": "Male_Adult_05"},
		Looks.standard(),
		{"face": "Male_Adult_04", "outfit": "Male_Adult_04"},
		{"face": "Female_Adult_08", "outfit": "Female_Adult_07", "sex": "female"},
		{"face": "Male_Adult_12", "outfit": "Male_Adult_12"},
	]
	var people: Array[Person] = []
	for i in group.size():
		var look: Dictionary = Looks.standard()
		look.legs_colour = ""
		look.bag = "none"
		look.merge(group[i], true)
		var x := (i - (group.size() - 1) * 0.5) * 0.74
		people.append(_add(stage, look, Vector3(x, 0.0, -absf(x) * 0.22 + (0.35 if i == 3 else 0.0)), -x * 0.13, "idle", i * 1.7))
	await _snap(stage, folder + "/group.png", Vector3(0.0, 1.3, 5.3), Vector3(0.0, 0.95, 0.0))
	for person in people:
		person.free()

	var faces: Array = [["Male_Adult_11", "male"], ["Male_Adult_17", "male"], ["Male_Adult_05", "male"], ["Delivery_Male_01", "male"],
		["Female_Adult_04", "female"], ["Female_Adult_12", "female"], ["Male_Adult_12", "male"], ["Female_Adult_08", "female"]]
	root.size = Vector2i(500, 600)
	for i in faces.size():
		var look := Looks.clean({"sex": faces[i][1], "face": faces[i][0], "legs_colour": "", "bag": "none",
				"outfit": faces[i][0] if faces[i][1] == "female" else ("Male_Adult_17b" if i == 0 else faces[i][0])})
		var person := _add(stage, look, Vector3.ZERO, 0.2, "idle", 0.4)
		var eye := person.eye_y * float(person.look.height)
		await _snap(stage, "%s/portrait%d.png" % [folder, i], Vector3(0.0, eye, 1.05), Vector3(0.0, eye - 0.045, 0.0))
		person.free()
	quit()


func _add(stage: Stage, look: Dictionary, at: Vector3, turn: float, clip: String, time: float) -> Person:
	var person := Person.new()
	stage.add_child(person)
	person.build(look)
	person.position = at
	person.rotation.y = turn
	person.play(clip, 1.0, 0.0)
	person.animator.advance(time)
	return person


func _snap(stage: Stage, path: String, from: Vector3, to: Vector3) -> void:
	stage._goal = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	stage.camera.global_transform = stage._goal
	stage.camera.h_offset = 0.0
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
