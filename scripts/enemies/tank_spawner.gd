class_name TankSpawner
extends Node
## Brings tanks onto the field (host only). Tanks are added under `tanks_root`; the
## MultiplayerSpawner "TankNodeSpawner" then creates them on the other computers too.
##
## T1: the debug keys use it (F9 = a tank on a random route, F10 = knock out the nearest
## one; editor builds only). T3: the WaveSpawner sends tanks with the waves (WaveData.tanks);
## they start in the forest. Old wrecks are cleared away while the day screen is black.

signal tank_spawned(tank: Tank)

@export var tank_scene: PackedScene
@export var heavy_tank_scene: PackedScene ## T7: the SMK (`WaveData.heavy_tanks`, battle 3 only).
@export var heavy_route: int = 1 ## T7: ...always takes this route (1 = the middle one, TankRoute2).
@export var tanks_root: Node3D
@export var crew_scene: PackedScene ## T2: the crew who bail out of a burning tank (riflemen).
@export var crew_root: Node3D ## ...are added here (Game/Enemies, replicated by its spawner).
@export var forest_approach_m: float = 40.0 ## T3: wave tanks start this far back in the forest.
@export var max_wrecks: int = 3 ## T3: older wrecks are removed (behind the black day screen).

## T7 (host): the route kept free for this battle's heavy tank (-1 = none). Other tanks don't take it.
var reserved_route: int = -1

var _count: int = 0
var _rng := RandomNumberGenerator.new()
var _wreck_check: float = 0.0


func _ready() -> void:
	add_to_group("tank_spawner")
	_rng.randomize()


## All drawn tank routes (Path3D nodes in the group "tank_route"), in name order.
func get_routes() -> Array[Path3D]:
	var list: Array[Path3D] = []
	for node in get_tree().get_nodes_in_group("tank_route"):
		if node is Path3D:
			list.append(node)
	list.sort_custom(func(a: Path3D, b: Path3D) -> bool: return String(a.name) < String(b.name))
	return list


## Host: a new tank at the start of a route (-1 = a random free one). `approach_m` > 0 starts
## it that far back in the forest (T3 wave tanks). `heavy` = the SMK (T7). Returns it (or null).
func spawn_tank(route_index: int = -1, approach_m: float = 0.0, heavy: bool = false) -> Tank:
	var scene: PackedScene = heavy_tank_scene if heavy else tank_scene
	if not multiplayer.is_server() or scene == null or tanks_root == null:
		return null
	var routes := get_routes()
	if routes.is_empty():
		push_warning("TankSpawner: no Path3D in the group 'tank_route'")
		return null
	if route_index < 0 or route_index >= routes.size():
		route_index = _pick_route(routes)
	var tank: Tank = scene.instantiate()
	_count += 1
	tank.name = "Tank%d" % _count
	tank.route = routes[route_index]
	tank.forest_approach_m = approach_m
	tank.crew_scene = crew_scene
	tank.crew_root = crew_root
	tanks_root.add_child(tank, true)
	tank_spawned.emit(tank)
	return tank


## A random route with no tank on it at all – not even a wreck or a burning tank, because a new
## tank would drive into (or on top of) it and be hard to hit. If every route has a wreck, the
## route with the OLDEST wreck is cleared (its wrecks are removed) and used. Routes with a living
## tank are only used when there is nothing else (debug keys).
func _pick_route(routes: Array[Path3D]) -> int:
	var free: Array[int] = []
	for i in routes.size():
		if i != reserved_route and _tanks_on_route(routes[i]).is_empty():
			free.append(i)
	if not free.is_empty():
		return free[_rng.randi() % free.size()]
	# No empty route: take the one whose newest tank is the oldest, if it holds only wrecks.
	var best: int = -1
	var best_newest: int = 0
	for i in routes.size():
		if i == reserved_route:
			continue
		var newest: int = 0
		var only_wrecks: bool = true
		for t in _tanks_on_route(routes[i]):
			if not t.is_destroyed():
				only_wrecks = false
			newest = maxi(newest, String(t.name).trim_prefix("Tank").to_int())
		if only_wrecks and (best < 0 or newest < best_newest):
			best = i
			best_newest = newest
	if best >= 0:
		for t in _tanks_on_route(routes[best]):
			t.queue_free() # only wrecks; the MultiplayerSpawner removes them everywhere
		return best
	return _rng.randi() % routes.size()


## Every tank (living, burning or wreck) that belongs to `route`.
func _tanks_on_route(route: Path3D) -> Array[Tank]:
	var list: Array[Tank] = []
	for node in get_tree().get_nodes_in_group("tanks"):
		var t := node as Tank
		if t and not t.is_queued_for_deletion() and t.route == route:
			list.append(t)
	return list


## Host: a wave tank (T3): from the forest, on a free route.
func spawn_wave_tank() -> Tank:
	return spawn_tank(-1, forest_approach_m)


## Host (T7): the SMK, from the forest, on its own route. An old wreck there is taken away first.
func spawn_heavy_tank() -> Tank:
	var routes := get_routes()
	if heavy_route >= 0 and heavy_route < routes.size():
		for t in _tanks_on_route(routes[heavy_route]):
			if t.is_destroyed():
				t.queue_free()
	return spawn_tank(heavy_route, forest_approach_m, true)


## Tanks still in the fight (not burning, not a wreck).
func get_living_tanks() -> Array[Tank]:
	var list: Array[Tank] = []
	for node in get_tree().get_nodes_in_group("tanks"):
		var t := node as Tank
		if t and not t.is_queued_for_deletion() and not t.is_knocked_out():
			list.append(t)
	return list


## Host (T3): keeps at most `max_wrecks` wrecks on the field. The oldest go while the day
## screen is black, so nobody sees them vanish (or at once with `now`, e.g. a new wave).
func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_wreck_check -= delta
	if _wreck_check > 0.0:
		return
	_wreck_check = 0.5
	var screen: Node = get_tree().get_first_node_in_group("day_screen")
	if screen and screen.has_method("is_black") and screen.is_black():
		clear_old_wrecks()


## Host: removes the oldest wrecks above `max_wrecks`. Returns how many were removed.
func clear_old_wrecks() -> int:
	var wrecks: Array[Tank] = []
	for node in get_tree().get_nodes_in_group("tanks"):
		var t := node as Tank
		if t and t.is_destroyed() and not t.is_queued_for_deletion():
			wrecks.append(t)
	if wrecks.size() <= max_wrecks:
		return 0
	# Tank names count up (Tank1, Tank2…): the lowest numbers are the oldest.
	wrecks.sort_custom(func(a: Tank, b: Tank) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	var removed: int = 0
	for i in wrecks.size() - max_wrecks:
		wrecks[i].queue_free() # the MultiplayerSpawner removes it on the other computers too
		removed += 1
	return removed


## Host (debug): knock out the living tank nearest to `pos`. Returns true if there was one.
func destroy_nearest(pos: Vector3) -> bool:
	if not multiplayer.is_server():
		return false
	var best: Tank = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("tanks"):
		var t := node as Tank
		if t and not t.is_destroyed() and t.global_position.distance_to(pos) < best_d:
			best = t
			best_d = t.global_position.distance_to(pos)
	if best:
		best.destroy()
	return best != null
