extends Node
## Automated test for UX9: the drawn controls picture – on the loading screen of a new campaign
## only, with Close / Show controls that never start the battle, and in the Controls panel.

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func click(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		get_viewport().push_input(ev, true)
		await seconds(0.05)


func _ready() -> void:
	await get_tree().process_frame
	var was := [RunSave.active, RunSave.battle, RunSave.retries]
	MatchDirector.test_start_wave = 0
	LoadingScreen.click_to_start = true
	NetworkManager.start_single_player()

	# --- When it is shown.
	RunSave.start_new(1)
	check(LoadingScreen.is_new_campaign(), "a new campaign shows the controls")
	RunSave.retries = 1
	check(not LoadingScreen.is_new_campaign(), "…battle 1 tried again: no")
	RunSave.retries = 0
	RunSave.battle = 4
	check(not LoadingScreen.is_new_campaign(), "…continuing at battle 4: no")
	RunSave.battle = 1
	MatchDirector.test_start_wave = 1
	check(not LoadingScreen.is_new_campaign(), "…Test Mode: no")
	MatchDirector.test_start_wave = 0
	NetworkManager.coop_battle = true
	check(not LoadingScreen.is_new_campaign(), "…co-op: no")
	NetworkManager.coop_battle = false
	MobileBattle.active = true
	check(not LoadingScreen.is_new_campaign(), "…the mobile battle: no")
	MobileBattle.active = false
	PhoneLayout.forced = 1
	check(not LoadingScreen.is_new_campaign(), "…a phone: no")
	var phone_panel: ControlsPanel = load("res://ui/controls_panel.tscn").instantiate()
	add_child(phone_panel)
	check(phone_panel.picture == null and phone_panel.scroll.visible and phone_panel.grid.get_child_count() > 10,
		"a phone's Controls still lists the touch controls")
	phone_panel.free()
	PhoneLayout.forced = -1

	# --- The picture shows every action, on every key it has.
	var pic := ControlsPicture.new()
	add_child(pic)
	for a: String in ControlsPicture.ACTIONS:
		check(int(pic.shown.get(a, 0)) == InputMap.action_get_events(a).size(), "%s is on the picture (%d)" % [a, pic.shown.get(a, 0)])
	await get_tree().process_frame
	check(is_equal_approx(pic.size.x, ControlsPicture.WIDTH), "no text makes the picture wider (%.0f)" % pic.size.x)
	for l: Label in pic.find_children("*", "Label", true, false):
		var key := l.get_parent().get_parent() as Panel
		if key and l.get_minimum_size().x > key.size.x - 2.0:
			check(false, "'%s' is wider than its key" % l.text)
	pic.free()

	# --- On the real loading screen.
	LoadingScreen.go(get_tree(), "res://scenes/game.tscn")
	var ls: LoadingScreen = null
	for i in 20:
		await seconds(0.05)
		ls = get_tree().root.get_node_or_null("LoadingScreen") as LoadingScreen
		if ls:
			break
	check(ls != null and ls.controls_box != null and ls.controls_box.visible and not ls.show_controls.visible, "the picture is up while loading")
	for i in 400:
		if ls._waiting_for_click:
			break
		await seconds(0.1)
	check(ls._waiting_for_click and ls.controls_box.visible, "…and still there when START is ready")
	var box: Rect2 = ls.controls_box.get_global_rect()
	check(not box.intersects(ls.left_column.get_global_rect()) and not box.intersects(ls.status.get_global_rect())
			and get_viewport().get_visible_rect().encloses(box), "it covers no text and fits the screen %s" % box)
	await click(box.position + Vector2(20, box.size.y - 10))
	check(ls._waiting_for_click and not ls._starting, "a click on the picture does not start the battle")
	await click(ls.close_controls.get_global_rect().get_center())
	check(not ls.controls_box.visible and ls.show_controls.visible, "Close: the picture is gone, Show controls is there")
	check(ls._waiting_for_click and not ls._starting and get_tree().paused, "…and the battle has not started")
	await click(ls.show_controls.get_global_rect().get_center())
	check(ls.controls_box.visible and not ls.show_controls.visible and not ls._starting, "Show controls brings it back, still no start")
	await click(ls.close_controls.get_global_rect().get_center())
	await click(box.get_center())
	check(ls._starting and not get_tree().paused, "closed, a click on the photo starts the battle as before")
	RunSave.active = was[0]
	RunSave.battle = was[1]
	RunSave.retries = was[2]
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
