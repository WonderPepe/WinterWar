extends Node
## MC1 screenshots: the rifle-butt swing in first person (Mosin and Suomi, several moments, also
## from a camera beside the player), the Soviet reeling from a blow, and the swing on a co-op
## Finn's body (not part of the game).
## Usage (needs xvfb): godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_melee.gd [prefix] [side]

var p: Player
var side_cam: Camera3D
var prefix: String = "mc1"
var with_side: bool = false
var terrain: TerrainGenerator
var game: Node


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	prefix = args[1] if args.size() > 1 else "mc1"
	with_side = args.size() > 2 and args[2] == "side"
	MatchDirector.test_start_wave = 4 # daylight
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	for i in 30:
		await get_tree().process_frame
	terrain = get_tree().get_first_node_in_group("terrain")
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.set_physics_process(false)
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	for n in ["AirRaid", "Artillery", "ArtilleryBarrage"]:
		var node := game.find_child(n, true, false)
		if node:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	side_cam = Camera3D.new()
	side_cam.fov = 50.0
	side_cam.near = 0.02
	p.camera.add_child(side_cam)
	p.global_position = Vector3(-30, terrain.get_height(-30, 40) + 0.05, 40.0)
	p.input.look_yaw = 0.0
	p.input.look_pitch = deg_to_rad(1.0)
	for slot in [0, 1, 2]: # (MC3: 2 = the puukko)
		p.weapons.current_slot = slot
		await _wait(1.8) # raised (and the Suomi cocked)
		await _shot("slot%d_rest" % slot)
		for t in ([0.06, 0.13, 0.2, 0.3, 0.45] if slot < 2 else [0.05, 0.1, 0.15, 0.25]):
			p.melee.press()
			await _wait(t)
			get_tree().paused = true
			await _shot("slot%d_t%03d" % [slot, int(t * 1000)])
			get_tree().paused = false
			await _wait(1.0)
	await _soviet()
	await _body()
	get_tree().quit()


## A Soviet in front of the player takes a blow (the reaction at a few moments).
func _soviet() -> void:
	p.weapons.current_slot = 0
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	var at := Vector3(-30, 0, 38.6)
	e.position = Vector3(at.x, terrain.get_height(at.x, at.z) + 0.05, at.z)
	e.attack_point = e.position
	e.rotation.y = PI # facing the player (+z)
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.data = e.data.duplicate()
	e.data.max_health = 1000.0
	e.health = 1000.0
	await _wait(0.5)
	side_cam.current = true
	side_cam.global_position = at + Vector3(3.2, 1.4, 0.9)
	side_cam.look_at(at + Vector3(0, 1.0, 0.6))
	p.melee.press()
	p.weapons.set_process(false) # (our own first-person gun and arms out of the side view)
	p.weapons.holder.visible = false
	var arms := p.camera.get_node_or_null("Arms") as Node3D
	if arms:
		arms.visible = false
	var waited: float = 0.0
	for t in [0.25, 0.35, 0.5, 0.75]:
		await _wait(t - waited)
		waited = t
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://tools/shots/%s_soviet_%03d.png" % [prefix, int(t * 100)])
	print("soviet blows landed: ", p.melee.blows_landed, " health ", e.health)
	side_cam.current = false
	p.weapons.set_process(true)
	if arms:
		arms.visible = true
	e.queue_free()
	await _wait(0.3)


## The swing on a co-op Finn's body (as the other players see it): a second player "2" next to us.
func _body() -> void:
	var scene: PackedScene = load("res://scenes/player.tscn")
	var f: Player = scene.instantiate()
	f.name = "2" # not this computer's peer id: shown as another player
	p.get_parent().add_child(f)
	f.set_physics_process(false)
	f.input.set_process(false)
	f.weapons.set_process(false)
	f.weapons.holder.visible = false
	f.molotov.set_physics_process(false)
	var at: Vector3 = Vector3(-24, terrain.get_height(-24, 40) + 0.05, 40.0)
	f.global_position = at
	f.input.look_yaw = deg_to_rad(90.0) # facing -x
	side_cam.current = true
	side_cam.global_position = at + Vector3(-1.2, 1.4, 3.2)
	side_cam.look_at(at + Vector3(-0.4, 1.1, 0))
	for slot in [0, 1, 2]:
		f.weapons.current_slot = slot
		await _wait(1.0)
		await _save("body_slot%d_rest" % slot)
		for t in [0.1, 0.22, 0.4]:
			f.melee.show_swing()
			await _wait(t)
			get_tree().paused = true
			await _save("body_slot%d_t%03d" % [slot, int(t * 1000)])
			get_tree().paused = false
			await _wait(1.0)
	side_cam.current = false


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/shots/%s_%s.png" % [prefix, n])
	print("saved ", n)


func _shot(n: String) -> void:
	await _save(n)
	if with_side:
		side_cam.position = Vector3(0.9, -0.1, -0.45)
		side_cam.look_at(p.camera.to_global(Vector3(0.0, -0.15, -0.45)))
		side_cam.current = true
		await get_tree().process_frame
		await _save(n + "_side")
		side_cam.current = false
		await get_tree().process_frame
