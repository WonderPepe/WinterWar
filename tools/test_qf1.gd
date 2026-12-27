extends Node
## Test for QF1, the small fixes Q1–Q6 of the review of 26 Dec 2026 (not part of the game):
##   godot --headless --path . --script tools/run.gd -- tools/test_qf1.gd

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame
	run()


func run() -> void:
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await seconds(0.5)
	var pause: CanvasLayer = game.get_node("PauseMenu")
	pause.set_process(false) # (without a window it would open by itself: no mouse lock)
	pause.call("_close")
	var p: Player = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	p.input.set_physics_process(false)
	p.god_mode = true
	var waves: WaveSpawner = get_tree().get_first_node_in_group("wave_spawner")
	waves.set_process(false)
	var director: MatchDirector = get_tree().get_first_node_in_group("match_director")
	var hud: HUD = game.get_node("HUD")
	var arty: ArtilleryBarrage = get_tree().get_first_node_in_group("artillery")

	# --- Q1: one-shot effects must start all their puffs together (else they show up again at the end).
	var late: PackedStringArray = PackedStringArray()
	var emitters: Array[Node] = game.find_children("*", "CPUParticles3D", true, false)
	for e: CPUParticles3D in emitters:
		if e.one_shot and e.explosiveness < 1.0:
			late.append(str(e.get_path()))
	check(emitters.size() > 20 and late.is_empty(), "Q1: no one-shot effect can come back as a ghost (%d looked at) %s" % [emitters.size(), ", ".join(late)])
	var soft: Texture2D = ImpactEffects.make_soft_texture()
	for e: CPUParticles3D in [ImpactEffects.make_smoke_emitter(soft), SoldierVisual.make_breath_emitter()]:
		check(e.explosiveness == 1.0, "Q1: ...nor the gun smoke / the breath")
		e.free()

	# --- Q2: scorch marks never hang over the open trench.
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	arty.show_explosion(Vector3(10.0, _ground(space, 10.0, 20.0), 20.0), 0.3)
	var open_mark: MeshInstance3D = arty._scorches[posmod(arty._next_scorch - 1, arty._scorches.size())]
	check(open_mark.visible and open_mark.scale.x > 0.6, "Q2: full-size mark in the open field (%.2f)" % open_mark.scale.x)
	var edges: int = 0
	var hanging: int = 0
	var smallest: float = INF
	for x: float in [8.0, 12.0, 16.0, 20.0, -12.0, -16.0, -20.0]:
		var edge: float = _trench_edge(space, x)
		if edge < 0.0:
			continue
		for back: float in [0.1, 0.5, 1.0, 1.6]:
			edges += 1
			arty.show_explosion(Vector3(x, _ground(space, x, edge - back), edge - back), 0.3)
			var m: MeshInstance3D = arty._scorches[posmod(arty._next_scorch - 1, arty._scorches.size())]
			if m.visible:
				smallest = minf(smallest, m.scale.x)
				# (the mark's own radius, less its see-through rim)
				if back < ArtilleryBarrage.SCORCH_SIZE * 0.5 * m.scale.x * 0.8 - 0.15:
					hanging += 1
	check(edges >= 12 and hanging == 0, "Q2: %d bursts at the trench edge: none of the marks hangs over it" % edges)

	# --- Q3: the weapon panel stays on the screen, whatever it says, and names the right keys.
	var screen: Rect2 = hud.weapon_panel.get_viewport_rect()
	p.molotov.refill()
	p.molotov.phase = MolotovHandler.Phase.HELD
	p.molotov.set_physics_process(false)
	await frames(3)
	check(hud.reload_label.text.contains("[2/3] GUN"), "Q3: the text names the guns' keys (%s)" % hud.reload_label.text)
	var widest: float = 0.0
	for text: String in [hud.reload_label.text, "LIT – THROW [LEFT MOUSE]   aim [RIGHT MOUSE]", "THE RAG BURNS DOWN – THROW!  [LEFT MOUSE]", "IT BURNS YOUR HAND – THROW IT!"]:
		hud.set_process(false)
		hud.reload_label.text = text
		await frames(2)
		var r: Rect2 = hud.reload_label.get_global_rect()
		widest = maxf(widest, r.end.x)
		if r.end.x > screen.end.x or r.position.x < 0.0:
			check(false, "Q3: '%s' runs off the screen (%s of %s)" % [text, r, screen])
	check(widest <= screen.end.x - 20.0, "Q3: the Molotov texts end %.0f px before the right edge" % (screen.end.x - widest))
	hud.set_process(true)
	p.molotov.phase = MolotovHandler.Phase.NONE
	await frames(3)
	check(absf(hud.weapon_panel.get_global_rect().end.x - (screen.end.x - 24.0)) < 1.0, "Q3: the panel is back in its corner")

	# --- Q4: the trench alert stays readable while it pulses.
	director.set_physics_process(false)
	director.set_process(false)
	director.in_trench = 3
	var faintest: float = 1.0
	for i in 200:
		await get_tree().process_frame
		faintest = minf(faintest, hud.trench_label.modulate.a)
	check(hud.trench_label.visible and faintest >= 0.69, "Q4: the trench alert never fades below 70 %% (%.2f)" % faintest)
	director.in_trench = 0

	# --- Q6: no prompt at a crate that has nothing for you.
	var crate: AmmoCrate = get_tree().get_first_node_in_group("ammo_crates")
	var box: MolotovCrate = get_tree().get_first_node_in_group("molotov_crates")
	for c: Node3D in [crate, box]:
		p.set_physics_process(false)
		p.global_position = c.global_position + Vector3(0, 0.0, 0.6)
		p.weapons.refill_reserve()
		p.bandages = p.max_bandages
		p.molotov.count = p.molotov.max_carry
		hud._message_until = 0.0 # ("Molotov cocktails: 2" stands there for 2 s)
		await frames(2)
		check(hud.interact_prompt.text == "", "Q6: full – no prompt at the %s (%s)" % [c.name, hud.interact_prompt.text])
		if c == crate:
			p.bandages -= 1
			await frames(2)
			check(hud.interact_prompt.text.contains("ammunition"), "Q6: one bandage used – the prompt is there")
			p.bandages += 1
			p.weapons.reserve_ammo[0] -= 1
			await frames(2)
			check(hud.interact_prompt.text.contains("ammunition"), "Q6: ammunition used – the prompt is there")
		else:
			p.molotov.count = 1
			await frames(2)
			check(hud.interact_prompt.text.contains("Molotov"), "Q6: one bottle left – the prompt is there")
	p.weapons.refill_reserve()

	# --- Q5: nothing of the battle display shows through the pause menu…
	hud._banner_left = 3.0
	hud._tank_hint_left = 5.0
	await frames(3)
	check(hud.wave_banner.visible and hud.wave_banner.modulate.a > 0.9, "Q5: a banner is up")
	pause.call("open")
	check(get_tree().paused, "Q5: the pause menu stops the game")
	check(_showing(hud, HUD.PAUSE_HIDES).is_empty(), "Q5: ...and nothing shows through it %s" % ", ".join(_showing(hud, HUD.PAUSE_HIDES)))
	check(hud.get_node("Vitals").visible and hud.weapon_panel.visible, "Q5: (health and ammunition stay)")
	pause.call("resume")
	await frames(3)
	check(hud.wave_banner.visible and hud.banner_date.visible and hud.banner_sub.visible and hud.crosshair.visible and hud.interact_prompt.visible, "Q5: all back after Resume")
	# …nor through the end screen, even when you are dead as the line breaks.
	p.set_physics_process(true)
	p.god_mode = false
	p.take_damage(1000.0, -1, Vector3.ZERO, Vector3.UP)
	await frames(3)
	check(hud.death_screen.visible, "Q5: dead: 'You died' is up")
	director.set_physics_process(true)
	director.set_process(true)
	director.result = MatchDirector.Result.DEFEAT
	await frames(4)
	check(hud.end_screen.visible, "Q5: the end screen opens")
	check(_showing(hud, HUD.END_HIDES).is_empty(), "Q5: ...alone, without 'You died' and the battle display behind it %s" % ", ".join(_showing(hud, HUD.END_HIDES)))

	get_tree().paused = false
	print("TEST QF1 DONE: %d failure(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _showing(hud: HUD, names: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for n in names:
		var c := hud.get_node_or_null(n) as CanvasItem
		if c == null or c.visible:
			out.append(n)
	return out


func _ground(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 4.0, z), Vector3(x, -4.0, z), 1))
	return hit.position.y if not hit.is_empty() else -4.0


## Where the ground breaks off into the trench (z), coming from the enemy's side (-1 = nowhere).
func _trench_edge(space: PhysicsDirectSpaceState3D, x: float) -> float:
	for i in 300:
		var z: float = 50.0 + i * 0.05
		if _ground(space, x, z) < -0.9:
			return z
	return -1.0
