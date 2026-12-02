class_name PauseMenu
extends Control
## Shown over the junkyard when you press ESC.

signal resume
signal change_look
signal quit_to_menu


var can_change_look := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.03, 0.72)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_child(Ui.label("PAUSED", 64, Color.WHITE, Ui.heading()))
	var first: Button = null
	var rows: Array = [["RESUME", resume], ["CHANGE MY LOOK", change_look], ["SAVE AND QUIT TO MENU", quit_to_menu]]
	if not can_change_look:
		rows.remove_at(1)
	for row: Array in rows:
		var button := Ui.button(row[0], Vector2(420, 56))
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var action: Signal = row[1]
		button.pressed.connect(func() -> void: action.emit())
		column.add_child(button)
		if first == null:
			first = button
	column.add_child(Ui.label("Your game is saved", 17))
	Ui.focus_later(first)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		resume.emit()
