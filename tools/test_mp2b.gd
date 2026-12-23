extends Node
## Automated test for MP2b: the fallen are put away in small steps (one job per frame), a group of Soviets
## comes out one man per frame, and the loading screen prepares the officer, the machine gunner and the sounds.

var fails := 0
var game: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame


func run() -> void:
	RunSave.active = false
	MobileBattle.active = true
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(1.0).timeout
	var p: Player = get_tree().get_first_node_in_group("players")
	p.god_mode = true
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	director.set_process(false)
	var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	var keeper := get_tree().get_first_node_in_group("body_keeper") as BodyKeeper
	var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
	spawner.set_process(false)

	# --- Prepared behind the loading screen ---
	check(SoldierMesh._cached.size() >= 3 and SoldierVisual._sources.size() >= 3, "rifleman, officer and machine gunner are built while loading (%d)" % SoldierMesh._cached.size())
	var sounds: Array[AudioStream] = ShaderWarmup.battle_sounds(get_tree())
	var seconds: float = 0.0
	for s in sounds:
		seconds += s.get_length()
	var arty := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
	check(sounds.has(arty.sound) and sounds.has(arty.warning_sound) and sounds.has(arty.close_sound), "the artillery's sounds are on the list")
	var plane: AudioStream = game.get_node("BackgroundSounds").sounds[0]
	check(sounds.has(plane), "…the plane too")
	check(ShaderWarmup._kept_sounds.size() == sounds.size(), "they were prepared and are kept (%d sounds, %.0f s)" % [sounds.size(), seconds])
	check(seconds < 150.0, "not more than ~55 MB unpacked (%.0f MB)" % (seconds * AudioServer.get_mix_rate() * 8.0 / 1048576.0))

	# --- A group comes out one man per frame ---
	spawner._queue = [["R", "O", "R", "R"], ["MG"]]
	spawner._left_to_spawn = 6
	var enemies: Node = spawner.enemies_root
	var before: int = enemies.get_child_count()
	spawner._spawn_group()
	check(spawner.alive_count == 4 and spawner._left_to_spawn == 2, "the whole group counts at once (%d alive)" % spawner.alive_count)
	check(enemies.get_child_count() == before, "…nobody is out yet")
	var one_each := true
	for i in 4:
		spawner._bring_out_next()
		one_each = one_each and enemies.get_child_count() == before + i + 1
	check(one_each and spawner._coming.is_empty() and spawner.alive_count == 4, "one man per call, 4 in all, still 4 alive")
	spawner._spawn_group()
	check(spawner.release_mg_teams_if_alone() == 0, "a man still to come: the MG teams are not sent forward")
	spawner._bring_out_next()
	spawner._bring_out_next()
	var gunner: Enemy = null
	for n in enemies.get_children():
		if n is Enemy and (n as Enemy).data.kind == EnemyData.Kind.MG_GUNNER:
			gunner = n
	check(gunner != null and is_instance_valid(gunner.mg_assistant) and gunner.mg_assistant.mg_gunner == gunner, "the gunner and his helper are linked")
	check(spawner.alive_count == 6, "6 alive")

	# --- Six fall together: one job per frame, everybody ends up in a batch ---
	var men: Array[Enemy] = []
	var visuals: Array[SoldierVisual] = []
	for n in enemies.get_children():
		if n is Enemy:
			var e := n as Enemy
			e.set_physics_process(false)
			var x: float = -8.0 + men.size() * 2.0
			e.global_position = Vector3(x, terrain.get_height(x, 10.0), 10.0)
			men.append(e)
			visuals.append(e.visual)
	keeper.set_process(false) # (the test runs it)
	await frames(3)
	for e in men:
		e.take_damage(1000.0, 1, e.global_position, Vector3.UP)
	await get_tree().create_timer(4.0).timeout
	check(spawner.alive_count == 0, "all six are dead, none counted twice (%d)" % spawner.alive_count)
	check(keeper.get_bodies().size() == 6 and keeper._to_pose.size() == 6, "six bodies wait to be put away (%d)" % keeper._to_pose.size())
	var seen := true
	for v in visuals:
		seen = seen and v._mesh != null and v._mesh.is_visible_in_tree()
	check(seen, "…and lie there with their own pictures meanwhile")
	var jobs := {"pose": 0, "glue": 0, "sink": 0}
	var gap := false
	var steps: int = 0
	while not keeper.is_idle() and steps < 500:
		keeper._work(0.0) # (0 ms: the smallest possible step)
		jobs[keeper.last_job] += 1
		steps += 1
		for v in visuals:
			var in_batch: bool = keeper._batch_of.has(v) and not keeper._to_glue.has(keeper._batch_of[v])
			gap = gap or (v._mesh == null and not in_batch)
	check(jobs.pose > 60, "a pose is frozen in many small steps (%d for six men)" % jobs.pose)
	check(jobs.glue == keeper.batch_count() and jobs.glue <= 2, "each batch is glued once, not once per man (%d)" % jobs.glue)
	check(not gap, "no body is ever missing from the picture")
	var verts: int = 0
	for b in keeper.get_batch_nodes():
		verts += (b.mesh as ArrayMesh).surface_get_array_len(0)
	var want: int = 0
	for v in visuals:
		want += (v.baked[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var numbers_ok := true
	for b in keeper.get_batch_nodes():
		var arrays: Array = (b.mesh as ArrayMesh).surface_get_arrays(0)
		var top: int = 0
		for n in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
			top = maxi(top, n)
		numbers_ok = numbers_ok and top == (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() - 1
	check(numbers_ok, "their triangles use every man's own corners")
	check(verts == want and want > 6000 and want < 12000, "all six are in the batches (%d corners)" % verts)

	# --- The same shape as Godot's skeleton gives (a corner that hangs on several bones too) ---
	var one: SoldierVisual = load("res://scenes/enemies/soviet_officer.tscn").instantiate().get_node("Visual")
	one.get_parent().remove_child(one)
	one.kind = EnemyData.Kind.OFFICER
	game.add_child(one)
	one._skeleton.set_bone_pose_rotation(SoldierMesh.Bone.SPINE, Quaternion(Vector3.RIGHT, 0.6))
	var src: Array = SoldierMesh.get_mesh(one.kind).surface_get_arrays(0)
	var sk: Skeleton3D = one._skeleton
	var worst: float = 0.0
	one.set_process(false)
	var expected := PackedVector3Array()
	for i in range(0, (src[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 7):
		var v := Vector3.ZERO
		for k in 4:
			var w: float = src[Mesh.ARRAY_WEIGHTS][i * 4 + k]
			var bone: int = src[Mesh.ARRAY_BONES][i * 4 + k]
			v += (sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse() * (src[Mesh.ARRAY_VERTEX][i] as Vector3)) * w
		expected.append(sk.transform * v)
	while not one.bake_step(0.0):
		pass
	for i in expected.size():
		worst = maxf(worst, expected[i].distance_to(one.baked[Mesh.ARRAY_VERTEX][i * 7]))
	check(worst < 0.002, "frozen in steps = the pose of his skeleton (worst %.4f m)" % worst)

	# --- The day change finishes everything at once ---
	var e7: Enemy = spawner._spawn_enemy(Vector3(0, 0, 0), Vector3(0, 0, 46))
	check(spawner.alive_count == 1, "a man outside a group counts himself")
	e7.set_physics_process(false)
	await frames(3)
	e7.take_damage(1000.0, 1, e7.global_position, Vector3.UP)
	await get_tree().create_timer(4.0).timeout
	check(not keeper.is_idle(), "one more waits")
	keeper.new_day()
	check(keeper.is_idle() and keeper.get_bodies().size() == 7, "the day change puts him away at once (%d bodies)" % keeper.get_bodies().size())

	MobileBattle.active = false
	print("RESULT: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	get_tree().quit(1 if fails else 0)
