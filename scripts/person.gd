class_name Person
extends Node3D
## A photo-textured person (Microsoft Rocketbox, MIT licence) put together from a look:
## one person's face on any outfit, recoloured clothes, and extra gear fitted to the mesh.
## Faces +Z with the feet at the origin.

const FOLDER := "res://assets/humans/"
const HUMAN := preload("res://shaders/human.gdshader")
const CLOTH_SHADER := preload("res://shaders/cloth.gdshader")
const HAIR := preload("res://shaders/hair.gdshader")

static var _motions: AnimationLibrary
static var _parts := {}   # model -> {body, head, hair: ArrayMesh or null, skin, rests, hips}

var look: Dictionary
var skeleton: Skeleton3D
var animator: AnimationPlayer
## Heights before the look's height is applied: the eyes, the front of the eyes and the crown.
var eye_y := 1.68
var eye_z := 0.108
var top_y := 1.82
var current := ""

var _body_arrays: Array = []   # in the person's resting pose, for fitting the strap bag
var _head_arrays: Array = []   # the same for the face gear
var _body_skin: Skin
var _head_skin: Skin
var _landmarks := {}
var _surfaces: Array = []


func build(new_look: Dictionary) -> void:
	look = Looks.clean(new_look)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	current = ""
	var cast := Looks.cast()
	var outfit: Dictionary = cast[look.outfit]
	var face: Dictionary = cast[look.face]
	var body := _load(outfit.model)
	var donor := _load(face.model)

	var rig: Node3D = load(FOLDER + String(outfit.model) + ".glb").instantiate()
	for mesh in rig.find_children("*", "MeshInstance3D", true, false):
		mesh.free()
	add_child(rig)
	skeleton = rig.find_children("*", "Skeleton3D", true, false)[0]
	# the face brings its own eye, lip and brow positions
	var skull := skeleton.find_bone("Bip01 Head")
	for bone in skeleton.get_bone_count():
		var up := skeleton.get_bone_parent(bone)
		while up >= 0 and up != skull:
			up = skeleton.get_bone_parent(up)
		var title := skeleton.get_bone_name(bone)
		if up == skull and donor.rests.has(title):
			skeleton.set_bone_rest(bone, donor.rests[title])
	skeleton.reset_bone_poses()

	var tints := Vector3(float(look.top_colour != ""), float(look.legs_colour != ""), float(look.shoes_colour != ""))
	var cloth := ShaderMaterial.new()
	cloth.shader = HUMAN
	cloth.set_shader_parameter("albedo", load(FOLDER + String(outfit.texture) + "_body.jpg"))
	cloth.set_shader_parameter("normal_map", load(FOLDER + String(outfit.model) + "_body_n.jpg"))
	cloth.set_shader_parameter("mask", load(FOLDER + String(outfit.model) + "_mask.png"))
	cloth.set_shader_parameter("amount", tints)
	cloth.set_shader_parameter("mean", Vector3(outfit.mean.top, outfit.mean.legs, outfit.mean.shoes))
	for key: String in ["top_colour", "legs_colour", "shoes_colour"]:
		if look[key] != "":
			cloth.set_shader_parameter(key, _linear(look[key]))
	# very pale photographs burn out under a low sun, so they are taken down a little; the hands
	# are then matched to whichever face is worn
	var tone := minf(1.0, 0.56 / maxf(float(face.skin[0]), 0.01))
	var gain := Vector3.ONE * tone
	if look.face != look.outfit:
		gain = _match_skin(face.skin, outfit.skin, tone)
	cloth.set_shader_parameter("skin_gain", gain)
	_body_skin = _rest_skin(body.skin)
	_head_skin = _rest_skin(donor.skin)
	_skinned(body.body, body.skin, cloth, "Body")

	var skin := ShaderMaterial.new()
	skin.shader = HUMAN
	skin.set_shader_parameter("albedo", load(FOLDER + String(face.model) + "_head.jpg"))
	skin.set_shader_parameter("normal_map", load(FOLDER + String(face.model) + "_head_n.jpg"))
	skin.set_shader_parameter("skin_only", 1.0)
	skin.set_shader_parameter("skin_gain", Vector3.ONE * tone)
	_skinned(donor.head, donor.skin, skin, "Head")
	var hatted: bool = look.hat != "none"
	# a man's hair goes under his hat; longer hair shows beneath it
	if donor.hair != null and not (hatted and look.sex == "male"):
		var hair := ShaderMaterial.new()
		hair.shader = HAIR
		hair.set_shader_parameter("albedo", load(FOLDER + String(face.model) + "_hair.png"))
		_skinned(donor.hair, donor.skin, hair, "Hair")
		var eye := skeleton.get_bone_global_rest(skeleton.find_bone("Bip01 LEye")).origin
		hair.set_shader_parameter("centre", Vector3(0.0, eye.y, eye.z - 0.08))

	_measure()
	_body_arrays = _resting(body.body, 0, body.skin)
	_head_arrays = _resting(donor.head, 0, donor.skin)
	_surfaces = [_body_arrays]
	top_y = eye_y
	for v: Vector3 in _head_arrays[Mesh.ARRAY_VERTEX]:
		top_y = maxf(top_y, v.y)
	if look.bag != "none":
		_add_bag()
	if look.overalls == "bib":
		_add_overalls()
	if look.mask == "bandana":
		_add_bandana()
	if hatted:
		_add_hat()
	if look.eyewear != "none":
		_add_eyewear()
	_body_arrays = []
	_head_arrays = []
	_surfaces = []

	rig.scale = Vector3(look.build, look.height, look.build)
	animator = AnimationPlayer.new()
	rig.add_child(animator)
	if _motions == null:
		_motions = load("res://assets/motion.res")
	animator.add_animation_library("", _motions)
	animator.root_node = animator.get_path_to(skeleton.get_parent())
	# the motions were recorded on a body of a slightly different leg length
	var own: float = skeleton.get_bone_global_rest(0).origin.y
	var recorded: float = _motions.get_animation(_clip("idle")).get_meta("hips")
	rig.position.y = (own - recorded) * float(look.height)
	play("idle", 1.0, 0.0)
	animator.advance(0.0)


## What to multiply a body's skin by so that it goes with another face. Darkening is followed
## fully; brightening and changes of hue only in part, or lit hands wash out and turn mauve.
static func _match_skin(face: Array, body: Array, tone: float) -> Vector3:
	var weights := Vector3(0.2126, 0.7152, 0.0722)
	var wanted := Vector3(face[0], face[1], face[2]) * tone
	var own := Vector3(body[0], body[1], body[2])
	var level := wanted.dot(weights) / maxf(own.dot(weights), 0.01)
	var gain := Vector3.ZERO
	for i in 3:
		var hue := pow(wanted[i] / maxf(own[i], 0.01) / level, 0.35)
		gain[i] = clampf((pow(level, 0.4) if level > 1.0 else level) * hue, 0.15, 1.6)
	return gain


## The library name of a motion for this body.
func _clip(motion: String) -> String:
	return ("f_" if look.sex == "female" else "m_") + motion


## The ground speed a walk or run was recorded at, to keep feet from sliding.
func natural_speed(motion: String) -> float:
	return float(_motions.get_animation(_clip(motion)).get_meta("speed")) * float(look.height)


func play(clip: String, speed := 1.0, blend := 0.2) -> void:
	if animator == null or not animator.has_animation(_clip(clip)):
		return
	animator.active = true
	animator.speed_scale = speed
	if clip != current:
		current = clip
		animator.play(_clip(clip), blend)


## Seated with the hands on a wheel, for drivers.
func sit() -> void:
	skeleton.reset_bone_poses()
	animator.active = true
	animator.speed_scale = 1.0
	animator.stop()
	animator.play(_clip("sit"), 0.0)
	animator.seek(1.0, true)
	animator.pause()
	animator.active = false
	current = "sit"
	for side: String in ["L", "R"]:
		turn_bone("Bip01 %s Calf" % side, Vector3.RIGHT, -0.35)


## Bends an arm ("l" or "r") so the wrist goes to a point in the world, elbow low and outwards,
## and closes the fingers. Used to put hands on a steering wheel.
func reach(side: String, target: Vector3) -> void:
	skeleton.force_update_all_bone_transforms()
	var prefix := "Bip01 %s " % side.to_upper()
	var upper := skeleton.find_bone(prefix + "UpperArm")
	var lower := skeleton.find_bone(prefix + "Forearm")
	var hand := skeleton.find_bone(prefix + "Hand")
	var goal := skeleton.global_transform.affine_inverse() * target
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var first := shoulder.distance_to(skeleton.get_bone_global_pose(lower).origin)
	var second := skeleton.get_bone_global_pose(lower).origin.distance_to(skeleton.get_bone_global_pose(hand).origin)
	var way := (goal - shoulder).normalized()
	var far := clampf(shoulder.distance_to(goal), absf(first - second) + 0.01, first + second - 0.005)
	var along := (first * first - second * second + far * far) / (2.0 * far)
	var pole := Vector3(0.6 if side == "l" else -0.6, -1.0, -0.15)
	pole = (pole - way * pole.dot(way)).normalized()
	var elbow := shoulder + way * along + pole * sqrt(maxf(first * first - along * along, 0.0))
	_aim(upper, lower, elbow)
	_aim(lower, hand, shoulder + way * far)
	skeleton.force_update_all_bone_transforms()
	var knuckles := skeleton.get_bone_global_pose(skeleton.find_bone(prefix + "Finger4")).origin \
			- skeleton.get_bone_global_pose(skeleton.find_bone(prefix + "Finger1")).origin
	for finger in range(1, 5):
		for joint: String in ["", "1", "2"]:
			turn_bone("%sFinger%d%s" % [prefix, finger, joint], knuckles, 0.5 if side == "l" else -0.5)
			skeleton.force_update_all_bone_transforms()


## Swings a bone so that its child joint points at `goal` (skeleton space).
func _aim(bone: int, child: int, goal: Vector3) -> void:
	skeleton.force_update_all_bone_transforms()
	var pose := skeleton.get_bone_global_pose(bone)
	var now := (skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	var swing := Basis(Quaternion(now, (goal - pose.origin).normalized()))
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var turned := swing * pose.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent.inverse() * turned).get_rotation_quaternion())
	skeleton.force_update_all_bone_transforms()


## Where the hip joints are right now, in world space.
func hips() -> Vector3:
	skeleton.force_update_all_bone_transforms()
	var middle := Vector3.ZERO
	for bone: String in ["Bip01 L Thigh", "Bip01 R Thigh"]:
		middle += skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin * 0.5
	return skeleton.global_transform * middle


## Rotates a bone about an axis given in the person's own space.
func turn_bone(bone: String, axis: Vector3, angle: float) -> void:
	var index := skeleton.find_bone(bone)
	if index < 0:
		return
	var parent := skeleton.get_bone_parent(index)
	var parent_basis := Basis.IDENTITY
	if parent >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var now := skeleton.get_bone_global_pose(index).basis.orthonormalized()
	var turned := Basis(axis.normalized(), angle) * now
	skeleton.set_bone_pose_rotation(index, (parent_basis.inverse() * turned).get_rotation_quaternion())


# ------------------------------------------------------------------ meshes

## Splits a person's model into body, head and hair meshes, once.
static func _load(model: String) -> Dictionary:
	if _parts.has(model):
		return _parts[model]
	var scene: Node = load(FOLDER + model + ".glb").instantiate()
	var instance: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var bones: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var found := {"body": null, "head": null, "hair": null, "rests": {}}
	for surface in instance.mesh.get_surface_count():
		var kind := instance.mesh.surface_get_material(surface).resource_name
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, instance.mesh.surface_get_arrays(surface))
		found[kind] = mesh
	# bind by bone name, so that a head can go on another person's skeleton
	var skin := Skin.new()
	for i in instance.skin.get_bind_count():
		var title := String(instance.skin.get_bind_name(i))
		if title == "":
			title = bones.get_bone_name(instance.skin.get_bind_bone(i))
		skin.add_named_bind(title, instance.skin.get_bind_pose(i))
	found.skin = skin
	for bone in bones.get_bone_count():
		found.rests[bones.get_bone_name(bone)] = bones.get_bone_rest(bone)
	scene.free()
	_parts[model] = found
	return found


## A mesh's arrays moved to where this skeleton holds them at rest, in the person's space.
func _resting(mesh: ArrayMesh, surface: int, skin: Skin) -> Array:
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / vertices.size()
	var moves: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var bone := skeleton.find_bone(skin.get_bind_name(i))
		moves.append(skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(i))
	var rest := PackedFloat32Array()
	for v in vertices.size():
		var point := Vector3.ZERO
		var normal := Vector3.ZERO
		for k in stride:
			var w := weights[v * stride + k]
			if w > 0.0:
				point += moves[bones[v * stride + k]] * vertices[v] * w
				normal += moves[bones[v * stride + k]].basis * normals[v] * w
		vertices[v] = point
		normals[v] = normal.normalized()
		rest.append_array(PackedFloat32Array([point.x, point.y, point.z]))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	return arrays


## The skin for meshes built from resting arrays, with the same bone order as the source.
func _rest_skin(source: Skin) -> Skin:
	var skin := Skin.new()
	for i in source.get_bind_count():
		var title := source.get_bind_name(i)
		skin.add_named_bind(title, skeleton.get_bone_global_rest(skeleton.find_bone(title)).affine_inverse())
	return skin


func _mesh_from(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return mesh


func _skinned(mesh: ArrayMesh, skin: Skin, material: Material, title: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = mesh
	instance.skin = skin
	instance.material_override = material
	skeleton.add_child(instance)
	instance.skeleton = NodePath("..")
	return instance


func _measure() -> void:
	var joint := func(title: String) -> Vector3: return skeleton.get_bone_global_rest(skeleton.find_bone(title)).origin
	var eye: Vector3 = joint.call("Bip01 LEye")
	eye_y = eye.y
	eye_z = eye.z + 0.014
	var shoulder: Vector3 = joint.call("Bip01 L UpperArm")
	_landmarks = {
		"neck_y": (joint.call("Bip01 Neck") as Vector3).y, "waist_y": (joint.call("Bip01 Spine") as Vector3).y,
		"shoulder": Vector2(absf(shoulder.x) * 0.9, shoulder.y), "eye_y": eye_y, "eye_z": eye_z,
	}


func _linear(html: String, gain := 1.0) -> Vector3:
	var c := Color.html(html).srgb_to_linear()
	return Vector3(c.r, c.g, c.b) * gain


func cloth_material(colour: Vector3, second: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = CLOTH_SHADER
	material.set_shader_parameter("colour", colour)
	material.set_shader_parameter("colour2", second)
	material.set_shader_parameter("eye_y", eye_y)
	material.set_shader_parameter("eye_z", eye_z)
	return material


# ------------------------------------------------------------------ fitting extras to the clothes

## Where a straight line first meets the clothes: {point, normal, arrays, vertex}.
func _probe(from: Vector3, direction: Vector3, surfaces: Array) -> Dictionary:
	var best := {}
	var nearest := INF
	for arrays: Array in surfaces:
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, direction,
					vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]])
			if hit == null:
				continue
			var distance: float = from.distance_squared_to(hit)
			if distance < nearest:
				nearest = distance
				var corner := indices[i]
				for k in [1, 2]:
					if vertices[indices[i + k]].distance_squared_to(hit) < vertices[corner].distance_squared_to(hit):
						corner = indices[i + k]
				var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][corner]
				best = {"point": hit, "normal": normal, "arrays": arrays, "vertex": corner}
	return best


## A flat band (or, with round set, a cord) through the probed points, moving with the body.
func _ribbon(hits: Array, width: float, lift: float, material: Material, title: String, closed := false, round_ := false) -> void:
	if hits.size() < 2:
		return
	var points: Array[Vector3] = []
	for hit: Dictionary in hits:
		points.append(hit.point + hit.normal * lift)
	for pass_ in 2:
		var smooth: Array[Vector3] = points.duplicate()
		for i in range(1, points.size() - 1):
			smooth[i] = (points[i - 1] + points[i] * 2.0 + points[i + 1]) * 0.25
		points = smooth
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var rest := PackedFloat32Array()
	var sides := 6 if round_ else 4
	var count := points.size()
	var length := 0.0
	for i in count:
		var ahead := points[(i + 1) % count] if closed else points[mini(i + 1, count - 1)]
		var behind := points[(i - 1 + count) % count] if closed else points[maxi(i - 1, 0)]
		var along := (ahead - behind).normalized()
		var normal: Vector3 = hits[i].normal
		normal = (normal - along * normal.dot(along)).normalized()
		var across := along.cross(normal).normalized()
		var thick := width * (0.5 if round_ else 0.1)
		if i > 0:
			length += points[i].distance_to(points[i - 1])
		for k in sides:
			var offset: Vector3
			var facing: Vector3
			if round_:
				var a := TAU * k / sides
				facing = across * cos(a) + normal * sin(a)
				offset = facing * width * 0.5
			else:
				var u := -0.5 if k == 0 or k == 3 else 0.5
				var h := 0.5 if k >= 2 else -0.5
				offset = across * u * width + normal * h * thick
				facing = (normal * signf(h) + across * signf(u) * 0.3).normalized()
			var v := points[i] + offset
			vertices.append(v)
			normals.append(facing)
			uvs.append(Vector2(float(k) / sides, length * 10.0))
			rest.append_array(PackedFloat32Array([v.x, v.y, v.z]))
			var source: Array = hits[i].arrays
			var stride: int = source[Mesh.ARRAY_BONES].size() / source[Mesh.ARRAY_VERTEX].size()
			for b in 4:
				bones.append(source[Mesh.ARRAY_BONES][hits[i].vertex * stride + b])
				weights.append(source[Mesh.ARRAY_WEIGHTS][hits[i].vertex * stride + b])
	var segments := count if closed else count - 1
	for i in segments:
		var a := i * sides
		var b := ((i + 1) % count) * sides
		for k in sides:
			var n := (k + 1) % sides
			indices.append_array(PackedInt32Array([a + k, b + k, b + n, a + k, b + n, a + n]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	_skinned(_mesh_from(arrays), _body_skin, material, title)


func _flat(colour: Color, roughness := 0.8, metal := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metal
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Bib-and-brace overalls: a panel over the chest and two straps over the shoulders, in the trouser colour.
func _add_overalls() -> void:
	var shoulder: Vector2 = _landmarks.shoulder
	var neck: float = _landmarks.neck_y
	var waist: float = _landmarks.waist_y
	var bib_top := waist + (neck - waist) * 0.58
	var base := Color.html(look.legs_colour if look.legs_colour != "" else "#1c4f8c")
	var colour := Vector3(base.r, base.g, base.b)
	var denim := _flat(base, 0.9)
	for column in 5:
		var x := (column - 2) * 0.072
		var hits: Array = []
		for i in 9:
			var y := lerpf(waist + 0.01, bib_top, i / 8.0)
			var hit := _probe(Vector3(x, y, 1.0), Vector3(0, 0, -1), _surfaces)
			if not hit.is_empty():
				hits.append(hit)
		_ribbon(hits, 0.078, 0.006, denim, "Bib")
	for side: float in [-1.0, 1.0]:
		var top_x := side * 0.1
		var hits: Array = []
		for i in 6:
			var y := lerpf(bib_top, shoulder.y + 0.015, i / 5.0)
			var x := lerpf(top_x, side * shoulder.x * 0.72, i / 5.0)
			var hit := _probe(Vector3(x, y, 1.0), Vector3(0, 0, -1), _surfaces)
			if not hit.is_empty():
				hits.append(hit)
		if hits.is_empty():
			continue
		var front_z: float = hits[-1].point.z
		var sx := side * shoulder.x * 0.72
		for i in range(1, 6):
			var z := lerpf(front_z, -0.045, i / 5.0)
			var hit := _probe(Vector3(sx, neck + 0.2, z), Vector3(0, -1, 0), _surfaces)
			if not hit.is_empty() and hit.point.y > shoulder.y - 0.08:
				hits.append(hit)
		for i in 10:
			var y := lerpf(shoulder.y, waist + 0.04, i / 9.0)
			var hit := _probe(Vector3(lerpf(sx, side * 0.07, i / 9.0), y - 0.01, -1.0), Vector3(0, 0, 1), _surfaces)
			if not hit.is_empty():
				hits.append(hit)
		_ribbon(hits, 0.055, 0.008, denim, "Strap")
	# a pocket on the bib and a brass button at each strap
	var pocket := _probe(Vector3(0.0, lerpf(waist, bib_top, 0.35), 1.0), Vector3(0, 0, -1), _surfaces)
	if not pocket.is_empty():
		var holder := _attach("Bip01 Spine1", pocket.point + pocket.normal * 0.004, Basis())
		_rounded(holder, Vector3(0.12, 0.085, 0.006), Vector3.ZERO, _flat(base.darkened(0.25), 0.9))
	for side: float in [-1.0, 1.0]:
		var button := _probe(Vector3(side * 0.095, bib_top - 0.005, 1.0), Vector3(0, 0, -1), _surfaces)
		if not button.is_empty():
			var holder := _attach("Bip01 Spine2", button.point + button.normal * 0.008, Basis())
			_rounded(holder, Vector3(0.016, 0.016, 0.008), Vector3.ZERO, _flat(Color(0.8, 0.62, 0.2), 0.35, 0.9))


func _add_bag() -> void:
	var shoulder: Vector2 = _landmarks.shoulder
	var neck: float = _landmarks.neck_y
	var waist: float = _landmarks.waist_y
	var top := Vector2(-shoulder.x * 0.72, shoulder.y + 0.02)
	var bottom := Vector2(0.145, waist + 0.02)
	var hits: Array = []
	# up the front from the hip to the shoulder
	for i in 18:
		var t := i / 17.0
		var p := bottom.lerp(top, t)
		var hit := _probe(Vector3(p.x, p.y, 1.0), Vector3(0, 0, -1), _surfaces)
		if not hit.is_empty():
			hits.append(hit)
	# over the shoulder
	if not hits.is_empty():
		var front_z: float = hits[-1].point.z
		for i in range(1, 7):
			var z := lerpf(front_z, -0.045, i / 6.0)
			var hit := _probe(Vector3(top.x, neck + 0.2, z), Vector3(0, -1, 0), _surfaces)
			if not hit.is_empty() and hit.point.y > shoulder.y - 0.08:
				hits.append(hit)
	# down the back
	for i in 18:
		var t := i / 17.0
		var p := top.lerp(bottom, t)
		var hit := _probe(Vector3(p.x, p.y - 0.01, -1.0), Vector3(0, 0, 1), _surfaces)
		if not hit.is_empty():
			hits.append(hit)
	# round the hip
	for i in 6:
		var hit := _probe(Vector3(1.0, bottom.y - 0.005, lerpf(-0.05, 0.06, i / 5.0)), Vector3(-1, 0, 0), [_surfaces[-1]])
		if not hit.is_empty() and absf(hit.point.x) < 0.24:
			hits.append(hit)
	var webbing := cloth_material(Vector3(0.016, 0.015, 0.013), Vector3(0.016, 0.015, 0.013))
	webbing.set_shader_parameter("use_texture", 0.0)
	webbing.set_shader_parameter("pattern", 7)
	_ribbon(hits, 0.044, 0.01, webbing, "Strap", true)
	# a metal slider on the chest, lying along the strap
	if hits.size() > 12:
		var here: Dictionary = hits[10]
		var facing: Vector3 = here.normal
		var along: Vector3 = ((hits[11].point as Vector3) - (hits[9].point as Vector3)).normalized()
		facing = (facing - along * facing.dot(along)).normalized()
		var turn := Basis(along.cross(facing), along, facing)
		var slider := _attach("Bip01 Spine2", here.point + facing * 0.017, turn)
		var steel := _flat(Color(0.16, 0.15, 0.14), 0.35, 0.85)
		for bar: Array in [[Vector3(0.056, 0.007, 0.006), Vector3(0.0, 0.016, 0.0)], [Vector3(0.056, 0.007, 0.006),
				Vector3(0.0, -0.016, 0.0)], [Vector3(0.007, 0.038, 0.006), Vector3(0.025, 0.0, 0.0)],
				[Vector3(0.007, 0.038, 0.006), Vector3(-0.025, 0.0, 0.0)], [Vector3(0.05, 0.005, 0.006), Vector3.ZERO]]:
			var piece := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = bar[0]
			piece.mesh = box
			piece.material_override = steel
			piece.position = bar[1]
			slider.add_child(piece)

	var back := _probe(Vector3(0.09, waist + 0.09, -1.0), Vector3(0, 0, 1), _surfaces)
	if back.is_empty():
		return
	var bag := _attach("Bip01 Spine1", back.point + Vector3(0.02, -0.01, -0.062), Basis(Vector3.UP, -0.2))
	var canvas := _flat(Color(0.09, 0.085, 0.075), 0.95)
	_rounded(bag, Vector3(0.23, 0.19, 0.1), Vector3.ZERO, canvas)
	_rounded(bag, Vector3(0.235, 0.085, 0.115), Vector3(0, 0.06, -0.003), _flat(Color(0.055, 0.052, 0.048), 0.9))
	_rounded(bag, Vector3(0.14, 0.08, 0.04), Vector3(0, -0.035, -0.055), canvas)


## A node that follows a bone, with the given place and turn in the person's rest pose.
func _attach(bone: String, at: Vector3, turn := Basis.IDENTITY) -> Node3D:
	var holder := BoneAttachment3D.new()
	skeleton.add_child(holder)
	holder.bone_name = bone
	var node := Node3D.new()
	holder.add_child(node)
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(bone))
	node.transform = rest.affine_inverse() * Transform3D(turn, at)
	return node


func _rounded(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	# a superellipsoid reads as stitched, padded fabric rather than a box
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v in vertices.size():
		var p := vertices[v] * 2.0
		vertices[v] = Vector3(signf(p.x) * pow(absf(p.x), 0.35), signf(p.y) * pow(absf(p.y), 0.35),
				signf(p.z) * pow(absf(p.z), 0.5)) * size * 0.5
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var tool := SurfaceTool.new()
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tool.create_from(raw, 0)
	tool.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)


## A copy of the part of the head that passes `keep`, pushed out along the surface.
func _head_shell(keep: Callable, lift: float, material: Material, title: String) -> void:
	var source: Array = _head_arrays
	var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var pushed := vertices.duplicate()
	for v in vertices.size():
		pushed[v] = vertices[v] + normals[v] * lift
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		if keep.call(vertices[indices[i]]) and keep.call(vertices[indices[i + 1]]) and keep.call(vertices[indices[i + 2]]):
			kept.append(indices[i])
			kept.append(indices[i + 1])
			kept.append(indices[i + 2])
	var arrays := source.slice(0, Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pushed
	arrays[Mesh.ARRAY_INDEX] = kept
	arrays[Mesh.ARRAY_TEX_UV2] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	_skinned(_mesh_from(arrays), _head_skin, material, title)


## Cloth tied over nose and mouth, falling to a point on the neck.
func _add_bandana() -> void:
	# the probes run level, so sort the head's triangles into thin height slices to keep them quick
	var all: PackedInt32Array = _head_arrays[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = _head_arrays[Mesh.ARRAY_VERTEX]
	var slices := {}
	for i in range(0, all.size(), 3):
		var a := points[all[i]].y
		var b := points[all[i + 1]].y
		var c := points[all[i + 2]].y
		var low := minf(a, minf(b, c))
		var high := maxf(a, maxf(b, c))
		if high < eye_y - 0.23 or low > eye_y + 0.01:
			continue
		for key in range(floori(low * 200.0), floori(high * 200.0) + 1):
			if not slices.has(key):
				slices[key] = PackedInt32Array()
			slices[key].append_array(all.slice(i, i + 3))
	var layers := {}
	for key: int in slices:
		var layer := _head_arrays.duplicate()
		layer[Mesh.ARRAY_INDEX] = slices[key]
		layers[key] = layer
	var material := cloth_material(_linear(look.mask_colour, 1.0), _linear(look.mask_colour, 1.0))
	material.set_shader_parameter("use_texture", 1.0)
	material.set_shader_parameter("pattern", 5)
	# rings across the face from the nose bridge down, then stitched into one smooth drape
	var rows := 20
	var columns := 33
	var hits: Array = []
	for r in rows:
		var t := float(r) / (rows - 1)
		var row: Array = []
		for c in columns:
			var s := float(c) / (columns - 1) * 2.0 - 1.0
			var angle := s * lerpf(1.62, 1.05, smoothstep(0.55, 1.0, t))
			var edge_top := -0.022 + 0.004 * absf(s) - 0.012 * (1.0 - smoothstep(0.0, 0.2, absf(s))) * 0.0
			var edge_bottom := -0.19 + 0.08 * pow(absf(s), 0.8)
			var y := eye_y + lerpf(edge_top, edge_bottom, t)
			var centre := Vector3(0.0, y, eye_z - 0.095)
			var out := Vector3(sin(angle), 0.0, cos(angle))
			# feel for the furthest skin around this point, so the nose and lips stay covered
			var reach := 0.0
			var vertex := 0
			for nudge: Vector2 in [Vector2.ZERO, Vector2(0.032, 0.0), Vector2(-0.032, 0.0), Vector2(0.0, 0.0055),
					Vector2(0.0, -0.0055)]:
				var way := Vector3(sin(angle + nudge.x), 0.0, cos(angle + nudge.x))
				var from := centre + Vector3(0.0, nudge.y, 0.0) + way * 0.4
				var key := floori(from.y * 200.0)
				if not layers.has(key):
					continue
				var hit := _probe(from, -way, [layers[key]])
				if hit.is_empty():
					continue
				var found: float = Vector2(hit.point.x, hit.point.z - centre.z).length()
				if found > reach:
					reach = found
					vertex = hit.vertex
			if reach == 0.0:
				reach = 0.06
			row.append({"reach": reach, "out": out, "y": y, "vertex": vertex, "t": t})
		hits.append(row)
	# cloth stretches across hollows instead of dipping into them
	for pass_ in 4:
		for c in columns:
			for r in range(1, rows - 1):
				hits[r][c].reach = maxf(hits[r][c].reach, (hits[r - 1][c].reach + hits[r + 1][c].reach) * 0.5)
	# and each column may only shrink gently from the point above
	for c in columns:
		for r in range(1, rows):
			var above: float = hits[r - 1][c].reach
			if hits[r][c].t > 0.45:
				hits[r][c].reach = maxf(hits[r][c].reach, above - 0.0065)
	for r in rows:
		for pass_ in 2:
			var reach: Array = hits[r].map(func(h: Dictionary) -> float: return h.reach)
			for c in range(1, columns - 1):
				hits[r][c].reach = maxf(reach[c], (reach[c - 1] + reach[c + 1]) * 0.5)

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var rest := PackedFloat32Array()
	var indices := PackedInt32Array()
	var stride: int = _head_arrays[Mesh.ARRAY_BONES].size() / _head_arrays[Mesh.ARRAY_VERTEX].size()
	for r in rows:
		for c in columns:
			var h: Dictionary = hits[r][c]
			var fold: float = 0.0012 * sin(c * 1.9 + r * 0.8) * h.t
			var out: Vector3 = h.out
			var v: Vector3 = Vector3(0.0, h.y, eye_z - 0.095) + out * (h.reach + 0.007 + fold)
			vertices.append(v)
			uvs.append(Vector2(float(c) / columns, float(r) / rows))
			rest.append_array(PackedFloat32Array([v.x, v.y, v.z]))
			for b in 4:
				bones.append(_head_arrays[Mesh.ARRAY_BONES][h.vertex * stride + b])
				weights.append(_head_arrays[Mesh.ARRAY_WEIGHTS][h.vertex * stride + b])
	for r in rows - 1:
		for c in columns - 1:
			var a := r * columns + c
			indices.append_array(PackedInt32Array([a, a + 1, a + columns + 1, a, a + columns + 1, a + columns]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_INDEX] = indices
	var raw := ArrayMesh.new()
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var n := (vertices[indices[i + 2]] - vertices[indices[i]]).cross(vertices[indices[i + 1]] - vertices[indices[i]])
		for k in 3:
			normals[indices[i + k]] += n
	for v in normals.size():
		normals[v] = normals[v].normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	_skinned(_mesh_from(arrays), _head_skin, material, "Bandana")


func _add_hat() -> void:
	var beanie: bool = look.hat == "beanie"
	var material := cloth_material(_linear(look.hat_colour, 1.0), _linear(look.hat_colour, 1.0))
	material.set_shader_parameter("pattern", 6 if beanie else 0)
	var front := 0.047 if beanie else 0.056
	var back := -0.025 if beanie else 0.008
	material.set_shader_parameter("cut_front", front)
	material.set_shader_parameter("cut_back", back)
	var low := eye_y + back - 0.04
	var lift := 0.009
	_head_shell(func(v: Vector3) -> bool: return v.y > low, lift, material, "Hat")
	if beanie:
		return
	# the peak
	var brim := _attach("Bip01 Head", Vector3(0.0, eye_y + front + 0.006, eye_z - 0.095))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 18
	for i in steps:
		var quad: Array[Vector3] = []
		for k in [0, 1]:
			var s := float(i + k) / steps * 2.0 - 1.0
			var a := s * 0.95
			var inner := Vector3(sin(a) * 0.082, -0.002, cos(a) * (0.096 + lift))
			var length := 0.07 * (1.0 - s * s * s * s)
			var outer := inner + Vector3(sin(a) * length * 0.35, -0.004 - 0.014 * s * s, length)
			quad.append(inner)
			quad.append(outer)
		for index: int in [0, 1, 3, 0, 3, 2]:
			tool.add_vertex(quad[index])
	tool.generate_normals()
	var peak := MeshInstance3D.new()
	peak.mesh = tool.commit()
	var colour := _flat(Color.html(look.hat_colour).lightened(0.06), 0.85)
	for layer in 2:
		var sheet := MeshInstance3D.new()
		sheet.mesh = peak.mesh
		sheet.material_override = colour
		sheet.position.y = -0.0045 * layer
		brim.add_child(sheet)
	peak.free()


func _add_eyewear() -> void:
	var goggles: bool = look.eyewear == "goggles"
	var frame := _flat(Color(0.05, 0.047, 0.045), 0.4, 0.7)
	var lens := _flat(Color(0.34, 0.17, 0.05, 0.85) if goggles else Color(0.015, 0.018, 0.022, 0.94), 0.06, 0.5)
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var face := _attach("Bip01 Head", Vector3(0.0, eye_y - 0.001, eye_z + 0.02))
	var radius := 0.025 if goggles else 0.0225
	var squash := 0.85 if goggles else 0.68
	for side: float in [-1.0, 1.0]:
		var centre := Vector3(side * 0.033, 0.0, -0.002)
		var turn := Basis(Vector3.UP, side * 0.2)
		var disc := CylinderMesh.new()
		disc.top_radius = radius
		disc.bottom_radius = radius
		disc.height = 0.002
		var glass := MeshInstance3D.new()
		glass.mesh = disc
		glass.material_override = lens
		glass.transform = Transform3D(turn * Basis(Vector3.RIGHT, PI / 2.0).scaled(Vector3(1.1, 1.0, squash)), centre)
		face.add_child(glass)
		var ring := TorusMesh.new()
		ring.inner_radius = radius - (0.0008 if goggles else 0.0002)
		ring.outer_radius = radius + (0.0065 if goggles else 0.0018)
		var rim := MeshInstance3D.new()
		rim.mesh = ring
		rim.material_override = frame
		rim.transform = glass.transform
		face.add_child(rim)
		# arm back to the ear
		var start := centre + Vector3(side * radius, 0.004, -0.006)
		var elbow_ := Vector3(side * 0.077, 0.003, -0.045)
		var end := Vector3(side * 0.079, -0.004, -0.108)
		for pair: Array in [[start, elbow_], [elbow_, end]]:
			_rod(face, pair[0], pair[1], 0.0045 if goggles else 0.0018, frame)
	_rod(face, Vector3(-0.009, 0.006, 0.0), Vector3(0.009, 0.006, 0.0), 0.002, frame)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 8
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	instance.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
	parent.add_child(instance)
