extends Node
## Ties the screens together: menu -> character creator -> junkyard, with saves and settings.

const AUTOSAVE_SECONDS := 20.0

var menu: MainMenu
var creator: Customiser
var studio: Stage
var yard: Yard
var wasteland: Wasteland
var workshop: Workshop
var career: Career
var sfx: Sfx
var home: Dictionary = {}   # the yard's save while you are out in the wasteland
var slot := -1

var _layer: CanvasLayer
var _pause: Control
var _since_save := 0.0
var _busy := false


func _ready() -> void:
	setup_input()
	get_tree().auto_accept_quit = false
	Profile.load_settings()
	_layer = CanvasLayer.new()
	_layer.layer = 2
	add_child(_layer)
	sfx = Sfx.new()
	add_child(sfx)
	apply_settings()
	show_menu()


## Keyboard and controller bindings used by the junkyard and the menus.
static func setup_input() -> void:
	var keys := {
		"move_forward": [[KEY_W, KEY_UP], [], [JOY_AXIS_LEFT_Y, -1.0]],
		"move_back": [[KEY_S, KEY_DOWN], [], [JOY_AXIS_LEFT_Y, 1.0]],
		"move_left": [[KEY_A, KEY_LEFT], [], [JOY_AXIS_LEFT_X, -1.0]],
		"move_right": [[KEY_D, KEY_RIGHT], [], [JOY_AXIS_LEFT_X, 1.0]],
		"look_left": [[], [], [JOY_AXIS_RIGHT_X, -1.0]],
		"look_right": [[], [], [JOY_AXIS_RIGHT_X, 1.0]],
		"look_up": [[], [], [JOY_AXIS_RIGHT_Y, -1.0]],
		"look_down": [[], [], [JOY_AXIS_RIGHT_Y, 1.0]],
		"run": [[KEY_SHIFT], [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_B], []],
		"interact": [[KEY_E], [JOY_BUTTON_X], []],
		"vehicle": [[KEY_F], [JOY_BUTTON_Y], []],
		"brake": [[KEY_SPACE], [JOY_BUTTON_A], []],
		"fire": [[KEY_CTRL], [JOY_BUTTON_RIGHT_SHOULDER], [JOY_AXIS_TRIGGER_RIGHT, 1.0]],
		"pause": [[KEY_ESCAPE], [JOY_BUTTON_START], []],
		"ui_up": [[KEY_W], [], []],
		"ui_down": [[KEY_S], [], []],
		"ui_accept": [[], [JOY_BUTTON_A], []],
		"ui_cancel": [[], [JOY_BUTTON_B], []],
	}
	for action: String in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		var events: Array[InputEvent] = []
		for code: Key in keys[action][0]:
			var key := InputEventKey.new()
			key.physical_keycode = code
			events.append(key)
		for index: JoyButton in keys[action][1]:
			var button := InputEventJoypadButton.new()
			button.button_index = index
			events.append(button)
		if not keys[action][2].is_empty():
			var stick := InputEventJoypadMotion.new()
			stick.axis = keys[action][2][0]
			stick.axis_value = keys[action][2][1]
			events.append(stick)
		if action == "fire":
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			events.append(click)
		for event in events:
			if not InputMap.action_has_event(action, event):
				InputMap.action_add_event(action, event)


func apply_settings() -> void:
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if Profile.settings.fullscreen else DisplayServer.WINDOW_MODE_MAXIMIZED
		DisplayServer.window_set_mode(mode)
	var samples: int = Profile.settings.smoothing
	get_viewport().msaa_3d = {4: Viewport.MSAA_4X, 2: Viewport.MSAA_2X, 0: Viewport.MSAA_DISABLED}[samples]
	for world: Variant in [yard, wasteland]:
		if is_instance_valid(world):
			world.set_shadows(Profile.settings.shadows)
			world.sensitivity = Profile.settings.sensitivity


# ------------------------------------------------------------------ screens

func _clear() -> void:
	for node: Node in [menu, creator, _pause, studio, yard, wasteland, workshop]:
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.queue_free()
	menu = null
	creator = null
	_pause = null
	studio = null
	yard = null
	wasteland = null
	workshop = null


func show_menu() -> void:
	_clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu = MainMenu.new()
	_layer.add_child(menu)
	menu.new_game.connect(create_character)
	menu.continue_game.connect(func() -> void: start(Profile.latest()))
	menu.load_game.connect(start)
	menu.quit_game.connect(func() -> void: get_tree().quit())
	menu.settings_changed.connect(apply_settings)


## The first thing a new game does: make your character.
func create_character(into: int) -> void:
	_clear()
	studio = Stage.new()
	add_child(studio)
	creator = Customiser.new()
	creator.setup(studio, Looks.standard())
	_layer.add_child(creator)
	creator.cancelled.connect(show_menu)
	creator.done.connect(func(look: Dictionary) -> void:
		slot = into
		Profile.write(slot, {"look": look, "played": 0.0, "career": Career.new().to_dict()})
		start(slot))


func _curtain(words: String) -> ColorRect:
	var curtain := ColorRect.new()
	curtain.color = Color(0.03, 0.025, 0.025)
	_layer.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var text := Ui.label(words, 40, Color.WHITE, Ui.heading())
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	curtain.add_child(text)
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return curtain


func start(from: int) -> void:
	var data := Profile.read(from)
	if data.is_empty() or _busy:
		return
	_busy = true
	_clear()
	slot = from
	career = Career.from_dict(data.get("career"))
	home = data["home"] if data.get("home") is Dictionary else {}
	home["look"] = data["look"]
	home["played"] = float(data.get("played", 0.0)) if data.get("played") is float else 0.0
	var run: Variant = data.get("out")
	var curtain := _curtain("OPENING THE YARD...")
	await get_tree().process_frame
	await get_tree().process_frame
	if run is Dictionary and run.get("kind") in Career.KINDS and career.owned[run.kind]:
		if run.get("lost") == true:
			career.bank(int(run.get("scrap", 0)), int(run.get("parts", 0)))
			await _open_yard(home, "YOU LIMPED HOME", "Half of what you were carrying was lost")
		else:
			_open_wasteland(run.kind, run)
	else:
		await _open_yard(home)
	curtain.queue_free()
	_since_save = 0.0
	_busy = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_yard(data: Dictionary, banner := "", under := "") -> void:
	yard = Yard.new()
	add_child(yard)
	await yard.build(data, career)
	apply_settings()
	yard.pause_requested.connect(pause)
	yard.drive_out.connect(_drive_out)
	yard.workshop_requested.connect(open_workshop)
	if banner != "":
		yard.hud.banner(banner, under, 4.0)


func _open_wasteland(kind: String, run: Dictionary) -> void:
	wasteland = Wasteland.new()
	add_child(wasteland)
	wasteland.played = float(home.get("played", 0.0))
	wasteland.setup(career, home["look"], kind, run)
	apply_settings()
	wasteland.pause_requested.connect(pause)
	wasteland.went_home.connect(func(report: Dictionary) -> void: _came_home.call_deferred(report))


## Through the south gate with the vehicle at `index`.
func _drive_out(index: int) -> void:
	if _busy or yard == null:
		return
	_busy = true
	var kind: String = yard.rides[index].kind
	home = yard.save_data()
	home["driving"] = -1
	home["out_index"] = index
	var curtain := _curtain("INTO THE WASTELAND...")
	await get_tree().process_frame
	await get_tree().process_frame
	_clear()
	_open_wasteland(kind, {})
	await get_tree().process_frame
	save()
	curtain.queue_free()
	_busy = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Back through the gate: bank the load and open the yard with the vehicle parked inside.
func _came_home(report: Dictionary) -> void:
	if _busy or wasteland == null:
		return
	_busy = true
	var kind: String = wasteland.car.kind
	career.bank(int(report.scrap), int(report.parts))
	home["played"] = wasteland.played
	var index := maxi(Career.KINDS.find(kind), 0)
	var vehicles: Array = home.get("vehicles", [null, null, null, null]).duplicate()
	while vehicles.size() < 4:
		vehicles.append(null)
	vehicles[index] = [0.0, 17.0, 0.0]
	home["vehicles"] = vehicles
	home["driving"] = index
	var curtain := _curtain("HOME...")
	await get_tree().process_frame
	await get_tree().process_frame
	_clear()
	if report.wrecked:
		await _open_yard(home, "YOU LIMPED HOME", "Your vehicle took a beating. Half the load was lost: %d scrap, %d parts" % [report.scrap, report.parts])
	else:
		await _open_yard(home, "BACK HOME", "Banked %d scrap and %d parts" % [report.scrap, report.parts])
	save()
	curtain.queue_free()
	_busy = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func open_workshop() -> void:
	if yard == null or workshop != null or _pause != null:
		return
	yard.set_active(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	workshop = Workshop.new()
	workshop.setup(career, sfx)
	_layer.add_child(workshop)
	workshop.closed.connect(close_workshop)


func close_workshop() -> void:
	if workshop == null:
		return
	workshop.queue_free()
	workshop = null
	yard.refresh_vehicles()
	yard.set_active(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	save()


func pause() -> void:
	var world := _world()
	if world == null or _pause != null or workshop != null:
		return
	save()
	world.set_active(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var screen := PauseMenu.new()
	screen.can_change_look = yard != null
	_pause = screen
	_layer.add_child(screen)
	screen.resume.connect(resume)
	screen.change_look.connect(change_look)
	screen.quit_to_menu.connect(func() -> void:
		save()
		show_menu())


func resume() -> void:
	if _pause:
		_pause.queue_free()
		_pause = null
	if _world():
		_world().set_active(true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Back to the character creator from the junkyard; the yard waits outside the tree meanwhile.
func change_look() -> void:
	if _pause:
		_pause.queue_free()
		_pause = null
	remove_child(yard)
	studio = Stage.new()
	add_child(studio)
	creator = Customiser.new()
	creator.setup(studio, yard.look, "SAVE LOOK")
	_layer.add_child(creator)
	creator.done.connect(_finish_look)
	creator.cancelled.connect(_finish_look.bind({}))


func _finish_look(look: Dictionary) -> void:
	creator.queue_free()
	creator = null
	remove_child(studio)
	studio.queue_free()
	studio = null
	add_child(yard)
	yard.camera.current = true
	if not look.is_empty():
		yard.set_look(look)
		save()
	resume()


func _world() -> Node:
	if is_instance_valid(wasteland):
		return wasteland
	return yard if is_instance_valid(yard) else null


func save() -> void:
	if slot < 0 or career == null:
		return
	var data := {}
	if is_instance_valid(wasteland) and wasteland.car:
		data = {"look": wasteland.look.duplicate(), "played": wasteland.played, "out": wasteland.run_state(), "home": home}
	elif is_instance_valid(yard) and yard.player:
		var here := yard.save_data()
		data = {"look": yard.look.duplicate(), "played": yard.played, "home": here}
	else:
		return
	data["career"] = career.to_dict()
	Profile.write(slot, data)
	_since_save = 0.0


func _process(delta: float) -> void:
	var world := _world()
	if world and world.active and not _busy and world.is_inside_tree():
		_since_save += delta
		if _since_save >= AUTOSAVE_SECONDS:
			save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not _busy:
			save()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _world() and _world().active and not _busy:
		pause()
	elif what == NOTIFICATION_PREDELETE:
		# a yard waiting outside the tree while the creator is open is not freed with us
		if is_instance_valid(yard) and not yard.is_inside_tree():
			yard.free()
