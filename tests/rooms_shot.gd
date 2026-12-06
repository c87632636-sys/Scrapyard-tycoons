extends SceneTree
# views inside the house: local position (x,z), yaw offset (0 = looking toward the back wall), pitch
const VIEWS := [
	["sink", Vector3(-0.3, 0, -3.6), 0.0, 0.45],
	["sinkopen", Vector3(-0.3, 0, -5.0), 0.0, 1.0],
	["utility_cup", Vector3(4.6, 0, 3.4), 3.14159, 0.1],
	["wallpatch", Vector3(-7.4, 0, 2.4), 0.0, 0.05],
	["door", Vector3(0, 0, 5.5), 0.0, 0.05],
	["living", Vector3(-7.5, 0, 6.0), -0.7, 0.1],
	["kitchen", Vector3(0.2, 0, -1.2), 0.0, 0.1],
	["bath", Vector3(-4.5, 0, -1.5), 0.55, 0.15],
	["bed", Vector3(5.0, 0, -1.5), 0.0, 0.1],
	["utility", Vector3(5.0, 0, 6.0), 0.0, 0.1],
]
func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._new_game()
	for i in 6: await process_frame
	var g: Game = main.game
	var job: Dictionary = g.biz.jobs[0]
	var addr: Dictionary = g.city.addresses[int(job.address)]
	job.faults = [{"type": "tap", "state": "broken", "hard": false, "valved": false, "part": false}, {"type": "paint", "state": "broken", "hard": false, "valved": false, "part": false}, {"type": "radiator", "state": "broken", "hard": false, "valved": false, "part": false}]
	g.me_avatar().pos = (addr.door as Vector3) + (addr.face as Vector3) * -3.0
	g._enter_room(int(job.id))
	for i in 4: await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	var info: Dictionary = g.rooms[int(job.id)]
	var c: Vector3 = info.origin
	var yaw: float = info.yaw
	for cup: Dictionary in info.cupboards:
		Interior.set_open(cup, true)
	for i in 40:
		await process_frame
	print("cupboards ", (info.cupboards as Array).map(func(c: Dictionary) -> String: return "%s %s" % [c.name, c.items]))
	for v: Array in VIEWS:
		var local: Vector3 = v[1]
		var pos := c + (Vector3(local.x, 1.6, local.z)).rotated(Vector3.UP, yaw) + Vector3(0, 0.1, 0)
		g.camera.global_position = pos
		var dir := Vector3(sin(PI + yaw + v[2]), -v[3], cos(PI + yaw + v[2]))
		if v[0] == "door":
			dir = Vector3(sin(PI + yaw), -v[3], cos(PI + yaw))
		g.camera.look_at(pos + dir, Vector3.UP)
		for i in 4: await process_frame
		root.get_texture().get_image().save_png("/home/claude/tools/p3/room_%s.png" % v[0])
	quit()
