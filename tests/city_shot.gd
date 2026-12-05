extends SceneTree
func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	await process_frame
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.8, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.9)
	e.ambient_light_energy = 0.8
	var env := WorldEnvironment.new()
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 300
	root.add_child(sun)
	var city := City.new()
	var t0 := Time.get_ticks_msec()
	var holder := Node3D.new(); root.add_child(holder); city.build(holder, 7)
	print("built in ", Time.get_ticks_msec() - t0, " ms; addresses ", city.addresses.size(), " boxes ", city.solids.count())
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 50
	cam.far = 1500
	var shots := [["house", Vector3(-70, 7, 110), Vector3(-80, 4, 60)], ["top", Vector3(60, 330, 260), Vector3(0, 0, 0)], ["street", Vector3(0, 2.2, 60), Vector3(0, 3, -10)], ["depot", Vector3(10, 14, 40), Vector3(0, 2, -8)], ["shop", Vector3(74, 8, 40), Vector3(74, 3, -10)]]
	for sh in shots:
		cam.global_transform = Transform3D(Basis.looking_at(sh[1 + 1] - sh[1], Vector3.UP), sh[1])
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png("%s/city_%s.png" % [folder, sh[0]])
	quit()
