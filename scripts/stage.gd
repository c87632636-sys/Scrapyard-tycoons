class_name Stage
extends Node3D
## A sunset junkyard corner used behind the character creator and for pictures.

var camera: Camera3D
## Moves the subject to the right of the screen, as a share of the distance to it.
var shift := 0.0
var _goal := Transform3D.IDENTITY
var _distance := 4.0


func _ready() -> void:
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = load("res://assets/scene/sky.hdr")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.sky_rotation.y = 2.4
	environment.background_energy_multiplier = 0.78
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.78
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.0
	environment.adjustment_saturation = 0.96
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.85, 0.62, 0.45)
	environment.fog_density = 0.006
	environment.fog_sky_affect = 0.15
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 34, 0)
	sun.light_color = Color(1.0, 0.92, 0.83)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	# close splits keep the shadow edges on a face smooth
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_split_2 = 0.28
	sun.directional_shadow_split_3 = 0.55
	sun.directional_shadow_max_distance = 24.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.9
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-6, -28, 0)
	fill.light_color = Color(0.62, 0.74, 1.0)
	fill.light_energy = 0.7
	add_child(fill)

	camera = Camera3D.new()
	camera.fov = 32.0
	add_child(camera)
	camera.current = true
	_scenery()


func _surface(diff: String, normal: String, scale_: float, tint := Color.WHITE) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/scene/" + diff)
	material.albedo_color = tint
	material.normal_enabled = true
	material.normal_texture = load("res://assets/scene/" + normal)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale_
	material.roughness = 0.9
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func _box(size: Vector3, at: Vector3, material: Material, turn := 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation.y = turn
	add_child(instance)
	return instance


func _prop(path: String, at: Vector3, turn := 0.0) -> Node3D:
	var node: Node3D = load("res://assets/scene/" + path).instantiate()
	node.position = at
	node.rotation.y = turn
	add_child(node)
	return node


func _scenery() -> void:
	var ground := PlaneMesh.new()
	ground.size = Vector2(400, 400)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = ground
	floor_.material_override = _surface("sand_diff.jpg", "sand_nor.jpg", 0.32, Color(1.0, 0.86, 0.72))
	add_child(floor_)
	var iron := _surface("iron_diff.jpg", "iron_nor.jpg", 0.55)
	var pale := _surface("iron_diff.jpg", "iron_nor.jpg", 0.55, Color(0.75, 0.8, 0.85))
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.16, 0.09, 0.05)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 22:
		var x := -13.0 + i * 1.18
		var tall := rng.randf_range(1.75, 2.35)
		_box(Vector3(1.14, tall, 0.04), Vector3(x, tall * 0.5, -9.0 + rng.randf_range(-0.08, 0.08)),
				iron if rng.randf() < 0.7 else pale, rng.randf_range(-0.06, 0.06))
		if i % 3 == 0:
			_box(Vector3(0.14, 2.5, 0.14), Vector3(x - 0.6, 1.25, -8.9), wood)
	_prop("car/covered_car_1k.gltf", Vector3(-4.4, 0.0, -5.2), 0.9)
	for k in 4:
		_prop("tyre/old_tyre_1k.gltf", Vector3(2.9, 0.1 + k * 0.21, -5.6), k * 1.3).rotation.x = PI / 2.0
	for p: Vector3 in [Vector3(4.2, 0, -6.4), Vector3(4.9, 0, -5.9), Vector3(4.7, 0, -7.1)]:
		_prop("barrel/barrel_03_1k.gltf", p, p.x)


## Points the camera at a person: "full", "bust" or "face". Eases there unless `snap`.
func frame(person: Person, shot: String, snap := false, side := 0.0) -> void:
	var height: float = float(person.look.height)
	var eye := person.eye_y * height
	var target := Vector3(side, eye * 0.54, 0.0)
	var distance := 4.0
	var lift := 0.12
	if shot == "bust":
		target.y = eye - 0.22
		distance = 1.9
		lift = 0.04
	elif shot == "face":
		target.y = eye - 0.03
		distance = 1.02
		lift = 0.015
	_distance = distance
	var from := target + Vector3(0.0, lift, distance)
	_goal = Transform3D(Basis.looking_at(target - from, Vector3.UP), from)
	if snap:
		camera.global_transform = _goal
		camera.h_offset = -shift * _distance


func _process(delta: float) -> void:
	if camera:
		camera.global_transform = camera.global_transform.interpolate_with(_goal, minf(delta * 5.0, 1.0))
		camera.h_offset = lerpf(camera.h_offset, -shift * _distance, minf(delta * 5.0, 1.0))
