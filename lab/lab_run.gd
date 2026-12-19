extends Node
## MB0 / MB0b lab (not part of the game): the bunker test. Lives under the scene tree's root so it
## survives the change to the game scene. When the battle has loaded it puts the player on the
## bunker's Maxim (god mode), sets Low quality (in memory only), lets a rifleman attack play out
## like the benchmark, fires short bursts, lets the gyro (or a finger drag) turn the gun, and
## measures. `steps` is a series of setups measured one after another in the same battle (MB0b):
## soldiers alive, physics ticks per second, extras (bodies + hit effects) hidden, 3D lines.
## Each result has a CPU breakdown and the stutters with what happened around them.

const LabGyro = preload("res://lab/lab_gyro.gd")
const LAB_SCENE: String = "res://lab/mb0_lab.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"
const WARMUP: float = 3.0
const DRAG_RAD_PER_PX: float = 0.004
const SPIKE_MS: float = 80.0 ## A frame longer than this counts as a stutter.

## One setup: {name, enemies, physics, hide_extras, lines, seconds}.
var steps: Array[Dictionary] = [{"name": "Low", "enemies": 24, "physics": 60, "hide_extras": false, "lines": 0, "seconds": 60.0}]

var _started: bool = false
var _done: bool = false
var _step: int = -1
var _time: float = 0.0 ## Seconds in the current step.
var _fire_time: float = 0.0
var _player: Player
var _gun: MountedGun
var _waves: WaveSpawner
var _scene: Node
var _label: Label
var _layer: CanvasLayer
var _gyro_used: bool = false
var _load_seconds: float = 0.0
var _physics_default: int = 60
var _results := PackedStringArray()
# measured in the current step
var _frame_times := PackedFloat32Array()
var _sum := {}
var _max_draw_calls: float = 0.0
var _spikes: Array[Dictionary] = []
var _spawn_times := PackedFloat32Array() ## Seconds since the battle loaded, one per new soldier.
var _clock: float = 0.0 ## Seconds since the battle loaded.
var _alive_before: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_physics_default = Engine.physics_ticks_per_second
	Settings.quality = Settings.Quality.LOW # in memory only – never saved
	Settings.resolution = Settings.Resolution.AUTO
	Settings.apply()


func _process(delta: float) -> void:
	if _done:
		return
	if not _started:
		_try_start()
		return
	_clock += delta
	_time += delta
	_fire_time += delta
	var lab_script = load("res://lab/mb0_lab.gd")
	var g: Dictionary = LabGyro.read()
	var look: Vector2 = LabGyro.look_rate(g.rate, g.angle, lab_script.invert_yaw, lab_script.invert_pitch, lab_script.xyz_order)
	if look.length() > 0.001:
		_gyro_used = true
		_player.input.add_look(look.x * delta, look.y * delta)
	# Short bursts like the benchmark (the Maxim: 0.6 s every 2 s) – effects, sound, heat.
	_player.input.fire_held = fmod(_fire_time, 2.0) < 0.6
	_player.input.aim_held = false
	var s: Dictionary = steps[_step]
	if int(s.lines) > 0 and get_tree().root.size.y > 0:
		get_tree().root.scaling_3d_scale = clampf(float(s.lines) / get_tree().root.size.y, 0.25, 1.0)
	var alive: int = _alive()
	if _time > WARMUP:
		_measure(delta, alive)
	_alive_before = alive
	_label.text = "LAB BUNKER TEST  %d / %d: %s   %d / %d s   %d fps   (turn the phone or drag to aim)" % [_step + 1, steps.size(), s.name, int(_time), int(WARMUP + s.seconds), int(Engine.get_frames_per_second())]
	if _time >= WARMUP + float(s.seconds):
		_results.append(_step_result())
		if _step + 1 < steps.size():
			_begin_step(_step + 1)
		else:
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
	_waves = get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		_gun = node as MountedGun
	if _player == null or _waves == null or _gun == null or not _player.is_inside_tree():
		return
	_started = true
	_scene = scene
	_load_seconds = (Time.get_ticks_msec() - MainMenu.start_pressed_msec) / 1000.0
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
	_waves.max_waves = 0
	_waves.wave_list = [] # riflemen only, like the benchmark
	_waves.first_wave_delay = 0.0
	_waves._timer = 0.0
	_waves.group_size_min = 4
	_waves.group_size_max = 4
	_waves.time_between_groups = 0.0
	var enemies_root := scene.get_node_or_null("Enemies")
	if enemies_root:
		enemies_root.child_entered_tree.connect(func(_n: Node) -> void: _spawn_times.append(_clock))
	var vp_rid: RID = get_tree().root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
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
	_begin_step(0)


func _begin_step(i: int) -> void:
	_step = i
	_time = 0.0
	var s: Dictionary = steps[i]
	Engine.physics_ticks_per_second = int(s.physics)
	_waves.base_enemies = int(s.enemies)
	_waves.max_alive = int(s.enemies)
	# Fewer soldiers than now: the ones furthest away go (removed like the host removes a node).
	var living: Array[Enemy] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en and en.state != Enemy.State.DEAD:
			living.append(en)
	if living.size() > int(s.enemies):
		var here: Vector3 = _player.global_position
		living.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.global_position.distance_to(here) > b.global_position.distance_to(here))
		for k in living.size() - int(s.enemies):
			living[k].queue_free()
	for n in ["Bodies", "ImpactEffects"]:
		var node := _scene.get_node_or_null(n) as Node3D
		if node:
			node.visible = not bool(s.hide_extras)
	if int(s.lines) <= 0:
		Settings.apply() # back to the quality's own picture size
	_frame_times = PackedFloat32Array()
	_sum = {"draw_calls": 0.0, "primitives": 0.0, "physics_ms": 0.0, "process_ms": 0.0, "render_cpu_ms": 0.0, "render_gpu_ms": 0.0, "alive": 0.0}
	_max_draw_calls = 0.0
	_spikes = []


func _alive() -> int:
	var n: int = 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en and en.state != Enemy.State.DEAD:
			n += 1
	return n


func _measure(delta: float, alive: int) -> void:
	_frame_times.append(delta)
	var dc: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var vp_rid: RID = get_tree().root.get_viewport_rid()
	_sum.draw_calls += dc
	_sum.primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_sum.physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_sum.process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_sum.render_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu()
	_sum.render_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
	_sum.alive += alive
	_max_draw_calls = maxf(_max_draw_calls, dc)
	if delta * 1000.0 > SPIKE_MS:
		var spawned_near: int = 0
		for t in _spawn_times:
			if absf(t - _clock) < 0.35:
				spawned_near += 1
		_spikes.append({"ms": delta * 1000.0, "t": _time, "spawned": spawned_near, "died": maxi(_alive_before - alive, 0)})


func _step_result() -> String:
	var s: Dictionary = steps[_step]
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
	var frame_ms: float = total / n * 1000.0
	var steps_per_frame: float = float(s.physics) / maxf(avg_fps, 1.0)
	var physics_frame_ms: float = _sum.physics_ms / n * minf(steps_per_frame, float(Engine.max_physics_steps_per_frame))
	var size_3d: Vector2i = Vector2i((Vector2(get_tree().root.size) * get_tree().root.scaling_3d_scale).round())
	var verdict: String = "GOOD (≥ 30 fps)" if avg_fps >= 30.0 and low_fps >= 20.0 else ("BORDERLINE" if avg_fps >= 24.0 else "TOO SLOW")
	var with_spawn: int = 0
	var with_death: int = 0
	for sp in _spikes:
		if sp.spawned > 0:
			with_spawn += 1
		if sp.died > 0:
			with_death += 1
	var spike_list := PackedStringArray()
	for k in mini(_spikes.size(), 6):
		var sp: Dictionary = _spikes[k]
		spike_list.append("%.0f ms at %.0f s (%d spawned, %d fell)" % [sp.ms, sp.t, sp.spawned, sp.died])
	var lines: PackedStringArray = [
		"MB0b %s – %s" % [s.name, verdict],
		"Setup: %d soldiers alive (average %.1f), physics %d/s, extras %s, 3D %dx%d" % [int(s.enemies), _sum.alive / n, int(s.physics), "hidden" if s.hide_extras else "shown", size_3d.x, size_3d.y],
		"Average FPS: %.1f   1%% low FPS: %.1f   Worst frame: %.0f ms   Frame: %.1f ms   Frames: %d" % [avg_fps, low_fps, worst_ms, frame_ms, frames],
		"Engine frame %.1f ms: physics %.1f ms (%.1f per step × %.1f steps), rendering CPU %.1f ms, the rest (scripts, AI, animation, sound) ≈ %.1f ms   GPU: %s" % [_sum.process_ms / n, physics_frame_ms, _sum.physics_ms / n, steps_per_frame, _sum.render_cpu_ms / n, maxf(_sum.process_ms / n - physics_frame_ms - _sum.render_cpu_ms / n, 0.0), ("%.1f ms" % (_sum.render_gpu_ms / n)) if _sum.render_gpu_ms > 0.0 else "n/a"],
		"Draw calls: %.0f average, %.0f max   Triangles: %.0fk" % [_sum.draw_calls / n, _max_draw_calls, _sum.primitives / n / 1000.0],
		"Stutters over %.0f ms: %d (%d near a new soldier, %d when one fell)%s" % [SPIKE_MS, _spikes.size(), with_spawn, with_death, (": " + "; ".join(spike_list)) if spike_list.size() > 0 else ""],
	]
	return "\n".join(lines)


func _finish() -> void:
	_done = true
	_player.input.fire_held = false
	Engine.physics_ticks_per_second = _physics_default
	var g: Dictionary = LabGyro.read()
	var head: PackedStringArray = [
		"Load time: %.1f s   Video memory: %.0f MB   JS heap: %s" % [_load_seconds, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, LabGyro.heap_text()],
		"Gyro: %s, used to aim: %s" % [g.perm, "yes" if _gyro_used else "no"],
		"Godot %s – %s / %s" % [Engine.get_version_info().string, RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()],
		LabGyro.device_text(),
	]
	var text: String = "\n\n".join(_results) + "\n\n" + "\n".join(head)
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
