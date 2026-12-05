extends SceneTree
func aabb(n: Node, xf := Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var m := c as MeshInstance3D
		var a := (n as Node3D).global_transform.affine_inverse() * m.global_transform * m.get_aabb() if n is Node3D else m.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out
func _initialize() -> void:
	var list := {
		"suburban": ["house_type01","house_type05","house_type10","house_type21","tree_large","tree_small","fence_wide","fence_large","path_short","driveway_short"],
		"city": ["building_A","building_C","building_G","car_taxi","car_sedan","streetlight","trafficlight_A","road_straight","road_junction","bush","base"],
		"furniture": ["couch","bed_double_A","table_medium","lamp_standing","rug_rectangle_A","shelf_A_big","armchair"],
		"kitchen": ["kitchencounter_sink","stove_multi","fridge_A","kitchentable_A","floor_kitchen","wall"]}
	for dir in list:
		for n in list[dir]:
			var p := "res://assets/kit/%s/%s.%s" % [dir, n, "glb" if dir == "suburban" else "gltf"]
			var ps: PackedScene = load(p)
			if ps == null:
				print("MISSING ", p)
				continue
			var inst := ps.instantiate()
			root.add_child(inst)
			var a := aabb(inst)
			print("SIZE %s/%s  %.2f x %.2f x %.2f  centre %.2f %.2f %.2f" % [dir, n, a.size.x, a.size.y, a.size.z, a.get_center().x, a.get_center().y, a.get_center().z])
			inst.queue_free()
	quit()
