extends SceneTree
func _initialize() -> void:
	await process_frame
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.75, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	root.add_child(env)
	var n: Node3D = (load("res://assets/robot/robot.fbx") as PackedScene).instantiate()
	root.add_child(n)
	var box := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var bb := mi.global_transform * mi.get_aabb()
		print(mi.name, " global aabb ", bb, " mats ", mi.mesh.get_surface_count())
		box = bb if first else box.merge(bb)
		first = false
	print("TOTAL ", box)
	var cam := Camera3D.new()
	root.add_child(cam)
	var c := box.get_center()
	var r := box.get_longest_axis_size()
	cam.near = 0.001
	cam.look_at_from_position(c + Vector3(r * 0.9, r * 0.3, r * 1.6), c)
	for i in 5: await process_frame
	root.get_texture().get_image().save_png("/home/claude/tools/p3/robot_a.png")
	cam.look_at_from_position(c + Vector3(-r * 1.6, r * 0.2, -r * 0.4), c)
	for i in 3: await process_frame
	root.get_texture().get_image().save_png("/home/claude/tools/p3/robot_b.png")
	quit()
