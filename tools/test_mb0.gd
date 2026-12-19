extends Node
## MB0 lab checks: the lab is kept out of the real game (export filters, feature-only settings),
## the lab page loads, and the gyro → look mapping has the right shape.
## The full proof (production export file by file) is done by hand at each lab build – see notes/tools.md.

const LabGyro = preload("res://lab/lab_gyro.gd")
var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	var cfg := ConfigFile.new()
	check(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads")
	var lab_preset := ""
	for section in cfg.get_sections():
		if not section.begins_with("preset.") or section.ends_with(".options"):
			continue
		var name: String = cfg.get_value(section, "name", "")
		var exclude: String = cfg.get_value(section, "exclude_filter", "")
		if name == "Web Lab":
			lab_preset = section
			check(cfg.get_value(section, "custom_features", "") == "lab", "Web Lab: custom feature 'lab'")
			check(cfg.get_value(section, "export_path", "").begins_with("export/lab/"), "Web Lab: exports to export/lab/ (never docs/)")
			check(cfg.get_value(section + ".options", "vram_texture_compression/for_mobile", false) == true, "Web Lab: phone texture formats on")
		else:
			check(exclude.contains("lab/*"), "%s: lab/* is excluded" % name)
			check(cfg.get_value(section, "custom_features", "") == "", "%s: no custom features" % name)
	check(lab_preset != "", "the Web Lab preset exists")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://ui/main_menu.tscn", "the game still starts in the main menu")
	check(not OS.has_feature("lab"), "this run is not a lab build")
	var lab: Node = load("res://lab/mb0_lab.tscn").instantiate()
	add_child(lab)
	await get_tree().process_frame
	check(lab.get_child_count() > 0, "the lab page builds")
	lab.queue_free()
	# Phone sideways (90°), the owner's phone (alpha/beta/gamma = device x/y/z): turning left = alpha + → yaw +;
	# tilting up = beta − → pitch +.
	var l: Vector2 = LabGyro.look_rate(Vector3(90, 0, 0), 90, false, false)
	check(l.y > 1.5 and absf(l.x) < 0.001, "90°: alpha (device x) turns left/right")
	l = LabGyro.look_rate(Vector3(0, -90, 0), 90, false, false)
	check(l.x > 1.5 and absf(l.y) < 0.001, "90°: beta (device y) tilts up/down")
	check(LabGyro.look_rate(Vector3(90, 0, 0), 270, false, false).y < -1.5, "270°: the other way round")
	check(LabGyro.look_rate(Vector3(90, 0, 0), 90, true, false).y < -1.5, "invert left/right works")
	l = LabGyro.look_rate(Vector3(0, 90, 0), 90, false, false, false) # standard order: beta = device x
	check(l.y > 1.5 and absf(l.x) < 0.001, "standard order: beta turns left/right")
	check(absf(LabGyro.look_rate(Vector3(0, 0, 90), 90, false, false).length()) < 0.001, "turning around the screen (z) does nothing")
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
