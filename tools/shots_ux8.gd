extends Node
## UX8: screenshots of the main menu in the phone layout (not part of the game). Needs xvfb:
##   xvfb-run -a -s "-screen 0 1400x1000x24" godot --rendering-driver opengl3 --resolution 390x844 --path . --script tools/run.gd -- tools/shots_ux8.gd [prefix]
## (--resolution 844x390 for a phone held sideways). Pictures: user://ux8_<prefix>_*.png. A saved run
## is made for the "save" shot and your own run is put back at the end.

var prefix: String = "phone"


func wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://ux8_%s_%s.png" % [prefix, file])
	print("saved ux8_%s_%s" % [prefix, file])


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		prefix = args[1]
	PhoneLayout.forced = 1
	await get_tree().process_frame
	var backup: String = FileAccess.get_file_as_string(RunSave.SAVE_PATH) if FileAccess.file_exists(RunSave.SAVE_PATH) else ""
	DirAccess.remove_absolute(RunSave.SAVE_PATH)
	var menu := await _menu()
	await snap("menu")
	menu.new_big_button.pressed.emit()
	await wait(5)
	await snap("new_campaign")
	menu._close_panel()
	for p in [["coop", menu.coop_button], ["settings", menu.settings_button], ["controls", menu.controls_button], ["credits", menu.credits_button]]:
		(p[1] as Button).pressed.emit()
		await wait(5)
		await snap(p[0])
		if p[0] == "settings":
			menu.settings_menu.close()
		elif p[0] == "controls":
			menu.controls_panel.close()
		else:
			menu._close_panel()
		await wait(2)
	RunSave.start_new(1)
	RunSave.battle = 4
	RunSave._write()
	menu = await _menu()
	await snap("save")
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


func _menu() -> MainMenu:
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
	await wait(40)
	return get_tree().current_scene as MainMenu
