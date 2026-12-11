extends Node
## UX5: screenshots of the new main menu and its panels (not part of the game).
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --path . --script tools/run.gd -- tools/shots_ux5.gd
## Pictures go to the user data folder (ux5_*.png). A saved run is made for the "save" shots and
## removed again at the end.

func wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://ux5_%s.png" % file)
	print("saved ux5_", file)


func _ready() -> void:
	await get_tree().process_frame
	var backup: String = FileAccess.get_file_as_string(RunSave.SAVE_PATH) if FileAccess.file_exists(RunSave.SAVE_PATH) else ""
	DirAccess.remove_absolute(RunSave.SAVE_PATH) # no saved run first (your own run is put back at the end)
	await _menu("no_save")
	var menu: MainMenu = get_tree().current_scene
	menu.new_big_button.pressed.emit()
	await wait(5)
	await snap("new_campaign")
	menu.coop_button.pressed.emit() # (switches panels the way a click on the menu would not – just for the picture)
	await wait(5)
	await snap("coop")
	menu._close_panel()
	menu.settings_button.pressed.emit()
	await wait(5)
	await snap("settings")
	menu.settings_menu.close()
	menu.credits_button.pressed.emit()
	await wait(5)
	await snap("credits")
	menu._close_panel()
	# With a saved run (battle 4, Normal).
	RunSave.start_new(1)
	RunSave.battle = 4
	RunSave._write()
	await _menu("save")
	menu = get_tree().current_scene
	menu.new_button.pressed.emit()
	await wait(3)
	menu.new_start.pressed.emit()
	await wait(5)
	await snap("confirm")
	DirAccess.remove_absolute(RunSave.SAVE_PATH)
	if backup != "":
		var f := FileAccess.open(RunSave.SAVE_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	get_tree().quit()


func _menu(file: String) -> void:
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
	await wait(40)
	await snap(file)
