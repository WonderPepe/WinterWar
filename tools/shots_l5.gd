extends Node
## L5: pictures of the trench (not part of the game). Saved in tools/shots/:
##   xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --path . --script tools/run.gd -- tools/shots_l5.gd b=4 only=a,e1
## b = battle (its weather and light), only = some of the views, pre = file prefix. Prints draw calls and triangles.

var _out: String
var _game: Node
var _cam: Camera3D


func _ready() -> void:
	await get_tree().process_frame
	var only := ""
	var battle := 4
	var pre := "l5_"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.substr(5)
		if a.begins_with("b="): battle = int(a.substr(2))
		if a.begins_with("pre="): pre = a.substr(4)
	_out = ProjectSettings.globalize_path("res://tools/shots/") + pre
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	_game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(_game)
	_game.get_node("PauseMenu").free()
	for i in 30: await get_tree().process_frame
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false); p.input.set_physics_process(false); p.god_mode = true
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	RenderingServer.render_loop_enabled = false # needs --fixed-fps
	await get_tree().create_timer(4.0).timeout
	var wx = get_tree().get_first_node_in_group("weather"); wx.set_process(false); wx._show_battle(battle)
	for n in _game.find_children("*", "CanvasLayer", true, false): n.visible = false
	_cam = Camera3D.new(); _game.add_child(_cam); _cam.near = 0.05; _cam.current = true
	p.global_position = Vector3(90, -1.3, 61)
	var v := {
		"warm": [Vector3(-34, 0.2, 61), Vector3(-29, -0.2, 61), 75.0],
		"a": [Vector3(-9.6, 0.2, 61.3), Vector3(-16, -0.35, 60.9), 75.0],
		"b": [Vector3(-46.9, 0.2, 62.2), Vector3(-52.0, -0.5, 63.1), 78.0],
		"c": [Vector3(57.2, 0.2, 59.5), Vector3(64, -0.4, 58.9), 75.0],
		"post": [Vector3(-23.5, 0.25, 58.9), Vector3(-23.5, -0.3, 55.5), 75.0],
		"comm": [Vector3(-40, 0.2, 64.2), Vector3(-40.6, -0.45, 70), 72.0],
		"crouch": [Vector3(-12.5, -0.45, 61.2), Vector3(-17, -0.75, 60.4), 75.0],
		"top": [Vector3(-13, 7, 69), Vector3(-15, -1, 60), 60.0],
		"front": [Vector3(-16, 1.2, 50), Vector3(-13, -0.1, 60), 60.0],
		"crate": [Vector3(-29.0, 0.2, 60.6), Vector3(-31.6, -0.6, 62.2), 75.0],
		"ramp": [Vector3(40.0, 0.2, 62.6), Vector3(80.0, -0.2, 64.0), 75.0],
		"exit": [Vector3(79.6, 0.2, 62.4), Vector3(80.2, -0.5, 68.0), 75.0],
		"exitup": [Vector3(80.0, 2.2, 74.0), Vector3(80.0, -0.8, 66.0), 65.0],
		"rearend": [Vector3(-40.5, 0.2, 102.5), Vector3(-40.0, -0.3, 109.0), 75.0],
		"rearup": [Vector3(-40.0, 2.2, 115.0), Vector3(-40.0, -0.8, 107.0), 65.0],
		"ramp1": [Vector3(80.6, 0.9, 69.6), Vector3(79.2, -0.6, 65.5), 75.0],
		"ramp2": [Vector3(-40.4, 1.5, 109.8), Vector3(-39.0, -0.4, 105.0), 75.0],
		"stub": [Vector3(1.6, 0.25, 65.2), Vector3(1.1, -0.35, 61.0), 75.0],
		"bend": [Vector3(4.0, 0.2, 63.8), Vector3(10.5, -0.4, 61.4), 75.0],
		"spur": [Vector3(51.0, 0.2, 61.2), Vector3(51.0, -0.5, 66.0), 75.0],
		"player": [Vector3(-14, 0.2, 60.6), Vector3(-16, 0.05, 40), 75.0],
		"playere": [Vector3(-73.5, 0.2, 60.1), Vector3(-76, 0.0, 40), 75.0],
		"e1": [Vector3(-76.0, 0.2, 63.2), Vector3(-70.5, -0.45, 59.0), 75.0],
		"e2": [Vector3(-38.0, 0.2, 64.2), Vector3(-45.0, -0.4, 63.6), 75.0],
		"e3": [Vector3(75.0, 0.2, 62.0), Vector3(83.0, -0.4, 64.0), 75.0],
		"h1": [Vector3(20.5, 0.2, 58.3), Vector3(15.0, -0.4, 61.4), 75.0],
		"h2": [Vector3(-18.5, 0.2, 59.8), Vector3(-10.0, -0.4, 61.2), 75.0],
		"ecr": [Vector3(-88.0, -0.45, 58.2), Vector3(-83.0, -0.7, 60.6), 75.0],
		"edge": [Vector3(-41.0, 1.4, 60.2), Vector3(-45.5, -0.5, 64.0), 65.0],
		"over": [Vector3(38, 6.5, 71), Vector3(47, -1, 60), 60.0],
		"efront": [Vector3(-46, 1.1, 50), Vector3(-44, 0.0, 62), 60.0],
	}
	for k in v:
		if only != "" and not (k in only.split(",")) and k != "warm": continue
		_cam.fov = v[k][2]; _cam.global_position = v[k][0]; _cam.look_at(v[k][1])
		await get_tree().create_timer(0.6).timeout
		RenderingServer.render_loop_enabled = true
		for i in (12 if k == "warm" else 4): await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out + k + ".png")
		print("saved ", k, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.render_loop_enabled = false
	get_tree().quit()
