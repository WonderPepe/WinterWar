extends Node
## MB4 balance check (not part of the game, not in tests.cfg – runs ~6 min per battle): plays the
## mobile battle with a "robot gunner" and counts what got past and how much he was hurt.
## The robot doesn't aim the Maxim: every KILL_EVERY seconds it kills the nearest Soviet that the
## gun can see (field of fire, ≤ RANGE m, clear line) – a DP-27 gunner first if he is not far. It doesn't play like a human – it only
## shows whether a change makes the battle harder, and by roughly how much.
## The gunner can't die (huge health) – the damage he took is counted instead (100 = dead).
## He ducks (and stops shooting) while the artillery warning / barrage is on, as a person would.
##   godot --headless --path . --script tools/run.gd -- tools/balance_mb4.gd -- --old --kill=1.6
##   --old = the MB2 numbers (waves 8…16, groups every 4 s, wait at the gate as in the campaign,
##   normal aim / damage); without it, the numbers in the files now.

const RANGE: float = 160.0
const TIME_SCALE: float = 3.0
var kill_every: float = 1.6
var old: bool = false
var game: Node
var _hurt: int = 0
var _hurt_wave: PackedInt32Array = [0, 0, 0, 0, 0, 0]
var _past_wave: PackedInt32Array = [0, 0, 0, 0, 0, 0]
var _kills: int = 0
var _hurt_art: int = 0 ## of which during the artillery warning / barrage
var _hits: int = 0 ## times hurt
var _closest: PackedFloat32Array = [999, 999, 999, 999, 999, 999]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--old":
			old = true
		elif a.begins_with("--kill="):
			kill_every = float(a.get_slice("=", 1))
	await get_tree().process_frame
	MobileBattle.active = true
	RunSave.active = false
	Settings.difficulty = 1
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(0.6).timeout
	var p := get_tree().get_first_node_in_group("players") as Player
	var sp := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	if old:
		_make_old(sp)
	var gun := _gun()
	if gun and p.get_mounted_gun() == null:
		gun.mount(p)
	p.max_health = 100000 # a big shell (110) must not end the run – damage is counted instead
	p.health = p.max_health
	Engine.time_scale = TIME_SCALE
	var t: float = 0.0
	var next_kill: float = 0.0
	var last_past: int = 0
	var clock: float = 0.0
	while not director.is_over() and clock < 900.0:
		await get_tree().physics_frame
		var dt: float = get_physics_process_delta_time()
		clock += dt
		t += dt
		var w: int = clampi(sp.wave_number, 0, 5)
		if p.health < p.max_health:
			_hits += 1
			var a0 := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
			if a0 and a0.phase != ArtilleryBarrage.Phase.IDLE:
				_hurt_art += p.max_health - p.health
			_hurt += p.max_health - p.health
			_hurt_wave[w] += p.max_health - p.health
			p.health = p.max_health
		if p.is_dead:
			print("ROBOT died (bayonet?) at %.0f s" % clock)
			break
		if director.got_past > last_past:
			_past_wave[w] += director.got_past - last_past
			last_past = director.got_past
		if gun:
			for n in get_tree().get_nodes_in_group("enemies"):
				var en := n as Enemy
				if en and en.state != Enemy.State.DEAD:
					_closest[w] = minf(_closest[w], en.global_position.distance_to(gun.global_position))
		var art := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
		var ducked: bool = art != null and art.phase != ArtilleryBarrage.Phase.IDLE # ducks for shells, like a person
		var touch := p.get_node_or_null("Touch") as TouchControls
		if touch:
			touch.crouch_on = ducked
		if ducked:
			continue
		if t >= next_kill:
			var e := _target(gun)
			if e:
				e.take_damage(500.0, p.get_peer_id(), e.global_position + Vector3.UP * 1.2, Vector3.UP)
				_kills += 1
				next_kill = t + kill_every
	Engine.time_scale = 1.0
	print("BALANCE %s kill every %.1f s: %s after %.0f s (wave %d) – got past %d (per wave %s), hurt %d in %d hits, %d of it in barrages (per wave %s), kills %d, closest Soviet per wave %s" % [
		"OLD" if old else "NEW", kill_every, "WON" if director.got_past < director.trench_limit and clock < 900.0 else "LOST/TIME",
		clock, sp.wave_number, director.got_past, _past_wave.slice(1), _hurt, _hits, _hurt_art, _hurt_wave.slice(1), _kills, Array(_closest.slice(1)).map(func(x): return snappedf(x, 1))])
	MobileBattle.active = false
	get_tree().quit()


func _gun() -> MountedGun:
	for g in get_tree().get_nodes_in_group("mounted_guns"):
		return g
	return null


## Nearest Soviet the gun can see.
func _target(gun: MountedGun) -> Enemy:
	var from: Vector3 = gun.global_position + Vector3.UP * 0.5
	var best: Enemy = null
	var best_d: float = RANGE
	var space := get_tree().root.get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.state == Enemy.State.DEAD:
			continue
		var to: Vector3 = e.global_position + Vector3.UP * 1.0
		var d: float = from.distance_to(to)
		if e.data.kind == EnemyData.Kind.MG_GUNNER:
			d *= 0.4 # a person goes for the machine gun first
		if d > best_d or not MobileBattle.in_field_of_fire(Vector2(to.x, to.z)):
			continue
		var q := PhysicsRayQueryParameters3D.create(from + (to - from).normalized() * 1.5, to, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		best = e
		best_d = d
	return best


## The MB2 numbers, set at run time (the files hold the MB4 ones).
func _make_old(sp: WaveSpawner) -> void:
	var counts := [[8, 0, 0], [10, 1, 0], [10, 1, 1], [12, 2, 1], [16, 2, 1]]
	var d: DifficultyData = load(MobileBattle.DATA)
	for i in 5:
		var w: WaveData = d.waves[i]
		w.riflemen = counts[i][0]
		w.officers = counts[i][1]
		w.mg_teams = counts[i][2]
	sp.time_between_groups = 4.0
	sp.group_size_min = 2
	sp.group_size_max = 3
	Enemy.spread_multiplier = 1.0
	Enemy.damage_multiplier = 1.0
	MobileBattle.assault_hold_scale = 1.0
