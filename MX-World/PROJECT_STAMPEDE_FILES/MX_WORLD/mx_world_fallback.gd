extends Node3D
## MX WORLD - procedural open-world desert/mountain playground for the KMX500 dirt bike.
## Everything (terrain, ramps, rocks, sky, track path, bike) is generated at runtime from SEED.

const BIKE_PATH := "res://PROJECT_STAMPEDE_FILES/MODELS/VEHICLES/DB_KMX500/PREFABS/DB_KMX500.tscn"
const WORLD_SIZE := 2400.0        # metres per side
const CELLS := 400                # grid cells per side (6 m)
const MAX_H := 95.0
const SEED := 20260716
const DUST_LAYER_BIT := 1 << 5    # physics layer 6 "dust" (GlobalVariables.dustLayer)
const ENV_LAYER_BIT := 1          # physics layer 1 "environment"

var noise := FastNoiseLite.new()
var ridge := FastNoiseLite.new()
var heights := PackedFloat32Array()
var bike: Node = null
var spawn_pos := Vector3.ZERO
var hud: Label
var rng := RandomNumberGenerator.new()
var _t := 0.0

func ground_h(x: float, z: float) -> float:
	var n := noise.get_noise_2d(x, z) * 0.5 + 0.5          # 0..1
	var r := 1.0 - absf(ridge.get_noise_2d(x * 0.6, z * 0.6)) # ridged mountains
	var d := Vector2(x, z).length() / (WORLD_SIZE * 0.5)
	var flat := smoothstep(0.0, 0.18, d)                   # keep the centre gentle
	var h := (n * 0.45 + pow(r, 2.5) * 0.55) * MAX_H * 0.85
	h += noise.get_noise_2d(x * 4.0, z * 4.0) * 2.0
	h = lerpf(6.0 + n * 6.0, h, flat)
	# mesas: plateau terraces
	var steps := floorf(h / 14.0) * 14.0
	h = lerpf(h, steps, 0.35 * smoothstep(0.35, 0.8, d))
	# raised rim so you can't ride off the map
	h += smoothstep(0.86, 1.0, d) * 120.0
	return h

func _ready() -> void:
	rng.seed = SEED
	noise.seed = SEED
	noise.frequency = 0.0016
	noise.fractal_octaves = 4
	ridge.seed = SEED + 7
	ridge.frequency = 0.0022
	ridge.fractal_octaves = 3
	_build_environment()
	_build_terrain()
	_build_props()
	_build_track_path()
	_build_hud()
	_spawn_bike()

func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.12, 0.32, 0.72)
	mat.sky_horizon_color = Color(0.72, 0.74, 0.78)
	mat.ground_horizon_color = Color(0.85, 0.72, 0.55)
	mat.ground_bottom_color = Color(0.45, 0.35, 0.25)
	sky.sky_material = mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.78, 0.68)
	env.fog_density = 0.0004
	env.fog_sky_affect = 0.0
	env.ambient_light_energy = 0.55
	env.tonemap_exposure = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	we.name = "WorldEnvironment"
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	sun.light_energy = 0.85
	add_child(sun)

func _terrain_color(h: float, slope: float) -> Color:
	var sand := Color(0.80, 0.63, 0.40)
	var red := Color(0.66, 0.36, 0.22)
	var scrub := Color(0.45, 0.48, 0.27)
	var rock := Color(0.42, 0.37, 0.34)
	var snow := Color(0.92, 0.93, 0.95)
	var c := sand.lerp(scrub, 0.55 * smoothstep(14.0, 24.0, h) * (1.0 - smoothstep(30.0, 40.0, h)))
	c = c.lerp(red, smoothstep(34.0, 60.0, h))
	c = c.lerp(rock, smoothstep(0.35, 0.7, slope))
	c = c.lerp(snow, smoothstep(88.0, 105.0, h) * (1.0 - smoothstep(0.5, 0.8, slope)))
	return c

func _build_terrain() -> void:
	var n := CELLS + 1
	var step := WORLD_SIZE / CELLS
	var half := WORLD_SIZE * 0.5
	heights.resize(n * n)
	for j in n:
		for i in n:
			heights[j * n + i] = ground_h(-half + i * step, -half + j * step)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(n * n); cols.resize(n * n); norms.resize(n * n)
	for j in n:
		for i in n:
			var hh := heights[j * n + i]
			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			var nm := Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			verts[j * n + i] = Vector3(-half + i * step, hh, -half + j * step)
			norms[j * n + i] = nm
			var noisy := rng.randf_range(-0.03, 0.03)
			var c := _terrain_color(hh, 1.0 - nm.y)
			cols[j * n + i] = Color(clampf(c.r + noisy, 0, 1), clampf(c.g + noisy, 0, 1), clampf(c.b + noisy, 0, 1)).srgb_to_linear()
	for j in CELLS:
		for i in CELLS:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mesh.surface_set_material(0, m)
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.collision_layer = ENV_LAYER_BIT | DUST_LAYER_BIT
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _solid(parent: Node, mesh: Mesh, shape: Shape3D, pos: Vector3, rot: Vector3, mat: Material) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = ENV_LAYER_BIT | DUST_LAYER_BIT
	b.collision_mask = 0
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat
	b.add_child(mi)
	var cs := CollisionShape3D.new(); cs.shape = shape
	b.add_child(cs)
	b.position = pos
	b.rotation = rot
	parent.add_child(b)
	return b

func _mat(c: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough
	return m

func _ramp_mesh(w: float, l: float, h: float) -> ArrayMesh:
	# wedge: low at -z, high at +z, 6 tris
	var p := [Vector3(-w/2,0,-l/2), Vector3(w/2,0,-l/2), Vector3(-w/2,0,l/2), Vector3(w/2,0,l/2),
		Vector3(-w/2,h,l/2), Vector3(w/2,h,l/2)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := [[0,4,1],[1,4,5],[0,2,4],[1,5,3],[2,3,5],[2,5,4],[0,1,3],[0,3,2]]
	for t in tris:
		for k in 3: st.add_vertex(p[t[k]])
	st.generate_normals()
	return st.commit()

func _build_props() -> void:
	var props := Node3D.new(); props.name = "Props"; add_child(props)
	var rock_mat := _mat(Color(0.45, 0.38, 0.33))
	var wood_mat := _mat(Color(0.55, 0.40, 0.25))
	var cactus_mat := _mat(Color(0.25, 0.45, 0.25))
	var ramp_mat := _mat(Color(0.5, 0.36, 0.22))
	ramp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var half := WORLD_SIZE * 0.5 * 0.85
	# rocks
	for k in 420:
		var x := rng.randf_range(-half, half); var z := rng.randf_range(-half, half)
		if Vector2(x, z).length() < 60.0: continue
		var r := rng.randf_range(1.2, 6.0)
		var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 1.4; sm.radial_segments = 8; sm.rings = 4
		var ss := SphereShape3D.new(); ss.radius = r
		_solid(props, sm, ss, Vector3(x, ground_h(x, z) + r * 0.2, z), Vector3(rng.randf() * 3, rng.randf() * 3, 0), rock_mat)
	# cacti
	for k in 500:
		var x := rng.randf_range(-half, half); var z := rng.randf_range(-half, half)
		var h := ground_h(x, z)
		if h > 35.0 or Vector2(x, z).length() < 40.0: continue
		var cm := CylinderMesh.new(); cm.top_radius = 0.35; cm.bottom_radius = 0.45; cm.height = rng.randf_range(2.5, 5.5)
		var cc := CylinderShape3D.new(); cc.radius = 0.45; cc.height = cm.height
		_solid(props, cm, cc, Vector3(x, h + cm.height * 0.5, z), Vector3.ZERO, cactus_mat)
	# jump ramps (pairs: take-off + landing hill) near spawn and spread around
	for k in 60:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(35.0, 900.0) if k > 6 else 45.0 + k * 22.0
		var x := cos(ang) * dist; var z := sin(ang) * dist
		var yaw := rng.randf() * TAU
		var w := 7.0; var l := 16.0; var hgt := rng.randf_range(2.5, 5.5)
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		var rm := _ramp_mesh(w, l, hgt)
		var sh := ConvexPolygonShape3D.new(); sh.points = rm.get_faces()
		var y := maxf(ground_h(x, z), ground_h(x + fwd.x * l * 0.5, z + fwd.z * l * 0.5)) - 0.3
		_solid(props, rm, sh, Vector3(x, y, z), Vector3(0, yaw, 0), ramp_mat)
	# a few wooden signposts / billboard "MX WORLD" near spawn
	var sign_mesh := BoxMesh.new(); sign_mesh.size = Vector3(10, 3, 0.3)
	var sign_shape := BoxShape3D.new(); sign_shape.size = sign_mesh.size
	var sp := Vector3(0, ground_h(0, 22) + 5.0, 22)
	_solid(props, sign_mesh, sign_shape, sp, Vector3.ZERO, wood_mat)
	var lbl := Label3D.new(); lbl.text = "MX WORLD"; lbl.font_size = 220; lbl.pixel_size = 0.004
	lbl.modulate = Color(1, 0.85, 0.2); lbl.outline_size = 24; lbl.position = Vector3(0, 0, -0.2); lbl.rotation.y = PI
	var lbl2 := lbl.duplicate(); lbl2.position = Vector3(0, 0, 0.2); lbl2.rotation.y = 0
	get_child(get_child_count() - 1).add_child(lbl)
	get_child(get_child_count() - 1).add_child(lbl2)
	for p in 2:
		var pm := BoxMesh.new(); pm.size = Vector3(0.5, 5, 0.5)
		var ps := BoxShape3D.new(); ps.size = pm.size
		_solid(props, pm, ps, Vector3(-4.6 + p * 9.2, ground_h(0, 22) + 2.0, 22), Vector3.ZERO, wood_mat)

func _build_track_path() -> void:
	# The bike controller needs a Path3D in group "TrackPath" (used for race position / respawn).
	var path := Path3D.new(); path.name = "TrackPath"
	var cv := Curve3D.new()
	var pts := 24
	for k in pts:
		var a := TAU * k / pts
		var rad := 260.0 + sin(a * 3.0) * 60.0
		var x := cos(a) * rad; var z := sin(a) * rad
		cv.add_point(Vector3(x, ground_h(x, z) + 1.0, z))
	cv.add_point(cv.get_point_position(0))
	path.curve = cv
	path.add_to_group("TrackPath")
	add_child(path)

func _build_hud() -> void:
	var cl := CanvasLayer.new(); add_child(cl)
	hud = Label.new()
	hud.position = Vector2(24, 18)
	hud.add_theme_font_size_override("font_size", 28)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 8)
	cl.add_child(hud)

func _spawn_bike() -> void:
	spawn_pos = Vector3(0, ground_h(0, 0) + 1.5, 0)
	var packed = load(BIKE_PATH) if ResourceLoader.exists(BIKE_PATH) else null
	if packed == null:
		push_warning("MX WORLD: bike prefab not found, flying camera instead")
		_free_camera()
		return
	bike = packed.instantiate()
	add_child(bike)
	bike.global_position = spawn_pos
	bike.rotation.y = PI
	if "disabledForCountdown" in bike: bike.disabledForCountdown = false
	var cam := bike.get_node_or_null("Camera3D")
	if cam: cam.current = true
	if bike.has_method("set_active_scene_camera3D"): bike.call_deferred("set_active_scene_camera3D")

func _free_camera() -> void:
	var c := Camera3D.new(); c.name = "FlyCam"
	c.position = Vector3(30, ground_h(30, 60) + 18, 60)
	add_child(c); c.current = true
	c.look_at(Vector3(0, 8, 0))

func _process(dt: float) -> void:
	_t += dt
	if bike:
		var kmh := 0.0
		if bike.has_method("current_speed"): kmh = bike.current_speed() * 3.6
		hud.text = "MX WORLD   %d km/h   [R] respawn" % int(kmh)
		if bike.global_position.y < -60.0 or Input.is_key_pressed(KEY_R): _respawn()
	else:
		hud.text = "MX WORLD"

func _respawn() -> void:
	if bike == null: return
	bike.linear_velocity = Vector3.ZERO
	bike.angular_velocity = Vector3.ZERO
	var p: Vector3 = bike.global_position
	var y: float = ground_h(p.x, p.z) + 1.5 if absf(p.x) < WORLD_SIZE * 0.5 and absf(p.z) < WORLD_SIZE * 0.5 else spawn_pos.y
	bike.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(p.x, y, p.z) if y != spawn_pos.y else spawn_pos)
