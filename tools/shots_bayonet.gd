extends Node
## MC2 screenshots: the Soviet's bayonet poses from the side (charge, wind-up, thrust, recover), the
## player's view of a charge (wind-up, thrust) and of dying on the bayonet, and a co-op Finn on a
## bayonet (not part of the game).
## Usage (needs xvfb): godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_bayonet.gd [prefix]

var p: Player
var cam: Camera3D
var prefix: String = "mc2"
var terrain: TerrainGenerator
var game: Node
const SPOT := Vector3(-30.0, 0.0, 40.0)


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	prefix = args[1] if args.size() > 1 else "mc2"
	MatchDirector.test_start_wave = 4 # daylight
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	for i in 30:
		await get_tree().process_frame
	terrain = get_tree().get_first_node_in_group("terrain")
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	for n in ["AirRaid", "ArtilleryBarrage"]:
		var node := game.find_child(n, true, false)
		if node:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	p.god_mode = true
	p.respawn(Transform3D(Basis.IDENTITY, _on_ground(SPOT)))
	await _wait(1.0)
	cam = Camera3D.new()
	cam.fov = 50.0
	game.add_child(cam)

	# 1. The poses from the side (the soldier stands still, the phase is set by hand).
	var e: Enemy = _spawn(SPOT + Vector3(-6, 0, -6))
	e.rotation.y = -PI / 2.0 # facing +x
	cam.current = true
	cam.global_position = e.global_position + Vector3(1.0, 1.3, 3.6)
	cam.look_at(e.global_position + Vector3(0.6, 1.0, 0))
	for ph in [Enemy.BayonetPhase.CHARGE, Enemy.BayonetPhase.WINDUP, Enemy.BayonetPhase.THRUST, Enemy.BayonetPhase.RECOVER]:
		e.bayonet_phase = ph
		await _wait(0.8)
		await _save("side_%s" % Enemy.BayonetPhase.keys()[ph].to_lower())
	e.queue_free()
	cam.current = false
	p.camera.current = true

	# 2. What the player sees: a real charge at him (god mode off, the AI runs).
	p.god_mode = false
	p.input.look_yaw = 0.0
	p.input.look_pitch = deg_to_rad(-3.0)
	e = _spawn(SPOT + Vector3(0, 0, -6))
	e.rotation.y = PI
	e.set_physics_process(true)
	e.state = Enemy.State.HOLD
	e.hold_point = e.global_position
	e.barrage_hold_z = INF # (battle 4 may have a barrage line set for the field)
	e.start_bayonet(p)
	var shot_windup: bool = false
	for i in 400:
		await get_tree().physics_frame
		if i % 20 == 0:
			print("t%d phase %d dist %.2f pos %s next %s tgt %s fin %s" % [i, e.bayonet_phase, e.global_position.distance_to(p.global_position), e.global_position, e.nav_agent.get_next_path_position(), e.nav_agent.target_position, e.nav_agent.is_navigation_finished()])
		if e.bayonet_phase == Enemy.BayonetPhase.WINDUP and not shot_windup:
			shot_windup = true
			await _wait(0.2)
			await _save("fp_windup")
		if e.bayonet_phase == Enemy.BayonetPhase.PIN:
			break
	await _wait(0.1)
	await _save("fp_pin")
	await _wait(1.6)
	await _save("fp_dying")
	e.queue_free()
	await _wait(2.0)

	# 3. A co-op Finn on a bayonet (another player "2"), with the Soviet in front of him.
	var f: Player = load("res://scenes/player.tscn").instantiate()
	f.name = "2"
	p.get_parent().add_child(f)
	f.set_physics_process(false)
	f.input.set_process(false)
	f.weapons.set_process(false)
	f.weapons.holder.visible = false
	f.molotov.set_physics_process(false)
	var fat: Vector3 = _on_ground(SPOT + Vector3(6, 0, -6))
	f.global_position = fat
	f.input.look_yaw = deg_to_rad(90.0) # facing -x
	f.is_bayoneted = true
	f.body.force_visible = true
	e = _spawn(fat + Vector3(-1.5, 0, 0))
	e.rotation.y = -PI / 2.0 # facing +x, at the Finn
	e.bayonet_phase = Enemy.BayonetPhase.PIN
	cam.current = true
	cam.global_position = fat + Vector3(-0.8, 1.3, 3.4)
	cam.look_at(fat + Vector3(-0.8, 0.9, 0))
	await _wait(1.5)
	await _save("coop_pinned")
	get_tree().quit()


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.get_height(at.x, at.z) + 0.05, at.z)


func _spawn(at: Vector3) -> Enemy:
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = _on_ground(at)
	e.attack_point = e.position
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	return e


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/shots/%s_%s.png" % [prefix, n])
	print("saved ", n)
