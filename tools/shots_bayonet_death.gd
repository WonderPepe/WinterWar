extends Node
## MC4 screenshots: the dramatic bayonet death from the player's eyes at several moments, and a
## co-op Finn kneeling on a bayonet (not part of the game).
## Usage (needs xvfb): godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_bayonet_death.gd [prefix]

var p: Player
var prefix: String = "mc4"
var terrain: TerrainGenerator
var game: Node
const SPOT := Vector3(-30.0, 0.0, 40.0)


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	prefix = args[1] if args.size() > 1 else "mc4"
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
	p.respawn(Transform3D(Basis.IDENTITY, _on_ground(SPOT)))
	p.input.look_yaw = 0.0
	p.input.look_pitch = deg_to_rad(-3.0)
	await _wait(1.5)
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = _on_ground(SPOT + Vector3(0.3, 0, -5))
	e.attack_point = e.position
	e.rotation.y = PI
	game.get_node("Enemies").add_child(e, true)
	e.data = e.data.duplicate()
	e.data.damage = 0.0
	e.state = Enemy.State.HOLD
	e.hold_point = e.global_position
	e.barrage_hold_z = INF
	e.start_bayonet(p)
	for i in 600:
		await get_tree().physics_frame
		if p.is_bayoneted:
			break
	var shot_at: float = 0.0
	for t in [0.15, 0.6, 1.2, 2.0, 2.8, 3.4, 3.9, 4.5, 5.2]:
		await _wait(t - shot_at)
		shot_at = t
		await _save("fp_%02d" % int(t * 10))
	await _wait(1.0)
	get_tree().quit()


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.get_height(at.x, at.z) + 0.05, at.z)


func _wait(s: float) -> void:
	if s > 0.0:
		await get_tree().create_timer(s).timeout


func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/shots/%s_%s.png" % [prefix, n])
	print("saved ", n, " t=", p.bayonet_death.t)
