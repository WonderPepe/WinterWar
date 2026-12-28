extends Node
## L5: the trench dug in a hurry – log walls at the important places, half finished walls, bare earth. Only the picture
## is new: checks the pieces and their weight, that they have no collision, that the edge stays low towards the enemy and
## the loopholes free, that nothing reaches the camera, that a bullet in bare earth throws up soil, and climbing out.
##   godot --headless --path . --script tools/run.gd -- tools/test_l5.gd

const WALLS := preload("res://scripts/world/trench_walls.gd")

var fails := 0
var game: Node
var p: Player


func check(ok: bool, text: String) -> void:
	print(("  ok   " if ok else "FAIL   ") + text)
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	await get_tree().process_frame
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free() # it would hold the game (no mouse in a test)
	await frames(10)
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	var trench: Node3D = game.get_node("Level/Trench")

	# --- The pieces ---
	var pieces := trench.get_node("Pieces").get_children()
	var tris := 0
	var heaviest := 0
	var plain := true
	var corners := PackedVector3Array()
	for m: MeshInstance3D in pieces:
		var t := 0
		for s in m.mesh.get_surface_count():
			t += m.mesh.surface_get_array_index_len(s) / 3
			corners.append_array(m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		tris += t
		heaviest = maxi(heaviest, t)
		plain = plain and m.mesh.get_surface_count() == 2 and m.get_child_count() == 0 and not m.is_in_group("navigation_source") \
				and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and m.global_transform.is_equal_approx(Transform3D.IDENTITY)
	check(pieces.size() == 12 and plain, "12 pieces: two materials each, no collision, not walked on by the navmesh, no shadow pass")
	check(tris < 90000 and heaviest < 12000, "%d triangles in all (limit 90 000), at most %d in one piece (12 000)" % [tris, heaviest])
	check(trench.get_node("Collision").shape is ConcavePolygonShape3D, "the trench keeps its baked collision")
	var old: ArrayMesh = load("res://levels/baked/trench_mesh.res")
	var gone := true
	for s in old.get_surface_count():
		gone = gone and not old.surface_get_material(s).resource_path.contains("logs")
	check(gone and not trench.has_node("../EarthworkSnow/TrenchLips"), "the old flat walls and their snow edge are gone")

	# --- Where it stands: the walls seen from above ---
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/trench/wall_lines.json"))
	var out := 0.0 # how far anything at eye height (standing or crouching) reaches into the trench
	var out_at := Vector3.ZERO
	var enemy_edge := 0.0
	var highest := 0.0
	var in_hole := -9.0
	var posts := get_tree().get_nodes_in_group("fire_post")
	for v in corners:
		highest = maxf(highest, v.y)
		if v.y > 0.02:
			for post: Node3D in posts:
				if absf(v.x - post.global_position.x) < 0.6 and v.z > post.global_position.z - 0.75 and v.z < post.global_position.z + 0.15:
					in_hole = maxf(in_hole, v.y)
		if (v.y < -0.75 or v.y > 0.35) or (absf(absf(v.x) - 80.0) < 1.2 and v.z > 65.0) or v.z > 107.0:
			continue
		var q := Vector2(v.x, v.z)
		var best := 1e9
		var side := 0.0
		var toward := 0.0
		for l: Array in lines:
			if minf(l[0], l[2]) > v.x + 1.2 or maxf(l[0], l[2]) < v.x - 1.2 or minf(l[1], l[3]) > v.z + 1.2 or maxf(l[1], l[3]) < v.z - 1.2:
				continue
			var near := Geometry2D.get_closest_point_to_segment(q, Vector2(l[0], l[1]), Vector2(l[2], l[3]))
			var d := q.distance_to(near)
			if d < best:
				best = d
				side = (q - near).dot(Vector2(l[4], l[5]))
				toward = l[5]
		if best > 100.0:
			continue
		if side > 0.0 and best > out:
			out = best
			out_at = v
		if side < 0.0 and toward > 0.9: # a wall that faces the rear = on the enemy's side
			enemy_edge = maxf(enemy_edge, v.y)
	# The camera is at least 35 cm from the flat wall; it cuts away what is nearer than about 9 cm.
	check(out > 0.05 and out < 0.25, "nothing reaches the camera: at eye height at most %.2f m into the trench (at %s)" % [out, out_at])
	check(enemy_edge > 0.02 and enemy_edge < 0.16, "towards the enemy the edge is low: %.2f m (standing eyes: 0.20 m)" % enemy_edge)
	check(highest < 0.4, "the thrown-up soil at the back: at most %.2f m" % highest)
	check(posts.size() == 4 and in_hole < 0.03, "the 4 loopholes are free: highest thing in front of them %.2f m" % in_hole)

	# --- The same places in the builder and in the game ---
	var maker := FileAccess.get_file_as_string("res://tools/trench/make_mesh.py").replace(" ", "")
	check(maker.contains("LOGS=[(0.,17.5),(-31.,3.2)]+[(x,5.)forxinPOST_X];HALF=5.5;REAR_HALF=[(66.,1.5),(81.5,3.5)]") and maker.contains("POST_X=(-64.,-23.5,24.,64.)")
			and WALLS.LOGS == [Vector2(0, 17.5), Vector2(-31, 3.2), Vector2(-64, 5), Vector2(-23.5, 5), Vector2(24, 5), Vector2(64, 5)] and WALLS.HALF == 5.5
			and WALLS.REAR_HALF == [Vector2(66, 1.5), Vector2(81.5, 3.5)], "log walls stand where trench_walls.gd says")
	check(WALLS.zone(0, 63) == 2 and WALLS.zone(20, 60) == 2 and WALLS.zone(-50, 61) == 0 and WALLS.zone(-40, 81) == 1 and WALLS.zone(40, 95) == 0, "zones: logs at the bunker, bare earth between")

	# --- Bullets ---
	var fx := ImpactEffects.new()
	add_child(fx)
	await frames(2)
	for shot: Array in [[Vector3(-9, -0.4, 61.5), Vector3(-9, -0.4, 58.0), "wood", "a log wall"], [Vector3(-49.5, -0.4, 60.0), Vector3(-49.5, -0.4, 55.0), "earth", "bare earth"]]:
		var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(shot[0], shot[1], 1))
		var kind := "" if hit.is_empty() else ImpactEffects.surface_of(hit.collider, hit.normal)
		var got: Array = WALLS.hit(hit.position, hit.normal, kind) if kind != "" else [Vector3.ZERO, Vector3.UP, "nothing"]
		var moved: float = (got[0] - hit.position).dot(hit.normal) if kind != "" else 9.0
		check(got[2] == shot[2] and moved > -0.06 and moved < 0.08, "a bullet into %s: %s, %.0f mm in front of the flat wall" % [shot[3], got[2], moved * 1000.0])
		fx.spawn_impact(hit.position, hit.normal, kind)
		var flying := 0
		for s: CPUParticles3D in fx._sprays[shot[2]]:
			flying += 1 if s.emitting else 0
		check(flying == 1, "it throws up %s" % ("soil" if shot[2] == "earth" else "splinters"))
	var snow_hit: Array = WALLS.hit(Vector3(-50, 0.0, 40), Vector3.UP, "snow")
	check(snow_hit[2] == "snow", "the ground stays snow")

	# --- Getting out ---
	for x: float in [80.0, -80.0]:
		p.global_position = Vector3(x, -1.35, 64.4)
		p.velocity = Vector3.ZERO
		p.input.move_dir = Vector2(0, 1) # backwards = to the rear
		for i in 240:
			await get_tree().physics_frame
			if p.global_position.z > 70.2:
				break
		p.input.move_dir = Vector2.ZERO
		check(p.global_position.z > 69.5 and p.global_position.y > -0.2, "up the ramp at x = %.0f: at %s" % [x, p.global_position])

	print("RESULT: ", "OK (0 failures)" if fails == 0 else "FAILED (%d failures)" % fails)
	get_tree().quit(1 if fails > 0 else 0)
