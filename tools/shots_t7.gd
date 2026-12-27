extends Node
## Pictures of the SMK in battle 3 (T7, not part of the game). Needs a window and --fixed-fps:
##   xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 --path . --script tools/run.gd -- tools/shots_t7.gd <folder>
var _cam: Camera3D
var _out: String = "user://"
var _smk: Tank


func _ready() -> void:
	# Frames are only drawn for the pictures (needs --fixed-fps).
	RenderingServer.render_loop_enabled = false
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		_out = args[1]
	Settings.difficulty = 1
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(1.0).timeout
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	p.global_position = Vector3(16, -1.3, 58)
	p.input.crouch_held = true
	var waves: WaveSpawner = get_tree().get_first_node_in_group("wave_spawner")
	var spawner := get_tree().get_first_node_in_group("tank_spawner") as TankSpawner
	var dusk := game.get_node("Dusk") as DuskLight
	dusk.wait_for_black = 1.0e9
	dusk._show_battle(3)
	waves.start_at_wave(3, 0.1)
	await get_tree().create_timer(7.0).timeout
	await _shot("0_hint")
	waves.set_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	(game.get_node("HUD") as CanvasLayer).visible = false
	_smk = spawner.spawn_heavy_tank()
	_cam = Camera3D.new()
	game.add_child(_cam)
	_cam.current = true
	_cam.fov = 50
	await get_tree().physics_frame
	_smk._distance = _smk._route_length - 14.0
	await get_tree().create_timer(5.0).timeout
	await _from("1_driving", Vector3(-7.5, 2.4, -9.0), Vector3(0, 1.3, 0))
	while not _smk.track_broken:
		await get_tree().physics_frame
	await get_tree().create_timer(0.15).timeout
	await _world("2_mine", Vector3(15.0, 1.4, 59.5), _smk.global_position + Vector3(0, 1.4, 0))
	await get_tree().create_timer(12.0).timeout
	await _from("3_broken_front", Vector3(-4.8, 2.4, -9.0), Vector3(-0.9, 0.6, -3.2))
	await _from("4_broken_side", Vector3(-8.0, 1.6, -2.5), Vector3(-1.0, 0.9, -1.0))
	_cam.fov = 75
	await _world("5_trench", Vector3(14.0, 0.35, 58.0), _smk.global_position + Vector3(0, 1.6, 0))
	_cam.fov = 50
	p.input.crouch_held = false
	p.global_position = Vector3(-3, -1.3, 57)
	var s: int = _smk.shells_fired
	while _smk.shells_fired == s:
		await get_tree().physics_frame
	await _world("6_fires", Vector3(-9.0, 1.6, 53.5), _smk.global_position + Vector3(0, 1.8, 1))
	# T8: the front turret fires (and its lowest / widest aim, to see that nothing cuts through the hull)
	var front := _smk.get_node("Turret2") as SecondTurret
	p.global_position = Vector3(12, -1.3, 61)
	await get_tree().create_timer(8.0).timeout
	var s2: int = front.shells_fired
	front._next_shell = 0.0
	while front.shells_fired == s2:
		await get_tree().physics_frame
	await _world("6b_front_fires", Vector3(-1.0, 1.9, 55.0), _smk.global_position + Vector3(0.5, 1.5, 1))
	front.set_physics_process(false)
	_smk.set_physics_process(false)
	_smk.turret_yaw = 0.0
	_smk.gun_pitch = deg_to_rad(-14.0)
	for a: float in [0.0, 45.0, 100.0]:
		front.turret_yaw = deg_to_rad(a)
		front.gun_pitch = deg_to_rad(-16.0)
		await get_tree().process_frame
		await _from("6c_low_%d" % int(a), Vector3(-5.0, 3.6, -7.5), Vector3(-0.3, 1.6, -2.2))
	_smk.set_physics_process(true)
	front.set_physics_process(true)
	p.global_position = Vector3(16, -1.3, 58)
	p.input.crouch_held = true
	_smk.molotov_hit(Vector3(0, 2.0, 2.5))
	await get_tree().create_timer(6.0).timeout
	await _from("7_one_bottle", Vector3(-9.0, 3.4, 6.0), Vector3(0, 1.7, 0))
	_smk.molotov_hit(Vector3(0, 2.0, 2.5))
	await get_tree().create_timer(6.0).timeout
	await _from("8_burning", Vector3(-9.0, 3.4, 6.0), Vector3(0, 1.7, 0))
	_smk.destroy()
	await get_tree().create_timer(6.0).timeout
	await _from("9_wreck", Vector3(-7.0, 2.6, -9.0), Vector3(0, 1.5, 0))
	get_tree().quit()


func _from(file: String, at: Vector3, to: Vector3) -> void:
	await _world(file, _smk.global_transform * at, _smk.global_transform * to)


func _world(file: String, at: Vector3, to: Vector3) -> void:
	_cam.global_position = at
	_cam.look_at(to)
	await _shot(file)


func _shot(file: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("t7_%s.png" % file))
	print("saved ", file, ", draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	RenderingServer.render_loop_enabled = false
