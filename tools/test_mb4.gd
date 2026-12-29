extends Node
## Automated test for MB4: the harder mobile battle and the lab dip-finder.

const OPEN_LANE := preload("res://tools/open_lane.gd")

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


func new_game() -> void:
	if game:
		game.queue_free()
		await frames(5)
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(0.6).timeout


func player() -> Player:
	return get_tree().get_first_node_in_group("players") as Player


func director() -> MatchDirector:
	return get_tree().get_first_node_in_group("match_director") as MatchDirector


func spawner() -> WaveSpawner:
	return get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner


func gun() -> MountedGun:
	var g: MountedGun = null
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		g = node as MountedGun
	return g


func run() -> void:
	Settings.difficulty = 1
	RunSave.active = false
	# --- Campaign: the Maxim's receiver box is there, Soviets aim at the chest ---
	MobileBattle.active = false
	await new_game()
	check(not (gun().get_node("GunCollision") as CollisionShape3D).disabled, "campaign: the gun's collision box as before")
	var arty_c := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
	check((arty_c._blasts[0][2] as CPUParticles3D).amount == 40, "campaign: the blast as before (40 clods)")
	check(spawner().time_between_groups == 4.0, "campaign: groups every 4 s as before")
	# --- Mobile battle ---
	MobileBattle.active = true
	await new_game()
	var d: DifficultyData = load(MobileBattle.DATA)
	var counts: Array = []
	for w: WaveData in d.waves:
		counts.append([w.riflemen, w.officers, w.mg_teams, w.barrage])
	check(counts == [[10, 0, 0, false], [12, 1, 0, false], [14, 1, 1, true], [16, 2, 2, false], [22, 3, 2, true]], "waves 10 · 12+1O · 14+1O+1MG+barrage · 16+2O+2MG · 22+3O+2MG+barrage")
	check(is_equal_approx(Enemy.spread_multiplier, 0.85) and is_equal_approx(Enemy.damage_multiplier, 1.0), "Soviets aim 15 % tighter, normal damage")
	check(spawner().time_between_groups == 2.0 and spawner().group_size_max == 4 and spawner().max_alive == 12, "groups every 2 s, 3–4 men, 12 alive")
	check((gun().get_node("GunCollision") as CollisionShape3D).disabled, "the receiver box no longer hides the gunner")
	var dusk := get_tree().get_first_node_in_group("weather") as DuskLight
	await get_tree().create_timer(0.5).timeout
	var fog: float = dusk._env.fog_density
	check(fog > 0.0 and is_equal_approx(Enemy.visibility_limit, MobileBattle.FOG_SIGHT / fog), "the Soviets see as far as the fog lets you (%.0f m)" % Enemy.visibility_limit)
	check(Enemy.visibility_limit < 100.0, "in the morning fog that's less than the campaign's 120 m (on the small screen)")
	# MB4d: the blast is lighter on a phone – no flash light, half the clouds, warmed up and cleared again.
	var arty := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
	var b0: Array = arty._blasts[0]
	check((b0[2] as CPUParticles3D).amount == 20 and (b0[3] as CPUParticles3D).amount == 15, "half the earth / snow puffs")
	var gpos: Vector3 = gun().global_position + Vector3(0, 0, -8)
	arty.show_explosion(gpos, 0.0, 0.55, 30.0, 0.8)
	check(not (arty._blasts[arty._next_blast - 1 if arty._next_blast > 0 else arty._blasts.size() - 1][1] as OmniLight3D).visible, "no flash light in the mobile battle")
	arty.warm_up_blast(gpos)
	await frames(3)
	arty.clear_warm_up()
	await frames(2)
	check(not (b0[0] as MeshInstance3D).visible and not (b0[2] as CPUParticles3D).emitting, "the warm-up blast is cleared away")
	var p := player()
	check(p.get_mounted_gun() != null, "gunner on the gun")
	var touch := p.get_node("Touch") as TouchControls
	touch.crouch_on = false
	await frames(3)
	check(not MobileBattle.covers_gunner(p), "upright on the gun: bullets can reach him")
	# a Soviet straight in front, 40 m out, upright gunner: a clear line to his head
	var space := get_tree().root.get_world_3d().direct_space_state
	var terrain := get_tree().get_first_node_in_group("terrain") as TerrainGenerator
	var from: Vector3 = gun().global_position + Vector3(0, 0, -40)
	from.x = OPEN_LANE.x_near(get_tree(), from.x, from.z, 52.0, 1.5, 1.5, 0.3) # (F1: beside the tank stones)
	from.y = terrain.get_height(from.x, from.z) + 1.5
	var q := PhysicsRayQueryParameters3D.create(from, p.head.global_position, Tank.BULLET_MASK)
	var h := space.intersect_ray(q)
	check(not h.is_empty() and h.collider == p, "a shot from 40 m in front reaches the upright gunner's head")
	touch.crouch_on = true
	for i in 6: # physics steps (30 a second here), not pictures: 3 quick pictures can pass without a single step
		await get_tree().physics_frame
	check(MobileBattle.covers_gunner(p), "ducked on the gun: safe from bullets")
	touch.crouch_on = false
	# --- The lab dip-finder makes its list ---
	var dips: Node = (load("res://lab/lab_dips.gd") as GDScript).new()
	add_child(dips)
	await frames(10)
	var text: String = dips.results_text()
	check(text.begins_with("Build:") and text.contains("MB4 dip-finder") and text.contains("Seconds below 20 fps"), "dip-finder makes its list")
	director()._on_wave_cleared(5)
	await get_tree().create_timer(4.0).timeout
	check(game.get_node_or_null("HUD/EndScreen/LabDips") != null, "the list + Copy on the end screen")
	dips.queue_free()
	game.queue_free()
	game = null
	await frames(5)
	MobileBattle.active = false
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
