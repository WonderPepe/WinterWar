class_name MainMenu
extends Control
## The first screen (UX5): an SA-kuva photo with the menu on the left. One big cream button –
## Continue (a saved run) or New campaign – then Co-op and the small links. New campaign opens a
## panel with the difficulty cards; with a saved run it asks before the run is replaced.
## Benchmark lives in Settings now. The scene is built by tools/build_main_menu.gd.

const GAME_SCENE: String = "res://scenes/game.tscn"
const BENCHMARK_SCENE: String = "res://scenes/benchmark.tscn"
const DIFFICULTY_NAMES: PackedStringArray = ["Easy", "Normal", "Hard"]
const MENU_MUSIC: String = "menu_music" ## RecordedSounds name: if the owner adds one, it plays instead of the wind.
## UX5c: the menu's photos, in turn (owner: the dugout first). They never move – they crossfade.
const PHOTOS: PackedStringArray = [
	"res://assets/photos/menu_sa_kuva_a_128.jpg", # the dugout
	"res://assets/photos/menu_sa_kuva_144608.jpg", # the open field
	"res://assets/photos/menu_sa_kuva_129503.jpg", # the bunker window
]
const PHOTO_INTERVAL: float = 30.0 ## Seconds of one photo before the next fades in (owner).
const PHOTO_FADE: float = 5.0 ## Seconds of the crossfade (owner).
const PHOTO_PRELOAD_AFTER: float = 1.5 ## The other photos load this long after the menu is up.

## UX5c: how many times the menu has opened since the game started (each visit starts with the next photo).
static var _visits: int = -1

## Time the last "start" button was pressed (used by the benchmark to measure load time).
static var start_pressed_msec: int = 0

@onready var backdrop: TextureRect = $Backdrop
@onready var backdrop2: TextureRect = $Backdrop2 ## UX5c: the next photo fades in here, over Backdrop.
@onready var continue_button: Button = $Left/Buttons/ContinueButton
@onready var new_big_button: Button = $Left/Buttons/NewCampaignBig ## The big one (no saved run).
@onready var new_button: Button = $Left/Buttons/NewCampaignButton ## The smaller one under Continue.
@onready var coop_button: Button = $Left/Buttons/CoopButton
@onready var settings_button: Button = $Left/Links/SettingsButton
@onready var controls_button: Button = $Left/Links/ControlsButton
@onready var credits_button: Button = $Left/Links/CreditsButton
@onready var quit_button: Button = $Left/Links/QuitButton
@onready var test_button: Button = $Left/Links/TestModeButton
@onready var sound_button: Button = $SoundButton
@onready var version_label: Label = $Version
@onready var menu_box: Control = $Left
@onready var dim: ColorRect = $Dim
@onready var new_panel: Control = $NewCampaign
@onready var cards: Array[Button] = [$NewCampaign/Panel/VBox/Cards/EasyCard,
		$NewCampaign/Panel/VBox/Cards/NormalCard, $NewCampaign/Panel/VBox/Cards/HardCard]
@onready var new_start: Button = $NewCampaign/Panel/VBox/Buttons/StartButton
@onready var new_back: Button = $NewCampaign/Panel/VBox/Buttons/BackButton
@onready var confirm_panel: Control = $ConfirmNew
@onready var confirm_message: Label = $ConfirmNew/Panel/VBox/Message
@onready var confirm_keep: Button = $ConfirmNew/Panel/VBox/Buttons/KeepButton
@onready var confirm_start: Button = $ConfirmNew/Panel/VBox/Buttons/StartAnywayButton
@onready var coop_panel: Control = $CoopChoice
@onready var host_button: Button = $CoopChoice/Panel/VBox/HostButton
@onready var join_button: Button = $CoopChoice/Panel/VBox/JoinButton
@onready var coop_info: Label = $CoopChoice/Panel/VBox/Info
@onready var coop_back: Button = $CoopChoice/Panel/VBox/Buttons/BackButton
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var controls_panel: ControlsPanel = $ControlsPanel
@onready var credits: Control = $Credits
@onready var credits_back: Button = $Credits/Panel/VBox/Buttons/BackButton
@onready var credits_scroll: ScrollContainer = $Credits/Panel/VBox/Scroll
@onready var test_panel: Control = $TestMode
@onready var test_wave: SpinBox = $TestMode/Panel/VBox/WaveRow/WaveSpin
@onready var test_info: Label = $TestMode/Panel/VBox/Info
@onready var test_start: Button = $TestMode/Panel/VBox/Buttons/StartButton
@onready var test_back: Button = $TestMode/Panel/VBox/Buttons/BackButton
@onready var menu_sound: AudioStreamPlayer = $MenuSound

var _saved: Dictionary = {} ## RunSave.peek(): the saved run, empty = none.
var _open_panel: Control = null ## The panel that is open now (null = the menu itself).
var _return_focus: Control = null ## Gets the focus back when the panel closes.
var photo_index: int = 0 ## UX5c: PHOTOS[photo_index] is showing.
var photo_left: float = PHOTO_INTERVAL ## Seconds until the next photo (counts only while the menu itself shows).
var _photo_textures: Array[Texture2D] = [null, null, null]
var _photo_fading: bool = false
var phone_layout: PhoneLayout = null ## UX8: only on a phone or tablet (PhoneLayout.is_phone()), else null.


func _ready() -> void:
	get_tree().paused = false
	MobileBattle.active = false # MB3: back in the menu – the mobile battle (and its touch mode) is over
	TouchControls.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit_button.visible = not OS.has_feature("web") # a browser tab can't be "quit"
	# The version number comes from Project Settings → Application → Config → Version.
	version_label.text = "Prototype · v%s" % ProjectSettings.get_setting("application/config/version", "?")
	_saved = RunSave.peek()
	_show_saved_run()
	continue_button.pressed.connect(_on_continue)
	new_big_button.pressed.connect(_open_new_campaign)
	new_button.pressed.connect(_open_new_campaign)
	coop_button.pressed.connect(func() -> void: _open(coop_panel, coop_button, host_button))
	settings_button.pressed.connect(func() -> void:
		_open(settings_menu, settings_button, null)
		settings_menu.open())
	settings_menu.show_benchmark = true
	settings_menu.benchmark_requested.connect(_on_benchmark)
	settings_menu.closed.connect(_close_panel)
	controls_button.pressed.connect(func() -> void:
		_open(controls_panel, controls_button, null)
		controls_panel.open())
	controls_panel.closed.connect(_close_panel)
	credits_button.pressed.connect(func() -> void:
		_open(credits, credits_button, credits_back)
		credits_scroll.scroll_vertical = 0) # start at the top
	credits_back.pressed.connect(_close_panel)
	quit_button.pressed.connect(get_tree().quit)
	# New campaign: the difficulty cards (saved in Settings, like the old dropdown), Start, Back.
	for i in cards.size():
		cards[i].pressed.connect(Settings.set_difficulty.bind(i))
	new_start.pressed.connect(_on_new_start)
	new_back.pressed.connect(_close_panel)
	confirm_keep.pressed.connect(_open_new_campaign)
	confirm_start.pressed.connect(_start_new_run)
	coop_back.pressed.connect(_close_panel)
	# Test mode: start the battle at any wave. Only when run from the Godot editor.
	test_button.visible = OS.has_feature("editor")
	test_wave.value = clampi(MatchDirector.test_start_wave, 1, int(test_wave.max_value))
	test_button.pressed.connect(func() -> void:
		test_info.text = "Difficulty: %s (New campaign → the cards)" % DIFFICULTY_NAMES[clampi(Settings.difficulty, 0, 2)]
		_open(test_panel, test_button, test_start))
	test_back.pressed.connect(_close_panel)
	test_start.pressed.connect(_on_test_start)
	_setup_coop()
	_setup_sound()
	_setup_photos()
	_setup_choices()
	if PhoneLayout.is_phone(): # UX8: a phone / tablet gets the centred layout and the owner's note
		phone_layout = PhoneLayout.new()
		phone_layout.name = "PhoneLayout"
		add_child(phone_layout)
		phone_layout.setup(self)
	_tell_page_ready()
	(continue_button if continue_button.visible else new_big_button).grab_focus()
	if NetworkManager.last_message != "":
		# NET1: why the co-op game ended (e.g. the host left).
		var note := Label.new()
		note.name = "CoopEndNote"
		note.text = NetworkManager.last_message
		note.add_theme_color_override("font_color", Color(1.0, 0.8, 0.6))
		note.add_theme_constant_override("outline_size", 0)
		$Left.add_child(note)
		NetworkManager.last_message = ""
	_auto_coop.call_deferred()


## UX10, browser only: the download page (web/shell.html) lies over the game until the menu has really been
## drawn; then it fades away. It shows the same photo and title in the same place, so only the buttons appear.
func _tell_page_ready() -> void:
	if not OS.has_feature("web"):
		return
	for i in 3: # (the first frame also prepares the menu's shaders and pictures)
		await get_tree().process_frame
	JavaScriptBridge.eval("if (window.summaMenuReady) { window.summaMenuReady(); }", true)


## Continue + small New campaign with a saved run; otherwise only the big New campaign.
func _show_saved_run() -> void:
	var has_save: bool = not _saved.is_empty()
	continue_button.visible = has_save
	new_button.visible = has_save
	new_big_button.visible = not has_save
	if has_save:
		var about := PackedStringArray() # date (if known) + difficulty
		if battle_date(_saved.battle) != "":
			about.append(battle_date(_saved.battle))
		about.append(difficulty_name(_saved.difficulty))
		(continue_button.get_node("VBox/Line") as Label).text = "Battle %d · %s" % [_saved.battle, " · ".join(about)]
		confirm_message.text = "Start a new campaign? Your run at Battle %d (%s) will be lost." % [_saved.battle, ", ".join(about)]


## The date of battle n from the briefings (resources/front_reports.tres), "" if there is none.
static func battle_date(n: int) -> String:
	var reports := load("res://resources/front_reports.tres") as FrontReports
	var r: PackedStringArray = reports.get_report(n) if reports else PackedStringArray()
	return r[0] if r.size() == 2 else ""


static func difficulty_name(d: int) -> String:
	return DIFFICULTY_NAMES[clampi(d, 0, DIFFICULTY_NAMES.size() - 1)]


# ---------------------------------------------------------------- panels
## Shows one panel over the dimmed menu; `back_to` gets the focus again when it closes.
func _open(panel: Control, back_to: Control, focus: Control) -> void:
	if _open_panel and _open_panel != panel:
		_open_panel.visible = false
	else:
		_return_focus = back_to
	_open_panel = panel
	dim.visible = true
	menu_box.visible = false
	panel.visible = true
	if focus:
		focus.grab_focus()


func _close_panel() -> void:
	if _open_panel:
		_open_panel.visible = false
	_open_panel = null
	dim.visible = false
	menu_box.visible = true
	if _return_focus and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()


func _open_new_campaign() -> void:
	var d: int = clampi(Settings.difficulty, 0, cards.size() - 1)
	cards[d].button_pressed = true
	_open(new_panel, new_button if new_button.visible else new_big_button, new_start)


## Start in the New campaign panel: ask first if a saved run would be replaced.
func _on_new_start() -> void:
	if not RunSave.peek().is_empty():
		_open(confirm_panel, null, confirm_keep) # Keep my run = the safe choice has the focus
		return
	_start_new_run()


## Esc (ui_cancel) closes the open panel (Settings and Controls close themselves).
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or _open_panel == null:
		return
	if _open_panel == settings_menu or _open_panel == controls_panel:
		return
	if _open_panel == confirm_panel:
		_open_new_campaign()
	else:
		_close_panel()
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- background and sound
## UX5c: each visit starts with the next photo (the first one of the game: the dugout).
func _setup_photos() -> void:
	_visits += 1
	photo_index = _visits % PHOTOS.size()
	_photo_textures[photo_index] = load(PHOTOS[photo_index])
	backdrop.texture = _photo_textures[photo_index]
	backdrop2.modulate.a = 0.0
	photo_left = PHOTO_INTERVAL
	# The other photos load a moment after the menu is up (the menu itself opens as fast as before).
	get_tree().create_timer(PHOTO_PRELOAD_AFTER).timeout.connect(func() -> void:
		for i in PHOTOS.size():
			if is_inside_tree() and _photo_textures[i] == null:
				_photo_textures[i] = load(PHOTOS[i]))


## Counts down only while the menu itself is showing (not under a panel or the co-op lobby).
func _process(delta: float) -> void:
	if not menu_box.visible or _photo_fading:
		return
	photo_left -= delta
	if photo_left <= 0.0:
		next_photo()


## The next photo fades in over PHOTO_FADE s, then becomes the bottom layer.
func next_photo() -> void:
	var nxt: int = (photo_index + 1) % PHOTOS.size()
	if _photo_textures[nxt] == null:
		_photo_textures[nxt] = load(PHOTOS[nxt])
	photo_index = nxt
	photo_left = PHOTO_INTERVAL
	_photo_fading = true
	backdrop2.texture = _photo_textures[nxt]
	backdrop2.modulate.a = 0.0
	if phone_layout:
		phone_layout.place_photos()
	var tw := create_tween()
	tw.tween_property(backdrop2, "modulate:a", 1.0, PHOTO_FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		backdrop.texture = backdrop2.texture
		if phone_layout:
			phone_layout.place_photos()
		backdrop2.modulate.a = 0.0
		_photo_fading = false)


## UX5c: the menu's choices (Continue, New campaign, Co-op): the selected one has the border and the
## sliding shade. The mouse selects too (hover = focus), so only one is ever highlighted.
func _setup_choices() -> void:
	# UX5e (owner): the highlight stays where the mouse last pointed – every menu item takes the focus
	# when the mouse comes onto it, and nothing happens when it leaves (no flash while crossing the gaps
	# between the links). A selected link: white text + a thin underline; a choice: border + shade.
	for l: Button in [settings_button, controls_button, credits_button, quit_button, test_button, sound_button]:
		l.mouse_entered.connect(func() -> void:
			if l.is_visible_in_tree() and not l.disabled:
				l.grab_focus())
	# The "go" buttons' shade knows their width.
	for g: Button in [new_start, test_start]:
		var gs := g.get_node_or_null("Sweep") as ColorRect
		if gs:
			g.resized.connect(func() -> void: (gs.material as ShaderMaterial).set_shader_parameter("width_px", g.size.x))
	for b: Button in [continue_button, new_big_button, new_button, coop_button]:
		var sweep := b.get_node("Sweep") as ColorRect
		b.mouse_entered.connect(func() -> void:
			if b.is_visible_in_tree():
				b.grab_focus())
		b.focus_entered.connect(func() -> void: sweep.visible = true)
		b.focus_exited.connect(func() -> void: sweep.visible = false)
		b.resized.connect(func() -> void: (sweep.material as ShaderMaterial).set_shader_parameter("width_px", b.size.x))
		(sweep.material as ShaderMaterial).set_shader_parameter("width_px", b.size.x)
		sweep.visible = b.has_focus()


## (UX5b: the photo stays still. A slow zoom moved it less than a pixel per frame, and the photo's
## fine detail shimmered – the owner saw it as flickering. Don't move the photo.)


## The menu sound: the owner's "menu_music" recording if there is one, else the game's wind.
## A browser only lets sound start after the first click – it simply begins then.
func _setup_sound() -> void:
	var stream: AudioStream = RecordedSounds.pick(MENU_MUSIC)
	if stream == null:
		var wind: AudioStreamWAV = load("res://assets/audio/wind_loop.wav")
		wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wind.loop_begin = 0
		wind.loop_end = int(wind.get_length() * wind.mix_rate) # in samples
		stream = wind
	menu_sound.stream = stream
	sound_button.pressed.connect(func() -> void:
		Settings.set_menu_sound(not Settings.menu_sound)
		_apply_sound())
	_apply_sound()


func _apply_sound() -> void:
	sound_button.text = "Sound on" if Settings.menu_sound else "Sound off"
	if Settings.menu_sound and not menu_sound.playing:
		menu_sound.play()
	elif not Settings.menu_sound:
		menu_sound.stop()


# ---------------------------------------------------------------- co-op
## NET1: the co-op panel's Host / Join open the lobby. ENet needs real network sockets, which a
## web page doesn't have, so in the browser both buttons stay off (co-op there needs WebRTC, later).
func _setup_coop() -> void:
	var lobby := CoopLobby.new()
	lobby.name = "CoopLobby"
	add_child(lobby)
	lobby.closed.connect(func() -> void:
		_open_panel = null
		dim.visible = false
		menu_box.visible = true
		coop_button.grab_focus())
	if not NetworkManager.coop_available():
		host_button.disabled = true
		join_button.disabled = true
		host_button.tooltip_text = "Co-op in the browser comes later. The desktop version can host."
		join_button.tooltip_text = host_button.tooltip_text
		return
	coop_info.text = "2–4 soldiers hold the line together, on this computer or over the local network."
	host_button.pressed.connect(func() -> void:
		_hide_for_lobby()
		lobby.open_host())
	join_button.pressed.connect(func() -> void:
		_hide_for_lobby()
		lobby.open_join())


func _hide_for_lobby() -> void:
	coop_panel.visible = false
	menu_box.visible = false
	dim.visible = true


## Launch options for testing two copies on one PC (Godot: Debug → Customize Run Instances):
##   --coop-host           host, and start the battle as soon as a second soldier has joined
##   --coop-join[=address] join (default 127.0.0.1), trying again until the host is there
##   --coop-wave=N         (with --coop-host) Test mode: start at battle N
## Only once per program start (not again after coming back to the menu).
static var _auto_done: bool = false

func _auto_coop() -> void:
	if _auto_done or not NetworkManager.coop_available():
		return
	_auto_done = true
	var args := PackedStringArray()
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	var host: bool = false
	var join_address: String = ""
	var wave: int = 0
	for a in args:
		if a == "--coop-host":
			host = true
		elif a == "--coop-join":
			join_address = "127.0.0.1"
		elif a.begins_with("--coop-join="):
			join_address = a.get_slice("=", 1)
		elif a.begins_with("--coop-wave="):
			wave = int(a.get_slice("=", 1))
	var lobby := get_node("CoopLobby") as CoopLobby
	if host:
		_hide_for_lobby()
		lobby.open_host()
		while is_inside_tree() and NetworkManager.is_coop() and NetworkManager.lobby_peers.size() < 2:
			await get_tree().process_frame
		if is_inside_tree() and NetworkManager.is_coop():
			NetworkManager.begin_battle(wave)
	elif join_address != "":
		_hide_for_lobby()
		lobby.open_join(join_address)
		# The host's window may start a moment later: try again every second until connected.
		while is_inside_tree() and lobby.visible:
			if not NetworkManager.is_coop():
				lobby._on_connect()
			await get_tree().create_timer(1.0).timeout
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer \
					and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				break


# ---------------------------------------------------------------- starting
## D1: go on with the saved run, from the battle after the last one held.
func _on_continue() -> void:
	if not RunSave.load_saved():
		_saved = {} # the file has gone meanwhile
		_show_saved_run()
		new_big_button.grab_focus()
		return
	MatchDirector.test_start_wave = 0
	start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE)


## A new run from battle 1 with the difficulty of the chosen card (an older saved run is only
## replaced once battle 1 is held).
func _start_new_run() -> void:
	MatchDirector.test_start_wave = 0
	RunSave.start_new(Settings.difficulty)
	start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE) # with the briefing and the marching soldier


## MB3: the phone's battle (the big button of the phone menu). Never touches the saved run.
func start_mobile_battle() -> void:
	MobileBattle.active = true
	MatchDirector.test_start_wave = 0
	RunSave.active = false
	start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE) # START BATTLE – the same tap asks for motion access


func _on_test_start() -> void:
	MatchDirector.test_start_wave = int(test_wave.value)
	RunSave.active = false # Test mode never touches the saved run
	start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE)


## Settings → Run benchmark.
func _on_benchmark() -> void:
	MatchDirector.test_start_wave = 0
	RunSave.active = false
	start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), BENCHMARK_SCENE, false) # the benchmark runs on its own
