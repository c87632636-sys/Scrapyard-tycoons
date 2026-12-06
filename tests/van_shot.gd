extends SceneTree
func _initialize() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.75, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	root.add_child(env)
	await process_frame
	var parts: Dictionary = VanModel.build("van", Color(0.95, 0.95, 0.92))
	root.add_child(parts.root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 55
	cam.global_position = Vector3(2.2, 1.7, -6.2)
	cam.look_at(Vector3(0, 1.3, -2.3))
	for i in 6: await process_frame
	root.get_texture().get_image().save_png("/home/claude/tools/p3/van_rear.png")
	cam.global_position = Vector3(-4.5, 2.4, 3.5)
	cam.look_at(Vector3(0, 1.2, 0))
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("/home/claude/tools/p3/van_front.png")
	quit()
