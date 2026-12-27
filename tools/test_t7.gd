extends Node
## Test for T7, the SMK heavy tank in battle 3 (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_t7.gd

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
	# --- Owner: battle 3 only, one SMK and one T-26, on every difficulty.
	for n in ["easy", "normal", "hard"]:
		var d: DifficultyData = load("res://resources/difficulty/%s.tres" % n)
		var heavy: Array[int] = []
		for w in d.waves:
			heavy.append(w.heavy_tanks)
		check(heavy == [0, 0, 1, 0, 0, 0, 0, 0, 0, 0] and d.waves[2].tanks == 1, "%s: one SMK + one T-26 in battle 3 only" % n)
	for w in (load("res://resources/battles/mobile_bunker.tres") as DifficultyData).waves:
		if w.heavy_tanks != 0 or w.tanks != 0:
			check(false, "no tanks in the mobile battle")
	check(WaveData.describe(6, 0, 0, 1, 1).ends_with("1 tank · 1 heavy tank"), "describe() names the heavy tank")

	Settings.difficulty = 1
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await seconds(0.5)
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	p.global_position = Vector3(20, -1.3, 61)
	p.input.crouch_held = true
	var spawner := get_tree().get_first_node_in_group("tank_spawner") as TankSpawner
	var waves: WaveSpawner = get_tree().get_first_node_in_group("wave_spawner")
	var terrain: TerrainGenerator = get_tree().get_first_node_in_group("terrain")
	var manager: MolotovManager = get_tree().get_first_node_in_group("molotovs")
	var hud: HUD = game.get_node("HUD")
	check((game.get_node("TankNodeSpawner") as MultiplayerSpawner).get_spawnable_scene_count() == 2, "co-op: both tanks can be sent to the guests")

	# --- Battle 3: first the T-26, then the SMK on the middle route (kept free for it).
	Engine.time_scale = 4.0
	waves.first_tank_delay = 2.0
	waves.tank_interval = 3.0
	waves.start_at_wave(3, 0.1)
	await wait_for(func() -> bool: return waves.wave_number == 3, 3.0)
	await seconds(0.3)
	check(waves.wave_tanks == 1 and waves.wave_heavy_tanks == 1 and waves.tanks_in_fight() == 2, "battle 3 brings a T-26 and an SMK")
	check(hud.tank_hint.text.contains("TWO bottles"), "the hint says the SMK needs two bottles")
	await wait_for(func() -> bool: return get_tree().get_nodes_in_group("tanks").size() == 1, 6.0)
	var t26: Tank = get_tree().get_nodes_in_group("tanks")[0]
	check(not t26.mine_at_end and t26.molotovs_needed == 1, "the first one is a T-26 (as before: one bottle, no mine)")
	await wait_for(func() -> bool: return get_tree().get_nodes_in_group("tanks").size() == 2, 6.0)
	var smk: Tank = null
	for t in get_tree().get_nodes_in_group("tanks"):
		if (t as Tank).mine_at_end:
			smk = t
	check(smk != null and smk.molotovs_needed == 2, "the second one is the SMK (two bottles)")
	var routes := spawner.get_routes()
	check(smk.route == routes[1] and t26.route != routes[1], "SMK on the middle route, the T-26 on another one")
	var kept_free: bool = true
	for i in 12:
		kept_free = kept_free and spawner._pick_route(routes) != 1
	check(kept_free, "no other tank takes the middle route")
	check(smk._turret_mesh != null and smk._gun_mesh != null and smk._turret_mesh.top_level, "turret and gun follow their pivots")
	var whole := smk.model.find_child("track_L", true, false) as MeshInstance3D
	var torn := smk.model.find_child("broken_track_L", true, false) as MeshInstance3D
	check(whole.visible and not torn.visible, "both tracks whole at first")
	t26.destroy()
	waves.set_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()

	# --- Driving: on the ground, nose in the direction it moves, running tracks, wide ruts.
	var worst_crab: float = 0.0
	var worst_gap: float = 0.0
	var last: Vector3 = smk.global_position
	var top_speed: float = 0.0
	smk._distance = 0.0
	var limit: float = 0.0
	var ran: bool = false
	var anim := smk.get_node("TrackAnimator") as TrackAnimator
	while smk.state != Tank.State.AT_TRENCH and limit < 200.0:
		await get_tree().physics_frame
		limit += get_physics_process_delta_time()
		var now: Vector3 = smk.global_position
		var step: Vector3 = now - last
		last = now
		if smk.drive_speed > 0.8 and step.length() < 1.0 and limit > 3.0:
			worst_crab = maxf(worst_crab, rad_to_deg((-smk.global_basis.z).angle_to(step.normalized())))
			worst_gap = maxf(worst_gap, absf(now.y - terrain.get_height(now.x, now.z)))
		top_speed = maxf(top_speed, smk.drive_speed)
		ran = ran or anim.is_moving()
	check(smk.state == Tank.State.AT_TRENCH, "reaches the trench (%.0f s)" % limit)
	check(top_speed <= 1.61, "slower than the T-26 (%.1f m/s)" % top_speed)
	check(worst_crab < 12.0, "never slides sideways (%.1f°)" % worst_crab)
	check(worst_gap < 0.5, "stays on the ground (%.2f m off at worst)" % worst_gap)
	check(ran, "the tracks run")
	var tracks: TankTracks = get_tree().get_first_node_in_group("tank_tracks")
	var wide: float = tracks.strip_transform(maxi(tracks._next - 2, 0)).basis.x.length()
	check(absf(wide - 1.36 / 1.02) < 0.02, "wider ruts in the snow (× %.2f)" % wide)

	# --- The mine: the left track breaks where a T-26 stops, and there it stays.
	var nose: Vector3 = smk.global_transform * Vector3(0, 0, -4.4)
	check(absf(nose.z - 51.3) < 0.6, "stops with its nose where a T-26 stops (z %.1f)" % nose.z)
	check(smk.track_broken and not whole.visible and torn.visible, "the mine broke the left track")
	check(torn.get_active_material(0) == anim.track_material(TrackAnimator.LEFT), "torn track looks like the track (snow, dirt)")
	var loose := smk.model.find_child("loose_track_L", true, false) as MeshInstance3D
	var gap: float = loose.global_position.y - smk._surface(loose.global_position)
	check(loose.visible and absf(gap) < 0.15 and loose.global_basis.z.y > 0.9 and absf(loose.global_basis.determinant() - 1.0) < 0.01, "a piece of track lies on the snow in front (%.2f m up)" % gap)
	check(loose.global_position.z > 50.0 and loose.global_position.z + 1.6 < 55.0, "...not in the trench (z %.1f)" % loose.global_position.z)
	var at: Vector3 = smk.global_position
	check(smk.is_blinded(), "the crew is dazed for a moment")
	await seconds(8.0)
	check(smk.global_position.distance_to(at) < 0.3, "it can't move any more")
	check(rad_to_deg(smk.rotation.z) > 0.8, "leans over (%.1f°)" % rad_to_deg(smk.rotation.z))

	# --- It keeps shooting: at a man in the trench straight ahead and off to the side.
	p.input.crouch_held = false
	for x: float in [7.5, 16.0, -12.0]:
		var spot: Vector3 = _in_trench(x)
		p.global_position = spot
		await seconds(0.3)
		var dt0: int = smk.dt_rounds_fired
		var s0: int = smk.shells_fired
		smk._next_gun_shot = 0.0
		var both: bool = await wait_for(func() -> bool: return smk.dt_rounds_fired > dt0 and smk.shells_fired > s0, 60.0)
		check(both, "shoots at a man in the trench at x %.0f (z %.1f, y %.1f): %d DT rounds, %d shells" % [x, spot.z, p.global_position.y, smk.dt_rounds_fired - dt0, smk.shells_fired - s0])

	# Crouching down in the trench hides you from it, as from a T-26 (it is higher, but further back).
	p.input.crouch_held = true
	await seconds(0.6)
	var hidden: bool = true
	for x: float in [7.0, 10.0, 16.0]:
		p.global_position = _in_trench(x)
		await seconds(0.3)
		hidden = hidden and not smk._can_see(p)
	check(hidden, "crouching against the trench's front wall = out of its sight")

	# --- Bullets and bottles elsewhere don't stop it; two on the engine deck do.
	smk.take_damage(1000.0, 1, Vector3.ZERO, Vector3.UP)
	check(smk.state == Tank.State.AT_TRENCH, "bullets do nothing")
	smk.turret_yaw = 0.0
	check(smk._lowest_gun_deg() == -14.0, "straight ahead the big gun can't be lowered into the front turret")
	smk.turret_yaw = 0.8
	check(smk._lowest_gun_deg() == -19.0, "...to the side it can")
	for local: Vector3 in [Vector3(0, 1.5, -4.0), Vector3(0, 3.1, 0.2), Vector3(1.5, 1.45, 2.0)]:
		smk.molotov_hit(local)
	check(smk.deck_hits == 0 and smk.state == Tank.State.AT_TRENCH and smk.is_blinded(), "bottles on the front, turret and fender only blind the crew")
	# Real throws from the edge of the trench: the bottle can reach the deck behind the high turret.
	p.global_position = Vector3(20, -1.3, 61)
	p.input.crouch_held = true
	var hits: int = await _throw_until(manager, smk, 1)
	check(hits == 1 and smk.deck_hits == 1, "a bottle thrown from the trench edge lands on the engine deck")
	check(smk.state == Tank.State.AT_TRENCH and smk.get_node_or_null("DeckSmoke") != null, "one bottle: the engine smokes, the tank fights on")
	await seconds(5.0)
	check(not smk.is_blinded() and smk.state == Tank.State.AT_TRENCH, "...and shoots again after a few seconds")
	hits = await _throw_until(manager, smk, 2)
	check(smk.state == Tank.State.BURNING and smk.deck_hits == 2, "the second bottle sets it on fire")
	var out: bool = await wait_for(func() -> bool: return smk.crew_bailed == 4, 10.0)
	check(out, "a crew of 4 climbs out")
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = smk.global_transform.affine_inverse() * (e as Node3D).global_position
		if absf(d.x) < 1.6 and absf(d.z) < 4.3 and (e as Enemy).state != Enemy.State.DEAD and d.y < 1.0:
			print("  (crewman still beside / inside the hull: %s)" % d)
	var wreck: bool = await wait_for(func() -> bool: return smk.is_destroyed(), 40.0)
	check(wreck and smk.is_in_group("tank_wrecks") and torn.visible and smk.get_node_or_null("WreckSmoke") != null, "burnt out: a smoking wreck with its broken track")
	check(smk.collision_layer & Tank.ARMOUR_LAYER != 0, "the wreck stops bullets (cover)")

	# --- Next battle: the middle route is open again for the T-26s; a second SMK would clear the old wreck.
	waves.start_at_wave(5, 0.1)
	waves.set_process(true)
	await wait_for(func() -> bool: return waves.wave_number == 5, 3.0)
	check(waves.wave_heavy_tanks == 0 and spawner.reserved_route == -1, "battle 5: no SMK, no reserved route")
	waves.set_process(false)
	var again: Tank = spawner.spawn_heavy_tank()
	await seconds(0.3)
	check(not is_instance_valid(smk) and again.route == routes[1], "retry of battle 3: the old SMK wreck makes room")
	# Joined late: the values are there before the tank is (no bang, but the picture is right).
	var late: Tank = load("res://scenes/enemies/soviet_smk.tscn").instantiate()
	late.track_broken = true
	late.deck_hits = 1
	game.get_node("Tanks").add_child(late)
	check((late.model.find_child("broken_track_L", true, false) as Node3D).visible and late.get_node_or_null("DeckSmoke") != null, "a guest who joins late sees the broken track and the smoke")

	Engine.time_scale = 1.0
	print("TEST T7 DONE: %d failure(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)


## The middle of the trench floor at `x` (measured with rays: the terrain itself is cut away wider than the trench).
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


## Throws bottles from the trench edge beside the tank, a little further each time, until `want` have hit the deck.
## Returns the deck hits.
func _throw_until(manager: MolotovManager, tank: Tank, want: int) -> int:
	var deck: Vector3 = tank.global_transform * Vector3(0, 2.0, 2.4)
	for x: float in [-10.0, 10.0]:
		var from := Vector3(tank.global_position.x + x, 0.6, 57.0)
		for up_deg: float in [40.0, 50.0, 30.0]:
			var flat := Vector3(deck.x - from.x, 0.0, deck.z - from.z)
			var dist: float = flat.length()
			var a: float = deg_to_rad(up_deg)
			var v2: float = 9.8 * dist * dist / (2.0 * cos(a) * cos(a) * (dist * tan(a) - (deck.y - from.y)))
			if v2 <= 0.0 or sqrt(v2) > 16.5: # (the strongest aimed throw is 16 m/s + 2.5 up)
				continue
			var n: int = manager.shatter_count
			manager.throw(from, flat.normalized() * cos(a) * sqrt(v2) + Vector3.UP * sin(a) * sqrt(v2), null)
			await wait_for(func() -> bool: return manager.shatter_count > n, 6.0)
			await get_tree().physics_frame
			print("  (thrown %.0f m at %.1f m/s, %.0f° up: deck hits %d)" % [dist, sqrt(v2), up_deg, tank.deck_hits])
			if tank.deck_hits >= want:
				return tank.deck_hits
	return tank.deck_hits
