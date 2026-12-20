class_name PlayerInput
extends Node
## Collects the keyboard and mouse input of ONE player.
##
## Only the computer that owns this player reads its keyboard/mouse here.
## The values below are copied to the host (and other players) by the
## child MultiplayerSynchronizer "InputSync". The Player node never reads the
## keyboard itself - it only reads these variables. That is what lets remote
## players work later: their input simply arrives over the network.

## MC3 (owner): key 1 = the puukko (loadout slot 2), 2 = the Mosin (slot 0), 3 = the Suomi (slot 1).
const WEAPON_KEYS: Dictionary = {"weapon_1": WeaponController.KNIFE_SLOT, "weapon_2": 0, "weapon_3": 1}


@export var mouse_sensitivity: float = 0.0025 ## Radians per pixel of mouse movement.
@export var max_pitch_degrees: float = 85.0 ## How far you can look up/down.

# --- Synced to the host by InputSync ---
var move_dir: Vector2 = Vector2.ZERO ## x = right, y = back (so forward is -1).
var sprint_held: bool = false
var crouch_held: bool = false
var look_yaw: float = 0.0   ## Left/right turn of the body (radians).
var look_pitch: float = 0.0 ## Up/down tilt of the head (radians).
var aim_held: bool = false  ## Right mouse: aim down the sights.

# --- Only used on this player's own computer (not synced) ---
var fire_held: bool = false ## The weapon decides locally when a shot happens.
var look_sensitivity_scale: float = 1.0 ## Lowered by the weapon while aiming.

# --- One-time requests, only used on the host ---
var _jump_requested: bool = false
var _reload_requested: bool = false
var _switch_requested: int = -1
var _interact_requested: bool = false
var _bandage_requested: bool = false
var _molotov_requested: bool = false
var _throw_requested: bool = false
var _block_fire_until_release: bool = false # the click that grabs the mouse must not shoot
var _was_captured: bool = false


func _ready() -> void:
	# Start facing the same way the player was spawned.
	look_yaw = get_parent().rotation.y
	var mine: bool = is_multiplayer_authority()
	set_process(mine)
	set_process_input(mine)
	if mine:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## UX7: the click / key that started the battle on the loading screen must not shoot. (The game was
## paused there, so _process never saw the mouse being freed and locked again.)
func block_fire_until_release() -> void:
	_block_fire_until_release = true


func _process(_delta: float) -> void:
	if TouchControls.active:
		_touch_process()
		return
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if captured and not _was_captured:
		_block_fire_until_release = true # the click that grabbed the mouse must not shoot
	_was_captured = captured
	if not captured:
		# Mouse released (Esc): stand still instead of running off.
		move_dir = Vector2.ZERO
		sprint_held = false
		fire_held = false
		aim_held = false
		return
	move_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	sprint_held = Input.is_action_pressed("sprint")
	crouch_held = Input.is_action_pressed("crouch")
	aim_held = Input.is_action_pressed("aim")
	if _block_fire_until_release and not Input.is_action_pressed("fire"):
		_block_fire_until_release = false
	fire_held = Input.is_action_pressed("fire") and not _block_fire_until_release
	# One-time actions: ask the host (peer 1). In single player the host is us.
	if Input.is_action_just_pressed("jump"):
		request_jump.rpc_id(1)
	if Input.is_action_just_pressed("reload"):
		request_reload.rpc_id(1)
	for action in WEAPON_KEYS:
		if Input.is_action_just_pressed(action):
			request_switch.rpc_id(1, WEAPON_KEYS[action])
	if Input.is_action_just_pressed("interact"):
		request_interact.rpc_id(1)
	if Input.is_action_just_pressed("bandage"):
		request_bandage.rpc_id(1)
	if Input.is_action_just_pressed("molotov"):
		request_molotov.rpc_id(1)
	if Input.is_action_just_pressed("melee"):
		(get_parent() as Player).melee.press() # MC1: rifle butt (the picture starts here at once)
	# With a Molotov cocktail in the hand, the left mouse button throws it (T2).
	var molotov := get_parent().get_node_or_null("Molotov") as MolotovHandler
	if molotov and molotov.is_selected() and Input.is_action_just_pressed("fire") and not _block_fire_until_release:
		request_throw.rpc_id(1)
	if Input.is_action_just_pressed("debug_god_mode"):
		request_god_mode.rpc_id(1)
	if OS.has_feature("editor"): # tank test keys (T1) – only when started from the Godot editor
		if Input.is_action_just_pressed("debug_spawn_tank"):
			request_debug_tank.rpc_id(1, true)
		if Input.is_action_just_pressed("debug_destroy_tank"):
			request_debug_tank.rpc_id(1, false)


## MB1: the mobile battle – fire / sights / reload come from the on-screen buttons (TouchControls),
## never from the mouse actions (a tap is also a mouse click, and must not fire). No walking on the
## gun; the look comes from TouchControls (finger drag) and GyroInput.
func _touch_process() -> void:
	move_dir = Vector2.ZERO
	sprint_held = false
	crouch_held = false
	var touch := get_parent().get_node_or_null("Touch") as TouchControls
	if touch == null:
		fire_held = false
		aim_held = false
		return
	crouch_held = touch.crouch_on # MB2: ducked on the gun
	aim_held = touch.sights_on
	if _block_fire_until_release and not touch.fire_held:
		_block_fire_until_release = false
	fire_held = touch.fire_held and not _block_fire_until_release
	if touch.consume_reload():
		request_reload.rpc_id(1)
	if touch.consume_throw():
		request_interact.rpc_id(1) # MB2: THROW BACK = F


## Mouse look uses _input (not _unhandled_input): while the mouse is captured, no on-screen
## element (crosshair, HUD) may "catch" the movement before it reaches us.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sens: float = mouse_sensitivity * look_sensitivity_scale * Settings.mouse_sensitivity
		var me := get_parent() as Player
		if me.is_bayoneted or (me.bayonet_death and me.bayonet_death.is_active()):
			sens = 0.0 # MC4: the death scene has the camera – no mouse look
		add_look(-motion.screen_relative.y * sens, -motion.screen_relative.x * sens)


## One-time actions are sent as RPCs ("remote procedure calls") instead of synced variables,
## so a quick key tap can never be missed. "authority" = only this player's owner may call it.
@rpc("authority", "call_local", "reliable")
func request_jump() -> void:
	_jump_requested = true


## The host sets our view direction (after a respawn). Only the host (peer 1) may call this.
@rpc("any_peer", "call_local", "reliable")
func set_look(yaw: float, pitch: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	look_yaw = yaw
	look_pitch = pitch


## Turns the view. Used by the mouse and by weapon recoil.
## On a mounted gun the view can only turn as far as the gun can.
func add_look(pitch_delta: float, yaw_delta: float) -> void:
	var limit: float = deg_to_rad(max_pitch_degrees)
	look_pitch = clampf(look_pitch + pitch_delta, -limit, limit)
	look_yaw += yaw_delta
	var gun: MountedGun = (get_parent() as Player).get_mounted_gun()
	if gun:
		var clamped: Vector2 = gun.clamp_look(look_yaw, look_pitch)
		look_yaw = clamped.x
		look_pitch = clamped.y


## F: use / leave a mounted gun (the host decides).
@rpc("authority", "call_local", "reliable")
func request_interact() -> void:
	_interact_requested = true


## B: put on a bandage (the host decides).
@rpc("authority", "call_local", "reliable")
func request_bandage() -> void:
	_bandage_requested = true


@rpc("authority", "call_local", "reliable")
func request_reload() -> void:
	_reload_requested = true


@rpc("authority", "call_local", "reliable")
func request_switch(slot: int) -> void:
	_switch_requested = slot


## Debug: toggle god mode (no damage). Runs on the host, which owns the player's health.
@rpc("authority", "call_local", "reliable")
func request_god_mode() -> void:
	var player := get_parent() as Player
	player.god_mode = not player.god_mode


## Debug (T1, editor only): F9 brings a tank (`spawn` true), F10 knocks out the nearest one.
@rpc("authority", "call_local", "reliable")
func request_debug_tank(spawn: bool) -> void:
	var spawner := get_tree().get_first_node_in_group("tank_spawner") as TankSpawner
	if spawner == null:
		return
	if spawn:
		spawner.spawn_tank()
	else:
		spawner.destroy_nearest((get_parent() as Node3D).global_position)


## Called by the WeaponController on the host: returns true once per reload request.
func consume_reload() -> bool:
	var requested: bool = _reload_requested
	_reload_requested = false
	return requested


## Called by the WeaponController on the host: returns the requested slot once, or -1.
func consume_switch() -> int:
	var slot: int = _switch_requested
	_switch_requested = -1
	return slot


## Called by the Player on the host: returns true once per interact request (F).
func consume_interact() -> bool:
	var requested: bool = _interact_requested
	_interact_requested = false
	return requested


## Called by the Player on the host: returns true once per bandage request (B).
## T2: G = take a Molotov cocktail in the hand.
@rpc("authority", "call_local", "reliable")
func request_molotov() -> void:
	_molotov_requested = true


## T2: left mouse with a bottle in the hand = throw it.
@rpc("authority", "call_local", "reliable")
func request_throw() -> void:
	_throw_requested = true


## Called by the MolotovHandler on the host: true once per G press.
func consume_molotov() -> bool:
	var requested: bool = _molotov_requested
	_molotov_requested = false
	return requested


## Called by the MolotovHandler on the host: true once per throw click.
func consume_throw() -> bool:
	var requested: bool = _throw_requested
	_throw_requested = false
	return requested


func consume_bandage() -> bool:
	var requested: bool = _bandage_requested
	_bandage_requested = false
	return requested


## Called by the Player on the host: returns true once per jump request.
func consume_jump() -> bool:
	var requested: bool = _jump_requested
	_jump_requested = false
	return requested
