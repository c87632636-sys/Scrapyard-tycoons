class_name Biz
extends RefCounted
## The business: money, reputation, upgrades and the list of jobs. No nodes in here, so the rules can be tested
## without a screen and copied from host to clients as a plain Dictionary.

const DAY_LENGTH := 540.0          # seconds from 07:00 to the end of the working day
const START_MONEY := 400

const FAULTS := {
	"leak": {"name": "Leaking pipe", "base": 110, "tool": "wrench", "part": "", "valve": true, "where": "sink", "size": 1.0},
	"clog": {"name": "Blocked drain", "base": 85, "tool": "plunger", "part": "", "valve": false, "where": "toilet", "size": 1.0},
	"burst": {"name": "Burst pipe", "base": 240, "tool": "cutter", "part": "pipe", "valve": true, "where": "wall", "size": 1.3},
	"boiler": {"name": "Dead boiler", "base": 300, "tool": "wrench", "part": "valve", "valve": false, "where": "boiler", "size": 1.4},
	"tap": {"name": "Dripping tap", "base": 95, "tool": "wrench", "part": "washer", "valve": true, "where": "sink", "size": 0.8},
	"radiator": {"name": "Cold radiator", "base": 120, "tool": "key", "part": "", "valve": false, "where": "pipe", "size": 1.0},
	"flush": {"name": "Running toilet", "base": 110, "tool": "wrench", "part": "flapper", "valve": true, "where": "toilet", "size": 0.8},
	"blockage": {"name": "Deep blockage", "base": 220, "tool": "cutter", "part": "", "valve": false, "where": "sink", "size": 1.2},
	"paint": {"name": "Damp-stained wall", "base": 140, "tool": "roller", "part": "paint", "valve": false, "where": "wall", "size": 1.1},
}
const FAULT_ORDER := ["leak", "clog", "burst", "boiler", "tap", "radiator", "paint", "flush", "blockage"]
const PART_NAMES := {"pipe": "Spare pipe", "valve": "Pressure valve", "washer": "Tap washer", "paint": "Tin of paint", "flapper": "Toilet flapper", "": ""}

const TOOLS := {
	"wrench": {"name": "Wrench", "note": "A wider sweet spot when tightening", "cost": [700, 2000, 5200]},
	"plunger": {"name": "Plunger", "note": "A wider sweet spot when plunging", "cost": [500, 1500, 4000]},
	"cutter": {"name": "Pipe Cutter", "note": "A wider sweet spot when cutting", "cost": [900, 2400, 6000]},
	"key": {"name": "Radiator Key", "note": "A wider sweet spot when bleeding radiators", "cost": [400, 1200, 3200]},
	"roller": {"name": "Paint Roller", "note": "A wider sweet spot when painting", "cost": [450, 1300, 3400]},
}
const VAN_PARTS := {
	"engine": {"name": "Engine", "note": "Faster van", "cost": [900, 2200, 5000]},
	"tyres": {"name": "Tyres", "note": "Grippier corners", "cost": [600, 1500, 3500]},
	"shelves": {"name": "Shelving", "note": "Carry more spare parts at once", "cost": [800, 2000, 4800]},
}
const MAX_LEVEL := 3

var money := START_MONEY
var rep := 0.0                      # 0 to 100
var day := 1
var clock := 0.0                    # seconds into the working day
var van_kind := "van"
var owned_vans: Array = ["van"]
var tools := {"wrench": 0, "plunger": 0, "cutter": 0, "key": 0, "roller": 0}
var van_parts := {"engine": 0, "tyres": 0, "shelves": 0}
var jobs: Array = []                # open and active jobs
var next_id := 1
var stats := {"done": 0, "earned": 0, "failed": 0, "best": 0}
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.randomize()


## 0 to 4: what the town thinks of you. Bigger houses and nastier faults come with it.
func level() -> int:
	return clampi(int(rep / 20.0), 0, 4)


func stars() -> float:
	return clampf(1.0 + rep / 25.0, 1.0, 5.0)


func target_jobs() -> int:
	return 3 + level()


func day_over() -> bool:
	return clock >= DAY_LENGTH


## 07:00 to 19:00 across the working day.
func clock_text() -> String:
	var minutes := int(7.0 * 60.0 + clock / DAY_LENGTH * 12.0 * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


func daylight() -> float:
	return clampf(clock / DAY_LENGTH, 0.0, 1.0)


# ------------------------------------------------------------------ jobs

## A job at a given address. `kind` is the building ("house", "shop", "flat").
func make_job(address_id: int, kind: String) -> Dictionary:
	var lvl := level()
	var count := 1
	match kind:
		"house":
			count = 1 + int(rng.randf() < 0.35 + lvl * 0.1) + int(lvl >= 3 and rng.randf() < 0.4)
		"shop":
			count = 2 + int(rng.randf() < 0.3 + lvl * 0.1)
		_:
			count = 2 + int(rng.randf() < 0.4 + lvl * 0.1) + int(lvl >= 3)
	var pool: Array = ["leak", "clog", "tap", "paint", "radiator", "flush"]
	if lvl >= 1:
		pool.append("burst")
		pool.append("blockage")
		pool.append("leak")
		pool.append("paint")
	if lvl >= 2:
		pool.append("boiler")
	var faults: Array = []
	for i in count:
		var type: String = pool[rng.randi() % pool.size()]
		faults.append({"type": type, "state": "broken", "hard": rng.randf() < 0.15 + lvl * 0.08, "valved": false, "part": false})
	var urgent := rng.randf() < 0.12 + lvl * 0.04
	var job := {"id": next_id, "address": address_id, "kind": kind, "faults": faults, "state": "open", "urgent": urgent,
			"left": 300.0 if urgent else -1.0, "age": 0.0, "water": 0.0, "scores": [], "valve": false, "customer": rng.randi() % 8}
	next_id += 1
	job.par = par_time(job)
	return job


func par_time(job: Dictionary) -> float:
	var total := 40.0
	for fault: Dictionary in job.faults:
		total += 50.0 if FAULTS[fault.type].part != "" else 32.0
	return total


func job_by_id(id: int) -> Dictionary:
	for job: Dictionary in jobs:
		if int(job.id) == id:
			return job
	return {}


func job_index(id: int) -> int:
	for i in jobs.size():
		if int(jobs[i].id) == id:
			return i
	return -1


## Money for the finished job, and how it was worked out.
func quote(job: Dictionary) -> Dictionary:
	var base := 0.0
	for fault: Dictionary in job.faults:
		base += float(FAULTS[fault.type].base) * (1.35 if fault.hard else 1.0)
	var quality := 1.0
	if not (job.scores as Array).is_empty():
		var sum := 0.0
		for s: float in job.scores:
			sum += s
		quality = lerpf(0.7, 1.25, sum / (job.scores as Array).size())
	var speed := 1.0
	if float(job.age) < float(job.par):
		speed = 1.2
	elif float(job.age) > float(job.par) * 2.2:
		speed = 0.85
	var damage := 1.0 - clampf(float(job.water), 0.0, 1.0) * 0.45
	var urgent := 1.5 if job.urgent else 1.0
	var rep_bonus := 1.0 + level() * 0.06
	var total := int(round(base * quality * speed * damage * urgent * rep_bonus))
	return {"base": int(base), "quality": quality, "speed": speed, "damage": damage, "urgent": urgent, "total": total}


func fixed_all(job: Dictionary) -> bool:
	for fault: Dictionary in job.faults:
		if fault.state != "fixed":
			return false
	return true


## The job is complete: take the money, adjust reputation, remove it. Returns the receipt.
func finish(job_id: int) -> Dictionary:
	var index := job_index(job_id)
	if index < 0:
		return {}
	var job: Dictionary = jobs[index]
	var q := quote(job)
	money += int(q.total)
	stats.done += 1
	stats.earned += int(q.total)
	stats.best = maxi(int(stats.best), int(q.total))
	var gain := 3.0 * float(q.quality) * float(q.speed) * float(q.damage)
	rep = clampf(rep + gain, 0.0, 100.0)
	jobs.remove_at(index)
	q.rep = gain
	return q


func fail(job_id: int) -> void:
	var index := job_index(job_id)
	if index < 0:
		return
	stats.failed += 1
	rep = clampf(rep - 4.0, 0.0, 100.0)
	jobs.remove_at(index)


## Time passes. `active` ids are jobs with someone working on them (they do not tick down their patience).
## Returns news lines.
func advance(delta: float, active_ids := []) -> Array[String]:
	var news: Array[String] = []
	clock += delta
	for job: Dictionary in jobs.duplicate():
		if int(job.id) in active_ids:
			job.age += delta
			if _leaking(job):
				job.water = minf(float(job.water) + delta / 260.0, 1.0)
		if float(job.left) > 0.0:
			job.left -= delta
			if float(job.left) <= 0.0 and not (int(job.id) in active_ids):
				news.append("%s called someone else" % customer_name(job))
				fail(int(job.id))
	return news


func _leaking(job: Dictionary) -> bool:
	for fault: Dictionary in job.faults:
		if fault.state != "fixed" and FAULTS[fault.type].valve and not job.valve:
			return true
	return false


## New jobs until there are enough open. `addresses` is the city's list. Returns the new jobs.
func top_up(addresses: Array) -> Array:
	var made: Array = []
	var guard := 0
	while jobs.size() < target_jobs() and guard < 20:
		guard += 1
		var a: Dictionary = addresses[rng.randi() % addresses.size()]
		var taken := false
		for job: Dictionary in jobs:
			if int(job.address) == int(a.id):
				taken = true
		if taken:
			continue
		var job := make_job(int(a.id), a.kind)
		jobs.append(job)
		made.append(job)
	return made


const NAMES := ["Mrs Alder", "Mr Patel", "Ms Okafor", "The Hendersons", "Mr Tanaka", "Ms Rivera", "Old Mr Brown", "The Kowalskis"]
func customer_name(job: Dictionary) -> String:
	return NAMES[int(job.customer) % NAMES.size()]


# ------------------------------------------------------------------ money

func tool_level(key: String) -> int:
	return int(tools.get(key, 0))


## Width of the sweet spot in the minigames (0 to 1) for a tool.
func sweet_spot(tool: String, hard: bool) -> float:
	return clampf(0.2 + 0.055 * tool_level(tool) - (0.05 if hard else 0.0), 0.08, 0.5)


func upgrade_cost(kind: String, key: String) -> int:
	var table: Dictionary = TOOLS if kind == "tool" else VAN_PARTS
	var level_now: int = tool_level(key) if kind == "tool" else int(van_parts[key])
	if level_now >= MAX_LEVEL:
		return -1
	return int(table[key].cost[level_now])


func buy_upgrade(kind: String, key: String) -> bool:
	var cost := upgrade_cost(kind, key)
	if cost < 0 or money < cost:
		return false
	money -= cost
	if kind == "tool":
		tools[key] += 1
	else:
		van_parts[key] += 1
	return true


func buy_van(kind: String) -> bool:
	if not VanModel.KINDS.has(kind):
		return false
	if kind in owned_vans:
		van_kind = kind
		return true
	var cost: int = VanModel.KINDS[kind].cost
	if money < cost:
		return false
	money -= cost
	owned_vans.append(kind)
	van_kind = kind
	return true


func van_top() -> float:
	return float(VanModel.KINDS[van_kind].top) * (1.0 + 0.07 * int(van_parts.engine))


func van_grip() -> float:
	return 1.0 + 0.18 * int(van_parts.tyres)


func carry_limit() -> int:
	return 1 + int(van_parts.shelves)


func new_day() -> void:
	day += 1
	clock = 0.0
	for job: Dictionary in jobs:
		job.left = -1.0 if not job.urgent else 300.0


# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	return {"money": money, "rep": rep, "day": day, "clock": clock, "van_kind": van_kind, "owned_vans": owned_vans.duplicate(),
			"tools": tools.duplicate(), "van_parts": van_parts.duplicate(), "jobs": jobs.duplicate(true), "next_id": next_id,
			"stats": stats.duplicate()}


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


func load_dict(d: Dictionary) -> void:
	money = int(d.get("money", START_MONEY))
	rep = clampf(float(d.get("rep", 0.0)), 0.0, 100.0)
	day = maxi(1, int(d.get("day", 1)))
	clock = clampf(float(d.get("clock", 0.0)), 0.0, DAY_LENGTH)
	var kind: String = str(d.get("van_kind", "van"))
	van_kind = kind if VanModel.KINDS.has(kind) else "van"
	owned_vans = []
	for k: Variant in (d.get("owned_vans") if d.get("owned_vans") is Array else ["van"]):
		if VanModel.KINDS.has(str(k)):
			owned_vans.append(str(k))
	if not "van" in owned_vans:
		owned_vans.append("van")
	if not van_kind in owned_vans:
		van_kind = "van"
	for key: String in tools:
		tools[key] = clampi(int(_dict(d.get("tools")).get(key, 0)), 0, MAX_LEVEL)
	for key: String in van_parts:
		van_parts[key] = clampi(int(_dict(d.get("van_parts")).get(key, 0)), 0, MAX_LEVEL)
	jobs = []
	for j: Variant in (d.get("jobs") if d.get("jobs") is Array else []):
		if j is Dictionary and j.has("faults") and j.has("id") and j.has("address"):
			var ok := true
			for f: Variant in (j.faults if j.faults is Array else [1]):
				if not (f is Dictionary and FAULTS.has(str(f.get("type", "")))):
					ok = false
			if ok and j.faults is Array and not (j.faults as Array).is_empty():
				jobs.append(j)
	next_id = maxi(int(d.get("next_id", 1)), 1)
	for job: Dictionary in jobs:
		next_id = maxi(next_id, int(job.id) + 1)
	var s := _dict(d.get("stats"))
	for key: String in stats:
		stats[key] = int(s.get(key, 0))
