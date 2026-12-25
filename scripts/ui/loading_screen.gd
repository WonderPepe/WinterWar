class_name LoadingScreen
extends CanvasLayer
## Shown between the main menu and the battle. Loading the battle takes a moment (especially in a
## browser): the scene and its 3D models are read, the terrain and the forest are built, and every
## effect is drawn once so the browser can prepare its shaders.
##
## Use: LoadingScreen.go(get_tree(), "res://scenes/game.tscn")
## This screen stays on top while the game starts underneath, and removes itself when ready.
##
## UX7 (owner-approved mockup, 11 Dec 2026) – the battle's briefing in the main menu's style:
## the battle's SA-kuva photo full screen (plain black and white, still), a dark fade on the left
## and along the bottom; on the left a gold line ("NEW CAMPAIGN · BATTLE 1 OF 10" / "CONTINUING
## YOUR RUN · …"), the date, the weather (typed), the owner's briefing text and, when continuing,
## "Your run · n battles held · difficulty". Along the bottom the owner's loading phrases above a
## thin bar that fills up; at the end "ALARM! TO THE POSITIONS!" and a cream START BATTLE n button.
## Single player always waits for the player (click / Space / Enter – desktop too): he starts when
## he has read the briefing; in a browser the same click locks the mouse. Co-op: as before (starts
## by itself when the mouse is already locked). The start fades in from black. The benchmark (no
## click) keeps the old plain layout: title, status line, bar, tip.
## UX9: a new campaign on a computer also shows the controls (`ControlsPicture`) on the right, with a
## Close button – then the whole photo is seen – and "Show controls" to bring them back.
## (Before UX7: B1 briefing beside a small photo, B2 marching soldier, P4 briefing faded at the click.)
##
## P4: in the web build (no threads) the battle's files are loaded one by one with a drawn frame
## in between (piecewise_loading()), instead of one long freeze that made browsers say "Page
## unresponsive".

const SCENE_PATH: String = "res://ui/loading_screen.tscn"
const TIPS: Array[String] = [
	"Hold the line through 10 battles. If too many Soviets get into the trench, the line breaks.",
	"F next to an ammo crate refills your spare ammunition and bandages.",
	"B puts on a bandage: +50 health, but you can't shoot for 3 seconds.",
	"The Maxim in the bunker overheats in long bursts – fire short bursts.",
	"Right mouse on the Maxim: aim through its own sights.",
	"Crouch (C) in the trench: you are harder to spot and to hit.",
	"Soldiers kneel to fire, then rush forward. Shoot them while they kneel.",
]

## [from percent, text] – the owner's phrases; the last one that has been reached is shown.
const PHRASES: Array = [
	[0, "Drafting recruits..."],
	[6, "Mixing Molotov cocktails in the local brewery..."],
	[12, "Digging communication trenches into the frozen ground..."],
	[18, "Reinforcing dugout roofs with heavy pine logs..."],
	[24, "Applying winter wax to wooden cross-country skis..."],
	[30, "Weaving barbed wire obstacles between tree stumps..."],
	[36, "Chopping frozen birch logs for the dugout stove..."],
	[42, "Positioning anti-tank boulders along the defensive line..."],
	[48, "Cleaning the Pystykorva rifle barrels..."],
	[54, "Thawing frozen machine gun mechanisms..."],
	[60, "Camouflaging concrete bunkers with snow and brush..."],
	[66, "Distributing white snow-camouflage suits..."],
	[72, "Intercepting enemy radio transmissions..."],
	[78, "Setting up tripwire mines in the deep snow..."],
	[84, "Sharpening knives and shovels..."],
	[90, "Surrounding enemy columns into a motti..."],
	[95, "Jamming enemy tanks with logs..."],
	[98, "Cocking the Suomi submachine gun..."],
]

const MIN_MARCH: float = 4.0 ## The phrases take at least this many seconds to reach 100 % (the real game only).
const ARRIVE_HOLD: float = 0.7 ## Co-op with the mouse locked: the bar stays full this long before the battle starts.
const LOAD_SLICE: float = 0.04 ## P4: web build – seconds of loading work between two drawn frames.
const START_FADE: float = 0.9 ## UX7: the battle fades in from black this long after START.
const ALARM_TEXT: String = "ALARM! TO THE POSITIONS!"
const ALARM_COLOR := Color(1.0, 0.29, 0.29)
const GOLD := Color("e6c27a")
const CREAM := Color("e8dcc0")
const INK := Color("16130f")
const MONO_FONT := "res://assets/fonts/FreeMonoBold.ttf"

## The scene to load next (set by go()).
static var target_scene: String = "res://scenes/game.tscn"
## The battle's briefing + "START" at the end (not for the benchmark).
static var click_to_start: bool = true

var _target_value: float = 0.0
var _waiting_for_click: bool = false
var _briefing_on: bool = false ## UX7: the briefing layout is shown (the real game, not the benchmark).
var _elapsed: float = 0.0 ## Seconds since the screen opened.
var _shown: float = 0.0 ## Progress 0..100 shown (never ahead of the real loading nor of MIN_MARCH).
var _starting: bool = false ## START was pressed: fading in to the battle.
var line_fill: ColorRect ## UX7: the thin bar's filled part.
var start_button: Button ## UX7: START BATTLE n (shown when ready, single player / click).
var left_column: VBoxContainer ## UX7: kicker, date, weather, briefing, run line, START.
var controls_box: PanelContainer ## UX9: the controls picture (null when it isn't a new campaign).
var close_controls: Button ## UX9: its Close button.
var show_controls: Button ## UX9: brings it back.
var fade_black: ColorRect ## UX7: black over everything for the fade into the battle.

@onready var bar: ProgressBar = $Root/Center/VBox/Bar
@onready var status: Label = $Root/Center/VBox/Status
@onready var tip: Label = $Root/Center/VBox/Tip
@onready var background: TextureRect = $Root/Background
@onready var title: Label = $Root/Center/VBox/Title
@onready var start_label: Label = $Root/Center/VBox/ClickToStart


## Switch to the loading screen, which then loads `scene`.
static func go(tree: SceneTree, scene: String, ask_click: bool = true) -> void:
	target_scene = scene
	click_to_start = ask_click
	tree.paused = false
	tree.change_scene_to_file(SCENE_PATH)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # keeps going even if the game pauses underneath
	layer = 60 # above the game's own screens (HUD, pause menu, shader warm-up)
	tip.text = "Tip: " + (MobileBattle.TIP if MobileBattle.active else TIPS.pick_random()) # MB3: the owner's tip
	if click_to_start:
		_build_briefing_layout()
	bar.value = 0.0
	start_label.visible = false
	_run()


## The phrase for `pct` percent (the last one whose percentage has been reached).
static func phrase_for(pct: float) -> String:
	if pct >= 100.0:
		return ALARM_TEXT
	var text: String = PHRASES[0][1]
	for p: Array in PHRASES:
		if pct >= float(p[0]):
			text = p[1]
	return text


## The battle the match starts at: battle 1, the Test Mode battle, or (D1) the battle a retried /
## continued run goes on from.
static func start_battle() -> int:
	var start: int = MatchDirector.test_start_wave
	if start <= 0 and RunSave.active:
		start = RunSave.battle
	return maxi(start, 1)


## The gold line above the date.
static func kicker_text(battle: int, total: int) -> String:
	var what: String = "NEW CAMPAIGN"
	if NetworkManager.coop_battle:
		what = "CO-OP"
	elif MatchDirector.test_start_wave > 0:
		what = "TEST MODE"
	elif RunSave.active and battle > 1:
		what = "CONTINUING YOUR RUN"
	return "%s · BATTLE %d OF %d" % [what, battle, total]


## UX9: true for a fresh campaign on a computer – not for Continue, a retried battle, co-op, Test
## Mode, the benchmark or a phone.
static func is_new_campaign() -> bool:
	return click_to_start and RunSave.active and RunSave.battle <= 1 and RunSave.retries == 0 \
			and MatchDirector.test_start_wave <= 0 and not NetworkManager.coop_battle \
			and not MobileBattle.active and not PhoneLayout.is_phone()


## UX7: photo, fades, the left column and the loading row along the bottom (all made in code; the
## scene's Title / Center are not used, its Status / Bar / Tip move to the bottom row).
func _build_briefing_layout() -> void:
	_briefing_on = true
	var root: Control = $Root
	var reports := load("res://resources/front_reports.tres") as FrontReports
	var total: int = reports.dates.size() if reports else 10
	var battle: int = clampi(start_battle(), 1, maxi(total, 1))
	var r: PackedStringArray = reports.get_report(battle) if reports else PackedStringArray()
	# The battle's photo, full screen, still, plain black and white (a little darker, like the menu's).
	var tex: Texture2D = reports.get_photo(battle) if reports else null
	var kicker: String = kicker_text(battle, total)
	var weather_text: String = reports.get_weather(battle) if reports else ""
	var start_text: String = "START BATTLE %d" % battle
	if MobileBattle.active:
		# MB3: the phone's battle – the owner's photo, date and name; the weather of that day.
		r = PackedStringArray([MobileBattle.DATE, MobileBattle.NAME])
		tex = load(MobileBattle.PHOTO) as Texture2D
		kicker = "MOBILE BATTLE"
		weather_text = reports.get_weather(MobileBattle.WEATHER_START) if reports else ""
		start_text = "START BATTLE"
	if tex:
		background.texture = tex
		background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		background.self_modulate = Color(0.74, 0.74, 0.74)
	var dark := Color(0.024, 0.031, 0.04)
	_add_gradient(root, "Fade", [[0.0, Color(dark, 0.94)], [0.32, Color(dark, 0.82)], [0.6, Color(dark, 0.3)], [0.78, Color(dark, 0.05)]], Vector2(1, 0))
	_add_gradient(root, "BottomFade", [[0.0, Color(dark, 0.0)], [0.58, Color(dark, 0.0)], [0.76, Color(dark, 0.6)], [1.0, Color(dark, 0.92)]], Vector2(0, 1))
	($Root/Center as Control).visible = false
	title.visible = false
	# Left column (same place as the main menu's).
	left_column = VBoxContainer.new()
	left_column.name = "Left"
	left_column.position = Vector2(72, 56)
	left_column.custom_minimum_size = Vector2(470, 0)
	left_column.add_theme_constant_override("separation", 0)
	left_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left_column)
	if r.size() == 2:
		_text(left_column, "Kicker", kicker, 13, GOLD)
		_gap(left_column, 8)
		_text(left_column, "Date", r[0], 50)
		_gap(left_column, 8)
		var weather := _text(left_column, "Weather", weather_text, 15, Color(1, 1, 1, 0.9))
		weather.add_theme_font_override("font", load(MONO_FONT))
		_gap(left_column, 16)
		var rule := ColorRect.new()
		rule.name = "Rule"
		rule.color = Color(CREAM, 0.35)
		rule.custom_minimum_size = Vector2(470, 1)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left_column.add_child(rule)
		_gap(left_column, 14)
		var text := _text(left_column, "Briefing", r[1], 18) # the owner's words, unchanged
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(470, 0)
		text.add_theme_constant_override("line_spacing", 6)
		if RunSave.active and battle > 1 and MatchDirector.test_start_wave <= 0 and not NetworkManager.coop_battle and not MobileBattle.active:
			_gap(left_column, 14)
			var held: int = battle - 1
			var run := _text(left_column, "RunLine", "Your run · %d battle%s held · %s" % [held, "" if held == 1 else "s",
					MainMenu.difficulty_name(RunSave.difficulty)], 14, Color(1, 1, 1, 0.8))
			run.add_theme_font_override("font", load(MONO_FONT))
	_gap(left_column, 26)
	start_button = _start_button(start_text)
	start_button.visible = false
	left_column.add_child(start_button)
	# The loading row along the bottom: phrase, thin bar, tip.
	var row := VBoxContainer.new()
	row.name = "LoadRow"
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 72
	row.offset_right = -72
	row.offset_top = -96
	row.offset_bottom = -26
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	for n: Label in [status, tip]:
		n.reparent(row, false)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		n.add_theme_constant_override("outline_size", 0)
		n.custom_minimum_size = Vector2.ZERO
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Color.WHITE)
	var track := ColorRect.new()
	track.name = "Line"
	track.color = Color(CREAM, 0.22)
	track.custom_minimum_size = Vector2(0, 3)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(track)
	row.move_child(track, status.get_index() + 1)
	line_fill = ColorRect.new()
	line_fill.name = "Fill"
	line_fill.color = CREAM
	line_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_fill.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	line_fill.anchor_right = 0.0
	track.add_child(line_fill)
	tip.add_theme_font_size_override("font_size", 13)
	tip.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	bar.visible = false # still counts; the thin line shows `_shown`
	var credit := _text(root, "PhotoCredit", "SA-Kuva", 12, Color(1, 1, 1, 0.8))
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	credit.offset_left = -228
	credit.offset_top = -40
	credit.offset_right = -28
	credit.offset_bottom = -20
	status.text = phrase_for(0.0)
	if is_new_campaign():
		_build_controls(root)
	fade_black = ColorRect.new()
	fade_black.name = "FadeBlack"
	fade_black.color = Color.BLACK
	fade_black.modulate.a = 0.0
	fade_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(fade_black)


## UX9: the controls picture at the right edge, level with the weather line.
func _build_controls(root: Control) -> void:
	controls_box = PanelContainer.new()
	controls_box.name = "Controls"
	controls_box.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.024, 0.031, 0.04, 0.74)
	frame.border_color = Color(CREAM, 0.28)
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(3)
	frame.content_margin_left = 18
	frame.content_margin_right = 18
	frame.content_margin_top = 16
	frame.content_margin_bottom = 16
	controls_box.add_theme_stylebox_override("panel", frame)
	root.add_child(controls_box)
	controls_box.add_child(ControlsPicture.new())
	_pin_top_right(controls_box, 72, 124)
	# A plain Control between: a PanelContainer would stretch the button over the whole picture.
	var layer_over := Control.new()
	layer_over.name = "Over"
	layer_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls_box.add_child(layer_over)
	close_controls = _small_button("CloseButton", "Close  ×")
	layer_over.add_child(close_controls)
	_pin_top_right(close_controls, -6, -6)
	close_controls.pressed.connect(_set_controls_open.bind(false))
	show_controls = _small_button("ShowControlsButton", "Show controls")
	(show_controls.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Color(0.024, 0.031, 0.04, 0.74)
	show_controls.visible = false
	root.add_child(show_controls)
	_pin_top_right(show_controls, 72, 124)
	show_controls.pressed.connect(_set_controls_open.bind(true))


func _set_controls_open(open: bool) -> void:
	controls_box.visible = open
	show_controls.visible = not open


## UX9: is this point on the controls picture or its buttons? (A click there must not start the battle.)
func _on_controls(point: Vector2) -> bool:
	for c: Control in [controls_box, show_controls]:
		if c and c.is_visible_in_tree() and c.get_global_rect().has_point(point):
			return true
	return false


func _small_button(n: String, text: String) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.focus_mode = Control.FOCUS_NONE # Space / Enter always mean START
	b.custom_minimum_size.y = 44
	SettingsMenu.white_button(b)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := b.get_theme_stylebox(st) as StyleBoxFlat
		box.content_margin_left = 14
		box.content_margin_right = 14
	b.add_theme_font_size_override("font_size", 14)
	return b


## Fixed to the parent's top right corner; grows to the left and down with its content.
func _pin_top_right(c: Control, right: float, top: float) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	c.offset_left = -right
	c.offset_right = -right
	c.offset_top = top
	c.offset_bottom = top


func _add_gradient(parent: Control, n: String, stops: Array, dir: Vector2) -> void:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for st: Array in stops:
		offs.append(st[0])
		cols.append(st[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2.ZERO
	t.fill_to = dir
	t.width = 4 if dir.x == 0.0 else 256
	t.height = 256 if dir.x == 0.0 else 4
	var tr := TextureRect.new()
	tr.name = n
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(tr)
	parent.move_child(tr, background.get_index() + 1)


func _text(parent: Node, n: String, text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.name = n
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _gap(parent: Node, h: float) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, h)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(g)


## The cream button, like the main menu's CONTINUE: a name and a typed line under it.
func _start_button(label: String) -> Button:
	var b := Button.new()
	b.name = "StartButton"
	b.custom_minimum_size = Vector2(380, 78)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.focus_mode = Control.FOCUS_NONE # the whole screen takes the click / Space / Enter (_input)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("f4ead2") if st == "hover" else CREAM
		box.set_corner_radius_all(2)
		b.add_theme_stylebox_override(st, box)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 24
	vb.offset_right = -24
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	_text(vb, "Name", label, 26, INK)
	var hint := _text(vb, "Line", "Tap to start" if (MobileBattle.active or PhoneLayout.is_phone()) else "Click or press Space", 14, Color("4a4238"))
	hint.add_theme_font_override("font", load(MONO_FONT))
	return b


func _process(delta: float) -> void:
	# The bar glides towards the real progress instead of jumping.
	bar.value = move_toward(bar.value, _target_value * 100.0, delta * 120.0)
	_elapsed += delta
	if _briefing_on:
		_update_march(delta)
	if controls_box and not _starting and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# UX9: the battle locks the mouse while it is still being prepared – Close needs it free.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The phrases and the line never get ahead of the real loading, nor of the minimum time.
func _update_march(_delta: float) -> void:
	_shown = minf(minf(bar.value, _elapsed / MIN_MARCH * 100.0), 100.0)
	status.text = phrase_for(_shown)
	status.add_theme_color_override("font_color", ALARM_COLOR if _shown >= 100.0 else Color.WHITE)
	if line_fill:
		line_fill.anchor_right = _shown / 100.0
		line_fill.offset_right = 0.0


## The click (or Enter / Space) that starts the battle. Locking the mouse must happen inside
## the browser's own click handling, so it is done right here in _input.
func _input(event: InputEvent) -> void:
	if not _waiting_for_click:
		return
	var mouse_click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed
	var key := event is InputEventKey and (event as InputEventKey).pressed \
			and (event as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	if mouse_click and _on_controls((event as InputEventMouseButton).position):
		return # UX9: Close / Show controls (the button itself gets the click)
	if mouse_click or key:
		get_viewport().set_input_as_handled()
		start_now()


## Leave the loading screen and start playing (UX7: the battle fades in from black).
func start_now() -> void:
	_waiting_for_click = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false
	for p in get_tree().get_nodes_in_group("players"):
		var pl := p as Player
		if pl and pl.input and pl.input.is_multiplayer_authority():
			pl.input.block_fire_until_release() # the START click must not fire the gun
	_fade_into_battle()


func _fade_into_battle() -> void:
	if fade_black == null or _starting:
		queue_free()
		return
	_starting = true
	fade_black.modulate.a = 1.0
	for c in ($Root as Control).get_children():
		if c != fade_black:
			(c as CanvasItem).visible = false
	var tw := create_tween()
	tw.tween_property(fade_black, "modulate:a", 0.0, START_FADE).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)


func _run() -> void:
	_step(0.02, "Loading the battle...")
	await _frames(2) # let the screen appear before the heavy work starts
	# 1) Read the scene and everything it uses (models, textures, sounds).
	if piecewise_loading():
		await _load_in_pieces(target_scene)
	elif ResourceLoader.load_threaded_request(target_scene) != OK:
		_fail()
		return
	var progress: Array = []
	while not piecewise_loading():
		var state := ResourceLoader.load_threaded_get_status(target_scene, progress)
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_fail()
			return
		_step(0.05 + 0.6 * float(progress[0] if not progress.is_empty() else 0.0), "Loading the battle...")
		await get_tree().process_frame
	var packed: PackedScene
	if piecewise_loading():
		packed = load(target_scene) as PackedScene # quick now: all its parts are in memory
	else:
		packed = ResourceLoader.load_threaded_get(target_scene) as PackedScene
	if packed == null:
		_fail()
		return
	# 2) Build it: the terrain, the forest and the trench are made when the scene starts.
	_step(0.7, "Building the trench and the forest...")
	await _frames(2)
	var game: Node = packed.instantiate()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	# 3) The shader warm-up draws every effect once (the browser prepares them).
	_step(0.85, "Preparing the effects...")
	await get_tree().process_frame
	while true:
		var warmup := get_tree().get_first_node_in_group("shader_warmup") as ShaderWarmup
		if warmup == null:
			break
		var waiting: bool = NetworkManager.coop_battle and warmup.progress <= 0.0 \
				and get_tree().get_nodes_in_group("players").is_empty()
		# NET1: in co-op the players come when every computer has loaded the battle.
		_step(0.85 + 0.14 * warmup.progress, "Waiting for the other soldiers..." if waiting else "Preparing the effects...")
		await get_tree().process_frame
	_step(1.0, "Ready")
	bar.value = 100.0
	await _frames(2)
	if _briefing_on:
		# The phrases run to 100 % (at least MIN_MARCH s in all).
		while _shown < 99.9:
			await get_tree().process_frame
	var single: bool = NetworkManager.is_single_player()
	if click_to_start and (single or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		# UX7: single player always waits for the player (he starts when he has read the briefing);
		# a browser also needs this click to lock the mouse. The battle waits (paused) underneath.
		if start_button:
			start_button.visible = true
		else:
			start_label.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if single:
			get_tree().paused = true
		_waiting_for_click = true
		return
	if _briefing_on:
		# Co-op with the mouse already locked: the full line a moment, then in.
		await get_tree().create_timer(ARRIVE_HOLD, true).timeout
	_fade_into_battle()


## P4: true in a browser build without threads (our web export). There "threaded" loading
## really happens all at once on the page's only thread, and the page freezes for many
## seconds ("Page unresponsive"). So we load the parts one by one instead.
static func piecewise_loading() -> bool:
	return OS.has_feature("web") and not OS.has_feature("threads")


## Every file `path` uses, the files THEY use, and so on – the deepest parts first and `path`
## itself last, so that each file finds its parts already loaded (Godot keeps them in memory).
static func dependency_order(path: String) -> PackedStringArray:
	var order := PackedStringArray()
	_collect_deps(path, {}, order)
	return order


static func _collect_deps(path: String, seen: Dictionary, order: PackedStringArray) -> void:
	if seen.has(path):
		return
	seen[path] = true
	for dep in ResourceLoader.get_dependencies(path):
		# A dependency looks like "uid://…::Type::res://path" (or just a path).
		var dep_path: String = dep.get_slice("::", 2) if dep.contains("::") else dep
		if dep_path.begins_with("uid://"):
			dep_path = ResourceUID.get_id_path(ResourceUID.text_to_id(dep_path))
		if dep_path.begins_with("res://"):
			_collect_deps(dep_path, seen, order)
	order.append(path)


## Load the scene's parts one after another, drawing a frame whenever about LOAD_SLICE
## seconds of work have been done, so the page keeps answering and the soldier keeps walking.
func _load_in_pieces(path: String) -> void:
	var parts: PackedStringArray = dependency_order(path)
	parts.remove_at(parts.size() - 1) # the scene itself is loaded by the caller
	var slice_start: int = Time.get_ticks_msec()
	for i in parts.size():
		if not ResourceLoader.has_cached(parts[i]):
			load(parts[i])
		if Time.get_ticks_msec() - slice_start > LOAD_SLICE * 1000.0:
			_step(0.05 + 0.6 * float(i + 1) / parts.size(), "Loading the battle...")
			await get_tree().process_frame
			slice_start = Time.get_ticks_msec()


func _step(value: float, text: String) -> void:
	_target_value = maxf(_target_value, value)
	if not _briefing_on: # (with the briefing layout the owner's phrases are the status line)
		status.text = text


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _fail() -> void:
	status.text = "Loading failed – please reload the page."
	push_error("LoadingScreen: could not load %s" % target_scene)
