extends Node
## HR2 screenshots: each wound reaction frozen at its strongest moment, next to a soldier
## standing normally (not part of the game).
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_hr2.gd [prefix] [battle]
## Pictures in tools/shots/: <prefix>_front, <prefix>_side, <prefix>_legs, <prefix>_blood.

var _cam: Camera3D
var _frozen: Array = [] # [visual, kind, time, mirrored, yaw]


func _ready() -> void:
	process_priority = -100 # before the soldiers, so the frozen clip time holds
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[1] if args.size() > 1 else "hr2"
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
	p.global_position = Vector3(0, -0.5, 40.0)
	if battle > 0:
		var dusk: DuskLight = game.get_node("Dusk")
		dusk.set_process(false)
		dusk._show_battle(battle)
		dusk._apply_blend(0.0)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.near = 0.05
	get_tree().root.add_child(_cam)
	_cam.make_current()

	var R := Enemy.Reaction
	# [x, reaction, freeze at (s), mirrored, shot from (yaw: 0 front, PI/2 right), kneeling, label]
	var lineup := [
		[-4.5, R.NONE, 0.0, false, 0.0, false],
		[-3.0, R.BODY, 0.09, false, 0.0, false],     # from the front
		[-1.5, R.BODY, 0.2, false, PI / 2.0, false], # from his right
		[0.0, R.STUMBLE, 0.28, false, 0.0, false],
		[1.5, R.LEGS, 0.4, false, 0.0, false],
		[3.0, R.LOW, 0.12, false, PI / 2.0, true],
		[4.5, R.BLAST, 0.3, false, 0.0, false],
	]
	var enemies: Node = game.get_node("Enemies")
	var shown: Array[Enemy] = []
	for i in lineup.size():
		var row: Array = lineup[i]
		var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
		e.name = "Hr%d" % i
		enemies.add_child(e)
		e.set_physics_process(false)
		var x: float = row[0]
		e.global_position = Vector3(x, terrain_h(x, 20.0), 20.0)
		e.rotation.y = PI # facing +Z, towards the camera
		e.state = Enemy.State.ATTACK
		e.is_kneeling = row[5]
		shown.append(e)
		if row[1] != R.NONE:
			_frozen.append([e.visual, row[1], row[2], row[3], row[4]])
	await _look(prefix + "_front", Vector3(0.0, 1.3, 28.0), Vector3(0.0, 0.8, 20.0), 30)
	await _look(prefix + "_side", Vector3(9.5, 1.1, 20.0), Vector3(0.0, 0.8, 20.0), 6)
	var l: Vector3 = shown[4].global_position
	await _look(prefix + "_legs", l + Vector3(2.2, 0.8, 2.2), l + Vector3(0, 0.6, 0), 6)
	# Each one alone from his left side (the others hidden).
	var names := ["normal", "body_front", "body_right", "stumble", "legs", "low", "blast"]
	for i in shown.size():
		for j in shown.size():
			shown[j].visible = i == j
		var c: Vector3 = shown[i].global_position
		await _look(prefix + "_side_" + names[i], c + Vector3(-3.6, 1.0, 0.4), c + Vector3(0, 0.8, 0), 4)
	for e in shown:
		e.visible = true
	# Blood: a few real hits (spray + drops) on the snow, seen from close.
	var fx: ImpactEffects = get_tree().get_first_node_in_group("impact_effects")
	_frozen.clear()
	var b: Enemy = shown[0]
	for i in 4:
		var at: Vector3 = b.to_global(Vector3(randf_range(-0.1, 0.1), 1.2, 0.0))
		fx.spawn_blood(at, Vector3(-0.6 + i * 0.4, -0.15, -1.0))
	await _look(prefix + "_blood", b.global_position + Vector3(1.4, 1.4, 1.6), b.global_position + Vector3(0, 0.6, -0.6), 2)
	await _look(prefix + "_drops", b.global_position + Vector3(0.6, 1.2, 0.6), b.global_position + Vector3(0, 0.0, -0.7), 12)
	get_tree().quit()


func _process(delta: float) -> void:
	for f in _frozen:
		var v: SoldierVisual = f[0]
		if v.clip_kind != f[1]:
			var reaction: int = f[1] | (Enemy.REACTION_MIRROR if f[3] else 0)
			v.play_hit(Enemy.HitZone.BODY, f[4], 0.25, reaction)
			v._hit = 0.0
		v.clip_time = f[2] - delta # (the soldier adds this frame's time right after us)
		v._hit = 0.0


func terrain_h(x: float, z: float) -> float:
	return (get_tree().get_first_node_in_group("terrain") as TerrainGenerator).get_height(x, z)


func _look(n: String, from: Vector3, at: Vector3, frames: int) -> void:
	_cam.look_at_from_position(from, at, Vector3.UP)
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/shots/%s.png" % n)
	print("saved ", n)
