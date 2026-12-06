extends SceneTree
func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	await process_frame
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.6, 0.72, 0.85)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.82, 0.9)
	var env := WorldEnvironment.new()
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	root.add_child(sun)
	var modes := ["", "", "sit", "work"]
	var nodes: Array[Plumber] = []
	for i in 4:
		var p := Plumber.new()
		root.add_child(p)
		var lk := Plumber.crew(i)
		lk["kind"] = 1 if i % 2 == 0 else 0
		lk["body"] = 9 if i == 0 else int(lk.body)
		p.build(lk)
		p.position = Vector3(i * 1.2 - 1.8, 0, 0)
		p.pose(modes[i])
		nodes.append(p)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 36
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.1, -1)), Vector3(0, 1.4, 9.5))
	for k in 30:
		for i in 4:
			nodes[i].animate(0.05, 3.0 if i == 1 else (0.0 if i != 0 else 1.5))
		await process_frame
	root.get_texture().get_image().save_png(folder + "/crew.png")
	quit()
