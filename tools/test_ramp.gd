extends Node
## Test for the "stuck on the ramp" fix (owner, 29 Dec 2026; not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_ramp.gd
## A Soviet in the trench goes after a Finn who is outside: up the ramp and out, without turning back half-way, and he
## counts as a Soviet in the trench (the red text) all the time.

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func run() -> void:
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await seconds(1.5)
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	var terrain: TerrainGenerator = get_tree().get_first_node_in_group("terrain")
	var director: MatchDirector = get_tree().get_first_node_in_group("match_director")
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.god_mode = true
	# The Finn stands behind the line, 25 m past the ramp at x = 80; the Soviet has just jumped into the trench there.
	p.global_position = Vector3(77.0, terrain.get_height(77.0, 90.0) + 0.3, 90.0)
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = Vector3(80.0, -1.3, 64.0)
	e.attack_point = Vector3(80.0, 0.0, 40.0)
	game.get_node("Enemies").add_child(e, true)
	await seconds(0.1)
	e._entry_point = Vector3(80.0, -1.4, 62.0)
	check(not e._broken_in, "outside the trench fight he has not broken in")
	e.state = Enemy.State.ASSAULT
	var turns: int = 0
	var way: int = 0
	var last_z: float = e.global_position.z
	var not_counted: int = 0
	var out_at: float = -1.0
	for k in 80:
		await seconds(0.25)
		var dz: float = e.global_position.z - last_z
		last_z = e.global_position.z
		if absf(dz) > 0.03:
			if way != 0 and int(signf(dz)) != way:
				turns += 1
			way = int(signf(dz))
		if k > 3 and director.in_trench != 1:
			not_counted += 1
		if out_at < 0.0 and e.global_position.z > 71.0:
			out_at = k * 0.25
	check(out_at > 0.0, "he comes up the ramp and out (after %.0f s, now at z %.0f)" % [out_at, e.global_position.z])
	check(turns <= 1, "he doesn't turn back on the ramp (%d turns)" % turns)
	check(not_counted == 0, "he counts as a Soviet in the trench all the time (%d times not)" % not_counted)
	check(not e.is_in_trench() and e.has_broken_in() and not e.is_prone, "outside he still hunts the Finn, on his feet")
	e.take_damage(500.0, 1, Vector3.ZERO, Vector3.UP)
	await seconds(0.6)
	check(director.in_trench == 0, "dead: he no longer counts")

	print("RESULT: %d failures" % fails)
	get_tree().quit(1 if fails else 0)
