extends SceneTree
func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	await process_frame
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.7, 0.82, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.85, 0.9)
	var env := WorldEnvironment.new(); env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); root.add_child(sun)
	var kit := Kit.new()
	var names := ["building_A","building_B","building_C","building_D","building_E","building_F","building_G","building_H"]
	for i in names.size():
		kit.put(Kit.CITY % names[i], Vector3(i * 2.4, 0, 0))
	for i in ["car_taxi","car_sedan","car_hatchback","car_stationwagon","car_police"].size():
		kit.put(Kit.CITY % ["car_taxi","car_sedan","car_hatchback","car_stationwagon","car_police"][i], Vector3(i * 1.2, 0, 3.5))
	kit.put(Kit.SUBURBAN % "tree_large", Vector3(7, 0, 3.5))
	kit.put(Kit.SUBURBAN % "tree_small", Vector3(8, 0, 3.5))
	kit.put(Kit.SUBURBAN % "fence_open", Vector3(10, 0, 3.5))
	kit.put(Kit.SUBURBAN % "fence_wide", Vector3(12, 0, 3.5))
	kit.put(Kit.CITY % "streetlight", Vector3(14, 0, 3.5))
	kit.put(Kit.CITY % "trafficlight_A", Vector3(15, 0, 3.5))
	kit.put(Kit.CITY % "bush", Vector3(16, 0, 3.5))
	var holder := Node3D.new(); root.add_child(holder)
	kit.commit(holder)
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 40
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -1.3, -1.0)), Vector3(8, 7, 11))
	for k in 4: await process_frame
	root.get_texture().get_image().save_png(folder + "/kit2.png")
	quit()
