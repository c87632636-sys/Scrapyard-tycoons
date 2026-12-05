extends SceneTree
func _initialize() -> void:
	var g: Node = load("res://scripts/game.gd").new()
	print("LOADED ", g)
	for p in ["res://scripts/interior.gd", "res://scripts/fixgame.gd", "res://scripts/city.gd"]:
		print(p, " ", load(p) != null)
	quit()
