class_name Fx
extends Node3D
## Bullets in flight (as streaks), muzzle flashes, sparks, explosions and smoke.

var _soft: GradientTexture2D
var _streaks: Array[MeshInstance3D] = []
var _flashes: Array = []      # {light, left}


func _ready() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	_soft = GradientTexture2D.new()
	_soft.gradient = gradient
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(0.5, 0.0)


## A streak for one bullet; give it back with `retire`.
func streak(enemy: bool) -> MeshInstance3D:
	var node: MeshInstance3D = null
	for spare in _streaks:
		if not spare.visible:
			node = spare
			break
	if node == null:
		node = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.07, 1.7)
		node.mesh = box
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_streaks.append(node)
	node.material_override = Rides.plain(Color(1.0, 0.42, 0.18) if enemy else Color(1.0, 0.86, 0.45), 1.0, 0.0, 3.0)
	node.visible = true
	return node


func retire(node: MeshInstance3D) -> void:
	node.visible = false


func _puff(colour: Color, add: bool, amount: int, life: float, size: Vector2, velocity: Vector2, gravity: float,
		spread := 180.0) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var fade := Gradient.new()
	fade.set_color(0, colour)
	fade.set_color(1, Color(colour.r, colour.g, colour.b, 0.0))
	var particles := CPUParticles3D.new()
	particles.mesh = quad
	particles.amount = amount
	particles.lifetime = life
	particles.local_coords = false
	particles.direction = Vector3.UP
	particles.spread = spread
	particles.initial_velocity_min = velocity.x
	particles.initial_velocity_max = velocity.y
	particles.gravity = Vector3(0, gravity, 0)
	particles.scale_amount_min = size.x
	particles.scale_amount_max = size.y
	particles.color_ramp = fade
	return particles


func _once(particles: CPUParticles3D, at: Vector3) -> void:
	particles.one_shot = true
	particles.explosiveness = 0.92
	add_child(particles)
	particles.position = at
	particles.emitting = true
	get_tree().create_timer(particles.lifetime + 0.3, false).timeout.connect(particles.queue_free)


func _flash(at: Vector3, energy: float, reach: float, seconds: float) -> void:
	if _flashes.size() >= 6:
		return
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.25)
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)
	light.position = at
	_flashes.append({"light": light, "left": seconds})


func muzzle(at: Vector3) -> void:
	_once(_puff(Color(1.0, 0.75, 0.3, 0.9), true, 4, 0.08, Vector2(0.3, 0.7), Vector2(0.2, 1.2), 0.0), at)


func sparks(at: Vector3) -> void:
	_once(_puff(Color(1.0, 0.7, 0.25, 1.0), true, 9, 0.28, Vector2(0.08, 0.2), Vector2(3.0, 8.0), -14.0), at)


func dirt(at: Vector3) -> void:
	_once(_puff(Color(0.62, 0.45, 0.3, 0.8), false, 5, 0.45, Vector2(0.25, 0.6), Vector2(0.8, 2.2), -3.0, 60.0), at)


func explosion(at: Vector3, big := 1.0) -> void:
	_once(_puff(Color(1.0, 0.55, 0.14, 0.95), true, int(26 * big), 0.6, Vector2(1.0, 2.6) * big, Vector2(1.5, 6.0), 1.0), at)
	_once(_puff(Color(0.1, 0.085, 0.075, 0.75), false, int(22 * big), 2.4, Vector2(1.4, 3.6) * big, Vector2(0.8, 3.5), 1.2), at)
	_once(_puff(Color(1.0, 0.8, 0.4, 1.0), true, int(24 * big), 0.9, Vector2(0.1, 0.28), Vector2(7.0, 15.0), -16.0), at)
	_flash(at + Vector3(0, 1.0, 0), 6.0 * big, 14.0 * big, 0.35)


## A column of smoke that lasts until it is freed.
func smoke(parent: Node3D, at: Vector3) -> CPUParticles3D:
	var particles := _puff(Color(0.09, 0.08, 0.075, 0.6), false, 22, 3.2, Vector2(0.7, 2.2), Vector2(0.7, 1.6), 0.7, 14.0)
	parent.add_child(particles)
	particles.position = at
	return particles


func dust(parent: Node3D, at: Vector3) -> CPUParticles3D:
	var particles := _puff(Color(0.72, 0.53, 0.35, 0.5), false, 28, 1.2, Vector2(0.8, 2.2), Vector2(0.4, 1.3), 0.15, 50.0)
	particles.emitting = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(0.9, 0.05, 0.2)
	parent.add_child(particles)
	particles.position = at
	return particles


func _process(delta: float) -> void:
	for i in range(_flashes.size() - 1, -1, -1):
		var flash: Dictionary = _flashes[i]
		flash.left -= delta
		flash.light.light_energy *= maxf(1.0 - delta * 7.0, 0.0)
		if flash.left <= 0.0:
			flash.light.queue_free()
			_flashes.remove_at(i)
