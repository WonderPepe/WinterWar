extends Node
## Automated test for MB3: the mobile battle's menu, loading screen, hints, pause menu and end
## screen. A computer gets the old menu; a phone gets the battle button (campaign / co-op hidden)
## and the note's 2nd line; the owner's texts word for word; the best result in its own file; the
## campaign's saved run never touched.

var fails := 0
var game: Node
const OWNER_NAME := "Defend soviets attack, survive the waves"
const OWNER_WIN := "soviets attacks survived, Summa will hold."
const OWNER_LOSE := "The line is broken."
const OWNER_TIP := "Turn the phone to aim. Try to not overheat Maxim. Crouch when the shells come. Survive."


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _ready() -> void:
	await get_tree().process_frame
	run()


func menu_scene() -> MainMenu:
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
	await wait(0.5)
	return get_tree().current_scene as MainMenu


func run() -> void:
	var run_backup: String = FileAccess.get_file_as_string(RunSave.SAVE_PATH) if FileAccess.file_exists(RunSave.SAVE_PATH) else ""
	DirAccess.remove_absolute(MobileBattle.SAVE_PATH)
	# --- A computer: the old menu ---
	PhoneLayout.forced = 0
	var m: MainMenu = await menu_scene()
	check(m.find_child("BattleButton", true, false) == null, "computer: no mobile battle button")
	check(m.new_big_button.visible or m.continue_button.visible, "computer: New campaign / Continue as before")
	check(m.coop_button.visible, "computer: Co-op as before")
	# --- A phone ---
	PhoneLayout.forced = 1
	MobileBattle.active = true # (the menu must switch it off)
	m = await menu_scene()
	check(not MobileBattle.active and not TouchControls.active, "back in the menu: the mobile battle switch is off")
	var pl := m.get_node("PhoneLayout") as PhoneLayout
	var bb: Button = pl.battle_button
	check(bb != null and bb.visible and (bb.get_node("VBox/Name") as Label).text == OWNER_NAME.to_upper(), "phone: the big button has the owner's battle name")
	check(not m.continue_button.visible and not m.new_big_button.visible and not m.new_button.visible and not m.coop_button.visible,
		"phone: New campaign, Continue and Co-op hidden")
	var line2 := m.find_child("Line2", true, false) as Label
	check(line2 != null and line2.text == "This is a simplified mobile version: one battle on the Maxim. The full game needs a computer.",
		"phone: the note's 2nd line")
	check((m.find_child("Text", true, false) as Label).text == PhoneLayout.NOTE, "phone: the owner's note unchanged")
	m.controls_button.pressed.emit()
	await wait(0.2)
	var first_key: String = (m.controls_panel.grid.get_child(2) as Label).text
	check(first_key == "Turn the phone", "phone: Controls lists the touch controls ('%s')" % first_key)
	m.controls_panel.close()
	# --- The battle button → loading screen with the owner's texts ---
	bb.pressed.emit()
	check(MobileBattle.active and not RunSave.active, "battle button: the switch on, the saved run not used")
	await wait(3.0)
	var ls := get_tree().root.get_node_or_null("LoadingScreen")
	check(ls != null, "the loading screen opens")
	if ls:
		var left: Node = ls.left_column
		check((left.get_node("Kicker") as Label).text == "MOBILE BATTLE" and (left.get_node("Date") as Label).text == "13 February 1940",
			"loading: MOBILE BATTLE · 13 February 1940")
		check((left.get_node("Briefing") as Label).text == OWNER_NAME, "loading: the owner's battle name")
		check(ls.tip.text == "Tip: " + OWNER_TIP, "loading: the owner's tip")
		check((ls.background as TextureRect).texture != null and (ls.background as TextureRect).texture.resource_path == MobileBattle.PHOTO,
			"loading: the owner's photo (SA-kuva 144604)")
		var words: Array[String] = []
		for l in ls.start_button.find_children("*", "Label", true, false):
			words.append((l as Label).text)
		check(words.has("START BATTLE"), "loading: START BATTLE (%s)" % ", ".join(words))
		for k in 60:
			if ls.start_button.visible:
				break
			await wait(0.5)
		ls.start_now()
	await wait(3.0)
	var p := get_tree().get_first_node_in_group("players") as Player
	check(p != null and p.has_node("Touch"), "the battle is on (touch controls)")
	var touch := p.get_node("Touch") as TouchControls
	check(touch.hints != null, "first time: the hints show")
	touch._finger_down(9, Vector2(500, 300))
	touch._finger_up(9)
	check(touch.hints == null and MobileBattle.hints_seen(), "a tap: the hints go, remembered on the phone")
	var pm := get_tree().current_scene.get_node("PauseMenu")
	check((pm.resume_button as Button).custom_minimum_size.y >= 72.0, "pause menu: big buttons")
	# --- End screen: won ---
	p.god_mode = true
	var d := get_tree().get_first_node_in_group("match_director") as MatchDirector
	d.waves_cleared = 5
	p.kills = 40
	d.end_match(MatchDirector.Result.VICTORY)
	await wait(1.0)
	var es := get_tree().current_scene.get_node("HUD/EndScreen") as EndScreen
	check(es.visible and es.title.text == OWNER_WIN, "won: the owner's text")
	check(es.again_button.text == "Play again" and es.menu_button.text == "End", "won: Play again / End")
	var full := es.find_child("FullGame", true, false)
	check(full != null and (full.get_node("Note") as Label).text == PhoneLayout.NOTE and (full.get_node("Address") as Label).text == "wonderpepe.github.io/WinterWar/",
		"the full-game note + address")
	check(full != null and full.get_node_or_null("ShareButton") != null, "Share button")
	var best: Dictionary = MobileBattle.load_best()
	check(best.get("waves", 0) == 5 and best.get("kills", 0) == 40 and es.stats.text.contains("new best"), "the best result saved on the phone")
	# --- Play again: the battle again, still the mobile one; then lost ---
	es._on_play_again()
	check(MobileBattle.active, "Play again: still the mobile battle")
	await wait(4.0)
	var ls2 := get_tree().root.get_node_or_null("LoadingScreen")
	if ls2:
		for k in 60:
			if ls2.start_button.visible:
				break
			await wait(0.5)
		ls2.start_now()
	await wait(3.0)
	p = get_tree().get_first_node_in_group("players") as Player
	touch = p.get_node("Touch") as TouchControls
	check(touch.hints == null, "second battle: no hints")
	d = get_tree().get_first_node_in_group("match_director") as MatchDirector
	d.got_past = 5
	p.kills = 3
	d.end_match(MatchDirector.Result.DEFEAT)
	await wait(1.0)
	es = get_tree().current_scene.get_node("HUD/EndScreen") as EndScreen
	check(es.title.text == OWNER_LOSE, "lost: the owner's text")
	check(es.stats.text.contains("Best on this phone: 5 waves, 40 kills"), "lost: the best so far shown, not replaced")
	# --- The campaign's saved run untouched ---
	var run_now: String = FileAccess.get_file_as_string(RunSave.SAVE_PATH) if FileAccess.file_exists(RunSave.SAVE_PATH) else ""
	check(run_now == run_backup, "the campaign's saved run untouched")
	get_tree().paused = false
	DirAccess.remove_absolute(MobileBattle.SAVE_PATH)
	MobileBattle.active = false
	PhoneLayout.forced = -1
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
