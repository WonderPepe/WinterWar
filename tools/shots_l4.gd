extends Node
## L4: pictures of the log bunker (not part of the game). Saved in tools/shots/:
##   xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --path . --script tools/run.gd -- tools/shots_l4.gd b=8 only=gunner,door
## b = battle (its weather and light), only = some of the views, pre = file prefix.

var _out: String
var _game: Node
var _cam: Camera3D
func _ready() -> void:
	await get_tree().process_frame
	var pre := "l4_"
	var only := ""
	var battle := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("pre="): pre = a.substr(4)
		if a.begins_with("only="): only = a.substr(5)
		if a.begins_with("b="): battle = int(a.substr(2))
	_out = ProjectSettings.globalize_path("res://tools/shots/") + pre
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	_game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(_game)
	_game.get_node("PauseMenu").free()
	for i in 30:
		await get_tree().process_frame
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	RenderingServer.render_loop_enabled = false # needs --fixed-fps
	await get_tree().create_timer(4.0).timeout
	var wx = get_tree().get_first_node_in_group("weather")
	wx.set_process(false)
	wx._show_battle(battle)
	for n in _game.find_children("*", "CanvasLayer", true, false): n.visible = false
	var w := Vector3(0, -1.3, 0)
	_cam = Camera3D.new()
	_game.add_child(_cam)
	_cam.near = 0.03
	_cam.current = true
	p.global_position = Vector3(-30, -1.3, 66.0)
	var views := {
		"ent": [Vector3(2.75, 1.55, 65.0), Vector3(1.05, -0.05, 62.2), 58.0],
		"entd": [Vector3(1.2, 0.2, 64.75), Vector3(1.2, -0.12, 61), 62.0],
		"entin": [Vector3(-0.35, 0.25, 59.3), Vector3(1.15, -0.2, 61.8), 66.0],
		"photo": [Vector3(0.0, 0.12, 61.5), Vector3(0, 0.02, 57), 68.0],
		"door": [Vector3(1.2, 0.3, 63.4), Vector3(0.5, -0.15, 57), 70.0],
		"left": [Vector3(-2.2, 0.35, 61.4), Vector3(1.0, -0.25, 57), 75.0],
		"back": [Vector3(-1.6, 0.35, 57.4), Vector3(1.2, -0.3, 62), 78.0],
		"seam": [Vector3(1.5, 0.2, 59.2), Vector3(2.5, -0.1, 58.4), 60.0],
		"holes": [Vector3(0.9, 0.3, 58.6), Vector3(0.7, 0.2, 57.2), 60.0],
		"far": [Vector3(3, 1.6, 34), Vector3(0, 0.4, 57), 24.0],
		"rear": [Vector3(9, 2.6, 70), Vector3(0.5, 0.2, 61), 50.0],
		"front": [Vector3(3.0, 1.0, 53.0), Vector3(0.2, 0.55, 57.2), 60.0],
	}
	if "holes" in only:
		for q in [Vector3(2.5,-0.1,58.4), Vector3(2.5,-0.04,58.6), Vector3(2.5,0.07,58.2)]: get_tree().get_first_node_in_group("impact_effects").spawn_impact(q, Vector3.LEFT, "wood", null, true)
	if "holes" in only:
		for q in [Vector3(1.2,0.2,57.25), Vector3(0.9,0.3,57.25), Vector3(0.3,0.64,57.25)]: get_tree().get_first_node_in_group("impact_effects").spawn_impact(q, Vector3.BACK, "wood", null, true)
	for k in views:
		if only != "" and not (k in only.split(",")): continue
		await _view(views[k][0], views[k][1], k, views[k][2])
	print("draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if only == "" or "gunner" in only:
		_cam.current = false
		p.camera.current = true
		var gun = get_tree().get_first_node_in_group("mounted_guns")
		p.global_position = gun.exit_point.global_position
		await get_tree().create_timer(0.3).timeout
		p.input.look_yaw = 0.0
		p.input.look_pitch = 0.0
		p.input.request_interact()
		await get_tree().create_timer(1.2).timeout
		await _shot("gunner")
	get_tree().quit()
func _view(from: Vector3, to: Vector3, file: String, fov := 60.0, up := Vector3.UP) -> void:
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(to, up)
	await get_tree().create_timer(0.5).timeout
	await _shot(file)
func _shot(file: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + file + ".png")
	print("saved ", file, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	RenderingServer.render_loop_enabled = false
