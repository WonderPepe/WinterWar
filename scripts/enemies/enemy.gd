class_name Enemy
extends CharacterBody3D
## A Soviet rifleman, controlled by a simple "state machine".
##
## The soldier is always in exactly ONE state (Idle, Patrol, Alert, Attack, Dead, Assault).
## Hold (L3, battle 6): he is one of the Soviets who took part of the Finnish trench – he stays at
## his spot in it and fires at any Finn he sees, goes for a Finn close by round a corner, but never
## leaves his stretch of trench.
## Assault (G1): after firing for a while from his jump-off point in front of the trench, he
## rushes the trench, jumps in (NavigationLink3D "trench entries") and fights inside it.
## Each state has its own behaviour and rules for switching to another state.
## GR1: close to the Finnish line he may throw an F-1 hand grenade at a Finn he saw or heard a
## moment ago (see "hand grenades" below and the GrenadeManager).
## G2 "pressure": bullets flying close make him duck (suppression) and throw himself flat
## (prone); an officer steadies the soldiers around him and sends them forward with his
## whistle; a DP-27 gunner lies down and fires bursts, with a helper next to him.
## All thinking, moving and shooting happens on the HOST only; other computers just
## receive the position, facing and state through StateSync.

signal died(enemy: Enemy)
signal whistled ## An officer blew his whistle (host).

enum State { IDLE, PATROL, ALERT, ATTACK, DEAD, ASSAULT, HOLD } # (new states go at the end: synced as numbers)
## MC2: a bayonet charge. CHARGE runs at the Finn, WINDUP pulls the rifle back (the warning),
## THRUST stabs, RECOVER pulls back after a miss, PIN = the bayonet is in a Finn (he dies slowly).
## (Synced as a number: new values at the END.)
enum BayonetPhase { NONE, CHARGE, WINDUP, THRUST, RECOVER, PIN }

const TRENCH_FLOOR_BELOW: float = -0.85 ## Below this height (and behind z = 48) = inside the trench.
const TRENCH_FRONT_Z: float = 48.0

## Set by the MatchDirector from the difficulty: < 1 = better aim.
static var spread_multiplier: float = 1.0
## Difficulty: soldiers' bullet damage × this (host, set by the MatchDirector).
static var damage_multiplier: float = 1.0
## Host: while an artillery barrage falls on the trench, nobody comes closer than this z
## (INF = no barrage). They hurry up to it, wait there, and go on when it lifts.
## B3: how far the weather lets soldiers see (set by DuskLight; INF = no limit). Host AI only.
static var visibility_limit: float = INF
static var barrage_hold_z: float = INF

static var show_debug_labels: bool = false ## Toggled with F2 for all enemies.

@export var data: EnemyData
## Seconds before a dead soldier's node is removed. V10b: his body is handed to the BodyKeeper
## before that (SoldierVisual.body_after, 3 s) and stays on the field – keep this longer than that.
@export var corpse_time: float = 6.0
@export var near_miss_distance: float = 3.0 ## A bullet this close to your head makes a crack.
@export_group("Holding the trench (L3)")
## HOLD: sees and fires at Finns up to this far (fog can limit it) – short, so the rear spawn
## points (34–42 m away) are out of reach and the Finns can work their way up to the line...
@export var hold_sight_m: float = 30.0
## ...but a Finn who shoots AT them (a hit or a bullet close past) is seen up to this far for a while.
@export var hold_alert_sight_m: float = 40.0
@export var hold_alert_time: float = 8.0
@export var hold_chase_m: float = 14.0 ## HOLD: goes for a Finn in the trench this close who is out of sight...
@export var hold_leash_m: float = 18.0 ## ...but only this far from his spot.
@export_group("")

# --- Synced from the host by StateSync ---
var state: State = State.IDLE:
	set = _set_state
var is_kneeling: bool = false:
	set = _set_kneeling
var is_prone: bool = false: ## Lying flat (suppressed, or a machine-gun team in position).
	set = _set_prone
var is_throwing: bool = false ## GR1: in the middle of a grenade throw (the SoldierVisual swings his arm).
## EC1: bent low (knees bent, head down) – moving or firing in the trench at a Finn who is down
## low too. Smaller target; his head stays below the trench edge.
var is_crouching: bool = false:
	set = _set_crouching
var health: float = 100.0
## MC2: where he is in a bayonet charge (a BayonetPhase; synced – the SoldierVisual shows it).
var bayonet_phase: int = 0

## Set by the WaveSpawner: the place in front of the trench this soldier advances to.
var attack_point: Vector3 = Vector3.ZERO
## L3: HOLD – his spot in the captured trench (set by the WaveSpawner with `start_holding`).
var hold_point: Vector3 = Vector3.ZERO
var _hold_alert_until: float = -100.0 # HOLD: shot at – looking further for the shooter until then

# --- G2, host only ---
## 0 = calm … 1 = can't lift his head. Close bullets raise it, it wears off by itself.
var suppression: float = 0.0
var mg_gunner: Enemy = null    ## Machine-gun helper: the gunner he stays with.
var mg_assistant: Enemy = null ## Machine-gunner: his helper.
var home_point: Vector3        ## MG team: where he goes as a rifleman (helper: gunner fell; both: team sent forward).
var mg_ammo: int = 0           ## Machine-gunner: rounds left in the pan.
var whistle_count: int = 0     ## Officer: how many times he has whistled (tests, statistics).
## Machine-gunner: sent forward like a rifleman (all the riflemen of the wave are dead).
var mg_released: bool = false
var _mg_final_goal: Vector3      # gunner: his last position, 5–10 m behind the riflemen's attack point
var _mg_fire_range: float = 100.0 # gunner: opens fire within this distance of the trench (80–130 m)
var _mg_follow_back: float = 7.0  # gunner: stays this far behind his riflemen
var _mg_follow_timer: float = 0.0
var _mg_no_deploy_before_z: float = -INF # gunner: moving up – don't lie down again before this z
var _mg_hurry: bool = false        # gunner: far behind his riflemen – hurry to catch up
var _mg_deployed_at: float = 0.0   # gunner: when the gun was last set up

# --- Host-only memory ---
var _state_time: float = 0.0
var _sense_timer: float = -1.0 # V10c: set to a random start in _ready, so a group's looks are spread over frames
var _target: Player = null
var _can_see_target: bool = false
var _spot_progress: float = 0.0     # 0..1, how close we are to noticing a player
var _last_known_position: Vector3
var _lost_sight_time: float = 0.0
var _noise_position: Vector3
var _idle_time: float = 2.0
var _aim_time: float = 0.0          # how long we have been steadily aiming
var _reaction_delay: float = 1.0
var _next_shot_time: float = 0.0
var _shots_at_target: int = 0
var _attack_moving: bool = false    # advancing between firing stops
var _attack_phase_time: float = 0.0
var _attack_phase_length: float = 0.0 # how long the current advance / firing stop lasts
var _shots_this_stop: int = 0
var _deep_snow_count: int = 0
var _hold_time: float = 0.0         # time spent at the jump-off point
var _assault_after: float = 10.0
var _broken_in: bool = false # host: see has_broken_in()
var _entry_point: Vector3           # where we land in the trench
var _retarget_timer: float = 0.0
var _stuck_time: float = 0.0
var _last_rush_pos: Vector3
var _deployed: bool = false        # MG team lying in position (stays flat, doesn't advance)
var _last_close_bullet: float = -100.0
var _rallied_until: float = -100.0
var _leaderless_until: float = -100.0
var _officer_near: bool = false
var _whistle_timer: float = 0.0
var _mg_burst_left: int = 0
var _mg_next_round: float = 0.0
var _mg_reload_until: float = 0.0
var _whistle_audio: AudioStreamPlayer3D
var _last_smoke: float = 0.0
var _clock: float = 0.0             # game seconds since he appeared
var _mg_next_burst: float = 0.0
var _prone_since: float = 0.0
var _prone_patience: float = 8.0
# HR2: reeling after a wound (host only; the picture comes with show_hit).
var _reel_until: float = -100.0
var _reel_kind: int = 0             # a Reaction
var _reel_chain_start: float = -100.0
var _reel_immune_until: float = -100.0
var _reel_velocity: Vector3 = Vector3.ZERO
var _reel_step_until: float = -100.0
var _hit_count: int = 0
var reels_started: int = 0 ## HR2: since he appeared (tests).
var _dash_until: float = -100.0     # up and running for a few seconds despite the fire
var _hold_offset: float = 0.0       # each soldier waits for the barrage at a slightly different line
var _panic_until: float = -100.0    # T2: crew of a burning tank – running away, not fighting
var _flee_point: Vector3
# --- GR1 hand grenades, host only ---
var grenades: int = 0 ## Grenades he still carries (1–2 from his EnemyData; tank crews none).
var grenades_thrown: int = 0 ## Statistics / tests.
var _throw_t: float = 0.0
var _throw_released: bool = false
var _throw_target: Vector3
var _throw_angle: float = 40.0
var _seen_target_at: float = -100.0 # when he last had his target in sight
var _heard_at: float = -100.0       # when he last heard a Finn's gun...
var _heard_pos: Vector3             # ...and where
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _rng := RandomNumberGenerator.new()
var _want_crouch: bool = false   # EC1: set by this frame's thinking, applied at the end of it
var _crouch_stretch_end: float = 0.0 # EC1: crouching until then...
var _upright_dash_end: float = 0.0   # ...then a short upright dash until then
var _pose_changed_at: float = -100.0 # EC1b: when he last crouched or stood up
var _bound_until: float = -100.0     # EC1b: moving up towards a Finn in sight until then...
var _bound_shots_left: int = 0       # ...after this many more shots from where he is
var _trench_blocked: float = 0.0     # EC1b: how long he has been walking into something in the trench
var _trench_last_pos: Vector3
var _repath_flip: float = 1.0
# --- MC2 bayonet, host only ---
var bayonet_target: Player = null ## The Finn he is charging (null = none).
var bayonet_hits: int = 0 ## Statistics / tests: Finns run through.
var _bayonet_t: float = 0.0 # seconds in the current phase
var _bayonet_next: float = 0.0 # may charge again from then on (his clock)
var _bayonet_lost_sight: float = 0.0
var _last_shot_at: float = -100.0 # his clock: his last rifle shot (he works the bolt after it)

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var visual: SoldierVisual = $Visual
@onready var eyes: Marker3D = $Eyes
@onready var muzzle: Marker3D = visual.muzzle
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var shot_audio: AudioStreamPlayer3D = $ShotAudio
@onready var debug_label: Label3D = $DebugLabel


func _ready() -> void:
	add_to_group("enemies")
	_rng.randomize()
	collision.shape = collision.shape.duplicate() # each soldier resizes its own capsule
	nav_agent.path_height_offset = NAV_HEIGHT_OFFSET # EC1b: path points on the floor, not 0.4 m above it
	health = data.max_health
	_idle_time = _rng.randf_range(1.0, 3.0)
	_assault_after = _rng.randf_range(data.assault_hold_min, data.assault_hold_max)
	if MobileBattle.active:
		_assault_after *= MobileBattle.assault_hold_scale # MB4: at the gate they rush the trench sooner
	_whistle_timer = _rng.randf_range(0.0, 3.0)
	_hold_offset = _rng.randf_range(-8.0, 0.0)
	_sense_timer = _rng.randf_range(0.0, 0.2) # V10c: a group spawned together does not look around on the same frame
	mg_ammo = data.mg_magazine
	grenades = _rng.randi_range(data.grenades_min, data.grenades_max)
	_mg_final_goal = attack_point
	_mg_fire_range = _rng.randf_range(data.mg_fire_range_min_m, data.mg_fire_range_max_m)
	_mg_follow_back = _rng.randf_range(data.mg_follow_back_min_m, data.mg_follow_back_max_m)
	_setup_sounds()
	_update_visuals()


func _setup_sounds() -> void:
	# A real recording if there is one (e.g. assets/audio/recorded/dp27…), else the placeholder.
	var recorded: AudioStream = RecordedSounds.pick(data.fire_sound_recording) if data.fire_sound_recording != "" else null
	if recorded:
		shot_audio.stream = recorded
	elif data.fire_sound:
		shot_audio.stream = data.fire_sound
		shot_audio.pitch_scale = data.fire_sound_pitch
	if data.kind == EnemyData.Kind.MG_GUNNER:
		shot_audio.max_polyphony = 4
	if data.kind == EnemyData.Kind.OFFICER:
		_whistle_audio = AudioStreamPlayer3D.new()
		_whistle_audio.name = "WhistleAudio"
		_whistle_audio.bus = &"SFX"
		_whistle_audio.unit_size = 25.0
		_whistle_audio.position = Vector3(0, 1.6, 0)
		_whistle_audio.attenuation_filter_cutoff_hz = 4000.0
		_whistle_audio.attenuation_filter_db = -18.0
		add_child(_whistle_audio)


## G2 timers run on game time (this soldier's own clock), so they also work in slow motion
## or sped-up tests.
func _now() -> float:
	return _clock


func _physics_process(delta: float) -> void:
	_clock += delta
	if not multiplayer.is_server() or state == State.DEAD:
		return
	_want_crouch = false # EC1: the trench code below asks for it again every frame it wants it
	_think(delta)
	if state != State.DEAD and _want_crouch != is_crouching:
		# EC1b: once down or up, he stays so for a moment (no bobbing) – but stands at once to throw.
		if is_throwing or bayonet_phase != BayonetPhase.NONE or _clock - _pose_changed_at >= data.crouch_min_pose_time:
			is_crouching = _want_crouch
			_pose_changed_at = _clock


## Host: one frame of his decisions (moving, firing, throwing...).
func _think(delta: float) -> void:
	_state_time += delta
	_sense_timer -= delta
	if _sense_timer <= 0.0:
		# Looking around costs raycasts, so do it ~5 times a second, not every frame.
		var interval: float = 0.2 + _rng.randf() * 0.05
		_update_senses(interval)
		_sense_timer = interval
		if _can_see_target:
			_seen_target_at = _now()
		_consider_grenade(interval)
		_consider_bayonet(interval)
	if _now() < _panic_until:
		# T2: bailed out of a burning tank – run back towards the forest, don't fight yet.
		suppression = 0.0
		is_prone = false
		is_kneeling = false
		if _move_to(_flee_point, data.hurry_speed):
			_panic_until = _now() # there already: pull himself together
		_face_towards(global_position + Vector3(velocity.x, 0.0, velocity.z), delta)
		_fall_and_slide(delta)
		return
	_update_suppression(delta)
	if is_reeling():
		_reel_step() # HR2: wounded a moment ago – can't fire, throw or decide anything yet
		_fall_and_slide(delta)
		return
	if is_throwing:
		_throw_step(delta) # GR1: arm back, throw, arm down – nothing else meanwhile
		_fall_and_slide(delta)
		return
	if bayonet_phase != BayonetPhase.NONE:
		_bayonet_step(delta) # MC2: charging, stabbing or holding the bayonet in a Finn
		_fall_and_slide(delta)
		return

	if state == State.HOLD:
		_hold(delta) # L3: holding the captured trench (also the DP-27 gunner: no team, no moving up)
		_fall_and_slide(delta)
		return
	if data.kind == EnemyData.Kind.MG_GUNNER and not mg_released:
		_mg_follow(delta) # fire, then move up behind the riflemen
	if _deployed and data.kind == EnemyData.Kind.MG_GUNNER and not mg_released:
		_mg_deployed(delta) # in position: no walking, only bursts
		_fall_and_slide(delta)
		return

	match state:
		State.IDLE:
			_stop()
			if _state_time > _idle_time:
				state = State.PATROL
		State.PATROL:
			if _move_to(attack_point, data.walk_speed):
				_face_towards(attack_point + Vector3(0, 0, 30), delta) # hold and watch the trench
				_hold_at_goal(delta)
			else:
				_face_towards(global_position + velocity, delta)
		State.ALERT:
			# Advance (hurrying) while looking towards the noise.
			if _move_to(attack_point, data.hurry_speed):
				_hold_at_goal(delta)
			_face_towards(_noise_position, delta)
			if state == State.ALERT and _state_time > data.alert_duration:
				state = State.PATROL
		State.ATTACK:
			_attack(delta)
		State.ASSAULT:
			_assault(delta)
	_fall_and_slide(delta)


func _fall_and_slide(delta: float) -> void:
	if (state == State.ASSAULT or state == State.HOLD) and is_in_trench():
		_keep_apart() # EC1b
	if not is_on_floor():
		velocity.y -= _gravity * delta
	move_and_slide()


# ------------------------------------------------------------------ senses
func _update_senses(dt: float) -> void:
	_officer_near = _find_officer_near() != null
	if data.kind == EnemyData.Kind.OFFICER:
		_officer_think(dt)
	if state == State.HOLD:
		_hold_senses()
		return
	if state == State.ASSAULT:
		# In the final rush there is no careful spotting: in the trench, anyone in sight is shot at.
		# EC1b: looked at from the height he has when he fires at that Finn (crouched at one down low),
		# not from his eyes of the moment – else crouching hides the Finn, he stands, sees him, crouches...
		_can_see_target = has_broken_in() and _target != null and is_instance_valid(_target) \
				and not _target.is_dead and global_position.distance_to(_target.global_position) < 60.0
		if _can_see_target:
			var eye: Vector3 = global_position + Vector3.UP * (CROUCH_EYES if _crouches_at(_target.global_position) else STAND_EYES)
			_can_see_target = _has_line_of_sight(_target.head.global_position, eye) \
					or _has_line_of_sight(_chest_of(_target), eye)
		return
	var seen: Player = _find_visible_player()
	if seen != null:
		var distance: float = eyes.global_position.distance_to(seen.head.global_position)
		var spot_time: float = lerpf(data.spot_time_near, data.spot_time_far, clampf(distance / data.vision_range_m, 0.0, 1.0))
		if seen.is_crouching:
			spot_time *= data.crouch_spot_multiplier
		if state == State.ALERT or state == State.ATTACK:
			spot_time *= 0.5 # already looking for trouble
		_spot_progress = minf(_spot_progress + dt / spot_time, 1.0)
		if _spot_progress >= 1.0:
			_last_known_position = seen.global_position
			_lost_sight_time = 0.0
			_can_see_target = true
			if state != State.ATTACK or seen != _target:
				_start_attack(seen)
		return

	_spot_progress = maxf(_spot_progress - dt * 0.5, 0.0)
	_can_see_target = false
	if state == State.ATTACK:
		_lost_sight_time += dt
		if _lost_sight_time > data.lose_sight_time:
			_noise_position = _last_known_position
			state = State.ALERT


## Returns the nearest living player we can see, or null.
func _find_visible_player() -> Player:
	var best: Player = null
	var best_distance: float = INF
	var forward: Vector3 = -global_basis.z
	var half_angle: float = deg_to_rad(data.vision_angle_deg / 2.0)
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p == null or p.is_dead:
			continue
		var to_player: Vector3 = p.head.global_position - eyes.global_position
		var distance: float = to_player.length()
		if distance > minf(data.vision_range_m, visibility_limit) or distance > best_distance:
			continue
		var flat := Vector3(to_player.x, 0.0, to_player.z)
		if distance > 5.0 and forward.angle_to(flat) > half_angle:
			continue # outside the view cone (but always notice someone very close)
		if _has_line_of_sight(p.head.global_position) or _has_line_of_sight(_chest_of(p)):
			best = p
			best_distance = distance
	return best


## `from`: his eyes (default) or another point (EC1b: the height he will fire from).
func _has_line_of_sight(point: Vector3, from: Variant = null) -> bool:
	var start: Vector3 = eyes.global_position if from == null else from
	var query := PhysicsRayQueryParameters3D.create(start, point, Tank.SIGHT_MASK) # world + armour (T5: no seeing through a tank or wreck)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _chest_of(p: Player) -> Vector3:
	if MobileBattle.active and not p.is_crouching and p.get_mounted_gun() != null:
		return p.head.global_position + Vector3.DOWN * 0.08 # MB4: only his head shows at the loophole
	return p.global_position + Vector3.UP * (0.75 if p.is_crouching else 1.3)


## Called (through the "enemies" group) whenever a shot is fired.
## `source` is where the sound came from, `interest` is where to look.
func hear_noise(source: Vector3, interest: Vector3, radius: float) -> void:
	if not multiplayer.is_server() or state == State.DEAD or global_position.distance_to(source) > radius:
		return
	if source == interest:
		# A Finn's own gun (WeaponController sends its muzzle as both): GR1 remembers where he is.
		_heard_at = _now()
		_heard_pos = source
	if state in [State.ATTACK, State.ASSAULT, State.HOLD]:
		return
	_noise_position = interest
	if state == State.ALERT:
		_state_time = 0.0 # stay alert longer
	else:
		state = State.ALERT


# ------------------------------------------------------------------ attack
func _start_attack(target: Player) -> void:
	_target = target
	_shots_at_target = 0
	_aim_time = 0.0
	_reaction_delay = _rng.randf_range(data.reaction_time_min, data.reaction_time_max)
	_begin_firing_stop()
	state = State.ATTACK
	if data.kind == EnemyData.Kind.OFFICER and _whistle_timer <= 2.0:
		_blow_whistle() # "Forward!" – the soldiers around him pick themselves up
		_rally_nearby()


func _attack(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or _target.is_dead:
		_target = null
		state = State.PATROL
		return
	if data.kind == EnemyData.Kind.MG_GUNNER and not mg_released:
		_mg_attack(delta)
		return
	_attack_phase_time += delta
	var at_goal: bool = global_position.distance_to(attack_point) < 3.0

	if _attack_moving:
		# Advance towards our position in front of the trench, then stop to fire again.
		is_kneeling = false
		_aim_time = 0.0
		var arrived: bool = _move_to(attack_point, data.walk_speed)
		_face_towards(_last_known_position, delta)
		if arrived or _attack_phase_time > _attack_phase_length:
			_begin_firing_stop()
		return

	# Firing stop: kneel, aim, shoot.
	_stop()
	is_kneeling = true
	if at_goal:
		_hold_at_goal(delta)
		if state != State.ATTACK:
			return
	_face_towards(_last_known_position, delta)
	if _can_see_target and not is_pinned() and _in_fire_range():
		_aim_time += delta
		var now: float = Time.get_ticks_msec() / 1000.0
		if _aim_time >= _reaction_delay and now >= _next_shot_time:
			_shoot()
			_next_shot_time = now + _rng.randf_range(data.fire_interval_min, data.fire_interval_max) * _fire_interval_factor()
			_shots_this_stop += 1
	elif is_pinned():
		_aim_time = 0.0 # head down: has to aim again afterwards
	# Done firing (or waited long enough without a clear shot)? Advance again.
	if not at_goal and (_shots_this_stop >= data.shots_per_stop or _attack_phase_time > _attack_phase_length):
		_attack_moving = true
		_attack_phase_time = 0.0
		_attack_phase_length = _rng.randf_range(data.advance_time_min, data.advance_time_max)


func _begin_firing_stop() -> void:
	_attack_moving = false
	_attack_phase_time = 0.0
	_attack_phase_length = _rng.randf_range(data.stop_time_min, data.stop_time_max)
	_shots_this_stop = 0


func _shoot() -> void:
	var origin: Vector3 = muzzle.global_position
	var aim_point: Vector3 = _chest_of(_target)
	var distance: float = origin.distance_to(aim_point)
	var spread: float = data.base_spread_deg + data.spread_per_100m_deg * distance / 100.0
	if _target.get_speed() > 1.0:
		spread += data.moving_target_spread_deg
	spread *= lerpf(1.0, data.best_aim_multiplier, clampf(_aim_time / data.full_aim_time, 0.0, 1.0))
	spread *= spread_multiplier
	spread *= lerpf(1.0, data.suppressed_spread_multiplier, suppression)
	if _shots_at_target == 0:
		spread *= data.first_shot_multiplier
	_shots_at_target += 1
	_last_shot_at = _now() # MC2: working the bolt now – a close Finn may get the bayonet instead

	var forward: Vector3 = (aim_point - origin).normalized()
	var basis := Basis.looking_at(forward)
	var angle: float = deg_to_rad(spread) * _rng.randf()
	var around: float = _rng.randf() * TAU
	var direction: Vector3 = basis * Vector3(sin(angle) * cos(around), sin(angle) * sin(around), -cos(angle))

	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * data.shot_range_m, Tank.BULLET_MASK) # world + players + armour (T5)
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var hit_position := Vector3.ZERO
	var hit_normal := Vector3.UP
	var surface: String = ""
	var hit_player: Player = null
	if not hit.is_empty():
		hit_position = hit.position
		hit_normal = hit.normal
		if hit.collider is Player and MobileBattle.covers_gunner(hit.collider):
			pass # MB4: he is ducked behind the wall – the bullet cracks over his head (no impact shown)
		elif hit.collider is Player:
			hit_player = hit.collider
			hit_player.take_damage(data.damage * damage_multiplier, -1, hit.position, hit.normal)
			hit_player.notify_hurt.rpc_id(hit_player.get_peer_id(), origin) # where it came from
		else:
			surface = ImpactEffects.surface_of(hit.collider, hit.normal)
			# A DP-27 burst thumping into sandbags / the bunker has its own sound.
			if data.kind == EnemyData.Kind.MG_GUNNER and ImpactEffects.is_cover(hit.collider):
				surface = "cover:" + surface
	show_shot_effects.rpc(hit_position, hit_normal, surface)
	# Players the bullet flew close past hear its crack.
	var bullet_end: Vector3 = hit_position if not hit.is_empty() else origin + direction * data.shot_range_m
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p == hit_player or p.is_dead:
			continue
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(p.head.global_position, origin, bullet_end)
		if closest.distance_to(p.head.global_position) < near_miss_distance and closest.distance_to(origin) > 10.0:
			bullet_passed.rpc_id(p.get_peer_id(), closest)
	# Comrades nearby hear the shot and look towards what we are shooting at.
	get_tree().call_group("enemies", "hear_noise", origin, _last_known_position, data.shot_noise_radius_m)


## Muzzle flash, sound and impact on every computer. Empty surface = no impact to show.
@rpc("authority", "call_local", "unreliable")
func show_shot_effects(hit_position: Vector3, hit_normal: Vector3, surface: String) -> void:
	shot_audio.play()
	visual.play_fire()
	var effects := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	if effects:
		effects.spawn_flash(muzzle.global_position)
		var t: float = Time.get_ticks_msec() / 1000.0
		if t - _last_smoke > 0.25: # a burst makes one puff, not one per round
			_last_smoke = t
			effects.spawn_smoke(muzzle.global_position, -muzzle.global_basis.z)
		if surface != "":
			var parts: Dictionary = ImpactEffects.split_cover(surface)
			effects.spawn_impact(hit_position, hit_normal, parts.surface)
			if parts.cover:
				effects.play_cover_hit(hit_position)


## Wounded (but not killed): flinch on every computer. HR1: the host also says WHERE he was hit
## (`zone`, a HitZone), where it came FROM (`from_yaw`, one byte: see pack_yaw) and how hard
## (`strength`, 0–255 = the share of his full health that hit took).
## HR2: also `reaction` (a Reaction byte, see there), `at` (where it hit) and `bleed` (blood?).
## Reliable now, so nobody sees a soldier stop without the stumble.
@rpc("authority", "call_local", "reliable")
func show_hit(zone: int, from_yaw: int, strength: int, reaction: int = 0, at: Vector3 = Vector3.ZERO,
		bleed: bool = false) -> void:
	var yaw: float = unpack_yaw(from_yaw)
	visual.play_hit(zone, yaw, strength / 255.0, reaction)
	if bleed:
		_bleed(at, yaw)


## HR1: killed – sent (reliable = it always arrives) just before his state turns DEAD. Every
## computer keeps it on the Visual, so the fall can match the hit (HR3). `cause`: a DamageCause.
## HR3: + `kind` (a Death) and `fall_yaw` (one byte, the way he falls) chosen by the host.
@rpc("authority", "call_local", "reliable")
func show_death(zone: int, from_yaw: int, cause: int, at: Vector3 = Vector3.ZERO, kind: int = Death.NONE,
		fall_yaw: int = 0) -> void:
	var yaw: float = unpack_yaw(from_yaw)
	visual.play_death(zone, yaw, cause, kind, unpack_yaw(fall_yaw))
	if causes_bleeding(cause):
		_bleed(at, yaw)


## HR2 / MC1: fire and rifle-butt blows draw no blood (no spray, no stain).
static func causes_bleeding(cause: int) -> bool:
	return cause != DamageCause.FIRE and cause != DamageCause.MELEE


## HR2: blood at `at`, flying on the way the hit was going (away from where it came from).
func _bleed(at: Vector3, from_yaw: float) -> void:
	var effects := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	if effects:
		effects.spawn_blood(at, away_from_yaw(from_yaw) + Vector3.DOWN * 0.15)


## HR2: the flat direction in the world pointing AWAY from `from_yaw` (as yaw_from gives it).
func away_from_yaw(from_yaw: float) -> Vector3:
	var toward: Vector3 = global_transform.basis * Vector3(sin(from_yaw), 0.0, -cos(from_yaw))
	toward.y = 0.0
	return -toward.normalized() if toward.length() > 0.001 else Vector3.ZERO


## Sent only to the player the bullet flew past: play its crack there.
@rpc("authority", "call_local", "unreliable")
func bullet_passed(where: Vector3) -> void:
	var effects := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	if effects:
		effects.play_crack(where)


# ------------------------------------------------------------------ damage & death
## D9: which part of the soldier a bullet hit. Worked out from WHERE on his one collision capsule
## the bullet landed - there are no separate head / leg shapes, so movement is untouched.
## (Add new values at the END: the number is sent over the network with the hit marker.)
enum HitZone { BODY, HEAD, LEGS }

## HR1: what hurt him. (Add new values at the END: the number is sent over the network.)
enum DamageCause { BULLET, FIRE, BLAST, MELEE, KNIFE } ## MC1: MELEE = a rifle-butt blow; MC3: KNIFE = the puukko

## HR2: how a wounded soldier reacts (the clips are in SoldierClips). Sent in one byte with
## show_hit: the kind in the low 4 bits, bit 4 = mirrored (the other side), bit 5 = variant.
## (Add new values at the END.)
enum Reaction { NONE, BODY, STUMBLE, LEGS, LOW, BLAST, BLOW } ## MC1: BLOW = knocked back by a rifle butt
const REACTION_MIRROR: int = 16
const REACTION_VARIANT: int = 32

## HR3: how a soldier falls when killed (the clips are in SoldierClips.DEATHS). Sent with
## show_death. (Add new values at the END.)
##   CRUMPLE head shot: knees fold, tips forward / sideways   STAGGER body: steps away, falls away
##   KNEE    legs: onto the knee, then forward                 RUN     running: face-first, slides
##   KNEEL   was kneeling: slumps forward / sideways          FIRE    hands to the head, collapses
##   BLAST   thrown away from the burst                        PRONE   lying already: a small jerk
##   SLUMP   no room to fall (walls all round): sits down against the wall
enum Death { NONE, CRUMPLE, STAGGER, KNEE, RUN, KNEEL, FIRE, BLAST, PRONE, SLUMP }
## HR3: how far (m, from his feet) each fall needs free room – a body length plus how far he moves.
const DEATH_REACH: Dictionary = {
	Death.CRUMPLE: 1.7, Death.STAGGER: 2.4, Death.KNEE: 1.8, Death.RUN: 2.6, Death.KNEEL: 1.5,
	Death.FIRE: 2.0, Death.BLAST: 2.8,
}
## HR3: falls that only go forward / sideways (never on his back).
const DEATH_FRONT_ONLY: Array = [Death.CRUMPLE, Death.KNEE, Death.RUN, Death.KNEEL, Death.FIRE]
var death_kind: int = Death.NONE ## HR3: (host) how he fell – for tests.
var death_fall_yaw: float = 0.0 ## HR3: (host) the way he fell (as yaw_from: 0 = forward).

const HEAD_LENGTH: float = 0.3 ## The top 0.3 m of the soldier is his head.
const LEGS_STANDING: float = 0.85 ## Standing: everything below this height is legs.
const LEGS_KNEELING: float = 0.4 ## Kneeling: only the lowest part (the legs are folded under him).
const LEGS_CROUCHING: float = 0.55 ## EC1: crouching: below his bent knees.
const CROUCH_HEIGHT: float = 1.3 ## EC1: how tall he is while crouching (kneeling 1.2, standing 1.8).
const LEGS_PRONE: float = 0.8 ## Lying flat: the rear 0.8 m of the body is legs.


## MC1: how tall his body is now (metres from his feet): standing, crouching, kneeling or lying.
func body_height() -> float:
	if is_prone:
		return 0.45
	return _upright_height()


## MC1: the radius of his collision capsule (how far his body reaches out from its centre line).
func body_radius() -> float:
	var capsule := collision.shape as CapsuleShape3D
	return capsule.radius if capsule else 0.33


## The zone for a hit at `hit_position` (a point in the world, on his capsule).
func hit_zone_at(hit_position: Vector3) -> HitZone:
	var local: Vector3 = to_local(hit_position)
	if is_prone:
		# Lying flat, head forward: measure along the body, from the feet (0) to the head.
		var length: float = (collision.shape as CapsuleShape3D).height
		var from_feet: float = (collision.position.z + length / 2.0) - local.z
		if from_feet >= length - HEAD_LENGTH:
			return HitZone.HEAD
		return HitZone.LEGS if from_feet < LEGS_PRONE else HitZone.BODY
	# Upright: measure the height above his feet.
	var height: float = _upright_height()
	if local.y >= height - HEAD_LENGTH:
		return HitZone.HEAD
	var legs: float = LEGS_KNEELING if is_kneeling else (LEGS_CROUCHING if is_crouching else LEGS_STANDING)
	return HitZone.LEGS if local.y < legs else HitZone.BODY


## His height when not lying flat: kneeling 1.2 m, crouching 1.3 m (EC1), standing 1.8 m.
func _upright_height() -> float:
	if is_kneeling:
		return 1.2
	return CROUCH_HEIGHT if is_crouching else 1.8


## How much a bullet's damage is multiplied in that zone (numbers: his EnemyData, "Combat").
func zone_damage_multiplier(zone: HitZone) -> float:
	match zone:
		HitZone.HEAD:
			return data.head_damage_multiplier
		HitZone.LEGS:
			return data.leg_damage_multiplier
	return 1.0


## HR1: the direction `from` (a point in the world) as seen by this soldier, flat on the ground:
## 0 = straight in front of him, PI/2 = from his right, PI = from behind, -PI/2 = from his left.
func yaw_from(from: Vector3) -> float:
	var d: Vector3 = global_transform.basis.inverse() * (from - global_position)
	if Vector2(d.x, d.z).length() < 0.01:
		return 0.0 # right on top of him (e.g. fire under his feet): call it "in front"
	return atan2(d.x, -d.z)


## HR1: an angle squeezed into one byte (0–255) for the network: 256 steps round, ~1.4° each.
static func pack_yaw(yaw: float) -> int:
	return int(roundf(wrapf(yaw, 0.0, TAU) / TAU * 256.0)) % 256


## HR1: the byte back to an angle between -PI and PI.
static func unpack_yaw(b: int) -> float:
	return wrapf(b / 256.0 * TAU, -PI, PI)


## HR2: true while he reels from a wound (host): no firing, no throwing, no thinking.
func is_reeling() -> bool:
	return _clock < _reel_until


## HR2 (host): a wound – pick how he reacts and start reeling. Returns the Reaction byte for
## show_hit (0 = only the flinch: fire, or a hit during his short "immune" time).
func _start_reaction(zone: int, from_yaw: float, cause: int, hit_position: Vector3) -> int:
	if cause == DamageCause.FIRE:
		return Reaction.NONE # burning: the flinch only (HR3 has the fire death)
	if bayonet_phase == BayonetPhase.PIN:
		return Reaction.NONE # MC2: the bayonet is in a Finn – he only flinches, the Finn is lost
	if bayonet_phase == BayonetPhase.CHARGE or bayonet_phase == BayonetPhase.WINDUP:
		_end_bayonet() # MC2: hit (shot or a rifle-butt blow) while charging / pulling back: no thrust
	if cause == DamageCause.KNIFE:
		return Reaction.NONE # MC3: a stab – he only flinches (no stagger: the stock keeps him away, the knife kills)
	var now: float = _now()
	if now < _reel_immune_until:
		return Reaction.NONE
	var flat_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var kind: int = Reaction.BODY
	var time: float = data.reel_body_time
	var step_m: float = data.reel_body_step_m
	if is_prone or is_kneeling or _deployed:
		kind = Reaction.LOW
		time = data.reel_low_time
		step_m = 0.0
	elif cause == DamageCause.BLAST:
		kind = Reaction.BLAST
		time = data.reel_blast_time
		step_m = data.reel_blast_step_m
	elif cause == DamageCause.MELEE:
		kind = Reaction.BLOW # MC1: head knocked aside, a step back (also when running)
		time = data.reel_blow_time
		step_m = data.reel_blow_step_m
	elif zone == HitZone.LEGS:
		kind = Reaction.LEGS
		time = data.reel_legs_time
		step_m = 0.0
	elif flat_velocity.length() > data.reel_run_speed:
		kind = Reaction.STUMBLE
		time = data.reel_run_time
		step_m = 0.0
	# More hits while reeling: longer, but at most `reel_max_chain` in a row, then a short
	# time when hits only make him flinch.
	var end: float = now + time
	if is_reeling():
		var cap: float = _reel_chain_start + data.reel_max_chain
		if end >= cap:
			end = cap
			_reel_immune_until = cap + data.reel_immune_time
		end = maxf(end, _reel_until)
	else:
		_reel_chain_start = now
	_reel_until = end
	_reel_kind = kind
	# His feet: a step away from the shot / burst (in the first half), stumbling on slower, or none.
	var away: Vector3 = away_from_yaw(from_yaw)
	match kind:
		Reaction.BODY, Reaction.BLAST, Reaction.BLOW:
			_reel_velocity = away * (step_m / maxf(time * 0.5, 0.05))
			_reel_step_until = now + time * 0.5
		Reaction.STUMBLE:
			_reel_velocity = flat_velocity * data.reel_run_speed_factor
			_reel_step_until = end
		_:
			_reel_velocity = Vector3.ZERO
			_reel_step_until = now
	_aim_time = 0.0 # knocked off aim
	if is_throwing:
		_end_throw(false) # GR2-style: the throw is off, he keeps the grenade
	_hit_count += 1
	reels_started += 1
	var variant: int = (absi(hash(str(name))) + _hit_count) % 2
	var mirror: int = 0
	match kind:
		Reaction.LEGS:
			mirror = 1 if to_local(hit_position).x > 0.0 else 0 # the clip buckles the LEFT knee; right leg hit = mirrored
		Reaction.STUMBLE:
			mirror = variant
		_:
			mirror = 1 if sin(from_yaw) > 0.0 else 0 # the clips react to a shot from his LEFT
	return kind | (REACTION_MIRROR if mirror == 1 else 0) | (REACTION_VARIANT if variant == 1 else 0)


## HR2 (host): one frame of reeling – only his feet move (see _start_reaction).
func _reel_step() -> void:
	_aim_time = 0.0
	if _now() < _reel_step_until:
		velocity.x = _reel_velocity.x
		velocity.z = _reel_velocity.z
	else:
		_stop()


## Called on the host when he is hurt. Returns true if this hit killed the soldier.
## `hit_position`: where the bullet landed – or, for fire and blasts, where the fire / burst is.
## HR1 `cause`: bullets leave it out; grenades say BLAST, Molotov fire says FIRE.
func take_damage(amount: float, attacker_id: int, hit_position: Vector3, _hit_normal: Vector3,
		cause: int = DamageCause.BULLET) -> bool:
	if not multiplayer.is_server() or state == State.DEAD:
		return false
	var attacker: Player = null
	for node in get_tree().get_nodes_in_group("players"):
		if (node as Player).get_peer_id() == attacker_id:
			attacker = node
	# HR1: where he was hit and where it came from. A bullet comes from the shooter (if we know
	# him, else from where it hit); fire and blasts push away from the fire / burst itself.
	var zone: int = hit_zone_at(hit_position) if cause == DamageCause.BULLET else HitZone.BODY
	var from_attacker: bool = cause == DamageCause.BULLET or cause == DamageCause.MELEE or cause == DamageCause.KNIFE
	var source: Vector3 = attacker.global_position if (attacker and from_attacker) else hit_position
	var yaw_byte: int = pack_yaw(yaw_from(source))
	health -= amount
	if health <= 0.0:
		_die(zone, yaw_byte, cause, hit_position)
		return true
	var strength: int = clampi(int(roundf(amount / maxf(data.max_health, 1.0) * 255.0)), 0, 255)
	var reaction: int = _start_reaction(zone, unpack_yaw(yaw_byte), cause, hit_position)
	show_hit.rpc(zone, yaw_byte, strength, reaction, hit_position, causes_bleeding(cause))
	add_suppression(data.wounded_suppression)
	# Wounded: react towards whoever shot us.
	if attacker and state == State.HOLD:
		_hold_alert_until = _now() + hold_alert_time
		if not _can_see_target:
			_set_target(attacker) # turns towards whoever shot him (and goes for him if he is close)
			_last_known_position = attacker.global_position
	elif attacker and state == State.ASSAULT:
		if not has_broken_in():
			pass # still rushing: keep running
		elif _target == null or not is_instance_valid(_target) or _target.is_dead:
			_set_target(attacker)
	elif attacker and state != State.ATTACK:
		_spot_progress = 1.0
		_last_known_position = attacker.global_position
		_start_attack(attacker)
	return false


func _die(zone: int = HitZone.BODY, yaw_byte: int = 0, cause: int = DamageCause.BULLET,
		at: Vector3 = Vector3.ZERO) -> void:
	var fall: Array = _pick_death(zone, unpack_yaw(yaw_byte), cause) # HR3 (before he stops: running?)
	death_kind = fall[0]
	death_fall_yaw = fall[1]
	show_death.rpc(zone, yaw_byte, cause, at, death_kind, pack_yaw(death_fall_yaw)) # HR1: before `state = DEAD`
	_end_throw(true)
	_end_bayonet() # MC2 (a Finn he had pinned still dies: no escape)
	health = 0.0
	velocity = Vector3.ZERO
	is_kneeling = false
	is_crouching = false
	state = State.DEAD
	_on_death_g2()
	died.emit(self)
	# (false = the countdown stops while the game is paused, like the body's own clock.)
	get_tree().create_timer(corpse_time, false).timeout.connect(_remove_dead)


## HR3 (host): which fall, and which way (as yaw_from: 0 = forward, PI/2 = to his right).
## The wanted way first; if a wall / sandbags / a tank is in the way (or the ground drops away,
## e.g. the trench edge), to one side, the other side, then the opposite way. No room at all:
## SLUMP (he sits down with his back to the wall). Returns [Death, fall yaw].
func _pick_death(zone: int, from_yaw: float, cause: int) -> Array:
	if is_prone:
		return [Death.PRONE, 0.0]
	var h: int = absi(hash(str(name)))
	var side: float = 1.0 if h % 2 == 0 else -1.0
	var flat_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var kind: int = Death.STAGGER
	var want: float = from_yaw + PI + ((h / 2) % 5 - 2) * 0.12 # away from the shot, a little off
	if cause == DamageCause.FIRE:
		kind = Death.FIRE
		want = ((h / 2) % 5 - 2) * 0.25
	elif cause == DamageCause.BLAST:
		kind = Death.BLAST
		want = from_yaw + PI
	elif is_kneeling:
		kind = Death.KNEEL
		want = [0.0, 0.0, PI / 2.0, -PI / 2.0][(h / 2) % 4]
	elif flat_velocity.length() > data.reel_run_speed:
		kind = Death.RUN
		var v: Vector3 = global_transform.basis.inverse() * flat_velocity
		want = atan2(v.x, -v.z) # the way he was running
	elif zone == HitZone.HEAD:
		kind = Death.CRUMPLE
		want = [0.0, 0.7, -0.7][(h / 2) % 3]
	elif zone == HitZone.LEGS:
		kind = Death.KNEE
		want = ((h / 2) % 3 - 1) * 0.3
	want = wrapf(want, -PI, PI)
	var front_only: bool = DEATH_FRONT_ONLY.has(kind)
	if front_only:
		want = clampf(want, -PI / 2.0, PI / 2.0)
	var tries: Array = [want, want + side * PI / 2.0, want - side * PI / 2.0, want + PI]
	for t in tries:
		var yaw: float = wrapf(t, -PI, PI)
		if front_only and absf(yaw) > PI / 2.0 + 0.01:
			continue # (these clips can't fall on his back)
		if _fall_is_clear(yaw, DEATH_REACH.get(kind, 2.0)):
			return [kind, yaw]
	return [Death.SLUMP, want] # back to the wall on his wanted side


## HR3 (host): is there room to fall `reach` metres that way (yaw as yaw_from)? Two rays (chest
## and knee height) against the world and armour (walls, sandbags, bunker, tanks, wrecks), and
## one down a metre out: the ground must be there (not the trench below the edge).
func _fall_is_clear(yaw: float, reach: float) -> bool:
	var dir: Vector3 = global_transform.basis * Vector3(sin(yaw), 0.0, -cos(yaw))
	dir.y = 0.0
	dir = dir.normalized()
	var space := get_world_3d().direct_space_state
	for height in [1.0, 0.35]:
		var from: Vector3 = global_position + Vector3.UP * height
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, Tank.SIGHT_MASK)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	var out: Vector3 = global_position + dir * 1.0 + Vector3.UP * 0.5
	var down := PhysicsRayQueryParameters3D.create(out, out + Vector3.DOWN * 1.2, 1)
	return not space.intersect_ray(down).is_empty()


## Host: the dead soldier's node goes (the other computers follow). His body stays behind
## with the BodyKeeper (V10b) – handed over here at the latest.
func _remove_dead() -> void:
	if is_instance_valid(visual) and not visual.is_body: # (V10c: a body may already have sunk away)
		visual.hand_over_body()
	queue_free()


# ------------------------------------------------------------------ assault on the trench
## True while this soldier is down inside the Finnish trench (counts towards "the line is broken").
func is_in_trench() -> bool:
	return global_position.y < TRENCH_FLOOR_BELOW and global_position.z > TRENCH_FRONT_Z


## Host: he has jumped into the trench once. From then on he hunts the Finns wherever they go – up a ramp and out behind the
## line too – and counts as a Soviet who got in until he is dead. (Without this memory a soldier following a Finn up a ramp
## was "not in the trench" half-way up, turned round to run into it, was in it again, turned … and stood there for good.)
func has_broken_in() -> bool:
	return _broken_in or is_in_trench()


## At the jump-off point in front of the trench: fire for a while, then rush in.
func _hold_at_goal(delta: float) -> void:
	if data.kind == EnemyData.Kind.MG_GUNNER and not mg_released:
		# The gun team doesn't rush the trench while there are riflemen to cover. At its last
		# position it sets up the gun anyway; on the way it waits behind its riflemen.
		if _at_final_gun_position():
			_deploy()
		else:
			is_kneeling = true
		return
	if barrage_hold_z < INF:
		is_kneeling = true # waiting for the barrage to lift – no rush now
		return
	if is_instance_valid(mg_gunner):
		if mg_gunner._deployed and not _deployed:
			_deployed = true # lie down next to the gun
		return
	if is_prone:
		return # pinned down: no rush until he can lift his head again
	_hold_time += delta
	if _hold_time >= _assault_after:
		if data.kind == EnemyData.Kind.OFFICER:
			_order_assault()
		else:
			_begin_assault()


## True if this soldier may be sent into the trench by an officer.
func can_join_assault() -> bool:
	return state in [State.PATROL, State.ALERT, State.ATTACK] and (data.kind != EnemyData.Kind.MG_GUNNER or mg_released) \
			and not is_instance_valid(mg_gunner) and not is_pinned()


func _begin_assault() -> void:
	_deployed = false
	_entry_point = _pick_trench_entry()
	_broken_in = false
	is_kneeling = false
	_aim_time = 0.0
	state = State.ASSAULT


## The landing point of the nearest trench entry (NavigationLink3D in group "trench_entry").
func _pick_trench_entry() -> Vector3:
	var best: Vector3 = global_position + Vector3(0, 0, 15)
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("trench_entry"):
		var link := node as NavigationLink3D
		var start: Vector3 = link.global_transform * link.start_position
		var dist: float = global_position.distance_to(start)
		if dist < best_dist:
			best_dist = dist
			best = link.global_transform * link.end_position
	return best


func _assault(delta: float) -> void:
	if is_in_trench():
		_broken_in = true
	if not _broken_in:
		if is_prone:
			_stop() # thrown flat by fire during the rush: up again when it eases
			_face_towards(_entry_point, delta)
			return
		# The rush: run (bayonet first) to the trench edge and jump down.
		is_kneeling = false
		var arrived: bool = _move_to(_entry_point, data.hurry_speed)
		if arrived or _state_time > 25.0:
			# At the edge (or stuck): step straight towards the landing point and drop in.
			var to_entry: Vector3 = _entry_point - global_position
			to_entry.y = 0.0
			var dir: Vector3 = to_entry.normalized() if to_entry.length() > 0.05 else Vector3.BACK
			velocity.x = dir.x * data.hurry_speed
			velocity.z = dir.z * data.hurry_speed
		# Not getting anywhere (e.g. landed on someone's shoulders)? Step aside.
		_stuck_time = _stuck_time + delta if global_position.distance_to(_last_rush_pos) < 0.02 else 0.0
		_last_rush_pos = global_position
		if _stuck_time > 1.0:
			var side := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
			velocity.x = side.x * data.hurry_speed
			velocity.z = side.z * data.hurry_speed
			if _stuck_time > 1.6:
				_stuck_time = 0.0
		_face_towards(global_position + Vector3(velocity.x, 0.0, velocity.z), delta)
		return
	_trench_fight(delta)


## Inside the trench: go for the nearest Finn; shoot whenever he is in sight.
func _trench_fight(delta: float) -> void:
	_retarget_timer -= delta
	if _retarget_timer <= 0.0 or _target == null or not is_instance_valid(_target) or _target.is_dead:
		_retarget_timer = 1.0
		var nearest: Player = _nearest_player()
		if nearest != _target:
			_set_target(nearest)
	if _target == null:
		_stop()
		return
	if _can_see_target:
		# EC1b: further than `trench_close_m`: a shot or two from where he is, then 2–3 s closer
		# (crouched, not firing), then again. Close: he stays and fights.
		var now_b: float = _now()
		var to_target: Vector3 = _target.global_position - global_position
		var far: bool = Vector2(to_target.x, to_target.z).length() > data.trench_close_m
		if far and (now_b < _bound_until or not _in_fire_range()):
			_aim_time = 0.0
			_move_to(_target.global_position, _trench_move_speed(_target.global_position))
			_face_towards(global_position + Vector3(velocity.x, 0.0, velocity.z), delta)
			return
		if far and _bound_shots_left <= 0:
			_bound_shots_left = _rng.randi_range(BOUND_SHOTS_MIN, BOUND_SHOTS_MAX)
		_stop()
		is_kneeling = false
		_want_crouch = _crouches_at(_target.global_position) # EC1: fires from the crouch at a Finn down low
		_face_towards(_target.global_position, delta)
		_aim_time += delta
		var now: float = Time.get_ticks_msec() / 1000.0
		if _aim_time >= _reaction_delay and now >= _next_shot_time and _in_fire_range():
			_shoot()
			_next_shot_time = now + _rng.randf_range(data.trench_fire_interval_min, data.trench_fire_interval_max)
			if far:
				_bound_shots_left -= 1
				if _bound_shots_left <= 0:
					_bound_until = now_b + _rng.randf_range(BOUND_TIME_MIN, BOUND_TIME_MAX)
	else:
		_aim_time = 0.0
		_move_to(_target.global_position, _trench_move_speed(_target.global_position))
		_face_towards(global_position + Vector3(velocity.x, 0.0, velocity.z), delta)


# ------------------------------------------------------------------ EC1: crouching in the trench
## A Finn below this height (his feet) is down in a trench or the bunker – a crouching Soviet
## can still see and reach him. Up on open ground: the Soviet stands, to see over the edge.
const LOW_TARGET_BELOW: float = -0.5
const CROUCH_EYES: float = 1.15 ## Eye height while crouching (standing: STAND_EYES).
const STAND_EYES: float = 1.6
const BOUND_SHOTS_MIN: int = 1 ## EC1b: shots from one spot at a Finn in sight further than trench_close_m...
const BOUND_SHOTS_MAX: int = 2
const BOUND_TIME_MIN: float = 2.0 ## ...then this long moving closer.
const BOUND_TIME_MAX: float = 3.0
const NAV_HEIGHT_OFFSET: float = 0.4 ## EC1b: the navmesh lies ~0.4 m above the ground: path points are lowered by this.
const TRENCH_PATH_DISTANCE: float = 0.3 ## EC1b: next path corner when this close to the last one (trench)...
const PRONE_EYES := Vector3(0.0, 0.5, -0.7) ## Where a man lying flat looks from.
const FIELD_PATH_DISTANCE: float = 1.0   ## ...and out on the field (the NavigationAgent3D's own value).
const TRENCH_BLOCKED_REPATH: float = 0.6 ## EC1b: blocked this long in the trench → a new path.
const KEEP_APART_SPEED: float = 2.0 ## EC1b: how fast two soldiers too close slide apart (m/s, at full overlap).


## Host, EC1b: in the trench the soldiers don't pass through each other (out on the field they do, so
## the waves don't jam): a comrade nearer than `trench_spacing_m` pushes him gently away – a soft
## push, not a wall, so one stuck soldier never blocks the trench for the others.
func _keep_apart() -> void:
	var spacing: float = data.trench_spacing_m
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e == self or e.state == State.DEAD:
			continue
		var away := Vector3(global_position.x - e.global_position.x, 0.0, global_position.z - e.global_position.z)
		var d: float = away.length()
		if d >= spacing or absf(global_position.y - e.global_position.y) > 1.5:
			continue
		if d < 0.01:
			# Exactly on top of each other: each goes his own way (the same on every run).
			var a: float = float(absi(hash(str(name))) % 628) / 100.0
			away = Vector3(cos(a), 0.0, sin(a))
		else:
			away /= d
		# Don't press on into him (a dash behind a crouching comrade)...
		var into: float = -(velocity.x * away.x + velocity.z * away.z)
		if into > 0.0:
			velocity.x += away.x * into
			velocity.z += away.z * into
		# ...and slide apart.
		var push: float = KEEP_APART_SPEED * (spacing - d) / spacing
		velocity.x += away.x * push
		velocity.z += away.z * push


func _is_low(point: Vector3) -> bool:
	return point.y < LOW_TARGET_BELOW


## Down in the trench he crouches at a Finn who is down there too; up on a ramp or the open ground he stands, to see over the edge.
func _crouches_at(point: Vector3) -> bool:
	return _is_low(point) and is_in_trench()


## Host, EC1: his speed for this frame while moving in the trench towards `goal` – and whether he
## crouches (`_want_crouch`). Towards a Finn down low he mostly crouches (crouch stretches of
## `trench_crouch_time_min..max` s), with short upright dashes in between, so that he spends
## `trench_crouch_share` of the time crouched. Towards a Finn up on open ground he runs upright.
func _trench_move_speed(goal: Vector3) -> float:
	if not _crouches_at(goal):
		return data.hurry_speed
	var now: float = _now()
	if now >= _upright_dash_end:
		# A new crouch stretch, and the upright dash that follows it.
		var stretch: float = _rng.randf_range(data.trench_crouch_time_min, data.trench_crouch_time_max)
		var share: float = clampf(data.trench_crouch_share, 0.05, 1.0)
		_crouch_stretch_end = now + stretch
		_upright_dash_end = _crouch_stretch_end + stretch * (1.0 - share) / share
	if now < _crouch_stretch_end:
		_want_crouch = true
		return data.trench_crouch_speed
	return data.hurry_speed


# ------------------------------------------------------------------ L3: holding the captured trench
## Host: from now on he holds `at` (a spot on the trench floor) – see State.HOLD.
func start_holding(at: Vector3) -> void:
	hold_point = at
	attack_point = at
	_reaction_delay = _rng.randf_range(data.reaction_time_min, data.reaction_time_max)
	state = State.HOLD


## HOLD senses (~5×/s): the nearest Finn in sight (no view cone – he is watching for the
## counterattack, and no slow spotting: the first shot still waits for his reaction time).
## Nobody in sight: he remembers the last one (to go for him round a corner).
func _hold_senses() -> void:
	var best: Player = null
	var sight: float = hold_alert_sight_m if _now() < _hold_alert_until else hold_sight_m
	var best_distance: float = minf(sight, visibility_limit)
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p == null or p.is_dead:
			continue
		var distance: float = eyes.global_position.distance_to(p.head.global_position)
		if distance > best_distance:
			continue
		if _has_line_of_sight(p.head.global_position) or _has_line_of_sight(_chest_of(p)):
			best = p
			best_distance = distance
	if best:
		if best != _target:
			_set_target(best)
		_last_known_position = best.global_position
		_can_see_target = true
		return
	_can_see_target = false
	if _target != null and (not is_instance_valid(_target) or _target.is_dead):
		_target = null


## HOLD (host): fire at a Finn in sight (ducking while bullets fly close), go for one who is close
## but round a corner, otherwise back to his spot, watching the rear where the Finns will come from.
func _hold(delta: float) -> void:
	var has_target: bool = _target != null and is_instance_valid(_target) and not _target.is_dead
	if has_target and _can_see_target:
		_stop()
		is_kneeling = suppression >= data.prone_threshold # head down behind the trench wall
		_face_towards(_target.global_position, delta)
		if is_kneeling or not _in_fire_range():
			_aim_time = 0.0
			_mg_burst_left = 0
			return
		_aim_time += delta
		if _aim_time >= _reaction_delay:
			_hold_fire()
		return
	_aim_time = 0.0
	_mg_burst_left = 0
	if has_target and _target.global_position.y < TRENCH_FLOOR_BELOW \
			and _target.global_position.distance_to(hold_point) < hold_leash_m \
			and global_position.distance_to(_target.global_position) < hold_chase_m:
		_move_to(_target.global_position, _trench_move_speed(_target.global_position)) # EC1: mostly crouched
		_face_towards(global_position + Vector3(velocity.x, 0.0, velocity.z), delta)
		return
	var to_post: Vector3 = hold_point - global_position
	to_post.y = 0.0
	if to_post.length() > 1.0:
		var speed: float = minf(_trench_move_speed(hold_point), data.walk_speed) # EC1: back to his spot, mostly crouched
		_move_to(hold_point, speed)
		_face_towards(global_position + Vector3(velocity.x, 0.0, velocity.z), delta)
		return
	_stop()
	is_kneeling = suppression >= data.prone_threshold
	var look: Vector3 = _last_known_position if has_target else global_position + Vector3(0, 0, 30)
	_face_towards(look, delta)


## HOLD: one rifle shot – or, for the DP-27 gunner, the next round of a burst.
func _hold_fire() -> void:
	var now: float = _now()
	if data.kind != EnemyData.Kind.MG_GUNNER:
		if now >= _next_shot_time:
			_shoot()
			_next_shot_time = now + _rng.randf_range(data.trench_fire_interval_min, data.trench_fire_interval_max) * _fire_interval_factor()
		return
	if now < _mg_reload_until:
		return
	if mg_ammo <= 0:
		_mg_reload_until = now + data.mg_reload_time
		mg_ammo = data.mg_magazine
		_mg_burst_left = 0
		return
	if _mg_burst_left <= 0 and now >= _mg_next_burst:
		_mg_burst_left = _rng.randi_range(data.mg_burst_min, data.mg_burst_max)
	if _mg_burst_left > 0 and now >= _mg_next_round:
		_shoot()
		mg_ammo -= 1
		_mg_burst_left -= 1
		_mg_next_round = now + data.mg_shot_interval
		if _mg_burst_left <= 0 or mg_ammo <= 0:
			_mg_burst_left = 0
			_mg_next_burst = now + _rng.randf_range(data.mg_burst_pause_min, data.mg_burst_pause_max) * _fire_interval_factor()


func _set_target(p: Player) -> void:
	_target = p
	_shots_at_target = 0
	_aim_time = 0.0
	_reaction_delay = _rng.randf_range(data.reaction_time_min, data.reaction_time_max) * 0.5


func _nearest_player() -> Player:
	var best: Player = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p.is_dead:
			continue
		var dist: float = global_position.distance_to(p.global_position)
		if dist < best_dist:
			best = p
			best_dist = dist
	return best


## Host (T2): panic – run to `flee_to` for `time` seconds without fighting (tank crew).
func panic(time: float, flee_to: Vector3) -> void:
	if not multiplayer.is_server() or state == State.DEAD:
		return
	_panic_until = _now() + time
	_flee_point = flee_to


func is_panicking() -> bool:
	return _now() < _panic_until


## Host: the battle is over – stand still.
func freeze() -> void:
	_end_throw(false)
	_stop()
	velocity = Vector3.ZERO
	set_physics_process(false)


# ------------------------------------------------------------------ G2: suppression
## Host: a player's bullet flew from `from` to `to` (called for every shot, through the
## "enemies" group). The closer it passed, the more it pins him down.
func bullet_near(from: Vector3, to: Vector3, strength: float) -> void:
	if not multiplayer.is_server() or state == State.DEAD or strength <= 0.0:
		return
	var centre: Vector3 = global_position + Vector3.UP * (0.35 if is_prone else (0.8 if is_kneeling or is_crouching else 1.1))
	var closest: Vector3 = Geometry3D.get_closest_point_to_segment(centre, from, to)
	if closest.distance_to(from) < 4.0:
		return # right next to the shooter: that's a fight, not suppressing fire
	var distance: float = closest.distance_to(centre)
	if distance > data.suppression_radius_m:
		return
	if state == State.HOLD:
		_hold_alert_until = _now() + hold_alert_time # L3: someone is shooting at us – look for him
	add_suppression(strength * (1.0 - 0.7 * distance / data.suppression_radius_m))


## Host: makes him more suppressed (less if an officer is near, more without a leader).
func add_suppression(amount: float) -> void:
	if state == State.DEAD or (state == State.ASSAULT and has_broken_in()):
		return # in the trench it's hand-to-hand: nobody ducks any more
	var now: float = _now()
	amount *= data.nerve
	if _officer_near:
		amount *= _officer_data_value("rally_nerve_multiplier", 0.6)
	if now < _rallied_until:
		amount *= 0.5
	if now < _leaderless_until:
		amount *= data.leaderless_nerve_multiplier
	suppression = clampf(suppression + amount, 0.0, 1.0)
	_last_close_bullet = now


func is_pinned() -> bool:
	return suppression >= data.pinned_threshold


func _fire_interval_factor() -> float:
	return lerpf(1.0, data.suppressed_fire_interval_multiplier, suppression)


func _in_fire_range() -> bool:
	return _target != null and is_instance_valid(_target) \
			and global_position.distance_to(_target.global_position) <= data.max_fire_distance_m


func _update_suppression(delta: float) -> void:
	if _now() - _last_close_bullet > data.recovery_delay:
		suppression = maxf(suppression - data.suppression_recovery * delta, 0.0)
	var now: float = _now()
	var prone: bool = is_prone
	if _deployed:
		prone = true
	elif (state == State.ASSAULT and has_broken_in()) or state == State.HOLD or is_throwing:
		prone = false # (HOLD: ducks behind the trench wall instead, see _hold; GR1: finishes his throw)
	elif now < _dash_until and not is_pinned():
		prone = false # making a dash for it
	elif suppression >= data.prone_threshold:
		prone = true
	elif suppression < data.prone_threshold * 0.5:
		prone = false # (in between: stays as he is, so he doesn't bob up and down)
	if prone and not is_prone:
		_prone_since = now
	is_prone = prone
	# Nobody lies in the snow for ever: once the fire lets up a little (not pinned), he jumps
	# up and dashes forward for a few seconds, then drops again if it is still hot.
	if is_prone and not _deployed and not is_pinned() and now - _prone_since > _prone_patience:
		_dash_until = now + _rng.randf_range(3.0, 5.0)
		_prone_patience = _rng.randf_range(6.0, 10.0)
		is_prone = false


# ------------------------------------------------------------------ G2: officer
## The nearest living officer whose rally radius reaches us (or null).
func _find_officer_near() -> Enemy:
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e == self or e.state == State.DEAD or e.data.kind != EnemyData.Kind.OFFICER:
			continue
		if global_position.distance_to(e.global_position) <= e.data.rally_radius_m:
			return e
	return null


func _officer_data_value(property: String, fallback: float) -> float:
	var officer: Enemy = _find_officer_near()
	return officer.data.get(property) if officer else fallback


## Living soldiers within `radius` m of this one (not counting himself).
func _comrades_within(radius: float) -> Array[Enemy]:
	var list: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e and e != self and e.state != State.DEAD and global_position.distance_to(e.global_position) <= radius:
			list.append(e)
	return list


## Officer (host, ~5×/s): when his men are pinned down, he whistles them back up.
func _officer_think(dt: float) -> void:
	_whistle_timer -= dt
	if _whistle_timer > 0.0 or state == State.DEAD or has_broken_in():
		return
	for e in _comrades_within(data.rally_radius_m):
		if e.suppression >= e.data.prone_threshold:
			_blow_whistle()
			_rally_nearby()
			return


func _rally_nearby() -> void:
	for e in _comrades_within(data.rally_radius_m):
		e.rally(data.whistle_rally)


## Host: an officer's whistle – shake off some suppression and get up.
func rally(amount: float) -> void:
	suppression = maxf(suppression - amount, 0.0)
	_rallied_until = _now() + 4.0


## Officer at his jump-off point: whistle, and everyone around him rushes the trench together.
func _order_assault() -> void:
	_blow_whistle()
	for e in _comrades_within(data.rally_radius_m * 1.4):
		if e.can_join_assault():
			e.rally(1.0)
			e._begin_assault()
	_begin_assault()


## Host: the barrage has lifted – the officer whistles and his men get up and go.
func signal_advance() -> void:
	_blow_whistle()
	_rally_nearby()


func _blow_whistle() -> void:
	_whistle_timer = _rng.randf_range(data.whistle_cooldown_min, data.whistle_cooldown_max)
	whistle_count += 1
	whistled.emit()
	play_whistle.rpc()


## The whistle on every computer: the sound, and his hand goes to his mouth.
@rpc("authority", "call_local", "reliable")
func play_whistle() -> void:
	visual.play_whistle()
	if _whistle_audio:
		var stream: AudioStream = RecordedSounds.pick("officer_whistle")
		_whistle_audio.stream = stream if stream else load("res://assets/audio/officer_whistle_placeholder.wav")
		_whistle_audio.pitch_scale = _rng.randf_range(0.97, 1.03)
		_whistle_audio.play()


## Host: our officer has fallen – hesitate for a while.
func lose_leader(time: float, extra_hold: float) -> void:
	_leaderless_until = _now() + time
	_assault_after += extra_hold


## Host: what a death means for the others (officer → hesitation, MG team → the other one).
func _on_death_g2() -> void:
	if data.kind == EnemyData.Kind.OFFICER:
		for e in _comrades_within(data.rally_radius_m * 1.5):
			e.lose_leader(data.leaderless_time, data.leaderless_extra_hold)
	if is_instance_valid(mg_assistant):
		mg_assistant._gunner_lost()
	if is_instance_valid(mg_gunner):
		mg_gunner.mg_assistant = null
	mg_assistant = null
	mg_gunner = null


# ------------------------------------------------------------------ G2: machine-gun team
## Gunner: lie down here and set up the gun. His helper comes to lie next to him.
func _deploy() -> void:
	if _deployed:
		return
	_deployed = true
	_mg_deployed_at = _now()
	_stop()
	is_kneeling = false
	if is_instance_valid(mg_assistant):
		var spot: Vector3 = global_position + global_basis.x * 1.3 + global_basis.z * 0.5
		var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
		if terrain:
			spot.y = terrain.get_height(spot.x, spot.z)
		mg_assistant.attack_point = spot
		mg_assistant._deployed = false


## True while he belongs to a DP-27 team that is still covering the riflemen (gunner or helper).
func is_mg_team_member() -> bool:
	if data.kind == EnemyData.Kind.MG_GUNNER:
		return not mg_released
	return is_instance_valid(mg_gunner)


## Host, gunner: all the riflemen are dead – pick up the gun and go for the trench like a rifleman
## (to his home point in front of the trench, fire from there, then rush in). His helper too.
func advance_as_rifleman() -> void:
	if not multiplayer.is_server() or state == State.DEAD or mg_released:
		return
	mg_released = true
	_deployed = false
	_hold_time = 0.0
	_mg_burst_left = 0
	attack_point = home_point if home_point != Vector3.ZERO else _nearest_attack_point()
	if is_instance_valid(mg_assistant):
		mg_assistant._gunner_lost() # the helper goes too, as a rifleman
	mg_assistant = null
	if state == State.IDLE:
		state = State.PATROL


## The riflemen's attack point nearest to him (on the ground), or a spot 15 m ahead.
func _nearest_attack_point() -> Vector3:
	var best: Vector3 = global_position + Vector3(0, 0, 15)
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("attack_point"):
		var pos: Vector3 = (node as Node3D).global_position
		if pos.distance_to(global_position) < best_dist:
			best_dist = pos.distance_to(global_position)
			best = pos
	var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
	if terrain:
		best.y = terrain.get_height(best.x, best.z)
	return best


## Helper: the gunner is dead – carry on as an ordinary rifleman.
func _gunner_lost() -> void:
	mg_gunner = null
	_deployed = false
	attack_point = home_point
	_hold_time = 0.0


## Gunner in the ATTACK state, gun not set up: he sees a Finn and is within his fire range of the
## trench (80–130 m) → down and open fire. Otherwise keep following the riflemen.
func _mg_attack(delta: float) -> void:
	var may_deploy: bool = global_position.z >= _mg_no_deploy_before_z
	# F1: he sees a Finn standing, but wouldn't lying down (a stone in the way): on to a better place.
	var blind: bool = _can_see_target and not _sees_target_lying_down()
	if not blind and ((_can_see_target and may_deploy and distance_to_trench() <= _mg_fire_range) or _at_final_gun_position()):
		_deploy()
		return
	nav_agent.target_desired_distance = 0.5 # exactly there: a metre beside it a stone may be in the way again
	if _move_to(attack_point, data.walk_speed):
		if absf(attack_point.z - _mg_final_goal.z) < 0.5:
			_deploy() # as far as he goes: no better place found
			return
		is_kneeling = true # caught up with the riflemen: wait for them to go on
	_face_towards(_last_known_position, delta)


## F1: would he still see his target when he lies down here with the gun? Behind a tank stone or in a crater a gunner
## sees nothing from the ground – then he goes on to a better place instead of lying there silent.
func _sees_target_lying_down() -> bool:
	if _target == null or not is_instance_valid(_target):
		return false
	for margin: Vector3 in [Vector3(0.0, -0.12, 0.0), Vector3(-0.25, 0.0, 0.0), Vector3(0.25, 0.0, 0.0)]: # (not just by a hair)
		if not _target_seen_from(global_transform * (PRONE_EYES + margin)):
			return false
	return true


func _target_seen_from(from: Vector3) -> bool:
	return _has_line_of_sight(_target.head.global_position, from) or _has_line_of_sight(_chest_of(_target), from)


## F1: the gunner's next place, moved up to 8 m sideways if he would see nothing there lying down (a stone, a trunk).
func _place_with_a_view(goal: Vector3) -> Vector3:
	if _target == null or not is_instance_valid(_target):
		return goal
	var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
	if terrain == null:
		return goal
	for aside: float in [0.0, 1.5, -1.5, 3.0, -3.0, 5.0, -5.0, 8.0, -8.0]:
		var spot := Vector3(goal.x + aside, 0.0, goal.z)
		spot.y = terrain.get_height(spot.x, spot.z)
		var towards: Vector3 = _target.global_position - spot
		towards.y = 0.0
		if _target_seen_from(spot + Vector3.UP * PRONE_EYES.y + towards.normalized() * 0.7):
			return spot
	return goal


## Metres from the front edge of the Finnish trench (positive = in front of it).
func distance_to_trench() -> float:
	return TRENCH_FRONT_Z - global_position.z


func _at_final_gun_position() -> bool:
	return global_position.distance_to(_mg_final_goal) < 3.0


## Gunner (host, ~1×/s): "fire, then move up" (owner). The team keeps `_mg_follow_back` (5–10 m)
## behind the nearest of its riflemen, never closer to the trench than its last position (5–10 m
## behind the riflemen's attack point). Lying at the gun: once the riflemen are `mg_move_up_m`
## further forward (and the pan isn't being changed), the team gets up and catches up.
func _mg_follow(delta: float) -> void:
	_mg_follow_timer -= delta
	if _mg_follow_timer > 0.0:
		return
	_mg_follow_timer = 1.0
	var goal: Vector3 = _mg_final_goal
	var leader: Enemy = _mg_leader()
	if leader:
		goal.z = minf(_mg_final_goal.z, leader.global_position.z - _mg_follow_back)
	if not _deployed:
		goal.z = maxf(goal.z, minf(global_position.z, _mg_final_goal.z)) # never back towards the forest
	var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
	if terrain:
		goal.y = terrain.get_height(goal.x, goal.z)
	if _deployed:
		if leader == null or goal.z - global_position.z < data.mg_move_up_m or _now() < _mg_reload_until \
				or _now() - _mg_deployed_at < data.mg_min_fire_time:
			return # the riflemen are still close enough (or none left outside the trench): keep firing
		_deployed = false # up, and after them
		_mg_burst_left = 0
		_mg_no_deploy_before_z = goal.z - 2.0
	if global_position.distance_to(goal) < 15.0:
		goal = _place_with_a_view(goal)
	attack_point = goal
	_mg_hurry = goal.z - global_position.z > 8.0 # well behind his riflemen: hurry
	if is_instance_valid(mg_assistant):
		mg_assistant._deployed = false
		mg_assistant.attack_point = goal + Vector3(1.5, 0.0, -1.0)


## The nearest living soldier of the wave who isn't in a gun team, isn't fleeing and isn't in the
## trench yet (the riflemen the gun team covers), or null.
func _mg_leader() -> Enemy:
	var best: Enemy = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e == self or e.state == State.DEAD or e.is_mg_team_member() or e.is_panicking() or e.has_broken_in():
			continue
		var d: float = e.global_position.distance_to(global_position)
		if d < best_dist:
			best = e
			best_dist = d
	return best


## Gunner in position: bursts at whoever he can see, pauses, new pan when empty.
func _mg_deployed(delta: float) -> void:
	_stop()
	var has_target: bool = _target != null and is_instance_valid(_target) and not _target.is_dead
	if state == State.ATTACK and has_target:
		_face_towards(_last_known_position, delta)
	elif state == State.ALERT:
		_face_towards(_noise_position, delta)
	else:
		_face_towards(global_position + Vector3(0, 0, 30), delta) # watch the trench
	var now: float = _now()
	if now < _mg_reload_until:
		return
	if mg_ammo <= 0:
		# Changing the pan: quicker with the helper lying next to him.
		var helped: bool = is_instance_valid(mg_assistant) and mg_assistant.global_position.distance_to(global_position) < 4.0
		_mg_reload_until = now + (data.mg_reload_time_assisted if helped else data.mg_reload_time)
		mg_ammo = data.mg_magazine
		_mg_burst_left = 0
		return
	if is_pinned() or state != State.ATTACK or not has_target or not _can_see_target or not _in_fire_range():
		_mg_burst_left = 0
		_aim_time = 0.0 if is_pinned() else _aim_time
		return
	_aim_time += delta
	if _aim_time < _reaction_delay:
		return
	if _mg_burst_left <= 0 and now >= _mg_next_burst:
		_mg_burst_left = _rng.randi_range(data.mg_burst_min, data.mg_burst_max)
	if _mg_burst_left > 0 and now >= _mg_next_round:
		_shoot()
		mg_ammo -= 1
		_mg_burst_left -= 1
		_mg_next_round = now + data.mg_shot_interval
		if _mg_burst_left <= 0 or mg_ammo <= 0:
			_mg_burst_left = 0
			_mg_next_burst = now + _rng.randf_range(data.mg_burst_pause_min, data.mg_burst_pause_max) * _fire_interval_factor()


func is_deployed() -> bool:
	return _deployed


# ------------------------------------------------------------------ movement helpers
## Walks along the navigation path. Returns true when the destination is reached.
func _move_to(destination: Vector3, speed: float) -> bool:
	if is_prone:
		_stop() # lying flat: nobody walks
		return global_position.distance_to(destination) < 3.0 and nav_agent.is_navigation_finished()
	if barrage_hold_z < INF and not has_broken_in():
		# Our own guns are shelling the trench: hurry forward behind the shells, but stop short.
		destination.z = minf(destination.z, barrage_hold_z + _hold_offset)
		speed = maxf(speed, data.hurry_speed)
	if _mg_hurry and not _deployed and data.kind == EnemyData.Kind.MG_GUNNER and not mg_released:
		speed = maxf(speed, data.hurry_speed) # catching up with his riflemen
	# EC1b: in the zigzag trench he must reach each corner before turning, or he cuts the
	# corner and walks into the wall (out on the field 1 m is fine and smoother).
	nav_agent.path_desired_distance = TRENCH_PATH_DISTANCE if has_broken_in() else FIELD_PATH_DISTANCE
	if nav_agent.target_position.distance_to(destination) > 0.5:
		nav_agent.target_position = destination
	if nav_agent.is_navigation_finished():
		_stop()
		return true
	var next: Vector3 = nav_agent.get_next_path_position()
	var direction: Vector3 = next - global_position
	direction.y = 0.0
	direction = direction.normalized()
	if _deep_snow_count > 0:
		speed *= 0.5
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	is_kneeling = false
	if has_broken_in():
		# EC1b: safety net – walking but not getting anywhere (a corner, a comrade) for a moment: work the
		# path out again from where he stands (its first point is then the corner right next to him).
		var step: float = Vector2(global_position.x - _trench_last_pos.x, global_position.z - _trench_last_pos.z).length()
		_trench_last_pos = global_position
		_trench_blocked = _trench_blocked + get_physics_process_delta_time() if step < speed * get_physics_process_delta_time() * 0.25 else 0.0
		if _trench_blocked > TRENCH_BLOCKED_REPATH:
			_trench_blocked = 0.0
			_repath_flip = -_repath_flip
			nav_agent.target_position = destination + Vector3(0.01 * _repath_flip, 0.0, 0.0) # a new target = a new path
	return false


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _face_towards(point: Vector3, delta: float) -> void:
	var to_point: Vector3 = point - global_position
	to_point.y = 0.0
	if to_point.length() < 0.1:
		return
	var target_yaw: float = atan2(-to_point.x, -to_point.z)
	rotation.y = rotate_toward(rotation.y, target_yaw, data.turn_speed * delta)


func enter_deep_snow() -> void:
	_deep_snow_count += 1


func exit_deep_snow() -> void:
	_deep_snow_count = maxi(_deep_snow_count - 1, 0)


# ------------------------------------------------------------------ MC2: the bayonet charge
## Host, with his senses (~5×/s): charge a close Finn in sight with the bayonet? Riflemen only, in
## the trench fight or holding the captured trench, more likely while he works the bolt after a shot.
func _consider_bayonet(dt: float) -> void:
	if bayonet_phase != BayonetPhase.NONE or data.kind != EnemyData.Kind.RIFLEMAN or state == State.DEAD:
		return
	if _now() < _bayonet_next or is_throwing or is_prone or is_reeling() or is_pinned() or is_panicking():
		return
	if is_instance_valid(mg_gunner):
		return # a machine-gun helper stays with his gun
	var fighting: bool = (state == State.ASSAULT and has_broken_in()) or state == State.HOLD
	if not fighting or not _can_see_target or _target == null or not is_instance_valid(_target):
		return
	if not can_bayonet(_target):
		return
	var chance: float = data.bayonet_chance_per_s
	if _now() - _last_shot_at < data.bayonet_after_shot_time:
		chance *= data.bayonet_after_shot_factor
	if _rng.randf() > chance * dt:
		return
	start_bayonet(_target)


## Host: may he charge `p` now? Close enough, not far above / below him (no charging up out of the
## trench), and nobody else is already charging him or has him on the bayonet.
func can_bayonet(p: Player) -> bool:
	if p == null or p.is_dead or p.is_bayoneted:
		return false
	var to: Vector3 = p.global_position - global_position
	if Vector2(to.x, to.z).length() > data.bayonet_start_m or absf(to.y) > data.bayonet_max_height_m:
		return false
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e != null and e != self and e.bayonet_phase != BayonetPhase.NONE and e.bayonet_target == p:
			return false
	return true


## Host: start a bayonet charge at `p` (the AI calls it; tests too).
func start_bayonet(p: Player) -> void:
	bayonet_target = p
	_target = p
	_bayonet_lost_sight = 0.0
	is_kneeling = false
	_aim_time = 0.0
	_set_bayonet(BayonetPhase.CHARGE)


func _set_bayonet(phase: int) -> void:
	bayonet_phase = phase
	_bayonet_t = 0.0


## Host: the charge is over (missed, gave up, hit, killed) – back to the normal fight in a moment.
func _end_bayonet() -> void:
	if bayonet_phase == BayonetPhase.NONE and bayonet_target == null:
		return
	bayonet_phase = BayonetPhase.NONE
	bayonet_target = null
	_bayonet_next = _now() + data.bayonet_cooldown
	_aim_time = 0.0


## Host: one frame of the charge. Run at him upright → stop and pull the rifle back (the warning)
## → thrust → in him (PIN, until he is dead) or pull back after a miss (RECOVER).
func _bayonet_step(delta: float) -> void:
	_bayonet_t += delta
	var p: Player = bayonet_target
	var valid: bool = p != null and is_instance_valid(p) and not p.is_dead
	match bayonet_phase:
		BayonetPhase.CHARGE:
			if not valid or _bayonet_t > data.bayonet_max_charge_time or (p.is_bayoneted and p.bayoneted_by != self):
				_end_bayonet()
				return
			_bayonet_lost_sight = 0.0 if _can_see_target else _bayonet_lost_sight + delta
			if _bayonet_lost_sight > 1.0:
				_end_bayonet()
				return
			var to: Vector3 = p.global_position - global_position
			if Vector2(to.x, to.z).length() <= data.bayonet_windup_m:
				_stop()
				_set_bayonet(BayonetPhase.WINDUP)
			else:
				_move_to(p.global_position, data.bayonet_charge_speed)
			_face_towards(p.global_position, delta * 2.0)
		BayonetPhase.WINDUP:
			_stop()
			if not valid:
				_end_bayonet()
				return
			_face_towards(p.global_position, delta * 2.0)
			if _bayonet_t >= data.bayonet_windup_time:
				_set_bayonet(BayonetPhase.THRUST)
		BayonetPhase.THRUST:
			# A short lunge forward with the thrust; the stab lands at its end.
			var forward: Vector3 = -global_basis.z
			velocity.x = forward.x * 1.5
			velocity.z = forward.z * 1.5
			if _bayonet_t >= data.bayonet_thrust_time:
				_stop()
				if valid and bayonet_reaches(p) and p.start_bayoneted(self):
					bayonet_hits += 1
					_set_bayonet(BayonetPhase.PIN)
				else:
					_set_bayonet(BayonetPhase.RECOVER)
		BayonetPhase.RECOVER:
			_stop()
			if _bayonet_t >= data.bayonet_recover_time:
				_end_bayonet()
		BayonetPhase.PIN:
			# He holds the bayonet in the Finn, then jerks it out (MC4: at the scene's pull-out moment;
			# the Finn sinks to his knees and dies on his own).
			_stop()
			if valid:
				_face_towards(p.global_position, delta)
			if not valid or not p.is_bayoneted or _bayonet_t >= BayonetDeathScene.PULL_OUT_AT:
				_set_bayonet(BayonetPhase.RECOVER)


## Host: would a thrust now run `p` through? Within reach in front of him, about the same height
## (not up out of the trench, not down from the edge, never through the bunker's firing slit), and
## nothing solid between his chest and the Finn's.
func bayonet_reaches(p: Player) -> bool:
	var to: Vector3 = p.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() > data.bayonet_reach_m or absf(to.y) > data.bayonet_max_height_m:
		return false
	var forward: Vector3 = -global_basis.z
	forward.y = 0.0
	if flat.length() > 0.3 and forward.angle_to(flat) > deg_to_rad(data.bayonet_cone_deg * 0.5):
		return false
	var from: Vector3 = global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(from, _chest_of(p), Tank.SIGHT_MASK)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# ------------------------------------------------------------------ GR1: hand grenades
## The middle of the bunker's firing hole, just inside the room (a flat throw from in front)...
const BUNKER_SLIT_AIM := Vector3(0.0, 0.2, 57.8)
## ...and the back door, just inside (a lob from behind, e.g. battle 6).
const BUNKER_DOOR_AIM := Vector3(1.2, -1.1, 61.3)


## Host, with his senses (~5×/s): should he throw a grenade now? All the rules first, then the
## chance, then the flight is tried out – it must not come back to his own feet or land among his
## comrades – and the GrenadeManager must have a free place (max live grenades, gap).
## GR3: down in the trench (assault) only at a Finn he can't see right now but knows is there,
## at least `grenade_trench_min_m` away, and the grenade must come down in the trench, not near him.
func _consider_grenade(dt: float) -> void:
	if grenades <= 0 or is_throwing or state == State.DEAD or bayonet_phase != BayonetPhase.NONE:
		return
	if not state in [State.PATROL, State.ALERT, State.ATTACK, State.ASSAULT, State.HOLD]:
		return
	if is_prone or is_pinned() or is_panicking():
		return # flat on the snow (or running for his life) he can't throw
	# GR3: in the trench fight only round a corner – at a Finn he knows is there but can't see
	# right now (a Finn in sight is shot), and never close by.
	var in_trench: bool = state == State.ASSAULT and has_broken_in()
	if in_trench and _can_see_target:
		return
	if data.kind == EnemyData.Kind.MG_GUNNER or _deployed or is_instance_valid(mg_gunner):
		return # the gun team has other work
	if _rng.randf() > data.grenade_chance_per_s * dt:
		return
	var aim: Vector3 = _grenade_aim_point()
	if aim == Vector3.INF:
		return
	var flat := Vector2(aim.x - global_position.x, aim.z - global_position.z).length()
	if flat < (data.grenade_trench_min_m if in_trench else data.grenade_range_min_m) or flat > data.grenade_range_max_m:
		return
	if _comrade_near(aim, data.grenade_comrade_clear_m):
		return
	var manager := get_tree().get_first_node_in_group("grenades") as GrenadeManager
	if manager == null:
		return
	# Where it will really go: his aim is not perfect (worse when the bullets fly close).
	var bunker: bool = _throw_angle != manager.lob_angle_deg
	var error: float = _rng.randf_range(data.grenade_aim_error_min_m, data.grenade_aim_error_max_m) \
			* (1.0 + suppression) * spread_multiplier * (0.4 if bunker else 1.0)
	var around: float = _rng.randf() * TAU
	var target: Vector3 = aim + Vector3(cos(around), 0.0, sin(around)) * error
	var origin: Vector3 = _grenade_release_point(target)
	var flight: Dictionary = manager.simulate(origin, manager.solve_throw(origin, target, _throw_angle), manager.fuse_max)
	var rest: Vector3 = flight.rest
	if rest.distance_to(global_position) < data.grenade_range_min_m * 0.8 or _comrade_near(rest, data.grenade_comrade_clear_m):
		return # it would bounce back to him, or fall among his own men
	if in_trench and (rest.y > TRENCH_FLOOR_BELOW or rest.distance_to(global_position) < data.grenade_trench_min_m * 0.75):
		return # GR3: from the trench it must come down IN the trench, round the corner – not on the edge or near him
	if not manager.reserve():
		return
	grenades -= 1
	_throw_target = target
	_throw_t = 0.0
	_throw_released = false
	is_throwing = true


## Where he wants the grenade: the Finn he saw a moment ago (in the bunker: its firing hole or
## back door), else where he heard a Finn's gun. INF = nobody to throw at.
func _grenade_aim_point() -> Vector3:
	var manager := get_tree().get_first_node_in_group("grenades") as GrenadeManager
	_throw_angle = manager.lob_angle_deg if manager else 40.0
	var now: float = _now()
	if _target != null and is_instance_valid(_target) and not _target.is_dead \
			and now - _seen_target_at <= data.grenade_seen_memory:
		if ArtilleryBarrage.is_in_bunker(_target):
			if global_position.z < BUNKER_SLIT_AIM.z - 1.5:
				if manager:
					_throw_angle = manager.bunker_angle_deg
				return BUNKER_SLIT_AIM
			if global_position.z > BUNKER_DOOR_AIM.z + 1.0:
				return BUNKER_DOOR_AIM
		return _target.global_position
	if now - _heard_at <= data.grenade_heard_memory:
		return _heard_pos - Vector3(0.0, 1.5, 0.0) # his gun was at his eyes: aim at his feet
	return Vector3.INF


## Where the grenade leaves his hand: above his right shoulder, arm stretched up and forward.
func _grenade_release_point(target: Vector3) -> Vector3:
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var dir: Vector3 = to.normalized() if to.length() > 0.01 else -global_basis.z
	var right: Vector3 = dir.cross(Vector3.UP)
	return global_position + Vector3.UP * 1.9 + right * 0.15 + dir * 0.25


## Any living comrade within `radius` of `point`?
func _comrade_near(point: Vector3, radius: float) -> bool:
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e and e != self and e.state != State.DEAD and e.global_position.distance_to(point) < radius:
			return true
	return false


## Host, every frame of the throw: stand, face the target, let go at `grenade_release_at`.
func _throw_step(delta: float) -> void:
	_stop()
	is_kneeling = false
	_face_towards(_throw_target, delta)
	_throw_t += delta
	if not _throw_released and _throw_t >= data.grenade_release_at:
		_throw_released = true
		grenades_thrown += 1
		var manager := get_tree().get_first_node_in_group("grenades") as GrenadeManager
		if manager:
			var origin: Vector3 = _grenade_release_point(_throw_target)
			manager.throw(origin, manager.solve_throw(origin, _throw_target, _throw_angle))
	if _throw_t >= data.grenade_windup:
		is_throwing = false
		_aim_time = 0.0 # has to aim his rifle again


## Host: the throw is cut short (killed, or the battle is over). Killed before letting go: the
## live grenade may fall at his feet (`grenade_drop_chance`).
func _end_throw(killed: bool) -> void:
	if not is_throwing:
		return
	is_throwing = false
	if _throw_released:
		return
	_throw_released = true
	var manager := get_tree().get_first_node_in_group("grenades") as GrenadeManager
	if manager == null:
		return
	if killed and _rng.randf() < data.grenade_drop_chance:
		manager.drop(global_position + Vector3.UP * 1.4)
	else:
		manager.cancel_reservation()


# ------------------------------------------------------------------ visuals (every computer)
func _set_state(value: State) -> void:
	state = value
	_state_time = 0.0
	if is_node_ready():
		_update_visuals()


func _set_prone(value: bool) -> void:
	if value == is_prone:
		return
	is_prone = value
	if is_node_ready():
		_update_visuals()


func _set_crouching(value: bool) -> void:
	if value == is_crouching:
		return
	is_crouching = value
	if is_node_ready():
		_update_visuals()


func _set_kneeling(value: bool) -> void:
	if value == is_kneeling:
		return
	is_kneeling = value
	if is_node_ready():
		_update_visuals()


func _process(_delta: float) -> void:
	debug_label.visible = show_debug_labels and state != State.DEAD
	if debug_label.visible:
		debug_label.text = "%s %s  %d hp%s%s" % [EnemyData.Kind.keys()[data.kind].substr(0, 3), State.keys()[state], int(health),
				"  sup %.2f" % suppression if suppression > 0.01 else "", "  PRONE" if is_prone else ""]


func _update_visuals() -> void:
	var capsule := collision.shape as CapsuleShape3D
	if state == State.DEAD:
		collision.set_deferred("disabled", true) # bullets and players pass through bodies
		return # HR3: the fall is a clip the SoldierVisual plays (see play_death)
	if is_prone:
		# Lying flat: the capsule lies along the body (head forward), eyes just above the snow.
		capsule.height = 1.7
		collision.rotation.x = PI / 2.0
		collision.position = Vector3(0.0, 0.3, -0.15)
		eyes.position = PRONE_EYES
		return
	collision.rotation.x = 0.0
	collision.position.z = 0.0
	eyes.position.z = -0.1
	# Kneeling / crouching (EC1) makes the soldier smaller (harder to hit) and lowers his eyes.
	var height: float = _upright_height()
	capsule.height = height
	collision.position.y = height / 2.0
	eyes.position.y = 1.05 if is_kneeling else (CROUCH_EYES if is_crouching else STAND_EYES)
	# The pose itself (kneeling, aiming, walking) is done by the SoldierVisual.
