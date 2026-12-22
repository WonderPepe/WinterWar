class_name ShaderWarmup
extends CanvasLayer
## Removes the "first shot stutter".
##
## The first time an effect is drawn (muzzle flash and its light, bullet impacts, a soldier),
## the browser has to prepare ("compile") its shader, which freezes the game for ~0.1 s.
## So while a short "Preparing the battlefield..." screen is shown, we draw every effect
## once in front of the camera. When the real fight starts, everything is ready.

@export var frames: int = 10 ## How many frames to keep the effects on screen (at least).
const MAX_FRAMES: int = 120 ## WU1: …and at most, however slow the device is.

## 0..1 while warming up (shown by the LoadingScreen's progress bar).
var progress: float = 0.0

var _cover: ColorRect
var _temp: Array[Node] = []
## WU1: where each warm-up model sits in front of the camera (right, up, forward in metres) – they follow it,
## because the camera can move during the warm-up (the mobile battle puts you on the Maxim, 30 m from where
## you spawn: everything shown in front of the spawn was behind you and never drawn).
var _places: Dictionary = {}


func _ready() -> void:
	add_to_group("shader_warmup")
	layer = 50
	_cover = ColorRect.new()
	_cover.color = Color(0.13, 0.16, 0.21) # same as the loading screen
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)
	var label := Label.new()
	label.text = "Preparing the battlefield..."
	label.add_theme_font_size_override("font_size", 22)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_cover.add_child(label)
	_warm_up.call_deferred()


func _warm_up() -> void:
	var player: Player = null
	# The player is spawned by the Game in the same frame - wait for it. NET1 co-op: the players
	# come only when every computer has loaded (the Game's load gate), so wait up to ~2 minutes.
	var tries: int = 7200 if NetworkManager.coop_battle else 5
	for i in tries:
		player = _local_player()
		if player:
			break
		await get_tree().process_frame
	if player == null:
		queue_free()
		return
	var cam: Camera3D = player.camera
	var front: Vector3 = cam.global_position - cam.global_basis.z * 3.0
	var effects := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects

	# Both weapons with muzzle flash and its light.
	var weapons: WeaponController = player.weapons
	for vm in weapons._view_models:
		vm.visible = true
		vm._flash_until = Time.get_ticks_msec() / 1000.0 + 10.0
	# A soldier model (just its meshes, without the AI).
	var enemy_scene: PackedScene = load("res://scenes/enemies/soviet_rifleman.tscn")
	var enemy: Node = enemy_scene.instantiate()
	var visual: Node3D = enemy.get_node("Visual")
	enemy.remove_child(visual)
	enemy.free()
	player.get_parent().add_child(visual)
	visual.global_position = cam.global_position - cam.global_basis.z * 4.0 - Vector3.UP * 1.2
	_temp.append(visual)
	_places[visual] = Vector3(0.0, -1.2, 4.0)
	# The Maxim's own model (its materials are only seen once you enter the bunker).
	var maxim_model: Node3D = load("res://assets/models/weapons/maxim/model.gltf").instantiate()
	player.get_parent().add_child(maxim_model)
	maxim_model.scale = Vector3.ONE * 0.01
	maxim_model.global_position = cam.global_position - cam.global_basis.z * 2.5
	_temp.append(maxim_model)
	_places[maxim_model] = Vector3(0.0, 0.0, 2.5)
	# The T-26 tank's model (T1), shrunk to a toy in front of you.
	var tank_model: Node3D = load("res://assets/models/vehicles/t26/model.gltf").instantiate()
	player.get_parent().add_child(tank_model)
	tank_model.scale = Vector3.ONE * 0.02
	tank_model.global_position = cam.global_position - cam.global_basis.z * 2.5 + cam.global_basis.x * 0.3
	# T6: its running tracks and turning wheels have shaders of their own (and the snow-and-dirt
	# picture for the tracks is made here, behind the loading screen).
	var track_anim := TrackAnimator.new()
	track_anim.body = tank_model
	track_anim.model = tank_model
	tank_model.add_child(track_anim)
	_temp.append(tank_model)
	_places[tank_model] = Vector3(0.3, 0.0, 2.5)
	# GR1: the F-1 hand grenade (its material is first seen when a Soviet throws one).
	var grenade: Node3D = GrenadeManager.make_grenade(true)
	player.get_parent().add_child(grenade)
	grenade.global_position = cam.global_position - cam.global_basis.z * 1.5 - cam.global_basis.x * 0.3
	_temp.append(grenade)
	_places[grenade] = Vector3(-0.3, 0.0, 1.5)

	# MB4d / FG2 (owner): a shell / bomb / grenade blast (flash, its light, earth/snow/smoke clouds, scorch) –
	# the first real one froze the picture (cloud: 1.4 s) while the browser prepared it.
	var arty := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
	# WU1: the Maxim in the bunker – its muzzle flash and the smoke pushed out of the slit.
	var guns: Array[MountedGun] = []
	var smoke_places: Array[Transform3D] = []
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		var g := node as MountedGun
		if g:
			g._flash_until = Time.get_ticks_msec() / 1000.0 + 600.0
			guns.append(g)
			smoke_places.append(g._smoke.transform) # its place at the muzzle (put back below)
	# WU1: a blood stain (HR3; a mesh that stays – cleared below).
	var stain_done: bool = false

	# WU1 (MB4 dip list, 22 Dec): the effects are short (sprays live ~0.5 s). On a slow device the first warm-up
	# frame takes seconds (it prepares the soldier, the tank…), so a spray shown once was dead before the next
	# frame was drawn – never drawn, never prepared – and froze the battle at its first real use instead
	# (cloud, shader cache off: first impact 0.5 s, first blood 0.5 s, first shell 0.5–0.7 s). Now every short
	# effect is shown again EVERY frame until the frames come back quick (3 in a row within 2.5× the quickest).
	var quickest: float = INF
	var quick_in_row: int = 0
	var i: int = 0
	while i < MAX_FRAMES:
		front = cam.global_position - cam.global_basis.z * 3.0
		for node: Node3D in _places:
			var o: Vector3 = _places[node]
			node.global_position = cam.global_position + cam.global_basis.x * o.x + Vector3.UP * o.y - cam.global_basis.z * o.z
		# WU1: every other frame without the flash lights. A thing lit by a lamp (muzzle flash, blast) and the
		# same thing with no lamp near are two different shaders for the browser – both must be prepared, or
		# the first spray / shell far from any muzzle flash still froze the game (cloud: 0.4–0.5 s).
		var lights: bool = i % 2 == 0
		var flash_until: float = Time.get_ticks_msec() / 1000.0 + (600.0 if lights else -1.0)
		for vm in weapons._view_models:
			vm._flash_until = flash_until
		for g in guns:
			g._flash_until = flash_until
		_show_short_effects(effects, cam, front, arty, guns, lights)
		if effects and i >= 2 and not stain_done: # WU1: once the camera is in its battle place
			effects.spawn_stain(front - cam.global_basis.y * 0.5, cam.global_basis.z)
			stain_done = true
		var t0: int = Time.get_ticks_usec()
		await get_tree().process_frame
		var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		i += 1
		quickest = minf(quickest, ms)
		quick_in_row = quick_in_row + 1 if ms <= quickest * 2.5 + 4.0 else 0
		progress = clampf(float(i) / float(frames), 0.0, 0.95)
		if i >= frames and (quick_in_row >= 4 or RenderingServer.get_video_adapter_name() == ""):
			break # (no real renderer – the tests – nothing to prepare: just the usual frames)
	progress = 1.0
	if effects:
		effects._flashes[0].visible = false
	for k in guns.size():
		guns[k]._flash_until = 0.0
		ArtilleryBarrage.clear_particles(guns[k]._smoke) # WU2: really gone (not hanging at the slit)
		guns[k]._smoke.transform = smoke_places[k]
	if effects:
		effects.clear_blood()

	# Clean up: hide everything again and show the real game.
	for vm in weapons._view_models:
		vm._flash_until = 0.0
	weapons._apply_slot()
	if effects:
		for hole in effects._holes:
			hole.visible = false
		effects.hide_all() # no smoke or snow spray hanging in front of you when the game starts
	if arty:
		arty.clear_warm_up()
	for n in _temp:
		n.queue_free()
	queue_free()


## WU1: the short-lived effects, shown again every warm-up frame (pools – reusing them costs nothing).
func _show_short_effects(effects: ImpactEffects, cam: Camera3D, front: Vector3, arty: ArtilleryBarrage,
		guns: Array[MountedGun], lights: bool) -> void:
	if effects:
		for surface in ["snow", "wood", "cloth", "metal"]:
			effects.spawn_impact(front, cam.global_basis.z, surface, null, true) # facing the camera, silent
		var f: Node3D = effects._flashes[0] # another soldier's muzzle flash (shown directly: spawn_flash's
		f.global_position = front          # timer and glow are for real shots)
		f.visible = true
		effects.spawn_smoke(front, -cam.global_basis.z)
		effects.spawn_blood(front, cam.global_basis.z) # HR2 (draws nothing when Blood is off)
		effects.spawn_landing_puff(front - cam.global_basis.y * 0.5, cam.global_basis.z) # HR4
	if arty:
		arty.warm_up_blast(cam.global_position - cam.global_basis.z * 6.0, lights)
	for g in guns:
		g._smoke.emitting = true
		g._smoke.global_position = front


func _local_player() -> Player:
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p and p.is_local_player():
			return p
	return null
