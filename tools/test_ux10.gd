extends Node
## Automated test for UX10: the page shown while the browser version downloads (web/shell.html) and what the
## menu does for it. (The page itself in a real browser: tools/web_download_test.py after a web export.)

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _menu(phone: int) -> MainMenu:
	PhoneLayout.forced = phone
	MainMenu._visits = -1 # like a game just opened: the dugout photo
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
	await wait(10)
	return get_tree().current_scene as MainMenu


## Where the photo lies: x = how far it sticks out left / (left + right), 0.5 = the middle.
func _focus(m: MainMenu, layer: TextureRect) -> float:
	var left: float = -layer.position.x
	var right: float = layer.position.x + layer.size.x - m.size.x
	return left / (left + right) if left + right > 0.5 else 0.5


func _ready() -> void:
	await get_tree().process_frame
	# --- The page's file ---
	var preset := ConfigFile.new()
	preset.load("res://export_presets.cfg")
	check(preset.get_value("preset.0", "name") == "Web" and preset.get_value("preset.0.options", "html/custom_html_shell") == "res://web/shell.html",
		"the Web export uses web/shell.html")
	var page: String = FileAccess.get_file_as_string("res://web/shell.html")
	var source: String = FileAccess.get_file_as_string("res://web/shell_template.html")
	for w in ["$GODOT_PROJECT_NAME", "$GODOT_HEAD_INCLUDE", "$GODOT_URL", "$GODOT_CONFIG", "$GODOT_THREADS_ENABLED"]:
		check(page.contains(w), "the page has Godot's word %s" % w)
	check(not page.contains("@PHOTO@") and page.length() > 150000, "the photo and letters are inside the page (%d kB)" % (page.length() / 1000))
	var css: int = source.find("html, body, #canvas {")
	var style_end: int = source.find("</style>", css)
	check(page.contains(source.substr(css, style_end - css)) and page.ends_with(source.substr(source.find("<div id=\"status-fade\""))),
		"web/shell.html is up to date (else: python3 tools/make_web_shell.py)")
	# --- The computer's menu ---
	var m := await _menu(0)
	for l in ["Title/Top", "Title/Big", "Subtitle"]:
		var t: String = (m.menu_box.get_node(l) as Label).text
		check(page.contains(">%s<" % t), "the page and the menu say the same: '%s'" % t)
	check(MainMenu.PHOTOS[0].ends_with("menu_sa_kuva_a_128.jpg") and FileAccess.get_file_as_string("res://tools/make_web_shell.py").contains(MainMenu.PHOTOS[0].trim_prefix("res://")),
		"the page shows the menu's first photo")
	var line: Label = m.new_big_button.get_node("VBox/Line")
	check(line.text == "10 battles", "NEW CAMPAIGN says '10 battles', no dates (owner)")
	check(line.get_global_rect().end.x <= m.new_big_button.get_global_rect().end.x, "…and the line stays inside the button")
	check(m.backdrop.position == Vector2.ZERO and m.backdrop.size == m.size, "computer: the photo fills the screen as before")
	# --- An upright phone: the owner's photo position ---
	m = await _menu(1)
	var pl: PhoneLayout = m.phone_layout
	m.set_anchors_preset(Control.PRESET_TOP_LEFT)
	m.size = Vector2(720, 1558) # (headless: the window isn't a phone's, so the menu gets a phone's shape by hand)
	pl.fit_to(Vector2i(390, 844))
	m.size = Vector2(720, 1558)
	pl.place_photos()
	check(is_equal_approx(PhoneLayout.UPRIGHT_FOCUS[MainMenu.PHOTOS[0]], 0.62) and page.contains("object-position: 62% 50%"), "page and menu both use 62 %")
	check(absf(_focus(m, m.backdrop) - 0.62) < 0.01, "upright: the dugout photo is moved to 62 %% (%.2f)" % _focus(m, m.backdrop))
	check(absf(m.backdrop.size.x / m.backdrop.size.y - 1920.0 / 1080.0) < 0.01, "upright: the photo keeps its shape")
	m.next_photo()
	await wait(2)
	check(absf(_focus(m, m.backdrop2) - 0.5) < 0.01 and absf(_focus(m, m.backdrop) - 0.62) < 0.01, "the next photo fades in centred, the dugout stays where it is")
	m.size = Vector2(1558, 720)
	pl.fit_to(Vector2i(844, 390))
	check(m.backdrop.offset_left == 0.0 and m.backdrop.offset_right == 0.0, "sideways: the photo fills the screen as before")
	PhoneLayout.forced = -1
	print("RESULT: ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	get_tree().quit(1 if fails else 0)
