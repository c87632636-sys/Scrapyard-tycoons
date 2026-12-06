extends SceneTree
func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._new_game()
	for i in 6: await process_frame
	var g: Game = main.game
	var job: Dictionary = g.biz.jobs[0]
	var addr: Dictionary = g.city.addresses[int(job.address)]
	var a := g.me_avatar()
	a.pos = (addr.door as Vector3) + (addr.face as Vector3) * -3.0
	g._enter_room(int(job.id))
	for i in 4: await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	var info: Dictionary = g.rooms[int(job.id)]
	var c: Vector3 = info.origin
	g.camera.global_position = c + Vector3(0, 30, 0.01)
	g.camera.look_at(c, Vector3.UP)
	for i in 5: await process_frame
	root.get_texture().get_image().save_png("/home/claude/tools/p3/top.png")
	quit()
