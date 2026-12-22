extends Control
## MB0 lab page (not part of the game – only the "Web Lab" export starts here, through
## `application/run/main_scene.lab`; the production web export excludes `lab/*`).
## Shows the phone's details, a live gyro readout with a dot, and starts the bunker test
## (lab_run.gd). Results come back here to be copied into the chat.
## Plan: project doc `claude/plan-mobile-bunker-battle.md`, section 9.

const LabGyro = preload("res://lab/lab_gyro.gd")
const LabRun = preload("res://lab/lab_run.gd")
const LabTry = preload("res://lab/lab_try.gd")
const GAME_SCENE: String = "res://scenes/game.tscn"

static var invert_yaw: bool = false
static var invert_pitch: bool = false
static var xyz_order: bool = true ## true: alpha/beta/gamma = device x/y/z (the owner's phone); false: the web standard.
static var last_results: String = "" ## The latest bunker test (kept while the page is open).
## MB0b: the same battle, one cut after another (plan doc section 10).
static var MB0B_SERIES: Array = [
	_setup("A: 24 soldiers, physics 60", 24, 60, false, 45.0),
	_setup("B: 12 soldiers, physics 60", 12, 60, false, 45.0),
	_setup("C: 12 soldiers, physics 30", 12, 30, false, 45.0),
	_setup("D: 12 soldiers, physics 30, extras hidden", 12, 30, true, 45.0),
]

var _gyro_label: Label
var _dot_area: Control
var _dot := Vector2.ZERO ## Integrated look (radians): x = yaw, y = pitch.
var _results: TextEdit
var _events_last: int = 0
var _rate_time: float = 0.0
var _events_per_s: float = 0.0


func _ready() -> void:
	LabGyro.setup()
	# MB4e: the dip-finder lives for the whole lab visit (every mobile battle, however it was started).
	if not get_tree().root.has_node("LabDips"):
		var dips: Node = (load("res://lab/lab_dips.gd") as GDScript).new()
		dips.name = "LabDips"
		get_tree().root.add_child.call_deferred(dips)
	theme = load("res://ui/winter_theme.tres")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24
	scroll.offset_right = -24
	scroll.offset_top = 16
	scroll.offset_bottom = -16
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)
	_label(col, "WINTER WAR: SUMMA – MOBILE LAB (MB2)", 30)
	_label(col, "1. Turn the phone sideways and tap anywhere once (asks for motion access + full screen). Turn left/right and tilt up/down: the dot should follow.", 20)
	var info := _label(col, LabGyro.device_text() + "\nGodot sees: %s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()], 16)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var gyro_row := HBoxContainer.new()
	gyro_row.add_theme_constant_override("separation", 16)
	col.add_child(gyro_row)
	_dot_area = Control.new()
	_dot_area.custom_minimum_size = Vector2(260, 160)
	_dot_area.draw.connect(_draw_dot)
	gyro_row.add_child(_dot_area)
	var gyro_col := VBoxContainer.new()
	gyro_row.add_child(gyro_col)
	_gyro_label = _label(gyro_col, "", 18)
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 12)
	gyro_col.add_child(toggles)
	_toggle(toggles, "Invert left/right", invert_yaw, func(on: bool) -> void: invert_yaw = on)
	_toggle(toggles, "Invert up/down", invert_pitch, func(on: bool) -> void: invert_pitch = on)
	_toggle(toggles, "Standard axis order", not xyz_order, func(on: bool) -> void: xyz_order = not on)
	_button(toggles, "Centre dot", func() -> void: _dot = Vector2.ZERO)
	_label(col, "2. MB0b: the series (4 tests × 45 s, about 3½ min, all at 540 lines; turn the phone or drag to aim):", 20)
	var runs := HBoxContainer.new()
	runs.add_theme_constant_override("separation", 12)
	col.add_child(runs)
	_button(runs, "MB0b series", func() -> void: _start_run(MB0B_SERIES))
	_button(runs, "Single test – Low, 540 lines", func() -> void: _start_run([_setup("Low, 540 lines", 24, 60, false, 60.0)]))
	_label(col, "MB2: play the bunker battle (MB1: the Maxim only). To leave: II, then Main menu, then reload the page:", 20)
	var tries := HBoxContainer.new()
	col.add_child(tries)
	_button(tries, "MB2 – Play the bunker battle", func() -> void: _start_try(true))
	_button(tries, "MB1 – Try the Maxim (touch)", func() -> void: _start_try(false))
	_label(col, "3. Results (copy them into the chat):", 20)
	_results = TextEdit.new()
	_results.custom_minimum_size = Vector2(0, 340)
	_results.editable = false
	_results.text = last_results if last_results != "" else "(no test run yet)"
	col.add_child(_results)
	var copy_row := HBoxContainer.new()
	col.add_child(copy_row)
	_button(copy_row, "Copy results", func() -> void: DisplayServer.clipboard_set(_results.text))


func _process(delta: float) -> void:
	var g: Dictionary = LabGyro.read()
	var look: Vector2 = LabGyro.look_rate(g.rate, g.angle, invert_yaw, invert_pitch, xyz_order)
	_dot += Vector2(-look.y, -look.x) * delta # screen: right = turning right, down = looking down
	_dot = _dot.clamp(Vector2(-1.5, -1.0), Vector2(1.5, 1.0))
	_rate_time += delta
	if _rate_time >= 1.0:
		_events_per_s = (g.events - _events_last) / _rate_time
		_events_last = g.events
		_rate_time = 0.0
	_gyro_label.text = "Motion access: %s\nScreen angle: %d°\nTurning speed (deg/s): alpha %.0f  beta %.0f  gamma %.0f\nGyro events: %.0f per second" % [g.perm, g.angle, g.rate.x, g.rate.y, g.rate.z, _events_per_s]
	_dot_area.queue_redraw()


func _draw_dot() -> void:
	var s: Vector2 = _dot_area.size
	_dot_area.draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.08))
	_dot_area.draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.5), false, 1.0)
	_dot_area.draw_line(Vector2(s.x / 2, 0), Vector2(s.x / 2, s.y), Color(1, 1, 1, 0.2))
	_dot_area.draw_line(Vector2(0, s.y / 2), Vector2(s.x, s.y / 2), Color(1, 1, 1, 0.2))
	var p: Vector2 = s / 2 + Vector2(_dot.x / 1.5 * s.x / 2, _dot.y / 1.0 * s.y / 2)
	_dot_area.draw_circle(p, 9.0, Color(0.95, 0.85, 0.5))


static func _setup(name: String, enemies: int, physics: int, hide_extras: bool, seconds: float) -> Dictionary:
	return {"name": name, "enemies": enemies, "physics": physics, "hide_extras": hide_extras, "lines": 540, "seconds": seconds}


func _start_run(steps: Array) -> void:
	var run: Node = LabRun.new()
	run.name = "LabRun"
	var typed: Array[Dictionary] = []
	typed.assign(steps)
	run.set("steps", typed)
	get_tree().root.add_child(run)
	MatchDirector.test_start_wave = 0
	RunSave.active = false # the lab never touches a saved run
	MainMenu.start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE, false)


func _start_try(battle: bool) -> void:
	var t: Node = LabTry.new()
	t.name = "LabTry"
	t.set("battle", battle)
	get_tree().root.add_child(t)
	MatchDirector.test_start_wave = 0
	RunSave.active = false # the lab never touches a saved run
	MainMenu.start_pressed_msec = Time.get_ticks_msec()
	NetworkManager.start_single_player()
	LoadingScreen.go(get_tree(), GAME_SCENE) # with START – the same tap asks for motion access


func _label(parent: Node, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(0, 56)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _toggle(parent: Node, text: String, on: bool, changed: Callable) -> void:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_size_override("font_size", 18)
	c.toggled.connect(changed)
	parent.add_child(c)
