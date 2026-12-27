class_name SecondTurret
extends Node3D
## T8: the SMK's small front turret (a 45 mm gun and a DT machine gun). A child of the tank that works beside the main
## turret: it looks for its own target, cranks round by itself and fires its own weapons.
##
## The tank (`tank.gd`) still decides everything else: where it drives, when it is blinded, burning or a wreck. Bullets
## and bursts go through the tank's own functions, so they hurt exactly like a T-26's.
## Like the tank: all thinking and shooting happens on the host; the other computers only get the two angles
## (StateSync of the tank) and the effects (RPCs).
##
## It can't turn right round: the high main turret stands behind it.

@export_group("Turret")
@export var turn_limit_deg: float = 100.0 ## Turns at most this far to either side of straight ahead.
@export var idle_deg: float = 5.0 ## deg/s with nobody in sight (searching)...
@export var track_deg: float = 10.0 ## ...and after a target. Lighter than the main turret, so quicker.
@export var ramp_time: float = 1.0 ## Seconds from standing to full speed (hand-cranked).
@export var react_min: float = 0.5 ## A new target: the gunner needs this long before he starts to turn.
@export var react_max: float = 1.0
@export var sweep_angle_deg: float = 60.0
@export var gun_speed_deg: float = 14.0
@export var gun_min_deg: float = -16.0 ## Just clears the tank's own front deck.
@export var gun_max_deg: float = 20.0
@export var spot_time: float = 1.5 ## Seconds in sight before he notices you (crouching: twice as long).

@export_group("45 mm gun")
@export var gun_reload_min: float = 9.0 ## It only fires while the tank stands still.
@export var gun_reload_max: float = 14.0
@export var gun_aim_time: float = 1.2
@export var gun_aim_tolerance_deg: float = 1.5
@export var gun_spread_deg: float = 0.5
@export var shell_kill_radius_m: float = 1.5 ## (as the T-26)
@export var shell_harm_radius_m: float = 6.0
@export var shell_burst_strength: float = 0.25

@export_group("DT machine gun")
@export var dt_burst_min: int = 4
@export var dt_burst_max: int = 9
@export var dt_pause_min: float = 1.0 ## A little longer than the T-26's: there are two of them on this tank.
@export var dt_pause_max: float = 2.2

# --- Synced from the host by the tank's StateSync ---
var turret_yaw: float = 0.0 ## Radians from the hull's straight ahead, left = positive.
var gun_pitch: float = 0.0 ## Radians, up = positive.

var shells_fired: int = 0 ## Tests.
var dt_rounds_fired: int = 0

# --- Host-only memory ---
var _target: Player = null
var _target_visible: bool = false
var _aim_at: Vector3
var _last_seen: float = -100.0
var _spot: Dictionary = {} # Player -> 0..1
var _clock: float = 0.0
var _sense_timer: float = 0.12 # (not in the same frame as the main turret's)
var _vel: float = 0.0
var _hold_until: float = 0.0
var _aim_steady: float = 0.0
var _next_shell: float = 0.0
var _burst_left: int = 0
var _next_round: float = 0.0
var _next_burst: float = 0.0
var _ammo: int = 63
var _reload_until: float = 0.0
var _sweep_phase: float = 1.5
var _rng := RandomNumberGenerator.new()

# --- Picture and sound (every computer) ---
var _turret_mesh: Node3D
var _gun_mesh: Node3D
var _turret_offset: Transform3D
var _gun_offset: Transform3D
var _shown_yaw: float = 0.0
var _shown_pitch: float = 0.0
var _gear: AudioStreamPlayer3D
var _heard_yaw: float = 0.0
var _heard_rate: float = 0.0
var _last_smoke: float = 0.0

@onready var tank: Tank = get_parent()
@onready var gun_pivot: Node3D = $GunPivot
@onready var muzzle: Marker3D = $GunPivot/Muzzle
@onready var dt_muzzle: Marker3D = $GunPivot/DtMuzzle
@onready var eye: Marker3D = $Eye
@onready var gun_sound: AudioStreamPlayer3D = $GunPivot/GunSound
@onready var dt_sound: AudioStreamPlayer3D = $GunPivot/DtSound


func _ready() -> void:
	_rng.randomize()
	var model := tank.get_node("Model")
	_turret_mesh = model.find_child("turret2", true, false) as Node3D
	_gun_mesh = model.find_child("gun2", true, false) as Node3D
	if _turret_mesh and _gun_mesh:
		_turret_offset = global_transform.affine_inverse() * _turret_mesh.global_transform
		_gun_offset = gun_pivot.global_transform.affine_inverse() * _gun_mesh.global_transform
		_turret_mesh.top_level = true
		_gun_mesh.top_level = true
	else:
		push_warning("SecondTurret: turret2 / gun2 missing from the model")
	var gun: AudioStream = RecordedSounds.pick("tank_gun")
	gun_sound.stream = gun if gun else load(Tank.SOUNDS_DIR + "gun_bang.ogg")
	var dt: AudioStream = RecordedSounds.pick("tank_dt")
	dt_sound.stream = dt if dt else load(Tank.SOUNDS_DIR + "dt_shot.ogg")
	_gear = AudioStreamPlayer3D.new()
	_gear.name = "Gear"
	_gear.bus = &"SFX"
	_gear.unit_size = 10.0
	_gear.attenuation_filter_cutoff_hz = 3500.0
	var recorded: AudioStream = RecordedSounds.pick("tank_turret")
	_gear.stream = recorded if recorded else load(Tank.SOUNDS_DIR + "turret_gear.ogg")
	if _gear.stream is AudioStreamOggVorbis:
		(_gear.stream as AudioStreamOggVorbis).loop = true
	add_child(_gear)
	_shown_yaw = turret_yaw
	_shown_pitch = gun_pitch
	_heard_yaw = turret_yaw
	_show_angles()


func _physics_process(delta: float) -> void:
	# (The tank's own physics is off when the battle is over: then this turret stops too.)
	if not multiplayer.is_server() or tank.is_knocked_out() or not tank.is_physics_processing():
		return
	_clock += delta
	_sense_timer -= delta
	if _sense_timer <= 0.0:
		_sense_timer = 0.25
		if not tank.is_in_forest():
			_look_for_target(0.25)
	_aim(delta)
	_fire_dt()
	if _clock >= _next_shell and _gun_ready():
		_fire_gun()


func _process(delta: float) -> void:
	if multiplayer.is_server():
		_shown_yaw = turret_yaw
		_shown_pitch = gun_pitch
	else: # NET3: glides after the synced angles, like the main turret
		var k: float = 1.0 - exp(-delta * tank.turret_smoothing)
		_shown_yaw = lerpf(_shown_yaw, turret_yaw, k)
		_shown_pitch = lerpf(_shown_pitch, gun_pitch, k)
	_show_angles()
	_update_sound(delta)


func _show_angles() -> void:
	rotation.y = _shown_yaw
	gun_pivot.rotation.x = _shown_pitch
	if _turret_mesh and _gun_mesh:
		_turret_mesh.global_transform = global_transform * _turret_offset
		_gun_mesh.global_transform = gun_pivot.global_transform * _gun_offset


func _update_sound(delta: float) -> void:
	if tank.is_knocked_out() or delta <= 0.0:
		_gear.stop()
		return
	var rate: float = minf(rad_to_deg(absf(turret_yaw - _heard_yaw)) / delta, 30.0)
	_heard_yaw = turret_yaw
	_heard_rate = lerpf(_heard_rate, rate, 1.0 - exp(-delta * 6.0))
	if _heard_rate > 0.6:
		if not _gear.playing:
			_gear.play(randf() * 4.0)
		var t: float = clampf(_heard_rate / track_deg, 0.0, 1.0)
		_gear.volume_db = lerpf(-24.0, -11.0, t)
		_gear.pitch_scale = lerpf(0.95, 1.3, t) # a smaller, lighter turret
	elif _heard_rate < 0.3:
		_gear.stop()


# ------------------------------------------------------------------ looking (host)
## Like the main turret's crew, but only for players in front of the tank, where this turret can turn. With
## several players in sight it rather takes one the main turret is not shooting at.
func _look_for_target(dt: float) -> void:
	var best: Player = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p == null:
			continue
		if p.is_dead or not _in_arc(p.global_position) or not _can_see(p):
			_spot[p] = maxf(float(_spot.get(p, 0.0)) - dt * 0.5, 0.0)
			continue
		var t: float = spot_time * (tank.crouch_spot_multiplier if p.is_crouching else 1.0)
		if tank.state == Tank.State.SUPPRESS or tank.state == Tank.State.AT_TRENCH:
			t *= 0.5
		_spot[p] = minf(float(_spot.get(p, 0.0)) + dt / t, 1.0)
		if _spot[p] < 1.0:
			continue
		var d: float = eye.global_position.distance_to(p.head.global_position)
		if p == _target:
			d *= 0.7
		if p == tank._target:
			d *= 1.6
		if d < best_dist:
			best = p
			best_dist = d
	if best:
		if best != _target:
			_hold_until = _clock + _rng.randf_range(react_min, react_max)
		_target = best
		_target_visible = true
		_last_seen = _clock
		var chest: Vector3 = tank._chest_of(best)
		_aim_at = chest if tank._clear_line(eye.global_position, chest) else best.head.global_position
	else:
		_target_visible = false
		if _target and (_clock - _last_seen > tank.forget_time or not is_instance_valid(_target) or _target.is_dead):
			_target = null


func _in_arc(at: Vector3) -> bool:
	return rad_to_deg(absf(_yaw_to(at))) <= turn_limit_deg


## The way to a point, as this turret's angle (0 = the hull's straight ahead, left = positive).
func _yaw_to(at: Vector3) -> float:
	var local: Vector3 = tank.global_transform.affine_inverse() * at - position
	return atan2(-local.x, -local.z)


func _can_see(p: Player) -> bool:
	var from: Vector3 = eye.global_position
	if from.distance_to(p.head.global_position) > minf(tank.vision_range_m, Enemy.visibility_limit): # (weather: B3)
		return false
	return tank._clear_line(from, p.head.global_position) or tank._clear_line(from, tank._chest_of(p))


# ------------------------------------------------------------------ aiming (host)
func _aim(delta: float) -> void:
	var limit: float = deg_to_rad(turn_limit_deg)
	var want_yaw: float = 0.0
	var want_pitch: float = 0.0
	var top: float = deg_to_rad(idle_deg)
	if _target:
		want_yaw = _yaw_to(_aim_at)
		var from: Vector3 = tank.global_transform.affine_inverse() * gun_pivot.global_position
		var d: Vector3 = tank.global_transform.affine_inverse() * _aim_at - from
		want_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		top = deg_to_rad(track_deg)
	elif tank.state == Tank.State.AT_TRENCH: # nobody in sight: searches along the trench
		_sweep_phase += delta * idle_deg / sweep_angle_deg
		want_yaw = sin(_sweep_phase) * deg_to_rad(sweep_angle_deg)
		want_pitch = deg_to_rad(-4.0)
	# Plain numbers, no wrapping round: it must never take the short way through the main turret.
	want_yaw = clampf(want_yaw, -limit, limit)
	var accel: float = top / maxf(ramp_time, 0.1)
	var err: float = want_yaw - turret_yaw
	var want_vel: float = 0.0
	if _clock >= _hold_until and not tank.is_blinded():
		want_vel = signf(err) * minf(top, sqrt(2.0 * accel * absf(err)))
	_vel = move_toward(_vel, want_vel, accel * delta)
	turret_yaw = clampf(turret_yaw + _vel * delta, -limit, limit)
	gun_pitch = move_toward(gun_pitch, clampf(want_pitch, deg_to_rad(gun_min_deg), deg_to_rad(gun_max_deg)), deg_to_rad(gun_speed_deg) * delta)
	if _target_visible and _aim_error_deg(muzzle) < gun_aim_tolerance_deg:
		_aim_steady += delta
	else:
		_aim_steady = 0.0


func _aim_error_deg(from: Node3D) -> float:
	var to: Vector3 = _aim_at - from.global_position
	return 0.0 if to.length() < 0.1 else rad_to_deg((-from.global_basis.z).angle_to(to))


# ------------------------------------------------------------------ firing (host)
func _gun_ready() -> bool:
	return _target_visible and _aim_steady >= gun_aim_time and tank.drive_speed < 0.05 \
			and not tank.is_blinded() and tank.may_fire_shell()


func _fire_gun() -> void:
	shells_fired += 1
	_aim_steady = 0.0
	_next_shell = _clock + _rng.randf_range(gun_reload_min, gun_reload_max)
	show_gun_fire.rpc()
	var burst: Dictionary = tank.fire_shell(muzzle, gun_spread_deg, shell_kill_radius_m, shell_harm_radius_m)
	if not burst.is_empty():
		show_shell_burst.rpc(burst.position)


func _fire_dt() -> void:
	if tank.is_blinded() or _clock < _reload_until:
		_burst_left = 0
		return
	if _ammo <= 0:
		_ammo = tank.dt_magazine
		_reload_until = _clock + tank.dt_reload_time
		return
	if not _target_visible or _target == null or _target.is_dead or _aim_error_deg(dt_muzzle) > tank.dt_aim_tolerance_deg \
			or dt_muzzle.global_position.distance_to(_aim_at) > tank.dt_range_m:
		_burst_left = 0
		return
	if _burst_left <= 0 and _clock >= _next_burst:
		_burst_left = _rng.randi_range(dt_burst_min, dt_burst_max)
	if _burst_left > 0 and _clock >= _next_round:
		_ammo -= 1
		_burst_left -= 1
		_next_round = _clock + tank.dt_interval
		dt_rounds_fired += 1
		var hit: Dictionary = tank.fire_dt_round(dt_muzzle.global_position, _aim_at)
		show_dt_effects.rpc(hit.position, hit.normal, hit.surface)
		if _burst_left <= 0:
			_next_burst = _clock + _rng.randf_range(dt_pause_min, dt_pause_max)


# ------------------------------------------------------------------ effects (every computer)
@rpc("authority", "call_local", "reliable")
func show_gun_fire() -> void:
	gun_sound.play()
	var effects := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	if effects:
		effects.spawn_flash(muzzle.global_position)
		effects.spawn_smoke(muzzle.global_position, -muzzle.global_basis.z, true)
	tank._shake_local(global_position, 0.3, 60.0)


@rpc("authority", "call_local", "reliable")
func show_shell_burst(pos: Vector3) -> void:
	tank._show_burst(pos, shell_burst_strength, 0.8)


@rpc("authority", "call_local", "unreliable")
func show_dt_effects(hit_position: Vector3, hit_normal: Vector3, surface: String) -> void:
	dt_sound.play()
	var smoke: bool = Time.get_ticks_msec() / 1000.0 - _last_smoke > 0.3
	if smoke:
		_last_smoke = Time.get_ticks_msec() / 1000.0
	Tank.show_dt_round(get_tree(), dt_muzzle, hit_position, hit_normal, surface, smoke)
