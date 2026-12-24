extends Node
## Automated test for MP1 + W4: the Maxim on its tripod and table, in few draw calls (joined parts, belt as MultiMesh) and the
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

	# --- The Maxim: 27 separate parts → 3 draw calls (W4: the wheeled carriage is gone) ---
	var model: Node = gun.get_node("Model")
	var draws := 0
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		if not (node as Node3D).is_visible_in_tree():
			continue
		draws += (node as MeshInstance3D).mesh.get_surface_count() if node is MeshInstance3D else 1
	check(draws == 3, "the Maxim's model is drawn in 3 pieces: gun, cartridges, empty belt (%d)" % draws)
	for part_name in ["kolo_P_25", "kolo_P_001_29", "Belka_26", "potpurka_27", "podpurkapodkarabin_28", "Pojemnik_13", "pojemnikPokrywa_14"]:
		check(not (model.find_child(part_name, true, false) as Node3D).is_visible_in_tree(), "W4: no carriage part in the bunker: " + part_name)
	# --- W4: the tripod, table and shelf (one mesh) and the cradle that turns with the gun ---
	var mount := gun.get_node("Mount") as MeshInstance3D
	var cradle := gun.get_node("Pivot/Cradle") as MeshInstance3D
	check(mount.mesh.get_surface_count() == 1 and cradle.mesh.get_surface_count() == 1 \
			and mount.mesh.surface_get_material(0) == cradle.mesh.surface_get_material(0), "mount and cradle: one draw call each, one material")
	var box: AABB = mount.mesh.get_aabb()
	check(box.position.z > -0.1, "the mount stands inside the room, not in the front wall (z %.3f)" % box.position.z)
	check(box.end.y < 0.238, "nothing of it reaches up into the firing slit (y %.3f)" % box.end.y)
	var shape := gun.get_node("PlatformCollision") as CollisionShape3D
	check(absf(shape.position.y + (shape.shape as BoxShape3D).size.y / 2.0 + 0.13) < 0.001, "the table's collision ends at its top")
	var cartridges := gun._turn_pivot.get_node("Belt/Cartridges") as MultiMeshInstance3D
	var cases := gun._turn_pivot.get_node("Belt/EmptyBelt") as MultiMeshInstance3D
	check(cases.multimesh.mesh == gun.empty_belt_mesh and gun.empty_belt_mesh.surface_get_array_index_len(0) / 3 == 144, "W4b: the belt comes out empty on the left (no brass in it)")
	check(gun._turn_pivot.has_node("JoinedGun") and not gun._turn_pivot.has_node("JoinedMount"), "the gun turns, the mount stays")
	var body := (gun._turn_pivot.get_node("JoinedGun") as MeshInstance3D).mesh as ArrayMesh
	check(body.surface_get_array_index_len(0) / 3 == 2242 + 400 - 346, "nothing lost from the gun's body but its old grips and trigger (W5: 346 triangles)")
	var unit := true
	for n: Vector3 in (body.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		unit = unit and absf(n.length() - 1.0) < 0.02
	check(unit, "the joined body's normals are sound")

	# --- W4c: the belt really runs (what is DRAWN: every set transform is worked out by `_along`; headless Godot keeps
	# no MultiMesh numbers, so its places are checked through the same function) ---
	var belt = gun._belt
	var right := func() -> int: return cartridges.multimesh.visible_instance_count
	var left := func() -> int: return cases.multimesh.visible_instance_count
	await frames(2)
	check(left.call() == 3, "a full belt: only its end shows on the left (%d)" % left.call())
	var steps := PackedFloat32Array()
	gun.set_process(false) # (run by hand, 60 frames a second)
	var shot: float = gun.data.get_shot_interval()
	for k in 12:
		if k % 6 == 0:
			gun.ammo -= 1
		belt.run(shot / 6.0, gun.ammo, 250, -1.0, shot)
		steps.append(belt._feed)
	var even := true
	for k in range(1, 6):
		even = even and absf((steps[k - 1] - steps[k]) - 1.0 / 6.0) < 0.01
	check(even, "one shot: the belt runs one step, evenly over the whole shot %s" % steps.slice(0, 6))
	var y0: float = belt._along(belt._right_path, 6.0).origin.y
	var y1: float = belt._along(belt._right_path, 5.5).origin.y
	check(y1 > y0 + 0.5, "…upwards out of the box, half a step in half a shot")
	var grew: Array = []
	for rounds: int in [245, 230, 200, 100, 0]:
		belt.run(shot, rounds, 250, -1.0, shot)
		belt.run(2.0, rounds, 250, -1.0, shot)
		grew.append(left.call())
	check(grew == [8, 23, 43, 43, 43], "the empty belt grows on the left, then the pile is full %s" % [grew])
	check(right.call() == 0, "no rounds left: nothing hangs on the right")
	belt.run(shot, 4, 250, -1.0, shot)
	belt.run(2.0, 4, 250, -1.0, shot)
	check(right.call() == 4, "4 rounds left: 4 on the belt")
	belt.run(0.1, 100, 250, 0.2, shot)
	check(left.call() > 0, "reload: the old belt is being pulled out…")
	belt.run(0.1, 100, 250, 0.45, shot)
	check(left.call() == 0 and right.call() == 0, "…and is gone from both sides before the new one comes (%d, %d)" % [left.call(), right.call()])
	belt.run(0.1, 100, 250, 0.7, shot)
	check(right.call() == 14, "the new belt has come up out of the box")
	belt.run(0.1, 100, 250, 0.99, shot)
	check(left.call() == 3, "its end comes out on the left")
	gun.ammo = 100
	gun.set_process(true)
	gun.start_reload()
	await get_tree().create_timer(gun.data.reload_time * 0.45).timeout
	check(gun.is_reloading and left.call() == 0, "the same through the gun's own reload")
	gun.is_reloading = false
	gun.ammo = 250
	await get_tree().create_timer(1.2).timeout
	check(belt._drawn == "250", "a silent gun: no belt work")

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
