extends Node
## F1: a whole attack over the battlefield with nobody shooting at it: does any soldier get stuck, does every tank get
## through? Slow (about 1 minute), so not in the list of tests that run on every push:
##   … --headless --fixed-fps 60 --script tools/run.gd -- tools/soak_f1.gd [wave=10] [secs=230]

func _ready() -> void:
	await get_tree().process_frame
	var wave: int = 10
	var secs: int = 230
	for a in OS.get_cmdline_user_args():
		if a.begins_with("wave="):
			wave = int(a.substr(5))
		if a.begins_with("secs="):
			secs = int(a.substr(5))
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(0.3).timeout
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.god_mode = true
	p.global_position = Vector3(-10, -1.3, 61)
	get_tree().get_first_node_in_group("match_director").set_process(false) # (the battle isn't lost)
	var spawner: WaveSpawner = get_tree().get_first_node_in_group("wave_spawner")
	spawner.time_between_groups = 1.0
	var tanks: TankSpawner = get_tree().get_first_node_in_group("tank_spawner")
	for i in tanks.get_routes().size():
		tanks.spawn_tank(i, 0.0)
	spawner.set("wave_number", wave - 1)
	var way: Dictionary = {} # soldier -> where he was, second by second, while he was free to walk
	var born: Dictionary = {}
	var times: Array[int] = []
	var stuck: Dictionary = {}
	var reached: Dictionary = {}
	var data: FieldData = (get_tree().get_first_node_in_group("battlefield") as Battlefield).data
	var looks: int = 0
	var inside: int = 0 # how often a man was seen walking through a tank stone or a boulder
	for s in secs:
		await get_tree().create_timer(1.0).timeout
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Enemy
			var n := String(e.name)
			if not born.has(n):
				born[n] = s
				way[n] = []
			if e.global_position.z > 34.0 and not reached.has(n):
				reached[n] = true
				times.append(s - int(born[n]))
			if not e.is_in_trench():
				looks += 1
				for i in data.rock_at.size():
					var d: float = Vector2(data.rock_at[i].x - e.global_position.x, data.rock_at[i].z - e.global_position.z).length()
					if d < 0.35 and data.rock_shapes[data.rock_kind[i]].size() > 0:
						inside += 1
			var walking: bool = not (e.is_kneeling or e.is_prone or e.is_reeling() or e.is_throwing or e._deployed or e.is_in_trench()) \
					and e.state in [Enemy.State.PATROL, Enemy.State.ALERT, Enemy.State.ATTACK, Enemy.State.ASSAULT] \
					and e.global_position.distance_to(e.attack_point) > 4.0
			if walking:
				way[n].append(e.global_position)
			else:
				way[n].clear()
			if way[n].size() > 5 and way[n][-1].distance_to(way[n][-6]) < 0.5: # 5 s without getting anywhere
				stuck[n] = [e.global_position, Enemy.State.keys()[e.state]]
	var through: int = 0
	for node in get_tree().get_nodes_in_group("tanks"):
		if node is Tank and node.global_position.z > 44.0:
			through += 1
	var sum: int = 0
	for t in times:
		sum += t
	print("SOAK F1 wave %d: %d soldiers, %d reached the line after %d s on average, tanks through %d of %d, in a stone %.2f %% of the time, STUCK %d %s" % [wave, born.size(),
			reached.size(), sum / maxi(times.size(), 1), through, tanks.get_routes().size(), 100.0 * inside / maxi(looks, 1), stuck.size(), stuck])
	get_tree().quit()
