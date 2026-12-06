class_name Game
extends Node3D
## The game world: the town, the crew, the van, the traffic and the jobs. It is written so that a single player is
## just a host with nobody else connected. The host owns the business (money, jobs); every player owns their own
## body; the van belongs to whoever is driving. Everything players do to shared things goes through `ask`.

signal toast(text: String, colour: Color)
signal receipt(data: Dictionary)
signal day_ended(data: Dictionary)
signal quit_to_menu
signal saved_needed

const SPEED_WALK := 4.6
const SPEED_RUN := 7.4
const PLAYER_R := 0.45

class Avatar:
	extends RefCounted
	var id := 0
	var node: Plumber
	var label: Label3D
	var look := {}
	var pos := Vector3.ZERO
	var yaw := 0.0
	var target := Vector3.ZERO
	var target_yaw := 0.0
	var seat := -1                 # -1 on foot, otherwise the van seat
	var room := 0                  # job id of the room they are inside, 0 for the street
	var carry: Array = []
	var working := false
	var speed := 0.0
	var vy := 0.0
	var name_ := ""

var biz := Biz.new()
var city := City.new()
var me := 1
var online := false
var avatars: Dictionary = {}                 # peer id -> Avatar
var van := {}                                # {parts, pos, yaw, speed, v, steer, driver, seats[], kind, node}
var traffic: Array = []
var rooms: Dictionary = {}                   # job id -> interior info (only the ones built here)
var beacons: Dictionary = {}                 # job id -> Node3D
var active_peers: Dictionary = {}            # job id -> Array of peer ids working in it (host only)
var waypoint := 0                            # job id the phone is pointing at, 0 none
var camera: Camera3D
var sfx: Sfx
var fx_root: Node3D
var cam_yaw := 0.0
var cam_pitch := 0.35
var cam_dist := 6.0
var input_locked := false                    # a menu or a repair game has the keyboard
var sun: DirectionalLight3D
var environment: Environment
var _since_state := 0.0
var _since_pose := 0.0
var _since_traffic := 0.0
var _dirty := true
var _prompt := {}
var _honk := 0.0
var fp: FPArms
var _mouse_delta := Vector2.ZERO
var _using := false
var _bump := 0.0
var _clock_news := 0.0
var _steer_visual := 0.0
var _fix: FixGame
var _fixing := {}                            # {job, fault, seq, step, scores}
var _room_cam := false
var _last_seat_pose := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	_environment()
	sfx = Sfx.new()
	add_child(sfx)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 900.0
	camera.near = 0.08
	camera.current = true
	add_child(camera)
	fp = FPArms.new()
	camera.add_child(fp)
	fx_root = Node3D.new()
	add_child(fx_root)


## Starts a game. `data` is a saved Biz dictionary or empty for a new one; `seed_` makes the town.
func begin(seed_: int, data: Dictionary, look: Dictionary, host := true) -> void:
	city.build(self, seed_)
	if host and not data.is_empty():
		biz.load_dict(data)
	biz.rng.seed = seed_ + biz.day * 13 + biz.next_id
	_make_van(biz.van_kind, city.depot + Vector3(0, 0, 0), PI)
	me = multiplayer.get_unique_id() if online else 1
	_add_avatar(me, look)
	fp.setup(look)
	var a: Avatar = avatars[me]
	a.pos = city.depot + Vector3(-4.0, 0.0, 6.0)
	a.yaw = PI
	cam_yaw = PI
	if host:
		for job in biz.top_up(city.addresses):
			_job_added(job)
		for job: Dictionary in biz.jobs:
			_job_added(job)
		_spawn_traffic()
	_dirty = true
	_fix = FixGame.new()
	_fix.visible = false
	_fix.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fix.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fix.finished.connect(_fix_finished)
	_fix.cancelled.connect(_fix_cancelled)
	var layer := CanvasLayer.new()
	layer.layer = 5
	layer.add_child(_fix)
	add_child(layer)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_host() -> bool:
	return not online or multiplayer.is_server()


func _environment() -> void:
	# the same scanned sky and filmic grading the Scrapyard used, so light and reflections come from a real sky
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/scene/sky.hdr")
	var sky := Sky.new()
	sky.sky_material = pano
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.sky_rotation.y = 2.4
	environment.background_energy_multiplier = 0.85
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.1
	environment.adjustment_contrast = 1.06
	environment.glow_enabled = true
	environment.glow_intensity = 0.3
	environment.glow_bloom = 0.05
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.74, 0.72, 0.7)
	environment.fog_density = 0.0016
	environment.fog_sky_affect = 0.2
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 40, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.15
	sun.shadow_enabled = Profile.settings.get("shadows", true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.12
	sun.shadow_normal_bias = 2.5
	add_child(sun)


# ------------------------------------------------------------------ people

func _add_avatar(id: int, look: Dictionary) -> Avatar:
	if avatars.has(id):
		return avatars[id]
	var a := Avatar.new()
	a.id = id
	a.look = Plumber.clean(look)
	a.node = Plumber.new()
	add_child(a.node)
	a.node.build(a.look)
	a.label = Label3D.new()
	a.label.text = "Plumber %d" % id if id != me else ""
	a.label.pixel_size = 0.009
	a.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	a.label.outline_size = 8
	a.label.position = Vector3(0, 2.45, 0)
	a.label.no_depth_test = true
	a.node.add_child(a.label)
	avatars[id] = a
	return a


func _remove_avatar(id: int) -> void:
	if not avatars.has(id):
		return
	var a: Avatar = avatars[id]
	_leave_van_seat(id)
	a.node.queue_free()
	avatars.erase(id)


func me_avatar() -> Avatar:
	return avatars[me]


# ------------------------------------------------------------------ the van

func _make_van(kind: String, at: Vector3, yaw: float) -> void:
	if van.has("node") and is_instance_valid(van.node):
		(van.node as Node3D).queue_free()
	var parts := VanModel.build(kind, Color(0.95, 0.95, 0.92))
	add_child(parts.root)
	var seats := []
	for i in (parts.seats as Array).size():
		seats.append(0)
	if van.has("seats"):
		for i in mini((van.seats as Array).size(), seats.size()):
			seats[i] = van.seats[i]
	van = {"parts": parts, "node": parts.root, "pos": at, "yaw": yaw, "speed": 0.0, "v": Vector2.ZERO, "steer": 0.0,
			"driver": 0, "seats": seats, "kind": kind, "wheel_spin": 0.0, "rate": 0.0}
	(van.node as Node3D).position = at
	(van.node as Node3D).rotation.y = yaw


func van_half() -> Vector2:
	return van.parts.half


func van_forward() -> Vector3:
	return Vector3(sin(van.yaw), 0, cos(van.yaw))


func van_right() -> Vector3:
	return Vector3(-cos(van.yaw), 0, sin(van.yaw))


func van_point(local: Vector3) -> Vector3:
	return van.pos + van_right() * local.x + Vector3.UP * local.y + van_forward() * local.z


func _leave_van_seat(id: int) -> void:
	for i in (van.seats as Array).size():
		if int(van.seats[i]) == id:
			van.seats[i] = 0
	if int(van.driver) == id:
		van.driver = 0


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if input_locked or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := 0.0028 * float(Profile.settings.get("sensitivity", 1.0))
		_mouse_delta += event.relative
		cam_yaw -= event.relative.x * sens
		cam_pitch = clampf(cam_pitch + event.relative.y * sens, -1.4, 1.4)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_using = true
			_interact()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(cam_dist - 0.6, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(cam_dist + 0.6, 12.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_using = true
			_interact()
		elif event.keycode == KEY_H and int(van.driver) == me:
			_honk = 0.6
			sfx.play("horn", 0.8, 1.0)
			if online:
				_send_all("_rpc_honk", [])


func _axis() -> Vector2:
	if input_locked:
		return Vector2.ZERO
	var x := int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var y := int(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - int(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	return Vector2(x, y)


func ground_y(p: Vector3) -> float:
	if p.z > 3000.0:
		return 0.1
	var bx := roundf(p.x / City.CELL)
	var bz := roundf(p.z / City.CELL)
	if absf(p.x - bx * City.CELL) < City.BLOCK * 0.5 and absf(p.z - bz * City.CELL) < City.BLOCK * 0.5:
		return 0.16
	return 0.0


# ------------------------------------------------------------------ the main loop

func _physics_process(delta: float) -> void:
	if avatars.is_empty() or not avatars.has(me):
		return
	var a := me_avatar()
	if a.seat >= 0:
		if a.seat == 0 and int(van.driver) == me:
			_drive(delta)
	else:
		_walk(a, delta)
	_remote_van(delta)
	if is_host():
		_host_tick(delta)
	_animate_all(delta)
	_camera(delta)
	_net_send(delta)
	_auto_doors()
	_update_prompt()


func _walk(a: Avatar, delta: float) -> void:
	var axis := _axis()
	var fwd := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	var wish := (right * axis.x + fwd * axis.y)
	var running := Input.is_key_pressed(KEY_SHIFT) and not input_locked
	var top := SPEED_RUN if running else SPEED_WALK
	if a.carry.size() > 0:
		top *= 0.88
	var want := wish.normalized() * top if wish.length() > 0.1 else Vector3.ZERO
	var vel := Vector3(a.pos - a.target).limit_length(0.0)
	# keep a separate horizontal velocity on the avatar target field
	var current := Vector3(_walk_vel.x, 0, _walk_vel.z)
	current = current.lerp(want, minf(delta * (11.0 if want != Vector3.ZERO else 14.0), 1.0))
	_walk_vel = Vector3(current.x, _walk_vel.y, current.z)
	var floor_y := ground_y(a.pos) if a.room == 0 else Interior.FLOOR
	if a.pos.y <= floor_y + 0.02 and Input.is_key_pressed(KEY_SPACE) and not input_locked:
		_walk_vel.y = 5.6
	_walk_vel.y -= 16.0 * delta
	a.pos += _walk_vel * delta
	if a.pos.y < floor_y:
		a.pos.y = move_toward(a.pos.y, floor_y, delta * 4.0) if _walk_vel.y <= 0.0 and a.pos.y > floor_y - 0.3 else floor_y
		if a.pos.y <= floor_y + 0.001:
			_walk_vel.y = 0.0
	var flat := Vector2(a.pos.x, a.pos.z)
	flat = city.solids.push_out(flat, PLAYER_R)
	flat.x = clampf(flat.x, -City.extent() - 90.0, City.extent() + 90.0) if a.room == 0 else flat.x
	if a.room == 0:
		flat.y = clampf(flat.y, -City.extent() - 90.0, City.extent() + 90.0)
	a.pos.x = flat.x
	a.pos.z = flat.y
	a.speed = current.length()
	a.yaw = cam_yaw
	a.working = not _fixing.is_empty()
	if a.working:
		_walk_vel = Vector3.ZERO
		a.speed = 0.0


var _walk_vel := Vector3.ZERO


func _drive(delta: float) -> void:
	var axis := _axis()
	var throttle := axis.y
	var steer_in := -axis.x
	var hand := Input.is_key_pressed(KEY_SPACE) and not input_locked
	var yaw: float = van.yaw
	var f2 := Vector2(sin(yaw), cos(yaw))
	var r2 := Vector2(-cos(yaw), sin(yaw))
	var v: Vector2 = van.v
	var fwd := v.dot(f2)
	var side := v.dot(r2)
	var top := biz.van_top()
	var accel := 11.0 + 1.5 * int(biz.van_parts.engine)
	if throttle > 0.0:
		if fwd < -0.5:
			fwd += 26.0 * delta
		elif fwd < top:
			fwd += throttle * accel * (1.0 - maxf(fwd, 0.0) / top * 0.8) * delta
	elif throttle < 0.0:
		if fwd > 0.5:
			fwd -= 24.0 * delta
		elif fwd > -7.0:
			fwd += throttle * accel * 0.55 * delta
	else:
		fwd = move_toward(fwd, 0.0, 3.5 * delta)
	if hand:
		fwd = move_toward(fwd, 0.0, 14.0 * delta)
	var grip := (1.7 if hand else 7.0) * biz.van_grip()
	side *= exp(-grip * delta)
	v = f2 * fwd + r2 * side
	van.steer = lerpf(van.steer, steer_in, minf(delta * 7.0, 1.0))
	var turn: float = van.steer * 1.55 * clampf(absf(fwd) / 5.0, 0.0, 1.0) * (1.0 - 0.4 * clampf(absf(fwd) / top, 0.0, 1.0))
	if hand and absf(fwd) > 4.0:
		turn *= 1.5
	yaw += turn * delta * (1.0 if fwd >= -0.2 else -1.0)
	var p2 := Vector2(van.pos.x, van.pos.z) + v * delta
	# solid things: three circles down the length of the van
	var half := van_half()
	var radius := half.x * 0.92
	var reach := maxf(half.y - radius - 0.1, 0.4)
	var f_new := Vector2(sin(yaw), cos(yaw))
	var hit := 0.0
	for off: float in [reach, 0.0, -reach]:
		var c := p2 + f_new * off
		var q := city.solids.push_out(c, radius)
		var fix := q - c
		if fix.length() > 0.001:
			p2 += fix
			var n := fix.normalized()
			var vn := v.dot(n)
			if vn < 0.0:
				hit = maxf(hit, -vn)
				v -= n * vn * 1.25
	for car: Dictionary in traffic:
		var cp := Vector2(car.pos.x, car.pos.z)
		var d := p2 - cp
		var dist := d.length()
		var min_dist := radius + 1.2 + 0.3
		if dist < min_dist + reach * 0.6 and dist > 0.01:
			# a loose circle test along the van's length against the car
			for off: float in [reach, 0.0, -reach]:
				var c := p2 + f_new * off
				var dd := c - cp
				if dd.length() < min_dist:
					var n := dd.normalized()
					p2 += n * (min_dist - dd.length()) * 0.7
					var vn := v.dot(n)
					if vn < 0.0:
						hit = maxf(hit, -vn)
						v -= n * vn * 1.3
					car.stun = 1.6
					car.speed = 0.0
	var limit := City.extent() + 60.0
	p2.x = clampf(p2.x, -limit, limit)
	p2.y = clampf(p2.y, -limit, limit)
	fwd = v.dot(f_new)
	van.v = v
	van.speed = fwd
	van.yaw = yaw
	van.pos = Vector3(p2.x, lerpf(van.pos.y, ground_y(Vector3(p2.x, 0, p2.y)), minf(delta * 10.0, 1.0)), p2.y)
	if hit > 3.0 and _bump <= 0.0:
		_bump = 0.35
		sfx.play("hit", clampf(hit / 12.0, 0.2, 1.0), 0.6)
		fx_dust(van.pos + van_forward() * (half.y if fwd > 0 else -half.y))
	_bump -= delta
	_apply_van_visual(delta)


func _apply_van_visual(delta: float) -> void:
	var node: Node3D = van.node
	node.position = van.pos
	node.rotation.y = van.yaw
	var parts: Dictionary = van.parts
	van.wheel_spin += float(van.speed) * delta / 0.45
	for w: Node3D in parts.wheels:
		w.rotation.x = van.wheel_spin
	for hub: Node3D in parts.steer:
		hub.rotation.y = float(van.steer) * 0.5
	# the body leans a little in corners and dips when braking
	node.rotation.z = -float(van.steer) * clampf(absf(float(van.speed)) / 24.0, 0.0, 1.0) * 0.035


func fx_dust(at: Vector3) -> void:
	var puff := CPUParticles3D.new()
	puff.position = at + Vector3(0, 0.6, 0)
	puff.emitting = true
	puff.one_shot = true
	puff.amount = 10
	puff.lifetime = 0.7
	puff.explosiveness = 1.0
	puff.direction = Vector3.UP
	puff.spread = 70.0
	puff.initial_velocity_min = 1.5
	puff.initial_velocity_max = 3.5
	puff.gravity = Vector3(0, -2.0, 0)
	var ball := SphereMesh.new()
	ball.radius = 0.25
	ball.height = 0.5
	ball.radial_segments = 5
	ball.rings = 3
	puff.mesh = ball
	puff.material_override = LP.mat(Color(0.8, 0.78, 0.72, 0.8))
	fx_root.add_child(puff)
	get_tree().create_timer(1.2).timeout.connect(puff.queue_free)


# A van someone else is driving is moved from what they send.
var _van_goal := {"pos": Vector3.ZERO, "yaw": 0.0, "have": false, "speed": 0.0, "steer": 0.0}


func _remote_van(delta: float) -> void:
	if int(van.driver) == me:
		return
	if int(van.driver) != 0 and _van_goal.have:
		van.pos = (van.pos as Vector3).lerp(_van_goal.pos, minf(delta * 12.0, 1.0))
		van.yaw = lerp_angle(van.yaw, _van_goal.yaw, minf(delta * 12.0, 1.0))
		van.speed = lerpf(van.speed, _van_goal.speed, minf(delta * 8.0, 1.0))
		van.steer = lerpf(van.steer, _van_goal.steer, minf(delta * 8.0, 1.0))
	else:
		van.speed = move_toward(van.speed, 0.0, 10.0 * delta)
	_apply_van_visual(delta)


# ------------------------------------------------------------------ animation and camera

func _animate_all(delta: float) -> void:
	var mine := me_avatar()
	for id: int in avatars:
		var a: Avatar = avatars[id]
		var n: Plumber = a.node
		if id != me:
			if a.seat < 0:
				var before := a.pos
				a.pos = a.pos.lerp(a.target, minf(delta * 12.0, 1.0))
				a.yaw = lerp_angle(a.yaw, a.target_yaw, minf(delta * 12.0, 1.0))
				a.speed = Vector2(a.pos.x - before.x, a.pos.z - before.z).length() / maxf(delta, 0.001)
		if a.seat >= 0:
			var seat_node: Node3D = (van.parts.seats as Array)[mini(a.seat, (van.parts.seats as Array).size() - 1)]
			a.pos = seat_node.global_position + Vector3(0, -0.25, 0)
			a.yaw = van.yaw
			n.pose("sit")
		elif a.working:
			n.pose("work")
		elif not a.carry.is_empty():
			n.pose("carry")
		else:
			n.pose("")
		n.position = a.pos
		n.rotation.y = a.yaw
		n.visible = a.room == mine.room and not (id == me and a.seat < 0)
		n.carrying = not a.carry.is_empty()
		n.animate(delta, a.speed if a.seat < 0 else 0.0)
		_update_item(a)
		a.label.visible = id != me and n.visible


func _update_item(a: Avatar) -> void:
	var first := a == me_avatar() and a.seat < 0
	var host: Node3D = fp.hand if first else a.node
	var holder := host.get_node_or_null("item") as Node3D
	var other := (a.node if first else fp.hand).get_node_or_null("item") as Node3D
	if other and a == me_avatar():
		other.visible = false
	if a.carry.is_empty():
		if holder:
			holder.visible = false
		return
	var want: String = a.carry[0]
	if holder == null:
		holder = Node3D.new()
		holder.name = "item"
		host.add_child(holder)
		holder.set_meta("kind", "")
	if holder.get_meta("kind") != want:
		for child in holder.get_children():
			child.queue_free()
		holder.set_meta("kind", want)
		if want == "pipe":
			LP.prism(holder, 8, 0.1, 0.1, 1.2, Color(0.85, 0.52, 0.28), Vector3.ZERO, Vector3(PI / 2, 0, 0))
			LP.prism(holder, 8, 0.12, 0.12, 0.1, Color(0.8, 0.8, 0.85), Vector3(0, 0, 0.55), Vector3(PI / 2, 0, 0))
		else:
			holder.add_child(Interior.make_item(want))
	holder.visible = true
	if first:
		holder.position = Vector3(0, 0.02, -0.06)
		holder.rotation = Vector3(0.0, 0.25, 0.0)
		holder.scale = Vector3.ONE * 0.7
	else:
		holder.position = Vector3(0, 1.0, 0.6)
		holder.rotation = Vector3.ZERO
		holder.scale = Vector3.ONE


var _cam_pos := Vector3.ZERO


func _camera(delta: float) -> void:
	var a := me_avatar()
	var focus := a.pos + Vector3(0, 1.5, 0)
	var dist := cam_dist
	var pitch := cam_pitch
	var fps := a.seat < 0
	if fps:
		focus = a.pos
	elif a.seat >= 0:
		focus = (van.pos as Vector3) + Vector3(0, 1.8, 0)
		dist = cam_dist + 5.0
		if int(van.driver) == me and absf(float(van.speed)) > 2.0 and not Input.is_key_pressed(KEY_CTRL):
			cam_yaw = lerp_angle(cam_yaw, float(van.yaw) + (PI if van.speed < -1.0 else 0.0), minf(delta * 2.2, 1.0))
		pitch = clampf(cam_pitch, 0.1, 0.9)
	var look := Vector3(sin(cam_yaw) * cos(pitch), -sin(pitch), cos(cam_yaw) * cos(pitch))
	fp.visible = fps
	if fps:
		camera.fov = lerpf(camera.fov, 76.0, minf(delta * 6.0, 1.0))
		var bob := sin(Time.get_ticks_msec() * 0.012) * 0.035 * clampf(a.speed / 5.0, 0.0, 1.0)
		camera.global_position = a.pos + Vector3(0, 1.62 + bob, 0)
		camera.look_at(camera.global_position + look, Vector3.UP)
		camera.rotate_object_local(Vector3(0, 0, 1), sin(Time.get_ticks_msec() * 0.006) * 0.004 * clampf(a.speed / 5.0, 0.0, 1.0))
		fp.animate(delta, _mouse_delta, a.speed, not _prompt.is_empty() and bool(_prompt.get("enabled", false)), _using, a.working or not _fixing.is_empty(), Time.get_ticks_msec() * 0.001)
		_mouse_delta = Vector2.ZERO
		_using = false
		_cam_pos = camera.global_position
		_sun_and_sound()
		return
	var wanted := focus - look * dist
	if a.room == 0:
		# stop the camera inside a building by pulling it in along the line
		var steps := 10
		for i in range(steps, 0, -1):
			var t := float(i) / steps
			var p := focus - look * dist * t
			var p2 := Vector2(p.x, p.z)
			if not city.solids.blocked(p2, 0.2) and p.y > 0.4:
				wanted = focus - look * dist * minf(t + 0.0, 1.0)
				break
			wanted = focus - look * dist * (t - 0.1)
	camera.fov = lerpf(camera.fov, 62.0, minf(delta * 6.0, 1.0))
	_cam_pos = _cam_pos.lerp(wanted, minf(delta * 14.0, 1.0)) if _cam_pos.distance_to(wanted) < 30.0 else wanted
	camera.global_position = _cam_pos
	camera.look_at(focus, Vector3.UP)
	_sun_and_sound()


func _sun_and_sound() -> void:
	# the sun follows the working day: golden morning, white noon, orange evening
	var day := biz.daylight()
	sun.rotation_degrees = Vector3(lerpf(-18.0, -150.0, day) if false else -(18.0 + sin(day * PI) * 52.0), 40.0 + day * 60.0, 0)
	var warm := 1.0 - sin(day * PI)
	sun.light_color = Color(1.0, 0.95 - warm * 0.2, 0.88 - warm * 0.4)
	sun.light_energy = 1.0 + (1.0 - warm) * 0.25
	environment.fog_light_color = Color(0.74, 0.72, 0.7).lerp(Color(0.85, 0.6, 0.45), warm * 0.8)
	environment.ambient_light_energy = 0.9 - warm * 0.25
	if me_avatar().seat >= 0 and int(van.driver) == me:
		sfx.loop("engine", clampf(0.2 + absf(float(van.speed)) / 40.0, 0.2, 0.55), 0.55 + absf(float(van.speed)) / 22.0)
	else:
		sfx.loop("engine", 0.0)


# ------------------------------------------------------------------ what you can do right here

func prompt() -> Dictionary:
	return _prompt


func _update_prompt() -> void:
	_prompt = {}
	if input_locked:
		return
	var a := me_avatar()
	if a.seat >= 0:
		if absf(float(van.speed)) < 6.0:
			_prompt = {"text": "Get out", "enabled": true, "call": _leave_van}
		return
	if a.room != 0:
		_room_prompt(a)
		return
	var best := 1e9
	# the van: the back is the parts shelf, the rest is the door
	var rear: Vector3 = van_point(Vector3(0, 0, -van_half().y - 0.9))
	var d_rear := Vector2(a.pos.x - rear.x, a.pos.z - rear.z).length()
	if d_rear < 2.4:
		var need := _part_needed()
		if a.carry.size() >= biz.carry_limit():
			_prompt = {"text": "Put the %s back on the shelf" % Biz.PART_NAMES[a.carry[a.carry.size() - 1]].to_lower(), "enabled": true, "call": _shelf_return}
		elif need != "":
			_prompt = {"text": "Take a %s" % Biz.PART_NAMES[need].to_lower(), "enabled": true, "call": _shelf_take.bind(need)}
		elif not a.carry.is_empty():
			_prompt = {"text": "Put the %s back on the shelf" % Biz.PART_NAMES[a.carry[a.carry.size() - 1]].to_lower(), "enabled": true, "call": _shelf_return}
		else:
			_prompt = {"text": "Parts shelf: nothing needed right now", "enabled": false, "call": Callable()}
		best = d_rear
	var d_van := Vector2(a.pos.x - van.pos.x, a.pos.z - van.pos.z).length()
	if d_van < van_half().y + 2.2 and d_van < best and d_rear >= 2.4:
		_prompt = {"text": "Get in the van", "enabled": true, "call": _enter_van}
		best = d_van
	var shop := city.shop_door
	var d_shop := Vector2(a.pos.x - shop.x, a.pos.z - shop.z).length()
	if d_shop < 4.0 and d_shop < best:
		_prompt = {"text": "Go into the hardware store", "enabled": true, "call": func() -> void: open_shop.emit()}
		best = d_shop


signal open_shop


func _interact() -> void:
	if _prompt.is_empty() or not _prompt.enabled:
		return
	(_prompt.call as Callable).call()
	_update_prompt()


## What spare part does a broken fault need that nobody is carrying yet?
func _part_needed() -> String:
	var carried := {}
	for id: int in avatars:
		for item: String in (avatars[id] as Avatar).carry:
			carried[item] = int(carried.get(item, 0)) + 1
	var wanted := {}
	for job: Dictionary in biz.jobs:
		for fault: Dictionary in job.faults:
			var part: String = Biz.FAULTS[fault.type].part
			if part != "" and fault.state != "fixed" and not fault.part:
				wanted[part] = int(wanted.get(part, 0)) + 1
	for part: String in wanted:
		if int(wanted[part]) > int(carried.get(part, 0)):
			return part
	return ""


## Is `at` in front of you, roughly where the crosshair points?
func _facing(a: Avatar, at: Vector3, min_dot: float) -> bool:
	var to := Vector3(at.x - a.pos.x, 0, at.z - a.pos.z)
	if to.length() < 0.9:
		return true
	var fwd := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	return fwd.dot(to.normalized()) >= min_dot


func _cupboard_take(c: Dictionary) -> void:
	var items: Array = c.items
	if items.is_empty():
		return
	me_avatar().carry.append(items.pop_front())
	var nodes: Array = c.nodes
	if not nodes.is_empty():
		(nodes.pop_front() as Node3D).queue_free()
	sfx.play("pickup", 0.7, 1.1)


func _shelf_take(part: String) -> void:
	me_avatar().carry.append(part)
	sfx.play("pickup", 0.6)


func _shelf_return() -> void:
	if not me_avatar().carry.is_empty():
		me_avatar().carry.pop_back()
		sfx.play("pickup", 0.5, 0.8)


func _enter_van() -> void:
	ask("seat", {"enter": true})


func _leave_van() -> void:
	ask("seat", {"enter": false})


func _room_prompt(a: Avatar) -> void:
	var info: Dictionary = rooms.get(a.room, {})
	var job := biz.job_by_id(a.room)
	if info.is_empty() or job.is_empty():
		return
	var best := 1e9
	var valve_at: Vector3 = info.valve
	var d_valve := Vector2(a.pos.x - valve_at.x, a.pos.z - valve_at.z).length()
	if d_valve < 2.0 and d_valve < best:
		_prompt = {"text": "Turn the main valve %s" % ("on" if job.valve else "off"), "enabled": true,
				"call": func() -> void: ask("valve", {"job": a.room, "on": not job.valve})}
		best = d_valve
	for c: Dictionary in info.get("cupboards", []):
		var w: Vector3 = c.world
		var dc := Vector2(a.pos.x - w.x, a.pos.z - w.z).length()
		if dc >= 2.0 or dc >= best or not _facing(a, w, 0.4):
			continue
		best = dc
		var items: Array = c.items
		var what := str(c.name).to_lower()
		if bool(c.open) and not items.is_empty():
			var part: String = items[0]
			if a.carry.size() >= biz.carry_limit():
				_prompt = {"text": "Your hands are full: put something back first", "enabled": false, "call": Callable()}
			else:
				_prompt = {"text": "Take the %s" % Biz.PART_NAMES.get(part, part).to_lower(), "enabled": true, "call": _cupboard_take.bind(c)}
		elif bool(c.open):
			_prompt = {"text": "Close the %s" % what, "enabled": true, "call": func() -> void:
				Interior.set_open(c, false)
				sfx.play("pickup", 0.4, 0.7)}
		else:
			_prompt = {"text": "Open the %s" % what, "enabled": true, "call": func() -> void:
				Interior.set_open(c, true)
				sfx.play("pickup", 0.5, 0.9)}
	for i in (info.spots as Array).size():
		var spot: Dictionary = info.spots[i]
		var at: Vector3 = spot.pos
		var d := Vector2(a.pos.x - at.x, a.pos.z - at.z).length()
		if d >= 2.1 or d >= best or not _facing(a, (spot.node as Node3D).global_position, 0.3):
			continue
		var fault: Dictionary = job.faults[i]
		if fault.state == "fixed":
			continue
		var def: Dictionary = Biz.FAULTS[fault.type]
		best = d
		if def.valve and not job.valve:
			_prompt = {"text": "Water is still running: turn off the main valve first", "enabled": false, "call": Callable()}
		elif def.part != "" and not fault.part:
			if def.part in a.carry:
				_prompt = {"text": "Fit the %s" % Biz.PART_NAMES[def.part].to_lower(), "enabled": true,
						"call": func() -> void:
							a.carry.erase(def.part)
							ask("part", {"job": a.room, "fault": i})
							sfx.play("pickup", 0.7, 1.2)}
			else:
				_prompt = {"text": "Needs a %s: look in the cupboards, or the shelf at the back of the van" % Biz.PART_NAMES[def.part].to_lower(), "enabled": false, "call": Callable()}
		else:
			_prompt = {"text": "%s: %s" % [def.name, "use the " + Biz.TOOLS[def.tool].name.to_lower()], "enabled": true,
					"call": _begin_fix.bind(a.room, i)}


# ------------------------------------------------------------------ going into a house

var _door_armed := true      # walking up to a customer's door opens it; after leaving you must step away before it opens again


## You just walk in: the door is an open doorway, the house is cut away as you step over the threshold, and
## nothing moves you. Walking back out past the front wall puts the house back.
func _auto_doors() -> void:
	var a := me_avatar()
	if a.seat >= 0 or input_locked:
		return
	if a.room != 0:
		var info: Dictionary = rooms.get(a.room, {})
		if info.is_empty():
			return
		var local := (a.pos - (info.origin as Vector3)).rotated(Vector3.UP, -float(info.yaw))
		if local.z > Interior.D * 0.5 + 3.0:
			_exit_room()
		return
	var away := true
	for job: Dictionary in biz.jobs:
		var addr: Dictionary = city.addresses[int(job.address)]
		var face: Vector3 = addr.face
		var off: Vector3 = a.pos - (addr.door as Vector3)
		var fwd := off.dot(face)                    # beyond the door point, away from the house
		var side := absf(off.dot(Vector3(face.z, 0, -face.x)))
		if side < 6.0 and fwd > -4.0 and fwd < 2.0:
			away = false
		if _door_armed and side < 2.5 and fwd < -0.6 and fwd > -3.0:
			_enter_room(int(job.id))
			return
	if away:
		_door_armed = true


func _enter_room(job_id: int) -> void:
	var job := biz.job_by_id(job_id)
	if job.is_empty():
		return
	var a := me_avatar()
	var addr: Dictionary = city.addresses[int(job.address)]
	if not rooms.has(job_id):
		# the room stands where the house stands, front to the street; the house model is hidden while you are inside
		var face: Vector3 = addr.face
		var centre := (addr.at as Vector3) + face * (float(addr.d) * 0.5 - Interior.D * 0.5) + Vector3(0, 0.35, 0)
		rooms[job_id] = Interior.build(self, job, city.solids, int(city.seed_), centre, float(addr.turn))
	city.set_house_open(int(job.address), true)
	var info: Dictionary = rooms[job_id]
	info["address"] = int(job.address)
	a.room = job_id
	Interior.refresh(info, job, Time.get_ticks_msec() * 0.001)
	ask("enter", {"job": job_id})
	sfx.play("pickup", 0.5, 0.7)


func _exit_room() -> void:
	var a := me_avatar()
	var id := a.room
	if id == 0:
		return
	a.room = 0
	_door_armed = false
	_drop_room(id)
	ask("leave", {"job": id})


func _drop_room(id: int) -> void:
	if rooms.has(id):
		city.set_house_open(int(rooms[id].address), false)
		(rooms[id].root as Node3D).queue_free()
		city.solids.remove_group(Interior.group_for(id))
		rooms.erase(id)


# ------------------------------------------------------------------ repairing

const SEQUENCES := {"leak": ["wrench"], "clog": ["plunger"], "burst": ["cutter", "pipes"], "boiler": ["wrench", "pressure"], "tap": ["wrench"], "radiator": ["key"], "paint": ["roller"], "flush": ["wrench"], "blockage": ["plunger", "cutter"]}


func _begin_fix(job_id: int, index: int) -> void:
	var job := biz.job_by_id(job_id)
	if job.is_empty() or _fix == null:
		return
	var fault: Dictionary = job.faults[index]
	_fixing = {"job": job_id, "fault": index, "seq": SEQUENCES[fault.type], "step": 0, "scores": [], "hard": fault.hard}
	input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_next_fix_step()


func _next_fix_step() -> void:
	var seq: Array = _fixing.seq
	var kind: String = seq[int(_fixing.step)]
	var tool_key: String = {"wrench": "wrench", "plunger": "plunger", "cutter": "cutter", "pressure": "wrench", "pipes": "wrench", "key": "key", "roller": "roller"}[kind]
	_fix.start(kind, biz.sweet_spot(tool_key, bool(_fixing.hard)) + (0.1 if kind == "pressure" else 0.0), bool(_fixing.hard))
	sfx.play("pickup", 0.5, 0.9)


func _fix_finished(score: float) -> void:
	if _fixing.is_empty():
		return
	(_fixing.scores as Array).append(score)
	_fixing.step += 1
	sfx.play("buy", 0.4, 1.4)
	if int(_fixing.step) < (_fixing.seq as Array).size():
		_next_fix_step()
		return
	var sum := 0.0
	for s: float in _fixing.scores:
		sum += s
	var avg := sum / (_fixing.scores as Array).size()
	ask("fixed", {"job": _fixing.job, "fault": _fixing.fault, "score": avg})
	_stop_fix()


func _fix_cancelled() -> void:
	_stop_fix()


func _stop_fix() -> void:
	_fixing = {}
	input_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	me_avatar().working = false


# ------------------------------------------------------------------ doing things to shared stuff

## Ask for something to happen to the business or the van. On the host it happens at once.
func ask(action: String, args := {}) -> void:
	if is_host():
		_do(me, action, args)
	else:
		_send_host("_rpc_ask", [action, args])


func _do(sender: int, action: String, args: Dictionary) -> void:
	match action:
		"enter":
			var id := int(args.get("job", 0))
			if not active_peers.has(id):
				active_peers[id] = []
			if not sender in active_peers[id]:
				active_peers[id].append(sender)
		"leave":
			var id := int(args.get("job", 0))
			if active_peers.has(id):
				active_peers[id].erase(sender)
				if (active_peers[id] as Array).is_empty():
					active_peers.erase(id)
		"valve":
			var job := biz.job_by_id(int(args.get("job", 0)))
			if not job.is_empty():
				job.valve = bool(args.get("on", false))
				_event("sound", {"name": "hit", "loud": 0.5, "pitch": 0.5})
		"part":
			var job := biz.job_by_id(int(args.get("job", 0)))
			var index := int(args.get("fault", -1))
			if not job.is_empty() and index >= 0 and index < (job.faults as Array).size():
				job.faults[index].part = true
		"fixed":
			var job := biz.job_by_id(int(args.get("job", 0)))
			var index := int(args.get("fault", -1))
			if job.is_empty() or index < 0 or index >= (job.faults as Array).size():
				return
			var fault: Dictionary = job.faults[index]
			if fault.state == "fixed":
				return
			fault.state = "fixed"
			(job.scores as Array).append(clampf(float(args.get("score", 0.6)), 0.0, 1.0))
			_event("sound", {"name": "buy", "loud": 0.6, "pitch": 1.0})
			if biz.fixed_all(job):
				_finish_job(int(job.id))
		"seat":
			_seat_request(sender, bool(args.get("enter", true)))
		"buyup":
			var kind: String = str(args.get("kind", ""))
			var key: String = str(args.get("key", ""))
			var ok := false
			if (kind == "tool" and Biz.TOOLS.has(key)) or (kind == "van" and Biz.VAN_PARTS.has(key)):
				ok = biz.buy_upgrade(kind, key)
			_event_to(sender, "toast", {"text": "Upgrade bought!" if ok else "Not enough money", "colour": "#7CFF8A" if ok else "#FF8A7C"})
			if ok:
				_event("sound", {"name": "buy", "loud": 0.8, "pitch": 1.0})
		"buyvan":
			var kind: String = str(args.get("kind", ""))
			var before := biz.van_kind
			var ok := biz.buy_van(kind)
			_event_to(sender, "toast", {"text": "Now driving the %s" % VanModel.KINDS[biz.van_kind].name if ok else "Not enough money", "colour": "#7CFF8A" if ok else "#FF8A7C"})
			if ok and biz.van_kind != before:
				if int(van.driver) != 0 or (van.seats as Array).any(func(s: int) -> bool: return s != 0):
					biz.van_kind = before
					_event_to(sender, "toast", {"text": "Everybody has to get out of the van first", "colour": "#FF8A7C"})
				else:
					_event("van", {"kind": biz.van_kind})
	_dirty = true


func _seat_request(sender: int, enter: bool) -> void:
	var seats: Array = van.seats
	for i in seats.size():
		if int(seats[i]) == sender:
			seats[i] = 0
	if enter:
		var chosen := -1
		for i in seats.size():
			if int(seats[i]) == 0:
				chosen = i
				break
		if chosen >= 0:
			seats[chosen] = sender
	var driver := int(seats[0]) if seats.size() > 0 else 0
	_event("seats", {"seats": seats, "driver": driver})


func _finish_job(job_id: int) -> void:
	var job := biz.job_by_id(job_id).duplicate(true)
	var addr: Dictionary = city.addresses[int(job.address)]
	var who := biz.customer_name(job)
	var r := biz.finish(job_id)
	if r.is_empty():
		return
	r["customer"] = who
	r["address"] = addr.name
	r["job"] = job_id
	active_peers.erase(job_id)
	_event("paid", r)
	saved_needed.emit()


func _end_day() -> void:
	var summary := {"day": biz.day, "money": biz.money, "done": int(biz.stats.done), "earned": int(biz.stats.earned), "rep": biz.rep}
	biz.new_day()
	biz.top_up(city.addresses)
	_event("day", summary)
	saved_needed.emit()


# ------------------------------------------------------------------ events: host says, everybody does

func _event(kind: String, data: Dictionary) -> void:
	_on_event(kind, data)
	if online:
		_send_all("_rpc_event", [kind, data])


func _event_to(peer: int, kind: String, data: Dictionary) -> void:
	if peer == me:
		_on_event(kind, data)
	elif online:
		callv("rpc_id", [peer, "_rpc_event", kind, data])


func _on_event(kind: String, data: Dictionary) -> void:
	match kind:
		"toast":
			toast.emit(str(data.get("text", "")), Color(str(data.get("colour", "#FFFFFF"))))
		"sound":
			sfx.play(str(data.get("name", "pickup")), float(data.get("loud", 0.6)), float(data.get("pitch", 1.0)))
		"paid":
			receipt.emit(data)
			sfx.play("buy", 1.0, 1.0)
			_finalize_room(int(data.get("job", 0)))
		"seats":
			_apply_seats(data.get("seats", []), int(data.get("driver", 0)))
		"van":
			_make_van(str(data.get("kind", "van")), van.pos, van.yaw)
		"day":
			day_ended.emit(data)
		"evict":
			if me_avatar().room == int(data.get("job", -1)):
				toast.emit("The customer gave up and sent you away", Color(1.0, 0.6, 0.5))
				_exit_room()
			_drop_room(int(data.get("job", -1)))


func _apply_seats(seats: Array, driver: int) -> void:
	var before: Array = (van.seats as Array).duplicate()
	van.seats = seats.duplicate()
	van.driver = driver
	for id: int in avatars:
		var a: Avatar = avatars[id]
		var now := -1
		for i in seats.size():
			if int(seats[i]) == id:
				now = i
		if now >= 0 and a.seat < 0:
			a.room = 0
			if id == me:
				_walk_vel = Vector3.ZERO
				cam_yaw = van.yaw
		elif now < 0 and a.seat >= 0:
			var half := van_half()
			var side := -1.0 if a.seat % 2 == 0 else 1.0
			var p := van_point(Vector3(side * (half.x + 1.1), 0, 0.2 if a.seat < 2 else -0.8))
			var q := city.solids.push_out(Vector2(p.x, p.z), PLAYER_R)
			a.pos = Vector3(q.x, ground_y(p), q.y)
			a.target = a.pos
			a.yaw = van.yaw
			if id == me:
				_walk_vel = Vector3.ZERO
				cam_yaw = van.yaw
		a.seat = now
	if int(before[0]) == me and driver != me:
		van.v = Vector2.ZERO
		van.speed = 0.0
		_send_all("_rpc_van", [van.pos, van.yaw, 0.0, 0.0, false])


func _finalize_room(job_id: int) -> void:
	if not rooms.has(job_id):
		return
	var info: Dictionary = rooms[job_id]
	var fake: Dictionary = (info.get("last_job", {}) as Dictionary).duplicate(true)
	if fake.is_empty():
		return
	for f: Dictionary in fake.faults:
		f.state = "fixed"
	fake.valve = true
	info["last_job"] = fake


# ------------------------------------------------------------------ jobs on the map

func _job_added(job: Dictionary) -> void:
	if beacons.has(int(job.id)):
		return
	var addr: Dictionary = city.addresses[int(job.address)]
	var root := Node3D.new()
	root.position = (addr.door as Vector3) + Vector3(0, 0.1, 0)
	var colour := Color(1.0, 0.35, 0.3, 0.28) if job.urgent else Color(1.0, 0.85, 0.2, 0.28)
	LP.prism(root, 8, 1.1, 0.8, 70.0, colour, Vector3(0, 35.0, 0), Vector3.ZERO, 0.6).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gem := Node3D.new()
	gem.name = "gem"
	gem.position = Vector3(0, 4.6, 0)
	root.add_child(gem)
	LP.prism(gem, 4, 0.7, 0.0, 0.8, colour.lightened(0.3), Vector3(0, 0.4, 0), Vector3.ZERO, 1.5)
	LP.prism(gem, 4, 0.7, 0.0, 0.8, colour.lightened(0.3), Vector3(0, -0.4, 0), Vector3(PI, 0, 0), 1.5)
	var label := Label3D.new()
	label.text = "%s\n%s" % [biz.customer_name(job), "URGENT!" if job.urgent else addr.name]
	label.pixel_size = 0.013
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 10
	label.position = Vector3(0, 6.6, 0)
	label.no_depth_test = true
	label.fixed_size = false
	root.add_child(label)
	add_child(root)
	beacons[int(job.id)] = root


func _sync_jobs() -> void:
	var present := {}
	for job: Dictionary in biz.jobs:
		present[int(job.id)] = true
		if not beacons.has(int(job.id)):
			_job_added(job)
			if not is_host():
				toast.emit("New job: %s, %s" % [biz.customer_name(job), (city.addresses[int(job.address)] as Dictionary).name], Color(1.0, 0.9, 0.5))
	for id: int in beacons.keys():
		if not present.has(id):
			(beacons[id] as Node3D).queue_free()
			beacons.erase(id)
			if waypoint == id:
				waypoint = 0
	for id: int in rooms.keys():
		var info: Dictionary = rooms[id]
		var job := biz.job_by_id(id)
		if not job.is_empty():
			info["last_job"] = job
			Interior.refresh(info, job, Time.get_ticks_msec() * 0.001)
		elif info.has("last_job"):
			Interior.refresh(info, info.last_job, Time.get_ticks_msec() * 0.001)


func _process(delta: float) -> void:
	if avatars.is_empty():
		return
	_sync_jobs()
	var t := Time.get_ticks_msec() * 0.001
	for id: int in beacons:
		var root: Node3D = beacons[id]
		var gem := root.get_node("gem") as Node3D
		gem.rotation.y = t * 1.4
		gem.position.y = 4.6 + sin(t * 2.0 + id) * 0.25
		var s := 1.0 + (0.5 if id == waypoint else 0.0)
		root.scale = Vector3(s, 1.0, s)
		# up close (and indoors) the glow only gets in the way
		var mine := me_avatar()
		root.visible = mine.room == 0 and Vector2(mine.pos.x - root.global_position.x, mine.pos.z - root.global_position.z).length() > 14.0
	if is_host():
		_clock_news -= delta


# ------------------------------------------------------------------ the host's world

var _spawn_timer := 10.0


func _host_tick(delta: float) -> void:
	var ids: Array = []
	for id: int in active_peers:
		if not (active_peers[id] as Array).is_empty():
			ids.append(id)
	var before: Array = []
	for job: Dictionary in biz.jobs:
		before.append(int(job.id))
	for line in biz.advance(delta, ids):
		_event("toast", {"text": line, "colour": "#FF9A7C"})
	for id: int in before:
		if biz.job_index(id) < 0 and not rooms.has(-1) and active_peers.has(id) == false:
			pass
	for id: int in before:
		if biz.job_index(id) < 0:
			_event("evict", {"job": id})
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = 14.0
		for job in biz.top_up(city.addresses):
			_event("toast", {"text": "New job: %s, %s" % [biz.customer_name(job), (city.addresses[int(job.address)] as Dictionary).name], "colour": "#FFE680"})
	if biz.day_over():
		_end_day()
	_sim_traffic(delta)


const CAR_KINDS := ["car", "car", "car", "cab", "car", "bus", "car"]
const CAR_COLOURS := [Color(0.85, 0.2, 0.2), Color(0.2, 0.45, 0.85), Color(0.25, 0.7, 0.4), Color(0.9, 0.9, 0.9), Color(0.3, 0.3, 0.35), Color(0.9, 0.55, 0.15), Color(0.6, 0.3, 0.7)]


func _spawn_traffic() -> void:
	var local := RandomNumberGenerator.new()
	local.seed = city.seed_ + 99
	for i in 16:
		var line := local.randi_range(-City.HALF - 1, City.HALF)
		var c := {"axis": local.randi() % 2, "line": line, "dir": 1 if local.randf() < 0.5 else -1,
				"s": local.randf_range(-City.extent(), City.extent()), "speed": 0.0, "stun": 0.0, "last_k": -99, "cruise": local.randf_range(7.0, 11.0),
				"kind": i % CAR_KINDS.size(), "pos": Vector3.ZERO, "yaw": 0.0}
		_car_node(c, i)
		traffic.append(c)
		_car_place(c)


const KIT_CARS := ["car_taxi", "car_sedan", "car_hatchback", "car_stationwagon", "car_sedan", "bus", "car_police"]


func _car_node(c: Dictionary, index: int) -> void:
	var kind: String = CAR_KINDS[int(c.kind)]
	if kind != "bus":
		var model := Kit.node(Kit.CITY % KIT_CARS[int(c.kind)], 4.6)
		add_child(model)
		c["node"] = model
		c["parts"] = {"root": model, "wheels": [], "steer": [], "seats": [], "half": Vector2(0.9, 2.2)}
		c["half"] = 2.2
		return
	var parts := VanModel.build(kind, CAR_COLOURS[(index * 3) % CAR_COLOURS.size()], Color(0.9, 0.9, 0.9))
	add_child(parts.root)
	c["node"] = parts.root
	c["parts"] = parts
	c["half"] = (parts.half as Vector2).y


func _car_place(c: Dictionary) -> void:
	var street := City.street_at(int(c.line))
	if int(c.axis) == 0:
		c.pos = Vector3(c.s, 0.03, street + int(c.dir) * 1.9)
		c.yaw = PI * 0.5 if int(c.dir) > 0 else -PI * 0.5
	else:
		c.pos = Vector3(street - int(c.dir) * 1.9, 0.03, c.s)
		c.yaw = 0.0 if int(c.dir) > 0 else PI
	(c.node as Node3D).position = c.pos
	(c.node as Node3D).rotation.y = c.yaw


func _sim_traffic(delta: float) -> void:
	var limit := City.extent() + 20.0
	for c: Dictionary in traffic:
		var forward := Vector3(sin(c.yaw), 0, cos(c.yaw))
		var want := float(c.cruise)
		# look ahead for anything in the lane
		var ahead := 99.0
		var targets: Array = []
		for o: Dictionary in traffic:
			if not is_same(o, c):
				targets.append(o.pos)
		targets.append(van.pos)
		for p: Vector3 in targets:
			var d := p - (c.pos as Vector3)
			var along := d.dot(forward)
			var lateral := absf(d.dot(Vector3(-forward.z, 0, forward.x)))
			if along > 0.5 and along < 16.0 and lateral < 2.3:
				ahead = minf(ahead, along)
		for id: int in avatars:
			var a: Avatar = avatars[id]
			if a.room != 0 or a.seat >= 0:
				continue
			var d := a.pos - (c.pos as Vector3)
			var along := d.dot(forward)
			if along > 0.5 and along < 12.0 and absf(d.dot(Vector3(-forward.z, 0, forward.x))) < 1.8:
				ahead = minf(ahead, along)
		if ahead < 14.0:
			want = clampf((ahead - 5.0) * 1.2, 0.0, want)
		if float(c.stun) > 0.0:
			c.stun -= delta
			want = 0.0
		c.speed = move_toward(float(c.speed), want, (9.0 if want < c.speed else 4.0) * delta)
		var before: float = c.s
		c.s += float(c.dir) * float(c.speed) * delta
		# at crossings, sometimes turn
		var k0 := int(floor((minf(before, c.s) - City.CELL * 0.5) / City.CELL)) + 1
		var k1 := int(floor((maxf(before, c.s) - City.CELL * 0.5) / City.CELL)) + 1
		if k1 > k0 or (before < City.street_at(k1) and c.s >= City.street_at(k1)) or (before > City.street_at(k1) and c.s <= City.street_at(k1)):
			var k := k1 if (c.dir > 0) else k0 + 0
			k = clampi(k if absf(City.street_at(k) - c.s) < absf(City.street_at(clampi(k1, -City.HALF - 1, City.HALF)) - c.s) else k1, -City.HALF - 1, City.HALF)
			if k != c.last_k and absf(City.street_at(k) - c.s) < 2.5:
				c.last_k = k
				if rng.randf() < 0.3 and float(c.speed) < 14.0:
					var crossing := City.street_at(int(c.line))
					c.axis = 1 - int(c.axis)
					c.line = k
					c.dir = 1 if rng.randf() < 0.5 else -1
					c.s = crossing
		if absf(c.s) > limit:
			c.dir = -int(c.dir)
			c.s = clampf(c.s, -limit, limit)
		_car_place(c)
		for w: Node3D in c.parts.wheels:
			w.rotation.x += float(c.speed) * delta * float(c.dir) * 0.0 + float(c.speed) * delta / 0.4


# ------------------------------------------------------------------ the network
# Nothing here runs in single player. Every peer has this node at the same path (Main/Game).

func _send_all(method: String, args: Array) -> void:
	if online:
		callv("rpc", [method] + args)


func _send_host(method: String, args: Array) -> void:
	if online:
		callv("rpc_id", [1, method] + args)


func start_online() -> void:
	online = true
	me = multiplayer.get_unique_id()


## A client tells the host what its plumber looks like once its game is up.
func announce(look: Dictionary) -> void:
	if not is_host():
		_send_host("_rpc_look", [look])


func peer_left(id: int) -> void:
	if active_peers.size() > 0:
		for job_id: int in active_peers.keys():
			(active_peers[job_id] as Array).erase(id)
	_seat_request(id, false) if is_host() else null
	_remove_avatar(id)


func _net_send(delta: float) -> void:
	if not online:
		return
	_since_pose -= delta
	if _since_pose <= 0.0:
		_since_pose = 0.05
		var a := me_avatar()
		_send_all("_rpc_pose", [a.pos, a.yaw, a.room, a.speed, a.working, a.carry])
		if int(van.driver) == me:
			_send_all("_rpc_van", [van.pos, van.yaw, van.speed, van.steer, true])
	if is_host():
		_since_state -= delta
		if _since_state <= 0.0:
			_since_state = 0.5
			_send_all("_rpc_state", [biz.to_dict(), waypoint])
		_since_traffic -= delta
		if _since_traffic <= 0.0:
			_since_traffic = 0.1
			var packed := PackedFloat32Array()
			for c: Dictionary in traffic:
				packed.append_array(PackedFloat32Array([c.pos.x, c.pos.z, c.yaw, c.speed]))
			_send_all("_rpc_traffic", [packed])


@rpc("any_peer", "reliable")
func _rpc_look(look: Dictionary) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	_add_avatar(id, look)
	# tell the newcomer about everybody, and everybody about the newcomer
	for other: int in avatars:
		if other != id:
			callv("rpc_id", [id, "_rpc_join", other, (avatars[other] as Avatar).look])
	_send_all("_rpc_join", [id, avatars[id].look])
	callv("rpc_id", [id, "_rpc_seats", van.seats, van.driver, van.kind])


@rpc("authority", "reliable")
func _rpc_join(id: int, look: Dictionary) -> void:
	if id != me:
		_add_avatar(id, look)


@rpc("authority", "reliable")
func _rpc_seats(seats: Array, driver: int, kind: String) -> void:
	if kind != van.kind:
		_make_van(kind, van.pos, van.yaw)
	_apply_seats(seats, driver)


@rpc("any_peer", "reliable")
func _rpc_ask(action: String, args: Dictionary) -> void:
	if is_host():
		_do(multiplayer.get_remote_sender_id(), action, args)


@rpc("authority", "reliable")
func _rpc_event(kind: String, data: Dictionary) -> void:
	_on_event(kind, data)


@rpc("authority", "unreliable")
func _rpc_state(data: Dictionary, wp: int) -> void:
	biz.load_dict(data)


@rpc("any_peer", "unreliable")
func _rpc_pose(pos: Vector3, yaw: float, room: int, speed: float, working: bool, carry: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not avatars.has(id):
		return
	var a: Avatar = avatars[id]
	if a.seat < 0:
		a.target = pos
		a.target_yaw = yaw
		if a.pos.distance_to(pos) > 8.0:
			a.pos = pos
	a.room = room
	a.working = working
	a.carry = carry.duplicate()


@rpc("any_peer", "unreliable")
func _rpc_van(pos: Vector3, yaw: float, speed: float, steer: float, _driving: bool) -> void:
	if multiplayer.get_remote_sender_id() != int(van.driver) or int(van.driver) == me:
		return
	_van_goal = {"pos": pos, "yaw": yaw, "have": true, "speed": speed, "steer": steer}


@rpc("authority", "unreliable")
func _rpc_traffic(packed: PackedFloat32Array) -> void:
	for i in mini(traffic.size(), packed.size() / 4):
		var c: Dictionary = traffic[i]
		c.pos = Vector3(packed[i * 4], 0.03, packed[i * 4 + 1])
		c.yaw = packed[i * 4 + 2]
		c.speed = packed[i * 4 + 3]
		(c.node as Node3D).position = c.pos
		(c.node as Node3D).rotation.y = c.yaw


@rpc("any_peer", "unreliable")
func _rpc_honk() -> void:
	sfx.play("horn", 0.6, 1.0)
