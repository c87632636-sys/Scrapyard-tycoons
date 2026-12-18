extends Node3D
## MX WORLD - open world built from the ORIGINAL Project Stampede Mesa map (Terrain3D),
## original sky/lighting, original festival props and the original KMX500 dirt bike.
## Runs the original race/HUD systems. If the map can't load, use mx_world_fallback.tscn instead.

const MAP_PATH := "res://PROJECT_STAMPEDE_FILES/SCENES/MESA_ZONE/mesaCircuit3_master.tscn"
const BIKE_PATH := "res://PROJECT_STAMPEDE_FILES/MODELS/VEHICLES/DB_KMX500/PREFABS/DB_KMX500.tscn"
const PROP_PATHS := [
	"res://PROJECT_STAMPEDE_FILES/PREFABS/FESTIVALPROPS/balloon_1.tscn",
	"res://PROJECT_STAMPEDE_FILES/PREFABS/FESTIVALPROPS/balloon_2.tscn",
	"res://PROJECT_STAMPEDE_FILES/PREFABS/FESTIVALPROPS/balloon_3.tscn",
	"res://PROJECT_STAMPEDE_FILES/PREFABS/FESTIVALPROPS/ship_container_1.tscn",
	"res://PROJECT_STAMPEDE_FILES/PREFABS/FESTIVALPROPS/ship_container_2.tscn",
]
const PROP_COUNT := 40

var map: Node
var bike: Node
var spawn_pos := Vector3.ZERO
var spawn_yaw := 0.0
var hud: Label
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 20260717
	# the original game picks the bike in the garage menu; here it is always the KMX500
	VehicleRegistry.selected_vehicle = BIKE_PATH
	var packed: PackedScene = load(MAP_PATH)
	if packed == null:
		push_error("MX WORLD: original map failed to load - run mx_world_fallback.tscn")
		return
	# The original map scene contains the original GAME_HUD, RaceManager (spawns the player + dirt-bike AI
	# riders on the original spawnpoints) and sky, so all of it runs exactly as in Project Stampede.
	map = packed.instantiate()
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_scatter_props()

func _track_path() -> Path3D:
	return get_tree().get_first_node_in_group("TrackPath") as Path3D

func _ground(x: float, z: float, from_y: float = 800.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -400.0, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else NAN

func _find_spawn() -> void:
	var path := _track_path()
	var p := Vector3.ZERO
	if path and path.curve and path.curve.point_count > 1:
		var c := path.curve
		p = path.to_global(c.get_point_position(0))
		var nxt := path.to_global(c.get_point_position(1))
		spawn_yaw = atan2(-(nxt.x - p.x), -(nxt.z - p.z))
	var gy := _ground(p.x, p.z)
	spawn_pos = Vector3(p.x, (gy if not is_nan(gy) else p.y) + 1.5, p.z)

func _scatter_props() -> void:
	var path := _track_path()
	if path == null or path.curve == null: return
	var holder := Node3D.new(); holder.name = "OriginalProps"; add_child(holder)
	var loaded: Array[PackedScene] = []
	for pp in PROP_PATHS:
		if ResourceLoader.exists(pp): loaded.append(load(pp))
	if loaded.is_empty(): return
	var plen := path.curve.get_baked_length()
	for k in PROP_COUNT:
		var t := rng.randf() * plen
		var base := path.to_global(path.curve.sample_baked(t))
		var side := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(15.0, 80.0)
		var pos := base + side
		var gy := _ground(pos.x, pos.z, base.y + 300.0)
		if is_nan(gy): continue
		var inst := (loaded[rng.randi() % loaded.size()] as PackedScene).instantiate() as Node3D
		holder.add_child(inst)
		inst.global_position = Vector3(pos.x, gy, pos.z)
		inst.rotation.y = rng.randf() * TAU
