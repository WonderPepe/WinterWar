extends Node
## MB2 physics census (not part of the game): runs the mobile battle (god mode, wave 5) and
## measures the physics time per step with parts switched off one at a time, to find what the
## ~20 ms per frame on the owner's phone is made of. Cloud numbers are only relative.
##   godot --headless --path . --script tools/run.gd -- tools/census_mb2.gd

const SECONDS: float = 8.0
var game: Node


func _ready() -> void:
	await get_tree().process_frame
	MobileBattle.active = true
	RunSave.active = false
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(0.6).timeout
	var p := get_tree().get_first_node_in_group("players") as Player
	p.god_mode = true
	var sp := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	sp.start_at_wave(5, 0.1)
	sp.time_between_groups = 0.5
	await get_tree().create_timer(25.0).timeout # let the wave come out of the forest
	_census()
	await _measure("everything on")
	await _with_enemies(false, "Soviets' scripts off (their _physics_process)")
	PhysicsServer3D.set_active(false)
	await _measure("physics engine (Jolt) off – scripts still run")
	PhysicsServer3D.set_active(true)
	await _with_group_bodies("impact_effects", "impact effects off")
	await _with_script("net_smoother.gd", "NetSmoother (co-op smoothing) off")
	await _with_script("player.gd", "player script off")
	await _with_script("grenade_manager.gd", "grenade manager off")
	await _trees_off()
	MobileBattle.active = false
	get_tree().quit()


func _census() -> void:
	var counts := {}
	var physics_scripts := {}
	for n in _all(get_tree().root):
		var c: String = n.get_class()
		if n is CollisionObject3D:
			counts[c] = counts.get(c, 0) + 1
		if n.is_physics_processing() and n.get_script():
			var s: String = (n.get_script() as Script).resource_path.get_file()
			physics_scripts[s] = physics_scripts.get(s, 0) + 1
	print("CENSUS bodies: ", counts)
	print("CENSUS _physics_process scripts: ", physics_scripts)
	var shapes := {}
	for n in _all(get_tree().root):
		if n is CollisionShape3D and (n as CollisionShape3D).shape:
			var k: String = (n as CollisionShape3D).shape.get_class()
			shapes[k] = shapes.get(k, 0) + 1
	print("CENSUS shapes: ", shapes)
	print("CENSUS active objects %d, collision pairs %d, islands %d" % [PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS), PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS), PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ISLAND_COUNT)])
	var alive: int = 0
	for e in get_tree().get_nodes_in_group("enemies"):
		alive += 1
	print("CENSUS soldiers: %d" % alive)


func _all(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out


func _measure(label: String) -> void:
	var total: float = 0.0
	var steps: int = 0
	var t: float = 0.0
	while t < SECONDS:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		total += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		steps += 1
	print("MEASURE %-55s %.2f ms per physics step (%d steps)" % [label, total / maxf(steps, 1), steps])


func _with_enemies(on: bool, label: String) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Node).set_physics_process(on)
	await _measure(label)
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Node).set_physics_process(true)


func _with_group_bodies(group: String, label: String) -> void:
	var nodes := get_tree().get_nodes_in_group(group)
	for n in nodes:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await _measure(label)
	for n in nodes:
		n.process_mode = Node.PROCESS_MODE_INHERIT


func _with_script(file: String, label: String) -> void:
	var nodes: Array[Node] = []
	for n in _all(get_tree().root):
		if n.get_script() and (n.get_script() as Script).resource_path.get_file() == file and n.is_physics_processing():
			nodes.append(n)
			n.set_physics_process(false)
	await _measure(label + " (%d)" % nodes.size())
	for n in nodes:
		n.set_physics_process(true)


## The tree trunks' collision: off (shapes disabled) – does the physics engine's step get cheaper?
func _trees_off() -> void:
	var shapes: Array[CollisionShape3D] = []
	for n in _all(get_tree().root):
		if n is CollisionShape3D and (n as CollisionShape3D).shape is CylinderShape3D:
			shapes.append(n)
	var t0 := Time.get_ticks_usec()
	for k in 60:
		await get_tree().physics_frame
	var with_trees: float = (Time.get_ticks_usec() - t0) / 60000.0
	for s in shapes:
		s.disabled = true
	t0 = Time.get_ticks_usec()
	for k in 60:
		await get_tree().physics_frame
	var without: float = (Time.get_ticks_usec() - t0) / 60000.0
	for s in shapes:
		s.disabled = false
	print("MEASURE whole frame (wall clock): with %d trunk cylinders %.2f ms, without %.2f ms" % [shapes.size(), with_trees, without])
