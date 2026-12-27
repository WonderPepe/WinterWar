class_name ArtilleryBarrage
extends Node3D
## Soviet artillery preparation before some waves (WaveData.barrage).
##
## 1. WARNING: "ARTILLERY! GET DOWN INTO THE TRENCH!" for a few seconds.
## 2. FIRING: the recording plays (assets/audio/artillery/barrage.ogg) and a shell lands at
##    every bang in it (`shell_times`, found in the recording; louder bang = closer to you).
##    Anyone out in the open near a shell is hurt or killed; in the trench or the bunker you
##    are safe. Meanwhile the Soviets of the wave advance, but no closer than `hold_z`.
## 3. END: every officer blows his whistle and the attack goes on.
##
## The HOST decides everything (when, where shells land, who is hit); every computer shows the
## explosions and plays the sound (RPCs). Explosion visuals are pooled and made in code.

signal barrage_started
signal barrage_ended

enum Phase { IDLE, WARNING, FIRING }

@export var sound: AudioStream ## The barrage recording.
@export var shell_times: PackedFloat32Array = PackedFloat32Array() ## Seconds into the recording of each bang.
@export var shell_strengths: PackedFloat32Array = PackedFloat32Array() ## 0..1, how loud each bang is.
@export var warning_sound: AudioStream ## Distant guns firing: plays during the warning, before the first shell lands.
@export var close_sound: AudioStream ## A shell bursting close to you (played on that player's computer).
@export var close_sound_range_m: float = 28.0 ## Shells landing closer than this to you play `close_sound`.
@export var warning_time: float = 6.5 ## Seconds of "ARTILLERY!" before the first shell (the guns recording is ~5.9 s).
@export var blast_scale: float = 1.5 ## Barrage shells look this much bigger than the tank's shells.
@export var shake_range_m: float = 120.0 ## The ground shakes for players this close to a barrage shell.
@export var hold_z: float = 0.0 ## The Soviets come no closer than this while it lasts (trench front at z ≈ 52).
@export var zone_min: Vector2 = Vector2(-115.0, 16.0) ## Shells land inside this x/z area...
@export var zone_max: Vector2 = Vector2(115.0, 110.0)
@export var trench_rect: Rect2 = Rect2(-106.0, 50.0, 212.0, 22.0) ## ...but never inside the trench itself.
@export var kill_radius_m: float = 6.0 ## Out in the open, this close = dead.
@export var harm_radius_m: float = 35.0 ## Hurt up to this far.
@export var near_damage: float = 110.0 ## Damage just outside the kill radius (falls to ~10 at the edge).
@export var aimed_share: float = 0.55 ## Part of the shells aimed at people standing in the open.
@export var near_m: float = 10.0 ## The loudest bangs land this far from you (in the trench)...
@export var far_m: float = 55.0 ## ...the quietest ones this far.
@export var scorch_fade_time: float = 25.0 ## After the barrage the marks in the snow fade away.
@export var pool_size: int = 6 ## How many blasts can show at once (the air raid needs more: a stick of bombs lands within seconds).

## Synced by the RPCs: what the barrage is doing now (the HUD reads it).
var phase: Phase = Phase.IDLE
var shells_fired: int = 0

var _time: float = 0.0
var _next_shell: int = 0
var _length: float = 28.0
var _rng := RandomNumberGenerator.new()
var _audio: AudioStreamPlayer
var _warning_audio: AudioStreamPlayer
var _close_audio: AudioStreamPlayer
var _blasts: Array = [] # pooled [flash quad, light, earth, snow, smoke, plume]
var _next_blast: int = 0
const SCORCH_SIZE: float = 5.0 ## Metres across (before scaling).
const SCORCH_MAX_DROP: float = 0.6 ## Q2: ground lying lower than this under its edge = a drop, not a slope.
var _scorches: Array[MeshInstance3D] = []
var _next_scorch: int = 0
var _scorch_fade: float = -1.0
var _flash_time: Array[float] = []


func _ready() -> void:
	add_to_group("artillery")
	_rng.randomize()
	_audio = AudioStreamPlayer.new()
	_audio.name = "BarrageSound"
	_audio.bus = &"SFX"
	_audio.stream = sound
	add_child(_audio)
	_warning_audio = AudioStreamPlayer.new()
	_warning_audio.name = "WarningGuns"
	_warning_audio.bus = &"SFX"
	_warning_audio.stream = warning_sound
	add_child(_warning_audio)
	_close_audio = AudioStreamPlayer.new()
	_close_audio.name = "CloseBurst"
	_close_audio.bus = &"SFX"
	_close_audio.stream = close_sound
	add_child(_close_audio)
	if sound:
		_length = sound.get_length()
	_make_pool()
	# The hold line is shared by all soldiers (static) and outlives a match: a match that ended
	# (or was left) during a barrage must not leave it behind for the next one.
	Enemy.barrage_hold_z = INF
	if multiplayer.is_server():
		var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
		if spawner:
			spawner.wave_started.connect(_on_wave_started)


func _exit_tree() -> void:
	Enemy.barrage_hold_z = INF # the match is over or left: no hold line for the next one


func is_active() -> bool:
	return phase != Phase.IDLE


## Down in the trench or inside the bunker = safe from the shells, but only CROUCHING:
## standing up you are hit by the shrapnel flying over the trench edge.
## Inside the bunker room you are safe (standing or crouching) – but NOT while mounted on the
## Maxim: the gunner at the firing hole is hit by shells landing in front of the bunker. In the open trench you are covered only while CROUCHING:
## standing up you are hit by the shrapnel flying over the trench edge.
static func is_covered(p: Player) -> bool:
	if is_in_bunker(p):
		# The gunner at the firing hole is the exception: shells landing in front of the bunker
		# reach him through the hole (see _fire_shell). Anywhere else in the room is safe.
		# MB2: in the mobile battle the gunner can duck below the hole – then he is sheltered too.
		return p.get_mounted_gun() == null or (MobileBattle.active and p.is_crouching)
	return is_in_shelter(p) and p.is_crouching


## The bunker room dug into the slab (x ±2.5, z 57.25…61.75); its door is in the back wall (x ≈ 1.2).
static func is_in_bunker(p: Player) -> bool:
	return is_point_in_bunker(p.global_position)


## MC2: the same room test for any point (feet), e.g. a Soviet who came in by the back door.
static func is_point_in_bunker(pos: Vector3) -> bool:
	return pos.y < -0.5 and absf(pos.x) < 2.5 and pos.z > 57.25 and pos.z < 61.75


## Inside the trench or the bunker (crouching or not). L3: the communication trenches too.
static func is_in_shelter(p: Player) -> bool:
	var pos: Vector3 = p.global_position
	if pos.y >= -0.5:
		return false
	if pos.z > 48.0 and pos.z < 76.0 and absf(pos.x) < 108.0:
		return true
	return in_comm_trench_area(pos)


## L3: the earth strips of the two communication trenches (TerrainGenerator.extra_trench_areas).
const COMM_TRENCH_AREAS: Array[Rect2] = [Rect2(-47, 68, 14, 45.5), Rect2(33, 68, 14, 45.5)]


## L3: inside the strip of a communication trench (shells and bombs never land there).
static func in_comm_trench_area(pos: Vector3) -> bool:
	for r in COMM_TRENCH_AREAS:
		if r.has_point(Vector2(pos.x, pos.z)):
			return true
	return false


func _on_wave_started(number: int, _count: int) -> void:
	var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	if spawner and spawner.get_composition(number).barrage:
		start()


## Host: begin the warning (then the barrage itself).
func start() -> void:
	if not multiplayer.is_server() or is_active():
		return
	Enemy.barrage_hold_z = hold_z # the Soviets advance behind the shells, but not into them
	_time = 0.0
	_next_shell = 0
	begin_warning.rpc()


func _process(delta: float) -> void:
	_update_visuals(delta)
	if not multiplayer.is_server() or phase == Phase.IDLE:
		return
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	if director and director.is_over():
		_finish(false) # the battle ended: the guns fall silent, no whistles
		return
	_time += delta
	if phase == Phase.WARNING:
		if _time >= warning_time:
			_time = 0.0
			begin_firing.rpc()
		return
	while _next_shell < shell_times.size() and _time >= shell_times[_next_shell]:
		var s: float = shell_strengths[_next_shell] if _next_shell < shell_strengths.size() else 0.5
		_fire_shell(s)
		_next_shell += 1
	if _time >= _length:
		_finish(true)


## Host: the barrage is over. Officers whistle and the advance goes on.
func _finish(whistles: bool) -> void:
	Enemy.barrage_hold_z = INF
	end_barrage.rpc()
	if not whistles:
		return
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e and e.state != Enemy.State.DEAD and e.data.kind == EnemyData.Kind.OFFICER:
			e.signal_advance()


@rpc("authority", "call_local", "reliable")
func begin_warning() -> void:
	phase = Phase.WARNING
	shells_fired = 0
	if warning_sound:
		_warning_audio.play() # the guns open fire far away: time to get down
	barrage_started.emit()


@rpc("authority", "call_local", "reliable")
func begin_firing() -> void:
	phase = Phase.FIRING
	if sound:
		_audio.play()


@rpc("authority", "call_local", "reliable")
func end_barrage() -> void:
	phase = Phase.IDLE
	_audio.stop()
	_warning_audio.stop()
	_scorch_fade = scorch_fade_time
	barrage_ended.emit()


# ------------------------------------------------------------------ shells (host)
func _fire_shell(strength: float) -> void:
	var pos: Vector3 = _pick_landing(strength)
	var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
	if terrain:
		pos.y = terrain.get_height(pos.x, pos.z)
	# Who is hit: only people out in the open.
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p.is_dead or is_covered(p):
			continue
		# A gunner behind the bunker's front wall is only exposed to shells in FRONT of it.
		if is_in_bunker(p) and pos.z > p.global_position.z:
			continue
		var d: float = p.global_position.distance_to(pos)
		if d > harm_radius_m:
			continue
		var dmg: float = 500.0 if d <= kill_radius_m else lerpf(near_damage, 10.0, (d - kill_radius_m) / (harm_radius_m - kill_radius_m))
		p.take_damage(dmg, -1, pos, Vector3.UP)
		p.notify_hurt.rpc_id(p.get_peer_id(), pos)
	explode.rpc(pos, strength)


## Where the next shell lands: near someone standing in the open (sometimes), otherwise in
## front of or behind the trench, closer to the players for the louder bangs.
func _pick_landing(strength: float) -> Vector3:
	var exposed: Array[Player] = []
	var everyone: Array[Player] = []
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p.is_dead:
			continue
		everyone.append(p)
		if not is_covered(p):
			exposed.append(p)
	for attempt in 12:
		var pos: Vector3
		if not exposed.is_empty() and _rng.randf() < aimed_share:
			var p: Player = exposed[_rng.randi() % exposed.size()]
			pos = p.global_position + _flat_offset(_rng.randf_range(2.0, harm_radius_m))
		else:
			var centre: Vector3 = everyone[_rng.randi() % everyone.size()].global_position if not everyone.is_empty() else Vector3(0, 0, 60)
			var dist: float = lerpf(far_m, near_m, clampf(strength, 0.0, 1.0)) * _rng.randf_range(0.8, 1.25)
			pos = centre + _flat_offset(dist)
		pos.x = clampf(pos.x, zone_min.x, zone_max.x)
		pos.z = clampf(pos.z, zone_min.y, zone_max.y)
		if not trench_rect.has_point(Vector2(pos.x, pos.z)) and not in_comm_trench_area(pos):
			return pos
	return Vector3(_rng.randf_range(zone_min.x, zone_max.x), 0.0, _rng.randf_range(20.0, 44.0))


func _flat_offset(dist: float) -> Vector3:
	var a: float = _rng.randf() * TAU
	return Vector3(cos(a), 0.0, sin(a)) * dist


# ------------------------------------------------------------------ explosions (every computer)
## A shell lands: flash, earth and snow thrown up, a column of smoke, a dark mark in the snow,
## and the ground shakes under you.
@rpc("authority", "call_local", "reliable")
func explode(pos: Vector3, strength: float) -> void:
	shells_fired += 1
	show_explosion(pos, strength, blast_scale, shake_range_m)
	_scorch_fade = -1.0
	_play_close_burst(pos)


## Only the look of a shell landing (this computer). Also used by the tank's 45 mm shells
## (T1); outside a barrage their scorch marks fade away after `scorch_fade_time`.
## `height_mul` > 1 throws the earth and snow higher and keeps it in the air longer (air-raid bombs).
func show_explosion(pos: Vector3, strength: float, scale_mul: float = 1.0, shake_range: float = 90.0,
		height_mul: float = 1.0) -> void:
	var b: Array = _blasts[_next_blast]
	_next_blast = (_next_blast + 1) % _blasts.size()
	var size: float = lerpf(0.8, 1.3, strength) * scale_mul
	var flash := b[0] as MeshInstance3D
	flash.global_position = pos + Vector3.UP * 1.5
	flash.scale = Vector3.ONE * size
	flash.visible = true
	var light := b[1] as OmniLight3D
	light.global_position = pos + Vector3.UP * 2.0
	# MB4d (owner: "a grenade explosion is heavy on the phone"): no flash light in the mobile battle. A light
	# makes every lit thing around it be drawn again, and its first use prepared new shaders for the bunker,
	# the snow and the sandbags (cloud: a 1.4 s freeze at the first blast, +20 % per later blast near the bunker).
	light.visible = not MobileBattle.active
	_flash_time[_blasts.find(b)] = 0.18
	for i in [2, 3, 4, 5]:
		var p := b[i] as CPUParticles3D
		p.global_position = pos
		p.scale = Vector3.ONE * scale_mul # bigger clouds and clods for the barrage
		var base_speed: Vector2 = p.get_meta("base_speed")
		p.initial_velocity_min = base_speed.x * height_mul
		p.initial_velocity_max = base_speed.y * height_mul
		p.lifetime = float(p.get_meta("base_life")) * height_mul
		p.restart()
	var scorch := _scorches[_next_scorch]
	_next_scorch = (_next_scorch + 1) % _scorches.size()
	scorch.global_position = pos + Vector3.UP * 0.07
	scorch.rotation.y = randf() * TAU
	var wanted: float = size * randf_range(0.8, 1.2)
	var fits: float = _scorch_that_fits(pos, wanted)
	scorch.scale = Vector3.ONE * fits
	var sm := scorch.material_override as StandardMaterial3D
	sm.albedo_color.a = 0.75
	scorch.visible = fits >= wanted * 0.2 # (right on an edge: no mark at all)
	if phase == Phase.IDLE:
		_scorch_fade = scorch_fade_time
	# Shake the camera of the player on this computer: stronger the closer it landed.
	for node in get_tree().get_nodes_in_group("players"):
		var pl := node as Player
		if pl.is_local_player():
			var d: float = pl.global_position.distance_to(pos)
			pl.add_shake(clampf(1.0 - d / shake_range, 0.0, 1.0) * (0.5 + strength) * scale_mul)


## Q2: how big a scorch mark can be at `pos` without hanging over a drop (the open trench, a wall, a wreck): it is a
## flat sheet, and from inside the trench it covered the view like a brown lid. Rays straight down round the burst.
func _scorch_that_fits(pos: Vector3, wanted: float) -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for step: float in [1.0, 0.75, 0.5, 0.3]:
		var radius: float = SCORCH_SIZE * 0.5 * wanted * step * 0.8 # (the outer edge of the picture is see-through)
		var drop: bool = false
		for i in 12:
			var at: Vector3 = pos + Vector3(cos(TAU * i / 12.0), 0.0, sin(TAU * i / 12.0)) * radius
			var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * SCORCH_MAX_DROP, 1)
			if space.intersect_ray(query).is_empty():
				drop = true
				break
		if not drop:
			return wanted * step
	return 0.0


## A shell bursting close to the player on this computer: the loud explosion. The nearer, the louder.
func _play_close_burst(pos: Vector3) -> void:
	if close_sound == null:
		return
	for node in get_tree().get_nodes_in_group("players"):
		var pl := node as Player
		if pl.is_local_player():
			var d: float = pl.global_position.distance_to(pos)
			if d < close_sound_range_m:
				_close_audio.volume_db = lerpf(0.0, -14.0, d / close_sound_range_m)
				_close_audio.pitch_scale = _rng.randf_range(0.93, 1.07)
				_close_audio.play()


func _update_visuals(delta: float) -> void:
	for i in _blasts.size():
		if _flash_time[i] > 0.0:
			_flash_time[i] -= delta
			if _flash_time[i] <= 0.0:
				(_blasts[i][0] as Node3D).visible = false
				(_blasts[i][1] as Node3D).visible = false
	if _scorch_fade > 0.0:
		_scorch_fade -= delta
		var a: float = clampf(_scorch_fade / scorch_fade_time, 0.0, 1.0) * 0.75
		for s in _scorches:
			if s.visible:
				var m := s.material_override as StandardMaterial3D
				m.albedo_color.a = minf(m.albedo_color.a, a)
				if a <= 0.0:
					s.visible = false


func _make_pool() -> void:
	var soft: Texture2D = ImpactEffects.make_soft_texture()
	for i in pool_size:
		var flash := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(10.0, 10.0)
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fm.albedo_color = Color(1.0, 0.72, 0.35, 0.95)
		fm.albedo_texture = soft
		q.material = fm
		flash.mesh = q
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.visible = false
		add_child(flash)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.7, 0.4)
		light.light_energy = 4.0
		light.omni_range = 30.0
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		# Frozen earth: dark clods thrown high, falling back fast.
		var earth := _burst(40, 1.8, Vector2(9.0, 19.0), 24.0, Vector3(0, -9.8, 0), 0.7, Color(0.16, 0.12, 0.09, 1.0), soft)
		# The dark fountain of earth and snow right above the hit.
		var plume := _burst(18, 2.4, Vector2(6.0, 13.0), 14.0, Vector3(0, -5.0, 0), 3.2, Color(0.24, 0.2, 0.17, 0.9), soft)
		plume.damping_min = 1.5
		plume.damping_max = 3.0
		# Snow: a big pale cloud thrown up and hanging in the air.
		var snow := _burst(30, 3.0, Vector2(3.0, 9.0), 55.0, Vector3(0.4, -1.5, 0.2), 4.0, Color(0.76, 0.8, 0.88, 0.85), soft)
		snow.damping_min = 2.0
		snow.damping_max = 3.5
		# Smoke: a dark grey column that rises and drifts away with the wind.
		# (Q1: the speeds are far apart, so the puffs stretch into a column although they all start together.)
		var smoke := _burst(12, 8.0, Vector2(0.6, 5.0), 18.0, Vector3(0.7, 0.7, 0.3), 7.0, Color(0.3, 0.29, 0.28, 0.6), soft)
		var grow := Curve.new()
		grow.add_point(Vector2(0.0, 0.4))
		grow.add_point(Vector2(1.0, 1.0))
		smoke.scale_amount_curve = grow
		for p in [earth, plume, snow, smoke]:
			ImpactEffects.web_fallback(p)
			add_child(p)
		_blasts.append([flash, light, earth, snow, smoke, plume])
		_flash_time.append(0.0)
	# Dark marks in the snow where the shells landed.
	var mark := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.12, 0.1, 0.08, 1.0))
	g.set_color(1, Color(0.2, 0.18, 0.15, 0.0))
	g.add_point(0.45, Color(0.16, 0.13, 0.1, 0.85))
	mark.gradient = g
	mark.fill = GradientTexture2D.FILL_RADIAL
	mark.fill_from = Vector2(0.5, 0.5)
	mark.fill_to = Vector2(0.5, 0.0)
	mark.width = 64
	mark.height = 64
	for i in 30:
		var s := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(SCORCH_SIZE, SCORCH_SIZE)
		s.mesh = pm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = mark
		m.albedo_color = Color(1, 1, 1, 0.75)
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visible = false
		add_child(s)
		_scorches.append(s)


## MB4d / FG2: draw one blast (flash, its light – not in the mobile battle –, clouds, scorch) at `pos` during the
## shader warm-up, so the first real shell / bomb / grenade doesn't stall while the browser prepares it…
func warm_up_blast(pos: Vector3, light: bool = true) -> void:
	var b: Array = _blasts[0]
	(b[1] as OmniLight3D).global_position = pos + Vector3.UP * 2.0
	(b[1] as OmniLight3D).visible = light and not MobileBattle.active
	(b[0] as MeshInstance3D).global_position = pos
	(b[0] as MeshInstance3D).visible = true
	_scorches[0].global_position = pos
	_scorches[0].visible = true
	for i in [2, 3, 4, 5]:
		var p := b[i] as CPUParticles3D
		p.global_position = pos
		p.restart()


## …and take it away again (nothing left hanging in front of the gunner when the battle starts).
func clear_warm_up() -> void:
	var b: Array = _blasts[0]
	(b[0] as MeshInstance3D).visible = false
	(b[1] as OmniLight3D).visible = false
	_scorches[0].visible = false
	for i in [2, 3, 4, 5]:
		clear_particles(b[i] as CPUParticles3D)


## WU2 (owner: "unrealistic smog with a hard line in the first 5 s"): restart() + emitting = false did NOT take
## away the puffs already in the air – the warm-up's 8 m smoke column hung in front of you for ~7 s. Changing
## `amount` makes Godot build the particle list anew, which really empties it.
static func clear_particles(p: CPUParticles3D) -> void:
	p.emitting = false
	var n: int = p.amount
	p.amount = n + 1
	p.amount = n


func _burst(amount: int, lifetime: float, speed: Vector2, spread: float, gravity: Vector3, size: float,
		color: Color, tex: Texture2D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = maxi(4, amount / 2) if MobileBattle.active else amount # MB4d: half the clods / cloud puffs on a phone
	p.lifetime = lifetime
	p.set_meta("base_speed", speed) # show_explosion scales these for taller plumes
	p.set_meta("base_life", lifetime)
	p.explosiveness = 1.0 # Q1: never less in a one-shot effect – late starters show up again at the spot when it ends
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = gravity
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
