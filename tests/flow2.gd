extends SceneTree
var fails := 0
func ok(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond: fails += 1
func frames(n: int) -> void:
	for i in n: await process_frame
func _initialize() -> void:
	await process_frame
	Profile.folder = "user://test_flow2"
	DirAccess.make_dir_recursive_absolute(Profile.folder)
	for i in Profile.SLOTS: Profile.remove(i)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	Profile.write(0, {"look": Looks.standard(), "played": 0.0})   # old-style save: no career
	print(Profile.describe(0))
	await main.start(0)
	await frames(5)
	ok(main.yard != null and main.career.scrap == 40, "old save opens with a new career")
	var yard: Yard = main.yard
	# the gate is open for the buggy, shut for the unowned hauler
	ok(yard.can_drive(0) and not yard.can_drive(1) and not yard.can_drive(3), "only owned vehicles drivable")
	yard.enter(0)
	yard.rides[0].pos = Vector2(0.0, 23.0); yard.rides[0].yaw = PI; yard.rides[0].speed = 8.0
	await frames(40)
	ok(main.wasteland != null and main.yard == null, "drove out to the wasteland")
	var w: Wasteland = main.wasteland
	w.load_scrap = 70; w.load_parts = 3
	main.save()
	var data := Profile.read(0)
	ok(data.has("out") and data.out.scrap == 70 and data.has("home") and data.has("career"), "saved while out")
	# quit and continue
	main.show_menu()
	await frames(3)
	await main.start(0)
	await frames(5)
	ok(main.wasteland != null and main.wasteland.load_scrap == 70, "continue resumes in the wasteland")
	w = main.wasteland
	w.car.pos = Wasteland.HOME + Vector2(0, -3); w.car.speed = 0.0
	w.step(0.05)
	w.finish_use(w.usable())
	await frames(15)
	ok(main.yard != null and main.wasteland == null, "back in the yard")
	ok(main.career.scrap == 110 and main.career.parts == 3, "load banked (%d scrap)" % main.career.scrap)
	ok(main.yard.driving == 0, "still sitting in the buggy")
	var d2 := Profile.read(0)
	ok(d2.get("out") == null and d2.career.scrap == 110, "save after returning")
	# death while out, then quit before it finishes, then continue
	main.yard.rides[0].pos = Vector2(0.0, 23.0); main.yard.rides[0].yaw = PI; main.yard.rides[0].speed = 8.0
	await frames(40)
	w = main.wasteland
	w.load_scrap = 50
	w.hurt_car(w.car, 99999.0, null)
	main.save()
	main.show_menu()
	await frames(3)
	await main.start(0)
	await frames(5)
	ok(main.yard != null and main.career.scrap == 135, "wrecked run resumes at home with half (%d)" % main.career.scrap)
	main.open_workshop()
	await frames(3)
	ok(main.workshop != null, "workshop opens")
	main.close_workshop()
	main.pause()
	await frames(3)
	main.resume()
	print("DONE fails=", fails)
	quit(1 if fails else 0)
