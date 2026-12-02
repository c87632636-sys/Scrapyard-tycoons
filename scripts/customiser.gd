class_name Customiser
extends Control
## "Create your character": options on the left, the character turning on the right.

signal done(look: Dictionary)
signal cancelled

var look: Dictionary
var stage: Stage
var person: Person
var page := 0
var turn := 0.25

var _rows: VBoxContainer
var _tabs: Array[Button] = []
var _scroll: ScrollContainer
var _wait := -1.0
var _dragging := false
var _rng := RandomNumberGenerator.new()
var _confirm_text := "START GAME"


func setup(stage_: Stage, start: Dictionary, confirm_text := "START GAME") -> void:
	stage = stage_
	look = Looks.clean(start)
	_confirm_text = confirm_text


func _ready() -> void:
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	person = Person.new()
	stage.add_child(person)
	_rebuild()

	var panel := PanelContainer.new()
	var style := Ui.box(Color(0.035, 0.037, 0.043, 0.9), Color(0.5, 0.5, 0.52, 0.35), 1)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.anchor_bottom = 1.0
	panel.offset_left = 28
	panel.offset_top = 28
	panel.offset_right = 668
	panel.offset_bottom = -28
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(Ui.label("CREATE YOUR CHARACTER", 40, Color.WHITE, Ui.heading()))

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	for i in Looks.PAGES.size():
		var tab := Ui.button(Looks.PAGES[i][0], Vector2(112, 40), 17)
		tab.pressed.connect(show_page.bind(i))
		tabs.add_child(tab)
		_tabs.append(tab)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 10)
	_scroll.add_child(_rows)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	var back := Ui.button("BACK", Vector2(150, 50), 18)
	back.pressed.connect(func() -> void: cancelled.emit())
	actions.add_child(back)
	var random := Ui.button("RANDOMISE", Vector2(180, 50), 18)
	random.pressed.connect(randomise)
	actions.add_child(random)
	var start := Ui.button(_confirm_text, Vector2(220, 50), 19)
	start.add_theme_stylebox_override("normal", Ui.box(Color(0.9, 0.9, 0.9, 0.12), Color(0.8, 0.8, 0.8, 0.5), 1))
	start.add_theme_color_override("font_color", Color.WHITE)
	start.pressed.connect(finish)
	actions.add_child(start)

	var help := Ui.label("Drag with the mouse, or press Q and E, to turn your character", 17)
	add_child(help)
	help.anchor_left = 0.5
	help.anchor_right = 1.0
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_top = -52
	show_page(0, true)


func _exit_tree() -> void:
	if is_instance_valid(person):
		person.queue_free()


func finish() -> void:
	done.emit(look.duplicate())


func randomise() -> void:
	look = Looks.random(_rng)
	show_page(page)
	_rebuild()


func show_page(index: int, snap := false) -> void:
	page = index
	for i in _tabs.size():
		var lit := i == index
		_tabs[i].add_theme_color_override("font_color", Color.WHITE if lit else Color(0.55, 0.55, 0.57))
		_tabs[i].add_theme_stylebox_override("normal", Ui.box(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), 0)
				if lit else StyleBoxEmpty.new())
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for key: String in Looks.PAGES[index][1]:
		if _applies(key):
			_add_row(key)
	_scroll.scroll_vertical = 0
	_frame(snap)
	if get_viewport().gui_get_focus_owner() == null or not _tabs.has(get_viewport().gui_get_focus_owner()):
		Ui.focus_later(_tabs[index])


## Options that would do nothing with the current gear are left out.
func _applies(key: String) -> bool:
	match key:
		"mask_colour": return look.mask != "none"
		"hat": return not look.face in Looks.OWN_HEADWEAR
		"hat_colour": return look.hat != "none"
	return true


func _add_row(key: String) -> void:
	var row := HBoxContainer.new()
	row.name = key
	row.add_theme_constant_override("separation", 8)
	var title := Ui.label(Looks.NAMES[key], 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size.x = 190
	row.add_child(title)
	if Looks.SLIDERS.has(key):
		var slider := HSlider.new()
		slider.min_value = Looks.SLIDERS[key][0]
		slider.max_value = Looks.SLIDERS[key][1]
		slider.step = (slider.max_value - slider.min_value) / 20.0
		slider.value = look[key]
		slider.custom_minimum_size = Vector2(370, 36)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(func(value: float) -> void:
			look[key] = value
			_changed(key))
		row.add_child(slider)
	elif Looks.CHOICES.has(key) or key in ["face", "outfit"]:
		var value := Ui.label(Looks.label(key, look), 18, Color.WHITE)
		value.custom_minimum_size.x = 254
		for step: int in [-1, 1]:
			var arrow := Ui.button("<" if step < 0 else ">", Vector2(50, 36), 20)
			arrow.name = "less" if step < 0 else "more"
			arrow.pressed.connect(func() -> void:
				_cycle(key, step)
				if is_instance_valid(value):
					value.text = Looks.label(key, look))
			row.add_child(arrow)
			if step < 0:
				row.add_child(value)
	else:
		var swatches := HFlowContainer.new()
		swatches.custom_minimum_size.x = 380
		swatches.add_theme_constant_override("h_separation", 6)
		swatches.add_theme_constant_override("v_separation", 6)
		for html: String in Looks.palette(key):
			var swatch := Button.new()
			swatch.custom_minimum_size = Vector2(40, 32)
			swatch.set_meta("colour", html)
			_style_swatch(swatch, html, look[key] == html)
			swatch.pressed.connect(func() -> void:
				look[key] = html
				for other: Button in swatches.get_children():
					_style_swatch(other, other.get_meta("colour"), other == swatch)
				_changed(key))
			swatches.add_child(swatch)
		row.add_child(swatches)
	_rows.add_child(row)


func _style_swatch(swatch: Button, html: String, chosen: bool) -> void:
	# the empty colour keeps the clothes as they were photographed
	var colour := Color.html(html) if html != "" else Color(0.12, 0.12, 0.13)
	swatch.text = "" if html != "" else "AS IS"
	swatch.add_theme_font_size_override("font_size", 10)
	var normal := Ui.box(colour, Color.WHITE if chosen else Color(0.45, 0.45, 0.47, 0.6), 3 if chosen else 1)
	normal.set_content_margin_all(2)
	for state: String in ["normal", "hover", "pressed"]:
		swatch.add_theme_stylebox_override(state, normal)
	swatch.add_theme_stylebox_override("focus", Ui.box(Color(0, 0, 0, 0), Color(1, 0.85, 0.35), 2))


func _cycle(key: String, step: int) -> void:
	var list := Looks.options(key, look)
	look[key] = list[posmod(list.find(look[key]) + step, list.size())]
	_changed(key)


func _changed(key: String) -> void:
	if key in ["sex", "face"]:
		# each body has its own faces and outfits, and some faces already wear a hat
		look = Looks.clean(look)
	# some options appear or vanish with others
	if key in ["face", "mask", "hat"]:
		var focused := get_viewport().gui_get_focus_owner()
		var path_ := ""
		if focused and _rows.is_ancestor_of(focused):
			path_ = "%s/%s" % [key, focused.name]
		var scrolled := _scroll.scroll_vertical
		show_page(page)
		_scroll.set_deferred("scroll_vertical", scrolled)
		var again := _rows.get_node_or_null(path_) if path_ != "" else null
		if again:
			Ui.focus_later(again)
	_wait = 0.12


func _rebuild() -> void:
	_wait = -1.0
	person.build(look)
	person.rotation.y = turn


func _frame(snap := false) -> void:
	if person.skeleton:
		stage.frame(person, Looks.PAGES[page][2], snap)
		# slide the view sideways so the character stands clear of the panel
		stage.shift = 0.21


func _process(delta: float) -> void:
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_rebuild()
			_frame()
	var spin := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	spin += Input.get_joy_axis(0, JOY_AXIS_RIGHT_X) if absf(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)) > 0.25 else 0.0
	if spin != 0.0:
		turn = wrapf(turn + spin * delta * 2.2, -PI, PI)
		person.rotation.y = turn


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		turn = wrapf(turn + event.relative.x * 0.009, -PI, PI)
		person.rotation.y = turn


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
