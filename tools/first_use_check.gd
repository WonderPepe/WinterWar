extends Node
## WU1 check (not in tests.cfg): times the first use of each effect in the mobile battle. Run with a cold
## shader cache, like a phone opening the game:
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 640x360 \
##     --script tools/run.gd -- tools/first_use_check.gd
## Every "worst" should be close to "idle" (a first use that prepares a shader shows +200…700 ms).
var game: Node
func _ready() -> void:
	await get_tree().process_frame
	MobileBattle.active = true
	TouchControls.active = true
	RunSave.active = false
	NetworkManager.start_single_player()
	Settings.quality = Settings.Quality.LOW
	Settings.apply()
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(3.0).timeout
	print("warm-up still there: ", get_tree().get_first_node_in_group("shader_warmup"), " cam current: ", get_viewport().get_camera_3d())
	var p := get_tree().get_first_node_in_group("players") as Player
	var gun: MountedGun = get_tree().get_nodes_in_group("mounted_guns")[0]
	if p.get_mounted_gun() == null: gun.mount(p)
	var sp := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	sp.time_between_groups = 1000.0
	sp.process_mode = Node.PROCESS_MODE_DISABLED
	var fx := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	var front: Vector3 = gun.global_position + Vector3(0, 0.3, -6)
	await _measure("idle", func(): pass)
	var wfront: Vector3 = p.camera.global_position - p.camera.global_basis.z * 3.0
	await _measure("spray only snow", func(): fx._spawn_spray("snow", wfront, p.camera.global_basis.z, Vector3.UP))
	await _measure("spray only wood", func(): fx._spawn_spray("wood", wfront, p.camera.global_basis.z, Vector3.UP))
	await _measure("impact snow at warm-up spot", func(): fx.spawn_impact(wfront, p.camera.global_basis.z, "snow", null, true))
	await _measure("impact snow (warmed)", func(): fx.spawn_impact(front, Vector3.BACK, "snow", null, true))
	await _measure("impact wood (warmed)", func(): fx.spawn_impact(front, Vector3.BACK, "wood", null, true))
	var arty := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
	await _measure("shell 30 m", func(): arty.explode(gun.global_position + Vector3(4, -0.4, -30), 0.5))
	await _measure("shell 30 m again", func(): arty.explode(gun.global_position + Vector3(-4, -0.4, -30), 0.5))
	await _measure("hurt 10", func(): p.take_damage(10, 0, front, Vector3.UP); p.notify_hurt(front))
	await _measure("hurt again", func(): p.take_damage(10, 0, front, Vector3.UP); p.notify_hurt(front))
	await _measure("blood spray", func(): fx.spawn_blood(front, Vector3.BACK))
	await _measure("blood spray 2", func(): fx.spawn_blood(front, Vector3.BACK))
	await _measure("stain", func(): fx.spawn_stain(front - Vector3(0, 0.3, 0), Vector3.UP))
	await _measure("landing puff", func(): fx.spawn_landing_puff(front - Vector3(0, 0.3, 0), Vector3.UP))
	await _measure("maxim fire 1 s", func(): (p.get_node("Touch") as TouchControls).fire_held = true)
	(p.get_node("Touch") as TouchControls).fire_held = false
	await _measure("maxim fire again", func(): (p.get_node("Touch") as TouchControls).fire_held = true)
	(p.get_node("Touch") as TouchControls).fire_held = false
	sp.process_mode = Node.PROCESS_MODE_INHERIT
	sp.time_between_groups = 2.0
	await _measure("first group comes out", func(): pass, 6.0)
	var ens := get_tree().get_nodes_in_group("enemies")
	print("enemies: ", ens.size())
	for i in mini(3, ens.size()):
		var e := ens[i] as Enemy
		e.global_position = gun.global_position + Vector3(-2 + i * 2, -0.5, -12)
		await _measure("kill %d" % i, func(): e.take_damage(500.0, 1, e.global_position + Vector3.UP * 1.2, Vector3.UP))
		await _measure("  +3s (body kept)", func(): pass, 3.5)
	print("FIRST-USE DONE")
	get_tree().quit()
func _measure(what: String, f: Callable, secs: float = 1.2) -> void:
	await get_tree().create_timer(0.8).timeout
	var t0 := Time.get_ticks_usec(); var last := t0; var worst := 0.0; var sum := 0.0; var n := 0
	f.call()
	while Time.get_ticks_usec() - t0 < secs * 1000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec(); var ms := (now - last) / 1000.0; last = now
		worst = maxf(worst, ms); sum += ms; n += 1
	print("FU %-22s worst %4.0f ms  avg %3.0f" % [what, worst, sum / n])
