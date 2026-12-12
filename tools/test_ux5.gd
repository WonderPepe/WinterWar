extends Node
## Automated test for UX5: the new main menu (photo, Continue / New campaign, difficulty cards,
## "run will be lost" question, Co-op panel, Benchmark in Settings, menu sound, fits 1280 × 720).
## Uses user://run.cfg; a file that was there before the test is put back at the end.
## The Sound on/off setting is put back too.

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func open_menu() -> MainMenu:
	var menu: MainMenu = load("res://ui/main_menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	await frames(3)
	return menu


## Every visible button of the menu lies inside the 1280 × 720 screen.
func fits(menu: MainMenu) -> bool:
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720))
	for b in [menu.continue_button, menu.new_big_button, menu.new_button, menu.coop_button, menu.settings_button,
			menu.controls_button, menu.credits_button, menu.quit_button, menu.test_button, menu.sound_button]:
		var btn := b as Button
		if btn.is_visible_in_tree() and not screen.encloses(btn.get_global_rect()):
			print("  outside: ", btn.name, " ", btn.get_global_rect())
			return false
	return true


func _ready() -> void:
	await get_tree().process_frame
	get_window().size = Vector2i(1280, 720)
	var backup: String = FileAccess.get_file_as_string(RunSave.SAVE_PATH) if FileAccess.file_exists(RunSave.SAVE_PATH) else ""
	DirAccess.remove_absolute(RunSave.SAVE_PATH)
	var old_difficulty: int = Settings.difficulty
	var old_sound: bool = Settings.menu_sound

	# --- No saved run: one big New campaign button ---
	var menu := await open_menu()
	check(menu.backdrop.texture != null and menu.backdrop.texture.get_width() >= 1280, "the SA-kuva photo is the background")
	check(not menu.continue_button.visible and not menu.new_button.visible and menu.new_big_button.visible,
		"no saved run: the big New campaign button, no Continue")
	check(menu.new_big_button.has_focus(), "the big button has the keyboard focus")
	check(fits(menu), "every button fits in 1280 × 720 (no save)")
	check(menu.quit_button.visible == not OS.has_feature("web"), "Quit only outside the browser")

	# --- UX5c: the photos change (dugout first, every 30 s a 5 s crossfade, paused under a panel) ---
	check(menu.photo_index == 0 and menu.backdrop.texture.resource_path == MainMenu.PHOTOS[0]
			and MainMenu.PHOTOS[0].ends_with("a_128.jpg"), "UX5c: the first visit starts with the dugout photo")
	check(menu.new_big_button.get_node("Sweep").visible and not menu.coop_button.get_node("Sweep").visible,
			"UX5c: only the selected choice has the sliding shade")
	menu.coop_button.mouse_entered.emit()
	await frames(1)
	check(menu.coop_button.has_focus() and menu.coop_button.get_node("Sweep").visible
			and not menu.new_big_button.get_node("Sweep").visible, "UX5c: the mouse moves the selection (one highlighted)")
	# UX5e: the highlight stays where the mouse last pointed – a link takes it (white underline), the gaps
	# between the links change nothing (no flash on the choice), a choice takes it back.
	menu.settings_button.mouse_entered.emit()
	var underline := menu.settings_button.get_theme_stylebox("focus") as StyleBoxFlat
	check(menu.settings_button.has_focus() and not menu.coop_button.get_node("Sweep").visible
			and underline != null and underline.border_width_bottom == 1 and underline.border_width_top == 0 and underline.border_color == Color.WHITE,
			"UX5e: the mouse on Settings selects it (white underline), no choice highlighted")
	menu.settings_button.mouse_exited.emit() # crossing the gap to Credits
	await frames(1)
	check(menu.settings_button.has_focus() and not menu.coop_button.get_node("Sweep").visible
			and not menu.new_big_button.get_node("Sweep").visible, "UX5e: crossing a gap changes nothing (no flash on a choice)")
	menu.credits_button.mouse_entered.emit()
	check(menu.credits_button.has_focus(), "UX5e: …then Credits is selected")
	menu.new_big_button.mouse_entered.emit()
	await frames(1)
	check(menu.new_big_button.has_focus() and menu.new_big_button.get_node("Sweep").visible, "UX5e: back on a choice, it is highlighted again")
	var ring := menu.cards[0].get_theme_stylebox("focus") as StyleBoxFlat
	check(ring.border_color.is_equal_approx(Color(1, 1, 1, 0.9)), "UX5e: selection frames are white, not gold")
	menu.new_big_button.grab_focus()
	var shader_w: float = (menu.new_big_button.get_node("Sweep").material as ShaderMaterial).get_shader_parameter("width_px")
	check(absf(shader_w - menu.new_big_button.size.x) < 1.0, "UX5c: the shade knows the button's width (%.0f px)" % shader_w)
	menu.photo_left = 0.05
	await get_tree().create_timer(0.2).timeout
	check(menu._photo_fading and menu.backdrop2.modulate.a < 0.5 and menu.photo_index == 1, "UX5c: at 0 s the next photo starts to fade in (%s, %.2f, %d)" % [menu._photo_fading, menu.backdrop2.modulate.a, menu.photo_index])
	await get_tree().create_timer(MainMenu.PHOTO_FADE + 0.4).timeout
	check(not menu._photo_fading and menu.backdrop.texture.resource_path == MainMenu.PHOTOS[1] and menu.backdrop2.modulate.a < 0.01
			and absf(menu.photo_left - MainMenu.PHOTO_INTERVAL) < 1.0, "UX5c: after the fade the field photo shows, the next change in ~30 s")
	menu.new_big_button.pressed.emit()
	var left_before: float = menu.photo_left
	await get_tree().create_timer(0.5).timeout
	check(is_equal_approx(menu.photo_left, left_before), "UX5c: the countdown waits while a panel is open")
	menu.new_back.pressed.emit()

	# --- New campaign: cards, Back ---
	Settings.difficulty = 2
	menu.new_big_button.pressed.emit()
	check(menu.new_panel.visible and menu.dim.visible and not menu.menu_box.visible, "New campaign opens its panel over a dim layer")
	check(menu.cards[2].button_pressed and not menu.cards[1].button_pressed, "the card of the saved difficulty (Hard) is chosen")
	check(menu.new_start.has_focus(), "Start has the focus")
	menu.cards[0].pressed.emit()
	check(Settings.difficulty == 0, "the Easy card sets the difficulty")
	# UX5d: white cards (bright border = chosen), START with the shade, BACK with a thin white border.
	var on_box := menu.cards[0].get_theme_stylebox("pressed") as StyleBoxFlat
	var off_box := menu.cards[0].get_theme_stylebox("normal") as StyleBoxFlat
	check(on_box.border_color.is_equal_approx(Color(1, 1, 1, 0.95)) and off_box.border_color.a < 0.3,
			"UX5d: the chosen card has a bright white border, the others a faint one")
	check(menu.new_start.get_node("Sweep").visible and menu.new_back.get_theme_stylebox("normal") is StyleBoxFlat
			and (menu.new_back.get_theme_stylebox("normal") as StyleBoxFlat).border_color.is_equal_approx(Color(1, 1, 1, 0.35)),
			"UX5d: START has the sliding shade, BACK a thin white border")
	menu.new_back.pressed.emit()
	check(not menu.new_panel.visible and not menu.dim.visible and menu.menu_box.visible and menu.new_big_button.has_focus(),
		"Back closes it, the focus goes back")

	# --- Co-op panel ---
	menu.coop_button.pressed.emit()
	check(menu.coop_panel.visible, "Co-op opens the Host / Join panel")
	check(menu.host_button.disabled == not NetworkManager.coop_available(), "Host / Join only where co-op works (not in the browser)")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await frames(2)
	check(not menu.coop_panel.visible and menu.menu_box.visible, "Esc closes the Co-op panel")

	# --- Settings: Benchmark inside, sections, quality help ---
	menu.settings_button.pressed.emit()
	await frames(1)
	var sm: SettingsMenu = menu.settings_menu
	check((sm.back.get_theme_stylebox("normal") as StyleBoxFlat).border_color.is_equal_approx(Color(1, 1, 1, 0.35)),
		"UX5d: Settings' buttons have the thin white border")
	check(sm.visible and sm.benchmark_button != null and sm.benchmark_button.is_visible_in_tree(), "Settings has Run benchmark (main menu)")
	check(sm.grid.get_node_or_null("SectionGraphics") != null and sm.grid.get_node_or_null("SectionSound") != null, "Settings has section headings")
	sm.quality.select(0)
	sm.quality.item_selected.emit(0)
	check(sm.note.text.begins_with("Low:"), "help line for Low")
	sm.quality.select(2)
	sm.quality.item_selected.emit(2)
	check(sm.note.text.begins_with("High:"), "help line follows the chosen quality (High)")
	var sm_rect: Rect2 = (sm.get_node("Panel") as Control).get_global_rect()
	check(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(sm_rect), "Settings fits in 1280 × 720 (%s)" % sm_rect)
	sm.close()
	check(menu.menu_box.visible and not menu.dim.visible, "closing Settings shows the menu again")
	var pause_settings: SettingsMenu = load("res://ui/settings_menu.tscn").instantiate()
	add_child(pause_settings)
	await frames(1)
	check(not pause_settings.benchmark_button.visible, "pause-menu Settings: no Benchmark")
	pause_settings.queue_free()

	# --- Sound on / off is remembered ---
	Settings.menu_sound = true
	menu._apply_sound()
	check(menu.menu_sound.stream != null and menu.sound_button.text == "Sound on", "menu sound has a stream and the button says Sound on")
	menu.sound_button.pressed.emit()
	check(not Settings.menu_sound and not menu.menu_sound.playing and menu.sound_button.text == "Sound off", "Sound off stops it")
	var cfg := ConfigFile.new()
	cfg.load(Settings.SAVE_PATH)
	check(cfg.get_value("audio", "menu_sound", true) == false, "Sound off is saved in settings.cfg")
	menu.sound_button.pressed.emit()
	check(Settings.menu_sound and menu.sound_button.text == "Sound on", "Sound on again")
	menu.queue_free()
	await frames(1)

	# --- A saved run: Continue names battle, date and difficulty; New campaign asks first ---
	RunSave.start_new(1)
	RunSave.battle = 4
	RunSave._write()
	RunSave.active = false
	menu = await open_menu()
	var line: String = (menu.continue_button.get_node("VBox/Line") as Label).text
	check(menu.continue_button.visible and menu.new_button.visible and not menu.new_big_button.visible,
		"saved run: Continue + New campaign")
	check(line == "Battle 4 · 22 December 1939 · Normal", "Continue says '%s'" % line)
	check(menu.photo_index == 1 and menu.backdrop.texture.resource_path == MainMenu.PHOTOS[1],
			"UX5c: the next visit starts with the next photo (the field)")
	check(menu.continue_button.has_focus(), "Continue has the focus")
	check(fits(menu), "every button fits in 1280 × 720 (saved run)")
	menu.new_button.pressed.emit()
	menu.new_start.pressed.emit()
	check(menu.confirm_panel.visible and not menu.new_panel.visible, "Start with a saved run asks first")
	check(menu.confirm_message.text.contains("Battle 4 (22 December 1939, Normal)"), "the question names the run: %s" % menu.confirm_message.text)
	check(menu.confirm_keep.has_focus(), "Keep my run (the safe choice) has the focus")
	menu.confirm_keep.pressed.emit()
	check(menu.new_panel.visible and not menu.confirm_panel.visible, "Keep my run goes back to the cards")
	check(not RunSave.peek().is_empty(), "the saved run is untouched")
	Input.parse_input_event(esc)
	await frames(2)
	check(not menu.new_panel.visible and menu.menu_box.visible and menu.new_button.has_focus(), "Esc closes New campaign, focus back on it")
	menu.queue_free()
	await frames(1)

	# --- Put things back ---
	DirAccess.remove_absolute(RunSave.SAVE_PATH)
	if backup != "":
		var f := FileAccess.open(RunSave.SAVE_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	Settings.difficulty = old_difficulty
	Settings.set_menu_sound(old_sound)
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
