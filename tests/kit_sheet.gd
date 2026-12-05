extends SceneTree
func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	await process_frame
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.7, 0.82, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	var env := WorldEnvironment.new(); env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); root.add_child(sun)
	for i in 21:
		var ps: PackedScene = load("res://assets/kit/suburban/house_type%02d.glb" % (i + 1))
		var n: Node3D = ps.instantiate()
		root.add_child(n)
		n.position = Vector3((i % 7) * 2.0, 0, (i / 7) * 2.0)
		var l := Label3D.new(); l.text = str(i + 1); l.pixel_size = 0.006; l.position = n.position + Vector3(0, 0.02, 1.0); l.rotation_degrees.x = -90; root.add_child(l)
	for k in ["tree_large", "tree_small", "fence_wide", "fence_large"]:
		pass
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 45
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -1.2, -1.0)), Vector3(6, 7, 9.5))
	for k in 4: await process_frame
	root.get_texture().get_image().save_png(folder + "/houses.png")
	quit()
