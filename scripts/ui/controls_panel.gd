class_name ControlsPanel
extends Control
## "Controls" (main menu and pause menu). UX9: on a computer the drawn keyboard and mouse
## (`ControlsPicture`); on a phone and in the mobile battle a list of the touch controls.
## Back or Esc closes it.

signal closed

## MB3: the list on a phone (and in the mobile battle): a section title (a String) or a row
## [what to touch, what it does].
const TOUCH_ROWS: Array = [
	"AIMING",
	["Turn the phone", "Turns the Maxim (the gyroscope)"],
	["Drag a finger", "Turns the Maxim too – on any free spot, also on FIRE"],
	"THE MAXIM",
	["FIRE", "Fire (hold) – short bursts keep the water jacket from boiling"],
	["SIGHTS", "Look through the sights (tap on / off)"],
	["BELT", "A new belt"],
	["CROUCH", "Duck below the firing hole – safe from shells (tap on / off)"],
	["THROW BACK", "Shown when a grenade lands next to you – grab it and throw it out"],
	"OTHER",
	["II", "Pause menu"],
]
## Test keys: a small line under the picture, only when the game runs from the Godot editor.
const DEBUG_ROWS: Array = [
	["debug_god_mode", "God mode"],
	["debug_enemy_labels", "Enemy labels"],
	["debug_overlay", "Debug overlay"],
	["debug_spawn_tank", "Bring a tank"],
	["debug_destroy_tank", "Knock out the nearest tank"],
]

var picture: ControlsPicture ## UX9: the keyboard and mouse (null on a phone: the list is shown).

@onready var grid: GridContainer = $Center/Panel/VBox/Scroll/Grid
@onready var scroll: ScrollContainer = $Center/Panel/VBox/Scroll
@onready var back: Button = $Center/Panel/VBox/BackButton


func _ready() -> void:
	back.pressed.connect(close)
	SettingsMenu.white_button(back) # UX5d
	if PhoneLayout.is_phone() or TouchControls.active or MobileBattle.active:
		_fill_touch()
	else:
		_show_picture()


func open() -> void:
	visible = true
	scroll.scroll_vertical = 0 # start at the top
	back.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


## UX9: the picture instead of the list, in the menu's style (title left, Back right).
func _show_picture() -> void:
	var box: VBoxContainer = $Center/Panel/VBox
	var title: Label = box.get_node("Title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_constant_override("outline_size", 0)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("101317")
	frame.border_color = Color(ControlsPicture.CREAM, 0.25)
	frame.set_border_width_all(1)
	frame.content_margin_left = 36
	frame.content_margin_right = 36
	frame.content_margin_top = 24
	frame.content_margin_bottom = 26
	($Center/Panel as PanelContainer).add_theme_stylebox_override("panel", frame)
	scroll.visible = false
	picture = ControlsPicture.new()
	box.add_child(picture)
	box.move_child(picture, title.get_index() + 1)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.custom_minimum_size = Vector2(100, 44)
	if OS.has_feature("editor"):
		var keys := PackedStringArray()
		for row: Array in DEBUG_ROWS:
			keys.append("%s %s" % [key_text(row[0]), row[1]])
		var test_keys := Label.new()
		test_keys.name = "TestKeys"
		test_keys.text = "Test keys (editor only): " + " · ".join(keys)
		test_keys.add_theme_font_size_override("font_size", 11)
		test_keys.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		test_keys.add_theme_constant_override("outline_size", 0)
		test_keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		test_keys.custom_minimum_size.x = ControlsPicture.WIDTH
		box.add_child(test_keys)
		box.move_child(test_keys, picture.get_index() + 1)


func _fill_touch() -> void:
	for row in TOUCH_ROWS:
		if row is String:
			_add_label(row, 16, Color(1.0, 0.86, 0.6), true)
			_add_label("", 16, Color.WHITE)
		else:
			_add_label(row[0], 17, Color(1.0, 0.95, 0.8))
			_add_label(row[1], 17, Color(0.92, 0.94, 0.97))


func _add_label(text: String, size: int, color: Color, top_gap: bool = false) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if top_gap and grid.get_child_count() > 0:
		l.text = "\n" + text # a little air above every section but the first
	grid.add_child(l)


## "W", "Space", "Left mouse", "C / Ctrl"... – the keys of an action in the Input Map.
static func key_text(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	var names: PackedStringArray = PackedStringArray()
	for ev in InputMap.action_get_events(action):
		var n: String = ""
		if ev is InputEventKey:
			var code: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
			n = OS.get_keycode_string(code)
			if n == "Escape":
				n = "Esc"
		elif ev is InputEventMouseButton:
			match ev.button_index:
				MOUSE_BUTTON_LEFT: n = "Left mouse"
				MOUSE_BUTTON_RIGHT: n = "Right mouse"
				MOUSE_BUTTON_MIDDLE: n = "Middle mouse"
				_: n = "Mouse %d" % ev.button_index
		if n != "" and not names.has(n):
			names.append(n)
	return " / ".join(names) if not names.is_empty() else "?"
