extends SceneTree
func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	await process_frame
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.6, 0.72, 0.85)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.82, 0.9)
	e.ambient_light_energy = 0.9
	var env := WorldEnvironment.new()
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	root.add_child(sun)
	var faces := ["Male_Adult_05", "Male_Adult_12", "Male_Adult_20", "Male_Adult_04", "Male_Adult_01", "Male_Adult_11"]
	for i in faces.size():
		var p := Person.new()
		root.add_child(p)
		var look := Looks.standard()
		look.outfit = "Male_Adult_11"
		look.face = faces[i]
		look.top_colour = "#8b8d90"
		look.overalls = "bib"
		look.legs_colour = "#2b4270"
		look.shoes_colour = "#4a3526"
		look.bag = "none"
		p.build(look)
		p.position = Vector3(i * 1.1 - 2.7, 0, 0)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 36
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.12, -1)), Vector3(0, 1.0, 7.0))
	for k in 3:
		await process_frame
	root.get_texture().get_image().save_png(folder + "/pick_a.png")
	var q := Person.new()
	root.add_child(q)
	quit()
