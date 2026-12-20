extends Node
## MB3: screenshots of the mobile battle's screens (not part of the game). Needs xvfb:
##   xvfb-run -a -s "-screen 0 2400x1200x24" godot --rendering-driver opengl3 --resolution 2400x1080 --path . --script tools/run.gd -- tools/shots_mb3.gd [prefix]
## (--resolution 1080x2400 for the menu upright). Pictures: user://mb3_<prefix>_*.png. The phone's
## best-result file is removed before and after.

var prefix: String = "side"


func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://mb3_%s_%s.png" % [prefix, file])
	print("saved mb3_%s_%s" % [prefix, file])


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		prefix = args[1]
	PhoneLayout.forced = 1
	DirAccess.remove_absolute(MobileBattle.SAVE_PATH)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
	await wait(1.5)
	await snap("menu")
	if prefix != "side":
		get_tree().quit()
		return
	var menu := get_tree().current_scene as MainMenu
	menu.controls_button.pressed.emit()
	await wait(0.5)
	await snap("controls")
	menu.controls_panel.close()
	(menu.get_node("PhoneLayout") as PhoneLayout).battle_button.pressed.emit()
	await wait(8.0)
	await snap("loading")
	var ls := get_tree().root.get_node_or_null("LoadingScreen")
	if ls:
		ls.start_now()
	await wait(3.0)
	await snap("hints")
	var p := get_tree().get_first_node_in_group("players") as Player
	p.god_mode = true
	var pm := get_tree().current_scene.get_node("PauseMenu")
	pm.open()
	await wait(0.5)
	await snap("pause")
	pm.resume()
	await wait(0.5)
	var d := get_tree().get_first_node_in_group("match_director") as MatchDirector
	d.waves_cleared = 5
	p.kills = 61
	d.end_match(MatchDirector.Result.VICTORY)
	await wait(1.0)
	await snap("won")
	DirAccess.remove_absolute(MobileBattle.SAVE_PATH)
	MobileBattle.active = false
	PhoneLayout.forced = -1
	get_tree().paused = false
	get_tree().quit()
