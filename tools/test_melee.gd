extends Node
## Test for MC1 "the rifle-butt blow" (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_melee.gd
## V / middle mouse swings the gun; the host hits only the nearest living Soviet within reach in
## front of the view, never through a wall; 35 damage + a BLOW reaction (no blood); three blows
## kill and count as "Melee kills" (end screen + saved run); no swing on the Maxim, with a
## bottle, climbing or bandaging; no firing during the swing; a reload is cut short and restarted.

var fails := 0
var game: Node
var p: Player
var terrain: TerrainGenerator
var n: int = 0
const SPOT := Vector3(-30.0, 0.0, 30.0) # open snow in front of the trench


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


func ground(x: float, z: float) -> float:
	return terrain.get_height(x, z)


## A Soviet rifleman standing still at `at` (x / z), facing the player. His AI does not run.
func spawn(at: Vector3) -> Enemy:
	n += 1
	var e: Enemy = load("res://scenes/enemies/soviet_rifleman.tscn").instantiate()
	e.position = Vector3(at.x, ground(at.x, at.z) + 0.05, at.z)
	e.attack_point = e.position
	e.rotation.y = PI
	game.get_node("Enemies").add_child(e, true)
	e.set_physics_process(false)
	e.set_process(false)
	return e


## The player at SPOT looking north (-z), level.
func place_player() -> void:
	p.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z) + 0.05, SPOT.z)
	p.input.look_yaw = 0.0
	p.input.look_pitch = 0.0
	p.rotation.y = 0.0
	p.head.rotation.x = 0.0


## One full swing through the real key path (owner side + host), waiting until it is over.
func swing() -> void:
	p.melee.press()
	await get_tree().create_timer(p.melee.swing_time + p.melee.recover_time + 0.1).timeout


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await frames(2)


func run() -> void:
	Settings.difficulty = 1
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free()
	await get_tree().create_timer(0.5).timeout
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.set_physics_process(false)
	(get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner).set_process(false)
	terrain = get_tree().get_first_node_in_group("terrain")
	await clear_enemies()
	place_player()
	await get_tree().create_timer(1.6).timeout # the gun is raised

	# --- The key ---
	var keys: Array = InputMap.action_get_events("melee") if InputMap.has_action("melee") else []
	var has_v: bool = false
	var has_middle: bool = false
	for ev in keys:
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_V:
			has_v = true
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_MIDDLE:
			has_middle = true
	check(has_v and has_middle, "the melee action has V and the middle mouse button")
	check(ControlsPanel.key_text("melee") == "V / Middle mouse", "Controls screen shows '%s'" % ControlsPanel.key_text("melee"))

	# --- Reach ---
	var e: Enemy = spawn(SPOT + Vector3(0, 0, -1.5))
	await frames(2)
	var hp: float = e.health
	await swing()
	check(p.melee.last_target == e and absf(hp - e.health - 35.0) < 0.01, "a Soviet 1.5 m in front: hit for 35 (%.0f → %.0f)" % [hp, e.health])
	check(e.visual.clip_kind == Enemy.Reaction.BLOW, "he plays the BLOW reaction (clip %d)" % e.visual.clip_kind)
	check(not Enemy.causes_bleeding(Enemy.DamageCause.MELEE), "a blow draws no blood")
	await clear_enemies()

	e = spawn(SPOT + Vector3(0, 0, -2.6))
	await frames(2)
	hp = e.health
	await swing()
	check(p.melee.last_target == null and e.health == hp, "a Soviet 2.6 m away: out of reach")
	await clear_enemies()

	e = spawn(SPOT + Vector3(0, 0, 1.4))
	await frames(2)
	hp = e.health
	await swing()
	check(p.melee.last_target == null and e.health == hp, "a Soviet right behind the player: not hit")
	await clear_enemies()

	e = spawn(SPOT + Vector3(-1.4, 0, -0.3))
	await frames(2)
	hp = e.health
	await swing()
	check(p.melee.last_target == null and e.health == hp, "a Soviet beside the player (to the left): not hit")
	await clear_enemies()

	# A wall between: a block of the world layer 0.7 m in front.
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	game.add_child(wall)
	wall.global_position = Vector3(SPOT.x, ground(SPOT.x, SPOT.z) + 1.0, SPOT.z - 0.7)
	e = spawn(SPOT + Vector3(0, 0, -1.4))
	await frames(3)
	hp = e.health
	await swing()
	check(p.melee.last_target == null and e.health == hp, "a wall between: no hit through it")
	wall.queue_free()
	await clear_enemies()

	# Two in reach: only the nearer one.
	var near: Enemy = spawn(SPOT + Vector3(0.2, 0, -1.2))
	var far: Enemy = spawn(SPOT + Vector3(-0.4, 0, -1.9))
	await frames(2)
	await swing()
	check(near.health == near.data.max_health - 35.0 and far.health == far.data.max_health, "two in reach: only the nearer one is hit")
	await clear_enemies()

	# --- Three blows kill; melee kills counted ---
	e = spawn(SPOT + Vector3(0, 0, -1.4))
	await frames(2)
	var kills_before: int = p.kills
	await swing()
	check(e.is_reeling(), "after a blow he reels (no aiming, firing or throwing)")
	await swing()
	check(e.state != Enemy.State.DEAD, "two blows: still alive (%.0f)" % e.health)
	await swing()
	check(not is_instance_valid(e) or e.state == Enemy.State.DEAD, "the third blow kills")
	check(p.melee.kills == 1 and p.kills == kills_before + 1, "it counts as a melee kill (%d) and a kill" % p.melee.kills)
	check(is_instance_valid(e) and e.visual.death_cause == Enemy.DamageCause.MELEE, "every computer is told it was a blow")
	await clear_enemies()

	# --- When you can't swing ---
	check(p.melee.can_swing(), "hands free: can swing")
	p.is_bandaging = true
	check(not p.melee.can_swing(), "not while bandaging")
	p.is_bandaging = false
	p.is_climbing = true
	check(not p.melee.can_swing(), "not while climbing out")
	p.is_climbing = false
	p.molotov.phase = MolotovHandler.Phase.HELD
	check(not p.melee.can_swing(), "not with a Molotov in the hand")
	p.molotov.phase = MolotovHandler.Phase.NONE
	var gun: MountedGun = get_tree().get_first_node_in_group("mounted_guns")
	gun.mount(p)
	await frames(2)
	check(not p.melee.can_swing(), "not on the Maxim")
	gun.release()
	await frames(2)
	place_player()
	await get_tree().create_timer(0.3).timeout

	# --- No firing during the swing ---
	p.melee.press()
	await frames(3)
	check(p.melee.is_swinging() and not p.weapons._can_fire_now(), "no firing during the swing")
	p.input.aim_held = true
	await get_tree().process_frame
	check(not p.weapons.is_aiming, "no aiming during the swing")
	p.input.aim_held = false
	await get_tree().create_timer(p.melee.swing_time + p.melee.recover_time + 0.1).timeout
	check(not p.melee.is_swinging(), "the swing ends")

	# --- A reload is cut short and starts again ---
	p.weapons.current_slot = 1 # Suomi
	await get_tree().create_timer(2.0).timeout # raised and cocked
	p.weapons.mag_ammo[1] = 10
	p.input.request_reload()
	await get_tree().process_frame
	await get_tree().process_frame
	check(p.weapons.is_reloading, "a reload starts (mag %d, reserve %d, slot %d)" % [p.weapons.mag_ammo[1], p.weapons.reserve_ammo[1], p.weapons.current_slot])
	p.melee.press()
	await frames(3)
	check(not p.weapons.is_reloading, "the swing cuts the reload short")
	await get_tree().create_timer(p.melee.swing_time + 0.1).timeout
	check(p.weapons.is_reloading, "the reload starts again after the swing")
	var w: WeaponData = p.weapons.get_current_weapon()
	await get_tree().create_timer(w.reload_time + 0.3).timeout
	check(p.weapons.mag_ammo[1] == w.magazine_size, "…and fills the drum (%d)" % p.weapons.mag_ammo[1])

	# --- MC3: the puukko on key 1 (Mosin 2, Suomi 3) ---
	var k3: bool = false
	for ev in (InputMap.action_get_events("weapon_3") if InputMap.has_action("weapon_3") else []):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_3:
			k3 = true
	check(k3, "a weapon_3 action on key 3")
	for pair in [["weapon_1", WeaponController.KNIFE_SLOT], ["weapon_2", 0], ["weapon_3", 1], ["weapon_1", WeaponController.KNIFE_SLOT]]:
		p.input.request_switch(PlayerInput.WEAPON_KEYS[pair[0]]) # (what the key does)
		await frames(4)
		check(p.weapons.current_slot == pair[1], "%s selects slot %d (%s)" % [pair[0], pair[1], p.weapons.get_current_weapon().display_name])
	check(p.weapons.is_knife_out() and p.weapons.get_current_weapon().display_name == "Puukko", "the puukko is out")
	var hud_k: HUD = game.get_node("HUD")
	await get_tree().process_frame
	check(hud_k.ammo_label.text == "", "no ammo counter with the knife out")
	p.input.aim_held = true
	await frames(3)
	check(not p.weapons.is_aiming, "no aiming down the sights with a knife")
	p.input.aim_held = false
	await get_tree().create_timer(0.6).timeout # (raised)
	var knife: WeaponData = p.weapons.get_current_weapon()
	await clear_enemies()
	e = spawn(SPOT + Vector3(0, 0, -1.2))
	await frames(2)
	hp = e.health
	# The fire button stabs.
	p.input.fire_held = true
	await frames(2)
	p.input.fire_held = false
	check(p.melee.is_swinging(), "the fire button stabs")
	await get_tree().create_timer(knife.melee_swing_time + knife.melee_recover_time + 0.1).timeout
	check(p.melee.last_target == e and absf(hp - e.health - knife.melee_damage) < 0.01, "a stab from the front: %.0f damage (%.0f → %.0f)" % [knife.melee_damage, hp, e.health])
	check(e.visual.clip_kind != Enemy.Reaction.BLOW and not e.is_reeling(), "a stab doesn't stagger him (flinch only)")
	check(Enemy.causes_bleeding(Enemy.DamageCause.KNIFE), "a stab draws blood")
	await clear_enemies()
	e = spawn(SPOT + Vector3(0, 0, -1.65))
	await frames(2)
	hp = e.health
	p.melee.press()
	await get_tree().create_timer(knife.melee_swing_time + knife.melee_recover_time + 0.1).timeout
	check(p.melee.last_target == null and e.health == hp, "the knife's reach is shorter: 1.65 m is a miss (the stock would reach)")
	await clear_enemies()
	e = spawn(SPOT + Vector3(0, 0, -1.2))
	e.rotation.y = 0.0 # his back to the player (he faces -z, away)
	await frames(2)
	p.melee.press()
	await get_tree().create_timer(knife.melee_swing_time + knife.melee_recover_time + 0.1).timeout
	check(p.melee.last_damage == knife.melee_damage_behind and (not is_instance_valid(e) or e.state == Enemy.State.DEAD),
			"from behind: one stab kills (%.0f)" % p.melee.last_damage)
	await clear_enemies()
	# Back to the Mosin for the rest.
	p.weapons.current_slot = 0
	await get_tree().create_timer(1.6).timeout

	# --- Saved run + end screen ---
	var saved: int = p.melee.kills
	RunSave.totals = {}
	RunSave.active = true
	var save_backup: PackedByteArray = FileAccess.get_file_as_bytes(RunSave.SAVE_PATH) if FileAccess.file_exists(RunSave.SAVE_PATH) else PackedByteArray()
	RunSave.checkpoint(2, 60.0, get_tree().get_nodes_in_group("players"))
	p.melee.kills = 0
	RunSave.restore_player(p)
	check(p.melee.kills == saved and saved > 0, "the saved run keeps the melee kills (%d)" % p.melee.kills)
	if save_backup.is_empty():
		DirAccess.remove_absolute(RunSave.SAVE_PATH)
	else:
		var f := FileAccess.open(RunSave.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(save_backup)
		f.close()
	RunSave.active = false
	var hud: HUD = game.get_node("HUD")
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	hud.end_screen.open(director, p)
	check(hud.end_screen.stats.text.contains("Melee kills: %d" % saved), "the end screen shows the melee kills")

	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
