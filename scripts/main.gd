extends Node
## The front door: menu, save slots, hosting and joining, pausing. The world itself is Game.

const PORT := 24680
const MAX_FRIENDS := 3

var game: Game
var hud: Hud
var look := Plumber.crew(0)
var slot := -1
var seed_ := 0
var _menu: CanvasLayer
var _stage: Node3D
var _stage_cam: Camera3D
var _pause: CanvasLayer
var _note: Label
var _address := "127.0.0.1"
var _t := 0.0


func _ready() -> void:
	Profile.load_settings()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if Profile.settings.get("fullscreen", true) else DisplayServer.WINDOW_MODE_WINDOWED)
	var saved := Profile.latest()
	if saved >= 0:
		look = Plumber.clean(Profile.read(saved).get("look"))
	multiplayer.connected_to_server.connect(func() -> void: _say("Connected, waiting for the host..."))
	multiplayer.connection_failed.connect(func() -> void:
		_say("Could not connect")
		multiplayer.multiplayer_peer = null)
	multiplayer.server_disconnected.connect(func() -> void:
		_to_menu()
		_say("The host left the game"))
	multiplayer.peer_connected.connect(_peer_joined)
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		if game:
			game.peer_left(id)
			if hud:
				hud.show_toast("A plumber left", Color(1, 0.8, 0.6)))
	_build_stage()
	_show_menu()


# ------------------------------------------------------------------ the backdrop

func _build_stage() -> void:
	_stage = Node3D.new()
	add_child(_stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.68, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	_stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 35, 0)
	sun.shadow_enabled = true
	_stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	ground.material_override = LP.mat(Color(0.22, 0.23, 0.25))
	_stage.add_child(ground)
	var parts := VanModel.build("van", Color(0.95, 0.95, 0.92))
	_stage.add_child(parts.root)
	parts.root.position = Vector3(2.6, 0, -3.5)
	parts.root.rotation.y = 0.6
	for i in 3:
		var p := Plumber.new()
		_stage.add_child(p)
		p.build(Plumber.crew(i + 1))
		p.position = Vector3(2.4 + i * 0.85, 0, 0.3 - i * 0.1)
		p.rotation.y = -0.5 - i * 0.15
	var hero := Plumber.new()
	hero.name = "Hero"
	_stage.add_child(hero)
	hero.build(look)
	hero.position = Vector3(1.5, 0, 0.8)
	hero.rotation.y = -0.2
	_stage_cam = Camera3D.new()
	_stage_cam.fov = 38
	_stage_cam.position = Vector3(-0.2, 1.6, 9.8)
	_stage.add_child(_stage_cam)
	_stage_cam.look_at(Vector3(0.9, 1.1, 0), Vector3.UP)


func _process(delta: float) -> void:
	_t += delta
	if _stage and _stage.visible and _stage_cam:
		_stage_cam.position.x = -0.4 + sin(_t * 0.25) * 0.8
		_stage_cam.look_at(Vector3(0.9, 1.1, 0), Vector3.UP)


# ------------------------------------------------------------------ menu

func _show_menu() -> void:
	if _menu:
		_menu.queue_free()
	_menu = CanvasLayer.new()
	add_child(_menu)
	_stage.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.06, 0.09, 0.62)
	shade.position = Vector2.ZERO
	shade.size = Vector2(740, 2000)
	_menu.add_child(shade)
	var box := VBoxContainer.new()
	box.position = Vector2(80, 90)
	box.add_theme_constant_override("separation", 6)
	_menu.add_child(box)
	box.add_child(Ui.label("PLUNGE BROS", 84, Color.WHITE, Ui.heading()))
	_left(box.get_child(0))
	var tag := Ui.label("Drive the van. Knock on doors. Fix the pipes. Get paid.", 20)
	_left(tag)
	box.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	box.add_child(gap)
	var first: Button
	var latest := Profile.latest()
	if latest >= 0:
		first = _entry(box, "CONTINUE", func() -> void: _start_slot(latest))
	var fresh := _entry(box, "NEW GAME", _new_game)
	first = first if first else fresh
	_entry(box, "LOAD GAME", _show_slots)
	_entry(box, "HOST WITH FRIENDS", _host)
	var join_row := HBoxContainer.new()
	var join := _entry(join_row, "JOIN", _join)
	join.custom_minimum_size = Vector2(150, 56)
	var edit := LineEdit.new()
	edit.text = _address
	edit.custom_minimum_size = Vector2(240, 44)
	edit.placeholder_text = "host address"
	edit.text_changed.connect(func(t: String) -> void: _address = t)
	join_row.add_child(edit)
	box.add_child(join_row)
	_entry(box, "YOUR PLUMBER", _show_customise)
	_entry(box, "SETTINGS", _show_settings)
	_entry(box, "QUIT", func() -> void: get_tree().quit())
	_note = Ui.label("", 18, Color(1.0, 0.85, 0.5))
	_left(_note)
	box.add_child(_note)
	Ui.focus_later(first)


func _left(label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _entry(parent: Control, text: String, call: Callable) -> Button:
	var button := Ui.button(text, Vector2(360, 52))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(call)
	parent.add_child(button)
	return button


func _say(text: String) -> void:
	if _note and is_instance_valid(_note):
		_note.text = text


func _show_slots() -> void:
	_menu.queue_free()
	_menu = CanvasLayer.new()
	add_child(_menu)
	var box := VBoxContainer.new()
	box.position = Vector2(80, 120)
	_menu.add_child(box)
	box.add_child(Ui.label("LOAD GAME", 54, Color.WHITE, Ui.heading()))
	_left(box.get_child(0))
	var first: Button
	for i in Profile.SLOTS:
		var b := _entry(box, Profile.describe(i), func() -> void: _start_slot(i))
		b.custom_minimum_size = Vector2(900, 52)
		b.disabled = Profile.read(i).is_empty()
		if not b.disabled and first == null:
			first = b
	var back := _entry(box, "BACK", _show_menu)
	Ui.focus_later(first if first else back)


func _show_settings() -> void:
	_menu.queue_free()
	_menu = CanvasLayer.new()
	add_child(_menu)
	var box := VBoxContainer.new()
	box.position = Vector2(80, 120)
	_menu.add_child(box)
	box.add_child(Ui.label("SETTINGS", 54, Color.WHITE, Ui.heading()))
	_left(box.get_child(0))
	var names := {"fullscreen": "Fullscreen", "shadows": "Shadows", "sensitivity": "Mouse speed", "sound": "Sound"}
	var first: Button
	for key: String in names:
		var b := Ui.button("", Vector2(520, 52))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var refresh := func() -> void:
			var v: Variant = Profile.settings[key]
			b.text = "%s:  %s" % [names[key], ("ON" if v else "OFF") if v is bool else str(v)]
		refresh.call()
		b.pressed.connect(func() -> void:
			Profile.cycle(key, 1)
			if key == "fullscreen":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if Profile.settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
			refresh.call())
		box.add_child(b)
		first = first if first else b
	var back := _entry(box, "BACK", _show_menu)
	Ui.focus_later(first)


func _show_customise() -> void:
	_menu.queue_free()
	_menu = CanvasLayer.new()
	add_child(_menu)
	var box := VBoxContainer.new()
	box.position = Vector2(80, 120)
	_menu.add_child(box)
	box.add_child(Ui.label("YOUR PLUMBER", 54, Color.WHITE, Ui.heading()))
	_left(box.get_child(0))
	var first: Button
	var rows := Plumber.ROWS
	for row: Array in rows:
		var b := Ui.button("", Vector2(420, 52))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var key: String = row[0]
		var refresh := func() -> void: b.text = "%s:  %s" % [row[1], Plumber.choice_name(key, int(look[key]))]
		refresh.call()
		b.pressed.connect(func() -> void:
			look[key] = (int(look[key]) + 1) % int(row[2])
			look = Plumber.clean(look)
			(_stage.get_node("Hero") as Plumber).build(look)
			refresh.call())
		box.add_child(b)
		first = first if first else b
	var back := _entry(box, "DONE", _show_menu)
	Ui.focus_later(first)


# ------------------------------------------------------------------ starting a game

func _new_game() -> void:
	slot = Profile.empty_slot()
	if slot < 0:
		slot = 0
	seed_ = randi() % 100000
	_launch({}, false)


func _start_slot(i: int) -> void:
	var data := Profile.read(i)
	if data.is_empty():
		return
	slot = i
	look = Plumber.clean(data.get("look"))
	seed_ = int(data.get("seed", 1))
	_launch(data.get("biz", {}), false)


func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MAX_FRIENDS) != OK:
		_say("Could not open port %d" % PORT)
		return
	multiplayer.multiplayer_peer = peer
	var latest := Profile.latest()
	slot = latest if latest >= 0 else 0
	var data: Dictionary = Profile.read(slot).get("biz", {}) if latest >= 0 else {}
	seed_ = int(Profile.read(slot).get("seed", randi() % 100000)) if latest >= 0 else randi() % 100000
	_launch(data, true)
	hud.show_toast("Friends can join on port %d  -  tell them your address" % PORT, Color(0.7, 0.9, 1.0))


func _join() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(_address.strip_edges(), PORT) != OK:
		_say("Bad address")
		return
	multiplayer.multiplayer_peer = peer
	_say("Connecting to %s ..." % _address)


func _launch(data: Dictionary, online: bool, as_client := false, seed_in := 0) -> void:
	_menu.queue_free()
	_menu = null
	_stage.visible = false
	if game:
		game.queue_free()
	game = Game.new()
	game.name = "Game"
	game.online = online or as_client
	add_child(game)
	if online or as_client:
		game.start_online()
	if as_client:
		seed_ = seed_in
	game.begin(seed_, data, look, not as_client)
	if as_client:
		game.biz.load_dict(data)
		game.announce(look)
	hud = Hud.new()
	add_child(hud)
	hud.setup(game)
	game.saved_needed.connect(_save)
	game.open_shop.connect(func() -> void:
		var shop := Shop.new()
		add_child(shop)
		shop.setup(game))
	_save()


func _save() -> void:
	if game == null or not game.is_host() or slot < 0:
		return
	Profile.write(slot, {"look": look, "seed": seed_, "biz": game.biz.to_dict()})


func _peer_joined(id: int) -> void:
	if game and game.is_host():
		rpc_id(id, "_welcome", seed_, game.biz.to_dict())


@rpc("authority", "reliable")
func _welcome(seed_in: int, data: Dictionary) -> void:
	if game != null:
		return
	_launch(data, true, true, seed_in)


# ------------------------------------------------------------------ pausing

func _unhandled_input(event: InputEvent) -> void:
	if game == null or not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	if _pause:
		_resume()
	elif not game.input_locked:
		_open_pause()


func _open_pause() -> void:
	_pause = CanvasLayer.new()
	_pause.layer = 10
	add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	var box := VBoxContainer.new()
	box.position = Vector2(120, 160)
	dim.add_child(box)
	box.add_child(Ui.label("PAUSED", 60, Color.WHITE, Ui.heading()))
	_left(box.get_child(0))
	var first := _entry(box, "RESUME", _resume)
	_entry(box, "SAVE", func() -> void:
		_save()
		hud.show_toast("Saved", Color(0.6, 1, 0.7)))
	_entry(box, "QUIT TO MENU", _to_menu)
	game.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not game.online:
		get_tree().paused = false
	Ui.focus_later(first)


func _resume() -> void:
	if _pause:
		_pause.queue_free()
		_pause = null
	game.input_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _to_menu() -> void:
	_save()
	if _pause:
		_pause.queue_free()
		_pause = null
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if game:
		game.queue_free()
		game = null
	if hud:
		hud.queue_free()
		hud = null
	_show_menu()
