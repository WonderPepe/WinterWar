extends Node
## MB1 lab (not part of the game): "Try the Maxim (touch)". Starts the battle with the real touch
## controls + gyro (TouchControls.active) and the phone profile that reached 32 fps in MB0b (12
## soldiers alive, physics 30/s, 540 lines, Low). The player sits on the bunker's Maxim (put back
## on it after a respawn). Nothing is measured; the player can die and the battle can be lost. When
## the battle scene is left (pause menu → Main menu, or the end screen), everything is put back.
## MB2: `battle = true` plays the real mobile battle instead (MobileBattle.active – the game does
## the rest itself); this node only switches it off again when the battle is left.

const GAME_SCENE: String = "res://scenes/game.tscn"
const ENEMIES: int = 12
const LINES: int = 540

var battle: bool = false ## MB2: the real mobile battle.
var _dips: Node = null ## MB4: the dip-finder (lab_dips.gd)
var _fps_label: Label
var _fps_frames: int = 0
var _fps_time: float = 0.0
var _fps_low: float = 999.0
var _physics_default: int = 60
var _started: bool = false
var _player: Player
var _gun: MountedGun


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if battle:
		MobileBattle.active = true
		_new_dips()
		return
	_physics_default = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 30
	TouchControls.active = true
	Settings.quality = Settings.Quality.LOW # in memory only – never saved
	Settings.resolution = Settings.Resolution.AUTO
	Settings.apply()


func _new_dips() -> void:
	if _dips:
		_dips.queue_free()
	_dips = (load("res://lab/lab_dips.gd") as GDScript).new()
	_dips.name = "LabDips"
	add_child(_dips)


## MB2 lab: a small frame-rate line (average of the last second, and the lowest second so far).
func _show_fps(delta: float) -> void:
	if _fps_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 90
		add_child(layer)
		_fps_label = Label.new()
		_fps_label.position = Vector2(120, 44)
		_fps_label.add_theme_font_size_override("font_size", 20)
		_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_fps_label.add_theme_constant_override("outline_size", 5)
		_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_fps_label)
	_fps_frames += 1
	_fps_time += delta
	if _fps_time >= 1.0:
		var fps: float = _fps_frames / _fps_time
		if _fps_frames > 5:
			_fps_low = minf(_fps_low, fps)
		_fps_label.text = "LAB  %d fps  (lowest second %d)" % [roundi(fps), roundi(_fps_low)]
		_fps_frames = 0
		_fps_time = 0.0


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	var in_battle: bool = scene != null and scene.scene_file_path == GAME_SCENE
	if _started and not in_battle and not get_tree().root.has_node("LoadingScreen"):
		_end()
		return
	if not in_battle:
		return
	if battle:
		_started = true
		_show_fps(_delta)
		if get_tree().root.has_node("LoadingScreen") and _dips and _dips.get("_shown"):
			_new_dips() # Play again: a fresh list for the new battle
		return
	if not _started:
		_try_start()
		return
	if get_tree().root.size.y > 0:
		get_tree().root.scaling_3d_scale = clampf(float(LINES) / get_tree().root.size.y, 0.25, 1.0)
	if is_instance_valid(_player) and not _player.is_dead and _player.get_mounted_gun() == null \
			and is_instance_valid(_gun) and _gun.user_id == 0:
		_gun.mount(_player) # after a respawn: back on the gun


func _try_start() -> void:
	_player = get_tree().get_first_node_in_group("players") as Player
	var waves := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		_gun = node as MountedGun
	if _player == null or waves == null or _gun == null or not _player.is_inside_tree():
		return
	_started = true
	_gun.mount(_player)
	waves.max_waves = 0
	waves.wave_list = [] # riflemen, like the MB0b test
	waves.base_enemies = ENEMIES
	waves.max_alive = ENEMIES
	waves.group_size_min = 4
	waves.group_size_max = 4


func _end() -> void:
	if battle:
		MobileBattle.active = false
		queue_free()
		return
	TouchControls.active = false
	Engine.physics_ticks_per_second = _physics_default
	get_tree().root.scaling_3d_scale = 1.0
	queue_free()
