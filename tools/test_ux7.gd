extends Node
## Automated test for UX7: starting a battle from the loading screen. Single player always waits for
## the player (START BATTLE n, desktop too), the start fades in from black, the "BATTLE n" banner
## comes at once with the date and no enemy list, and the top block (battle, enemies, kills /
## deaths) waits while it is up – the "Soviets in the trench" warning never waits.

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _ready() -> void:
	await get_tree().process_frame
	MatchDirector.test_start_wave = 0
	var was_active: bool = RunSave.active
	RunSave.active = false
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), "res://scenes/game.tscn")
	var ls: LoadingScreen = null
	for i in 300:
		await seconds(0.1)
		ls = get_tree().root.get_node_or_null("LoadingScreen") as LoadingScreen
		if ls and ls._waiting_for_click:
			break
	check(ls != null and ls._waiting_for_click, "the loading screen waits for the player when the battle is ready")
	await seconds(1.0)
	check(get_tree().root.get_node_or_null("LoadingScreen") != null and get_tree().paused,
		"…and keeps waiting (single player: the battle is paused underneath, no automatic start)")
	check(ls.start_button.visible and ls.status.text == LoadingScreen.ALARM_TEXT and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
		"START BATTLE 1, the ALARM line and a free mouse")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	Input.parse_input_event(space)
	await seconds(0.1)
	check(not get_tree().paused and ls._starting and ls.fade_black.modulate.a > 0.5, "Space starts: the picture fades in from black")
	var me := get_tree().get_nodes_in_group("players")[0] as Player
	check(me.input._block_fire_until_release, "the START click / key can't fire the gun (fire waits for the button to be let go)")
	await seconds(LoadingScreen.START_FADE + 0.3)
	check(get_tree().root.get_node_or_null("LoadingScreen") == null, "the loading screen is gone after the fade")
	var game: Node = get_tree().current_scene
	var pm: Node = game.get_node_or_null("PauseMenu")
	if pm:
		pm.free() # headless: the mouse can't be locked, the pause menu would open itself
	get_tree().paused = false
	var hud: HUD = game.get_node("HUD")
	await seconds(0.3)
	check(hud.wave_banner.text == "BATTLE 1" and hud.wave_banner.modulate.a > 0.9, "the BATTLE 1 banner comes at once")
	check(hud.banner_date.text == "30 November 1939" and hud.banner_sub.text == "Hold the line through 10 battles",
		"…with the date and 'Hold the line through 10 battles' ('%s' / '%s')" % [hud.banner_date.text, hud.banner_sub.text])
	var waves := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	check(waves.get_time_to_next_wave() > waves.first_wave_delay - 1.0,
		"the countdown to battle 1 waited for START (%.1f s of %.0f left)" % [waves.get_time_to_next_wave(), waves.first_wave_delay])
	check(not hud.banner_sub.text.contains("riflem") and not hud.banner_sub.text.contains("officer"), "…and no enemy list")
	check(hud.wave_banner.get_global_rect().end.y < hud.crosshair.get_global_rect().get_center().y - 60.0,
		"the banner sits above the crosshair")
	check(hud.wave_label.modulate.a < 0.1 and hud.enemies_label.modulate.a < 0.1 and hud.score_label.modulate.a < 0.1,
		"the top block waits while the banner is up")
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	# (the director counts the Soviets in the trench every frame: set it and draw the HUD at once;
	# the warning pulses 0.3–1.0, so only "not hidden" is checked – 0.5 failed on GitHub at a dim moment)
	director.in_trench = 2
	hud._update_waves(0.0)
	check(not HUD.TOP_BLOCK.has("TrenchAlert") and hud.trench_label.visible and hud.trench_label.modulate.a > 0.25
			and hud.wave_banner.modulate.a > 0.5, "…but 'SOVIETS IN THE TRENCH' shows at once, during the banner")
	director.in_trench = 0
	await seconds(hud.start_banner_time)
	check(hud.wave_banner.modulate.a < 0.01 and hud.wave_label.modulate.a > 0.99 and hud.score_label.modulate.a > 0.99,
		"after the banner the top block is back")
	RunSave.active = was_active
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
