class_name Looks
extends RefCounted
## What a person looks like. A look is a plain Dictionary so it can go straight into a save file.

const CLOTH := ["", "#17181b", "#3a3d42", "#8b8d90", "#d8d4ca", "#1597d4", "#1c4f8c", "#b52a1e", "#d86b12",
	"#e0b016", "#4c6b2c", "#8a7350", "#4a3526", "#5a2a6e", "#14806f"]
const GEAR := ["#17181b", "#3a3d42", "#8b8d90", "#d8d4ca", "#1c4f8c", "#b52a1e", "#d86b12", "#e0b016",
	"#4c6b2c", "#8a7350", "#4a3526", "#5a2a6e"]

## Outfits in the order they are offered: id, name on screen.
const OUTFITS := {
	"male": [["Male_Adult_17b", "Street hoodie"], ["Male_Adult_17", "Sports hoodie"], ["Male_Adult_04", "Leather jacket"],
		["Male_Adult_05", "Scavenger vest"], ["Male_Adult_12", "Denim jacket"], ["Male_Adult_11", "Black shirt"],
		["Male_Adult_20", "Brown hoodie"], ["Male_Adult_18", "Grey hoodie"], ["Delivery_Male_01", "Flannel shirt"],
		["Wood_Male_01", "Work shirt"], ["Gardener_Male_01", "Boiler suit"], ["Male_Adult_01", "Polo and shorts"]],
	"female": [["Female_Adult_04", "Biker jacket"], ["Female_Adult_12", "Zip hoodie"], ["Female_Adult_07", "Belted jacket"],
		["Female_Adult_08", "Graphic tee"], ["Female_Adult_13", "Waistcoat"]],
}
## The faces: one per person in the library, bar one whose head only fits under its own hood.
const FACES := {
	"male": ["Male_Adult_11", "Male_Adult_17", "Male_Adult_04", "Male_Adult_05", "Male_Adult_12", "Male_Adult_20",
		"Delivery_Male_01", "Wood_Male_01", "Male_Adult_01"],
	"female": ["Female_Adult_04", "Female_Adult_12", "Female_Adult_07", "Female_Adult_08", "Female_Adult_13"],
}

## Faces that come with their own headwear, or too much hair to fit any under.
const OWN_HEADWEAR := ["Male_Adult_17", "Male_Adult_04", "Delivery_Male_01", "Wood_Male_01"]

const CHOICES := {
	"sex": ["male", "female"],
	"mask": ["none", "bandana"],
	"hat": ["none", "cap", "beanie"],
	"eyewear": ["none", "shades", "goggles"],
	"bag": ["strap bag", "none"],
	"overalls": ["none", "bib"],
}

const NAMES := {
	"sex": "Body", "face": "Face", "height": "Height", "build": "Build", "outfit": "Outfit",
	"top_colour": "Top colour", "legs_colour": "Trouser colour", "shoes_colour": "Footwear colour",
	"mask": "Face mask", "mask_colour": "Mask colour", "hat": "Headwear", "hat_colour": "Headwear colour",
	"eyewear": "Eyewear", "bag": "Bag", "overalls": "Overalls",
}

## [page title, option keys, camera shot]
const PAGES := [
	["BODY", ["sex", "height", "build"], "full"],
	["FACE", ["face"], "face"],
	["OUTFIT", ["outfit", "top_colour", "legs_colour", "shoes_colour"], "full"],
	["GEAR", ["mask", "mask_colour", "hat", "hat_colour", "eyewear", "bag", "overalls"], "bust"],
]

const SLIDERS := {"height": [0.93, 1.07], "build": [0.92, 1.12]}

static var _cast := {}


## What is known about each person in the library, plus the recoloured variants.
static func cast() -> Dictionary:
	if _cast.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/humans/cast.json"))
		for id: String in data:
			data[id].model = id
			data[id].texture = id
		# this cheek sample landed on beard, so go by the hands
		data.Delivery_Male_01.skin = data.Delivery_Male_01.body_skin
		# the sports hoodie with its pale panels dyed charcoal
		var street: Dictionary = data.Male_Adult_17.duplicate(true)
		street.texture = "Male_Adult_17b"
		street.mean.top = 0.026
		data.Male_Adult_17b = street
		_cast = data
	return _cast


static func standard() -> Dictionary:
	return {
		"sex": "male", "face": "Male_Adult_11", "outfit": "Male_Adult_17b", "height": 1.0, "build": 1.0,
		"top_colour": "", "legs_colour": "#3a3d42", "shoes_colour": "", "mask": "none",
		"mask_colour": "#17181b", "hat": "none", "hat_colour": "#17181b", "eyewear": "none",
		"bag": "strap bag", "overalls": "none",
	}


## The values a choice can take for this look.
static func options(key: String, look: Dictionary) -> Array:
	if key == "face":
		return FACES[look.sex]
	if key == "outfit":
		return OUTFITS[look.sex].map(func(row: Array) -> String: return row[0])
	return CHOICES[key]


static func label(key: String, look: Dictionary) -> String:
	if key == "face":
		return "FACE %d OF %d" % [FACES[look.sex].find(look.face) + 1, FACES[look.sex].size()]
	if key == "outfit":
		for row: Array in OUTFITS[look.sex]:
			if row[0] == look.outfit:
				return String(row[1]).to_upper()
	return String(look[key]).to_upper()


## Fills gaps and replaces anything unreadable, so old or hand-edited saves still load.
static func clean(raw: Variant) -> Dictionary:
	var look := standard()
	if not raw is Dictionary:
		return look
	if raw.get("sex") is String and raw.sex in CHOICES.sex:
		look.sex = raw.sex
	for key: String in ["face", "outfit"]:
		var list := options(key, look)
		look[key] = raw[key] if raw.get(key) is String and raw[key] in list else (look[key] if look[key] in list else list[0])
	for key: String in look:
		if not raw.has(key) or key in ["sex", "face", "outfit"]:
			continue
		var value: Variant = raw[key]
		if SLIDERS.has(key):
			if (value is float or value is int) and is_finite(value):
				look[key] = clampf(float(value), SLIDERS[key][0], SLIDERS[key][1])
		elif CHOICES.has(key):
			if value is String and value in CHOICES[key]:
				look[key] = value
		elif value is String and (Color.html_is_valid(value) or (value == "" and key in ["top_colour", "legs_colour", "shoes_colour"])):
			look[key] = value
	if look.face in OWN_HEADWEAR:
		look.hat = "none"
	return look


static func palette(key: String) -> Array:
	return GEAR if key in ["mask_colour", "hat_colour"] else CLOTH


## A stranger. Most wear their clothes as they come, and few wear gear.
static func random(rng: RandomNumberGenerator, sex := "") -> Dictionary:
	var look := standard()
	look.sex = sex if sex != "" else ("female" if rng.randf() < 0.35 else "male")
	for key: String in ["face", "outfit"]:
		var list := options(key, look)
		look[key] = list[rng.randi() % list.size()]
	for key: String in SLIDERS:
		look[key] = lerpf(SLIDERS[key][0], SLIDERS[key][1], rng.randf_range(0.25, 0.75))
	var worn := ["#17181b", "#3a3d42", "#4a3526", "#4c6b2c", "#8a7350", "#1c4f8c"]
	for key: String in ["top_colour", "legs_colour", "shoes_colour"]:
		look[key] = worn[rng.randi() % worn.size()] if rng.randf() < 0.25 else ""
	look.mask = "bandana" if rng.randf() < 0.15 else "none"
	look.hat = "none"
	look.eyewear = ["shades", "goggles"][rng.randi() % 2] if rng.randf() < 0.15 else "none"
	look.bag = "strap bag" if rng.randf() < 0.25 else "none"
	for key: String in ["mask_colour", "hat_colour"]:
		look[key] = GEAR[rng.randi() % GEAR.size()]
	return look
