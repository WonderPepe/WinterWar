extends Node
## L4: the log bunker built like the owner's photo (SA-kuva 65411). The picture is new, the walls you can't walk
## through are not: checks the model's size, the plank floor and the beams (new collision), that the firing hole
## and the door are as open as before, that the camera can't get into a post or a plank, bullet holes on the round
## logs, and that the weather's haze stays out of the room.
##   godot --headless --path . --script tools/run.gd -- tools/test_l4.gd

const ROOM := preload("res://scripts/world/bunker_room.gd")
const Z := 59.5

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


func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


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
	var bunker: Node3D = game.get_node("Level/Bunker")

	# --- The model ---
	var inside: MeshInstance3D = bunker.get_node("Inside")
	var outside: MeshInstance3D = bunker.get_node("Outside")
	var shadow: MeshInstance3D = bunker.get_node("Shadow")
	var tris := 0
	for m in [inside, outside]:
		tris += m.mesh.surface_get_array_index_len(0) / 3
		check(m.mesh.get_surface_count() == 1, "%s: one material = one draw call" % m.name)
		check(m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: throws no shadow itself" % m.name)
	check(tris < 20000, "the whole bunker stays light: %d triangles (limit 20 000)" % tris)
	check(shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and shadow.mesh.get_faces().size() / 3 <= 200, "plain boxes throw the shadow (%d triangles)" % (shadow.mesh.get_faces().size() / 3))
	var wood: Texture2D = inside.mesh.surface_get_material(0).get_shader_parameter("albedo_texture")
	check(wood == outside.mesh.surface_get_material(0).get_shader_parameter("albedo_texture"), "inside and outside share one picture sheet")
	check(not bunker.has_node("Mesh"), "the old box bunker is gone")

	# --- Floor and beams ---
	var floor_hit := ray(Vector3(-1.0, -0.5, Z), Vector3(-1.0, -2.0, Z))
	check(not floor_hit.is_empty() and absf(floor_hit.position.y + 1.37) < 0.005 and ImpactEffects.surface_of(floor_hit.collider, floor_hit.normal) == "wood", "plank floor: 3 cm above the ground, sounds like wood")
	var sill := ray(Vector3(1.2, -0.5, Z + 2.6), Vector3(1.2, -2.0, Z + 2.6))
	check(absf(sill.position.y + 1.37) < 0.005, "the planks reach through the doorway")
	for z: float in [-1.78, 0.05, 1.9]:
		var beam := ray(Vector3(0.6, 0.2, Z + z), Vector3(0.6, 1.2, Z + z))
		check(not beam.is_empty() and absf(beam.position.y - 0.695) < 0.01, "beam at %.2f: solid from below, 2.07 m above the floor" % z)

	# --- Firing hole and door: open like before ---
	var free := 0
	for x: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		for y: float in [0.14, 0.33, 0.51]:
			if ray(Vector3(x, y, Z - 2.0), Vector3(x, y, Z - 3.4)).is_empty():
				free += 1
	check(free == 15, "bullets pass the whole firing hole (%d of 15)" % free)
	check(not ray(Vector3(0.9, 0.3, Z - 2.0), Vector3(0.9, 0.3, Z - 3.4)).is_empty() and not ray(Vector3(0, 0.62, Z - 2.0), Vector3(0, 0.62, Z - 3.4)).is_empty(), "beside and above it the wall stops them")
	var seen := inside.mesh.generate_triangle_mesh()
	var out_mesh := outside.mesh.generate_triangle_mesh()
	var blocked := 0
	for deg: float in [-21.0, -10.0, 0.0, 10.0, 21.0]:
		for y: float in [0.2, 0.33, 0.5]:
			var from := Vector3(0.0, y, -2.15)
			var to := from + Vector3(sin(deg_to_rad(deg)), 0.0, -cos(deg_to_rad(deg))) * 1.2
			if seen.intersect_segment(from, to).size() > 0 or out_mesh.intersect_segment(from, to).size() > 0:
				blocked += 1
	check(blocked == 0, "no log or plank in the gunner's line of fire (%d of 15)" % blocked)

	# --- Walking: in from the trench, up to the gun, jumping under a beam ---
	p.global_position = Vector3(1.2, -1.3, 63.6)
	p.input.look_yaw = 0.0
	await frames(20)
	p.input.move_dir = Vector2(0, -1)
	await frames(130)
	p.input.move_dir = Vector2.ZERO
	await frames(10)
	check(p.global_position.z < Z + 0.5 and absf(p.global_position.y + 1.37) < 0.03 and not p.is_crouching, "a standing player walks in over the threshold onto the planks (z %.2f, y %.2f)" % [p.global_position.z, p.global_position.y])
	p.global_position = Vector3(0.9, -1.36, Z + 0.05)
	await frames(10)
	p.input.request_jump()
	var top := -9.0
	for i in 40:
		await get_tree().physics_frame
		top = maxf(top, p.camera.global_position.y)
	check(top < 0.66, "jumping under a beam: the head stops below it (eye at most %.2f m, beam 0.70)" % top)

	# --- The camera never gets inside a post, a plank or a log (its near edge is 5 cm away, the corners 9 cm) ---
	var worst := 9.0
	var where := Vector3.ZERO
	for eye_y: float in [0.22, -0.43]: # standing, crouching
		for i in 90:
			for side in 4:
				var t: float = lerpf(-1.0, 1.0, i / 89.0)
				var eye: Vector3 = [Vector3(-2.15, eye_y, 1.9 * t), Vector3(2.15, eye_y, 1.9 * t), Vector3(2.15 * t, eye_y, -1.9), Vector3(2.15 * t, eye_y, 1.9)][side]
				var out: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][side]
				if seen.intersect_segment(eye - out * 0.45, eye).size() > 0:
					worst = -1.0 # the eye is inside something
					where = eye
				for a in 24:
					var dir := out.rotated(Vector3.UP, TAU * a / 24.0)
					var hit := seen.intersect_segment(eye, eye + dir)
					if hit.size() > 0 and eye.distance_to(hit.position) < worst:
						worst = eye.distance_to(hit.position)
						where = hit.position
	check(worst > 0.08, "pressed against the walls the eye stays %.0f mm away from the wood (nearest at %.2v)" % [worst * 1000.0, where])

	# --- Bullet holes lie on the round logs ---
	var on := ROOM.on_the_logs(Vector3(2.5, -0.2, Z), Vector3.LEFT)
	check(absf(on[0].x - 2.444) < 0.002 and on[1].dot(Vector3.LEFT) > 0.999, "a hole in the middle of a log: 5.6 cm in front of the wall's plane")
	on = ROOM.on_the_logs(Vector3(2.5, -0.14, Z), Vector3.LEFT)
	check(on[0].x > 2.45 and on[1].y > 0.4, "higher on the log: further back, facing up a little")
	on = ROOM.on_the_logs(Vector3(30.0, -0.5, 61.0), Vector3.BACK)
	check(on[0] == Vector3(30.0, -0.5, 61.0) and on[1] == Vector3.BACK, "anywhere else nothing changes")
	var off := 0
	for i in 40: # the formula against the model itself
		var q := Vector3(2.5, -1.2 + i * 0.05, Z + 1.0)
		var want: Vector3 = ROOM.on_the_logs(q, Vector3.LEFT)[0]
		var hit := seen.intersect_segment(Vector3(1.9, q.y, 1.0), Vector3(2.6, q.y, 1.0))
		if hit.is_empty() or absf(hit.position.x - want.x) > 0.03:
			off += 1
	check(off == 0, "the holes' places fit the logs to within 3 cm (%d of 40 off)" % off)

	# --- No haze in the room ---
	var weather := get_tree().get_first_node_in_group("weather") as DuskLight
	weather.set_process(false)
	weather._show_battle(7)
	var env: Environment = (get_tree().get_first_node_in_group("world_environment") as WorldEnvironment).environment
	var mat: ShaderMaterial = inside.mesh.surface_get_material(0)
	check(is_equal_approx(mat.get_shader_parameter("haze_density"), env.fog_density) and mat.get_shader_parameter("haze_color") == env.fog_light_color, "from far away the room fades with the battle's own fog (%.4f)" % env.fog_density)
	var hazy := 0
	for thing in ["MaximMG", "AmmoCrateBunker"]:
		for m: MeshInstance3D in game.get_node("Level/" + thing).find_children("*", "MeshInstance3D", true, false):
			if not m.is_visible_in_tree() or m.mesh == null:
				continue
			for s in m.mesh.get_surface_count():
				var a := m.get_active_material(s) as BaseMaterial3D
				if a and not a.disable_fog and a.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
					hazy += 1
					print("    haze on ", m.get_path())
	check(ROOM.haze_for(Vector3(2.0, 0.2, 2.0), 0.035) == 0.0 and absf(ROOM.haze_for(Vector3(0, 0.5, -30.0), 0.035) - 0.65) < 0.01, "in the room no haze, from 30 m in thick fog 65 %")
	var table := (game.get_node("Level/MaximMG/Mount") as MeshInstance3D).get_active_material(0) as BaseMaterial3D
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.global_position = Vector3(0, 0.5, Z - 30.0)
	cam.current = true
	await get_tree().create_timer(0.3).timeout
	var far_haze: float = table.emission_energy_multiplier
	cam.global_position = Vector3(1.0, 0.2, Z + 1.0)
	await get_tree().create_timer(0.3).timeout
	check(absf(far_haze - 0.65) < 0.01 and table.emission_energy_multiplier == 0.0, "the gun table fades with the fog from outside (%.2f) and is clear from inside" % far_haze)
	cam.free()
	check(hazy == 0, "no grey veil on the gun, its table and the boxes")
	var trench_box: MeshInstance3D = get_tree().get_nodes_in_group("ammo_crates").filter(func(c: Node) -> bool: return c.name != &"AmmoCrateBunker")[0].get_node("BoxLower")
	check(not (trench_box.get_active_material(0) as BaseMaterial3D).disable_fog, "the crate in the trench keeps its haze")

	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
