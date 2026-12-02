extends SceneTree
var folder := ""
func frames(n: int) -> void:
	for i in n: await process_frame
func shot(name_: String) -> void:
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name_])
func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	await process_frame
	load("res://scripts/main.gd").setup_input()
	var career := Career.new()
	career.stats.wrecked = 1
	career.train_time = 50.0
	career.scrap = 300
	var w := Wasteland.new()
	root.add_child(w)
	await frames(2)
	w.setup(career, Looks.standard(), "hauler")
	for i in 20: w.step(0.05)
	# garage 1 from the road, with the car aimed at it
	var g: Dictionary = w.garages[1]
	w.car.pos = g.at + Vector2(-34, 18)
	w.car.yaw = Car.yaw_towards(g.at - w.car.pos)
	w.car.speed = 0.0
	w._yaw = w.car.yaw
	for i in 12: w.step(0.05)
	await frames(3)
	await shot("waste_garage")
	# a fight: foe close ahead
	var foe: Car = w.foes[0]
	foe.pos = w.car.pos + w.car.ahead() * 16.0 + Vector2(5, 0)
	foe.yaw = w.car.yaw + PI
	Input.action_press("fire")
	for i in 14: w.step(0.05)
	await frames(2)
	await shot("waste_fight")
	Input.action_release("fire")
	# the train at the water tower
	w.car.pos = Vector2(10, -20)
	w.car.yaw = Car.yaw_towards(Vector2(w._train_x(), -34.0) - w.car.pos)
	w._yaw = w.car.yaw
	for i in 20: w.step(0.05)
	await frames(2)
	await shot("waste_train")
	# overview from above
	var cam := Camera3D.new()
	cam.fov = 60.0
	root.add_child(cam)
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -60, -50), Vector3.UP), Vector3(0, 90, 150))
	cam.current = true
	await frames(3)
	await shot("waste_overview")
	quit()
