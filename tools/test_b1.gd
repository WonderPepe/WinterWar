extends Node
## Test for the battle briefing on the loading screen (B1, UX7): the loading screen shows the
## briefing of battle 1 (or of the Test Mode / continued battle) in the main menu's style – the
## battle's photo full screen, kicker, date, weather, the owner's text, the loading phrases above a
## thin line; no briefing for the benchmark; P4 web loading order. Not part of the game:
##   godot --headless --path . --script tools/run.gd -- tools/test_b1.gd

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	LoadingScreen.target_scene = "res://ui/controls_panel.tscn" # tiny scene instead of the whole game
	LoadingScreen.click_to_start = true
	MatchDirector.test_start_wave = 0
	var was_active: bool = RunSave.active
	RunSave.active = false
	var ls: LoadingScreen = load("res://ui/loading_screen.tscn").instantiate()
	add_child(ls)
	await get_tree().process_frame
	var left := ls.get_node_or_null("Root/Left")
	check(left != null, "battle 1: the left column (UX7)")
	check(_text(left, "Kicker") == "NEW CAMPAIGN · BATTLE 1 OF 10", "kicker: '%s'" % _text(left, "Kicker"))
	check(_text(left, "Date") == "30 November 1939" and _text(left, "Weather") == "Weather: Light Snowfall"
			and _text(left, "Briefing").begins_with("Soviet forces have crossed the border"),
			"…date, weather and the owner's text of 30 November 1939")
	check(left.get_node_or_null("RunLine") == null, "new campaign: no 'Your run' line")
	check(ls.background.texture != null and ls.background.texture.get_width() >= 1900, "the battle's photo full screen (1920 px)")
	check(not ls.title.visible and ls.get_node_or_null("Root/Center/VBox/MarchPath") == null, "no repeated title, no marching soldier")
	check(ls.start_button != null and not ls.start_button.visible and _text(ls.start_button, "Name") == "START BATTLE 1",
			"START BATTLE 1 waits hidden until the battle is ready")
	check(ls.status.get_parent().name == "LoadRow" and ls.get_node_or_null("Root/LoadRow/Line/Fill") != null and not ls.bar.visible,
			"the phrase above a thin line along the bottom; old bar hidden")
	check(LoadingScreen.phrase_for(0) == "Drafting recruits..." and LoadingScreen.phrase_for(5.9) == "Drafting recruits..."
			and LoadingScreen.phrase_for(6) == "Mixing Molotov cocktails in the local brewery..."
			and LoadingScreen.phrase_for(50) == "Cleaning the Pystykorva rifle barrels..."
			and LoadingScreen.phrase_for(97) == "Jamming enemy tanks with logs..."
			and LoadingScreen.phrase_for(99) == "Cocking the Suomi submachine gun..."
			and LoadingScreen.phrase_for(100) == "ALARM! TO THE POSITIONS!", "phrases follow the progress; 100 % = ALARM")
	check(ls.status.text == "Drafting recruits...", "status line starts with the first phrase")
	await get_tree().create_timer(1.0).timeout
	check(ls._shown > 10.0 and ls._shown < 40.0, "after ~1 s a quarter of the minimum time (%.0f %%)" % ls._shown)
	check(absf(ls.line_fill.anchor_right * 100.0 - ls._shown) < 0.5, "the line fills with the progress")
	ls.free()
	# P4: web build loads the battle's parts one by one, deepest parts first, the scene last.
	var order: PackedStringArray = LoadingScreen.dependency_order("res://scenes/game.tscn")
	check(order.size() > 50 and order[order.size() - 1] == "res://scenes/game.tscn"
			and order.find("res://levels/test_level.tscn") < order.size() - 1
			and order.find("res://levels/test_level.tscn") > order.find("res://resources/materials/snow_ground.tres")
			and order.find("res://resources/materials/snow_ground.tres") >= 0,
			"P4: dependency order of the battle (%d files, parts before the scenes that use them)" % order.size())
	check(not LoadingScreen.piecewise_loading(), "P4: desktop keeps the background loading")

	# Test Mode battle 9.
	MatchDirector.test_start_wave = 9
	ls = load("res://ui/loading_screen.tscn").instantiate()
	add_child(ls)
	await get_tree().process_frame
	left = ls.get_node("Root/Left")
	check(_text(left, "Date") == "13 February 1940" and _text(left, "Weather") == "Weather: Low Cloud and Fog\nVisibility: Moderate"
			and _text(left, "Kicker") == "TEST MODE · BATTLE 9 OF 10", "Test Mode battle 9: the briefing of 13 February 1940")
	ls.free()

	# A continued run at battle 4.
	MatchDirector.test_start_wave = 0
	RunSave.start_new(0)
	RunSave.battle = 4
	ls = load("res://ui/loading_screen.tscn").instantiate()
	add_child(ls)
	await get_tree().process_frame
	left = ls.get_node("Root/Left")
	check(_text(left, "Kicker") == "CONTINUING YOUR RUN · BATTLE 4 OF 10" and _text(left, "Date") == "22 December 1939",
			"continuing: battle 4, 22 December 1939")
	check(_text(left, "RunLine") == "Your run · 3 battles held · Easy", "run line: '%s'" % _text(left, "RunLine"))
	check(_text(ls.start_button, "Name") == "START BATTLE 4", "START BATTLE 4")
	ls.free()
	RunSave.active = was_active
	RunSave.battle = 1

	# The benchmark: no briefing, the old plain layout.
	LoadingScreen.click_to_start = false
	ls = load("res://ui/loading_screen.tscn").instantiate()
	add_child(ls)
	await get_tree().process_frame
	check(ls.get_node_or_null("Root/Left") == null and ls.bar.visible and ls.title.visible, "benchmark (no click): no briefing, the old bar")
	ls.free()
	LoadingScreen.click_to_start = true

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


func _text(n: Node, child: String) -> String:
	var l := n.get_node_or_null(child) as Label if n else null
	if l == null and n:
		l = n.find_child(child, true, false) as Label
	return l.text if l else ""
