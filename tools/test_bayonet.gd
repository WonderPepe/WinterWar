extends Node
## Test for MC2 "the Soviet bayonet charge" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_bayonet.gd
## Riflemen (never officers / MG crews) charge a close Finn in sight, pull the rifle back, thrust;
## a thrust that reaches runs him through: pinned, no moving / firing / bandaging, the health runs
## out over ~3 s and killing the Soviet doesn't save him. Stepping back, a shot or a rifle-butt
## blow during the charge stops it. No thrust up / down a 1 m step, through a wall or through the
## bunker's firing slit; never two at one Finn; god mode protects; the new values are synced.

var fails := 0
var game: Node
var p: Player
var terrain: TerrainGenerator
const SPOT := Vector3(-30.0, 0.0, 30.0) # open snow in front of the trench


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(k: int) -> void:
	for i in k:
		await get_tree().physics_frame


func ground(x: float, z: float) -> float:
	return terrain.get_height(x, z)


func spawn(at: Vector3, kind: String = "rifleman") -> Enemy:
	var e: Enemy = load("res://scenes/enemies/soviet_%s.tscn" % kind).instantiate()
	e.position = Vector3(at.x, ground(at.x, at.z) + 0.05, at.z)
	e.attack_point = e.position
	e.rotation.y = 0.0 # facing -z
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.set_process(false)
	return e


## Host: `seconds` of his AI, in physics steps (his own clock too). The player keeps moving.
func think(e: Enemy, seconds: float) -> void:
	var dt: float = 1.0 / 60.0
	for i in int(roundf(seconds / dt)):
		if not is_instance_valid(e) or e.state == Enemy.State.DEAD:
			await get_tree().physics_frame
			continue
		e._clock += dt
		e._can_see_target = true # (his senses are tested elsewhere: he sees the Finn)
		e._think(dt)
		await get_tree().physics_frame


func place_player(at: Vector3) -> void:
	p.respawn(Transform3D(Basis.IDENTITY, Vector3(at.x, ground(at.x, at.z) + 0.05, at.z)))
	p.input.move_dir = Vector2.ZERO
	await frames(3)


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await frames(2)


func run() -> void:
	Settings.difficulty = 1
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(0.5).timeout
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false) # (no keyboard: the test sets the input values)
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	for n in ["AirRaid", "ArtilleryBarrage"]:
		var node := game.find_child(n, true, false)
		if node:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	terrain = get_tree().get_first_node_in_group("terrain")
	await clear_enemies()

	# --- Synced values ---
	var rifleman: Node = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	var cfg: SceneReplicationConfig = (rifleman.get_node("StateSync") as MultiplayerSynchronizer).replication_config
	var props: Array = cfg.get_properties()
	check(props.has(NodePath(".:bayonet_phase")) and props[props.size() - 1] == NodePath("Smoother:net_stamp"),
			"Soviet StateSync sends bayonet_phase (net_stamp stays last)")
	rifleman.free()
	var pcfg: SceneReplicationConfig = (p.get_node("StateSync") as MultiplayerSynchronizer).replication_config
	var pprops: Array = pcfg.get_properties()
	check(pprops.has(NodePath(".:is_bayoneted")) and pprops[pprops.size() - 1] == NodePath("Smoother:net_stamp"),
			"Player StateSync sends is_bayoneted (net_stamp stays last)")

	# --- Who may charge ---
	await place_player(SPOT)
	var e: Enemy = spawn(SPOT + Vector3(0, 0, -5.0))
	await frames(2)
	check(e.can_bayonet(p), "a Finn 5 m away can be charged (start ≤ %.0f m)" % e.data.bayonet_start_m)
	e.global_position.z = SPOT.z - 9.0
	check(not e.can_bayonet(p), "…9 m away: no")
	e.global_position = p.global_position + Vector3(0, -1.0, -3.0)
	check(not e.can_bayonet(p), "…1 m above him (up out of the trench): no")
	e.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z - 5.0) + 0.05, SPOT.z - 5.0)
	var e2: Enemy = spawn(SPOT + Vector3(1.5, 0, -5.0))
	e.start_bayonet(p)
	check(not e2.can_bayonet(p), "never two at one Finn")
	e._end_bayonet()
	# The AI's choice: riflemen only, in the fight (here: holding the trench), a Finn in sight.
	for x in [e, e2]:
		x.data = x.data.duplicate()
		x.data.bayonet_chance_per_s = 1000.0
		x._bayonet_next = 0.0
	e.state = Enemy.State.HOLD
	e._target = p
	e._can_see_target = true
	e._consider_bayonet(0.2)
	check(e.bayonet_phase == Enemy.BayonetPhase.CHARGE and e.bayonet_target == p, "a rifleman holding the trench charges a Finn in sight")
	e._end_bayonet()
	e.state = Enemy.State.PATROL
	e._bayonet_next = 0.0
	e._consider_bayonet(0.2)
	check(e.bayonet_phase == Enemy.BayonetPhase.NONE, "…but not while still out on patrol")
	await clear_enemies()
	for kind in ["officer", "mg_gunner"]:
		var o: Enemy = spawn(SPOT + Vector3(0, 0, -4.0), kind)
		await frames(2)
		o.data = o.data.duplicate()
		o.data.bayonet_chance_per_s = 1000.0
		o.state = Enemy.State.HOLD
		o._target = p
		o._can_see_target = true
		o._consider_bayonet(0.2)
		check(o.bayonet_phase == Enemy.BayonetPhase.NONE, "%s never charges" % kind)
		o.queue_free()
	await frames(2)

	# --- A charge that lands: pinned, dying slowly, no escape ---
	await place_player(SPOT)
	p.weapons.current_slot = 0
	await get_tree().create_timer(1.6).timeout # gun raised
	e = spawn(SPOT + Vector3(0, 0, -5.0))
	await frames(2)
	e.start_bayonet(p)
	var saw_windup: bool = false
	for i in 120:
		await think(e, 1.0 / 60.0)
		if e.bayonet_phase == Enemy.BayonetPhase.WINDUP:
			saw_windup = true
		if e.bayonet_phase == Enemy.BayonetPhase.PIN:
			break
	check(saw_windup, "he stops and pulls the rifle back first (the warning)")
	check(e.bayonet_phase == Enemy.BayonetPhase.PIN and p.is_bayoneted and e.bayonet_hits == 1, "the thrust runs the Finn through")
	check(p.health < p.max_health and not p.is_dead, "hurt, not dead yet (%d)" % p.health)
	var pinned_at: Vector3 = p.global_position
	p.input.move_dir = Vector2(0, 1) # tries to back away
	p.input.request_bandage()
	await frames(30)
	check(p.global_position.distance_to(pinned_at) < 0.05, "he can't move away")
	check(not p.is_bandaging, "…nor put on a bandage")
	check(not p.weapons._can_fire_now() and not p.melee.can_swing(), "…nor shoot or swing the rifle butt")
	p.input.move_dir = Vector2.ZERO
	# Kill the Soviet: the Finn still dies (no escape).
	e.take_damage(500.0, 1, e.global_position + Vector3.UP, Vector3.FORWARD)
	check(e.state == Enemy.State.DEAD, "the Soviet is killed meanwhile…")
	var t0: int = Time.get_ticks_msec()
	await get_tree().create_timer(1.0).timeout
	check(p.is_bayoneted and not p.is_dead, "…the Finn is still dying (%d)" % p.health)
	var died: bool = false
	for i in 300:
		await frames(1)
		if p.is_dead:
			died = true
			break
	var took: float = (Time.get_ticks_msec() - t0) / 1000.0 + 0.0
	check(died and not p.is_bayoneted, "…and dies – no escape")
	check(took > 3.0 and took < 5.6, "slowly: ~%.1f s after the kill (MC4: 5 s from the stab)" % took)
	await clear_enemies()

	# --- Stepping back during the wind-up: a miss ---
	await place_player(SPOT)
	e = spawn(SPOT + Vector3(0, 0, -4.0))
	await frames(2)
	e.start_bayonet(p)
	for i in 120:
		await think(e, 1.0 / 60.0)
		if e.bayonet_phase == Enemy.BayonetPhase.WINDUP:
			break
	p.global_position += Vector3(0, 0, 1.6) # jumps back out of reach
	await think(e, e.data.bayonet_windup_time + e.data.bayonet_thrust_time + 0.05)
	check(not p.is_bayoneted and e.bayonet_phase == Enemy.BayonetPhase.RECOVER, "stepped back during the wind-up: he misses")
	await think(e, e.data.bayonet_recover_time + 0.1)
	check(e.bayonet_phase == Enemy.BayonetPhase.NONE, "…pulls back, then the charge is over")
	await clear_enemies()

	# --- A shot or a rifle-butt blow stops the charge ---
	await place_player(SPOT)
	e = spawn(SPOT + Vector3(0, 0, -5.0))
	await frames(2)
	e.start_bayonet(p)
	await think(e, 0.2)
	e.take_damage(30.0, 1, e.global_position + Vector3.UP * 1.2, Vector3.BACK)
	check(e.bayonet_phase == Enemy.BayonetPhase.NONE and not p.is_bayoneted, "shot while charging: the charge stops")
	await clear_enemies()
	e = spawn(SPOT + Vector3(0, 0, -4.0))
	await frames(2)
	e.start_bayonet(p)
	for i in 120:
		await think(e, 1.0 / 60.0)
		if e.bayonet_phase == Enemy.BayonetPhase.WINDUP:
			break
	e.take_damage(35.0, 1, e.global_position + Vector3.UP * 1.4, Vector3.BACK, Enemy.DamageCause.MELEE)
	await think(e, 0.6)
	check(e.bayonet_phase == Enemy.BayonetPhase.NONE and not p.is_bayoneted, "a rifle-butt blow during the wind-up: no thrust")
	await clear_enemies()
	e = spawn(SPOT + Vector3(0, 0, -4.0))
	await frames(2)
	e.start_bayonet(p)
	for i in 120:
		await think(e, 1.0 / 60.0)
		if e.bayonet_phase == Enemy.BayonetPhase.WINDUP:
			break
	e.take_damage(30.0, 1, e.global_position + Vector3.UP * 1.2, Vector3.BACK, Enemy.DamageCause.KNIFE)
	await think(e, 0.6)
	check(e.bayonet_phase == Enemy.BayonetPhase.NONE and not p.is_bayoneted, "MC3: a puukko stab during the wind-up: no thrust")
	await clear_enemies()

	# --- Where the bayonet can't reach ---
	await place_player(SPOT)
	e = spawn(SPOT + Vector3(0, 0, -1.6))
	e.rotation.y = PI # facing the Finn (+z)
	await frames(2)
	check(e.bayonet_reaches(p), "1.6 m in front: reaches")
	e.global_position.z = SPOT.z - 2.5
	check(not e.bayonet_reaches(p), "2.5 m: out of reach")
	e.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z - 1.5) + 1.05, SPOT.z - 1.5)
	check(not e.bayonet_reaches(p), "1 m higher than the Finn: no (down from the edge)")
	e.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z + 1.5) + 0.05, SPOT.z + 1.5)
	check(not e.bayonet_reaches(p), "Finn behind his back: no")
	e.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z - 1.6) + 0.05, SPOT.z - 1.6)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	game.add_child(wall)
	wall.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z) + 1.0, SPOT.z - 0.8)
	await frames(3)
	check(not e.bayonet_reaches(p), "a wall between: no")
	wall.queue_free()
	await clear_enemies()
	# The bunker: a Finn at the Maxim, a Soviet right outside the firing slit.
	var gun: MountedGun = get_tree().get_first_node_in_group("mounted_guns")
	p.respawn(Transform3D(Basis.IDENTITY, gun.seat.global_position))
	await frames(3)
	e = spawn(Vector3(gun.global_position.x, 0.0, gun.global_position.z - 1.6))
	e.rotation.y = PI # facing the bunker (+z)
	await frames(2)
	check(ArtilleryBarrage.is_in_bunker(p) and not e.bayonet_reaches(p), "never through the bunker's firing slit")
	await clear_enemies()

	# --- In the game: a Soviet in the trench fight charges a Finn down the trench ---
	p.respawn(Transform3D(Basis.IDENTITY, Vector3(-71.0, -1.4, 59.6)))
	p.input.look_yaw = -PI / 2.0
	await frames(3)
	e = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = Vector3(-64.0, -1.3, 60.2) # 7 m along a straight stretch of the trench
	e.attack_point = e.position
	game.get_node("Enemies").add_child(e, true)
	e.grenades = 0
	e.data = e.data.duplicate()
	e.data.damage = 0.0 # (his bullets don't count here)
	e.data.bayonet_chance_per_s = 3.0
	e.state = Enemy.State.ASSAULT
	var charged: bool = false
	for i in 900: # up to 15 s
		await get_tree().physics_frame
		if e.bayonet_phase != Enemy.BayonetPhase.NONE:
			charged = true
		if p.is_bayoneted or p.is_dead:
			break
	check(charged, "in the trench fight he charges with the bayonet (on his own)")
	check(p.is_bayoneted or p.is_dead, "…along the trench and runs the Finn through")
	e.queue_free()
	await frames(400) # (the Finn dies and is not respawned by this test – the next part respawns him)

	# --- God mode ---
	await place_player(SPOT)
	p.god_mode = true
	e = spawn(SPOT + Vector3(0, 0, -1.5))
	await frames(2)
	check(not p.start_bayoneted(e) and not p.is_bayoneted, "god mode: the bayonet doesn't go in")
	p.god_mode = false
	await clear_enemies()

	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
