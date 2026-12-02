extends SceneTree
## Pictures of the menu and the character creator, for checking the work.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1600, 900)
	Profile.folder = "user://test_shots"
	DirAccess.make_dir_recursive_absolute(Profile.folder)
	for i in Profile.SLOTS:
		Profile.remove(i)
	Profile.write(0, {"look": Looks.standard(), "played": 750.0})
	await process_frame
	var menu := MainMenu.new()
	root.add_child(menu)
	await _snap(args[0] + "/menu.png")
	menu.show_load()
	await _snap(args[0] + "/menu_load.png")
	menu.show_options()
	await _snap(args[0] + "/menu_options.png")
	menu.free()
	var stage := Stage.new()
	root.add_child(stage)
	var creator := Customiser.new()
	creator.setup(stage, Looks.standard())
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(creator)
	for page in Looks.PAGES.size():
		creator.show_page(page, true)
		if page == 3:
			creator.look.mask = "bandana"
			creator.show_page(page, true)
			creator._rebuild()
		await _snap(args[0] + "/creator_%d.png" % page)
	quit()


func _snap(path: String) -> void:
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(path)
