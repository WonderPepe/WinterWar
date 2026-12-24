extends Node
## W5 pictures: the Maxim's handgrip and thumbs in the gunner's view, through the sights, close up, during a new belt.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --script tools/run.gd -- tools/shots_w5.gd
## Pictures go to the user data folder (w5_*.png).

var p: Player
var gun: MountedGun
var cam: Camera3D


func _ready() -> void:
	await get_tree().process_frame
	RunSave.active = false
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await _wait(1.0)
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	var dusk: Node = game.get_node("Dusk")
	dusk.set_process(false)
	dusk._show_battle(3)
	dusk._apply_blend(0.0)
	(game.get_node("HUD") as CanvasLayer).visible = false
	gun = get_tree().get_first_node_in_group("mounted_guns")
	p.global_position = gun.exit_point.global_position
	await get_tree().physics_frame
	await get_tree().physics_frame
	p.input.request_interact()
	await _wait(3.0)
	cam = Camera3D.new()
	cam.near = 0.02
	gun.pivot.add_child(cam)
	p.input.look_pitch = deg_to_rad(-3.0)
	await _wait(0.3)
	await _shot("hip_rest")
	await _close("rest")
	p.input.fire_held = true
	await _wait(0.5)
	await _shot("hip_fire")
	await _close("fire")
	p.input.aim_held = true
	p.input.look_pitch = 0.0
	await _wait(0.8)
	await _shot("sights_fire")
	p.input.aim_held = false
	p.input.fire_held = false
	await _wait(0.6)
	gun.ammo = 60
	gun.heat = 0.0
	gun.start_reload()
	var real := Time.get_ticks_msec()
	for t: float in [0.05, 0.2, 0.35, 0.6, 2.5, 5.4, 5.6, 5.8]:
		while Time.get_ticks_msec() - real < t * 1000.0:
			await get_tree().process_frame
		gun._reload_started = Time.get_ticks_msec() / 1000.0 - t # (exactly this moment, however slow the pictures are)
		p.camera.current = true
		await _shot("belt_%.2f_a" % t)
		gun._reload_started = Time.get_ticks_msec() / 1000.0 - t
		_look(Vector3(0.45, 0.42, 0.75), Vector3(0.05, 0.06, 0.3), 45.0)
		await _shot("belt_%.2f_b" % t)
	get_tree().quit()


func _close(n: String) -> void:
	_look(Vector3(0.17, 0.30, 0.80), Vector3(0, 0.05, 0.44), 32.0)
	await _shot("close_" + n)
	_look(Vector3(-0.32, 0.0, 0.70), Vector3(0, 0.02, 0.43), 34.0)
	await _shot("low_" + n)
	p.camera.current = true


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	cam.position = from
	cam.look_at(gun.pivot.to_global(at))
	cam.fov = fov
	cam.current = true


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://w5_%s.png" % n)
