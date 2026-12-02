class_name Profile
extends RefCounted
## Save slots and settings. Saves are written to a temporary file first, so a crash can't corrupt one.

const SLOTS := 3
const SETTING_CHOICES := {
	"fullscreen": [true, false],
	"shadows": [true, false],
	"smoothing": [4, 2, 0],
	"sensitivity": [0.6, 1.0, 1.5],
	"sound": [true, false],
}

static var folder := "user://"
static var settings := {"fullscreen": true, "shadows": true, "smoothing": 2, "sensitivity": 1.0, "sound": true}


static func path(slot: int) -> String:
	return folder.path_join("save_%d.json" % slot)


## The save in a slot, or an empty Dictionary if there is none that can be read.
static func read(slot: int) -> Dictionary:
	var data: Variant = _load(path(slot))
	if data is Dictionary and data.get("look") is Dictionary:
		return data
	return {}


static func write(slot: int, data: Dictionary) -> bool:
	data["saved"] = Time.get_unix_time_from_system()
	return _store(path(slot), data)


static func remove(slot: int) -> void:
	if FileAccess.file_exists(path(slot)):
		DirAccess.remove_absolute(path(slot))


## The most recently saved slot, or -1.
static func latest() -> int:
	var best := -1
	var newest := -INF
	for slot in SLOTS:
		var data := read(slot)
		if not data.is_empty() and float(data.get("saved", 0.0)) > newest:
			newest = float(data.get("saved", 0.0))
			best = slot
	return best


static func empty_slot() -> int:
	for slot in SLOTS:
		if read(slot).is_empty():
			return slot
	return -1


static func describe(slot: int) -> String:
	var data := read(slot)
	if data.is_empty():
		return "SLOT %d   -   EMPTY" % (slot + 1)
	var offset: int = int(Time.get_time_zone_from_system().bias) * 60
	var when := Time.get_datetime_dict_from_unix_time(int(data.get("saved", 0.0)) + offset)
	var career := Career.from_dict(data.get("career"))
	return "SLOT %d   -   WEEK %d DAY %d   -   %d SCRAP   -   %02d/%02d/%d  %02d:%02d" % [slot + 1, career.week() + 1,
			career.day_of_week(), career.scrap, when.day, when.month, when.year, when.hour, when.minute]


static func load_settings() -> void:
	var data: Variant = _load(folder.path_join("settings.json"))
	if not data is Dictionary:
		return
	for key: String in SETTING_CHOICES:
		for choice: Variant in SETTING_CHOICES[key]:
			if data.has(key) and typeof(data[key]) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT] and float(data[key]) == float(choice):
				settings[key] = choice


static func save_settings() -> void:
	_store(folder.path_join("settings.json"), settings)


static func cycle(key: String, step: int) -> void:
	var choices: Array = SETTING_CHOICES[key]
	settings[key] = choices[posmod(choices.find(settings[key]) + step, choices.size())]
	save_settings()


static func _load(file_path: String) -> Variant:
	if not FileAccess.file_exists(file_path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK:
		return null
	return json.data


static func _store(file_path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(file_path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return DirAccess.rename_absolute(file_path + ".tmp", file_path) == OK
