extends SceneTree
## Pictures of preset characters, for checking the work.

func _initialize() -> void:
	# <folder> <preset:shot[:turn],...>
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(900, 1300)
	await process_frame
	var stage := Stage.new()
	root.add_child(stage)
	var person := Person.new()
	stage.add_child(person)
	for job: String in args[1].split(","):
		var parts := job.split(":")
		var began := Time.get_ticks_msec()
		person.build(_look(parts[0]))
		print(job, " built in ms ", Time.get_ticks_msec() - began)
		person.rotation.y = float(parts[2]) if parts.size() > 2 else 0.0
		person.play(parts[3] if parts.size() > 3 else "idle", 1.0, 0.0)
		person.animator.advance(0.4)
		stage.frame(person, parts[1], true)
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [args[0], job.replace(":", "_")])
	quit()


func _look(preset: String) -> Dictionary:
	var look := Looks.standard()
	match preset:
		"raw":
			look.legs_colour = ""
			look.outfit = "Male_Adult_17"
			look.face = "Male_Adult_17"
		"black":
			look.legs_colour = "#000000"
			look.top_colour = "#000000"
		"masked":
			look.mask = "bandana"
		"gear":
			look.outfit = "Male_Adult_04"
			look.face = "Male_Adult_04"
			look.hat = "cap"
			look.eyewear = "shades"
			look.legs_colour = ""
		"beanie":
			look.outfit = "Male_Adult_05"
			look.face = "Delivery_Male_01"
			look.hat = "beanie"
			look.hat_colour = "#b52a1e"
			look.eyewear = "goggles"
			look.legs_colour = ""
		"dyed":
			look.face = "Male_Adult_12"
			look.top_colour = "#b52a1e"
			look.legs_colour = "#4c6b2c"
			look.shoes_colour = "#4a3526"
		"woman":
			look = Looks.clean({"sex": "female", "face": "Female_Adult_12", "outfit": "Female_Adult_04", "bag": "strap bag",
					"legs_colour": ""})
		"swapf":
			look = Looks.clean({"sex": "female", "face": "Female_Adult_08", "outfit": "Female_Adult_07", "mask": "bandana",
					"hat": "beanie", "bag": "none", "legs_colour": ""})
	if preset.begins_with("outfit"):
		var row: Array = Looks.OUTFITS.male[int(preset.substr(6))]
		look.outfit = row[0]
		look.legs_colour = ""
		look.bag = "none"
	if preset.begins_with("fem"):
		var i := int(preset.substr(3))
		look = Looks.clean({"sex": "female", "face": Looks.FACES.female[i], "outfit": Looks.OUTFITS.female[i][0], "bag": "none",
				"legs_colour": ""})
	if preset.begins_with("face"):
		look.face = Looks.FACES.male[int(preset.substr(4))]
	return look
