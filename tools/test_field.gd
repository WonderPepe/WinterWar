extends Node
## Test for F1, the battlefield (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_field.gd
## The field's data fits the level, stones and wood stop bullets / sight / the player but never a soldier's body, the tank
## lanes are free, the walking map leads round everything, and from the trench you still see the enemy.

var fails := 0
var game: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run() -> void:
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(0.5).timeout
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	# The walking map is built in the background: wait until it is there.
	var map_ready: RID = get_tree().root.get_world_3d().navigation_map
	for i in 600:
		if not NavigationServer3D.map_get_path(map_ready, Vector3(0, 0, -60), Vector3(0, 0, 10), true).is_empty():
			break
		await get_tree().physics_frame
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	var terrain: TerrainGenerator = get_tree().get_first_node_in_group("terrain")
	var field: Battlefield = get_tree().get_first_node_in_group("battlefield")
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	check(field != null and field.data != null and terrain.field == field.data, "the level has the battlefield, and the ground is shaped by the same data")
	var data: FieldData = field.data

	# --- What stands there (owner, 29 Dec 2026).
	var forest: ForestScatter = get_tree().get_first_node_in_group("forest")
	check(forest.lone_trees == 0, "no lone spruces on the field")
	check(data.rock_at.size() > 300 and data.wood_from.size() > 500 and data.wire_from.size() > 30,
			"%d stones, %d pieces of wood, %d of wire" % [data.rock_at.size(), data.wood_from.size(), data.wire_from.size()])
	var bare: int = 0
	for v in data.earth:
		bare += 1 if v > 60 else 0
	check(bare > 300 and bare < 2500, "only the craters show earth (%d of 90,601 ground points)" % bare)
	for zone in get_tree().get_nodes_in_group("deep_snow"):
		if not zone.find_children("*", "MeshInstance3D", true, false).is_empty():
			check(false, "a lump of snow is still drawn on the field")

	# --- The ground: the numbers scripts use = the ground you walk on; the trench is as it was.
	var worst: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 300:
		var at := Vector3(rng.randf_range(-140, 140), 0, rng.randf_range(-140, 50))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, 1))
		if not hit.is_empty() and hit.collider == terrain:
			worst = maxf(worst, absf(hit.position.y - terrain.get_height(at.x, at.z)))
	check(worst < 0.06, "get_height() lies on the walkable ground (at most %.0f mm off)" % (worst * 1000.0))
	var moved: float = 0.0
	for x in range(-140, 141, 4):
		for z in range(52, 116):
			moved = maxf(moved, absf(data.lift_at(x, z)))
	check(moved < 0.001, "the ground at the trench and behind it is untouched")

	# --- Who notices the stones and the wood.
	check(ProjectSettings.get_setting("layer_names/3d_physics/layer_6", "") == "field" and ProjectSettings.get_setting("layer_names/3d_physics/layer_7", "") == "wire",
			"physics layers 6 \"field\" and 7 \"wire\"")
	var masks := {"your bullets": p.weapons.shot_collision_mask, "enemy sight and blasts": Tank.SIGHT_MASK, "enemy bullets": Tank.BULLET_MASK,
			"grenades": GrenadeManager.BOUNCE_MASK}
	for who: String in masks:
		check(masks[who] & Battlefield.LAYER != 0 and masks[who] & Battlefield.WIRE_LAYER == 0, "%s: stopped by stones and wood, not by wire" % who)
	check(p.collision_mask & Battlefield.LAYER != 0 and p.collision_mask & Battlefield.WIRE_LAYER != 0, "the player can't walk through stones, wood or wire")
	for scene in ["soviet_rifleman", "soviet_officer", "soviet_mg_gunner"]:
		var e: Enemy = load("res://scenes/enemies/%s.tscn" % scene).instantiate()
		check(e.collision_mask & (Battlefield.LAYER | Battlefield.WIRE_LAYER) == 0, "%s: his body can't get caught on anything on the field" % scene)
		e.free()

	# --- A shot through a tank stone, a trunk and beside them.
	var stone: Vector3 = data.rock_at[40]
	var middle: Vector3 = stone + Vector3(0, 0.35, 0)
	var shot := space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + Vector3(0, 0, 1.3), middle - Vector3(0, 0, 1.3), p.weapons.shot_collision_mask))
	check(not shot.is_empty() and ImpactEffects.surface_of(shot.collider, shot.normal) == "stone", "a bullet stops at a tank stone (it whines off)")
	var trunk: int = -1
	for i in data.wood_from.size():
		if data.wood_to[i].y - data.wood_from[i].y > 3.0 and data.wood_radius[i] > 0.12:
			trunk = i
			break
	middle = data.wood_from[trunk].lerp(data.wood_to[trunk], 0.4)
	shot = space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + Vector3(0, 0, 0.9), middle - Vector3(0, 0, 0.9), p.weapons.shot_collision_mask))
	check(not shot.is_empty() and ImpactEffects.surface_of(shot.collider, shot.normal) == "wood", "a bullet stops at a trunk (splinters)")
	shot = space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + Vector3(0.5, 0, 0.9), middle + Vector3(0.5, 0, -0.9), Battlefield.LAYER))
	check(shot.is_empty(), "half a metre beside the trunk it flies on")

	# --- A soldier pressed against a stone walks through it rather than hang on it; the player is stopped.
	var man: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	man.name = "FieldMan"
	man.position = stone + Vector3(0, 0.3, 1.4)
	man.attack_point = man.position
	game.get_node("Enemies").add_child(man, true)
	man.set_physics_process(false)
	await frames(2)
	check(not man.test_move(man.global_transform.translated(Vector3.UP * 0.4), Vector3(0, 0, -1.4)), "a soldier's body is never stopped by a stone")
	p.set_physics_process(false)
	p.global_position = stone + Vector3(0, 0.3, 1.6)
	await frames(2)
	check(p.test_move(p.global_transform, Vector3(0, 0, -1.6)), "the player's body is")

	# --- Tank lanes.
	var spawner: TankSpawner = get_tree().get_first_node_in_group("tank_spawner")
	for route in spawner.get_routes():
		var line := PackedVector2Array()
		for q in route.curve.get_baked_points():
			line.append(Vector2(q.x, q.z))
		var nearest: float = INF
		for i in data.walk_at.size():
			nearest = minf(nearest, _clearance(line, data.walk_at[i], data.walk_size[i]))
		check(nearest > 1.95, "%s: %.2f m from its middle to the nearest thing (the SMK needs 1.7)" % [route.name, nearest])

	# --- The walking map: from every spawn point to every attack point, round everything.
	var map: RID = p.get_world_3d().navigation_map
	var broken: int = 0
	var touching: int = 0
	var longest: float = 0.0
	for a: Node3D in get_tree().get_nodes_in_group("enemy_spawn"):
		for b: Node3D in get_tree().get_nodes_in_group("attack_point"):
			var from := Vector3(a.global_position.x, terrain.get_height(a.global_position.x, a.global_position.z), a.global_position.z)
			var to := Vector3(b.global_position.x, terrain.get_height(b.global_position.x, b.global_position.z), b.global_position.z)
			var path := NavigationServer3D.map_get_path(map, from, to, true)
			if path.is_empty() or Vector2(path[-1].x - to.x, path[-1].z - to.z).length() > 1.0:
				broken += 1
				continue
			var length: float = 0.0
			for i in path.size() - 1:
				length += path[i].distance_to(path[i + 1])
			longest = maxf(longest, length / from.distance_to(to))
			for i in data.walk_at.size():
				if data.walk_size[i].y <= 0.0: # round things: a man's shoulder must fit past them
					for k in path.size() - 1:
						var q := Geometry3D.get_closest_point_to_segment(data.walk_at[i], path[k], path[k + 1])
						if Vector2(q.x - data.walk_at[i].x, q.z - data.walk_at[i].z).length() < data.walk_size[i].x + 0.2:
							touching += 1
	check(broken == 0, "every spawn point has a way to every attack point (%d missing)" % broken)
	check(touching == 0, "no way leads through a stone or trunk (%d do)" % touching)
	check(longest < 1.25, "the detours are short (at most %.0f %% longer than a straight line)" % ((longest - 1.0) * 100.0))

	# --- The owner: "little cover, not a completely open field". Standing men stay visible, lying ones often not.
	var seen := {1.5: 0, 1.0: 0, 0.2: 0}
	var n: int = 240
	rng.seed = 8
	for i in n:
		var xz := Vector2(rng.randf_range(-80, 80), rng.randf_range(-90, 8))
		var eye := Vector3(clampf(xz.x + rng.randf_range(-25, 25), -90, 90), 0.24, 57.6)
		for h: float in seen:
			var spot := Vector3(xz.x, terrain.get_height(xz.x, xz.y) + h, xz.y)
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, spot, 1 | Battlefield.LAYER)).is_empty():
				seen[h] += 1
	check(seen[1.5] > n * 0.85, "from the trench you see %d %% of the standing soldiers' heads" % (100.0 * seen[1.5] / n))
	check(seen[0.2] > n * 0.25 and seen[0.2] < n * 0.80, "… and %d %% of the lying ones" % (100.0 * seen[0.2] / n))
	var tall: int = 0
	for i in data.wood_from.size():
		if data.wood_from[i].z > 31.0 and data.wood_to[i].y - terrain.get_height(data.wood_to[i].x, data.wood_to[i].z) > 0.95:
			tall += 1
	check(tall == 0, "nothing tall close to the trench")

	# --- Cost.
	var triangles: int = 0
	var pieces: Array[Node] = field.get_node("Pieces").get_children()
	for m: MeshInstance3D in pieces:
		triangles += m.mesh.surface_get_array_index_len(0) / 3
	check(pieces.size() <= 20 and triangles < 45000, "%d pieces, %d triangles in all" % [pieces.size(), triangles])
	var before: Settings.Quality = Settings.quality
	for q in [[Settings.Quality.LOW, 60.0], [Settings.Quality.HIGH, 120.0]]:
		Settings.quality = q[0]
		Settings.changed.emit()
		check(is_equal_approx(field.plant_distance, q[1]) and is_equal_approx(field.plants_material.get_shader_parameter("fade_end"), q[1]),
				"quality %d: bushes up to %.0f m" % [q[0], q[1]])
	Settings.quality = before
	Settings.changed.emit()

	print("RESULT: %d failures" % fails)
	get_tree().quit(1 if fails else 0)


## Free space (m) between a tank route and a thing on the walking map.
func _clearance(line: PackedVector2Array, at: Vector3, size: Vector3) -> float:
	var best: float = INF
	var middle := Vector2(at.x, at.z)
	if size.y <= 0.0:
		for q in line:
			best = minf(best, q.distance_to(middle))
		return best - size.x
	var along := Vector2(cos(-size.z), sin(-size.z)) * size.x
	for q in line:
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, middle - along, middle + along)))
	return best - size.y
