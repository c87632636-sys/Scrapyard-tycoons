extends SceneTree
var fails := 0
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)
func _initialize() -> void:
	var b := Biz.new()
	b.rng.seed = 5
	check(b.money == 400 and b.level() == 0, "start")
	var addresses := []
	for i in 40:
		addresses.append({"id": i, "kind": ["house", "shop", "flat"][i % 3]})
	var made := b.top_up(addresses)
	check(made.size() == 3 and b.jobs.size() == 3, "top up to 3")
	check(b.top_up(addresses).is_empty(), "no extra")
	var ids := {}
	for j in b.jobs:
		check(not ids.has(j.address), "unique addresses")
		ids[j.address] = true
		check(j.faults.size() >= 1 and j.faults.size() <= 4, "fault count")
		for f in j.faults:
			check(f.type in ["leak", "clog", "tap", "paint", "radiator", "flush"], "level 0 faults are simple")
	var job: Dictionary = b.jobs[0]
	for f in job.faults:
		f.state = "fixed"
	job.scores = [1.0, 1.0]
	job.age = 10.0
	check(b.fixed_all(job), "all fixed")
	var q := b.quote(job)
	check(q.total > 0 and q.speed == 1.2, "quote quick")
	var before := b.money
	var receipt := b.finish(int(job.id))
	check(b.money == before + int(receipt.total), "paid")
	check(b.rep > 0.0 and b.stats.done == 1, "rep up")
	# slow and wet pays less
	var j2: Dictionary = b.make_job(1, "house")
	j2.scores = [0.2]
	j2.age = 9999.0
	j2.water = 1.0
	var q2 := b.quote(j2)
	var j3: Dictionary = j2.duplicate(true)
	j3.scores = [1.0]
	j3.age = 1.0
	j3.water = 0.0
	check(q2.total < b.quote(j3).total, "bad work pays less")
	# water rises only when someone works and the valve is open
	var j4 := b.make_job(2, "house")
	j4.faults = [{"type": "leak", "state": "broken", "hard": false, "valved": false, "part": false}]
	b.jobs = [j4]
	b.advance(100.0, [j4.id])
	check(float(b.jobs[0].water) > 0.2, "water rises")
	b.jobs[0].valve = true
	var w: float = b.jobs[0].water
	b.advance(50.0, [j4.id])
	check(is_equal_approx(float(b.jobs[0].water), w), "valve stops the water")
	# urgent jobs expire
	var j5 := b.make_job(3, "shop")
	j5.urgent = true
	j5.left = 5.0
	b.jobs = [j5]
	var news := b.advance(10.0, [])
	check(news.size() == 1 and b.jobs.is_empty(), "urgent job lost")
	# upgrades
	b.money = 100000
	check(b.buy_upgrade("tool", "wrench") and b.tool_level("wrench") == 1, "buy wrench")
	check(b.sweet_spot("wrench", false) > 0.2, "sweet spot grows")
	for i in 5:
		b.buy_upgrade("tool", "wrench")
	check(b.tool_level("wrench") == 3 and b.upgrade_cost("tool", "wrench") == -1, "max level")
	check(b.buy_van("truck") and b.van_kind == "truck", "buy truck")
	b.money = 0
	check(not b.buy_van("big"), "cannot afford")
	# save and load
	b.rep = 55.0
	b.jobs = [b.make_job(4, "flat")]
	var d := b.to_dict()
	var json: Dictionary = JSON.parse_string(JSON.stringify(d))
	var c := Biz.new()
	c.load_dict(json)
	check(c.rep == 55.0 and c.van_kind == "truck" and c.jobs.size() == 1 and c.tool_level("wrench") == 3, "round trip")
	var evil := Biz.new()
	evil.load_dict({"money": "x", "van_kind": "tank", "tools": 5, "stats": 7, "owned_vans": "x", "jobs": [1, {"id": 1}, {"id": 2, "address": 1, "faults": [{"type": "nope"}]}]})
	check(evil.jobs.is_empty() and evil.van_kind == "van", "bad save survived")
	b.clock = 600.0
	check(b.day_over(), "day over")
	b.new_day()
	check(b.day == 2 and b.clock == 0.0, "new day")
	check(b.clock_text() == "07:00", "clock")
	print("DONE fails=", fails)
	quit()
