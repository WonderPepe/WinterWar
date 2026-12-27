extends SceneTree
## Checks the EXPORTED game data (export/web/index.pck), not the project files:
##   godot --headless --main-pack export/web/index.pck --script <full path>/tools/check_web_pack.gd
## Found in P2: a "@export var x: PackedStringArray = []" lost its values when the export
## converted scenes to binary – the web build then showed parts that should be hidden.

func _initialize() -> void:
	run()


func run() -> void:
	await process_frame
	var fails := 0
	var vm: Node = load("res://scenes/weapons/mosin_viewmodel.tscn").instantiate()
	root.add_child(vm)
	var gun: Node = load("res://scenes/weapons/maxim_mg.tscn").instantiate()
	root.add_child(gun)
	var suomi: Node = load("res://scenes/weapons/suomi_viewmodel.tscn").instantiate()
	root.add_child(suomi)
	await process_frame
	for check in [
		[(vm.get("hidden_part_names") as PackedStringArray).size() == 3, "Mosin hidden parts kept in the export"],
		[(vm.get("bolt_part_names") as PackedStringArray).size() == 5, "Mosin bolt parts kept in the export"],
		[(gun.get("turning_part_names") as PackedStringArray).size() > 10, "Maxim turning parts kept in the export"],
		[not (vm.find_child("LP_Clip", true, false) as Node3D).visible, "loose clip hidden in the export"],
		[vm.get_node_or_null("Model/GripR") != null and vm.get_node_or_null("Model/Bolt/BoltGrip") != null, "W2: hand grip points in the export"],
		[gun.get("_belt") != null and gun.get("_turn_pivot") != null, "W4c: the Maxim's running belt works in the export"],
		[ResourceLoader.exists("res://assets/audio/steam_hiss.wav"), "W2: steam sound in the export"],
		[suomi.get_node_or_null("Model/CockingHandle/BoltGrip") != null and suomi.get_node_or_null("Model/EjectionPort") != null, "W3: Suomi cocking handle + ejection port in the export"],
		[(suomi.get("_cases") as Array).size() == 12, "W3: Suomi case pool in the export"],
		[ResourceLoader.exists("res://assets/audio/recorded/cock_suomi.ogg"), "W3: Suomi cocking sound in the export"],
		[(load("res://resources/weapons/puukko.tres") as WeaponData).is_melee and load("res://assets/models/weapons/puukko/model.gltf") != null, "MC3: the puukko (data + model) in the export"],
		[(load("res://resources/difficulty/normal.tres") as DifficultyData).waves.size() == 10, "G2: wave list kept in the export"],
		[(load("res://resources/difficulty/hard.tres") as DifficultyData).waves[9].riflemen == 24, "G2: wave list values kept in the export"],
		[(load("res://resources/enemies/soviet_officer.tres") as EnemyData).kind == EnemyData.Kind.OFFICER, "G2: officer data in the export"],
		[ResourceLoader.exists("res://scenes/enemies/soviet_mg_gunner.tscn"), "G2: machine-gunner scene in the export"],
		[ResourceLoader.exists("res://assets/audio/officer_whistle_placeholder.wav"), "G2: whistle sound in the export"],
		[(load("res://resources/front_reports.tres") as FrontReports).texts.size() == 10, "front reports in the export"],
		[load("res://assets/fonts/FreeMonoBold.ttf") is Font, "telegram font in the export"],
		[(load("res://resources/front_reports.tres") as FrontReports).get_photo(10) != null, "day-screen photos in the export"],
		[load("res://resources/shaders/old_photo.gdshader") is Shader, "old-photo shader in the export"],
		[load("res://assets/photos/menu_sa_kuva_144608.jpg") is Texture2D, "main-menu photo in the export (UX5)"],
		[(load("res://assets/audio/background/plane_flyover_viima.ogg") as AudioStream).get_length() > 35.0, "plane fly-over sound in the export"],
		[(load("res://assets/audio/artillery/barrage.ogg") as AudioStream).get_length() > 27.0, "artillery barrage sound in the export"],
		[(load("res://resources/difficulty/normal.tres") as DifficultyData).waves[4].barrage, "barrage flags kept in the export"],
		[(load("res://resources/difficulty/normal.tres") as DifficultyData).waves[6].tanks == 2, "T3: tanks per wave kept in the export"],
		[ResourceLoader.exists("res://scenes/enemies/soviet_tank.tscn"), "T1: tank scene in the export"],
		[(load("res://assets/models/vehicles/smk/model.gltf") as PackedScene).instantiate().find_child("broken_track_L", true, false) != null, "T7: SMK model with its broken track in the export"],
		[_menu_text().contains("lm9241221"), "T7: the SMK's author is on the Credits screen (CC-BY)"],
		[(load("res://resources/difficulty/normal.tres") as DifficultyData).waves[2].heavy_tanks == 1, "T7: the SMK is in battle 3"],
		[(load("res://assets/models/vehicles/t26/model.gltf") as PackedScene).instantiate().find_child("vertices_001", true, false) != null, "T1: T-26 turret part in the export"],
		[(load("res://assets/audio/tank/engine_a.ogg") as AudioStreamOggVorbis).loop, "T1: tank engine loop in the export"],
		[ResourceLoader.exists("res://assets/audio/tank/dt_shot.ogg") and ResourceLoader.exists("res://assets/audio/tank/gun_bang.ogg"), "T1: tank gun sounds in the export"],
		[ResourceLoader.exists("res://scenes/props/molotov_crate.tscn"), "T2: Molotov box in the export"],
		[RecordedSounds.pick("molotov_break") != null and RecordedSounds.pick("molotov_ignite") != null and RecordedSounds.pick("molotov_throw") != null, "T2: Molotov sounds in the export"],
		[(RecordedSounds.pick("fire_loop") as AudioStreamOggVorbis).loop, "T2: fire loop loops in the export"],
		[(load("res://scenes/player.tscn") as PackedScene).instantiate().get_node_or_null("Molotov") is MolotovHandler, "T2: player's Molotov handler in the export"],
		[(load("res://scenes/game.tscn") as PackedScene).instantiate().get_node_or_null("Molotovs") is MolotovManager, "T2: Molotov manager in the export"],
		[(load("res://scenes/game.tscn") as PackedScene).instantiate().get_node_or_null("Grenades") is GrenadeManager, "GR1: grenade manager in the export"],
		[GrenadeManager.make_grenade(true).find_child("Lever", true, false) != null, "GR1: F-1 grenade model (body + lever) in the export"],
		[(load("res://resources/enemies/soviet_mg_gunner.tres") as EnemyData).grenades_max == 0 and (load("res://resources/enemies/soviet_rifleman.tres") as EnemyData).grenades_max == 2, "GR1: grenade counts kept in the export"],
		[(load("res://scenes/enemies/soviet_rifleman.tscn") as PackedScene).instantiate().get_node("StateSync").replication_config.has_property(NodePath(".:is_throwing")), "GR1: throw synced in the export"],
		[(load("res://scenes/enemies/soviet_tank.tscn") as PackedScene).instantiate().get_node_or_null("TrackAnimator") is TrackAnimator, "T6: the tank's TrackAnimator in the export"],
		[load("res://resources/shaders/tank_track.gdshader") is Shader and load("res://resources/shaders/tank_wheels.gdshader") is Shader, "T6: track and wheel shaders in the export"],
	]:
		print(("PASS  " if check[0] else "FAIL  ") + check[1])
		if not check[0]:
			fails += 1
	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	quit()


## All the text written into the main menu's scene (the Credits screen).
func _menu_text() -> String:
	var out: String = ""
	var menu: Node = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	for l in menu.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	for l in menu.find_children("*", "RichTextLabel", true, false):
		out += (l as RichTextLabel).text + "\n"
	menu.free()
	return out
