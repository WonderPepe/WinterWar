extends Node
## UX7: screenshots of the loading screen (new campaign / continuing / ready) and the first moment
## of the battle (not part of the game).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1920x1080 --path . --script tools/run.gd -- tools/shots_ux7.gd
## Pictures go to the user data folder (ux7_*.png). Your saved run is not touched (RunSave in memory only).

func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://ux7_%s.png" % file)
	print("saved ux7_", file)


func seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _ready() -> void:
	await get_tree().process_frame
	MatchDirector.test_start_wave = 0
	RunSave.start_new(1) # UX9: a new campaign shows the controls picture
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), "res://scenes/game.tscn")
	await seconds(1.2)
	await snap("1_loading_new")
	var ls: LoadingScreen
	for i in 300:
		await seconds(0.1)
		ls = get_tree().root.get_node_or_null("LoadingScreen") as LoadingScreen
		if ls and ls._waiting_for_click:
			break
	await seconds(0.3)
	await snap("2_ready_new")
	if ls.controls_box:
		ls._set_controls_open(false)
		await seconds(0.2)
		await snap("2b_controls_closed")
	ls.start_now()
	await seconds(0.35)
	await snap("3_fade_in")
	while get_tree().root.has_node("LoadingScreen"): # (slow software rendering in the cloud)
		await seconds(0.1)
	var pm: Node = get_tree().current_scene.get_node_or_null("PauseMenu")
	if pm:
		pm.free()
	get_tree().paused = false
	var p: Player = get_tree().get_nodes_in_group("players")[0]
	p.input.set_process(false)
	await seconds(0.5)
	await snap("4_battle_banner")
	await seconds(5.5)
	await snap("5_after_banner")
	# A continued run at battle 4 (in memory only).
	RunSave.start_new(1)
	RunSave.battle = 4
	LoadingScreen.go(get_tree(), "res://scenes/game.tscn")
	for i in 300:
		await seconds(0.1)
		ls = get_tree().root.get_node_or_null("LoadingScreen") as LoadingScreen
		if ls and ls._waiting_for_click:
			break
	await seconds(0.3)
	await snap("6_ready_continue")
	RunSave.active = false
	get_tree().quit()
