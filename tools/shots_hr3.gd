extends Node
## HR3 screenshots: every death fall at a few moments, side by side (not part of the game).
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_hr3.gd [prefix] [battle]
## Pictures in tools/shots/: <prefix>_<fall>_<ms>.png (put together into a sheet by the caller).

var _cam: Camera3D
var _time: float = -1.0
var _dying: Array[Enemy] = []

const FALLS := [
	# [name, Enemy.Death, fall yaw, kneeling, cause]
	["stagger_back", 2, PI, false, 0],
	["stagger_front", 2, 0.0, false, 0],
	["stagger_side", 2, PI / 2.0, false, 0],
	["crumple", 1, 0.0, false, 0],
	["knee", 3, 0.0, false, 0],
	["run", 4, 0.0, false, 0],
	["kneel", 5, 0.0, true, 0],
	["fire", 6, 0.0, false, 1],
	["blast", 7, PI, false, 2],
	["slump", 9, PI, false, 0],
]
const TIMES := [0.0, 0.3, 0.6, 0.9, 1.5]


func _ready() -> void:
	process_priority = -100
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[1] if args.size() > 1 else "hr3"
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
	p.global_position = Vector3(0, -0.5, 60.0)
	if battle > 0:
		var dusk: DuskLight = game.get_node("Dusk")
		dusk.set_process(false)
		dusk._show_battle(battle)
		dusk._apply_blend(0.0)
	var keeper := get_tree().get_first_node_in_group("body_keeper")
	if keeper:
		keeper.remove_from_group("body_keeper") # keep the bodies ours (no hand-over)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_cam.near = 0.05
	get_tree().root.add_child(_cam)
	_cam.make_current()
	var enemies: Node = game.get_node("Enemies")
	for i in FALLS.size():
		var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
		e.name = "Fall%d" % i
		enemies.add_child(e)
		e.set_physics_process(false)
		var x: float = -27.0 + i * 6.0
		e.global_position = Vector3(x, terrain_h(x, 20.0), 20.0)
		e.state = Enemy.State.ATTACK
		e.is_kneeling = FALLS[i][3]
		_dying.append(e)
	for i in 10:
		await get_tree().process_frame
	for i in FALLS.size():
		var e: Enemy = _dying[i]
		e.visual.play_death(Enemy.HitZone.BODY, 0.0, FALLS[i][4], FALLS[i][1], FALLS[i][2])
		e.visual.death_cause = FALLS[i][4]
		e.state = Enemy.State.DEAD
	for t in TIMES:
		_time = t
		for i in FALLS.size():
			var e: Enemy = _dying[i]
			for j in FALLS.size():
				_dying[j].visible = i == j
			var fall_dir: Vector3 = Vector3(sin(FALLS[i][2]), 0.0, -cos(FALLS[i][2]))
			var mid: Vector3 = e.global_position + fall_dir * 0.8 + Vector3.UP * 0.6
			var side: Vector3 = fall_dir.cross(Vector3.UP).normalized()
			await _look("%s_%s_%04d" % [prefix, FALLS[i][0], int(t * 1000)], mid + side * 4.2 + Vector3.UP * 0.8, mid, 3)
	# Close-ups at the snow's level: do the bodies lie ON the snow (not in it, not above it)?
	_time = 1.5
	for i in [0, 1, 3, 7]:
		for j in FALLS.size():
			_dying[j].visible = i == j
		var e: Enemy = _dying[i]
		var fall_dir: Vector3 = Vector3(sin(FALLS[i][2]), 0.0, -cos(FALLS[i][2]))
		var mid: Vector3 = e.global_position + fall_dir * 1.2
		var side: Vector3 = fall_dir.cross(Vector3.UP).normalized()
		await _look("%s_low_%s" % [prefix, FALLS[i][0]], mid + side * 2.3 + Vector3.UP * 0.25, mid + Vector3.UP * 0.1, 3)
	get_tree().quit()


func _process(delta: float) -> void:
	if _time < 0.0:
		return
	for e in _dying:
		if e.visual.death_started:
			e.visual.death_time = _time - delta


func terrain_h(x: float, z: float) -> float:
	return (get_tree().get_first_node_in_group("terrain") as TerrainGenerator).get_height(x, z)


func _look(n: String, from: Vector3, at: Vector3, frames: int) -> void:
	_cam.look_at_from_position(from, at, Vector3.UP)
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/shots/%s.png" % n)
