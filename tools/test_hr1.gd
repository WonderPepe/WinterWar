extends Node
## Test for HR1 "hit information to every computer" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_hr1.gd
## When a soldier is wounded or killed, the host sends WHERE he was hit (zone), where it came
## FROM (a yaw byte, relative to the way he faces) and how hard / what hurt him (cause).

const OPEN_LANE := preload("res://tools/open_lane.gd")

var fails := 0
var game: Node
var p: Player
var terrain: TerrainGenerator
var info_when_dead: Array = [] # [has_death_info] seen at the moment `died` was emitted


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Smallest difference between two angles (radians).
func angle_diff(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


## A fresh soldier on open ground at (x, z), facing `yaw` (AI switched off).
func spawn(x: float, z: float, yaw: float) -> Enemy:
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = Vector3(x, terrain.get_height(x, z) + 0.05, z)
	e.rotation.y = yaw
	e.attack_point = e.position
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.set_process(false)
	e.died.connect(func(who: Enemy) -> void: info_when_dead.append(who.visual.has_death_info))
	return e


## The player stands 6 m from the soldier in direction `side` (his own coordinates, e.g.
## Vector3.RIGHT = on his right) and fires one bullet of `w` at the point `local` on him.
func shoot_from(e: Enemy, side: Vector3, w: WeaponData, local: Vector3) -> float:
	var target: Vector3 = e.to_global(local)
	var spot: Vector3 = e.global_position + e.global_transform.basis * (side.normalized() * 6.0)
	p.global_position = Vector3(spot.x, terrain.get_height(spot.x, spot.z) + 0.05, spot.z)
	var origin: Vector3 = Vector3(spot.x, target.y + 0.1, spot.z)
	var before: float = e.health
	p.weapons.resolve_shot(origin, (target - origin).normalized(), w, [])
	return before - e.health


func run() -> void:
	Settings.difficulty = 1
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(0.5).timeout
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.set_physics_process(false)
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	terrain = get_tree().get_first_node_in_group("terrain")
	var mosin: WeaponData = p.weapons.loadout[0]
	var suomi: WeaponData = p.weapons.loadout[1]

	# --- The yaw byte: one byte there and back, ~1.4° steps.
	var worst: float = 0.0
	for i in 72:
		var a: float = -PI + i * TAU / 72.0
		var b: int = Enemy.pack_yaw(a)
		worst = maxf(worst, angle_diff(Enemy.unpack_yaw(b), a))
		if b < 0 or b > 255:
			worst = 99.0
	check(worst <= deg_to_rad(0.71), "yaw packs into one byte and back (worst error %.2f°)" % rad_to_deg(worst))

	# --- yaw_from: in front / right / behind / left, for a soldier turned 40° (not facing north).
	var e := spawn(0.0, 0.0, deg_to_rad(40.0))
	await frames(3)
	var b: Basis = e.global_transform.basis
	var c: Vector3 = e.global_position
	check(angle_diff(e.yaw_from(c - b.z * 5.0), 0.0) < 0.01, "a point in front of him = yaw 0")
	check(angle_diff(e.yaw_from(c + b.x * 5.0), PI / 2.0) < 0.01, "on his right = +90°")
	check(angle_diff(e.yaw_from(c + b.z * 5.0), PI) < 0.01, "behind him = 180°")
	check(angle_diff(e.yaw_from(c - b.x * 5.0), -PI / 2.0) < 0.01, "on his left = -90°")

	# --- Wounded by a Suomi round in the body, shot from his right: zone, direction, strength.
	var lost: float = shoot_from(e, Vector3.RIGHT, suomi, Vector3(0.0, 1.2, 0.0))
	check(lost > 0.0 and e.state != Enemy.State.DEAD, "Suomi body shot wounds him (lost %.0f)" % lost)
	check(e.visual.last_hit_zone == Enemy.HitZone.BODY, "the flinch knows: body")
	check(angle_diff(e.visual._hit_yaw, PI / 2.0) < 0.06, "...and that it came from his right (%.0f°)" % rad_to_deg(e.visual._hit_yaw))
	check(e.visual._hit > 0.9, "he flinches")
	check(absf(e.visual._hit_size - (0.6 + 0.25 * 1.6)) < 0.02, "a 25-point hit: flinch size %.2f" % e.visual._hit_size)

	# --- Leg shot from behind.
	shoot_from(e, Vector3.BACK, suomi, Vector3(0.0, 0.5, 0.0))
	check(e.state != Enemy.State.DEAD, "leg shot wounds him")
	check(e.visual.last_hit_zone == Enemy.HitZone.LEGS, "the flinch knows: legs")
	check(angle_diff(e.visual._hit_yaw, PI) < 0.06, "...from behind (%.0f°)" % rad_to_deg(e.visual._hit_yaw))
	check(not e.visual.has_death_info, "no death info while he lives")

	# --- Killed by a Mosin round from his left: the death info arrives, and before he is DEAD.
	shoot_from(e, Vector3.LEFT, mosin, Vector3(0.0, 1.2, 0.0))
	check(e.state == Enemy.State.DEAD, "Mosin body shot kills him")
	check(e.visual.has_death_info, "death info arrived")
	check(info_when_dead == [true], "...already there when he turned DEAD (died signal)")
	check(e.visual.death_zone == Enemy.HitZone.BODY and e.visual.death_cause == Enemy.DamageCause.BULLET,
			"death: body, bullet")
	check(angle_diff(e.visual.death_yaw, -PI / 2.0) < 0.06, "death came from his left (%.0f°)" % rad_to_deg(e.visual.death_yaw))

	# --- Head shot kill from the front.
	info_when_dead.clear()
	var h := spawn(OPEN_LANE.x_near(get_tree(), 10.0, 0.0, -6.0, 1.6, 1.6, 0.4), 0.0, 0.0) # (F1: nothing in between)
	await frames(3)
	shoot_from(h, Vector3.FORWARD, mosin, Vector3(0.0, 1.65, 0.0))
	check(h.state == Enemy.State.DEAD and h.visual.death_zone == Enemy.HitZone.HEAD, "head shot kill: zone HEAD")
	check(angle_diff(h.visual.death_yaw, 0.0) < 0.06, "...from the front")

	# --- A grenade bursting behind him: BLAST, direction from the burst (not from the thrower).
	info_when_dead.clear()
	var g := spawn(-10.0, 0.0, 0.0)
	await frames(3)
	var gm: GrenadeManager = get_tree().get_first_node_in_group("grenades")
	var burst: Vector3 = g.global_position + g.global_transform.basis.z * 1.0 + Vector3.UP * 0.1
	p.global_position = g.global_position + Vector3(30.0, 0.0, 0.0) # the thrower is far to the side
	gm._explode({"id": 999, "path": PackedVector3Array([burst]), "thrower": p.get_peer_id()})
	check(g.state == Enemy.State.DEAD, "a grenade 1 m behind him kills him")
	check(g.visual.has_death_info and g.visual.death_cause == Enemy.DamageCause.BLAST, "death cause: BLAST")
	check(angle_diff(g.visual.death_yaw, PI) < 0.1, "...from behind, where it burst (%.0f°)" % rad_to_deg(g.visual.death_yaw))

	# --- Molotov fire under his feet: FIRE (a wound first, the fire hurts 25 a tick).
	var f := spawn(-20.0, 0.0, 0.0)
	await frames(3)
	var mm: MolotovManager = get_tree().get_first_node_in_group("molotovs")
	mm._fires.append({"pos": f.global_position + Vector3(0.5, 0.0, 0.0), "until": mm._now() + 60.0, "thrower": p.get_peer_id()})
	for i in 6:
		if f.state == Enemy.State.DEAD:
			break
		mm._burn_things()
	mm._fires.clear()
	check(f.state == Enemy.State.DEAD and f.visual.death_cause == Enemy.DamageCause.FIRE, "burnt to death: cause FIRE")
	check(f.visual.death_zone == Enemy.HitZone.BODY, "...fire has no hit zone (BODY)")
	check(angle_diff(f.visual.death_yaw, PI / 2.0) < 0.1, "...from the fire on his right")

	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)
