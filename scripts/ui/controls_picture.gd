class_name ControlsPicture
extends VBoxContainer
## UX9 (owner-approved mockup, 25 Dec 2026): a drawn keyboard and mouse that show what every key
## does. Used in two places: over the loading screen of a new campaign (LoadingScreen) and in the
## Controls panel of the main menu and the pause menu (ControlsPanel). Computers only – a phone
## gets the list of touch controls instead.
##
## It is made of ordinary boxes and texts in code (no image file), so it stays sharp at any size.
## Which key does what is read from the Input Map (Project Settings → Input Map): if an action
## moves to another key of the picture, the picture follows by itself.

const CREAM := Color("e8dcc0")
const CREAM_EDGE := Color("b3a684")
const INK := Color("16130f")
const INK_SOFT := Color("3d362c")
const GOLD := Color("e6c27a")

const UNIT: float = 62.0 ## One key and the gap after it.
const GAP: int = 6
const KEY_HEIGHT: float = 54.0
const LONG_TEXT_FROM: float = 80.0 ## Keys at least this wide get the longer text.
const WIDTH: float = 585.0 ## The whole picture.

## action -> [text on a normal key, text on a wide key].
const ACTIONS: Dictionary = {
	"move_forward": ["Forward", "Forward"],
	"move_left": ["Left", "Left"],
	"move_back": ["Back", "Back"],
	"move_right": ["Right", "Right"],
	"jump": ["Jump", "Jump, climb out of the trench"],
	"sprint": ["Sprint", "Sprint (hold)"],
	"crouch": ["Crouch", "Crouch (hold)"],
	"fire": ["Fire", "Fire"],
	"aim": ["Aim", "Aim"],
	"reload": ["Reload", "Reload"],
	"melee": ["Melee", "Melee"],
	"weapon_1": ["Knife", "Puukko knife"],
	"weapon_2": ["Rifle", "Mosin-Nagant rifle"],
	"weapon_3": ["Suomi-kp", "Suomi-kp"], # owner's name for it
	"molotov": ["Molotov", "Molotov"],
	"interact": ["Use", "Use"],
	"bandage": ["Bandage", "Bandage"],
	"pause": ["Pause", "Pause"],
}

## The keys that are drawn, row by row: [key, width in units]. Esc has a row of its own.
const KEY_ROWS: Array = [
	[[KEY_QUOTELEFT, 1.0], [KEY_1, 1.0], [KEY_2, 1.0], [KEY_3, 1.0], [KEY_4, 1.0], [KEY_5, 1.0], [KEY_6, 1.0]],
	[[KEY_TAB, 1.5], [KEY_Q, 1.0], [KEY_W, 1.0], [KEY_E, 1.0], [KEY_R, 1.0], [KEY_T, 1.0]],
	[[KEY_CAPSLOCK, 1.75], [KEY_A, 1.0], [KEY_S, 1.0], [KEY_D, 1.0], [KEY_F, 1.0], [KEY_G, 1.0]],
	[[KEY_SHIFT, 2.25], [KEY_Z, 1.0], [KEY_X, 1.0], [KEY_C, 1.0], [KEY_V, 1.0], [KEY_B, 1.0]],
	[[KEY_CTRL, 1.5], [KEY_META, 1.25], [KEY_ALT, 1.25], [KEY_SPACE, 3.25]],
]

var shown: Dictionary = {} ## action -> how many keys / buttons of the picture show it (for the test).
var _key_action: Dictionary = {} ## key code -> action
var _button_action: Dictionary = {} ## mouse button -> action


func _init() -> void:
	name = "ControlsPicture"
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 14)


func _ready() -> void:
	_read_input_map()
	var top := HBoxContainer.new()
	top.name = "Top"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	top.add_child(_keyboard())
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(space)
	top.add_child(_mouse())
	add_child(_notes())


func _read_input_map() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			continue
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				_key_action[ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode] = action
			elif ev is InputEventMouseButton:
				_button_action[ev.button_index] = action


# ---------------------------------------------------------------- keyboard
func _keyboard() -> VBoxContainer:
	var box := _column("Keyboard", GAP)
	# Esc: a lower key with its text beside it.
	var esc_row := _row()
	var esc_action: String = _key_action.get(KEY_ESCAPE, "")
	esc_row.add_child(_key(KEY_ESCAPE, UNIT - GAP, 40.0, false))
	if esc_action != "":
		var l := _text(ACTIONS[esc_action][0], 13, Color(1, 1, 1, 0.85))
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		esc_row.add_child(l)
	box.add_child(esc_row)
	for keys: Array in KEY_ROWS:
		var row := _row()
		for k: Array in keys:
			row.add_child(_key(k[0], roundf(UNIT * float(k[1])) - GAP, KEY_HEIGHT, true))
		box.add_child(row)
	return box


## One key: cream with its letter and what it does, or only an outline when the game doesn't use it.
func _key(code: Key, width: float, height: float, with_text: bool) -> Panel:
	var action: String = _key_action.get(code, "")
	var used: bool = action != ""
	var p := Panel.new()
	p.custom_minimum_size = Vector2(width, height)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(5)
	if used:
		style.bg_color = CREAM
		style.border_color = CREAM_EDGE
		style.border_width_bottom = 3
	else:
		style.bg_color = Color(CREAM, 0.05)
		style.border_color = Color(CREAM, 0.24)
		style.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", style)
	if not used:
		return p
	_count(action)
	var lines := _column("Lines", -3)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_bottom = -3.0 # above the key's darker edge
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(lines)
	var cap: String = "Esc" if code == KEY_ESCAPE else OS.get_keycode_string(code)
	lines.add_child(_centred(_text(cap, 16 if with_text else 14, INK)))
	if with_text:
		lines.add_child(_centred(_text(ACTIONS[action][1 if width >= LONG_TEXT_FROM else 0], 11, INK_SOFT)))
	return p


# ---------------------------------------------------------------- mouse
func _mouse() -> VBoxContainer:
	var box := _column("Mouse", 8)
	box.custom_minimum_size.x = 126
	box.size_flags_vertical = Control.SIZE_SHRINK_END
	var labels := _row()
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.add_theme_constant_override("separation", 22)
	labels.add_child(_mouse_label(MOUSE_BUTTON_LEFT, "left", Color.WHITE))
	labels.add_child(_mouse_label(MOUSE_BUTTON_RIGHT, "right, hold", Color.WHITE))
	box.add_child(labels)
	# The mouse itself: two buttons, the wheel and the body, all rounded boxes.
	var body := Control.new()
	body.name = "Body"
	body.custom_minimum_size = Vector2(100, 160)
	body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_rounded(Rect2(4, 3, 44, 65), CREAM, [44, 0, 0, 0]))
	body.add_child(_rounded(Rect2(52, 3, 44, 65), CREAM, [0, 44, 0, 0]))
	var shell := _rounded(Rect2(4, 73, 92, 84), Color(CREAM, 0.06), [0, 0, 44, 44])
	var line := shell.get_theme_stylebox("panel") as StyleBoxFlat
	line.border_color = Color(CREAM, 0.4)
	line.set_border_width_all(1)
	body.add_child(shell)
	body.add_child(_rounded(Rect2(40, 20, 20, 36), Color("0b0d10"), [10, 10, 10, 10]))
	body.add_child(_rounded(Rect2(44, 24, 12, 28), GOLD, [6, 6, 6, 6]))
	box.add_child(body)
	box.add_child(_mouse_label(MOUSE_BUTTON_MIDDLE, "press the wheel", GOLD))
	return box


func _mouse_label(button: MouseButton, how: String, color: Color) -> VBoxContainer:
	var v := _column("Label%d" % button, -3)
	var action: String = _button_action.get(button, "")
	if action != "":
		_count(action)
		v.add_child(_centred(_text(ACTIONS[action][0], 14, color)))
		v.add_child(_centred(_text(how, 11, Color(1, 1, 1, 0.75))))
	return v


func _rounded(r: Rect2, color: Color, corners: Array) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.corner_radius_top_left = corners[0]
	s.corner_radius_top_right = corners[1]
	s.corner_radius_bottom_right = corners[2]
	s.corner_radius_bottom_left = corners[3]
	s.corner_detail = 12
	p.add_theme_stylebox_override("panel", s)
	return p


# ---------------------------------------------------------------- the lines under the picture
func _notes() -> VBoxContainer:
	var box := _column("Notes", 3)
	var rule := ColorRect.new()
	rule.color = Color(CREAM, 0.25)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size.y = 5
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	for note: Array in [
		["interact", "Pick up ammo and bottles, use the Maxim, throw a live grenade back"],
		["molotov", "Take a Molotov: hold right mouse to light it, left mouse to throw"],
	]:
		var row := _row()
		row.add_theme_constant_override("separation", 10)
		var k := _text(ControlsPanel.key_text(note[0]), 14, GOLD)
		k.custom_minimum_size.x = 14
		row.add_child(k)
		row.add_child(_text(note[1], 13, Color(1, 1, 1, 0.9)))
		box.add_child(row)
	return box


# ---------------------------------------------------------------- small helpers
func _count(action: String) -> void:
	shown[action] = int(shown.get(action, 0)) + 1


func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", GAP)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _column(n: String, separation: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = n
	v.add_theme_constant_override("separation", separation)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _text(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _centred(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
