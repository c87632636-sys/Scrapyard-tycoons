class_name Ui
extends RefCounted
## Shared look for every screen: plain capitals, thin white boxes, a distressed title face.


static func body(weight := 600) -> Font:
	var font := FontVariation.new()
	font.base_font = load("res://assets/fonts/OpenSans.ttf")
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return font


static func heading() -> Font:
	return load("res://assets/fonts/Anton-Regular.ttf")


static func label(text: String, size: int, colour := Color(0.82, 0.82, 0.82), font: Font = null) -> Label:
	var node := Label.new()
	node.text = text
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", font if font else body(500))
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", colour)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	node.add_theme_constant_override("shadow_offset_y", 2)
	return node


static func box(fill: Color, border: Color, width := 2, glow := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(8)
	if glow > 0.0:
		style.shadow_color = Color(1, 1, 1, glow)
		style.shadow_size = 7
		style.draw_center = true
	return style


## A menu entry: grey until chosen, then white inside a thin glowing box.
static func button(text: String, size := Vector2(360, 56), font_size := 21) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = size
	node.add_theme_font_override("font", body(600))
	node.add_theme_font_size_override("font_size", font_size)
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		node.add_theme_stylebox_override(state, empty)
	var chosen := box(Color(0, 0, 0, 0.0), Color(0.93, 0.93, 0.93, 0.95), 2)
	chosen.shadow_color = Color(1, 1, 1, 0.07)
	chosen.shadow_size = 5
	node.add_theme_stylebox_override("focus", chosen)
	node.add_theme_color_override("font_color", Color(0.62, 0.62, 0.63))
	node.add_theme_color_override("font_disabled_color", Color(0.3, 0.3, 0.32))
	for state: String in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		node.add_theme_color_override(state, Color.WHITE)
	node.mouse_entered.connect(func() -> void:
		if not node.disabled:
			node.grab_focus())
	return node


## A small key-cap and its meaning, e.g. [ESC] Quit.
static func key_hint(key: String, meaning: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var cap := label(key, 13, Color(0.85, 0.85, 0.85), body(700))
	var style := box(Color(0.1, 0.1, 0.1, 0.8), Color(0.7, 0.7, 0.7, 0.8), 1)
	style.set_content_margin_all(2)
	style.content_margin_left = 7
	style.content_margin_right = 7
	cap.add_theme_stylebox_override("normal", style)
	row.add_child(cap)
	row.add_child(label(meaning, 17))
	return row


## Gives a node focus once it is on screen, if it still exists by then.
static func focus_later(node: Control) -> void:
	var id := node.get_instance_id()
	(func() -> void:
		var target: Control = instance_from_id(id) as Control
		if target and target.is_inside_tree() and target.is_visible_in_tree():
			target.grab_focus()).call_deferred()
