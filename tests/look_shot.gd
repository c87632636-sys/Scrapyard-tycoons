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
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	ground.material_override = LP.mat(Color(0.5, 0.7, 0.4))
	root.add_child(ground)
	for i in 4:
		var p := Plumber.new()
		root.add_child(p)
		p.build(Plumber.crew(i))
		p.position = Vector3(i * 1.2 - 1.8, 0, 0)
		if i == 2: p.pose("work")
		if i == 3: p.pose("carry")
		for k in 12: p.animate(0.05, 4.0 if i == 1 else 0.0)
	var van := VanModel.build("van", Color(0.95, 0.95, 0.92))
	root.add_child(van.root)
	van.root.position = Vector3(-6, 0, -6)
	van.root.rotation.y = 0.6
	var truck := VanModel.build("truck", Color(0.95, 0.95, 0.92))
	root.add_child(truck.root)
	truck.root.position = Vector3(6, 0, -6)
	truck.root.rotation.y = -0.6
	var cab := VanModel.build("cab", Color.WHITE)
	root.add_child(cab.root)
	cab.root.position = Vector3(0, 0, -9)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 38
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.25, -1)), Vector3(0, 1.9, 6.2))
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(folder + "/crew.png")
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0.1, -0.2, -1)), Vector3(0, 4.5, 14))
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(folder + "/vans.png")
	quit()
