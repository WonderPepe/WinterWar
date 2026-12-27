class_name HUD
extends CanvasLayer
## The on-screen display for the player on THIS computer.
## It only READS information (signals and simple getters) and never changes the game,
## so it works the same for the host and for co-op clients.
## Every element ignores the mouse (mouse_filter = IGNORE) so it can't block mouse look.

@export var damage_flash_time: float = 0.6
@export var wave_banner_time: float = 2.5
@export var start_banner_time: float = 5.0 ## UX7: "BATTLE n" + date at the start of a battle (the top block waits).
@export var tank_hint_time: float = 14.0 ## Seconds the Molotov hint stays up in the first tank battle.
@export var front_reports: FrontReports ## The day screen shows them one by one after each cleared wave.

var _player: Player
var _last_health: int = 100
var _flash: float = 0.0
var _last_wave: int = 0
var _banner_left: float = 0.0
var _death_time: float = -1.0
var _last_cleared: int = 0
var _was_retaking: bool = false # L3: battle 6 – the players are retaking the trench
var _announced: int = 0 ## UX7: the last battle whose "BATTLE n" banner was shown.
var banner_date: Label ## UX7: the date under "BATTLE n" (FreeMono, made in code).
## UX7: the top block's lines that wait while a banner is up (TrenchAlert never waits).
const TOP_BLOCK: PackedStringArray = ["Wave", "Enemies", "NextWave", "Score", "TestTag"]

@onready var crosshair: Crosshair = $Crosshair
@onready var hit_marker: HitMarker = $HitMarker
@onready var damage_flash: TextureRect = $DamageFlash
@onready var health_bar: ProgressBar = $Vitals/HealthBar
@onready var health_value: Label = $Vitals/HealthBar/Value
@onready var stamina_bar: ProgressBar = $Vitals/StaminaBar
@onready var weapon_panel: Control = $WeaponPanel
@onready var weapon_name: Label = $WeaponPanel/WeaponName
@onready var ammo_label: Label = $WeaponPanel/Ammo
@onready var reload_label: Label = $WeaponPanel/Reloading
@onready var overheat_label: Label = $WeaponPanel/Overheated
@onready var heat_row: Control = $WeaponPanel/HeatRow
@onready var heat_bar: ProgressBar = $WeaponPanel/HeatRow/HeatBar
@onready var wave_label: Label = $WavePanel/Wave
@onready var enemies_label: Label = $WavePanel/Enemies
@onready var next_wave_label: Label = $WavePanel/NextWave
@onready var score_label: Label = $WavePanel/Score
@onready var wave_banner: Label = $WaveBanner
@onready var death_screen: Control = $DeathScreen
@onready var respawn_label: Label = $DeathScreen/Respawn
@onready var interact_prompt: Label = $InteractPrompt
@onready var damage_indicator: DamageIndicator = $DamageIndicator
@onready var hurt_sound: AudioStreamPlayer = $HurtSound
const TRENCH_ALERT := Color(1.0, 0.42, 0.32) ## Same colour as the builder's TrenchAlert label.
const TRENCH_URGENT := Color(1.0, 0.12, 0.08) ## TC1: last 10 s of the countdown.

@onready var trench_label: Label = $WavePanel/TrenchAlert
@onready var test_tag: Label = $WavePanel/TestTag
@onready var banner_sub: Label = $WaveBannerSub
@onready var bandage_label: Label = $Vitals/Bandages
@onready var end_screen: EndScreen = $EndScreen
@onready var day_screen: DayScreen = $DayScreen
@onready var artillery_label: Label = $ArtilleryWarning
@onready var tank_hint: Label = $TankHint

var _artillery: ArtilleryBarrage
var _raid: AirRaid

var _director: MatchDirector
var _message: String = ""
var _message_until: float = 0.0
var _tank_hint_shown: bool = false # once per match: the first battle that brings tanks
var _tank_hint_left: float = 0.0
var _tank_hint_wait: float = 0.0 # it waits for the BATTLE n banner to fade (same place on screen)
var grenade_warning: GrenadeWarning ## GR1: icons over live grenades near you (made in code).
var bayonet_dark: ColorRect ## MC2: the screen darkens while you die on a bayonet (made in code).
## MC4: the parts of the HUD that fade away during the bayonet death scene.
const SCENE_HIDES: PackedStringArray = ["Crosshair", "Vitals", "WeaponPanel", "WavePanel", "InteractPrompt",
		"GrenadeWarning", "HitMarker", "DamageIndicator"]
## ...and these (which fade themselves with `modulate`) are hidden at once with `self_modulate`.
const SCENE_HIDES_NOW: PackedStringArray = ["WaveBanner", "WaveBannerSub", "WaveBannerDate", "ArtilleryWarning", "TankHint"]
var _scene_hid: bool = false
## Q5: everything that must not show through the pause menu's panel...
const PAUSE_HIDES: PackedStringArray = ["WaveBanner", "WaveBannerSub", "WaveBannerDate", "TankHint", "ArtilleryWarning",
		"InteractPrompt", "Crosshair", "DeathScreen"]
## ...and the end screen covers the whole battle display.
const END_HIDES: PackedStringArray = ["WaveBanner", "WaveBannerSub", "WaveBannerDate", "TankHint", "ArtilleryWarning",
		"InteractPrompt", "Crosshair", "DeathScreen", "WeaponPanel", "WavePanel", "Vitals", "GrenadeWarning", "HitMarker",
		"DamageIndicator", "BayonetDark", "DamageFlash"]
var _menu_open: bool = false
var _bayonet_sound_played: bool = false


func _ready() -> void:
	add_to_group("hud") # (the pause menu tells it when it opens and closes)
	grenade_warning = GrenadeWarning.new()
	grenade_warning.name = "GrenadeWarning"
	add_child(grenade_warning)
	move_child(grenade_warning, damage_indicator.get_index() + 1) # under the menus and screens
	bayonet_dark = ColorRect.new()
	bayonet_dark.name = "BayonetDark"
	bayonet_dark.color = Color(0.05, 0.0, 0.0, 1.0)
	bayonet_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	bayonet_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bayonet_dark.modulate.a = 0.0
	add_child(bayonet_dark)
	move_child(bayonet_dark, damage_flash.get_index()) # under the red edges and everything else
	damage_flash.modulate.a = 0.0
	wave_banner.modulate.a = 0.0
	banner_sub.modulate.a = 0.0
	death_screen.visible = false
	_style_banner()


## UX7: the banner sits at the top of the screen (above the crosshair) with a soft shadow instead of
## the thick outline: "BATTLE n", the date typed under it, then the special line (if any).
func _style_banner() -> void:
	banner_date = Label.new()
	banner_date.name = "WaveBannerDate"
	banner_date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_date.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_date.add_theme_font_override("font", load("res://assets/fonts/FreeMonoBold.ttf"))
	banner_date.add_theme_font_size_override("font_size", 18)
	banner_date.add_theme_color_override("font_color", Color.WHITE)
	banner_date.modulate.a = 0.0
	add_child(banner_date)
	move_child(banner_date, banner_sub.get_index())
	var rows := [[wave_banner, 36.0, 108.0, 60], [banner_date, 108.0, 134.0, 18], [banner_sub, 142.0, 172.0, 20]]
	for row: Array in rows:
		var l := row[0] as Label
		l.set_anchors_preset(Control.PRESET_CENTER_TOP)
		l.offset_left = -480.0
		l.offset_right = 480.0
		l.offset_top = row[1]
		l.offset_bottom = row[2]
		l.add_theme_font_size_override("font_size", row[3])
		l.add_theme_constant_override("outline_size", 0)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("shadow_outline_size", 10)
	banner_sub.add_theme_color_override("font_color", Color("f1e6c8"))


## The date of battle n ("" if there is none).
func _battle_date(n: int) -> String:
	var r: PackedStringArray = front_reports.get_report(n) if front_reports else PackedStringArray()
	return r[0] if r.size() == 2 else ""


## UX7: "BATTLE n" + date + the special line, when the player is (back) in the trench for battle n.
func _announce(n: int, waves: WaveSpawner, total: int) -> void:
	_announced = n
	if MobileBattle.active:
		# MB2: one battle of waves on 13 February 1940.
		wave_banner.text = "WAVE %d" % n
		banner_date.text = MobileBattle.DATE
		banner_sub.text = "The last wave – hold on!" if n == total else ""
		_banner_left = start_banner_time
		return
	wave_banner.text = "BATTLE %d" % n
	banner_date.text = _battle_date(n)
	banner_sub.text = ""
	if waves.retaking or waves.next_wave_is_retake():
		banner_sub.text = "Retake the trench!"
	elif n == 1 and total > 0:
		banner_sub.text = "Hold the line through %d battles" % total
	elif total > 0 and n == total:
		banner_sub.text = "The last battle – hold on!"
	_banner_left = start_banner_time


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_find_local_player()
		if _player == null:
			return
	if not _player.is_inside_tree():
		return # NET2: removed by the host this frame (co-op retry) – nothing to show
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("match_director") as MatchDirector
	_update_vitals()
	_update_weapon()
	_update_waves(delta)
	_update_artillery()
	_update_death()
	if _director and _director.is_over() and not end_screen.visible:
		day_screen.close_now()
		end_screen.open(_director, _player, front_reports) # (single player: the game stands still from here)
	_flash = maxf(_flash - delta / damage_flash_time, 0.0)
	# MC2: on a bayonet the red edges stay and the picture slowly goes dark (no escape).
	var dying: bool = _player.is_bayoneted and not _player.is_dead
	if dying:
		_flash = maxf(_flash, 0.7)
	damage_flash.modulate.a = _flash
	# MC4: the scene says how dark it is – it drains into black by the end (until the respawn).
	var scene: BayonetDeathScene = _player.bayonet_death
	# (The rest of the HUD fades away in the first second: only the scene is left.)
	# (Only the parts with no fades of their own get `modulate`; the banners / warning fade themselves
	# with `modulate`, so they are hidden with `self_modulate` instead and get it back after.)
	var in_scene: bool = scene != null and scene.is_active()
	if in_scene or _scene_hid:
		var hud_a: float = 1.0 - smoothstep(0.0, 1.0, scene.t) if in_scene else 1.0
		for n in SCENE_HIDES:
			var c := get_node_or_null(n) as CanvasItem
			if c:
				c.modulate.a = hud_a
		for n in SCENE_HIDES_NOW:
			var c := get_node_or_null(n) as CanvasItem
			if c:
				c.self_modulate.a = 0.0 if in_scene else 1.0
		_scene_hid = in_scene
	if scene and scene.is_active():
		bayonet_dark.modulate.a = scene.darkness()
		if scene.t > BayonetDeathScene.PULL_OUT_AT:
			_flash = 0.0 # (the red edges are gone: only black now)
			damage_flash.modulate.a = 0.0
	else:
		bayonet_dark.modulate.a = move_toward(bayonet_dark.modulate.a, 0.0, delta * 2.0)
	if not _player.is_bayoneted:
		_bayonet_sound_played = false
	_hide_behind_menus()


## Q5: called by the pause menu (group "hud") when it opens and closes. In single player the game – and this script's
## `_process` – stands still while it is open, so the hiding happens right here.
func set_menu_open(open: bool) -> void:
	_menu_open = open
	if not open:
		for n: String in ["WaveBanner", "WaveBannerSub", "WaveBannerDate", "InteractPrompt"]: # (the others are set every frame)
			(get_node(n) as CanvasItem).visible = true
	_hide_behind_menus()


## Nothing of the battle display may show through the pause menu or the end screen. In co-op the game runs on behind
## them, so this is repeated every frame.
func _hide_behind_menus() -> void:
	var hidden_parts: PackedStringArray = END_HIDES if end_screen.visible else (PAUSE_HIDES if _menu_open else PackedStringArray())
	for n in hidden_parts:
		var c := get_node_or_null(n) as CanvasItem
		if c:
			c.visible = false


func _find_local_player() -> void:
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p and p.is_local_player():
			_player = p
			_last_health = p.health
			p.health_changed.connect(_on_health_changed)
			p.weapons.hit_confirmed.connect(_on_hit_confirmed)
			p.hurt_from.connect(damage_indicator.add_hit)
			p.resupplied.connect(_show_message.bind("Ammo and bandages refilled"))
			p.molotov.picked_up.connect(func(n: int) -> void: _show_message("Molotov cocktails: %d   [G]" % n))
			damage_indicator.set_player(p)
			grenade_warning.set_player(p)
			return


func _on_health_changed(new_health: int) -> void:
	if new_health < _last_health and _player and _player.is_bayoneted and _bayonet_sound_played:
		_flash = 1.0 # MC2: dying on the bayonet – a red flash at each step, the hurt sound only once
		_last_health = new_health
		return
	if _player and _player.is_bayoneted:
		_bayonet_sound_played = true
	if new_health < _last_health:
		_flash = 1.0 # we got hurt: flash the screen edges red
		# Real recordings only (assets/audio/recorded/hurt…): the generated thump sounded bad.
		var sound: AudioStream = RecordedSounds.pick("hurt")
		if sound:
			hurt_sound.stream = sound
			hurt_sound.pitch_scale = randf_range(0.95, 1.05)
			hurt_sound.play()
	_last_health = new_health


func _on_hit_confirmed(killed: bool, zone: int) -> void:
	# (no sound: the owner removed the generated hit tick; a head-shot sound may come later)
	hit_marker.show_hit(killed, zone == Enemy.HitZone.HEAD)


func _update_vitals() -> void:
	health_bar.max_value = _player.max_health
	health_bar.value = _player.health
	health_value.text = str(_player.health)
	stamina_bar.max_value = _player.max_stamina
	stamina_bar.value = _player.stamina
	# MP1: a label is given its text once per frame – every CHANGE makes Godot lay the text out again.
	var text: String = ""
	if not TouchControls.active: # MB2: no bandages or bottles on the phone's gun – and no keys to name
		if _player.is_bandaging:
			text = "Bandaging... %d %%" % roundi(_player.get_bandage_progress() * 100.0)
		else:
			text = "Bandages: %d   [B]" % _player.bandages
		if _player.molotov.count > 0:
			text += "      Molotovs: %d   [G]" % _player.molotov.count
	bandage_label.text = text


## MP1: a label's colour, set only when it really changes (setting it rebuilds the label's theme, even
## with the same colour and even while it is hidden).
func _set_label_color(label: Label, color: Color) -> void:
	if label.get_theme_color("font_color") != color:
		label.add_theme_color_override("font_color", color)


func _update_weapon() -> void:
	var weapons: WeaponController = _player.weapons
	var w: WeaponData = weapons.get_current_weapon()
	weapon_panel.visible = not _player.is_dead
	if w:
		weapon_name.text = w.display_name
		var reserve: int = weapons.get_reserve_ammo()
		# (MC3: the puukko has no ammo)
		ammo_label.text = "" if w.is_melee else "%d / %s" % [weapons.get_mag_ammo(), "∞" if reserve < 0 else str(reserve)]
	reload_label.visible = weapons.is_reloading_now()
	reload_label.text = "NEW BELT" if weapons.get_mounted_gun() else "RELOADING"
	reload_label.modulate = Color.WHITE
	if _player.molotov.is_selected():
		_update_molotov(_player.molotov)
	_update_heat(weapons.get_mounted_gun())
	# "[F] Use Maxim" near a free mounted gun, a reminder how to leave while on it.
	var gun := weapons.get_mounted_gun()
	if _player.is_dead:
		interact_prompt.text = ""
	elif gun and TouchControls.active:
		interact_prompt.text = "" # MB2: the touch buttons name themselves
	elif gun:
		interact_prompt.text = "[F] Leave the gun    [R] New belt"
	elif Time.get_ticks_msec() / 1000.0 < _message_until:
		interact_prompt.text = _message
	elif grenade_warning.grabbable_index() >= 0:
		interact_prompt.text = "" # GR2: F now grabs the grenade – its icon shows the [F]
	else:
		var usable := _player.find_usable_gun()
		var crate := _player.find_ammo_crate(true) if usable == null else null
		var bottles := _player.find_molotov_crate(true) if usable == null else null
		if bottles and (crate == null or _player.global_position.distance_to(bottles.global_position) < _player.global_position.distance_to(crate.global_position)):
			crate = null
		if usable:
			interact_prompt.text = "[F] Use %s" % usable.data.display_name
		elif bottles:
			interact_prompt.text = "[F] Take Molotov cocktails"
		elif crate:
			interact_prompt.text = "[F] Take ammunition and bandages"
		else:
			interact_prompt.text = ""
	crosshair.visible = not weapons.is_aiming and not _player.is_dead
	crosshair.spread_deg = weapons.get_current_spread_deg()
	crosshair.fov_deg = _player.camera.fov


## Maxim water-jacket heat: white → orange → red, and "OVERHEATED" (blinking) at the top.
## T2: a Molotov cocktail in the hand – what to do next, and a warning when it burns too long.
func _update_molotov(m: MolotovHandler) -> void:
	weapon_name.text = "Molotov cocktail"
	ammo_label.text = "%d" % m.count
	reload_label.visible = true
	match m.phase:
		MolotovHandler.Phase.HELD:
			# (Q3: the guns' keys come from the Input Map – they moved to 2 / 3 when the puukko got key 1)
			reload_label.text = "HOLD RIGHT MOUSE TO LIGHT IT    [%s/%s] GUN" % [ControlsPanel.key_text("weapon_2"), ControlsPanel.key_text("weapon_3")]
		MolotovHandler.Phase.IGNITING:
			reload_label.text = "LIGHTING... %d %%" % roundi(m.get_ignite_progress() * 100.0)
		MolotovHandler.Phase.LIT:
			var t: float = m.get_lit_time()
			if t >= m.danger_time:
				reload_label.text = "IT BURNS YOUR HAND – THROW IT!"
				reload_label.modulate = Color(1.0, 0.25, 0.15) if fmod(t, 0.4) < 0.2 else Color(1.0, 0.8, 0.3)
			elif t >= m.warn_time:
				reload_label.text = "THE RAG BURNS DOWN – THROW!  [LEFT MOUSE]"
				reload_label.modulate = Color(1.0, 0.6, 0.25)
			else:
				reload_label.text = "LIT – THROW [LEFT MOUSE]   aim [RIGHT MOUSE]"
		_:
			reload_label.visible = false


func _update_heat(gun: MountedGun) -> void:
	var shown: bool = gun != null and gun.data != null and gun.data.heat_per_shot > 0.0
	heat_row.visible = shown
	overheat_label.visible = shown and gun.is_overheated
	if not shown:
		return
	heat_bar.value = gun.heat
	# MP1: the colour goes in 2 % steps – changing a StyleBox redraws the bar.
	var h: float = snappedf(gun.heat, 0.02)
	var col: Color = Color(0.95, 0.95, 0.95).lerp(Color(1.0, 0.6, 0.2), smoothstep(0.3, 0.6, h))
	col = col.lerp(Color(0.95, 0.2, 0.12), smoothstep(0.75, 1.0, h))
	var fill := heat_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill.bg_color != col:
		fill.bg_color = col
	overheat_label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 120.0)


func _update_waves(delta: float) -> void:
	var waves := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	if waves == null:
		return
	var total: int = _director.waves_to_win if _director else 0
	if waves.wave_number <= 0:
		wave_label.text = "Get ready"
	elif MobileBattle.active:
		wave_label.text = "WAVE %d / %d" % [waves.wave_number, total] # MB2
	elif total > 0:
		wave_label.text = "BATTLE %d / %d" % [waves.wave_number, total]
	else:
		wave_label.text = "BATTLE %d" % waves.wave_number
	# Soviets inside the trench: the line breaks when there are too many at once.
	var inside: int = _director.in_trench if _director else 0
	trench_label.visible = inside > 0 or waves.retaking
	if MobileBattle.active and _director:
		# MB2: Soviets who got into the trench beside the bunker.
		trench_label.visible = _director.got_past > 0
		trench_label.text = "GOT PAST: %d / %d" % [_director.got_past, _director.trench_limit]
		var last: bool = _director.got_past >= _director.trench_limit - 1
		_set_label_color(trench_label, TRENCH_URGENT if last else TRENCH_ALERT)
		trench_label.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() / (60.0 if last else 110.0))
	elif waves.retaking:
		# L3: the Soviets hold the west half of the trench – take it back.
		trench_label.text = "RETAKE THE TRENCH – SOVIETS LEFT: %d" % waves.alive_count
		trench_label.modulate.a = 0.85
	elif inside > 0:
		var trench_text: String = "SOVIETS IN THE TRENCH: %d / %d" % [inside, _director.trench_limit]
		var left: float = _director.breach_time_left
		var urgent: bool = left >= 0.0 and left <= 10.0
		if left >= 0.0:
			# TC1: the trench is full – kill them below the limit before the time runs out.
			trench_text += " – CLEAR IT: %d s" % ceili(left)
		trench_label.text = trench_text
		_set_label_color(trench_label, TRENCH_URGENT if urgent else TRENCH_ALERT)
		# (Q4: it pulsed down to 30 % – too faint to read against the snow by day)
		trench_label.modulate.a = 0.85 + 0.15 * sin(Time.get_ticks_msec() / (60.0 if urgent else 110.0))
	enemies_label.text = "Enemies: %d" % waves.alive_count
	test_tag.visible = _director != null and _director.test_wave > 0
	var next: float = waves.get_time_to_next_wave()
	next_wave_label.visible = next > 0.0
	next_wave_label.text = ("Wave %d begins in %d s" if MobileBattle.active else "Battle %d begins in %d s") % [waves.wave_number + 1, ceili(next)]
	if waves.waiting_for_readers and not day_screen.is_open:
		# NET2: another player is still reading his briefing.
		next_wave_label.text = "Battle %d – waiting for the others to read the briefing" % (waves.wave_number + 1)
	score_label.text = "Kills %d   Deaths %d" % [_player.kills, _player.deaths]
	_update_day_screen()
	# Big "BATTLE n" banner when a new wave starts.
	if waves.wave_number > _last_wave and _director and waves.wave_number < _director.start_wave:
		_last_wave = waves.wave_number # test mode / retry / continue: the skipped waves get no banner
	if waves.wave_number > _last_wave:
		_last_wave = waves.wave_number
		day_screen.close() # the day screen makes way for the new wave
		# (UX7, owner: the banner no longer lists the enemies; it was shown when the battle began.)
		if _announced < _last_wave and not (_director and _director.is_over()):
			_announce(_last_wave, waves, total) # (no countdown before it, e.g. a test that starts it at once)
		if waves.wave_heavy_tanks > 0 or (waves.wave_tanks > 0 and not _tank_hint_shown):
			_show_tank_hint(waves.wave_heavy_tanks > 0) # (T7: always for the SMK – it needs two bottles)
	# UX7: announce battle n as soon as the player is in the trench for it (the start of the match
	# after the loading screen, or when the between-battles briefing closes) – not when its attack begins.
	var upcoming: int = waves.wave_number + (1 if waves.get_time_to_next_wave() > 0.0 else 0)
	if upcoming > _announced and upcoming >= 1 and (total <= 0 or upcoming <= total) \
			and not day_screen.is_open and not get_tree().root.has_node("LoadingScreen") \
			and not (_director and (_director.is_over() or upcoming < _director.start_wave
				or _director.waves_cleared < upcoming - 1)):
		_announce(upcoming, waves, total)
	# L3: the last Soviet in the trench is dead (owner's text, on two lines so it fits the banner).
	if _was_retaking and not waves.retaking and waves.wave_number == _last_wave \
			and not (_director and _director.is_over()):
		wave_banner.text = "Trench Retaken!"
		banner_date.text = ""
		banner_sub.text = "Prepare for Counterattack!"
		_banner_left = wave_banner_time + 1.5
	_was_retaking = waves.retaking
	_banner_left = maxf(_banner_left - delta, 0.0)
	if _tank_hint_wait > 0.0:
		_tank_hint_wait = maxf(_tank_hint_wait - delta, 0.0)
	else:
		_tank_hint_left = maxf(_tank_hint_left - delta, 0.0)
	tank_hint.visible = _tank_hint_left > 0.0 and _tank_hint_wait <= 0.0 and _banner_left <= 0.0
	tank_hint.modulate.a = clampf(_tank_hint_left / 1.0, 0.0, 1.0) # fades out in the last second
	wave_banner.modulate.a = clampf(_banner_left / 0.6, 0.0, 1.0) # fades out in the last 0.6 s
	banner_sub.modulate.a = wave_banner.modulate.a
	banner_date.modulate.a = wave_banner.modulate.a
	# UX7 (owner): the top block (battle, enemies, kills / deaths) waits while a banner is up.
	var top_a: float = 1.0 - wave_banner.modulate.a
	for n in TOP_BLOCK:
		($WavePanel.get_node(n) as CanvasItem).modulate.a = top_a


## Artillery: warning, then "stay in the trench" while it lasts (nothing shown when it ends).
func _update_artillery() -> void:
	if _artillery == null or not is_instance_valid(_artillery):
		_artillery = get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
		if _artillery == null:
			artillery_label.visible = false
			return
	var now: float = Time.get_ticks_msec() / 1000.0
	var blink: float = 0.6 + 0.4 * sin(now * 9.0)
	if _raid == null or not is_instance_valid(_raid):
		_raid = get_tree().get_first_node_in_group("air_raid") as AirRaid
	if _raid and _raid.phase == AirRaid.Phase.APPROACH:
		_show_artillery("AIR RAID! GET INTO THE TRENCH!", Color(1.0, 0.45, 0.3), blink)
		return
	if _raid and _raid.phase == AirRaid.Phase.BOMBING:
		if ArtilleryBarrage.is_in_shelter(_player) or _player.is_dead:
			artillery_label.visible = false
		else:
			_show_artillery("GET INTO THE TRENCH!", Color(1.0, 0.35, 0.25), blink)
		return
	if MobileBattle.active:
		# MB2: on the gun – duck below the firing hole.
		if _artillery.phase == ArtilleryBarrage.Phase.WARNING:
			_show_artillery("ARTILLERY! CROUCH!", Color(1.0, 0.45, 0.3), blink)
		elif _artillery.phase == ArtilleryBarrage.Phase.FIRING and not ArtilleryBarrage.is_covered(_player) and not _player.is_dead:
			_show_artillery("CROUCH!", Color(1.0, 0.35, 0.25), blink)
		else:
			artillery_label.visible = false
		return
	if _artillery.phase == ArtilleryBarrage.Phase.WARNING:
		_show_artillery("ARTILLERY! GET DOWN INTO THE TRENCH!", Color(1.0, 0.45, 0.3), blink)
	elif _artillery.phase == ArtilleryBarrage.Phase.FIRING:
		if ArtilleryBarrage.is_in_shelter(_player) or _player.is_dead:
			artillery_label.visible = false # no text while you are down in the trench
		else:
			_show_artillery("GET INTO THE TRENCH!", Color(1.0, 0.35, 0.25), blink)
	else:
		artillery_label.visible = false


func _show_artillery(text: String, color: Color, alpha: float) -> void:
	artillery_label.visible = not end_screen.visible
	artillery_label.text = text
	_set_label_color(artillery_label, color)
	artillery_label.modulate.a = alpha


## A wave has been cleared: a new day – the day screen with the photo and front report
## (in order: wave 1 → the first report). Not after the last wave: the end screen takes over.
func _update_day_screen() -> void:
	var cleared: int = _director.waves_cleared if _director else 0
	if cleared > _last_cleared:
		_last_cleared = cleared
		# Test mode: the waves before the chosen one were skipped – no day screens for them.
		if MobileBattle.active:
			# MB2: no day screen between the waves – a short banner, the gunner stays on his gun.
			if not _director.is_over():
				wave_banner.text = "WAVE %d HELD" % cleared
				banner_date.text = ""
				banner_sub.text = ""
				_banner_left = wave_banner_time
			return
		if not _director.is_over() and cleared >= _director.start_wave:
			# "BATTLE n COMPLETED" over the battlefield first; the day screen fades in after it.
			wave_banner.text = "BATTLE %d COMPLETED" % cleared
			banner_date.text = _battle_date(cleared)
			banner_sub.text = ""
			_banner_left = day_screen.intro_delay
			day_screen.open(cleared, front_reports)


## The first battle with tanks: tells where the Molotov cocktails are and how to use them.
## The keys come from the Input Map (the same names as the Controls screen).
func _show_tank_hint(heavy: bool = false) -> void:
	_tank_hint_shown = true
	_tank_hint_left = tank_hint_time
	_tank_hint_wait = _banner_left
	var k := ControlsPanel.key_text
	tank_hint.text = "TANKS ARE COMING!\nMolotov cocktails are in boxes in the trench – walk up to one and press [%s]\n[%s] bottle in hand  ·  hold [%s] to light it\n[%s] throw – aim for the engine deck at the back" \
			% [k.call("interact"), k.call("molotov"), k.call("aim"), k.call("fire")]
	if heavy:
		tank_hint.text += "\nThe big SMK tank needs TWO bottles on its engine deck"


func _show_message(text: String) -> void:
	_message = text
	_message_until = Time.get_ticks_msec() / 1000.0 + 2.0


func _update_death() -> void:
	death_screen.visible = _player.is_dead and not MobileBattle.active # MB2/MB3: no respawn – the end screen says it
	if not _player.is_dead:
		_death_time = -1.0
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if _death_time < 0.0:
		_death_time = now
	var game := get_tree().get_first_node_in_group("game") as Game
	var total: float = game.respawn_time if game else 5.0
	respawn_label.text = "Respawning in %d..." % maxi(ceili(total - (now - _death_time)), 1)
