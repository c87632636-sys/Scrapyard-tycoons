extends SceneTree
## Rules check: career maths, then a scripted run through the wasteland. Prints FAIL lines.
var fails := 0
func ok(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond: fails += 1

func _initialize() -> void:
	await process_frame
	load("res://scripts/main.gd").setup_input()
	# --- career
	var c := Career.new()
	ok(c.upgrade("buggy", "engine") == false or c.scrap >= 45, "upgrade pays")
	c.scrap = 100000; c.parts = 1000
	for i in 12: c.upgrade("buggy", "gun")
	ok(c.levels.buggy.gun == Career.MAX_LEVEL, "levels cap at 10")
	ok(c.buy("hauler") and c.owned.hauler, "buy hauler")
	var d := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	ok(d.levels.buggy.gun == 10 and d.owned.hauler and d.scrap == c.scrap, "save round trip")
	ok(Career.from_dict({"scrap": "x", "day": -5, "levels": 3}).day >= 1, "damaged save opens")
	var t := Career.new()
	var seen_train := false
	for i in int(Career.DAY_SECONDS * 14 * 10):
		t.advance(0.1)
		if t.train_time >= 0.0: seen_train = true
	ok(seen_train and t.day > 14, "train arrives and days pass (day %d)" % t.day)
	# --- wasteland
	var career := Career.new()
	career.scrap = 0
	var w := Wasteland.new()
	root.add_child(w)
	await process_frame
	w.setup(career, Looks.standard(), "buggy")
	for i in 30: w.step(0.05)
	ok(w.foes.size() > 0, "gangs on the map: %d" % w.foes.size())
	ok(w.piles.size() > 10, "scrap piles: %d" % w.piles.size())
	# loot a pile
	var pile: Dictionary = w.piles[0]
	w.car.pos = pile.pos + Vector2(0, 2.0)
	w.car.speed = 0.0
	w.step(0.05)
	var can := w.usable()
	ok(can.get("kind") == "pile", "pile can be used")
	w.finish_use(can)
	ok(w.load_scrap > 0, "scrap loaded: %d" % w.load_scrap)
	# wreck a foe
	var foe: Car = w.foes[0]
	w.hurt_car(foe, 99999.0, w.car)
	ok(foe.dead and career.stats.wrecked == 1 and w.crates.size() == 1, "wreck drops a crate")
	# shoot at a foe for real
	var foe2: Car = w.foes[1] if w.foes.size() > 1 else w.foes[0]
	w.car.pos = foe2.pos + Vector2(0, 14.0)
	w.car.yaw = 0.0
	var hp0 := foe2.hp
	Input.action_press("fire")
	for i in 80:
		foe2.pos = w.car.pos + Vector2(0, -14.0)
		foe2.speed = 0.0
		w.step(0.05)
	Input.action_release("fire")
	ok(foe2.hp < hp0 or foe2.dead, "firing hurts a foe")
	print("foe2 hp ", hp0, " -> ", foe2.hp, " player hp ", w.car.hp)
	# towers and raid
	var g: Dictionary = w.garages[0]
	ok(w.towers_left(0) >= 2, "garage 0 has towers: %d" % w.towers_left(0))
	for tower: Dictionary in g.towers:
		w._fell_tower(tower, true)
	w.car.pos = g.at + Vector2(0, 2.0)
	w.car.speed = 0.0
	w.step(0.05)
	can = w.usable()
	ok(can.get("kind") == "raid", "raid available after towers fall (%s)" % can.get("kind"))
	var before := w.load_scrap
	w.car.stats["cargo"] = 99999
	w.finish_use(can)
	ok(w.load_scrap > before and career.is_held(0) and career.stats.raids == 1, "raid pays and garage is held")
	# train
	career.train_time = 60.0
	for i in 40: w.step(0.05)
	ok(w.wagons.size() == 3, "wagons present")
	w.hurt_wagon(w.wagons[0], 99999.0, true)
	ok(career.train_opened[0] and career.stats.wagons == 1, "wagon cracked")
	# save mid-run and restore
	var run := w.run_state()
	ok(run.kind == "buggy" and run.scrap == w.load_scrap, "run state")
	# go home
	var got := []
	w.went_home.connect(func(r: Dictionary) -> void: got.append(r))
	w.car.pos = Wasteland.HOME + Vector2(0, -3)
	w.car.speed = 0.0
	w.step(0.05)
	w.finish_use(w.usable())
	ok(got.size() == 1 and got[0].scrap == w.load_scrap and not got[0].wrecked, "went home with load")
	# death
	var w2 := Wasteland.new()
	root.add_child(w2)
	await process_frame
	w2.setup(career, Looks.standard(), "buggy", run)
	ok(w2.load_scrap == run.scrap and is_equal_approx(w2.car.hp, run.hp), "resume from run state")
	var lost := []
	w2.went_home.connect(func(r: Dictionary) -> void: lost.append(r))
	w2.hurt_car(w2.car, 99999.0, null)
	ok(w2.run_state().lost, "lost run flagged")
	for i in 100: w2.step(0.05)
	ok(lost.size() == 1 and lost[0].wrecked and lost[0].scrap == run.scrap / 2, "wreck sends you home with half")
	print("DONE fails=", fails)
	quit(1 if fails else 0)
