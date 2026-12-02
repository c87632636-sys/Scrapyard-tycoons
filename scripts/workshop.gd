class_name Workshop
extends Control
## Sparks' bench: spend scrap and parts on upgrades, or buy a bigger vehicle.

signal closed
signal changed          # something was bought, so the yard should rebuild its vehicles

var career: Career
var sfx: Sfx
var kind := "buggy"

var _stuff: Label
var _tabs: HBoxContainer
var _stats: VBoxContainer
var _rows: VBoxContainer
var _note: Label


func setup(career_: Career, sfx_: Sfx) -> void:
	career = career_
	sfx = sfx_


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.03, 0.82)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 10)
	add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -330
	panel.offset_right = 330
	panel.offset_top = 22
	panel.offset_bottom = -22
	panel.add_child(Ui.label("SPARKS' WORKSHOP", 52, Color.WHITE, Ui.heading()))
	_stuff = Ui.label("", 26, Color(1.0, 0.8, 0.42), Ui.heading())
	panel.add_child(_stuff)
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override("separation", 10)
	panel.add_child(_tabs)
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 3)
	panel.add_child(_stats)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 7)
	panel.add_child(_rows)
	_note = Ui.label("", 18, Color(0.95, 0.75, 0.5))
	panel.add_child(_note)
	var back := Ui.button("BACK TO THE YARD", Vector2(360, 50))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.name = "Back"
	back.pressed.connect(closed.emit)
	panel.add_child(back)
	_refresh("")


func _refresh(focus_name: String) -> void:
	_stuff.text = "SCRAP %d      PARTS %d" % [career.scrap, career.parts]
	for box: Control in [_tabs, _stats, _rows]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var chosen: Control = null
	for k: String in Career.KINDS:
		var tab := Ui.button(String(Career.VEHICLES[k].name).to_upper(), Vector2(190, 46), 18)
		tab.name = "Tab_" + k
		if k == kind:
			tab.add_theme_color_override("font_color", Color(1.0, 0.8, 0.42))
		tab.pressed.connect(func() -> void:
			kind = k
			_note.text = ""
			_refresh("Tab_" + k))
		_tabs.add_child(tab)
		if "Tab_" + k == focus_name:
			chosen = tab
	var stats := career.vehicle_stats(kind)
	for row: Array in [["ARMOUR", stats.hp, 900.0, "%d HP" % stats.hp], ["SPEED", stats.top, 40.0, "%d MPH" % (stats.top * 2.237)],
			["GUN", stats.damage, 30.0, "%d DAMAGE" % stats.damage], ["CARGO", stats.cargo, 900.0, "%d SCRAP" % stats.cargo]]:
		_stats.add_child(_stat(row[0], row[1], row[2], row[3]))
	if not career.owned[kind]:
		var price: Array = Career.VEHICLES[kind].price
		var buy := Ui.button("BUY THE %s   -   %d SCRAP, %d PARTS" % [String(Career.VEHICLES[kind].name).to_upper(), price[0], price[1]],
				Vector2(620, 54))
		buy.name = "Buy"
		buy.disabled = not career.can_pay(price)
		buy.pressed.connect(func() -> void:
			if career.buy(kind):
				_done("The %s is yours. It is parked in the yard." % Career.VEHICLES[kind].name, "Tab_" + kind))
		_rows.add_child(buy)
		if buy.disabled:
			_note.text = "Not enough yet. Strip scrap in the wasteland and raid the gangs."
	else:
		for part: String in Career.UPGRADES:
			var cost := career.upgrade_cost(kind, part)
			var level: int = career.levels[kind][part]
			var text := "%s   LEVEL %d / %d   -   " % [String(Career.UPGRADES[part][0]).to_upper(), level, Career.MAX_LEVEL]
			text += "MAXED" if cost.is_empty() else "%d SCRAP, %d PARTS" % cost
			var button := Ui.button(text, Vector2(620, 50), 19)
			button.name = "Up_" + part
			button.tooltip_text = Career.UPGRADES[part][1]
			button.disabled = cost.is_empty() or not career.can_pay(cost)
			button.focus_entered.connect(func() -> void: _note.text = Career.UPGRADES[part][1])
			button.pressed.connect(func() -> void:
				if career.upgrade(kind, part):
					_done("%s upgraded." % Career.UPGRADES[part][0], "Up_" + part))
			_rows.add_child(button)
			if "Up_" + part == focus_name:
				chosen = button
	if chosen == null:
		for child in _tabs.get_children():
			if child.name == "Tab_" + kind:
				chosen = child
	Ui.focus_later(chosen)


func _done(words: String, focus_name: String) -> void:
	if sfx:
		sfx.play("buy", 1.0, 1.0)
	changed.emit()
	_refresh(focus_name)
	_note.text = words


func _stat(name_: String, value: float, most: float, words: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var label := Ui.label(name_, 16, Color.WHITE, Ui.body(700))
	label.custom_minimum_size.x = 90
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = most
	bar.value = value
	bar.custom_minimum_size = Vector2(380, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var back := Ui.box(Color(0.04, 0.04, 0.045, 0.75), Color(0.8, 0.8, 0.8, 0.5), 1)
	back.set_content_margin_all(0)
	var fill := Ui.box(Color(0.93, 0.66, 0.14), Color(0.93, 0.66, 0.14), 0)
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	var text := Ui.label(words, 16, Color(0.85, 0.85, 0.85))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(text)
	return row


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		closed.emit()
