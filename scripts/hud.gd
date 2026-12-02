class_name Hud
extends CanvasLayer
## What is written over the game: money, the calendar, news, the aim, health and the map.

var wasteland: Node           # set when there is a map, an aim and enemies to draw
var overlay: Control

var _money: Label
var _clock: Label
var _goal: Label
var _news: VBoxContainer
var _prompt: HBoxContainer
var _prompt_shown := ""
var _bars: VBoxContainer
var _health: ProgressBar
var _health_name: Label
var _cargo: ProgressBar
var _cargo_name: Label
var _banner: Label
var _sub: Label
var _banner_left := 0.0
var _hurt: ColorRect
var _speed: Label


func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_hurt = ColorRect.new()
	_hurt.color = Color(0.8, 0.05, 0.0, 0.0)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)
	_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_draw_overlay)

	var left := VBoxContainer.new()
	left.position = Vector2(24, 16)
	left.add_theme_constant_override("separation", 2)
	root.add_child(left)
	_money = _left(Ui.label("", 30, Color(1.0, 0.8, 0.42), Ui.heading()))
	left.add_child(_money)
	_goal = _left(Ui.label("", 17, Color(0.95, 0.93, 0.88)))
	_goal.custom_minimum_size.x = 430
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_goal)

	_clock = Ui.label("", 24, Color.WHITE, Ui.heading())
	root.add_child(_clock)
	_span(_clock, 0.0, 16.0, 34.0)
	_news = VBoxContainer.new()
	_news.add_theme_constant_override("separation", 4)
	root.add_child(_news)
	_span(_news, 0.0, 58.0, 120.0)

	_banner = Ui.label("", 62, Color.WHITE, Ui.heading())
	root.add_child(_banner)
	_span(_banner, 0.3, 0.0, 80.0)
	_sub = Ui.label("", 22, Color(0.95, 0.9, 0.82))
	root.add_child(_sub)
	_span(_sub, 0.3, 88.0, 30.0)

	_prompt = HBoxContainer.new()
	_prompt.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt.add_theme_constant_override("separation", 28)
	root.add_child(_prompt)
	_span(_prompt, 0.9, 0.0, 32.0)

	_bars = VBoxContainer.new()
	_bars.add_theme_constant_override("separation", 3)
	root.add_child(_bars)
	_bars.anchor_top = 1.0
	_bars.anchor_bottom = 1.0
	_bars.offset_left = 24
	_bars.offset_right = 344
	_bars.offset_top = -118
	_health_name = _left(Ui.label("", 16, Color.WHITE, Ui.body(700)))
	_bars.add_child(_health_name)
	_health = _bar(Color(0.36, 0.78, 0.3))
	_bars.add_child(_health)
	_cargo_name = _left(Ui.label("", 16, Color.WHITE, Ui.body(700)))
	_bars.add_child(_cargo_name)
	_cargo = _bar(Color(0.93, 0.66, 0.14))
	_bars.add_child(_cargo)
	_bars.visible = false

	_speed = Ui.label("", 44, Color.WHITE, Ui.heading())
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_speed)
	_speed.anchor_left = 0.6
	_speed.anchor_right = 1.0
	_speed.anchor_top = 1.0
	_speed.anchor_bottom = 1.0
	_speed.offset_right = -30
	_speed.offset_top = -84


static func _left(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


static func _span(node: Control, from_top: float, offset: float, height: float) -> void:
	node.anchor_left = 0.0
	node.anchor_right = 1.0
	node.anchor_top = from_top
	node.anchor_bottom = from_top
	node.offset_top = offset
	node.offset_bottom = offset + height


static func _bar(colour: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(320, 14)
	var back := Ui.box(Color(0.04, 0.04, 0.045, 0.75), Color(0.8, 0.8, 0.8, 0.5), 1)
	back.set_content_margin_all(0)
	var fill := Ui.box(colour, colour, 0)
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func status(career: Career) -> void:
	_money.text = "SCRAP %d      PARTS %d" % [career.scrap, career.parts]
	_clock.text = "WEEK %d   DAY %d      %s" % [career.week() + 1, career.day_of_week(), career.train_text()]
	_clock.add_theme_color_override("font_color", Color(1.0, 0.55, 0.3) if career.train_time >= 0.0 else Color.WHITE)
	_goal.text = "GOAL:  " + career.objective()


## A line of news that fades away by itself.
func tell(words: String) -> void:
	if _news == null:
		return
	if _news.get_child_count() >= 4:
		var oldest := _news.get_child(0)
		_news.remove_child(oldest)
		oldest.queue_free()
	var line := Ui.label(words, 20, Color.WHITE, Ui.body(700))
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	line.add_theme_constant_override("outline_size", 6)
	_news.add_child(line)
	var fade := line.create_tween()
	fade.tween_interval(4.5)
	fade.tween_property(line, "modulate:a", 0.0, 1.0)
	fade.tween_callback(line.queue_free)


## The words of the news now on screen.
func news() -> Array:
	return _news.get_children().map(func(n: Label) -> String: return n.text)


func banner(words: String, under := "", seconds := 3.0) -> void:
	_banner.text = words
	_sub.text = under
	_banner_left = seconds


## Pairs of [key, meaning] shown at the bottom.
func prompts(list: Array) -> void:
	var shown := str(list)
	if shown == _prompt_shown:
		return
	_prompt_shown = shown
	for child in _prompt.get_children():
		_prompt.remove_child(child)
		child.queue_free()
	for row: Array in list:
		_prompt.add_child(Ui.key_hint(row[0], row[1]))


func bars(name_: String, hp: float, most: float, carried: int, room: int) -> void:
	_bars.visible = true
	_health_name.text = "%s   %d / %d" % [name_, ceili(maxf(hp, 0.0)), roundi(most)]
	_health.max_value = most
	_health.value = hp
	_cargo_name.text = "CARGO   %d / %d" % [carried, room]
	_cargo.max_value = room
	_cargo.value = carried


func speed(mph: int) -> void:
	_speed.text = "%d MPH" % mph if mph >= 0 else ""


func hurt(strength: float) -> void:
	_hurt.color.a = minf(_hurt.color.a + strength, 0.32)


func _process(delta: float) -> void:
	_hurt.color.a = move_toward(_hurt.color.a, 0.0, delta * 0.6)
	_banner_left = maxf(_banner_left - delta, 0.0)
	_banner.visible = _banner_left > 0.0
	_sub.visible = _banner.visible
	if wasteland:
		overlay.queue_redraw()


func _draw_overlay() -> void:
	if wasteland:
		wasteland.draw_overlay(overlay)
