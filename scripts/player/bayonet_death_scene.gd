class_name BayonetDeathScene
extends Node
## MC4: the dramatic bayonet death (owner's idea; plan: project doc `claude/plan-bayonet-death.md`).
##
## When a Soviet bayonet goes in (`Player.is_bayoneted`), the game takes the camera for 5 s:
##   0.0–0.3 s  the jolt – the view snaps down to the rifle in your belly
##   0.3–1.5 s  both mittens come up and grip the barrel; the heartbeat starts
##   1.5–3.2 s  the eyes climb up the rifle to his face; breath steam; it all darkens, the battle fades
##   3.2 s      he jerks the bayonet out (the host's Soviet goes to RECOVER at `PULL_OUT_AT`); his grunt
##   3.2–4.2 s  you sink to your knees, the view sways
##   4.2–5.0 s  you fall sideways onto the trench floor; black; silence – then the normal respawn.
## No escape (killing him changes nothing), no mouse look, no skipping (owner).
##
## Runs on EVERY computer from the moment `is_bayoneted` turns true (nothing new is sent):
## - the player's own computer: the camera (head turn / pitch / roll / eye height), the hand grips
##   (FirstPersonArms through WeaponController.get_hand_grips), the darkness (HUD), the sounds;
## - the others: `stage_time()` for PlayerBody (hands on the rifle → knees → the death fall).
## Made in code by the Player (child "BayonetDeath").

const JOLT_END: float = 0.3
const HANDS_UP: float = 1.5
const LOOK_UP_START: float = 1.5
const PULL_OUT_AT: float = 3.2 ## The Soviet jerks the bayonet out (Enemy uses it too).
const KNEES_END: float = 4.2
const LENGTH: float = 5.0 ## Owner: 5 s. Player.bayonet_death_time is the same.
const KNEEL_EYE: float = 0.9 ## Eye height on his knees...
const LYING_EYE: float = 0.25 ## ...and lying on the trench floor.
const FALL_ROLL: float = 1.25 ## How far the view tips over when he falls (radians).
## The bus volumes while the battle fades (dB added at the end; the heartbeat plays on Master).
const FADE_BUSES: PackedStringArray = ["SFX", "Ambience"]
const FADE_DB: float = -24.0
const HEARTBEAT_SOUND: String = "res://assets/audio/recorded/bayonet_heartbeat.ogg" ## Owner's recording later.
const GRUNT_SOUND: String = "res://assets/audio/recorded/bayonet_grunt.ogg" ## Owner's recording later.

var player: Player
var soviet: Enemy = null ## The Soviet holding the bayonet (found when it starts; may die).
var t: float = -1.0 ## Seconds since the bayonet went in (-1 = no scene).
var _was_bayoneted: bool = false
var _start_grips: Array[Transform3D] = [] # the hands on the gun when it began (world)
var _look: Vector3 = Vector3.ZERO # (pitch, yaw offset, roll) of the head now
var _look_start: Vector3 = Vector3.ZERO
var _eye_start: float = 1.6
var _bus_db: Dictionary = {} # bus name -> volume before the scene
var _sounds: Array[AudioStreamPlayer] = []
var _grunted: bool = false
var _puff_next: float = 0.0


func _ready() -> void:
	player = get_parent() as Player


## True from the moment the bayonet goes in until the respawn.
func is_active() -> bool:
	return t >= 0.0


## Seconds into the scene (-1 = none) – PlayerBody reads it on every computer.
func stage_time() -> float:
	return t


## True while this computer's camera belongs to the scene (the player's own computer).
func drives_camera() -> bool:
	return is_active() and player.is_local_player()


func _process(delta: float) -> void:
	if player.is_bayoneted and not _was_bayoneted:
		_begin()
	_was_bayoneted = player.is_bayoneted
	if not is_active():
		return
	if not player.is_bayoneted and not player.is_dead:
		_end() # respawned (or god mode switched on meanwhile)
		return
	t += delta
	if player.is_local_player():
		_drive_camera(delta)
		_drive_sound()
		_breath(delta)


func _begin() -> void:
	t = 0.0
	_grunted = false
	_puff_next = 0.6
	soviet = _find_soviet()
	_look_start = Vector3(player.head.rotation.x, player.head.rotation.y, player.head.rotation.z)
	_look = _look_start
	_eye_start = player.head.position.y
	_start_grips = player.weapons.get_view_grips()
	if player.is_local_player():
		player.add_shake(0.7) # the jolt
		_bus_db.clear()
		for bus in FADE_BUSES:
			var i: int = AudioServer.get_bus_index(bus)
			if i >= 0:
				_bus_db[bus] = AudioServer.get_bus_volume_db(i)
		_play_once(HEARTBEAT_SOUND)


func _end() -> void:
	t = -1.0
	soviet = null
	if player.is_local_player():
		player.head.rotation = Vector3(player.input.look_pitch, 0.0, 0.0)
		for bus in _bus_db:
			var i: int = AudioServer.get_bus_index(bus)
			if i >= 0:
				AudioServer.set_bus_volume_db(i, _bus_db[bus])
		_bus_db.clear()
		for s in _sounds:
			if is_instance_valid(s):
				s.queue_free()
		_sounds.clear()


## The Soviet with the bayonet in him: on the host the one who did it; elsewhere the nearest one
## holding a bayonet in (PIN), else the nearest within 3 m.
func _find_soviet() -> Enemy:
	if player.bayoneted_by and is_instance_valid(player.bayoneted_by):
		return player.bayoneted_by
	var best: Enemy = null
	var best_d: float = 3.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e.state == Enemy.State.DEAD:
			continue
		var d: float = e.global_position.distance_to(player.global_position)
		if e.bayonet_phase == Enemy.BayonetPhase.PIN:
			d -= 2.0 # (the one actually holding it wins)
		if d < best_d:
			best_d = d
			best = e
	return best


func _soviet_ok() -> bool:
	return soviet != null and is_instance_valid(soviet) and soviet.state != Enemy.State.DEAD \
			and soviet.visual != null and soviet.visual.muzzle != null


## World points: where the rifle meets the belly, and the Soviet's face.
func _belly_point() -> Vector3:
	var to: Vector3 = (soviet.global_position - player.global_position) if _soviet_ok() else -player.global_basis.z
	to.y = 0.0
	return player.global_position + Vector3.UP * 0.85 + to.normalized() * 0.65 # (not straight down: the rifle comes in)


func _face_point() -> Vector3:
	if _soviet_ok():
		return soviet.global_position + Vector3.UP * 1.42
	return _belly_point() + Vector3.UP * 0.6


## The head's (pitch, yaw offset from the body, roll) that looks at a world point from the eyes.
func _look_at(point: Vector3) -> Vector3:
	var eye: Vector3 = player.head.global_position
	var local: Vector3 = player.global_basis.inverse() * (point - eye) # in the body's turn
	var yaw: float = atan2(-local.x, -local.z)
	var pitch: float = atan2(local.y, Vector2(local.x, local.z).length())
	return Vector3(pitch, yaw, 0.0)


func _drive_camera(delta: float) -> void:
	var down: Vector3 = _look_at(_belly_point())
	var face: Vector3 = _look_at(_face_point())
	var target: Vector3
	var eye: float = _eye_start
	if t < JOLT_END:
		target = _look_start.lerp(down, _ease_out(t / JOLT_END))
	elif t < LOOK_UP_START:
		target = down
	elif t < PULL_OUT_AT:
		target = down.lerp(face, smoothstep(LOOK_UP_START, PULL_OUT_AT - 0.2, t))
	elif t < KNEES_END:
		var k: float = smoothstep(PULL_OUT_AT, KNEES_END, t)
		eye = lerpf(_eye_start, KNEEL_EYE, k)
		target = face.lerp(face + Vector3(-0.35, 0.0, 0.0), k) # the eyes drop as he sinks
		target.z = sin(t * 5.0) * 0.06 * k # sway
	else:
		var f: float = _ease_in(clampf((t - KNEES_END) / (LENGTH - KNEES_END), 0.0, 1.0))
		eye = lerpf(KNEEL_EYE, LYING_EYE, f)
		target = face + Vector3(-0.35, 0.0, 0.0)
		target = target.lerp(Vector3(-0.1, target.y + 0.3, FALL_ROLL), f)
	# Before the pull-out the eye height sags a little (MC2's sag, gentler).
	if t < PULL_OUT_AT:
		eye = _eye_start - 0.15 * smoothstep(0.0, PULL_OUT_AT, t)
	_look = target if t < JOLT_END else _look.lerp(target, clampf(delta * 6.0, 0.0, 1.0))
	player.head.rotation = _look
	player.head.position.y = eye


func _drive_sound() -> void:
	var fade: float = smoothstep(LOOK_UP_START, LENGTH, t)
	for bus in _bus_db:
		var i: int = AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, _bus_db[bus] + FADE_DB * fade)
	if t >= PULL_OUT_AT and not _grunted:
		_grunted = true
		_play_once(GRUNT_SOUND)


## Breath steam from both mouths now and then (cold air), until he pulls the bayonet out.
func _breath(_delta: float) -> void:
	if t < _puff_next or t > PULL_OUT_AT:
		return
	_puff_next = t + 1.1
	var fx := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	if fx == null or not fx.has_method("spawn_breath"):
		return
	var mine: Vector3 = player.head.global_position + (-player.head.global_basis.z) * 0.25 + Vector3.DOWN * 0.08
	fx.spawn_breath(mine, -player.head.global_basis.z)
	if _soviet_ok():
		var his: Vector3 = soviet.global_position + Vector3.UP * 1.38 + (-soviet.global_basis.z) * 0.18
		fx.spawn_breath(his, -soviet.global_basis.z)


## How dark the picture is (0 … 1): drains into black by the end (owner).
func darkness() -> float:
	if not is_active():
		return 0.0
	if t < LOOK_UP_START:
		return 0.3 * t / LOOK_UP_START
	if t < PULL_OUT_AT:
		return lerpf(0.3, 0.65, (t - LOOK_UP_START) / (PULL_OUT_AT - LOOK_UP_START))
	return lerpf(0.65, 1.0, clampf((t - PULL_OUT_AT) / (LENGTH - PULL_OUT_AT), 0.0, 1.0))


## The first-person hands: on the gun at first, up onto the Soviet's barrel (0.3–1.0 s), down to
## the wound when he pulls the bayonet out (or dies). [right, left] world transforms, [] = hidden.
func get_hand_grips() -> Array[Transform3D]:
	if t < 0.0 or t >= PULL_OUT_AT + 0.35:
		return [] # (after the pull-out the hands drop out of view)
	var target: Array[Transform3D] = _rifle_grips() if (t < PULL_OUT_AT and _soviet_ok()) else _wound_grips()
	if _start_grips.size() < 2 or t >= 1.0:
		var k_down: float = smoothstep(PULL_OUT_AT, PULL_OUT_AT + 0.4, t)
		if k_down > 0.0 and k_down < 1.0 and _soviet_ok():
			var a := _rifle_grips()
			return [a[0].interpolate_with(target[0], k_down), a[1].interpolate_with(target[1], k_down)]
		return target
	var k: float = smoothstep(JOLT_END, 1.0, t)
	return [_start_grips[0].interpolate_with(target[0], k), _start_grips[1].interpolate_with(target[1], k)]


## Both mittens round the barrel just behind the muzzle (palms down over it, fingers wrapping).
func _rifle_grips() -> Array[Transform3D]:
	var m: Transform3D = soviet.visual.muzzle.global_transform
	var along: Vector3 = (m.basis * Vector3.FORWARD).normalized() # towards the player (barrel's -z)
	var side: Vector3 = along.cross(Vector3.UP).normalized() # to the player's left, roughly
	if side.dot(-player.global_basis.x) < 0.0:
		side = -side
	var right_at: Vector3 = m * Vector3(0, 0.0, -0.08)
	var left_at: Vector3 = m * Vector3(0, 0.0, 0.14)
	return [_grip(right_at + Vector3.UP * 0.03, Vector3.DOWN, side - Vector3.UP * 0.6, true),
			_grip(left_at + Vector3.UP * 0.03, Vector3.DOWN, -side - Vector3.UP * 0.6, false)]


## Hands pressed to the wound, low in front of him (mostly out of view).
func _wound_grips() -> Array[Transform3D]:
	var fwd: Vector3 = -player.global_basis.z
	var right: Vector3 = player.global_basis.x
	var base: Vector3 = player.global_position + Vector3.UP * 0.9 + fwd * 0.22
	return [_grip(base + right * 0.08, -fwd, -right + Vector3.DOWN * 0.3, true),
			_grip(base - right * 0.08, -fwd, right + Vector3.DOWN * 0.3, false)]


## A grip marker (FirstPersonArms' convention): fingers along -Y, the palm along -X (right hand)
## or +X (left hand), thumb side -Z.
static func _grip(at: Vector3, palm: Vector3, fingers: Vector3, right: bool) -> Transform3D:
	var x: Vector3 = -palm.normalized() if right else palm.normalized()
	var y: Vector3 = -fingers.normalized()
	y = (y - x * x.dot(y)).normalized()
	var z: Vector3 = x.cross(y)
	return Transform3D(Basis(x, y, z), at)


func _play_once(path: String) -> void:
	if not ResourceLoader.exists(path):
		return # (the owner's recording isn't there yet: silent)
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.bus = &"Master" # (not faded with the battle)
	add_child(p)
	p.play()
	_sounds.append(p)


static func _ease_out(x: float) -> float:
	return 1.0 - (1.0 - x) * (1.0 - x)


static func _ease_in(x: float) -> float:
	return x * x
