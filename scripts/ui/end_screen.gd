class_name EndScreen
extends Control
## Shown when the battle is over: victory ("the line held") or defeat ("the line is broken"),
## with your statistics. D1: after a defeat "Retry battle n" plays the lost battle again, after a
## victory "New run" starts from battle 1 (single player); or back to the main menu.

const GAME_SCENE: String = "res://scenes/game.tscn"

@onready var title: Label = $Center/Panel/VBox/Title
@onready var subtitle: Label = $Center/Panel/VBox/Subtitle
@onready var stats: Label = $Center/Panel/VBox/Stats
@onready var report: Label = $Center/Panel/VBox/Report
@onready var again_button: Button = $Center/Panel/VBox/Buttons/PlayAgainButton
var _won: bool = false
var _lost_battle: int = 1 ## The battle the line broke in.

@onready var menu_button: Button = $Center/Panel/VBox/Buttons/MainMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # works while the game is paused
	visible = false
	again_button.pressed.connect(_on_play_again)
	menu_button.pressed.connect(NetworkManager.leave_game)


func open(director: MatchDirector, player: Player, reports: FrontReports = null) -> void:
	if MobileBattle.active:
		_open_mobile(director, player)
		return
	var won: bool = director.result == MatchDirector.Result.VICTORY
	_won = won
	_lost_battle = clampi(director.waves_cleared + 1, 1, maxi(director.waves_to_win, 1))
	again_button.text = "New run" if won else "Retry battle %d" % _lost_battle
	title.text = "THE LINE HELD" if won else "THE LINE IS BROKEN"
	title.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0) if won else Color(1.0, 0.55, 0.45))
	subtitle.text = ("Dusk falls over Summa. The attack has failed." if won
			else "The Soviets are in the trench. The position is lost.")
	# Victory: the date of the last battle held (the briefings are shown before the battles).
	var r: PackedStringArray = reports.get_report(director.waves_cleared) if reports and won else PackedStringArray()
	report.visible = r.size() == 2
	if report.visible:
		report.text = r[0]
	var shots: int = player.weapons.shots_fired
	var accuracy: int = roundi(100.0 * player.weapons.shots_hit / shots) if shots > 0 else 0
	var minutes: int = int(director.match_time) / 60
	# D1: in a run the numbers cover the whole run (they are carried over a retry / Continue).
	stats.text = "Difficulty: %s\nBattles held: %d / %d\nKills: %d\nDeaths: %d\nHits: %d %%  (%d / %d shots)\nTime: %d min %02d s" % [
		director.get_difficulty_name(), director.waves_cleared, director.waves_to_win,
		player.kills, player.deaths, accuracy, player.weapons.shots_hit, shots,
		minutes, int(director.match_time) % 60]
	stats.text += "\nGrenades thrown back: %d" % player.grab.thrown_back # GR2
	stats.text += "\nMelee kills: %d" % player.melee.kills # MC1
	if director.is_run():
		stats.text += "\nRetries: %d" % RunSave.retries
	again_button.visible = NetworkManager.is_single_player() or NetworkManager.is_coop_host()
	if NetworkManager.coop_battle:
		# NET2: in co-op the host decides – retry the lost battle / a new game, for everyone.
		again_button.text = "New game" if won else "Retry battle %d" % _lost_battle
		_set_note(menu_button, "Main menu ends the battle for everyone." if NetworkManager.is_coop_host()
				else "Waiting for the host: he can retry the battle for everyone.")
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if NetworkManager.is_single_player():
		get_tree().paused = true
	(again_button if again_button.visible else menu_button).grab_focus()


## MB3: the phone's battle – the owner's texts, the numbers, the best on this phone, Play again /
## End, and the full game's note with the address and Share.
func _open_mobile(director: MatchDirector, player: Player) -> void:
	var won: bool = director.result == MatchDirector.Result.VICTORY
	_won = won
	title.text = MobileBattle.WIN_TEXT if won else MobileBattle.LOSE_TEXT # the owner's words
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = 620.0
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0) if won else Color(1.0, 0.55, 0.45))
	var why: String = MobileBattle.DATE
	if not won:
		why = "The gunner has fallen." if player.is_dead else "%d Soviets got past." % director.got_past
	subtitle.text = why
	report.visible = false
	var waves_held: int = director.waves_cleared
	var result := {"waves": waves_held, "kills": player.kills, "won": won}
	var new_best: bool = MobileBattle.save_if_best(result)
	var best: Dictionary = MobileBattle.load_best()
	var minutes: int = int(director.match_time) / 60
	stats.text = "Waves held: %d / %d\nKills: %d\nHead shots: %d\nGrenades thrown back: %d\nGot past: %d / %d\nTime: %d min %02d s" % [
		waves_held, director.waves_to_win, player.kills, player.weapons.head_shots, player.grab.thrown_back,
		director.got_past, director.trench_limit, minutes, int(director.match_time) % 60]
	if new_best:
		stats.text += "\n\nA new best on this phone!"
	elif not best.is_empty():
		stats.text += "\n\nBest on this phone: %d waves, %d kills" % [int(best.waves), int(best.kills)]
	again_button.text = "Play again"
	again_button.visible = true
	menu_button.text = "End"
	for b: Button in [again_button, menu_button]:
		b.custom_minimum_size = Vector2(maxf(b.custom_minimum_size.x, 200.0), 72.0)
		b.add_theme_font_size_override("font_size", 28)
	_add_full_game_note()
	visible = true
	if NetworkManager.is_single_player():
		get_tree().paused = true
	again_button.grab_focus()


## MB3: the owner's note about the full game, the address and Share (made once, in code).
func _add_full_game_note() -> void:
	var box := title.get_parent() as VBoxContainer
	if box.has_node("FullGame"):
		return
	var col := VBoxContainer.new()
	col.name = "FullGame"
	col.add_theme_constant_override("separation", 8)
	box.add_child(col)
	var note := Label.new()
	note.name = "Note"
	note.text = PhoneLayout.NOTE # the owner's sentence
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 620.0
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	col.add_child(note)
	var url := Label.new()
	url.name = "Address"
	url.text = MobileBattle.FULL_GAME_URL.trim_prefix("https://")
	url.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	url.add_theme_font_size_override("font_size", 20)
	url.add_theme_color_override("font_color", Color("e6c27a"))
	col.add_child(url)
	var share := Button.new()
	share.name = "ShareButton"
	share.text = "Share"
	share.custom_minimum_size = Vector2(200, 64)
	share.add_theme_font_size_override("font_size", 24)
	share.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	SettingsMenu.white_button(share)
	share.pressed.connect(func() -> void: share.text = share_link())
	col.add_child(share)


## MB3: the phone's own share sheet (navigator.share); where there is none, the link goes to the
## clipboard. Returns the button's new text.
static func share_link() -> String:
	if OS.has_feature("web"):
		var js := "(function(){var d={title:'Winter War: Summa',text:'Winter War: Summa – hold the line at Summa, 1939–40.',url:'%s'};if(navigator.share){navigator.share(d).catch(function(){});return 'shared';}return 'none';})()" % MobileBattle.FULL_GAME_URL
		if str(JavaScriptBridge.eval(js, true)) == "shared":
			return "Share"
	DisplayServer.clipboard_set(MobileBattle.FULL_GAME_URL)
	return "Link copied"


## Single player. Defeat: the lost battle again, from the last checkpoint (the numbers of the
## failed try are dropped). Victory: a new run from battle 1.
func _on_play_again() -> void:
	if MobileBattle.active:
		# MB3: the phone's battle again (the switch stays on; the saved run is never touched).
		MatchDirector.test_start_wave = 0
		RunSave.active = false
		NetworkManager.start_single_player()
		LoadingScreen.go(get_tree(), GAME_SCENE)
		return
	if NetworkManager.coop_battle:
		# NET2: the host starts the battle again on every computer (lost battle / battle 1).
		NetworkManager.begin_battle(_lost_battle if MatchDirector.test_start_wave > 0 and not _won else 0,
				1 if _won else _lost_battle)
		return
	prepare_again()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE)


## Sets up what the next match starts as (separate from the scene change, so it can be tested).
func prepare_again() -> void:
	if MatchDirector.test_start_wave > 0:
		if not _won:
			MatchDirector.test_start_wave = _lost_battle # Test mode: no saved run involved
	elif _won:
		RunSave.start_new(Settings.difficulty)
	else:
		if not RunSave.active:
			# The game scene was started on its own (editor): make it a run at the lost battle.
			RunSave.start_new(Settings.difficulty)
			RunSave.battle = _lost_battle
		RunSave.retry()


## NET2: a small grey line under the buttons (made once, in code).
static func _set_note(beside: Control, text: String) -> void:
	var node: Node = beside.get_parent()
	while node != null and not node is VBoxContainer: # the panel's VBox (the buttons may sit in a row)
		node = node.get_parent()
	var box := node as VBoxContainer
	if box == null:
		return
	var note := box.get_node_or_null("CoopNote") as Label
	if note == null:
		note = Label.new()
		note.name = "CoopNote"
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_font_size_override("font_size", 15)
		note.add_theme_color_override("font_color", Color(0.8, 0.8, 0.75))
		box.add_child(note)
	note.text = text
	note.visible = text != ""
