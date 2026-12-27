extends Node
## Test for T8, the SMK's front turret (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_t8.gd

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	await get_tree().process_frame
	run()


func wait_for(cond: Callable, limit: float) -> bool:
	var t: float = 0.0
	while t < limit:
		if cond.call():
			return true
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	return cond.call()


func run() -> void:
	Settings.difficulty = 1
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await seconds(0.5)
	(get_tree().get_first_node_in_group("wave_spawner") as Node).set_process(false)
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	p.global_position = Vector3(20, -1.3, 61)
	p.input.crouch_held = true
	Engine.time_scale = 4.0
	var spawner := get_tree().get_first_node_in_group("tank_spawner") as TankSpawner
	var smk: Tank = spawner.spawn_heavy_tank()
	var t2 := smk.get_node("Turret2") as SecondTurret
	check(t2 != null and t2._turret_mesh != null and t2._gun_mesh != null and t2._turret_mesh.top_level, "the front turret and its gun are moving parts now")
	check(t2.muzzle.global_position.distance_to(smk.global_transform * Vector3(-0.116, 1.96, -3.985)) < 0.02, "its muzzle is at the end of the barrel")
	# The barrels are open: looking into the muzzle, nothing until 25 cm deep (owner: "do not have shooting hole").
	for i in 2:
		await get_tree().process_frame # (the turret pictures take their places in the first frame)
	for gun: Array in [[smk._gun_mesh, smk.muzzle, "76 mm"], [t2._gun_mesh, t2.muzzle, "45 mm"]]:
		var mesh := (gun[0] as MeshInstance3D).mesh.generate_triangle_mesh()
		var into: Transform3D = (gun[0] as Node3D).global_transform.affine_inverse()
		var from: Vector3 = (gun[1] as Node3D).global_transform * Vector3(0.004, 0.003, -0.2) # (a little off the middle: not along a seam)
		var way: Vector3 = (gun[1] as Node3D).global_basis.z
		var hit: Dictionary = mesh.intersect_ray(into * from, (into.basis * way).normalized())
		var depth: float = ((gun[0] as Node3D).global_transform * (hit.position as Vector3)).distance_to(from) - 0.2 if not hit.is_empty() else -1.0
		check(depth > 0.25, "the %s barrel has a hole (%.2f m deep)" % [gun[2], depth])
	var config: SceneReplicationConfig = (smk.get_node("StateSync") as MultiplayerSynchronizer).replication_config
	var paths: Array[NodePath] = config.get_properties()
	check(paths.has(NodePath("Turret2:turret_yaw")) and paths.has(NodePath("Turret2:gun_pitch")) and paths[-1] == NodePath("Smoother:net_stamp"), "co-op: its two angles are synced, net_stamp stays last")

	# --- While driving: the machine gun fires, the 45 mm waits until the tank stands.
	smk._distance = smk._route_length - 45.0
	smk._next_halt = 1.0e9
	p.input.crouch_held = false
	p.global_position = Vector3(-6.0, 0.3, 54.0)
	await wait_for(func() -> bool: return t2.dt_rounds_fired > 5, 25.0)
	check(t2.dt_rounds_fired > 5 and smk.drive_speed > 0.5, "driving: its machine gun fires (%d rounds)" % t2.dt_rounds_fired)
	check(t2.shells_fired == 0, "driving: its 45 mm gun waits")
	# Parked on the mine, for the rest of the test.
	p.input.crouch_held = true
	p.global_position = Vector3(20, -1.3, 61)
	smk._distance = smk._route_length
	await wait_for(func() -> bool: return smk.track_broken, 4.0)
	check(smk.track_broken, "parked on the mine")
	var rounds: int = t2.dt_rounds_fired
	await seconds(1.5)
	check(smk.is_blinded() and t2.dt_rounds_fired == rounds, "dazed by the mine: it holds its fire too")
	await seconds(12.0)

	# --- Nobody in sight: it searches slowly on its own, not in step with the main turret.
	var low: float = INF
	var high: float = -INF
	var fastest: float = 0.0
	var last: float = t2.turret_yaw
	for i in 60 * 40:
		await get_tree().physics_frame
		low = minf(low, t2.turret_yaw)
		high = maxf(high, t2.turret_yaw)
		fastest = maxf(fastest, rad_to_deg(absf(t2.turret_yaw - last)) / get_physics_process_delta_time())
		last = t2.turret_yaw
	check(t2._target == null and rad_to_deg(high - low) > 60.0, "nobody in sight: searches left and right (%.0f° … %.0f°)" % [rad_to_deg(low), rad_to_deg(high)])
	check(fastest <= t2.idle_deg * 1.1, "...slowly (%.1f °/s)" % fastest)
	check(t2._turret_mesh.global_basis.is_equal_approx(t2.global_basis * t2._turret_offset.basis), "the picture turns with it")

	# --- A man in the trench: it turns to him by itself and fires both weapons.
	p.input.crouch_held = false
	smk.set("_blind_until", 0.0)
	for x: float in [7.5, 18.0, -12.0]:
		p.global_position = _in_trench(x)
		var dt0: int = t2.dt_rounds_fired
		var s0: int = t2.shells_fired
		t2._next_shell = 0.0
		fastest = 0.0
		last = t2.turret_yaw
		var t: float = 0.0
		while t < 40.0 and not (t2.dt_rounds_fired > dt0 and t2.shells_fired > s0):
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			fastest = maxf(fastest, rad_to_deg(absf(t2.turret_yaw - last)) / get_physics_process_delta_time())
			last = t2.turret_yaw
		check(t2.dt_rounds_fired > dt0 and t2.shells_fired > s0, "man in the trench at x %.0f: %d machine-gun rounds, %d shells after %.0f s (turret at %.0f°, gun %.0f°)" % [x, t2.dt_rounds_fired - dt0, t2.shells_fired - s0, t, rad_to_deg(t2.turret_yaw), rad_to_deg(t2.gun_pitch)])
		check(fastest <= t2.track_deg * 1.1, "...cranked round at most %.0f °/s (%.1f)" % [t2.track_deg, fastest])

	# --- Two guns: never at the same moment, and both take their time.
	var shots: Array[float] = []
	var seen: int = smk.shells_fired + t2.shells_fired
	var front0: int = t2.shells_fired
	var main0: int = smk.shells_fired
	var clock: float = 0.0
	while clock < 60.0:
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
		var n: int = smk.shells_fired + t2.shells_fired
		for i in n - seen:
			shots.append(clock)
		seen = n
	var gap: float = INF
	for i in range(1, shots.size()):
		gap = minf(gap, shots[i] - shots[i - 1])
	check(t2.shells_fired > front0 and smk.shells_fired > main0, "in one minute both guns fire (main %d, front %d)" % [smk.shells_fired - main0, t2.shells_fired - front0])
	check(gap >= smk.shell_gap_time - 0.05, "...never closer together than %.1f s (%.1f)" % [smk.shell_gap_time, gap])

	# --- It can't turn through the main turret: behind the tank you are safe from it.
	p.global_position = smk.global_transform * Vector3(1.0, 0.3, 14.0)
	await seconds(6.0)
	t2._next_shell = 0.0
	var before: int = t2.dt_rounds_fired
	var shells: int = t2.shells_fired
	await seconds(8.0)
	check(t2.dt_rounds_fired == before and t2.shells_fired == shells, "a man behind the tank: the front turret can't reach him")
	check(rad_to_deg(absf(t2.turret_yaw)) <= t2.turn_limit_deg + 0.1, "never turns past %.0f°" % t2.turn_limit_deg)
	for side: float in [-1.0, 1.0]:
		p.global_position = smk.global_transform * Vector3(side * 12.0, 0.3, -1.0)
		await seconds(24.0) # (hand-cranked: 170° take a while)
		check(signf(-t2.turret_yaw) == side and absf(rad_to_deg(t2.turret_yaw)) > 60.0, "a man at its side: turns there (%.0f°)" % rad_to_deg(t2.turret_yaw))

	# --- Fire on the armour blinds both turrets; a burning tank and the end of the battle silence it.
	smk.molotov_hit(Vector3(0, 1.5, -4.0))
	before = t2.dt_rounds_fired
	shells = t2.shells_fired
	await seconds(3.0)
	check(t2.dt_rounds_fired == before and t2.shells_fired == shells, "a bottle on the armour blinds the front turret too")
	await wait_for(func() -> bool: return t2.dt_rounds_fired > before, 20.0)
	check(t2.dt_rounds_fired > before, "...for a few seconds")
	smk.freeze()
	await seconds(0.3)
	before = t2.dt_rounds_fired
	await seconds(3.0)
	check(t2.dt_rounds_fired == before, "the battle is over: it stops")
	smk.set_physics_process(true)
	smk.ignite()
	await seconds(0.3)
	before = t2.dt_rounds_fired
	var yaw: float = t2.turret_yaw
	await seconds(4.0)
	check(t2.dt_rounds_fired == before and t2.turret_yaw == yaw, "a burning tank: silent, the turret stays where it was")

	Engine.time_scale = 1.0
	print("TEST T8 DONE: %d failure(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)



## The middle of the trench floor at `x` (see test_t7).
func _in_trench(x: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = (get_tree().get_first_node_in_group("terrain") as Node3D).get_world_3d().direct_space_state
	var first: float = -1.0
	var last_z: float = -1.0
	for i in 60:
		var z: float = 53.0 + i * 0.2
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 0.6, z), Vector3(x, -2.0, z), 1)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty() and hit.position.y < -1.2:
			if first < 0.0:
				first = z
			last_z = z
		elif first >= 0.0:
			break
	return Vector3(x, -1.3, (first + last_z) * 0.5)
