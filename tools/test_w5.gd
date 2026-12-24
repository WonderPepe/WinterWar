extends Node
## Automated test for W5: the Maxim's real handgrip and thumb trigger – shape, press / hold / release, and that the hands
## never go through the grips, the plate, the brackets or the button.

const Builder = preload("res://tools/build_maxim_grip.gd")
const B = FirstPersonArms.Bone

var fails := 0
var p: Player
var gun: MountedGun
var arms: FirstPersonArms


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


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func run() -> void:
	RunSave.active = false
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	game.get_node("PauseMenu").free() # (it would pause the game: no mouse here)
	await seconds(0.6)
	p = get_tree().get_first_node_in_group("players")
	p.input.set_process(false)
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	gun = get_tree().get_first_node_in_group("mounted_guns")
	arms = p.camera.get_node("Arms")

	# --- the shape ---
	var handgrip := gun.get_node("Pivot/Handgrip") as MeshInstance3D
	var lever := gun.get_node("Pivot/Trigger") as MeshInstance3D
	check(handgrip.mesh.get_surface_count() == 2 and lever.mesh.get_surface_count() == 1, "handgrip + trigger: 3 draw calls")
	for mi: MeshInstance3D in [handgrip, lever]:
		for s in mi.mesh.get_surface_count():
			check(_inside_out(mi.mesh.surface_get_arrays(s)) == 0, "%s, surface %d: every face looks outwards (nothing see-through)" % [mi.name, s])
	var body := (gun._turn_pivot.get_node("JoinedGun") as MeshInstance3D)
	var to_pivot: Transform3D = gun.pivot.global_transform.affine_inverse() * body.global_transform
	var furthest: float = -1.0
	for s in body.mesh.get_surface_count():
		var arr: Array = body.mesh.surface_get_arrays(s)
		for i: int in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
			furthest = maxf(furthest, (to_pivot * (arr[Mesh.ARRAY_VERTEX][i] as Vector3)).z)
	check(furthest < 0.3856, "the model's own block grips are gone (it ends at z %.4f)" % furthest)

	# --- on the gun ---
	check(not arms._spade_instance.visible, "off the gun: the ordinary mittens")
	p.global_position = gun.exit_point.global_position
	await get_tree().physics_frame
	await get_tree().physics_frame
	p.input.request_interact()
	await seconds(0.3)
	check(p.get_mounted_gun() == gun, "on the Maxim")
	check(arms._spade_instance.visible and not arms._mesh_instance.visible, "the mittens are closed round the grips")
	check(gun.trigger_press == 0.0 and lever.rotation.x == 0.0, "thumbs and trigger at rest")
	await _hands_fit("at rest")

	# --- press, hold, release ---
	gun.ammo = 250
	p.input.fire_held = true
	await seconds(0.25)
	check(gun.trigger_press == 1.0 and rad_to_deg(lever.rotation.x) < -10.9, "firing: the thumbs push the trigger in")
	var held: bool = true
	var shots_from: int = gun.ammo
	for i in 60:
		await frames(1)
		held = held and gun.trigger_press == 1.0
	check(held and gun.ammo < shots_from, "…and keep it down during the whole burst")
	p.input.fire_held = false
	await frames(2)
	check(gun.trigger_press < 1.0, "mouse button released: they start back at once")
	await seconds(0.4)
	check(gun.trigger_press == 0.0 and lever.rotation.x == 0.0, "…to their resting places")
	# --- the shot comes when the button is in, never before (owner, 24 Dec) ---
	for tap: bool in [false, true]:
		await frames(1) # (from here on in step with the frames: the game sees even a one-frame click)
		var before: int = gun.ammo
		var clicked: int = Time.get_ticks_msec()
		var press_at_shot: float = -1.0
		var in_at_shot: float = 0.0
		var waited: int = 0
		p.input.fire_held = true
		for i in 120:
			await frames(1)
			if tap:
				p.input.fire_held = false # a click of a single frame
			if press_at_shot < 0.0 and gun.ammo < before:
				press_at_shot = gun.trigger_press
				in_at_shot = -rad_to_deg(lever.rotation.x)
				waited = Time.get_ticks_msec() - clicked
				p.input.fire_held = false
		check(press_at_shot == 1.0 and in_at_shot > 10.9, "%s: the first shot leaves with the button fully in (thumbs %.2f, lever %.1f°, %d ms after the click)" % ["one-frame click" if tap else "button held", press_at_shot, in_at_shot, waited])
		check(waited < 110, "…and the wait is too short to feel")
		if tap:
			check(gun.ammo == before - 1, "a click of one frame still fires exactly one round")
		await seconds(0.4)
		check(gun.trigger_press == 0.0, "…and the thumbs are back at rest")

	# --- when the gun can't fire the thumbs let go ---
	p.input.fire_held = true
	p.weapons._next_fire_time = INF # (no shots: only the thumbs are looked at)
	await seconds(0.3)
	check(gun.trigger_press == 1.0, "button held")
	gun.is_overheated = true
	gun.heat = 1.0
	await seconds(0.4)
	check(gun.trigger_press == 0.0, "overheated: they let go")
	gun.is_overheated = false
	gun.heat = 0.0
	gun.ammo = 0
	await seconds(0.2)
	check(gun.trigger_press == 0.0, "empty belt: not pressed")
	gun.ammo = 100
	p.is_crouching = true
	check(not p.weapons.is_pressing_spade_trigger(), "ducked on the gun: not pressed")
	p.is_crouching = false
	p.input.fire_held = false
	await seconds(0.4)

	# --- nothing goes through anything, all the way through the press ---
	gun.set_process(false)
	for press: float in [0.0, 0.2, 0.4, 0.55, 0.65, 0.8, 1.0]:
		gun.trigger_press = press
		lever.rotation.x = -deg_to_rad(gun.trigger_turn_deg) * gun._button_in()
		await _hands_fit("press %.2f" % press)
	var tip: Vector3 = _tip(true)
	var button: Vector3 = lever.transform * Vector3(0.0165, Builder.PADY - Builder.PIV.y, Builder.PADZ - Builder.PIV.z)
	check(tip.distance_to(button) < 0.02, "pressed: the right thumb is on the button (%.1f mm from its middle to the face)" % (tip.distance_to(button) * 1000.0))
	check(absf(_tip(false).x + tip.x) < 0.001, "…and the left one beside it")
	gun.trigger_press = 0.0
	lever.rotation.x = 0.0
	gun.set_process(true)

	# --- turned and tilted, in the sights ---
	p.input.aim_held = true
	p.input.look_yaw = gun.get_base_yaw() + deg_to_rad(20.0)
	p.input.look_pitch = deg_to_rad(-6.0)
	await seconds(0.6)
	await _hands_fit("turned 20° and aiming down")
	p.input.aim_held = false
	p.input.look_yaw = gun.get_base_yaw()
	p.input.look_pitch = 0.0

	# --- a new belt: the right hand opens, goes to the belt and comes back ---
	gun.ammo = 100
	gun.start_reload()
	await seconds(1.5)
	check(gun.right_hand_off > 0.9 and arms.skeleton.get_bone_pose_scale(B.OPEN_HAND_R).x > 0.9 \
			and arms.skeleton.get_bone_pose_scale(B.SPADE_HAND_R).x < 0.01, "new belt: the right hand is open, on the belt")
	await _hands_fit("during the reload", true)
	gun._reload_timer = 0.0
	await seconds(0.3)
	check(arms.skeleton.get_bone_pose_scale(B.SPADE_HAND_R).x == 1.0 and arms.skeleton.get_bone_pose_scale(B.OPEN_HAND_R).x < 0.01, "…and closed round the grip again")

	# --- off the gun ---
	p.input.request_interact()
	await seconds(0.3)
	check(p.get_mounted_gun() == null and arms._mesh_instance.visible and not arms._spade_instance.visible \
			and arms.skeleton.get_bone_pose_scale(B.THUMB_R) == Vector3.ONE and arms.skeleton.get_bone_pose_scale(B.INDEX_R) == Vector3.ONE,
			"off the gun: the ordinary mittens again, whole")
	# --- another player's gun: the trigger follows the shots ---
	gun._show_fire(false)
	await frames(1)
	check(gun.trigger_press > 0.9, "someone else fires: his trigger moves too")
	await seconds(0.6)
	check(gun.trigger_press == 0.0, "…and comes back")
	print("RESULT: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	get_tree().quit(1 if fails else 0)


## How many triangles are wound the wrong way round (Godot draws only the side they are clockwise from).
func _inside_out(arr: Array) -> int:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bad: int = 0
	for t in range(0, index.size(), 3):
		var face: Vector3 = (v[index[t + 2]] - v[index[t]]).cross(v[index[t + 1]] - v[index[t]])
		if face.length() > 1e-10 and face.dot(n[index[t]] + n[index[t + 1]] + n[index[t + 2]]) < 0.0:
			bad += 1
	return bad


## The middle of a thumb's tip now (Pivot's space).
func _tip(right: bool) -> Vector3:
	var bone: int = B.SPADE_TIP_R if right else B.SPADE_TIP_L
	return gun.pivot.global_transform.affine_inverse() * arms.skeleton.global_transform * arms.skeleton.get_bone_global_pose(bone) \
			* Vector3(0, -FirstPersonArms.SPADE_THUMB_2, 0)


## Every corner of the drawn arms against the solid parts of the gun: how deep is the deepest one (mm)?
func _hands_fit(when: String, left_only: bool = false) -> void:
	await frames(2)
	var arr: Array = arms._spade_instance.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var sk: Skeleton3D = arms.skeleton
	var to_pivot: Transform3D = gun.pivot.global_transform.affine_inverse() * sk.global_transform
	var mats: Array[Transform3D] = []
	for i in sk.get_bone_count():
		mats.append(to_pivot * sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse())
	var lever_inv: Transform3D = (gun.get_node("Pivot/Trigger") as Node3D).transform.affine_inverse()
	var deep := {"grip": 0.0, "plate": 0.0, "brackets": 0.0, "button": 0.0, "other thumb": 0.0}
	for i in v.size():
		var bone: int = bones[i * 4]
		if bone in [B.OPEN_HAND_R, B.THUMB_R, B.INDEX_R]:
			continue # hidden unless a new belt goes in
		if left_only and bone in [B.UPPER_R, B.FORE_R, B.HAND_R, B.SPADE_HAND_R, B.SPADE_THUMB_R, B.SPADE_TIP_R]:
			continue
		var q := Vector3.ZERO
		for k in 4:
			if weights[i * 4 + k] > 0.0:
				q += (mats[bones[i * 4 + k]] * v[i]) * weights[i * 4 + k]
		if q.y > -0.0575 and q.y < 0.139:
			var t: float = clampf((q.y - Builder.GRIP_LOW) / (Builder.GRIP_TOP - Builder.GRIP_LOW), 0.0, 1.0)
			deep["grip"] = maxf(deep["grip"], Builder.grip_radius(t) - Vector2(absf(q.x) - Builder.X, q.z - Builder.GZ).length())
		if absf(q.x) < 0.0735 and q.y > -0.03 and q.y < 0.15:
			deep["plate"] = maxf(deep["plate"], (0.395 if absf(q.x) < 0.0415 else 0.389) - q.z)
		# The four brackets run from the plate to the grips' ends (bars 7 / 6 mm thick, 14 mm wide).
		var x: float = absf(q.x)
		for bar: Array in [[Vector3(0.030, 0.131, 0.4), Vector3(0.049, 0.1365, 0.42), 0.0035], [Vector3(0.047, 0.1365, 0.418), Vector3(Builder.X, 0.1385, Builder.GZ), 0.0035],
				[Vector3(0.030, -0.0335, 0.4), Vector3(0.056, -0.037, 0.425), 0.003], [Vector3(0.054, -0.037, 0.423), Vector3(Builder.X, -0.040, Builder.GZ), 0.003]]:
			var near: Vector3 = Geometry3D.get_closest_point_to_segment(Vector3(x, q.y, q.z), bar[0], bar[1])
			var off: Vector3 = Vector3(x, q.y, q.z) - near
			if Vector2(off.x, off.z).length() < 0.007:
				deep["brackets"] = maxf(deep["brackets"], (bar[2] as float) - absf(off.y))
		var b: Vector3 = lever_inv * q
		var face: float = Builder.PADZ - Builder.PIV.z
		if pow(b.x / 0.024, 2) + pow((b.y - (Builder.PADY - Builder.PIV.y)) / 0.0142, 2) < 1.0 and b.z > face - 0.0065:
			deep["button"] = maxf(deep["button"], face - b.z)
		if bone in [B.SPADE_THUMB_R, B.SPADE_TIP_R]:
			deep["other thumb"] = maxf(deep["other thumb"], -q.x)
		elif bone in [B.SPADE_THUMB_L, B.SPADE_TIP_L]:
			deep["other thumb"] = maxf(deep["other thumb"], q.x)
	var ok: bool = deep["button"] < 0.0015 # the wool gives a little
	for part: String in ["grip", "plate", "brackets", "other thumb"]:
		ok = ok and deep[part] < 0.0005
	var said := PackedStringArray()
	for part: String in deep:
		if deep[part] > 0.0:
			said.append("%s %.1f mm" % [part, deep[part] * 1000.0])
	check(ok, "%s: the hands don't go through the gun%s" % [when, "" if said.is_empty() else " (" + ", ".join(said) + ")"])
