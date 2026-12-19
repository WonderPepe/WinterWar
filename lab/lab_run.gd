extends Node
## MB0 lab (not part of the game): the bunker test. Lives under the scene tree's root so it
## survives the change to the game scene. When the battle has loaded it puts the player on the
## bunker's Maxim (god mode), sets Low quality (not saved), lets a 24-rifleman attack play out
## like the benchmark, fires short bursts, lets the gyro (or a finger drag) turn the gun, and
## measures 60 s. Then it shows the results and goes back to the lab page.

const LabGyro = preload("res://lab/lab_gyro.gd")
const LAB_SCENE: String = "res://lab/mb0_lab.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"
const WARMUP: float = 3.0
const DURATION: float = 60.0
const DRAG_RAD_PER_PX: float = 0.004
const ENEMIES: int = 24

var render_lines: int = 0 ## 0 = Low as it is; e.g. 540 = the 3D picture drawn at 540 lines.

var _started: bool = false
var _done: bool = false
var _time: float = 0.0
var _player: Player
var _gun: MountedGun
var _frame_times := PackedFloat32Array()
var _sum := {"draw_calls": 0.0, "primitives": 0.0, "physics_ms": 0.0}
var _max_draw_calls: float = 0.0
var _load_seconds: float = 0.0
var _gyro_used: bool = false
var _label: Label
var _layer: CanvasLayer
var _heap_start: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.quality = Settings.Quality.LOW # in memory only – never saved
	Settings.resolution = Settings.Resolution.AUTO
	Settings.apply()


func _process(delta: float) -> void:
	if _done:
		return
	if not _started:
		_try_start()
		return
	_time += delta
	var g: Dictionary = LabGyro.read()
	var lab_script = load("res://lab/mb0_lab.gd")
	var look: Vector2 = LabGyro.look_rate(g.rate, g.angle, lab_script.invert_yaw, lab_script.invert_pitch, lab_script.xyz_order)
	if look.length() > 0.001:
		_gyro_used = true
		_player.input.add_look(look.x * delta, look.y * delta)
	# Short bursts like the benchmark (the Maxim: 0.6 s every 2 s) – effects, sound, heat.
	_player.input.fire_held = fmod(_time, 2.0) < 0.6
	_player.input.aim_held = false
	if render_lines > 0 and get_tree().root.size.y > 0:
		get_tree().root.scaling_3d_scale = clampf(float(render_lines) / get_tree().root.size.y, 0.25, 1.0)
	if _time > WARMUP:
		_frame_times.append(delta)
		var dc: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_sum.draw_calls += dc
		_sum.primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_sum.physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_max_draw_calls = maxf(_max_draw_calls, dc)
	var fps: float = Engine.get_frames_per_second()
	_label.text = "LAB BUNKER TEST  %d / %d s   %d fps   (turn the phone or drag to aim)" % [int(_time), int(WARMUP + DURATION), int(fps)]
	if _time >= WARMUP + DURATION:
		_finish()


func _input(event: InputEvent) -> void:
	if _started and not _done and event is InputEventScreenDrag:
		var rel: Vector2 = (event as InputEventScreenDrag).relative
		_player.input.add_look(-rel.y * DRAG_RAD_PER_PX, -rel.x * DRAG_RAD_PER_PX)


## Waits until the battle scene is up, then sets the test up (as tools: Test mode / benchmark).
func _try_start() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != GAME_SCENE:
		return
	_player = get_tree().get_first_node_in_group("players") as Player
	var waves := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		_gun = node as MountedGun
	if _player == null or waves == null or _gun == null or not _player.is_inside_tree():
		return
	_started = true
	_load_seconds = (Time.get_ticks_msec() - MainMenu.start_pressed_msec) / 1000.0
	_heap_start = LabGyro.heap_text()
	var pause := scene.get_node_or_null("PauseMenu")
	if pause:
		pause.queue_free() # the lab controls the game itself
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	if director:
		director.set_process(false) # no winning / losing
	Enemy.spread_multiplier = 1.0
	Enemy.damage_multiplier = 1.0
	_player.god_mode = true
	_player.input.set_process(false) # the lab drives fire; the look comes from the gyro / drag
	_gun.mount(_player)
	waves.max_waves = 0
	waves.wave_list = [] # riflemen only, like the benchmark
	waves.first_wave_delay = 0.0
	waves._timer = 0.0
	waves.base_enemies = ENEMIES
	waves.max_alive = ENEMIES
	waves.group_size_min = 4
	waves.group_size_max = 4
	waves.time_between_groups = 0.0
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_label)


func _finish() -> void:
	_done = true
	_player.input.fire_held = false
	var frames: int = _frame_times.size()
	var total: float = 0.0
	for ft in _frame_times:
		total += ft
	var sorted := _frame_times.duplicate()
	sorted.sort()
	var n: float = maxf(frames, 1)
	var avg_fps: float = frames / maxf(total, 0.001)
	var low_fps: float = 1.0 / maxf(sorted[int(frames * 0.99)], 0.0001) if frames > 0 else 0.0
	var worst_ms: float = sorted[frames - 1] * 1000.0 if frames > 0 else 0.0
	var g: Dictionary = LabGyro.read()
	var size_3d: Vector2i = Vector2i((Vector2(get_tree().root.size) * get_tree().root.scaling_3d_scale).round())
	var verdict: String = "GOOD (≥ 30 fps)" if avg_fps >= 30.0 and low_fps >= 20.0 else ("BORDERLINE" if avg_fps >= 24.0 else "TOO SLOW")
	var lines: PackedStringArray = [
		"MB0 bunker test – %s – %s" % [("Low, %d lines" % render_lines) if render_lines > 0 else "Low", verdict],
		"Average FPS: %.1f   1%% low FPS: %.1f   Worst frame: %.0f ms   Frames: %d" % [avg_fps, low_fps, worst_ms, frames],
		"Draw calls: %.0f average, %.0f max   Triangles: %.0fk   Physics: %.2f ms/frame" % [_sum.draw_calls / n, _max_draw_calls, _sum.primitives / n / 1000.0, _sum.physics_ms / n],
		"3D picture: %dx%d (window %dx%d)   Load time: %.1f s" % [size_3d.x, size_3d.y, get_tree().root.size.x, get_tree().root.size.y, _load_seconds],
		"Video memory: %.0f MB   JS heap: start %s, end %s" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _heap_start, LabGyro.heap_text()],
		"Gyro: %s, used to aim: %s, invert left/right %s, up/down %s, standard axis order %s" % [g.perm, "yes" if _gyro_used else "no", load("res://lab/mb0_lab.gd").invert_yaw, load("res://lab/mb0_lab.gd").invert_pitch, not load("res://lab/mb0_lab.gd").xyz_order],
		"Godot %s – %s / %s" % [Engine.get_version_info().string, RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()],
		LabGyro.device_text(),
	]
	var text: String = "\n".join(lines)
	print("LAB RESULTS\n", text)
	var lab_script = load("res://lab/mb0_lab.gd")
	lab_script.last_results = text + ("\n\n" + lab_script.last_results if lab_script.last_results != "" else "")
	# Back to the lab page (not the main menu): stop the battle, close the offline "connection".
	get_tree().current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	NetworkManager.close_connection()
	get_tree().paused = false
	get_tree().root.scaling_3d_scale = 1.0
	get_tree().change_scene_to_file(LAB_SCENE)
	queue_free()
