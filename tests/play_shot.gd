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
	await snap("menu", 4)
	main._new_game()
	await snap("street", 20)
	var g: Game = main.game
	print("JOBS ", g.biz.jobs.size(), " avatars ", g.avatars.size(), " traffic ", g.traffic.size())
	var job: Dictionary = g.biz.jobs[0]
	var addr: Dictionary = g.city.addresses[int(job.address)]
	var a := g.me_avatar()
	a.pos = (addr.door as Vector3) + (addr.face as Vector3) * 2.0
	a.pos.y = g.ground_y(a.pos)
	g.cam_yaw = atan2(float(addr.face.x), float(addr.face.z)) + PI
	await snap("door", 15)
	print("PROMPT ", g.prompt())
	g._enter_room(int(job.id))
	await snap("room", 30)
	print("ROOM spots ", (g.rooms[int(job.id)].spots as Array).size())
	quit()
