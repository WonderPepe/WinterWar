extends Node
## Automated test for MB1: the touch controls + gyro of the mobile battle.
## With the switch off (desktop, campaign, co-op) the player gets nothing new; with it on: FIRE
## held / released, SIGHTS toggle, BELT, PAUSE, finger drag aims, fire + drag aims, two fingers at
## once, the sights slow the drag, a tap (= a mouse click) never fires, held upright → "Turn your
## phone sideways" + paused, the gyro mapping.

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


func new_game() -> Player:
	if game:
		game.queue_free()
		await frames(3)
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p := get_tree().get_first_node_in_group("players") as Player
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	return p


func touch(t: TouchControls, index: int, at: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = at
	ev.pressed = pressed
	t._input(ev)


func drag(t: TouchControls, index: int, at: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = at
	ev.relative = rel
	t._input(ev)


func run() -> void:
	Settings.difficulty = 1
	# --- Switch off: nothing new (desktop, campaign, co-op) ---
	TouchControls.active = false
	var p: Player = await new_game()
	check(p.get_node_or_null("Touch") == null and p.get_node_or_null("Gyro") == null, "switch off: no Touch / Gyro on the player")
	# --- Switch on: the mobile battle ---
	TouchControls.active = true
	p = await new_game()
	var t := p.get_node_or_null("Touch") as TouchControls
	check(t != null and p.get_node_or_null("Gyro") is GyroInput, "switch on: the player has Touch + Gyro")
	if t == null:
		_end()
		return
	var gun: MountedGun = null
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		gun = node as MountedGun
	gun.mount(p)
	await frames(5)
	check(p.get_mounted_gun() == gun, "on the Maxim")
	var pm := game.get_node("PauseMenu")
	check(not pm.is_open, "touch mode: the pause menu does not open by itself (no mouse lock on a phone)")
	var fire_at: Vector2 = t.fire_button.centre()
	var free_at: Vector2 = Vector2(400, 300)
	# A tap is also a mouse click: the gun must not fire from it.
	Input.action_press("fire")
	await frames(3)
	check(not p.input.fire_held, "a tap / mouse click does not fire in touch mode")
	Input.action_release("fire")
	# FIRE held / released
	touch(t, 0, fire_at, true)
	await frames(3)
	check(p.input.fire_held, "FIRE held → firing")
	touch(t, 0, fire_at, false)
	await frames(2)
	check(not p.input.fire_held, "FIRE released → stops")
	# SIGHTS toggle
	touch(t, 1, t.sights_button.centre(), true)
	touch(t, 1, t.sights_button.centre(), false)
	await frames(3)
	check(p.input.aim_held and t.sights_button.pressed, "SIGHTS tap → sights up")
	touch(t, 1, t.sights_button.centre(), true)
	touch(t, 1, t.sights_button.centre(), false)
	await frames(3)
	check(not p.input.aim_held, "SIGHTS tap again → sights down")
	# BELT
	touch(t, 2, t.reload_button.centre(), true)
	check(t._reload_requested, "BELT → a new belt asked for")
	touch(t, 2, t.reload_button.centre(), false)
	await frames(2)
	check(not t._reload_requested, "…and PlayerInput took it")
	# Drag on a free spot aims; left drag = turn left (yaw up)
	await frames(10)
	p.input.look_sensitivity_scale = 1.0
	var centre_yaw: float = p.input.look_yaw # the gun turns only ±35° – measure from the middle
	var yaw0: float = p.input.look_yaw
	touch(t, 3, free_at, true)
	drag(t, 3, free_at, Vector2(-100, 0))
	var turned: float = p.input.look_yaw - yaw0
	check(turned > 0.2, "drag left on a free spot → turns left (%.3f rad)" % turned)
	var pitch0: float = p.input.look_pitch
	drag(t, 3, free_at, Vector2(0, -60))
	check(p.input.look_pitch > pitch0, "drag up → looks up")
	touch(t, 3, free_at, false)
	# Sights slow the drag (the weapon sets look_sensitivity_scale) – small drags from the middle
	p.input.look_yaw = centre_yaw
	touch(t, 4, free_at, true)
	drag(t, 4, free_at, Vector2(-40, 0))
	var full: float = p.input.look_yaw - centre_yaw
	touch(t, 4, free_at, false)
	p.input.look_sensitivity_scale = 0.5
	p.input.look_yaw = centre_yaw
	touch(t, 4, free_at, true)
	drag(t, 4, free_at, Vector2(-40, 0))
	var slow: float = p.input.look_yaw - centre_yaw
	touch(t, 4, free_at, false)
	check(full > 0.1 and absf(slow - full * 0.5) < 0.005, "sights slow the drag (%.3f vs %.3f)" % [slow, full])
	# Fire + drag with the same finger; two fingers at once
	p.input.look_yaw = centre_yaw
	yaw0 = p.input.look_yaw
	touch(t, 5, fire_at, true)
	drag(t, 5, fire_at, Vector2(80, 0))
	await frames(2)
	check(p.input.fire_held and p.input.look_yaw < yaw0, "fire + drag on FIRE: fires and turns")
	yaw0 = p.input.look_yaw
	touch(t, 6, free_at, true)
	drag(t, 6, free_at, Vector2(-80, 0))
	await frames(2)
	check(p.input.fire_held and p.input.look_yaw > yaw0, "two fingers: one fires, the other aims")
	touch(t, 6, free_at, false)
	touch(t, 5, fire_at, false)
	await frames(2)
	check(not p.input.fire_held, "both fingers up → not firing")
	# PAUSE
	touch(t, 7, t.pause_button.centre(), true)
	await frames(3)
	touch(t, 7, t.pause_button.centre(), false)
	check(pm.is_open and get_tree().paused, "II → the pause menu opens")
	pm.resume()
	await frames(3)
	check(not get_tree().paused, "resume → back in the battle")
	# Held upright → "Turn your phone sideways" + paused
	var old_size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(400, 800)
	await frames(3)
	if get_tree().root.size.y > get_tree().root.size.x:
		check(t.turn_phone.visible and get_tree().paused, "upright → 'Turn your phone sideways' + paused")
		get_tree().root.size = old_size
		await frames(3)
		check(not t.turn_phone.visible and not get_tree().paused, "sideways again → playing")
	else:
		print("SKIP  upright check (this window can't be resized here)")
		get_tree().root.size = old_size
	# Gyro mapping (the owner's phone: alpha/beta/gamma = device x/y/z), sideways 90°
	var l: Vector2 = GyroInput.look_rate(Vector3(90, 0, 0), 90)
	check(l.y > 1.5 and absf(l.x) < 0.001, "gyro: turning left (alpha +) → yaw left")
	l = GyroInput.look_rate(Vector3(0, -90, 0), 90)
	check(l.x > 1.5 and absf(l.y) < 0.001, "gyro: tilting up (beta −) → look up")
	check(GyroInput.look_rate(Vector3(90, 0, 0), 270).y < -1.5, "gyro: 270° the other way round")
	check(GyroInput.look_rate(Vector3(0, 0, 90), 90).length() < 0.001, "gyro: turning around the screen does nothing")
	_end()


func _end() -> void:
	TouchControls.active = false
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
