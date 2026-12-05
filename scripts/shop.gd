class_name Shop
extends CanvasLayer
## The hardware store: spend the day's money on better tools and vans.

signal closed

var game: Game
var _list: VBoxContainer
var _money: Label


func setup(g: Game) -> void:
	game = g
	layer = 6
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 40)
	scroll.offset_left = 140
	scroll.offset_right = -140
	dim.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	column.add_child(Ui.label("HARDWARE STORE", 48, Color.WHITE, Ui.heading()))
	_money = Ui.label("", 28, Color(0.55, 1.0, 0.6), Ui.heading())
	column.add_child(_money)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	column.add_child(_list)
	game.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fill()


func _fill() -> void:
	for child in _list.get_children():
		child.queue_free()
	var biz := game.biz
	_money.text = "$%d" % biz.money
	_list.add_child(Ui.label("TOOLS", 22, Color(0.8, 0.8, 0.9), Ui.heading()))
	var first: Button
	for key: String in Biz.TOOLS:
		var b := _row("tool", key, Biz.TOOLS[key], biz.tool_level(key))
		first = first if first else b
	_list.add_child(Ui.label("VAN", 22, Color(0.8, 0.8, 0.9), Ui.heading()))
	for key: String in Biz.VAN_PARTS:
		_row("van", key, Biz.VAN_PARTS[key], int(biz.van_parts[key]))
	_list.add_child(Ui.label("VEHICLES", 22, Color(0.8, 0.8, 0.9), Ui.heading()))
	for kind: String in VanModel.KIND_ORDER:
		var info: Dictionary = VanModel.KINDS[kind]
		var owned: bool = kind in biz.owned_vans
		var current := kind == biz.van_kind
		var text := "%s   (top speed %d km/h, %d seats)   %s" % [info.name, int(info.top * 3.6), int(info.seats), "DRIVING" if current else ("OWNED - DRIVE" if owned else "$%d" % int(info.cost))]
		var button := Ui.button(text, Vector2(0, 46), 18)
		button.disabled = current or (not owned and biz.money < int(info.cost))
		button.pressed.connect(func() -> void:
			game.ask("buyvan", {"kind": kind})
			_refresh_later())
		_list.add_child(button)
	var back := Ui.button("LEAVE THE STORE", Vector2(300, 52))
	back.pressed.connect(_close)
	_list.add_child(back)
	Ui.focus_later(first if first else back)


func _row(kind: String, key: String, info: Dictionary, level_now: int) -> Button:
	var cost := game.biz.upgrade_cost(kind, key)
	var pips := "●".repeat(level_now) + "○".repeat(Biz.MAX_LEVEL - level_now)
	var text := "%s  %s   %s   %s" % [info.name, pips, info.note, "MAXED" if cost < 0 else "$%d" % cost]
	var button := Ui.button(text, Vector2(0, 46), 18)
	button.disabled = cost < 0 or game.biz.money < cost
	button.pressed.connect(func() -> void:
		game.ask("buyup", {"kind": kind, "key": key})
		_refresh_later())
	_list.add_child(button)
	return button


func _refresh_later() -> void:
	# a client waits for the host's state to arrive; the host's answer is immediate
	get_tree().create_timer(0.7).timeout.connect(func() -> void:
		if is_inside_tree():
			_fill())
	_fill()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	game.input_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()
