extends Node
## Pictures of the small fixes QF1 (not part of the game). Needs a window and --fixed-fps:
##   xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 --path . --script tools/run.gd -- tools/shots_qf1.gd <folder>
var _out: String = "user://"


func _ready() -> void:
	# Frames are only drawn for the pictures (needs --fixed-fps).
	RenderingServer.render_loop_enabled = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		_out = args[1]
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	var pause: CanvasLayer = game.get_node("PauseMenu")
	pause.set_process(false)
	pause.call("_close")
	await get_tree().create_timer(1.0).timeout
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	(get_tree().get_first_node_in_group("wave_spawner") as Node).set_process(false)
	var director: MatchDirector = get_tree().get_first_node_in_group("match_director")
	director.set_physics_process(false)
	director.set_process(false)
	var hud: HUD = game.get_node("HUD")
	hud._banner_left = 0.0
	# Q3 + Q4: the Molotov text and the faintest trench alert
	p.molotov.refill()
	p.molotov.phase = MolotovHandler.Phase.HELD
	director.in_trench = 3
	await get_tree().create_timer(0.5).timeout
	for i in 200:
		await get_tree().process_frame
		if hud.trench_label.modulate.a < 0.72:
			break
	hud.set_process(false)
	await _shot("q3_q4")
	hud.set_process(true)
	p.molotov.phase = MolotovHandler.Phase.NONE
	# Q2: a shell on the edge, seen from inside the trench
	var arty: ArtilleryBarrage = get_tree().get_first_node_in_group("artillery")
	var space := p.get_world_3d().direct_space_state
	var edge: float = 50.0
	while edge < 66.0:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(12, 4, edge), Vector3(12, -4, edge), 1))
		if hit.is_empty() or hit.position.y < -0.9:
			break
		edge += 0.05
	arty.show_explosion(Vector3(12, 0.02, edge - 0.4), 0.3)
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(14.5, -0.35, edge + 0.9)
	cam.look_at(Vector3(11.0, -0.45, edge + 0.6))
	hud.visible = false
	await get_tree().create_timer(9.0).timeout # (Q1: and no smoke is back at this moment)
	await _shot("q2_in_trench")
	cam.global_position = Vector3(16, 3.5, edge - 5.0)
	cam.look_at(Vector3(12, 0, edge - 0.4))
	await _shot("q2_from_above")
	p.camera.current = true
	hud.visible = true
	# Q5: pause during a banner, end screen while dead
	hud._announce(3, get_tree().get_first_node_in_group("wave_spawner"), 10)
	for i in 5:
		await get_tree().process_frame
	pause.call("open")
	await _shot("q5_pause")
	pause.call("resume")
	p.god_mode = false
	p.take_damage(1000.0, -1, Vector3.ZERO, Vector3.UP)
	for i in 5:
		await get_tree().process_frame
	director.result = MatchDirector.Result.DEFEAT
	for i in 5:
		await get_tree().process_frame
	await _shot("q5_end")
	get_tree().paused = false
	get_tree().quit()


func _shot(file: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("qf1_%s.png" % file))
	print("saved ", file)
	RenderingServer.render_loop_enabled = false
