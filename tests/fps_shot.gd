extends SceneTree
func snap(n: String, f := 8) -> void:
	for i in f:
		await process_frame
	root.get_texture().get_image().save_png("/home/claude/tools/p3/%s.png" % n)
func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await snap("menu2", 4)
	main._new_game()
	await snap("x", 5)
	var g: Game = main.game
	var job: Dictionary = g.biz.jobs[0]
	var addr: Dictionary = g.city.addresses[int(job.address)]
	var face: Vector3 = addr.face
	g.me_avatar().pos = (addr.door as Vector3) + face * -3.2
	g.cam_yaw = atan2(face.x, face.z) + PI
	g.cam_pitch = 0.05
	await snap("fps_in", 20)
	print("room ", g.me_avatar().room)
	g.me_avatar().carry = ["pipe"]
	await snap("fps_carry", 10)
	quit()
