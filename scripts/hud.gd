class_name Hud
extends CanvasLayer
## Everything drawn over the world: money, reputation, clock, the phone's job list, a minimap, prompts, toasts,
## the receipt after a job and the summary at the end of a day.

signal continue_pressed

var game: Game
var _money: Label
var _stars: Label
var _clock: Label
var _jobs: VBoxContainer
var _prompt: Label
var _toasts: VBoxContainer
var _speed: Label
var _map: Control
var _popup: PanelContainer
var _popup_body: VBoxContainer
var _help: Label
var _shown_money := 0.0
var _jobs_key := ""


func setup(g: Game) -> void:
	game = g
	layer = 3
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# top left: the numbers
	var top := VBoxContainer.new()
	top.position = Vector2(24, 18)
	root.add_child(top)
	_money = Ui.label("$0", 44, Color(0.55, 1.0, 0.6), Ui.heading())
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(_money)
	_stars = Ui.label("", 22, Color(1.0, 0.85, 0.3))
	_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(_stars)
	_clock = Ui.label("", 20)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(_clock)
	# right: the phone
	var phone := PanelContainer.new()
	phone.add_theme_stylebox_override("panel", Ui.box(Color(0.05, 0.06, 0.08, 0.78), Color(0.7, 0.7, 0.75, 0.6), 2))
	phone.anchor_left = 1.0
	phone.anchor_right = 1.0
	phone.offset_left = -360
	phone.offset_right = -18
	phone.offset_top = 18
	root.add_child(phone)
	var phone_box := VBoxContainer.new()
	phone.add_child(phone_box)
	phone_box.add_child(Ui.label("JOBS", 18, Color(0.9, 0.9, 0.95), Ui.heading()))
	_jobs = VBoxContainer.new()
	phone_box.add_child(_jobs)
	# minimap bottom left
	_map = Control.new()
	_map.custom_minimum_size = Vector2(190, 190)
	_map.clip_contents = true
	_map.anchor_top = 1.0
	_map.anchor_bottom = 1.0
	_map.offset_left = 20
	_map.offset_top = -210
	_map.offset_right = 210
	_map.offset_bottom = -20
	_map.draw.connect(_draw_map)
	root.add_child(_map)
	# bottom centre: the prompt and speed
	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.5
	bottom.anchor_right = 0.5
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = -300
	bottom.offset_right = 300
	bottom.offset_top = -130
	bottom.offset_bottom = -20
	bottom.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bottom)
	_speed = Ui.label("", 26, Color(1, 1, 1), Ui.heading())
	bottom.add_child(_speed)
	_prompt = Ui.label("", 24, Color(1, 1, 1), Ui.body(700))
	bottom.add_child(_prompt)
	_help = Ui.label("WASD move   SHIFT run   E use   H horn   TAB pick a job   ESC menu", 14, Color(0.7, 0.7, 0.72))
	bottom.add_child(_help)
	# toasts
	_toasts = VBoxContainer.new()
	_toasts.anchor_left = 0.5
	_toasts.anchor_right = 0.5
	_toasts.offset_left = -300
	_toasts.offset_right = 300
	_toasts.offset_top = 70
	root.add_child(_toasts)
	# the pop-up card
	_popup = PanelContainer.new()
	_popup.add_theme_stylebox_override("panel", Ui.box(Color(0.04, 0.05, 0.07, 0.92), Color(0.9, 0.9, 0.95, 0.8), 2))
	_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_popup.grow_vertical = Control.GROW_DIRECTION_BOTH
	_popup.custom_minimum_size = Vector2(460, 0)
	_popup.visible = false
	_popup_body = VBoxContainer.new()
	_popup.add_child(_popup_body)
	root.add_child(_popup)
	game.toast.connect(show_toast)
	game.receipt.connect(_show_receipt)
	game.day_ended.connect(_show_day)


func show_toast(text: String, colour: Color) -> void:
	var line := Ui.label(text, 22, colour, Ui.body(700))
	_toasts.add_child(line)
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if is_instance_valid(line):
			line.queue_free())
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
		_toasts.remove_child(_toasts.get_child(0))


func _open_popup(title: String, rows: Array, tail: String) -> void:
	for child in _popup_body.get_children():
		child.queue_free()
	_popup_body.add_child(Ui.label(title, 34, Color.WHITE, Ui.heading()))
	for row: Array in rows:
		var line := HBoxContainer.new()
		var left := Ui.label(str(row[0]), 20)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var right := Ui.label(str(row[1]), 20, row[2] if row.size() > 2 else Color.WHITE, Ui.body(700))
		right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(left)
		line.add_child(right)
		_popup_body.add_child(line)
	var button := Ui.button(tail, Vector2(300, 50))
	button.pressed.connect(_close_popup)
	_popup_body.add_child(button)
	_popup.visible = true
	game.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Ui.focus_later(button)


func _close_popup() -> void:
	_popup.visible = false
	game.input_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	continue_pressed.emit()


func _show_receipt(d: Dictionary) -> void:
	var green := Color(0.55, 1.0, 0.6)
	_open_popup("JOB DONE", [
		[str(d.get("customer", "")) + "  -  " + str(d.get("address", "")), ""],
		["Work", "$%d" % int(d.get("base", 0))],
		["Quality", "x%.2f" % float(d.get("quality", 1.0))],
		["Speed", "x%.2f" % float(d.get("speed", 1.0))],
		["Water damage", "x%.2f" % float(d.get("damage", 1.0))],
		["Urgent bonus", "x%.2f" % float(d.get("urgent", 1.0))],
		["PAID", "$%d" % int(d.get("total", 0)), green],
		["Reputation", "+%.1f" % float(d.get("rep", 0.0)), Color(1.0, 0.85, 0.3)],
	], "CONTINUE")


func _show_day(d: Dictionary) -> void:
	_open_popup("DAY %d OVER" % int(d.get("day", 1)), [
		["Jobs done so far", str(d.get("done", 0))],
		["Total earned", "$%d" % int(d.get("earned", 0))],
		["In the bank", "$%d" % int(d.get("money", 0)), Color(0.55, 1.0, 0.6)],
		["Reputation", "%.0f / 100" % float(d.get("rep", 0.0)), Color(1.0, 0.85, 0.3)],
		["Tip", "Visit the hardware store for better tools and vans"],
	], "NEXT DAY")


func _process(_delta: float) -> void:
	if game == null or game.avatars.is_empty():
		return
	var biz := game.biz
	_shown_money = lerpf(_shown_money, float(biz.money), 0.15)
	_money.text = "$%d" % int(round(_shown_money))
	var full := int(floor(biz.stars()))
	_stars.text = "★".repeat(full) + "☆".repeat(5 - full) + "   LEVEL %d" % (biz.level() + 1)
	_clock.text = "DAY %d   %s" % [biz.day, biz.clock_text()]
	var p := game.prompt()
	_prompt.text = "" if p.is_empty() else "[E]  " + str(p.text)
	_prompt.modulate = Color.WHITE if p.is_empty() or p.enabled else Color(0.6, 0.6, 0.6)
	_speed.text = "%d km/h" % int(absf(float(game.van.speed)) * 3.6) if int(game.van.driver) == game.me else ""
	var key := "%d|%d" % [biz.jobs.size(), game.waypoint]
	for job: Dictionary in biz.jobs:
		key += "|%d%d%s" % [job.id, (job.faults as Array).filter(func(f: Dictionary) -> bool: return f.state != "fixed").size(), "u" if job.urgent else ""]
	if key != _jobs_key:
		_jobs_key = key
		_rebuild_jobs()
	_map.queue_redraw()


func _rebuild_jobs() -> void:
	for child in _jobs.get_children():
		child.queue_free()
	var index := 1
	for job: Dictionary in game.biz.jobs:
		var addr: Dictionary = game.city.addresses[int(job.address)]
		var mark := "> " if int(job.id) == game.waypoint else "   "
		var text := "%s%s - %s%s" % [mark, game.biz.customer_name(job), addr.name, "  !" if job.urgent else ""]
		var row := Ui.label(text, 16, Color(1.0, 0.6, 0.5) if job.urgent else Color(0.9, 0.9, 0.9))
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_jobs.add_child(row)
		var pay := Ui.label("      %d fault%s   about $%d" % [(job.faults as Array).size(), "" if (job.faults as Array).size() == 1 else "s", int(game.biz.quote(job).total)], 13, Color(0.6, 0.65, 0.7))
		pay.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_jobs.add_child(pay)
		index += 1
	if game.biz.jobs.is_empty():
		_jobs.add_child(Ui.label("No calls yet...", 16))


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and not game.input_locked:
		var ids: Array = game.biz.jobs.map(func(j: Dictionary) -> int: return int(j.id))
		if ids.is_empty():
			game.waypoint = 0
		else:
			var at := ids.find(game.waypoint)
			game.waypoint = int(ids[(at + 1) % ids.size()]) if at >= 0 or game.waypoint == 0 else int(ids[0])
		get_viewport().set_input_as_handled()


func _draw_map() -> void:
	var size_: Vector2 = _map.size
	_map.draw_rect(Rect2(Vector2.ZERO, size_), Color(0.05, 0.07, 0.08, 0.7))
	_map.draw_rect(Rect2(Vector2.ZERO, size_), Color(0.8, 0.8, 0.85, 0.6), false, 2.0)
	var me_pos := game.me_avatar().pos if game.avatars.has(game.me) else Vector3.ZERO
	if game.me_avatar().room != 0:
		return
	var focus := Vector2(game.van.pos.x, game.van.pos.z) if game.me_avatar().seat >= 0 else Vector2(me_pos.x, me_pos.z)
	var scale_ := 0.9
	var to_map := func(p: Vector3) -> Vector2:
		return size_ * 0.5 + (Vector2(p.x, p.z) - focus) * scale_
	var half := City.extent()
	# the street grid
	for k in range(-City.HALF - 1, City.HALF + 1):
		var s := City.street_at(k)
		var a: Vector2 = to_map.call(Vector3(-half, 0, s))
		var b: Vector2 = to_map.call(Vector3(half, 0, s))
		_map.draw_line(a, b, Color(0.4, 0.4, 0.45, 0.8), 3.0)
		a = to_map.call(Vector3(s, 0, -half))
		b = to_map.call(Vector3(s, 0, half))
		_map.draw_line(a, b, Color(0.4, 0.4, 0.45, 0.8), 3.0)
	var inside := func(p: Vector2) -> Vector2:
		return Vector2(clampf(p.x, 8, size_.x - 8), clampf(p.y, 8, size_.y - 8))
	for job: Dictionary in game.biz.jobs:
		var door: Vector3 = (game.city.addresses[int(job.address)] as Dictionary).door
		var p: Vector2 = inside.call(to_map.call(door))
		var chosen := int(job.id) == game.waypoint
		_map.draw_circle(p, 6.0 if chosen else 4.0, Color(1.0, 0.35, 0.3) if job.urgent else Color(1.0, 0.85, 0.2))
		if chosen:
			_map.draw_arc(p, 9.0, 0.0, TAU, 16, Color.WHITE, 2.0)
	_map.draw_circle(inside.call(to_map.call(game.city.shop_door)), 4.0, Color(0.4, 0.8, 1.0))
	_map.draw_circle(inside.call(to_map.call(game.city.depot_door)), 4.0, Color(0.5, 1.0, 0.5))
	for id: int in game.avatars:
		var a: Game.Avatar = game.avatars[id]
		if a.room == 0 and a.seat < 0:
			_map.draw_circle(inside.call(to_map.call(a.pos)), 4.0, Color.WHITE if id == game.me else Color(0.6, 0.8, 1.0))
	var v: Vector2 = to_map.call(game.van.pos)
	_map.draw_rect(Rect2(v - Vector2(4, 4), Vector2(8, 8)), Color(0.9, 0.9, 0.9))
