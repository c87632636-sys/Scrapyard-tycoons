class_name Career
extends RefCounted
## Everything you have built up, and the rules about it: money, vehicles, upgrades, the calendar,
## the three rival garages and the weekly supply train. No nodes, so it can be tested on its own.

const DAY_SECONDS := 60.0
const FIRST_DAY := 5            # the first train is two days off
const TRAIN_SECONDS := 160.0    # how long the train is in the wasteland
const TRAIN_STOP := [28.0, 135.0]  # it stands at the water tower between these times
const HOLD_DAYS := 4            # how long a raided garage stays yours
const MAX_LEVEL := 10

const GANGS := [
	{"name": "Rust Vipers", "colour": Color(0.9, 0.16, 0.1)},
	{"name": "Dust Kings", "colour": Color(0.98, 0.72, 0.05)},
	{"name": "Chrome Jackals", "colour": Color(0.42, 0.25, 0.95)},
]
const KINDS := ["buggy", "hauler", "rig"]
const VEHICLES := {
	"buggy": {"name": "Buggy", "price": [0, 0], "cost": 1.0, "hp": 150.0, "top": 24.0, "accel": 11.0, "damage": 8.0,
			"gap": 0.2, "cargo": 90, "turn": 0.6},
	"hauler": {"name": "Iron Hauler", "price": [500, 6], "cost": 1.5, "hp": 290.0, "top": 21.0, "accel": 8.5,
			"damage": 11.0, "gap": 0.19, "cargo": 220, "turn": 0.54},
	"rig": {"name": "War Rig", "price": [1800, 24], "cost": 2.2, "hp": 560.0, "top": 18.0, "accel": 6.5,
			"damage": 15.0, "gap": 0.17, "cargo": 480, "turn": 0.48},
}
const UPGRADES := {
	"engine": ["Engine", "Faster, and quicker off the mark"],
	"armour": ["Armour", "Takes more punishment, with plates you can see"],
	"gun": ["Gun", "Hits harder. Twin barrels from level 5"],
	"tyres": ["Tyres", "Sharper steering"],
	"cargo": ["Cargo", "Carries more scrap home"],
}

var scrap := 40
var parts := 0
var owned := {"buggy": true, "hauler": false, "rig": false}
var levels := {}
var day := FIRST_DAY
var clock := 0.0
## one per gang: {held_until (day, 0 = the gang holds it), raids, stash_scrap, stash_parts, towers (bool, destroyed)}
var garages: Array = []
## seconds since the train arrived, or -1 when there is none
var train_time := -1.0
var train_opened := [false, false, false]
var stats := {"wrecked": 0, "raids": 0, "wagons": 0, "hauled": 0, "upgrades": 0}


func _init() -> void:
	for kind: String in KINDS:
		levels[kind] = {}
		for part: String in UPGRADES:
			levels[kind][part] = 0
	for i in GANGS.size():
		garages.append({"held_until": 0, "raids": 0, "towers": [], "stash_scrap": -1, "stash_parts": 0})


# ------------------------------------------------------------------ calendar

## Weeks since the game began, starting at 0.
func week() -> int:
	return (day - 1) / 7


func day_of_week() -> int:
	return (day - 1) % 7 + 1


## Whole days until the next train; 0 while one is here.
func days_to_train() -> int:
	if train_time >= 0.0:
		return 0
	var left := 7 - day_of_week()
	return left if left > 0 else 7


func train_text() -> String:
	if train_time >= 0.0:
		return "SUPPLY TRAIN HERE  %d:%02d" % [int(TRAIN_SECONDS - train_time) / 60, int(TRAIN_SECONDS - train_time) % 60]
	var seconds := int((days_to_train() - 1) * DAY_SECONDS + DAY_SECONDS - clock)
	return "SUPPLY TRAIN IN %d:%02d" % [seconds / 60, seconds % 60]


## Moves time on. Returns the news as a list of sentences.
func advance(delta: float) -> Array[String]:
	var news: Array[String] = []
	if train_time >= 0.0:
		train_time += delta
		if train_time >= TRAIN_SECONDS:
			train_time = -1.0
			news.append("The supply train has gone. The next one comes in a week.")
	clock += delta
	while clock >= DAY_SECONDS:
		clock -= DAY_SECONDS
		day += 1
		news.append_array(_new_day())
	return news


func _new_day() -> Array[String]:
	var news: Array[String] = []
	var income := 0
	for i in garages.size():
		var garage: Dictionary = garages[i]
		if garage.held_until == 0:
			continue
		if day >= garage.held_until:
			garage.held_until = 0
			garage.towers = []
			garage.stash_scrap = -1
			news.append("The %s have taken their garage back, and dug in deeper." % GANGS[i].name)
		else:
			income += income_from(i)
	if income > 0:
		scrap += income
		news.append("Your captured garages sent %d scrap." % income)
	if day_of_week() == 7 and train_time < 0.0:
		train_time = 0.0
		train_opened = [false, false, false]
		news.append("THE SUPPLY TRAIN IS COMING IN. Get to the railway.")
	return news


# ------------------------------------------------------------------ rivals

## How tough a gang's drivers are.
func gang_tier(gang: int) -> int:
	return mini(1 + week() / 2 + int(garages[gang].raids), 14)


func is_held(gang: int) -> bool:
	return garages[gang].held_until > 0


func income_from(gang: int) -> int:
	return 15 + 10 * int(garages[gang].raids)


## What is in a gang's storeroom; filled the first time it is asked for after a restock.
func stash(gang: int) -> Dictionary:
	var garage: Dictionary = garages[gang]
	if garage.stash_scrap < 0:
		var tier := gang_tier(gang)
		garage.stash_scrap = 160 + 90 * tier
		garage.stash_parts = 4 + 2 * tier
	return garage


## Called when the storeroom has been emptied.
func raided(gang: int) -> void:
	garages[gang].raids += 1
	garages[gang].held_until = day + HOLD_DAYS
	stats.raids += 1


# ------------------------------------------------------------------ vehicles

func vehicle_stats(kind: String) -> Dictionary:
	var base: Dictionary = VEHICLES[kind]
	var l: Dictionary = levels[kind]
	return {
		"hp": base.hp * (1.0 + 0.2 * l.armour),
		"top": base.top * (1.0 + 0.045 * l.engine),
		"accel": base.accel * (1.0 + 0.08 * l.engine),
		"damage": base.damage * (1.0 + 0.16 * l.gun),
		"gap": base.gap * (0.72 if l.gun >= 5 else 1.0),
		"cargo": int(base.cargo * (1.0 + 0.25 * l.cargo)),
		"turn": base.turn * (1.0 + 0.035 * l.tyres),
		"grip": 1.0 + 0.12 * l.tyres,
	}


## [scrap, parts] for the next level, or an empty array at the top.
func upgrade_cost(kind: String, part: String) -> Array:
	var level: int = levels[kind][part]
	if level >= MAX_LEVEL:
		return []
	var scale: float = VEHICLES[kind].cost
	return [int(round(45.0 * scale * pow(1.38, level) / 5.0)) * 5, int(floor(level * scale * 0.7))]


func can_pay(cost: Array) -> bool:
	return cost.size() == 2 and scrap >= cost[0] and parts >= cost[1]


func upgrade(kind: String, part: String) -> bool:
	var cost := upgrade_cost(kind, part)
	if not owned[kind] or not can_pay(cost):
		return false
	scrap -= cost[0]
	parts -= cost[1]
	levels[kind][part] += 1
	stats.upgrades += 1
	return true


func buy(kind: String) -> bool:
	var cost: Array = VEHICLES[kind].price
	if owned[kind] or not can_pay(cost):
		return false
	scrap -= cost[0]
	parts -= cost[1]
	owned[kind] = true
	return true


## Unloads what a vehicle brought home.
func bank(load_scrap: int, load_parts: int) -> void:
	scrap += load_scrap
	parts += load_parts
	stats.hauled += load_scrap


## What to try next.
func objective() -> String:
	if stats.hauled == 0:
		return "Drive a vehicle you own out of the south gate, strip some scrap and bring it home"
	if stats.upgrades == 0:
		return "Visit Sparks at the workshop and buy an upgrade"
	if stats.wrecked == 0:
		return "Wreck a rival gang's vehicle"
	if stats.raids == 0:
		return "Raid a rival garage: knock out its gun towers, then empty the storeroom"
	if stats.wagons == 0:
		return "Crack open a wagon on the weekly supply train"
	if not owned.hauler:
		return "Buy the Iron Hauler from Sparks (500 scrap, 6 parts)"
	if not owned.rig:
		return "Build up to the War Rig (1800 scrap, 24 parts)"
	if not (is_held(0) and is_held(1) and is_held(2)):
		return "Hold all three rival garages at once"
	return "The wasteland is yours. The gangs will be back, and so will the train"


# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	return {"scrap": scrap, "parts": parts, "owned": owned.duplicate(), "levels": levels.duplicate(true), "day": day,
			"clock": snappedf(clock, 0.1), "garages": garages.duplicate(true), "train_time": snappedf(train_time, 0.1),
			"train_opened": train_opened.duplicate(), "stats": stats.duplicate()}


static func _int(value: Variant, otherwise: int, low := 0, high := 1000000000) -> int:
	if (value is float or value is int) and is_finite(value):
		return int(clampf(value, low, high))
	return otherwise


## Reads a save, ignoring anything unreadable, so a damaged file still opens.
static func from_dict(data: Variant) -> Career:
	var career := Career.new()
	if not data is Dictionary:
		return career
	career.scrap = _int(data.get("scrap"), career.scrap)
	career.parts = _int(data.get("parts"), 0)
	career.day = _int(data.get("day"), FIRST_DAY, 1)
	var seconds: Variant = data.get("clock")
	if seconds is float and is_finite(seconds):
		career.clock = clampf(seconds, 0.0, DAY_SECONDS - 0.1)
	var train: Variant = data.get("train_time")
	if (train is float or train is int) and is_finite(train) and train >= 0.0 and train < TRAIN_SECONDS:
		career.train_time = train
	var opened: Variant = data.get("train_opened")
	if opened is Array and opened.size() == 3:
		for i in 3:
			career.train_opened[i] = opened[i] == true
	var owned_: Variant = data.get("owned")
	var levels_: Variant = data.get("levels")
	for kind: String in KINDS:
		if owned_ is Dictionary:
			career.owned[kind] = kind == "buggy" or owned_.get(kind) == true
		if levels_ is Dictionary and levels_.get(kind) is Dictionary:
			for part: String in UPGRADES:
				career.levels[kind][part] = _int(levels_[kind].get(part), 0, 0, MAX_LEVEL)
	var garages_: Variant = data.get("garages")
	if garages_ is Array and garages_.size() == GANGS.size():
		for i in GANGS.size():
			if not garages_[i] is Dictionary:
				continue
			var garage: Dictionary = career.garages[i]
			garage.held_until = _int(garages_[i].get("held_until"), 0)
			garage.raids = _int(garages_[i].get("raids"), 0, 0, 100)
			garage.stash_scrap = _int(garages_[i].get("stash_scrap"), -1, -1)
			garage.stash_parts = _int(garages_[i].get("stash_parts"), 0)
			var towers: Variant = garages_[i].get("towers")
			if towers is Array:
				garage.towers = towers.slice(0, 4).map(func(v: Variant) -> bool: return v == true)
	var stats_: Variant = data.get("stats")
	if stats_ is Dictionary:
		for key: String in career.stats:
			career.stats[key] = _int(stats_.get(key), 0)
	return career
