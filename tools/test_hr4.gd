extends Node
## Test for HR4 "polish of the falls" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_hr4.gd
## After he lands: one small bounce (body, head, hands) that ends exactly in the HR3 pose, the
## rifle hops once; snow puffs from the bullet-hit snow spray pool (no new nodes) near the camera
## only; a "death…" recording, if there is one, is his last cry (none = silence, no node).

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


## A fresh soldier `dist` m north of the player, facing north.
func spawn(dist: float = 8.0) -> Enemy:
	n += 1
	var x: float = -20.0 + n * 5.0
	var z: float = p.global_position.z - dist
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = Vector3(x, terrain.get_height(x, z) + 0.05, z)
	e.attack_point = e.position
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.set_process(false)
	return e


func kill(e: Enemy, from_yaw: float, cause: int = Enemy.DamageCause.BULLET) -> void:
	var dir: Vector3 = e.global_transform.basis * Vector3(sin(from_yaw), 0.0, -cos(from_yaw))
	e.take_damage(500.0, -1, e.global_position + dir * 2.0 if cause != Enemy.DamageCause.BULLET else e.to_global(Vector3(0, 1.2, 0)),
			Vector3.UP, cause)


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
		keeper.remove_from_group("body_keeper")
	p.global_position = Vector3(0, terrain.get_height(0, 40) + 0.05, 40.0)
	await frames(3)

	# --- The bounce: 0 → up → 0 inside SETTLE_TIME.
	var top: float = 0.0
	for i in 31:
		top = maxf(top, SoldierVisual.settle_bounce(i * 0.01))
	check(SoldierVisual.settle_bounce(0.0) == 0.0 and SoldierVisual.settle_bounce(SoldierVisual.SETTLE_TIME) == 0.0
			and SoldierVisual.settle_bounce(-1.0) == 0.0 and top > 0.4 and top <= 1.0, "settle bounce: up once, back to 0 (peak %.2f)" % top)

	# --- A body shot from the front, near the player: watch the body after he lands.
	var children_before: int = fx.get_child_count()
	var puffs_before: int = fx.landing_puffs_shown
	var a := spawn()
	await frames(2)
	kill(a, 0.0)
	var v: SoldierVisual = a.visual
	var clip: Dictionary = v._death if not v._death.is_empty() else SoldierClips.death_clip(a.death_kind, true)
	var ys: Array[float] = []
	var times: Array[float] = []
	while v.death_time < 1.8 or not v.death_started:
		await get_tree().process_frame
		if v.death_started:
			ys.append(v.transform.origin.y)
			times.append(v.death_time)
	clip = v._death
	var rest: float = ys[ys.size() - 1]
	var rose: float = 0.0
	for i in ys.size():
		if times[i] > clip.contact and times[i] < clip.contact + SoldierVisual.SETTLE_TIME:
			rose = maxf(rose, ys[i] - rest)
	check(rose > 0.005 and rose <= SoldierVisual.SETTLE_LIFT + 0.002, "after landing the body bounces a little (%.3f m)" % rose)
	check(absf(ys[ys.size() - 1] - ys[ys.size() - 2]) < 0.0005, "...and lies still again in the HR3 pose")
	check(v.landing_puffs == 2, "STAGGER near you: 2 snow puffs (chest, hips) – %d" % v.landing_puffs)
	check(fx.landing_puffs_shown == puffs_before + 2, "...through ImpactEffects")
	check(fx.get_child_count() == children_before, "no new nodes for the puffs (the bullet-hit snow pool)")
	# The rifle came to rest where HR3 put it (its hop is over).
	var sk: Skeleton3D = v._skeleton
	var rifle: Vector3 = sk.global_transform * sk.get_bone_global_pose(SoldierMesh.Bone.RIFLE).origin
	check(rifle.distance_to(v._rifle_to.origin) < 0.02, "the rifle lies where it landed (%.3f m off)" % rifle.distance_to(v._rifle_to.origin))

	# --- Blast: a hard landing, 3 puffs. Fire: puffs but no stain. Far away: no puffs.
	var stains_before: int = fx.blood_stains_shown()
	var b := spawn()
	await frames(2)
	kill(b, PI, Enemy.DamageCause.BLAST)
	var f := spawn()
	await frames(2)
	kill(f, 0.0, Enemy.DamageCause.FIRE)
	var far := spawn(60.0)
	await frames(2)
	kill(far, 0.0)
	await get_tree().create_timer(1.8).timeout
	check(b.visual.landing_puffs == 3, "BLAST: 3 puffs (hard landing) – %d" % b.visual.landing_puffs)
	check(f.visual.landing_puffs == 2 and fx.blood_stains_shown() == stains_before + 2,
			"FIRE: puffs, no stain from him (stains %d → %d: only the blast one and the far one)" % [stains_before, fx.blood_stains_shown()])
	check(far.visual.death_contact and far.visual.landing_puffs == 0, "60 m away: no puffs")

	# --- The last cry: nothing without a recording; with one, near you only.
	var c := spawn()
	await frames(2)
	kill(c, 0.0)
	await frames(3)
	check(RecordedSounds.pick("death") == null and c.visual.get_node_or_null("DeathVoice") == null,
			"no death… recording: silence, no sound node")
	RecordedSounds._load_all()
	RecordedSounds._streams["death_test.wav"] = AudioStreamWAV.new()
	var d := spawn()
	var d_far := spawn(60.0)
	await frames(2)
	kill(d, 0.0)
	kill(d_far, 0.0)
	await frames(3)
	var voice: AudioStreamPlayer3D = d.visual.get_node_or_null("DeathVoice")
	check(voice != null and voice.stream != null and voice.pitch_scale >= 0.92 and voice.pitch_scale <= 1.08,
			"a death… recording: he cries out (pitch %.2f)" % (voice.pitch_scale if voice else 0.0))
	check(d_far.visual.get_node_or_null("DeathVoice") == null, "...but not 60 m away")
	RecordedSounds._streams.erase("death_test.wav")

	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)
