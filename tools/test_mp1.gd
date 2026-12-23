extends Node
## Automated test for MP1: the Maxim in few draw calls (joined parts, belt as MultiMesh) and the
## HUD that only touches its labels when something changes.

var fails := 0
var game: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	run()


func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame


func run() -> void:
	RunSave.active = false
	MobileBattle.active = true
	game = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	await get_tree().create_timer(0.6).timeout
	var gun := get_tree().get_first_node_in_group("mounted_guns") as MountedGun

	# --- The Maxim: 27 separate parts → 6 draw calls ---
	var model: Node = gun.get_node("Model")
	var draws := 0
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		if not (node as Node3D).is_visible_in_tree():
			continue
		draws += (node as MeshInstance3D).mesh.get_surface_count() if node is MeshInstance3D else 1
	check(draws == 6, "the Maxim's model is drawn in 6 pieces (%d)" % draws)
	var cartridges := gun._turn_pivot.get_node("BeltCartridges") as MultiMeshInstance3D
	var cases := gun._turn_pivot.get_node("BeltCases") as MultiMeshInstance3D
	check(cartridges.multimesh.instance_count == 11 and cases.multimesh.instance_count == 7, "11 cartridges and 7 empty cases on the belt")
	check(gun._turn_pivot.has_node("JoinedGun") and not gun._turn_pivot.has_node("JoinedMount"), "the gun turns, the mount stays")
	var body := (gun._turn_pivot.get_node("JoinedGun") as MeshInstance3D).mesh as ArrayMesh
	check(body.surface_get_array_index_len(0) / 3 == 2242 + 400, "nothing lost from the gun's body")
	var unit := true
	for n: Vector3 in (body.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		unit = unit and absf(n.length() - 1.0) < 0.02
	check(unit, "the joined body's normals are sound")

	# --- Firing: the drawn belt follows the animated parts (headless Godot keeps no MultiMesh numbers, so
	# here only: the parts move and the belt is told each time; the picture was compared in the cloud) ---
	check(gun._belt_anim.mixer_applied.is_connected(gun._update_belt), "the belt is told whenever the animation moved the parts")
	var list: Array = gun._belt_groups[0][1]
	var before: Array = list.map(func(m: MeshInstance3D) -> Transform3D: return (m.get_parent() as Node3D).transform)
	var told := [0]
	gun._belt_anim.mixer_applied.connect(func() -> void: told[0] += 1)
	gun.play_local_fire()
	var moved := false
	for k in 6:
		await frames(1)
		for i in list.size():
			moved = moved or not ((list[i] as Node3D).get_parent() as Node3D).transform.is_equal_approx(before[i])
	check(moved and told[0] > 0, "the belt's parts move while firing, and the drawn belt with them")
	await get_tree().create_timer(0.5).timeout
	told[0] = 0
	await frames(10)
	check(told[0] == 0, "no belt work while the gun is silent (%d)" % told[0])

	# --- The HUD: no theme change on a label whose colour stays the same ---
	var hud := game.get_node("HUD") as HUD
	var changes := [0]
	hud.trench_label.theme_changed.connect(func() -> void: changes[0] += 1)
	hud._set_label_color(hud.trench_label, Color(0.1, 0.2, 0.3))
	check(hud.trench_label.get_theme_color("font_color") == Color(0.1, 0.2, 0.3), "a new colour is set")
	await frames(3) # (the HUD puts its own colour back)
	changes[0] = 0
	await frames(10)
	check(changes[0] == 0, "the GOT PAST label is left alone while nothing changes (%d)" % changes[0])
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	director.got_past = director.trench_limit - 1
	await frames(2)
	check(hud.trench_label.visible and hud.trench_label.get_theme_color("font_color") == HUD.TRENCH_URGENT, "one more and it's lost: GOT PAST shows, in the urgent colour")
	director.got_past = 0
	gun.heat = 1.0
	await frames(2)
	var fill := hud.heat_bar.get_theme_stylebox("fill") as StyleBoxFlat
	check(fill.bg_color.r > 0.9 and fill.bg_color.g < 0.35, "a boiling Maxim: the heat bar is red")
	check(hud.bandage_label.text == "", "no bandage line on the phone")
	MobileBattle.active = false
	print("RESULT: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	get_tree().quit(1 if fails else 0)
