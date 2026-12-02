class_name MainMenu
extends Control
## The title screen. To use another picture, replace assets/menu/background.png with your own.

signal continue_game
signal new_game(slot: int)
signal load_game(slot: int)
signal quit_game
signal settings_changed

const BACKGROUND := "res://assets/menu/background.png"

var page := ""
var _items: VBoxContainer
var _description: Label
var _hints: HBoxContainer
var _title: TextureRect
var _descriptions := {}
var _selected_slot := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.texture = load(BACKGROUND)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
// night falls over the picture so the words stand out: blurred a touch, drained, darkened at the edges
void fragment() {
	vec3 c = textureLod(TEXTURE, UV, 1.6).rgb * 0.4 + texture(TEXTURE, UV).rgb * 0.6;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(grey), 0.38) * vec3(0.19, 0.19, 0.25);
	vec2 d = (UV - vec2(0.5, 0.46)) * vec2(1.1, 1.25);
	c *= 1.0 - 0.72 * smoothstep(0.18, 0.75, length(d));
	c *= 1.0 - 0.45 * smoothstep(0.74, 1.0, UV.y);
	COLOR = vec4(c, 1.0);
}"""
	var material_ := ShaderMaterial.new()
	material_.shader = shader
	picture.material = material_
	add_child(picture)

	_title = TextureRect.new()
	_title.texture = load("res://assets/menu/title.png")
	_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_title.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_place(_title, 0.12, 205)

	_items = VBoxContainer.new()
	_items.add_theme_constant_override("separation", 12)
	_items.alignment = BoxContainer.ALIGNMENT_BEGIN
	_place(_items, 0.45, 380)

	_description = Ui.label("", 20, Color(0.8, 0.8, 0.8))
	_place(_description, 0.88, 30)
	_hints = HBoxContainer.new()
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	_hints.add_theme_constant_override("separation", 28)
	_place(_hints, 0.935, 28)
	show_main()


## Spans the screen's width at a height given as a fraction of the screen.
func _place(node: Control, from_top: float, height: float) -> void:
	add_child(node)
	node.anchor_left = 0.0
	node.anchor_right = 1.0
	node.anchor_top = from_top
	node.anchor_bottom = from_top
	node.offset_bottom = height


func _clear(name_: String, back_word: String) -> void:
	page = name_
	_descriptions.clear()
	_description.text = ""
	for child in _items.get_children():
		_items.remove_child(child)
		child.queue_free()
	for child in _hints.get_children():
		_hints.remove_child(child)
		child.queue_free()
	_hints.add_child(Ui.key_hint("ESC", back_word))
	_hints.add_child(Ui.key_hint("ENTER", "Select"))


func _entry(text: String, description: String, action: Callable, wide := 360.0) -> Button:
	var button := Ui.button(text, Vector2(wide, 56))
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	button.focus_entered.connect(func() -> void: _description.text = description)
	_descriptions[button] = description
	_items.add_child(button)
	return button


func _wrap_focus(first: Button) -> void:
	var buttons: Array[Button] = []
	for child in _items.get_children():
		if child is Button and not child.disabled:
			buttons.append(child)
	if buttons.size() > 1:
		buttons[0].focus_neighbor_top = buttons[0].get_path_to(buttons[-1])
		buttons[-1].focus_neighbor_bottom = buttons[-1].get_path_to(buttons[0])
	Ui.focus_later(first if first else buttons[0])


func show_main() -> void:
	_clear("main", "Quit")
	_title.visible = true
	var saved := Profile.latest() >= 0
	var carry_on := _entry("CONTINUE", "Continue The Game From Last Saved Game",
			func() -> void: continue_game.emit())
	carry_on.disabled = not saved
	carry_on.focus_mode = Control.FOCUS_ALL if saved else Control.FOCUS_NONE
	var fresh := _entry("NEW GAME", "Create Your Character And Start A New Scrapyard", _start_new)
	_entry("LOAD GAME", "Choose One Of Your Saved Games", show_load)
	_entry("OPTIONS", "Change Screen And Control Settings", show_options)
	_entry("CREDITS", "See Who Made The Models, Textures And Fonts", show_credits)
	_wrap_focus(carry_on if saved else fresh)


func _start_new() -> void:
	var slot := Profile.empty_slot()
	if slot >= 0:
		new_game.emit(slot)
		return
	_clear("overwrite", "Back")
	var first: Button = null
	for i in Profile.SLOTS:
		var button := _entry(Profile.describe(i), "Every Slot Is Full. Pick One To Replace It With A New Game",
				_confirm.bind("REPLACE THIS SAVE?", func() -> void: new_game.emit(i)), 620.0)
		if first == null:
			first = button
	_entry("BACK", "Return To The Main Menu", show_main, 620.0)
	_wrap_focus(first)


func show_load() -> void:
	_clear("load", "Back")
	_hints.add_child(Ui.key_hint("DEL", "Delete Save"))
	var first: Button = null
	for i in Profile.SLOTS:
		var used := not Profile.read(i).is_empty()
		var button := _entry(Profile.describe(i), "Load This Game" if used else "Nothing Saved Here Yet",
				func() -> void:
					if not Profile.read(i).is_empty():
						load_game.emit(i), 620.0)
		button.set_meta("slot", i)
		if first == null and used:
			first = button
	var back := _entry("BACK", "Return To The Main Menu", show_main, 620.0)
	_wrap_focus(first if first else back)


func _confirm(question: String, yes: Callable) -> void:
	_clear("confirm", "Back")
	var title := Ui.label(question, 30, Color.WHITE, Ui.heading())
	_items.add_child(title)
	_entry("YES", "This Cannot Be Undone", yes)
	var no := _entry("NO", "Return To The Main Menu", show_main)
	_wrap_focus(no)


func show_options(keep := "") -> void:
	_clear("options", "Back")
	var rows := [
		["fullscreen", "FULLSCREEN", "Fill The Whole Screen"],
		["shadows", "SHADOWS", "Turn Off For More Speed On Older Computers"],
		["smoothing", "SMOOTH EDGES", "Higher Looks Cleaner, Off Runs Faster"],
		["sensitivity", "LOOK SPEED", "How Fast The Camera Turns With The Mouse"],
		["sound", "SOUND", "Engines, Guns And Explosions"],
	]
	var chosen: Button = null
	for row: Array in rows:
		var key: String = row[0]
		var button := _entry("%s :  %s" % [row[1], _value_name(key)], row[2], _change.bind(key, 1), 460.0)
		button.set_meta("setting", key)
		if key == keep or chosen == null:
			chosen = button
	_entry("BACK", "Return To The Main Menu", show_main, 460.0)
	_wrap_focus(chosen)


func _value_name(key: String) -> String:
	var value: Variant = Profile.settings[key]
	match key:
		"smoothing": return "OFF" if value == 0 else "%dX" % value
		"sensitivity": return {0.6: "SLOW", 1.0: "NORMAL", 1.5: "FAST"}[value]
	return "ON" if value else "OFF"


func _change(key: String, step: int) -> void:
	Profile.cycle(key, step)
	settings_changed.emit()
	show_options(key)


func show_credits() -> void:
	_clear("credits", "Back")
	for line: Array in [
		["PEOPLE", "Microsoft Rocketbox Avatar Library (MIT License)"],
		["SCENERY, SKY AND TEXTURES", "Poly Haven (CC0)"],
		["FONTS", "Anton and Open Sans (SIL Open Font License)"],
		["ENGINE", "Godot Engine (MIT License)"],
	]:
		_items.add_child(Ui.label(line[0], 19, Color.WHITE, Ui.body(700)))
		_items.add_child(Ui.label(line[1], 17, Color(0.66, 0.66, 0.68)))
	var back := _entry("BACK", "Return To The Main Menu", show_main)
	_wrap_focus(back)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if page == "main":
			_confirm("QUIT TO DESKTOP?", func() -> void: quit_game.emit())
		else:
			show_main()
	elif page == "load" and event is InputEventKey and event.pressed and event.keycode == KEY_DELETE:
		if focused and focused.has_meta("slot") and not Profile.read(focused.get_meta("slot")).is_empty():
			var slot: int = focused.get_meta("slot")
			_confirm("DELETE SAVE %d?" % (slot + 1), func() -> void:
				Profile.remove(slot)
				show_load())


func _input(event: InputEvent) -> void:
	# left and right change a setting, as well as pressing it
	if page != "options" or not is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not focused.has_meta("setting"):
		return
	for pair: Array in [["ui_left", -1], ["ui_right", 1]]:
		if event.is_action_pressed(pair[0]):
			get_viewport().set_input_as_handled()
			_change(focused.get_meta("setting"), pair[1])
			return
