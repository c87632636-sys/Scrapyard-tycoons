extends SceneTree
var folder := ""
func snap(name_: String, frames := 6) -> void:
	for i in frames:
		await physics_frame
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name_])
func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._new_game()
	await snap("w0", 8)
	var g: Game = main.game
	var job: Dictionary = g.biz.jobs[0]
	var addr: Dictionary = g.city.addresses[int(job.address)]
	var a := g.me_avatar()
	var face: Vector3 = addr.face
	a.pos = (addr.door as Vector3) + face * 5.0
	a.pos.y = g.ground_y(a.pos)
	a.yaw = atan2(-face.x, -face.z)
	g.cam_yaw = atan2(-face.x, -face.z) + PI
	await snap("w1_outside", 8)
	print("room before ", a.room, " locked ", g.input_locked, " seat ", a.seat, " armed ", g._door_armed, " door ", addr.door, " pos ", a.pos)
	# walk toward the house for real: move the avatar along -face in steps through the physics
	for i in 24:
		a.pos += -face * 0.35
		await physics_frame
		await process_frame
		if true:
			print("step ", i, " room ", a.room, " d ", Vector2(a.pos.x-addr.door.x, a.pos.z-addr.door.z).length(), " armed ", g._door_armed, " jobs ", g.biz.jobs.size(), " jaddr ", job.address)
	await snap("w2_inside", 8)
	print("room now ", a.room, " pos ", a.pos, " blocked? ", g.city.solids.blocked(Vector2(a.pos.x, a.pos.z), 0.3))
	for i in 40:
		a.pos += face * 0.35
		await physics_frame
		await process_frame
	await snap("w3_out", 8)
	print("room after ", a.room, " pos ", a.pos)
	quit()
