extends Node
## Automated test for MB2: the mobile battle (MobileBattle.active).
## Switch off: the campaign as before. Switch on: 5 waves, 12 alive, physics 30/s, no air raid,
## spawns + attack points inside the Maxim's field of fire, the Soviets stay in it on the way to
## the gate, the player starts on the gun, a Soviet in the trench = got past (removed), 5 got past
## = defeat, the gunner's death = defeat, a held wave = no reset / no day screen, 5 waves = victory,
## crouch on the gun (no fire, safe from shells, a grenade ≤ 30), THROW BACK from the gun and back on it.

var fails := 0
var game: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame


func new_game() -> void:
	if game:
		game.queue_free()
		await frames(5)
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(0.6).timeout


func player() -> Player:
	return get_tree().get_first_node_in_group("players") as Player


func director() -> MatchDirector:
	return get_tree().get_first_node_in_group("match_director") as MatchDirector


func spawner() -> WaveSpawner:
	return get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner


func gun() -> MountedGun:
	var g: MountedGun = null
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		g = node as MountedGun
	return g


func run() -> void:
	Settings.difficulty = 1
	RunSave.active = false
	var physics_before: int = Engine.physics_ticks_per_second
	# --- Switch off: the campaign ---
	MobileBattle.active = false
	await new_game()
	check(game.get_node_or_null("MobileBattle") == null, "switch off: no MobileBattle")
	check(director().waves_to_win == 10 and director().trench_limit == 6, "switch off: the campaign's 10 battles / trench limit 6")
	check(not player().has_node("Touch"), "switch off: no touch controls")
	var spawn0 := (get_tree().get_nodes_in_group("enemy_spawn")[0] as Node3D).global_position
	check(absf(spawn0.x + 100.0) < 0.1, "switch off: the level's spawn points as they are")
	# --- Switch on: the mobile battle ---
	MobileBattle.active = true
	await new_game()
	check(game.get_node_or_null("MobileBattle") is MobileBattle, "switch on: MobileBattle made")
	check(director().waves_to_win == 5 and director().trench_limit == 5, "5 waves, 5 got past = lost")
	check(spawner().max_alive == MobileBattle.MAX_ALIVE and Engine.physics_ticks_per_second == MobileBattle.PHYSICS_TICKS, "12 alive, physics 30/s")
	var raid := get_tree().get_first_node_in_group("air_raid") as AirRaid
	check(raid == null or raid.raid_waves.is_empty(), "no air raid")
	var all_in: bool = true
	for m in get_tree().get_nodes_in_group("enemy_spawn") + get_tree().get_nodes_in_group("attack_point"):
		var pos: Vector3 = (m as Node3D).global_position
		if not MobileBattle.in_field_of_fire(Vector2(pos.x, pos.z)):
			all_in = false
	check(all_in, "spawn points + attack points inside the field of fire")
	await frames(10)
	var p := player()
	check(p.get_mounted_gun() == gun(), "the player starts on the Maxim")
	check(p.has_node("Touch") and p.has_node("Gyro"), "touch controls + gyro")
	var touch := p.get_node("Touch") as TouchControls
	p.god_mode = true
	# --- The Soviets stay in the field of fire on the way to the gate ---
	Engine.time_scale = 4.0
	spawner().start_at_wave(1, 0.1)
	var worst_out: float = 0.0
	var seen: int = 0
	var t: float = 0.0
	while t < 22.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Enemy
			if e == null or e.state == Enemy.State.DEAD or e.global_position.z > MobileBattle.GATE_Z:
				continue
			seen += 1
			var rel: Vector2 = Vector2(e.global_position.x, e.global_position.z) - MobileBattle.GUN_XZ
			var out: float = absf(rel.x) - (-rel.y) * tan(deg_to_rad(MobileBattle.HALF_ANGLE_DEG))
			worst_out = maxf(worst_out, out)
	Engine.time_scale = 1.0
	check(seen > 0 and worst_out < 3.0, "Soviets stay inside the field of fire before the gate (worst %.1f m outside)" % worst_out)
	# --- Got past ---
	var e1: Enemy = null
	for node in get_tree().get_nodes_in_group("enemies"):
		if (node as Enemy).state != Enemy.State.DEAD:
			e1 = node
			break
	if e1:
		var alive_before: int = spawner().alive_count
		e1.global_position = Vector3(12.0, -1.4, 62.0) # down in the trench beside the bunker
		await get_tree().create_timer(0.6).timeout
		check(director().got_past == 1 and not is_instance_valid(e1) or (is_instance_valid(e1) and e1.is_queued_for_deletion()), "a Soviet in the trench = got past 1, removed")
		check(spawner().alive_count == alive_before - 1, "…and no longer counted as alive")
		check(not director().is_over(), "1 got past: still fighting")
	else:
		check(false, "a Soviet to test with")
	# --- Crouch on the gun ---
	touch.crouch_on = true
	await frames(6)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(p.is_crouching and p.get_mounted_gun() == gun(), "CROUCH: ducked, still on the gun")
	check(not p.weapons._can_fire_now(), "ducked: the gun can't fire")
	check(ArtilleryBarrage.is_covered(p), "ducked: sheltered from shells")
	# a grenade in the bunker next to the ducked gunner
	var manager := get_tree().get_first_node_in_group("grenades") as GrenadeManager
	p.god_mode = false
	p.health = p.max_health
	var near: Vector3 = p.global_position + Vector3(1.0, 0.05, 0.8) # on the bunker floor beside him
	var full: float = manager.blast_damage(p.global_position.distance_to(near))
	manager._explode({"id": 9001, "path": PackedVector3Array([near]), "thrower": -1})
	await frames(2)
	check(full > MobileBattle.GRENADE_DUCKED_DAMAGE and p.health >= p.max_health - MobileBattle.GRENADE_DUCKED_DAMAGE and p.health < p.max_health and not p.is_dead,
		"ducked: a grenade beside him hurts at most 30 (health %d; standing it would be %.0f)" % [p.health, full])
	touch.crouch_on = false
	await frames(4)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(not p.is_crouching and p.weapons._can_fire_now() and not ArtilleryBarrage.is_covered(p), "CROUCH off: up on the gun – fires, not sheltered")
	p.god_mode = true
	# --- THROW BACK from the gun ---
	var gid: int = manager.throw(p.global_position + Vector3(0.5, 0.05, -0.4), Vector3.ZERO, -1, false, 3.5)
	await frames(3)
	check(touch.throw_button.visible, "a live grenade in reach → THROW BACK shows")
	touch._finger_down(1, touch.throw_button.centre())
	touch._finger_up(1)
	await get_tree().create_timer(0.3).timeout
	check(p.grab.is_busy() and p.get_mounted_gun() == null, "THROW BACK: off the gun, the grenade in his hand")
	await get_tree().create_timer(3.0).timeout
	check(not p.grab.is_busy() and p.get_mounted_gun() == gun(), "…thrown, and back on the gun")
	check(not touch.throw_button.visible, "no grenade in reach → THROW BACK hidden")
	# --- A held wave: no day screen, no move back ---
	var seat: Vector3 = p.global_position
	director()._on_wave_cleared(1)
	await get_tree().create_timer(MatchDirector.new().reset_players_delay + 0.5).timeout
	var hud := get_tree().get_first_node_in_group("hud")
	var day := get_tree().get_first_node_in_group("day_screen") as DayScreen
	check(p.global_position.distance_to(seat) < 0.5 and p.get_mounted_gun() == gun(), "wave held: the gunner stays on his gun")
	check(day == null or not day.is_open, "wave held: no day screen")
	# --- 5 got past = the line is broken ---
	director().got_past = 4
	var e2: Enemy = null
	for k in 40:
		for node in get_tree().get_nodes_in_group("enemies"):
			if (node as Enemy).state != Enemy.State.DEAD:
				e2 = node
		if e2:
			break
		await get_tree().create_timer(0.25).timeout
	if e2:
		e2.global_position = Vector3(-12.0, -1.4, 62.0)
		await get_tree().create_timer(0.6).timeout
		check(director().is_over() and director().result == MatchDirector.Result.DEFEAT, "5 got past → the line is broken (defeat)")
	else:
		check(false, "a Soviet for the 5th")
	# --- The gunner's death = defeat ---
	await new_game()
	p = player()
	p.god_mode = false
	p.take_damage(1000.0, -1, p.global_position, Vector3.UP)
	await get_tree().create_timer(0.6).timeout
	check(director().result == MatchDirector.Result.DEFEAT, "the gunner falls → defeat")
	# --- 5 waves held = victory ---
	await new_game()
	director()._on_wave_cleared(5)
	await frames(3)
	check(director().result == MatchDirector.Result.VICTORY, "5 waves held → victory")
	# --- Leaving: everything put back ---
	game.queue_free()
	game = null
	await frames(5)
	check(Engine.physics_ticks_per_second == physics_before and not TouchControls.active, "battle closed: physics ticks + touch switch back")
	MobileBattle.active = false
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
