extends Node
## Autoload: renames "Project Stampede" -> "MX World" in every on-screen text (menus, loading
## screens, HUD, credits titles...) at runtime, so the original scenes need no edits.
## Also: F9 = jump to the MX World scene (original Mesa map with the original HUD) from anywhere.
const MX_SCENE := "res://PROJECT_STAMPEDE_FILES/MX_WORLD/mx_world.tscn"
const PAIRS := [["Project Stampede", "MX World"], ["PROJECT STAMPEDE", "MX WORLD"], ["Stampede", "MX World"], ["STAMPEDE", "MX WORLD"], ["stampede", "mx world"]]
var _acc := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_title("MX World")
	get_tree().node_added.connect(_fix)

func _rename(s: String) -> String:
	if not ("tampede" in s or "TAMPEDE" in s): return s
	for p in PAIRS:
		s = s.replace(p[0], p[1])
	return s

func _fix(n: Node) -> void:
	if n is Label or n is Button or n is LinkButton or n is RichTextLabel:
		if "text" in n:
			var t: String = n.text
			var r := _rename(t)
			if r != t: n.text = r

func _process(dt: float) -> void:
	_acc += dt
	if _acc > 0.5:           # catch text that scenes set after the node was added
		_acc = 0.0
		_sweep(get_tree().root)

func _sweep(n: Node) -> void:
	_fix(n)
	for c in n.get_children(): _sweep(c)

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F9:
		get_tree().paused = false
		get_tree().change_scene_to_file(MX_SCENE)
