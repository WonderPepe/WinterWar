extends Node
## F1: pictures of the battlefield -> tools/shots/f1_*.png. Needs a window (xvfb-run in the cloud), --fixed-fps 60:
##   … --script tools/run.gd -- tools/shots_f1.gd [b=battle] [only=eye,gap,…] [pre=name_] [live=seconds of a real attack]
##   [tl=how long before the picture the tanks start] [td=how far along their route] [tr=routes] [wv=wave] [q=0|1|2 quality] [mobile=1 the phone's battle]

const VIEWS := {
	"warm": [Vector3(-34, 0.2, 61), Vector3(-29, -0.2, 61), 75.0],
	"hip": [Vector3(-14, 0.25, 60.3), Vector3(-5, -1.6, 15), 75.0],
	"mosin": [Vector3(-14, 0.25, 60.3), Vector3(-5, -0.25, 15), 45.0],
	"scope": [Vector3(-14, 0.25, 60.3), Vector3(-1, -0.4, 15), 28.0],
	"slit": [Vector3(0, 0.35, 56.0), Vector3(2, -0.5, 15), 60.0],
	"gunner": [Vector3(0, 0.42, 57.0), Vector3(0.0, -0.5, 15), 55.0],
	"west": [Vector3(-60, 0.25, 60.2), Vector3(-40, -0.4, 15), 55.0],
	"east": [Vector3(46, 0.25, 61.4), Vector3(34, -0.4, 15), 45.0],
	"gap": [Vector3(-5.2, 1.5, 30.0), Vector3(4.6, 0.25, 14), 52.0],
	"stones": [Vector3(-41, 1.35, 31), Vector3(-29, -0.2, 17), 60.0],
	"low": [Vector3(15, 1.25, 22.5), Vector3(-8, 0.1, 15), 58.0],
	"crater": [Vector3(-12, 2.6, -6), Vector3(-2, -0.2, -22), 60.0],
	"far": [Vector3(-26, 3.4, -42), Vector3(6, -0.6, 10), 60.0],
	"side": [Vector3(95, 6.0, 20), Vector3(150, 0.0, -40), 70.0],
	"hill": [Vector3(-24, 9, 44), Vector3(6, -3.5, 0), 58.0],
	"broken": [Vector3(87, 2.4, 3.5), Vector3(80.5, 0.8, -4.5), 60.0],
	"broken2": [Vector3(-43, 4.6, -44), Vector3(-43, 2.6, -54), 60.0],
	"air": [Vector3(-30, 34, 78), Vector3(4, -6, -2), 65.0],
}

func _ready() -> void:
	await get_tree().process_frame
	var o := {"b": "3", "only": "", "pre": "f1_", "live": "0", "tl": "3", "td": "84", "tr": "1", "wv": "2", "q": "2", "mobile": "0"}
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			o[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var folder := ProjectSettings.globalize_path("res://tools/shots/")
	DirAccess.make_dir_recursive_absolute(folder)
	Settings.quality = int(o.q) as Settings.Quality
	Settings.apply()
	MobileBattle.active = o.mobile == "1"
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	for i in 30:
		await get_tree().process_frame
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	RenderingServer.render_loop_enabled = false # (waiting costs no drawing; needs --fixed-fps)
	await get_tree().create_timer(4.0).timeout
	var weather: DuskLight = get_tree().get_first_node_in_group("weather")
	weather.set_process(false)
	if not MobileBattle.active:
		weather._show_battle(int(o.b))
	for l: OmniLight3D in game.find_children("*", "OmniLight3D", true, false):
		l.visible = false
	for n in game.find_children("*ShaderWarmup*", "", true, false):
		n.set_process(false)
	var samples := game.find_child("ShaderSamples", true, false) as Node3D
	if samples:
		samples.visible = false
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 600.0
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(cam)
	p.global_position = Vector3(90, -1.3, 61)
	if float(o.live) > 0.0:
		p.global_position = Vector3(-14, -1.3, 60.3)
		p.visible = false
		get_tree().get_first_node_in_group("match_director").set_process(false)
		var spawner: WaveSpawner = get_tree().get_first_node_in_group("wave_spawner")
		spawner.time_between_groups = 1.0
		spawner.set("wave_number", int(o.wv) - 1)
		spawner.set_process(true)
		await get_tree().create_timer(maxf(float(o.live) - float(o.tl), 0.1)).timeout
		var tanks: TankSpawner = get_tree().get_first_node_in_group("tank_spawner")
		for r in o.tr.split(",", false):
			tanks.spawn_tank(int(r), 0.0)._distance = float(o.td)
		await get_tree().create_timer(float(o.tl)).timeout
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true
	for n in game.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	cam.current = true
	for k: String in VIEWS:
		if k != "warm" and o.only != "" and not k in o.only.split(","):
			continue
		cam.fov = VIEWS[k][2]
		cam.global_position = VIEWS[k][0]
		cam.look_at(VIEWS[k][1])
		await get_tree().create_timer(0.6).timeout
		RenderingServer.render_loop_enabled = true
		for i in (12 if k == "warm" else 4):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder + o.pre + k + ".png")
		print("saved %s: %d draw calls, %d triangles" % [k, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		RenderingServer.render_loop_enabled = false
	MobileBattle.active = false
	get_tree().quit()
