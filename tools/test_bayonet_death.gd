extends Node
## Test for MC4 "the dramatic bayonet death" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_bayonet_death.gd
## The 5 s scene: the camera looks down at the rifle, the hands go onto the Soviet's barrel, the eyes
## climb to his face, he pulls the bayonet out at 3.2 s (not before), the Finn sinks and dies at ~5 s,
## the picture is black. The mouse doesn't turn the view; other damage can't cut it short; killing
## the Soviet changes nothing; the HUD fades away and everything is back after the respawn.

var fails := 0
var game: Node
var p: Player
var terrain: TerrainGenerator
const SPOT := Vector3(-30.0, 0.0, 30.0)


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(k: int) -> void:
	for i in k:
		await get_tree().physics_frame


## Wait until the scene clock reaches `at` seconds.
func until(at: float) -> void:
	for i in 900: # (physics frames: 60 per second of real time)
		if p.bayonet_death.t >= at or not p.bayonet_death.is_active():
			return
		await get_tree().physics_frame


func on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.get_height(at.x, at.z) + 0.05, at.z)


## A Soviet 1.7 m in front, facing the player, with the bayonet already in him.
func stab() -> Enemy:
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = on_ground(SPOT + Vector3(0, 0, -1.7))
	e.attack_point = e.position
	e.rotation.y = PI
	game.get_node("Enemies").add_child(e, true)
	e.data = e.data.duplicate()
	e.data.damage = 0.0
	e.state = Enemy.State.HOLD
	e.hold_point = e.global_position
	e.barrage_hold_z = INF
	e.start_bayonet(p)
	for i in 300:
		await get_tree().physics_frame
		if p.is_bayoneted:
			break
	return e


func angle_to_point(point: Vector3) -> float:
	var cam: Camera3D = p.camera
	return rad_to_deg((-cam.global_basis.z).angle_to(point - cam.global_position))


func run() -> void:
	Settings.difficulty = 1
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(0.5).timeout
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	for n in ["AirRaid", "ArtilleryBarrage"]:
		var node := game.find_child(n, true, false)
		if node:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	terrain = get_tree().get_first_node_in_group("terrain")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await frames(2)
	p.respawn(Transform3D(Basis.IDENTITY, on_ground(SPOT)))
	p.input.look_yaw = 0.0
	p.input.look_pitch = 0.0
	await get_tree().create_timer(1.0).timeout
	var sfx: int = AudioServer.get_bus_index("SFX")
	var sfx_db: float = AudioServer.get_bus_volume_db(sfx)

	var e: Enemy = await stab()
	check(p.is_bayoneted and p.bayonet_death.is_active() and p.bayonet_death.soviet == e, "the scene starts when the bayonet goes in")
	await until(0.6)
	check(rad_to_deg(p.head.rotation.x) < -25.0, "0.6 s: looking down at the rifle (pitch %.0f°)" % rad_to_deg(p.head.rotation.x))
	p.input.look_pitch = 1.2 # (as if the mouse were moved up)
	await get_tree().process_frame
	check(rad_to_deg(p.head.rotation.x) < -25.0, "the mouse doesn't turn the view")
	await until(1.2)
	var grips: Array[Transform3D] = p.weapons.get_hand_grips()
	var muzzle: Vector3 = e.visual.muzzle.global_position
	check(grips.size() == 2 and grips[0].origin.distance_to(muzzle) < 0.4 and grips[1].origin.distance_to(muzzle) < 0.4,
			"1.2 s: both hands on the Soviet's barrel")
	var vitals := game.get_node("HUD/Vitals") as CanvasItem
	check(vitals.modulate.a < 0.1, "the HUD has faded away")
	check(not p.take_damage(500.0, -1, p.global_position, Vector3.UP) and not p.is_dead, "other damage can't cut the scene short")
	await until(3.0)
	check(e.bayonet_phase == Enemy.BayonetPhase.PIN, "3.0 s: he still holds the bayonet in")
	check(angle_to_point(e.global_position + Vector3.UP * 1.42) < 12.0, "…and the eyes are on his face (%.0f° off)" % angle_to_point(e.global_position + Vector3.UP * 1.42))
	check(AudioServer.get_bus_volume_db(sfx) < sfx_db - 5.0, "the battle sounds are fading")
	await until(3.45)
	check(e.bayonet_phase == Enemy.BayonetPhase.RECOVER, "3.2 s: he pulls the bayonet out")
	await until(3.65)
	check(p.weapons.get_hand_grips().is_empty(), "the hands have dropped")
	await until(4.1)
	check(p.head.position.y < 1.2 and not p.is_dead, "4.1 s: on his knees (eye %.2f m), alive" % p.head.position.y)
	var died_at: float = -1.0
	for i in 200:
		await get_tree().physics_frame
		if p.is_dead:
			died_at = p.bayonet_death.t
			break
	check(died_at > 4.7 and died_at < 5.4, "dead at ~5 s (%.2f)" % died_at)
	await get_tree().create_timer(0.3).timeout
	var hud := game.get_node("HUD") as HUD
	check(hud.bayonet_dark.modulate.a > 0.95, "the picture is black")
	check(p.head.position.y < 0.5 and absf(p.head.rotation.z) > 0.8, "lying on his side (eye %.2f, tilt %.0f°)" % [p.head.position.y, rad_to_deg(p.head.rotation.z)])
	# The respawn: everything back.
	p.respawn(Transform3D(Basis.IDENTITY, on_ground(SPOT)))
	p.input.look_pitch = 0.0
	await get_tree().create_timer(0.6).timeout
	check(not p.bayonet_death.is_active(), "after the respawn the scene is over")
	check(absf(AudioServer.get_bus_volume_db(sfx) - sfx_db) < 0.01, "the sounds are back")
	check(vitals.modulate.a > 0.99 and hud.bayonet_dark.modulate.a < 0.1, "the HUD is back, the picture clear")
	check(absf(p.head.rotation.y) < 0.01, "the view looks straight ahead again")
	for x in get_tree().get_nodes_in_group("enemies"):
		x.queue_free()
	await frames(2)

	# Killing the Soviet during the scene changes nothing.
	await get_tree().create_timer(1.0).timeout
	e = await stab()
	await until(1.0)
	e.take_damage(500.0, 1, e.global_position + Vector3.UP, Vector3.FORWARD)
	check(e.state == Enemy.State.DEAD, "the Soviet is killed at 1 s…")
	died_at = -1.0
	for i in 400:
		await get_tree().physics_frame
		if p.is_dead:
			died_at = p.bayonet_death.t
			break
	check(died_at > 4.7 and died_at < 5.4, "…the Finn still dies at ~5 s (%.2f)" % died_at)

	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
