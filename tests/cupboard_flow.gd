extends SceneTree
func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._new_game()
	for i in 5: await process_frame
	var g: Game = main.game
	var job: Dictionary = g.biz.jobs[0]
	job.faults = [{"type": "paint", "state": "broken", "hard": false, "valved": false, "part": false}]
	var addr: Dictionary = g.city.addresses[int(job.address)]
	g.me_avatar().pos = (addr.door as Vector3) + (addr.face as Vector3) * -3.2
	g._enter_room(int(job.id))
	for i in 5: await process_frame
	var info: Dictionary = g.rooms[int(job.id)]
	var a := g.me_avatar()
	var holder := {}
	for c: Dictionary in info.cupboards:
		if (c.items as Array).has("paint"):
			holder = c
	print("paint is in: ", holder.name)
	a.pos = holder.stand
	var to: Vector3 = (holder.world as Vector3) - a.pos
	g.cam_yaw = atan2(to.x, to.z)
	g._update_prompt()
	print("1: ", g.prompt().get("text"))
	g._interact()
	g._update_prompt()
	print("2: ", g.prompt().get("text"), " open=", holder.open)
	g._interact()
	print("carry ", a.carry)
	# now go to the wall patch and fit it
	var spot: Dictionary = info.spots[0]
	a.pos = spot.pos
	var wp: Vector3 = (spot.node as Node3D).global_position
	var d := wp - a.pos
	g.cam_yaw = atan2(d.x, d.z)
	g._update_prompt()
	print("3: ", g.prompt().get("text"))
	g._interact()
	g._update_prompt()
	print("4: ", g.prompt().get("text"), " fault part=", job.faults[0].part)
	quit()
