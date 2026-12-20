extends Node
## Automated test for UX8: the main menu on a phone. A computer (any mouse / touchpad) gets the menu
## exactly as before; a phone gets the centred layout, the owner's note, the cards one under another,
## a 720 × 1280 layout held upright and 1280 × 720 sideways; leaving the menu puts 1280 × 720 back.

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _menu() -> MainMenu:
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
	await wait(10)
	return get_tree().current_scene as MainMenu


func _ready() -> void:
	await get_tree().process_frame
	var root := get_tree().root
	# --- A computer: nothing changes ---
	PhoneLayout.forced = -1
	check(not PhoneLayout.is_phone(), "outside the browser it is never a phone")
	PhoneLayout.forced = 0
	var m := await _menu()
	check(m.phone_layout == null and m.get_node_or_null("PhoneLayout") == null, "computer: no phone layout")
	check(root.content_scale_size == Vector2i(1280, 720), "computer: the layout size stays 1280 × 720")
	check(m.menu_box.position == Vector2(72, 54) and m.menu_box.find_child("PhoneNote", true, false) == null,
		"computer: the menu on the left as before, no note")
	check(m.get_node_or_null("NewCampaign/Panel/VBox/Cards") is HBoxContainer and m.cards[0].get_parent().name == "Cards",
		"computer: the difficulty cards side by side as before")
	check(m.settings_menu.resolution_hint.modulate.a > 0.99, "computer: the 3D picture hint shows in Settings")
	# --- A phone ---
	PhoneLayout.forced = 1
	m = await _menu()
	var pl: PhoneLayout = m.phone_layout
	check(pl != null, "phone: the phone layout is made")
	var note := m.menu_box.find_child("PhoneNote", true, false) as PanelContainer
	check(note != null and (note.find_child("Text", true, false) as Label).text == "This game is designed for keyboard and mouse controls. Please switch to a desktop computer to play",
		"phone: the owner's note, word for word")
	var sb := note.get_theme_stylebox("panel") as StyleBoxFlat if note else null
	check(sb != null and sb.border_color.r > 0.99 and sb.border_color.g > 0.99 and sb.border_color.b > 0.99,
		"phone: the note has a white frame")
	check((m.menu_box.get_node("Subtitle") as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and m.coop_button.alignment == HORIZONTAL_ALIGNMENT_CENTER, "phone: the texts are centred")
	check(m.cards[0].get_parent().name == "CardColumn" and m.get_node_or_null("NewCampaign/Panel/VBox/CardColumn") is VBoxContainer,
		"phone: the cards one under another")
	pl.fit_to(Vector2i(390, 844))
	await wait(3)
	check(root.content_scale_size == Vector2i(720, 1280) and pl.upright, "phone upright: laid out for 720 × 1280")
	# (headless: the window itself is not a phone's, so the panels are measured against 720, not the view)
	var big: Button = m.new_big_button
	var r: Rect2 = big.get_global_rect()
	check(r.size.x >= PhoneLayout.WIDE - 1.0, "phone: the big button is %d wide" % roundi(r.size.x))
	var line: Label = big.get_node("VBox/Line")
	check(line.get_minimum_size().x <= line.size.x + 0.5, "phone: the date line fits in the big button")
	m.new_big_button.pressed.emit()
	await wait(3)
	var panel_rect: Rect2 = (m.get_node("NewCampaign/Panel") as Control).get_global_rect()
	check(panel_rect.size.x <= 700.0, "phone upright: New campaign fits in the 720 width (%d wide)" % roundi(panel_rect.size.x))
	m._close_panel()
	m.settings_menu.visible = true
	m.controls_panel.visible = true
	m.credits.visible = true
	await wait(3)
	for p: Control in [m.settings_menu.get_node("Panel"), m.controls_panel.get_node("Center/Panel"), m.get_node("Credits/Panel")]:
		var pr: Rect2 = p.get_global_rect()
		check(pr.size.x <= 700.0, "phone upright: %s fits in the 720 width (%d wide)" % [p.get_parent().name, roundi(pr.size.x)])
	m.settings_menu.visible = false
	m.controls_panel.visible = false
	m.credits.visible = false
	pl.fit_to(Vector2i(844, 390))
	await wait(3)
	check(root.content_scale_size == Vector2i(1280, 720) and not pl.upright, "phone sideways: back to 1280 × 720")
	var menu_end: float = note.get_global_rect().end.y
	check(menu_end < m.version_label.get_global_rect().position.y, "phone sideways: the note ends above the version line")
	pl.fit_to(Vector2i(390, 844))
	await wait(2)
	# Leaving the menu: the battle / loading screen get the normal layout again.
	get_tree().unload_current_scene()
	await wait(3)
	check(root.content_scale_size == Vector2i(1280, 720), "leaving the menu puts 1280 × 720 back")
	PhoneLayout.forced = -1
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
