extends Node
## MB1 lab (not part of the game): "Try the Maxim (touch)". Starts the battle with the real touch
## controls + gyro (TouchControls.active) and the phone profile that reached 32 fps in MB0b (12
## soldiers alive, physics 30/s, 540 lines, Low). The player sits on the bunker's Maxim (put back
## on it after a respawn). Nothing is measured; the player can die and the battle can be lost. When
## the battle scene is left (pause menu → Main menu, or the end screen), everything is put back.

const GAME_SCENE: String = "res://scenes/game.tscn"
const ENEMIES: int = 12
const LINES: int = 540

var _physics_default: int = 60
var _started: bool = false
var _player: Player
var _gun: MountedGun


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_physics_default = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 30
	TouchControls.active = true
	Settings.quality = Settings.Quality.LOW # in memory only – never saved
	Settings.resolution = Settings.Resolution.AUTO
	Settings.apply()


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	var in_battle: bool = scene != null and scene.scene_file_path == GAME_SCENE
	if _started and not in_battle and not get_tree().root.has_node("LoadingScreen"):
		_end()
		return
	if not in_battle:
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
	TouchControls.active = false
	Engine.physics_ticks_per_second = _physics_default
	get_tree().root.scaling_3d_scale = 1.0
	queue_free()
