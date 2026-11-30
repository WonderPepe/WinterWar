extends Node
## Test for HR2 "wounded soldiers stumble, with blood" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_hr2.gd
## A wound picks a reaction (body / stumble / legs / low / blast; none for fire), the soldier
## "reels" for a moment (no aiming, firing or throwing; a step away, slower or stopped), more hits
## can't hold him longer than reel_max_chain, every computer gets the clip, and blood shows
## (spray + drops in one MultiMesh) only with the Blood setting on.

var fails := 0
var game: Node
var p: Player
var terrain: TerrainGenerator
var fx: ImpactEffects
var n: int = 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(k: int) -> void:
	for i in k:
		await get_tree().physics_frame


## A fresh soldier on open ground at x, facing north (-Z). His AI only runs when we call it.
func spawn(kind: String = "rifleman") -> Enemy:
	n += 1
	var x: float = -40.0 + n * 6.0
	var e: Enemy = load("res://scenes/enemies/soviet_%s.tscn" % kind).instantiate()
	e.position = Vector3(x, terrain.get_height(x, 0.0) + 0.05, 0.0)
	e.attack_point = e.position
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.set_process(false)
	return e


## Host: `seconds` of his AI (decisions + moving), in physics steps.
func think(e: Enemy, seconds: float) -> void:
	var dt: float = 1.0 / 60.0
	for i in int(roundf(seconds / dt)):
		e._clock += dt
		e._think(dt)


## One bullet of `w` from the player standing 6 m in front of him, at `local` (his coordinates).
func shoot(e: Enemy, w: WeaponData, local: Vector3, side: Vector3 = Vector3.FORWARD) -> void:
	var target: Vector3 = e.to_global(local)
	var spot: Vector3 = e.global_position + e.global_transform.basis * (side.normalized() * 6.0)
	p.global_position = Vector3(spot.x, terrain.get_height(spot.x, spot.z) + 0.05, spot.z)
	var origin := Vector3(spot.x, target.y + 0.05, spot.z)
	p.weapons.resolve_shot(origin, (target - origin).normalized(), w, [])


func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func run() -> void:
	Settings.difficulty = 1
	Settings.show_blood = true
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
	fx = get_tree().get_first_node_in_group("impact_effects")
	var suomi: WeaponData = p.weapons.loadout[1]
	var d: EnemyData = (load("res://scenes/enemies/soviet_rifleman.tscn").instantiate() as Enemy).data

	# --- The clips: start and end at nothing, mirrored swaps the legs.
	check(SoldierClips.sample(Enemy.Reaction.LEGS, 0.0).is_empty() and SoldierClips.sample(Enemy.Reaction.LEGS, 0.9).is_empty(),
			"a clip starts and ends at zero")
	var mid: Dictionary = SoldierClips.sample(Enemy.Reaction.LEGS, 0.35)
	var mir: Dictionary = SoldierClips.sample(Enemy.Reaction.LEGS, 0.35, true)
	check((mid[SoldierMesh.Bone.SHIN_L] as Vector3).x < -1.0 and (mir[SoldierMesh.Bone.SHIN_R] as Vector3).x < -1.0,
			"legs clip: the left knee folds, mirrored the right one")
	check(absf(SoldierClips.reaction_length(Enemy.Reaction.LEGS) - d.reel_legs_time) < 0.01
			and absf(SoldierClips.reaction_length(Enemy.Reaction.BODY) - d.reel_body_time) < 0.01
			and absf(SoldierClips.reaction_length(Enemy.Reaction.STUMBLE) - d.reel_run_time) < 0.01
			and absf(SoldierClips.reaction_length(Enemy.Reaction.LOW) - d.reel_low_time) < 0.01
			and absf(SoldierClips.reaction_length(Enemy.Reaction.BLAST) - d.reel_blast_time) < 0.01,
			"clip lengths = the EnemyData reel times")
	var cfg: Dictionary = spawn().get_script().get_rpc_config()
	check(cfg.has("show_hit") and int(cfg.show_hit.get("transfer_mode", -1)) == MultiplayerPeer.TRANSFER_MODE_RELIABLE,
			"show_hit is reliable now")

	# --- Body shot, standing, from the front: BODY, a step back, no aiming meanwhile.
	var e := spawn()
	await frames(3)
	var start: Vector3 = e.global_position
	var sprays: int = fx.blood_sprays_shown
	var drops: int = fx.blood_drops_shown()
	shoot(e, suomi, Vector3(0, 1.2, 0))
	check(e.reels_started == 1 and e.is_reeling() and e._reel_kind == Enemy.Reaction.BODY, "body shot: he reels (BODY)")
	check(e.visual.clip_kind == Enemy.Reaction.BODY, "...and the clip plays on the Visual")
	check(fx.blood_sprays_shown == sprays + 1, "blood spray at the hit")
	check(fx.blood_drops_shown() > drops, "...and drops in the snow (%d)" % fx.blood_drops_shown())
	e._aim_time = 3.0
	think(e, 0.45)
	check(e._aim_time == 0.0, "no aiming while reeling")
	var moved: Vector3 = flat(e.global_position - start)
	check(moved.dot(e.global_transform.basis.z) > 0.15 and moved.length() < 0.5,
			"a short step back, away from the shot (%.2f m)" % moved.length())
	think(e, 0.1)
	check(not e.is_reeling(), "over after %.1f s" % d.reel_body_time)
	# The clip is posed: the spine is turned clearly while it plays.
	var v2 := spawn()
	await frames(2)
	v2.visual.play_hit(Enemy.HitZone.BODY, 0.0, 0.25, Enemy.Reaction.BODY)
	for i in 6:
		await get_tree().process_frame
	var spine_q: Quaternion = v2.visual._skeleton.get_bone_pose_rotation(SoldierMesh.Bone.SPINE)
	check(spine_q.get_angle() > 0.15, "the clip turns his spine (%.2f rad)" % spine_q.get_angle())
	await get_tree().create_timer(0.6).timeout
	check(v2.visual.clip_kind == 0, "...and ends by itself")

	# --- Running: STUMBLE, keeps going slower.
	var r := spawn()
	await frames(3)
	r.velocity = Vector3(0, 0, -3.0)
	r.take_damage(20.0, p.get_peer_id(), r.to_global(Vector3(0, 1.2, 0)), Vector3.UP)
	check(r._reel_kind == Enemy.Reaction.STUMBLE, "running: STUMBLE")
	think(r, 0.2)
	check(absf(r.velocity.z + 3.0 * d.reel_run_speed_factor) < 0.05, "...keeps going at %d %% speed" % int(d.reel_run_speed_factor * 100))

	# --- Legs: LEGS, stops, mirrored by the leg that was hit.
	var l := spawn()
	await frames(3)
	l.velocity = Vector3(0, 0, -3.0)
	var reaction_l: int = 0
	l.take_damage(15.0, p.get_peer_id(), l.to_global(Vector3(-0.1, 0.5, 0)), Vector3.UP)
	reaction_l = l.visual._clip_mirror
	check(l._reel_kind == Enemy.Reaction.LEGS, "leg shot: LEGS (even while running)")
	think(l, 0.3)
	check(flat(l.velocity).length() < 0.01, "...he stops")
	check(not reaction_l, "left leg hit: the clip as made (left knee)")
	think(l, 0.7)
	l.is_kneeling = false # (his AI knelt down to fire meanwhile – stand him up for the next leg shot)
	l.is_prone = false
	l.take_damage(15.0, p.get_peer_id(), l.to_global(Vector3(0.1, 0.5, 0)), Vector3.UP)
	check(l.visual._clip_mirror, "right leg hit: mirrored (kind %d, reels %d)" % [l._reel_kind, l.reels_started])

	# --- Kneeling / prone: LOW.
	var k := spawn()
	await frames(3)
	k.is_kneeling = true
	k.take_damage(20.0, p.get_peer_id(), k.to_global(Vector3(0, 0.9, 0)), Vector3.UP)
	check(k._reel_kind == Enemy.Reaction.LOW and absf(k._reel_until - k._clock - d.reel_low_time) < 0.01, "kneeling: LOW, %.1f s" % d.reel_low_time)

	# --- Fire: only the flinch, no reel, no blood.
	var f := spawn()
	await frames(3)
	sprays = fx.blood_sprays_shown
	f.take_damage(25.0, p.get_peer_id(), f.global_position, Vector3.UP, Enemy.DamageCause.FIRE)
	check(f.reels_started == 0 and not f.is_reeling() and f.visual.clip_kind == 0, "fire: no reel, no clip")
	check(fx.blood_sprays_shown == sprays, "fire: no blood")

	# --- Grenade blast 5 m in front: BLAST, a step away from the burst (backwards).
	var g := spawn()
	await frames(3)
	var gm: GrenadeManager = get_tree().get_first_node_in_group("grenades")
	var burst: Vector3 = g.global_position - g.global_transform.basis.z * 5.0 + Vector3.UP * 0.1
	start = g.global_position
	gm._explode({"id": 998, "path": PackedVector3Array([burst]), "thrower": -1})
	check(g.state != Enemy.State.DEAD and g._reel_kind == Enemy.Reaction.BLAST, "grenade 5 m away: wounded, BLAST")
	think(g, 0.5)
	check(flat(g.global_position - start).dot(g.global_transform.basis.z) > 0.3, "...thrown a step away from the burst")

	# --- Many hits in a row: never more than reel_max_chain, then a moment of only flinching.
	var c := spawn()
	await frames(3)
	c.health = 10000.0
	var first: float = c._clock
	for i in 8:
		c.take_damage(5.0, p.get_peer_id(), c.to_global(Vector3(0, 1.2, 0)), Vector3.UP)
		think(c, 0.3)
	check(c._reel_until - first <= d.reel_max_chain + 0.01, "a burst holds him at most %.1f s (%.2f)" % [d.reel_max_chain, c._reel_until - first])
	check(c.reels_started < 8, "...later hits in the immune time don't restart it (%d of 8)" % c.reels_started)

	# --- A hit during the grenade wind-up: the throw is off, he keeps the grenade.
	var t := spawn()
	await frames(3)
	check(gm.reserve(), "a throw slot reserved")
	var reserved_before: int = gm._reserved
	t.is_throwing = true
	t._throw_released = false
	t.take_damage(20.0, p.get_peer_id(), t.to_global(Vector3(0, 1.2, 0)), Vector3.UP)
	check(not t.is_throwing and gm._reserved == reserved_before - 1 and gm.live_count() == 0,
			"wounded mid-throw: no throw, the slot is free again, no grenade dropped")

	# --- Blood switched off: nothing new, the drops go.
	Settings.show_blood = false
	sprays = fx.blood_sprays_shown
	var o := spawn()
	await frames(3)
	o.take_damage(20.0, p.get_peer_id(), o.to_global(Vector3(0, 1.2, 0)), Vector3.UP)
	check(fx.blood_sprays_shown == sprays, "Blood off: no spray")
	await get_tree().create_timer(0.4).timeout
	check(fx.blood_drops_shown() == 0, "Blood off: the drops are cleared")
	Settings.show_blood = true
	check(fx._blood_sprays[0].color_ramp == null, "the blood spray uses the web fallback (no colour ramp)")

	# --- Settings menu has the switch.
	var menu: SettingsMenu = load("res://ui/settings_menu.tscn").instantiate()
	add_child(menu)
	menu.visible = false
	menu.visible = true
	check(menu.blood.button_pressed == Settings.show_blood, "Settings: Blood switch shows the setting")
	menu.queue_free()

	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)
