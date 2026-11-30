extends Node
## HR4 screenshots: a soldier hitting the ground – the snow puff and the bounce (not part of the game).
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_hr4.gd [prefix] [battle]
## Pictures in tools/shots/: <prefix>_<fall>_<ms after landing>.png

var _cam: Camera3D


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[1] if args.size() > 1 else "hr4"
	var battle: int = int(args[2]) if args.size() > 2 else 3
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	game.get_node("HUD").visible = false
	for i in 20:
		await get_tree().process_frame
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.set_physics_process(false)
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	for vm in p.weapons._view_models:
		vm.visible = false
	p.weapons.set_process(false)
	if battle > 0:
		var dusk: DuskLight = game.get_node("Dusk")
		dusk.set_process(false)
		dusk._show_battle(battle)
		dusk._apply_blend(0.0)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_cam.near = 0.05
	get_tree().root.add_child(_cam)
	_cam.make_current()
	for fall in [["stagger", Enemy.DamageCause.BULLET, 0.0], ["blast", Enemy.DamageCause.BLAST, 0.0]]:
		var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
		game.get_node("Enemies").add_child(e, true)
		e.set_physics_process(false)
		e.set_process(false)
		var t: TerrainGenerator = get_tree().get_first_node_in_group("terrain")
		e.global_position = Vector3(0, t.get_height(0, 20) + 0.05, 20.0)
		var mid: Vector3 = e.global_position + Vector3(0, 0.4, 1.3)
		_cam.look_at_from_position(mid + Vector3(3.2, 0.9, 0.6), mid, Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		var from: Vector3 = e.global_position + Vector3(0, 1.2, -2.0)
		e.take_damage(500.0, -1, from if fall[1] != Enemy.DamageCause.BULLET else e.to_global(Vector3(0, 1.2, 0)), Vector3.UP, fall[1])
		var shots: Array = [0.05, 0.15, 0.35]
		while not shots.is_empty():
			await get_tree().process_frame
			var v: SoldierVisual = e.visual
			if v.death_started and v.death_time - v._death.contact >= shots[0]:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tools/shots/%s_%s_%03d.png" % [prefix, fall[0], int(shots[0] * 1000)])
				shots.pop_front()
		e.queue_free()
		for i in 30:
			await get_tree().process_frame
	get_tree().quit()
