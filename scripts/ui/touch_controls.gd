class_name TouchControls
extends CanvasLayer
## MB1: the touch controls of the mobile battle (Player child "Touch", made in code by Player for the
## local player ONLY when `TouchControls.active` – the lab sets it in MB1, the mobile battle in MB2;
## the campaign, the desktop and co-op never create it). Plan: project doc
## `claude/plan-mobile-bunker-battle.md` section 12.
##
## - FIRE (hold; a finger on it also drags the aim), SIGHTS (toggle), RELOAD (a new belt), PAUSE.
## - A finger on any free spot drags the aim (× the sights slow-down, like the mouse).
## - Every finger is claimed by one control until it lifts, so fire + aim work with two fingers.
## - PlayerInput reads fire / sights / reload from here (its touch branch), never from the mouse
##   actions – a tap can't fire the gun, while the menus still get taps (Godot's mouse emulation).
## - Phone held upright: "Turn your phone sideways" over everything, the game paused.
## - MB3: first-time hints (child "Hints") beside the buttons – once per phone, 6 s after the
##   loading screen or until the first tap (`MobileBattle.hints_seen()`).
## - MB2: CROUCH (toggle, left side – duck below the firing hole) and THROW BACK (only while a live
##   grenade lies within reach; sends the same "interact" as F).

## The switch: only the mobile battle (and the lab) turn this on.
static var active: bool = false

const DRAG_RAD_PER_PX: float = 0.0045 ## Radians of look per viewport pixel of finger movement.

var fire_held: bool = false
var sights_on: bool = false
var crouch_on: bool = false
var _reload_requested: bool = false
var _throw_requested: bool = false

var player: Player
var input: PlayerInput
var fire_button: TouchButton
var sights_button: TouchButton
var reload_button: TouchButton
var pause_button: TouchButton
var crouch_button: TouchButton
var throw_button: TouchButton
var turn_phone: Control
var _fingers: Dictionary = {} ## finger index -> "fire" / "sights" / "reload" / "pause" / "look"
var _paused_upright: bool = false
const HINT_TIME: float = 6.0
var hints: Control = null ## MB3: first-time labels (null once gone)
var _hints_left: float = -1.0 ## counts down once the loading screen is gone


func _ready() -> void:
	player = get_parent() as Player
	input = player.get_node("PlayerInput") as PlayerInput
	layer = 15 # over the HUD, under the pause menu (20)
	process_mode = Node.PROCESS_MODE_ALWAYS # the upright check runs while paused too
	var root := Control.new()
	root.name = "Buttons"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	pause_button = _make(root, "PauseButton", "II", 40.0, 24)
	sights_button = _make(root, "SightsButton", "SIGHTS", 58.0, 20)
	fire_button = _make(root, "FireButton", "FIRE", 88.0, 28)
	reload_button = _make(root, "ReloadButton", "BELT", 50.0, 20)
	crouch_button = _make(root, "CrouchButton", "CROUCH", 60.0, 20)
	throw_button = _make(root, "ThrowBackButton", "THROW BACK", 78.0, 20)
	throw_button.visible = false
	turn_phone = _make_turn_phone()
	if MobileBattle.active and not MobileBattle.hints_seen():
		_make_hints()
	_layout()
	get_tree().root.size_changed.connect(_layout)


func _exit_tree() -> void:
	if get_tree().root.size_changed.is_connected(_layout):
		get_tree().root.size_changed.disconnect(_layout)
	if _paused_upright:
		get_tree().paused = false


func _make(parent: Control, node_name: String, text: String, r: float, font_px: int) -> TouchButton:
	var b := TouchButton.new(text, r, font_px)
	b.name = node_name
	parent.add_child(b)
	return b


func _make_turn_phone() -> Control:
	var panel := ColorRect.new()
	panel.name = "TurnPhone"
	panel.color = Color(0.03, 0.04, 0.05, 0.96)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP # nothing underneath while it shows
	var l := Label.new()
	l.text = "Turn your phone sideways"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 64)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(l)
	panel.visible = false
	add_child(panel)
	return panel


## MB3: short labels beside the buttons, the first time on this phone.
func _make_hints() -> void:
	hints = Control.new()
	hints.name = "Hints"
	hints.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Buttons.add_child(hints)
	for pair: Array in [["Aim", "Turn the phone to aim – or drag a finger"], ["Fire", "Hold to fire"],
			["Sights", "Sights on / off"], ["Belt", "New belt"], ["Crouch", "Duck from the shells"]]:
		var l := Label.new()
		l.name = pair[0]
		l.text = pair[1]
		l.add_theme_font_size_override("font_size", 24)
		l.add_theme_color_override("font_color", Color("f1e6c8"))
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 8)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hints.add_child(l)


func _place_hints() -> void:
	if hints == null:
		return
	var view: Vector2 = get_viewport().get_visible_rect().size
	var at := {
		"Aim": Vector2(view.x / 2.0, 150), "Fire": fire_button.centre() + Vector2(-30, 115),
		"Sights": sights_button.centre() + Vector2(-90, -95), "Belt": reload_button.centre() + Vector2(-40, 75),
		"Crouch": crouch_button.centre() + Vector2(40, -95),
	}
	for l: Label in hints.get_children():
		var size: Vector2 = l.get_minimum_size()
		var p: Vector2 = at[l.name] - Vector2(size.x / 2.0, 0.0)
		l.position = p.clamp(Vector2(10, 10), view - size - Vector2(10, 10))


func _hide_hints() -> void:
	if hints:
		hints.queue_free()
		hints = null
		MobileBattle.mark_hints_seen()


## Right thumb: fire in the middle-low right, sights above, belt to its left; pause top left.
## (Kept above the HUD's weapon box in the bottom right corner.)
func _layout() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	pause_button.place(Vector2(64, 64))
	fire_button.place(Vector2(view.x - 160, view.y - 300))
	sights_button.place(Vector2(view.x - 150, view.y - 505))
	reload_button.place(Vector2(view.x - 345, view.y - 255))
	crouch_button.place(Vector2(140, view.y - 300)) # left thumb (above the health bar)
	throw_button.place(Vector2(view.x / 2.0, view.y - 120)) # bottom middle, under the firing hole
	_place_hints()


func _process(_delta: float) -> void:
	var win: Vector2i = get_tree().root.size
	var upright: bool = win.y > win.x
	if OS.has_feature("web"):
		# MB4c (iPhone): ask the browser, not the canvas – the canvas can lag behind (or stay) after a turn.
		upright = GyroInput.read().upright
	if upright != turn_phone.visible:
		turn_phone.visible = upright
		if upright and not get_tree().paused:
			get_tree().paused = true
			_paused_upright = true
		elif not upright and _paused_upright:
			get_tree().paused = false
			_paused_upright = false
		if upright:
			_release_all()
	var can_act: bool = not get_tree().paused and not player.is_dead
	$Buttons.visible = can_act or upright
	throw_button.visible = can_act and _grenade_in_reach()
	if hints:
		if _hints_left < 0.0 and not get_tree().root.has_node("LoadingScreen") and can_act:
			_hints_left = HINT_TIME # the battle is on screen: the hints' time starts now
			_place_hints()
		elif _hints_left > 0.0 and can_act:
			_hints_left -= _delta
			hints.modulate.a = clampf(_hints_left, 0.0, 1.0) # fades in the last second
			if _hints_left <= 0.0:
				_hide_hints()
	crouch_button.pressed = crouch_on
	if not can_act:
		_release_all()


func _input(event: InputEvent) -> void:
	if turn_phone.visible or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_finger_down(t.index, t.position)
		else:
			_finger_up(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		var role: String = _fingers.get(d.index, "")
		if role == "look" or role == "fire":
			var scale: float = DRAG_RAD_PER_PX * input.look_sensitivity_scale
			input.add_look(-d.relative.y * scale, -d.relative.x * scale)


func _finger_down(index: int, at: Vector2) -> void:
	if hints and _hints_left > 0.0:
		_hide_hints() # the first tap in the battle: the player has found the buttons
	if pause_button.hit(at):
		_fingers[index] = "pause"
		pause_button.pressed = true
		var ev := InputEventAction.new()
		ev.action = "pause"
		ev.pressed = true
		Input.parse_input_event(ev) # the pause menu opens as with Esc
	elif throw_button.hit(at):
		_fingers[index] = "throw"
		_throw_requested = true
		throw_button.pressed = true
		crouch_on = false # up from the crouch to grab it
	elif crouch_button.hit(at):
		_fingers[index] = "crouch"
		crouch_on = not crouch_on
		if crouch_on:
			sights_on = false # ducking takes the eye off the sights
			sights_button.pressed = false
	elif fire_button.hit(at):
		_fingers[index] = "fire"
		fire_held = true
		fire_button.pressed = true
	elif sights_button.hit(at):
		_fingers[index] = "sights"
		sights_on = not sights_on
		sights_button.pressed = sights_on
	elif reload_button.hit(at):
		_fingers[index] = "reload"
		_reload_requested = true
		reload_button.pressed = true
	else:
		_fingers[index] = "look"


func _finger_up(index: int) -> void:
	var role: String = _fingers.get(index, "")
	_fingers.erase(index)
	match role:
		"fire":
			fire_held = _fingers.values().has("fire")
			fire_button.pressed = fire_held
		"reload":
			reload_button.pressed = false
		"pause":
			pause_button.pressed = false
		"throw":
			throw_button.pressed = false


func _release_all() -> void:
	_fingers.clear()
	fire_held = false
	fire_button.pressed = false
	reload_button.pressed = false
	pause_button.pressed = false


## True while a live grenade lies within reach of the gunner (host: the GrenadeManager's list; the
## mobile battle is single player, the host).
func _grenade_in_reach() -> bool:
	if not multiplayer.is_server():
		return false
	var manager := get_tree().get_first_node_in_group("grenades") as GrenadeManager
	if manager == null:
		return false
	return manager.find_grabbable(player.grab.grab_points(), player.grab.grab_radius_m) >= 0


## PlayerInput (touch branch): true once per press of THROW BACK.
func consume_throw() -> bool:
	var r: bool = _throw_requested
	_throw_requested = false
	return r


## PlayerInput (touch branch): true once per press of BELT.
func consume_reload() -> bool:
	var r: bool = _reload_requested
	_reload_requested = false
	return r
