extends Node
## Test for HR3 "deaths that fall the right way" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_hr3.gd
## The host picks the fall by zone / stance / cause and falls AWAY from the shot; a wall, sandbags
## or a drop (trench edge) in the way → another side, no room at all → he sits down (SLUMP); every
## computer plays the same clip; the body ends lying on the ground, the rifle in the snow beside
## him, a blood stain grows under him (not for fire, not with Blood off).

var fails := 0
var game: Node
var p: Player
var terrain: TerrainGenerator
var fx: ImpactEffects
var n: int = 0
var walls: Array[Node] = []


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


func angle_diff(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


## A fresh soldier on open ground (well apart from the others), facing north (-Z).
func spawn() -> Enemy:
	n += 1
	var x: float = -60.0 + n * 7.0
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = Vector3(x, terrain.get_height(x, 5.0) + 0.05, 5.0)
	e.attack_point = e.position
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.set_process(false)
	return e


## A wall (world layer) `dist` m from `e` in direction yaw (as Enemy.yaw_from).
func wall(e: Enemy, yaw: float, dist: float) -> void:
	var dir: Vector3 = e.global_transform.basis * Vector3(sin(yaw), 0.0, -cos(yaw))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.0, 0.3)
	shape.shape = box
	body.add_child(shape)
	game.add_child(body)
	body.global_position = e.global_position + dir * dist + Vector3.UP * 1.0
	body.look_at(body.global_position + dir, Vector3.UP)
	walls.append(body)


## Kill him with `amount` at `local` (his coordinates) from a shooter in direction `from_yaw`.
func kill(e: Enemy, from_yaw: float, local: Vector3 = Vector3(0, 1.2, 0), cause: int = Enemy.DamageCause.BULLET) -> void:
	var dir: Vector3 = e.global_transform.basis * Vector3(sin(from_yaw), 0.0, -cos(from_yaw))
	p.global_position = e.global_position + dir * 8.0
	e.take_damage(500.0, p.get_peer_id() if cause == Enemy.DamageCause.BULLET else -1,
			e.to_global(local) if cause == Enemy.DamageCause.BULLET else e.global_position + dir * 2.0, Vector3.UP, cause)


func ground(at: Vector3) -> float:
	return terrain.get_height(at.x, at.z)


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
	var keeper := get_tree().get_first_node_in_group("body_keeper")
	if keeper:
		keeper.remove_from_group("body_keeper") # the bodies stay ours to look at
	var D := Enemy.Death

	# --- Which fall, which way.
	var a := spawn()
	await frames(2)
	kill(a, 0.0) # body shot from the front
	check(a.death_kind == D.STAGGER and angle_diff(a.death_fall_yaw, PI) < 0.3, "body shot from the front: STAGGER, falls back (%.0f°)" % rad_to_deg(a.death_fall_yaw))
	var b := spawn()
	await frames(2)
	kill(b, PI)
	check(b.death_kind == D.STAGGER and angle_diff(b.death_fall_yaw, 0.0) < 0.3, "...from behind: falls forward (%.0f°)" % rad_to_deg(b.death_fall_yaw))
	var c := spawn()
	await frames(2)
	kill(c, 0.0, Vector3(0, 1.65, 0))
	check(c.death_kind == D.CRUMPLE and absf(c.death_fall_yaw) <= PI / 2.0, "head shot: CRUMPLE, forward or sideways")
	var k := spawn()
	await frames(2)
	k.health = 10.0
	kill(k, 0.0, Vector3(0, 0.5, 0))
	check(k.death_kind == D.KNEE, "leg shot: KNEE")
	var r := spawn()
	await frames(2)
	r.velocity = Vector3(3.0, 0, 0) # running east = to his right
	kill(r, 0.0)
	check(r.death_kind == D.RUN and angle_diff(r.death_fall_yaw, PI / 2.0) < 0.1, "running: RUN, falls the way he ran")
	var kn := spawn()
	await frames(2)
	kn.is_kneeling = true
	kill(kn, 0.0)
	check(kn.death_kind == D.KNEEL, "kneeling: KNEEL")
	var pr := spawn()
	await frames(2)
	pr.is_prone = true
	kill(pr, 0.0)
	check(pr.death_kind == D.PRONE, "lying: PRONE (stays down)")
	var f := spawn()
	await frames(2)
	kill(f, 0.0, Vector3.ZERO, Enemy.DamageCause.FIRE)
	check(f.death_kind == D.FIRE and absf(f.death_fall_yaw) <= PI / 2.0, "fire: FIRE")
	var g := spawn()
	await frames(2)
	kill(g, -PI / 2.0, Vector3.ZERO, Enemy.DamageCause.BLAST) # burst on his left
	check(g.death_kind == D.BLAST and angle_diff(g.death_fall_yaw, PI / 2.0) < 0.1, "blast on his left: BLAST, thrown right")

	# --- Room to fall.
	var w1 := spawn()
	await frames(2)
	wall(w1, PI, 1.2) # a wall behind him
	await frames(2)
	kill(w1, 0.0)
	check(w1.death_kind == D.STAGGER and absf(absf(w1.death_fall_yaw) - PI / 2.0) < 0.35,
			"wall behind: falls to a side instead (%.0f°)" % rad_to_deg(w1.death_fall_yaw))
	var w2 := spawn()
	await frames(2)
	wall(w2, PI, 1.2)
	wall(w2, PI / 2.0, 1.0)
	wall(w2, -PI / 2.0, 1.0)
	await frames(2)
	kill(w2, 0.0)
	check(w2.death_kind == D.STAGGER and absf(w2.death_fall_yaw) < 0.35, "walls behind and both sides: falls forward (%.0f°)" % rad_to_deg(w2.death_fall_yaw))
	var w3 := spawn()
	await frames(2)
	for yaw in [0.0, PI / 2.0, PI, -PI / 2.0]:
		wall(w3, yaw, 1.0)
	await frames(2)
	kill(w3, 0.0)
	check(w3.death_kind == D.SLUMP, "walls all round: SLUMP (sits against the wall)")
	# A drop behind him (a trench edge): on a 2 m block whose edge is 0.6 m behind him.
	var e4 := spawn()
	await frames(2)
	var block := StaticBody3D.new()
	var bs := CollisionShape3D.new()
	var bb := BoxShape3D.new()
	bb.size = Vector3(6.0, 2.0, 6.0)
	bs.shape = bb
	block.add_child(bs)
	game.add_child(block)
	block.global_position = e4.global_position + Vector3(0, 1.0, -2.4) # his back (+Z) edge 0.6 m away
	e4.global_position += Vector3.UP * 2.0
	walls.append(block)
	await frames(2)
	kill(e4, 0.0)
	check(e4.death_kind == D.STAGGER and absf(wrapf(e4.death_fall_yaw, -PI, PI)) < PI * 0.75,
			"ground drops away behind him: doesn't fall over the edge (%.0f°)" % rad_to_deg(e4.death_fall_yaw))

	# --- Every computer: the Visual got the host's choice.
	check(a.visual.has_death_info and a.visual.death_kind == a.death_kind and angle_diff(a.visual.death_fall_yaw, a.death_fall_yaw) < 0.03,
			"the Visual plays the host's fall")

	# --- Let them fall.
	var sprays_before: int = fx.blood_stains_shown()
	await get_tree().create_timer(0.7).timeout
	var stain_mid: float = fx.stain_size(0)
	await get_tree().create_timer(1.4).timeout
	for e in [a, b, c, k, r, kn, f, g, w1, w2]:
		check(e.visual.death_started and e.visual.death_contact, "%s: fell and landed (%s)" % [e.name, D.keys()[e.death_kind]])
	# Lying: the head ends low, on the ground, out the way he fell.
	for e in [a, b, c, g, w1]:
		var sk: Skeleton3D = e.visual._skeleton
		var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(SoldierMesh.Bone.HEAD).origin
		var out: Vector3 = head - e.global_position
		out.y = 0.0
		var want: Vector3 = e.global_transform.basis * Vector3(sin(e.death_fall_yaw), 0, -cos(e.death_fall_yaw))
		check(head.y - ground(head) < 0.45 and head.y - ground(head) > -0.1, "%s: head on the ground (%.2f m up)" % [e.name, head.y - ground(head)])
		check(out.length() > 1.0 and out.normalized().dot(want) > 0.7, "%s: lies the way he fell (%.1f m out)" % [e.name, out.length()])
		var chest: Vector3 = sk.global_transform * sk.get_bone_global_pose(SoldierMesh.Bone.SPINE).origin
		check(absf(chest.y - ground(chest)) < 0.35, "%s: body on the snow, not in it / above it (%.2f)" % [e.name, chest.y - ground(chest)])
		var rifle: Vector3 = sk.global_transform * sk.get_bone_global_pose(SoldierMesh.Bone.RIFLE).origin
		check(absf(rifle.y - ground(rifle)) < 0.25 and rifle.distance_to(chest) < 2.0, "%s: rifle in the snow beside him" % e.name)
	# The sitting one stays upright-ish against the wall.
	var sk3: Skeleton3D = w3.visual._skeleton
	var head3: Vector3 = sk3.global_transform * sk3.get_bone_global_pose(SoldierMesh.Bone.HEAD).origin
	check(head3.y - ground(head3) > 0.6 and Vector2(head3.x - w3.global_position.x, head3.z - w3.global_position.z).length() < 0.9,
			"SLUMP: sits where he was (head %.2f m up)" % (head3.y - ground(head3)))
	# Lying already: stays as he was (old way).
	check(not pr.visual.death_started, "PRONE: no fall clip")
	# Blood: stains under the fallen (not for fire, not sitting), growing.
	check(fx.blood_stains_shown() >= 8, "blood stains under the fallen (%d)" % fx.blood_stains_shown())
	check(fx.stain_size(0) > stain_mid, "...a stain grows (%.2f → %.2f)" % [stain_mid, fx.stain_size(0)])
	fx.clear_blood()
	check(fx.blood_stains_shown() == 0, "clear_blood (new day) removes the stains")

	# --- Another computer whose show_death never came: holds a moment, then the default fall.
	var gst := spawn()
	await frames(2)
	gst.state = Enemy.State.DEAD # (as if synced, with no show_death)
	await get_tree().create_timer(0.15).timeout
	check(not gst.visual.death_started, "no message yet: holds his pose a moment")
	await get_tree().create_timer(0.4).timeout
	check(gst.visual.death_started and gst.visual.death_kind == D.STAGGER, "...then falls the default way (STAGGER)")
	var longest: float = 0.0
	for kind in SoldierClips.deaths():
		for v in SoldierClips.deaths()[kind]:
			longest = maxf(longest, SoldierClips.deaths()[kind][v].length)
	check(gst.visual.body_after >= longest + SoldierVisual.DEATH_INFO_WAIT + 0.5,
			"body handed over after the longest fall (%.1f s ≥ %.1f s)" % [gst.visual.body_after, longest + 0.3])

	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)
