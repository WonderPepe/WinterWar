class_name MobileBattle
extends Node
## MB2: the mobile battle – one battle on the bunker's Maxim, for phones (plan: project doc
## `claude/plan-mobile-bunker-battle.md`, section 13). Game child "MobileBattle", made in code by
## Game ONLY when `MobileBattle.active` (MB2: a lab button, MB3: the phone menu). The campaign,
## the desktop and co-op never make it.
##
## - The battle's waves come from `DATA` (a DifficultyData, read by the MatchDirector): 5 waves to
##   dusk, no tanks, artillery in waves 3 and 5. "Got past" (a Soviet in the trench) replaces the
##   trench countdown; `trench_limit` (5) got past = the line is broken; the gunner's death too.
## - The field of fire: the Maxim turns only ±21° in the bunker slit. The level's spawn and
##   attack markers are moved into that wedge, so every Soviet comes out of the forest inside it
##   and marches to a gate just in front of the bunker; only the last rush into the trench beside
##   the bunker leaves it.
## - The player starts on the Maxim; after throwing a grenade back he is put back on it.
## - Phone profile while it runs (from MB0b): physics 30/s, 3D 540 lines, Low quality – in memory
##   only, the saved settings are never touched; everything is put back when the battle closes.

static var active: bool = false

const DATA: String = "res://resources/battles/mobile_bunker.tres"
const WEATHER_START: int = 9 ## 13 February 1940 = the campaign's battle 9 (low cloud and fog)…
const WEATHER_END: int = 10 ## …turning towards battle 10's dusk as the waves are held.
const DATE: String = "13 February 1940" ## Owner (19 Dec).
# MB3 – the owner's texts (19–20 Dec 2026), as written – don't reword.
const NAME: String = "Defend soviets attack, survive the waves"
const WIN_TEXT: String = "soviets attacks survived, Summa will hold."
const LOSE_TEXT: String = "The line is broken."
const TIP: String = "Turn the phone to aim. Try to not overheat Maxim. Crouch when the shells come. Survive."
const NOTE_LINE_2: String = "This is a simplified mobile version: one battle on the Maxim. The full game needs a computer."
const PHOTO: String = "res://assets/photos/sa_kuva_144604.jpg"
const FULL_GAME_URL: String = "https://wonderpepe.github.io/WinterWar/"
## The phone's own little file: best result + "the first-time hints were shown" (never the campaign's run).
const SAVE_PATH: String = "user://mobile.cfg"
const PHYSICS_TICKS: int = 30
const RENDER_LINES: int = 540
const MAX_ALIVE: int = 12
const TIME_BETWEEN_WAVES: float = 8.0
## MB4b (owner: "they shoot before I can see them in the fog"): the Soviets see only as far as the player
## can make a soldier out on the small screen: sight (m) = FOG_SIGHT / fog density, where ~20 % of the soldier
## still shows through the fog (1.6; the campaign's 120 m for battle 9 was ~10 % on High).
const FOG_SIGHT: float = 1.6
## The fog's base density (× the weather's fog_scale) – the High preset's thinner fog instead of Low's 0.006,
## so the soldiers on the small screen can be seen a bit farther (≈ 84 m at the start, ≈ 300 m when it clears).
const FOG_BASE: float = 0.0035
# MB4 (owner: "too easy" – nobody got close): constant pressure and a quicker rush.
const TIME_BETWEEN_GROUPS: float = 2.0 ## (campaign 4 s) – the field is always full (12 alive)
const GROUP_SIZE_MIN: int = 3
const GROUP_SIZE_MAX: int = 4
static var assault_hold_scale: float = 0.5 ## the wait at the gate before the rush (Enemy; a var for tools/balance_mb4.gd)
## Effect pools in this battle (ImpactEffects reads them; the campaign keeps 64 / 16 / 12 / 8).
const FX_HOLES: int = 12
const FX_SMOKE: int = 6
const FX_FLASHES: int = 6
const FX_SPRAYS: int = 3
const GRENADE_DUCKED_DAMAGE: float = 30.0 ## A grenade in the bunker hurts a ducked gunner this much at most (owner OK).
## The field of fire. The gun stands at (≈0, 57.35) and looks towards -z; it turns ±21°.
const GUN_XZ := Vector2(-0.138, 57.35)
const HALF_ANGLE_DEG: float = 21.0
const SPAWN_XS: PackedFloat32Array = [-48.0, -18.0, 18.0, 48.0, -33.0, 33.0] ## at z = -118 (half-width there ≈ 67 m)
const SPAWN_Z: float = -118.0
const GATE_Z: float = 46.0 ## The gate in front of the bunker (11 m in front of the gun).
const GATE_XS: PackedFloat32Array = [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5, -2.0, 2.0] ## half-width there ≈ 4.4 m

var _physics_default: int = 60
var _quality_before: int = -1
var _resolution_before: int = -1
var _gun: MountedGun


func _ready() -> void:
	name = "MobileBattle"
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = true
	_physics_default = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = PHYSICS_TICKS
	_quality_before = Settings.quality
	_resolution_before = Settings.resolution
	Settings.quality = Settings.Quality.LOW # in memory only – never saved
	Settings.resolution = Settings.Resolution.AUTO
	Settings.apply()
	_place_markers()
	var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	if spawner:
		spawner.max_alive = MAX_ALIVE
		spawner.time_between_waves = TIME_BETWEEN_WAVES
		spawner.time_between_groups = TIME_BETWEEN_GROUPS
		spawner.group_size_min = GROUP_SIZE_MIN
		spawner.group_size_max = GROUP_SIZE_MAX
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		_gun = node as MountedGun
	# MB4: the gun's receiver box (GunCollision, 0.42 m tall) hid the gunner's whole head, so no
	# Soviet bullet could ever reach him – the battle's "too easy". The gunner never leaves the gun
	# here, so the box isn't needed to walk against; the bunker wall still covers his body.
	if _gun and _gun.has_node("GunCollision"):
		(_gun.get_node("GunCollision") as CollisionShape3D).disabled = true
	var raid := get_tree().get_first_node_in_group("air_raid") as AirRaid
	if raid:
		raid.raid_waves = [] # the campaign's raids are tied to battles 4 / 8 / 10 – none here


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = _physics_default
	get_tree().root.scaling_3d_scale = 1.0
	if _quality_before >= 0:
		Settings.quality = _quality_before as Settings.Quality
		Settings.resolution = _resolution_before as Settings.Resolution
		Settings.apply()
	TouchControls.active = false


## MB4: the gunner ducked behind the gun's breastwork is safe from bullets (his head is behind the
## wall then – the picture drops, but the Player's capsule stays where it is on the gun).
static func covers_gunner(p: Player) -> bool:
	return active and p.is_crouching and p.get_mounted_gun() != null


## True if a point (x, z) is inside the gun's field of fire.
static func in_field_of_fire(xz: Vector2, margin_m: float = 0.0) -> bool:
	var rel: Vector2 = xz - GUN_XZ
	if rel.y > 0.0:
		return false # behind the gun
	var half_width: float = -rel.y * tan(deg_to_rad(HALF_ANGLE_DEG)) + margin_m
	return absf(rel.x) <= half_width


## The level's spawn points and attack points go into the wedge (this battle only).
func _place_markers() -> void:
	var spawns := get_tree().get_nodes_in_group("enemy_spawn")
	for i in spawns.size():
		var m := spawns[i] as Node3D
		m.global_position = Vector3(SPAWN_XS[i % SPAWN_XS.size()], 0.0, SPAWN_Z)
	var points := get_tree().get_nodes_in_group("attack_point")
	for i in points.size():
		var m := points[i] as Node3D
		m.global_position = Vector3(GATE_XS[i % GATE_XS.size()], 0.0, GATE_Z)
	var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	if spawner:
		spawner.spawn_spread_m = 3.0 # (the wedge is narrow near the gate)


func _process(_delta: float) -> void:
	var root := get_tree().root
	if root.size.y > 0:
		root.scaling_3d_scale = clampf(float(RENDER_LINES) / root.size.y, 0.25, 1.0)
	if not multiplayer.is_server():
		return
	# The gunner belongs on the gun: at the start, and back after a grenade is thrown out.
	if _gun == null or not is_instance_valid(_gun):
		return
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p.is_dead or p.get_mounted_gun() != null or p.grab.is_busy() or not _gun.is_free():
			continue
		_gun.mount(p)


## Host: a Soviet got into the trench – he is out of the battle (counted by the MatchDirector).
static func remove_got_past(e: Enemy, spawner: WaveSpawner) -> void:
	if spawner:
		spawner._on_enemy_died(e)
	e.remove_from_group("enemies")
	e.queue_free()


## MB3: the best result on this phone – {waves, kills, won}. Better = more waves held, then more kills.
static func load_best() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return {}
	if not cfg.has_section_key("best", "waves"):
		return {}
	return {"waves": int(cfg.get_value("best", "waves", 0)), "kills": int(cfg.get_value("best", "kills", 0)),
		"won": bool(cfg.get_value("best", "won", false))}


## MB3: keeps `result` if it beats the best so far. Returns true if it is a new best.
static func save_if_best(result: Dictionary) -> bool:
	var best: Dictionary = load_best()
	var better: bool = best.is_empty() or int(result.waves) > int(best.waves) \
			or (int(result.waves) == int(best.waves) and int(result.kills) > int(best.kills))
	if not better:
		return false
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH) # keep the other keys
	cfg.set_value("best", "waves", int(result.waves))
	cfg.set_value("best", "kills", int(result.kills))
	cfg.set_value("best", "won", bool(result.won))
	cfg.save(SAVE_PATH)
	return true


## MB3: the first-time hints are shown once per phone.
static func hints_seen() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(SAVE_PATH) == OK and bool(cfg.get_value("hints", "seen", false))


static func mark_hints_seen() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("hints", "seen", true)
	cfg.save(SAVE_PATH)

