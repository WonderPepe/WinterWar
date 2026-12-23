extends Node
## Automated test for W2: first-person arms, closer aiming, Maxim sights/belt/heat (not part of the game).
##   godot --headless --path . --script tools/run.gd -- tools/test_w2.gd

var p: Player
var wc: WeaponController
var arms: FirstPersonArms
var gun: MountedGun
var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	await get_tree().process_frame
	get_tree().root.add_child(load("res://scenes/game.tscn").instantiate())
	get_tree().root.get_node("Game/PauseMenu").free()
	run()


## AR1b: the mitten's thumb as a line [hinge, tip] in the Model space of the gun in the hands.
func thumb_line(right: bool) -> Array[Vector3]:
	var bone: int = FirstPersonArms.Bone.THUMB_R if right else FirstPersonArms.Bone.THUMB_L
	var hand: int = FirstPersonArms.Bone.HAND_R if right else FirstPersonArms.Bone.HAND_L
	var pose: Transform3D = arms.skeleton.global_transform * arms.skeleton.get_bone_global_pose(bone)
	var sd: float = 1.0 if right else -1.0
	var tip_rest: Vector3 = arms._rest_position(hand) + Vector3(-sd * 0.024, -0.087, -0.05) # see _mitten()
	var tip: Vector3 = pose * (tip_rest - arms._rest_position(bone))
	var to_model: Transform3D = (wc._current_view_model().get_node("Model") as Node3D).global_transform.affine_inverse()
	return [to_model * pose.origin, to_model * tip]


## AR2: the right trigger finger's tip in the Model space of the gun in the hands.
func index_tip() -> Vector3:
	var pose: Transform3D = arms.skeleton.global_transform * arms.skeleton.get_bone_global_pose(FirstPersonArms.Bone.INDEX_R)
	var tip_rest: Vector3 = arms._rest_position(FirstPersonArms.Bone.HAND_R) + Vector3(-0.02, -0.143, -0.034) # see _mitten()
	var tip: Vector3 = pose * (tip_rest - arms._rest_position(FirstPersonArms.Bone.INDEX_R))
	return (wc._current_view_model().get_node("Model") as Node3D).global_transform.affine_inverse() * tip


## How far the palm of a mitten is from where it should be (metres).
func hand_error(right: bool, grip: Transform3D) -> float:
	var bone: int = FirstPersonArms.Bone.HAND_R if right else FirstPersonArms.Bone.HAND_L
	var pose: Transform3D = arms.global_transform * arms.skeleton.get_bone_global_pose(bone)
	var contact := FirstPersonArms.PALM_CONTACT
	if not right:
		contact.x = -contact.x
	return (pose * contact).distance_to(grip.origin)


func run() -> void:
	await frames(5)
	p = get_tree().get_first_node_in_group("players")
	wc = p.weapons
	arms = p.camera.get_node_or_null("Arms") as FirstPersonArms
	p.input.set_process(false)
	get_tree().get_first_node_in_group("wave_spawner").set_process(false)
	p.global_position = Vector3(-30, 0.0, 40.0)
	await physics(3)

	# --- Arms on the hand weapons ---
	check(arms != null, "first-person arms under the camera")
	await seconds(0.5)
	check(arms.visible, "arms shown for your own player")
	check(arms._mesh_instance.mesh.get_surface_count() == 1, "arms are one mesh (one draw call)")
	# AR1: folded sleeves, mittens and baked wear stay cheap and use their own matte shader.
	var arm_tris: int = arms._mesh_instance.mesh.surface_get_array_len(0) / 3
	print("      arms: %d triangles" % arm_tris)
	check(arm_tris < 9000, "arms stay under 9000 triangles (AR1)")
	var arm_mat := arms._mesh_instance.material_override as ShaderMaterial
	check(arm_mat != null and arm_mat.shader.resource_path.ends_with("fp_arms.gdshader"), "arms use the fp_arms shader (AR1)")
	var arm_cols: PackedColorArray = arms._mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var darkest: float = 1.0
	for c in arm_cols:
		if c.a > 0.75: # mitten wool
			darkest = minf(darkest, c.v)
	check(darkest < FirstPersonArms.WOOL.v * 0.75, "mitten palms/fingertips are darker than the clean wool (AR1)")
	check(absf(FirstPersonArms.PALM_CONTACT.x) >= 0.029, "palm contact moved out to the thicker mitten (AR1)")

	# W3: the first time the Suomi is taken out it is cocked (no firing or aiming meanwhile);
	# the second time it is not.
	var fresh: ViewModel = wc._view_models[1]
	check(not fresh.is_cocked and fresh.needs_cocking(), "a fresh Suomi is not cocked")
	wc.current_slot = 1
	var cock_start: float = wc.switch_time + ViewModel.COCK_POSE_TIME
	await seconds(cock_start + 0.05)
	p.input.aim_held = true
	await frames(2)
	check(fresh.is_cocking and not wc._can_fire_now() and not wc.is_aiming, "first time out: cocking, no firing or aiming meanwhile")
	await seconds(ViewModel.COCK_PULL_START + ViewModel.COCK_PULL_TIME + 0.02 - 0.05)
	check(fresh._cocking_handle.position.z > fresh.cocking_travel * 0.8, "first time out: the handle is pulled back (%.3f m)" % fresh._cocking_handle.position.z)
	await seconds(ViewModel.COCK_END - ViewModel.COCK_PULL_START - ViewModel.COCK_PULL_TIME + 0.1)
	check(fresh.is_cocked and not fresh.is_cocking and wc._can_fire_now(), "first time out: cocked, ready to fire")
	p.input.aim_held = false
	wc.current_slot = 0
	await seconds(0.5)
	wc.current_slot = 1
	await seconds(wc.switch_time + 0.1)
	check(not fresh.is_cocking and fresh._cocking_handle.position.z < 0.0001 and wc._can_fire_now(), "second time out: no cocking")
	for slot in [0, 1]:
		wc.current_slot = slot
		for aim in [false, true]:
			p.input.aim_held = aim
			await seconds(0.7)
			var grips: Array[Transform3D] = wc.get_hand_grips()
			check(grips.size() == 2, "slot %d: two grip points" % slot)
			if grips.size() == 2:
				var er: float = hand_error(true, grips[0])
				var el: float = hand_error(false, grips[1])
				check(er < 0.01 and el < 0.01, "slot %d %s: mittens on the grips (%.3f / %.3f m off)" % [slot, "aimed" if aim else "hip", er, el])
			if not aim and slot == 0:
				# AR1b: left palm right under the Mosin's fore-end (wood bottom y 0.014 at z -0.27,
				# 2.4 cm wide), its thumb up against the wood's left side – not floating.
				var lt: Array[Vector3] = thumb_line(false)
				check(lt[1].y > 0.025 and lt[1].x > -0.035 and lt[1].x < -0.026,
						"Mosin: left thumb up along the fore-end's left side (tip %s)" % lt[1])
			if not aim and slot == 1:
				# AR1b: the right thumb goes over the stock BEHIND the receiver's end cap (ends at
				# z 0.105) and the cocking handle (ends 0.095), not through them (mitten thumb r 0.017).
				var rt: Array[Vector3] = thumb_line(true)
				check(minf(rt[0].z, rt[1].z) > 0.105 + 0.016 and rt[1].x < rt[0].x - 0.02,
						"Suomi: right thumb over the stock behind the cocking handle (%s → %s)" % [rt[0], rt[1]])
				check(absf(rt[1].z - rt[0].z) < 0.008, "Suomi: right thumb straight across the gun, close to the handle")
	p.input.aim_held = false
	check(is_equal_approx(wc._view_models[0].ads_eye_distance, 0.39) and is_equal_approx(wc._view_models[1].ads_eye_distance, 0.35),
		"aiming closer to the gun (Mosin 0.39 m, Suomi 0.35 m; was 0.42 / 0.40)")

	# AR2: the right trigger finger – resting on the guard at the hip, on the trigger when aiming,
	# outside the guard when sprinting; its tip goes from the side of the stock into the guard.
	for slot in [0, 1]:
		wc.current_slot = slot
		p.input.aim_held = false
		await seconds(1.6) # raise (+ Suomi cocking the first time)
		check(absf(wc.trigger_finger - 0.6) < 0.05, "slot %d hip: trigger finger resting on the guard (%.2f)" % [slot, wc.trigger_finger])
		var tip_rest: Vector3 = index_tip()
		p.input.aim_held = true
		await seconds(0.5)
		check(wc.trigger_finger > 0.95, "slot %d aimed: trigger finger on the trigger (%.2f)" % [slot, wc.trigger_finger])
		var tip_aim: Vector3 = index_tip()
		# the trigger: Mosin blade z ≈ 0.115, Suomi z 0.019–0.027 (both at x 0, y -0.01…-0.04)
		var trig := Vector3(0.0, -0.025, 0.112 if slot == 0 else 0.024)
		check(tip_aim.distance_to(trig) < 0.02 and tip_aim.distance_to(trig) < tip_rest.distance_to(trig),
				"slot %d aimed: finger tip at the trigger (%.3f m away)" % [slot, tip_aim.distance_to(trig)])
		p.input.aim_held = false
		p.is_sprinting = true
		check(wc._trigger_finger_target() == 0.0, "slot %d sprinting: finger outside the guard" % slot)
		p.is_sprinting = false
		await seconds(0.3)
	wc.current_slot = 0
	await seconds(0.6)
	# AR2: the elbow and wrist are shared between two bones (no hard crease).
	var arm_arrays: Array = arms._mesh_instance.mesh.surface_get_arrays(0)
	var arm_bones: PackedInt32Array = arm_arrays[Mesh.ARRAY_BONES]
	var arm_weights: PackedFloat32Array = arm_arrays[Mesh.ARRAY_WEIGHTS]
	var shared_elbow: int = 0
	for i in arm_bones.size() / 4:
		if arm_weights[i * 4 + 1] > 0.2 and arm_bones[i * 4] == FirstPersonArms.Bone.UPPER_R and arm_bones[i * 4 + 1] == FirstPersonArms.Bone.FORE_R:
			shared_elbow += 1
	check(shared_elbow > 100, "elbow shared between upper arm and forearm (%d vertices)" % shared_elbow)
	# AR2: the twist is spread – the upper arm doesn't roll with the hand.
	var up_x: Vector3 = Basis(arms.skeleton.get_bone_pose_rotation(FirstPersonArms.Bone.UPPER_R)).x
	var fo_x: Vector3 = Basis(arms.skeleton.get_bone_pose_rotation(FirstPersonArms.Bone.FORE_R)).x
	var ha_x: Vector3 = Basis(arms.skeleton.get_bone_pose_rotation(FirstPersonArms.Bone.HAND_R)).x
	check(fo_x.angle_to(ha_x) < up_x.angle_to(ha_x) + 0.001, "forearm rolls between the upper arm and the hand")

	# Bolt: the right hand goes to the bolt knob and back.
	wc.current_slot = 0
	await seconds(0.6)
	var vm: ViewModel = wc._view_models[0]
	var rest_r: Vector3 = wc.get_hand_grips()[0].origin
	vm.play_bolt_cycle(1.2)
	await seconds(0.5)
	var bolt_r: Vector3 = wc.get_hand_grips()[0].origin
	check(vm.bolt_hand > 0.9 and bolt_r.distance_to(rest_r) > 0.05, "right hand on the bolt while cycling (%.2f m away)" % bolt_r.distance_to(rest_r))
	# AR3: on the knob the hand follows only a third of the handle's 80° turn, and on the way it
	# swings up over the receiver (not straight through it).
	vm._restart_tween()
	vm.bolt_hand = 1.0
	vm._set_bolt_roll(0.0)
	var hand_down: Basis = wc.get_hand_grips()[0].basis.orthonormalized()
	vm._set_bolt_roll(deg_to_rad(vm.bolt_roll_deg))
	var hand_up: Transform3D = wc.get_hand_grips()[0]
	var hand_turn: float = rad_to_deg(hand_down.get_rotation_quaternion().angle_to(hand_up.basis.orthonormalized().get_rotation_quaternion()))
	check(hand_turn > 15.0 and hand_turn < 40.0, "AR3: hand turns %.0f° with the 80° bolt handle (no wrung wrist)" % hand_turn)
	check(hand_up.origin.distance_to(vm._bolt_grip.global_position) < 0.001, "AR3: palm stays on the knob when the handle is up")
	vm._set_bolt_roll(0.0)
	var model_inv: Transform3D = vm.model.global_transform.affine_inverse()
	var grip_m: Vector3 = model_inv * vm._grip_r.global_position
	var knob_m: Vector3 = model_inv * vm._bolt_grip.global_position
	var half_m: Vector3 = model_inv * vm._hand_to_knob(vm._grip_r.global_transform, 0.5).origin
	check(half_m.y > (grip_m.y + knob_m.y) * 0.5 + 0.01 and half_m.x > (grip_m.x + knob_m.x) * 0.5 + 0.01,
			"AR3: half-way to the knob the hand is up and out from the straight line")
	var through: int = 0
	for i in 11:
		var q: Vector3 = model_inv * vm._hand_to_knob(vm._grip_r.global_transform, i / 10.0).origin
		if absf(q.x) < 0.021 and q.y > 0.0 and q.y < 0.07 and q.z > 0.0 and q.z < 0.2:
			through += 1 # the palm inside the receiver / stock box
	check(through == 0, "AR3: the palm never passes through the receiver on its way to the knob")
	vm.bolt_hand = 0.0
	await seconds(0.3)
	await seconds(1.0)
	check(vm.bolt_hand < 0.01, "right hand back on the grip")
	vm.play_reload(2.0)
	await seconds(0.5)
	check(vm.reload_hand > 0.5, "a hand goes to the pouch when reloading")
	await seconds(2.0)

	# Suomi drum: the left hand holds it; a reload pulls it out, drops it, puts a new one in.
	wc.current_slot = 1
	await seconds(0.6)
	var svm: ViewModel = wc._view_models[1]
	var drum: Node3D = svm._magazine
	check(drum != null and drum.find_child("SuomiKP31_Drum", true, false) != null, "Suomi drum is a movable part")
	var drum_rest: Vector3 = drum.global_position
	var palm_l: Vector3 = wc.get_hand_grips()[1].origin
	check(palm_l.distance_to(drum_rest) < 0.09 and palm_l.y < drum_rest.y, "left hand under the drum (%.3f m from its centre)" % palm_l.distance_to(drum_rest))
	# AR3 (owner: the left hand holds the gun up and pulls it back): the palm cups the drum's
	# front-lower edge – just outside the rim (radius 0.077), in front of the drum's centre.
	var palm_m: Vector3 = svm.model.global_transform.affine_inverse() * palm_l
	var drum_m := Vector3(0.0, -0.044, -0.145)
	var off_axis: float = Vector2(palm_m.x - drum_m.x, palm_m.y - drum_m.y).length()
	check(off_axis > 0.077 and off_axis < 0.09 and palm_m.z < drum_m.z - 0.01 and palm_m.z > -0.172,
			"AR3: left palm on the drum's front-lower edge (%.3f from its axis, z %.3f)" % [off_axis, palm_m.z])
	var fl: Vector3 = Basis(arms.skeleton.get_bone_pose_rotation(FirstPersonArms.Bone.FORE_L)).y
	var hl: Vector3 = Basis(arms.skeleton.get_bone_pose_rotation(FirstPersonArms.Bone.HAND_L)).y
	check(rad_to_deg(fl.angle_to(hl)) < 45.0, "AR3: left wrist on the drum not bent too far (%.0f°)" % rad_to_deg(fl.angle_to(hl)))
	var dropped_before: int = ViewModel._dropped_magazines.size()
	svm.play_reload(3.0)
	await seconds(0.65) # ~0.22 of the reload: being pulled out
	var off_hand: float = (svm.model.global_transform * (svm._left_hand_on_magazine(svm.magazine_progress) * svm._magazine_in_hand)).origin.distance_to(drum.global_position)
	check(svm.magazine_progress > 0.15 and off_hand < 0.005, "the drum moves with the left hand")
	check(drum.position.distance_to(svm._magazine_rest.origin) > 0.06, "the drum is pulled out of the gun")
	await seconds(0.45) # ~0.37: dropped, hand on the way to the pouch
	check(not drum.visible, "the old drum has left the hand")
	var dropped_now: int = ViewModel._dropped_magazines.size()
	check(dropped_now == dropped_before + 1 or dropped_now == ViewModel.MAX_DROPPED_MAGAZINES, "the old drum is dropped")
	var body: RigidBody3D = ViewModel._dropped_magazines[-1] as RigidBody3D
	var y0: float = body.global_position.y
	await seconds(0.9) # ~0.67: the new drum comes up to the gun
	check(drum.visible, "a new drum in the hand")
	check(body.global_position.y < y0 - 0.2, "the dropped drum falls (%.2f m)" % (y0 - body.global_position.y))
	await seconds(1.3)
	check(svm.magazine_progress < 0.0 and drum.position.distance_to(svm._magazine_rest.origin) < 0.001, "new drum seated in the gun")
	check(hand_error(false, wc.get_hand_grips()[1]) < 0.01, "left hand back on the drum")

	# W3 (open bolt): the cocking handle never moves when firing; a reload ends with the right
	# hand pulling it back and letting it snap forward. Empty cases fly out at every shot.
	var handle: Node3D = svm._cocking_handle
	check(handle != null and handle.find_child("SuomiKP31_Handle", true, false) != null, "Suomi cocking handle is a movable part")
	check(svm._bolt_grip != null and svm._bolt_grip.get_parent() == handle, "BoltGrip rides on the cocking handle")
	for i in 3:
		svm.play_fire(0.025, 2.0)
		await frames(2)
	check(handle.position.length() < 0.0001, "the cocking handle does not move when firing")
	check(svm.cases_in_flight() == 3, "one case flies out per shot (%d)" % svm.cases_in_flight())
	var last: int = (svm._next_case + svm._cases.size() - 1) % svm._cases.size()
	var case_node: Node3D = svm._cases[last]
	var holder: Node3D = svm.get_parent()
	var port: Vector3 = holder.to_local(svm._ejection_port.global_position)
	await seconds(0.07)
	# The player jumps 3 m to the right: the cases fly with the view, not left behind in the world.
	var x_before: float = holder.to_local(case_node.global_position).x
	p.global_position += p.global_basis.x * 3.0 + Vector3.UP * 0.5
	await frames(2)
	var x_after: float = holder.to_local(case_node.global_position).x
	check(x_after > x_before, "moving right does not make the cases fly left (%.2f → %.2f m)" % [x_before, x_after])
	await seconds(0.08)
	var case_moved: float = holder.to_local(case_node.global_position).x - port.x
	check(case_moved > 0.15, "the case flies out to the right (%.2f m)" % case_moved)
	p.global_position = Vector3(-30, 0.0, 40.0)
	await physics(3)
	for i in 20:
		svm.play_fire(0.025, 2.0)
	check(svm.cases_in_flight() <= ViewModel.CASE_POOL_SIZE and svm._cases.size() == ViewModel.CASE_POOL_SIZE, "cases are reused (pool of %d)" % ViewModel.CASE_POOL_SIZE)
	await seconds(0.6)
	check(svm.cases_in_flight() == 0, "cases are gone after %.1f s" % ViewModel.CASE_LIFETIME)
	# Tactical reload (rounds left): no cocking. Empty drum: the reload ends with cocking.
	for empty in [false, true]:
		wc.mag_ammo[1] = 0 if empty else 30
		p.input.request_reload()
		await frames(2)
		check(wc.is_reloading, "%s reload started" % ("empty" if empty else "tactical"))
		var max_z: float = 0.0
		var saw_cocking: bool = false
		var hand_off: float = -1.0
		var heard: bool = false
		while wc.is_reloading:
			await frames(1)
			heard = heard or wc._cock_audio.playing
			max_z = maxf(max_z, handle.position.z)
			saw_cocking = saw_cocking or svm.is_cocking
			if handle.position.z > svm.cocking_travel * 0.8 and hand_off < 0.0:
				hand_off = wc.get_hand_grips()[0].origin.distance_to(svm._bolt_grip.global_position)
		await seconds(0.1)
		if empty:
			check(saw_cocking and max_z > svm.cocking_travel * 0.8, "empty drum: the handle is pulled back (%.3f m)" % max_z)
			check(hand_off >= 0.0 and hand_off < 0.01, "right hand on the cocking handle (%.3f m)" % hand_off)
			check(handle.position.z < 0.001, "the handle snaps forward")
			check(heard and wc._cock_audio.stream == wc.loadout[1].get_cock_sound(), "the cocking sound plays (cock_suomi)")
		else:
			check(not saw_cocking and max_z < 0.0001 and not heard, "tactical reload: no cocking, no cocking sound")
		check(svm.bolt_hand < 0.01 and hand_error(true, wc.get_hand_grips()[0]) < 0.01, "right hand back on the grip after the reload")
		check(svm.anim_offset.length() < 0.001 and svm.anim_rotation.length() < 0.001, "the gun is back at rest after the reload")
		check(svm.is_cocked and wc.get_mag_ammo() == 70, "cocked and a full drum")
	wc.current_slot = 0
	await seconds(0.6)

	# Dead: no arms.
	p.take_damage(1000.0, -1, p.global_position, Vector3.UP)
	await frames(3)
	check(not arms.visible, "arms hidden when dead")
	await seconds(5.5)
	check(not p.is_dead and arms.visible, "arms back after respawning")
	check(not wc._view_models[1].is_cocked, "after respawning the Suomi has to be cocked again")

	# --- Maxim ---
	gun = get_tree().get_first_node_in_group("mounted_guns")
	check(gun._turn_pivot != null and gun._turn_pivot.get_child_count() >= 20, "turning parts moved to TurnPivot")
	check(gun._belt != null and gun._belt._right_path.size() == 11 and gun._belt._left_path.size() == 7, "the running belt has its path (W4c)")
	check(gun.data.heat_per_shot > 0.0, "Maxim heats up (WeaponData)")
	p.global_position = gun.exit_point.global_position
	await physics(3)
	p.input.request_interact()
	await physics(3)
	await frames(3)
	check(p.get_mounted_gun() == gun, "on the Maxim")
	check(arms.visible, "arms shown on the Maxim")
	var grips: Array[Transform3D] = wc.get_hand_grips()
	await frames(2)
	grips = wc.get_hand_grips()
	check(hand_error(true, grips[0]) < 0.01 and hand_error(false, grips[1]) < 0.01, "mittens on the Maxim's spade grips")
	# The parts follow the aim.
	var karabin := gun._turn_pivot.get_node("karabin_001_3") as Node3D
	p.input.add_look(0.0, deg_to_rad(-20.0))
	await frames(3)
	var fwd: Vector3 = -karabin.global_basis.z.normalized()
	var aim_dir: Vector3 = -gun.pivot.global_basis.z
	check(fwd.angle_to(aim_dir) < deg_to_rad(1.0), "the model turns with the aim")
	# Sights: right mouse puts the eye at SightEye.
	p.input.look_yaw = gun.get_base_yaw()
	p.input.look_pitch = 0.0
	p.input.aim_held = true
	await seconds(0.6)
	check(p.camera.global_position.distance_to(gun.sight_eye.global_position) < 0.01, "aiming looks through the Maxim's sights")
	var to_front: Vector3 = (gun.muzzle.global_position - p.camera.global_position)
	check(to_front.normalized().dot(-p.camera.global_basis.z) > 0.98, "the barrel points where the sights look")
	p.input.aim_held = false
	await seconds(0.5)

	# Belt animation plays while firing.
	# (W4c: the drawn belt – its loops on the left are counted, the old animated parts are hidden and stand still)
	var empty_belt := (gun._turn_pivot.get_node("Belt/EmptyBelt") as MultiMeshInstance3D).multimesh
	await frames(2)
	var loops_before: int = empty_belt.visible_instance_count
	var belt_ammo: int = gun.ammo
	p.input.fire_held = true
	var ran: bool = false
	for k in 12:
		await frames(1)
		ran = ran or gun._belt._feed > 0.0
	await seconds(0.3)
	var press: Array[Basis] = wc.get_finger_turns()
	check(not press[0].is_equal_approx(Basis.IDENTITY) and not press[1].is_equal_approx(Basis.IDENTITY), "AR2: both thumbs press the Maxim's trigger while firing")
	p.input.fire_held = false
	await frames(2)
	check(ran and gun.ammo < belt_ammo, "belt moves while firing")
	check(empty_belt.visible_instance_count >= loops_before + mini(belt_ammo - gun.ammo, 3), "the empty belt grows on the left (%d -> %d loops, %d rounds)" % [loops_before, empty_belt.visible_instance_count, belt_ammo - gun.ammo])

	# Heat: short bursts stay cool, non-stop fire boils it.
	gun.heat = 0.0
	for i in 6:
		p.input.fire_held = true
		await seconds(1.4)
		p.input.fire_held = false
		await seconds(1.6)
		gun.ammo = 250
	check(gun.heat > 0.05 and gun.heat < gun.data.steam_heat and not gun.is_overheated, "short bursts don't overheat (heat %.2f)" % gun.heat)
	gun.heat = 0.99 # (≈390 rounds of non-stop fire; near the top a hot gun heats slowly)
	gun.ammo = 250
	p.input.fire_held = true
	await seconds(1.0)
	check(gun.is_overheated, "long fire overheats the gun")
	check(gun._steam.emitting, "steam from the water jacket")
	var ammo_before: int = gun.ammo
	await seconds(0.5)
	check(gun.ammo == ammo_before, "no firing while overheated")
	p.input.fire_held = false
	var hud: HUD = get_tree().root.get_node("Game/HUD")
	await frames(2)
	check(hud.overheat_label.visible and hud.heat_row.visible, "HUD shows heat and OVERHEATED")
	gun.heat = gun.data.overheat_recover_heat + 0.01
	await seconds(0.5)
	check(not gun.is_overheated, "fires again after cooling to about half")
	var cfg: SceneReplicationConfig = (gun.get_node("GunSync") as MultiplayerSynchronizer).replication_config
	check(cfg.has_property(NodePath(".:heat")) and cfg.has_property(NodePath(".:is_overheated")), "heat is synced to co-op players")

	# Belt reload: right hand to the feed block.
	gun.ammo = 100
	p.input.request_reload()
	await seconds(1.5)
	grips = wc.get_hand_grips()
	check(grips[0].origin.distance_to(gun.belt_grip.global_position) < 0.02, "right hand feeds the new belt")
	# v0.1.3: the gunner stays behind the sights during a new belt.
	p.input.aim_held = true
	await seconds(0.5)
	check(wc.is_aiming and wc._aim_t > 0.99, "aiming through the sights continues during a new belt")
	gun._reload_timer = 0.0
	await seconds(0.3)
	# v0.1.3: no view jolt at every round, and no downward drift at the elevation limit.
	p.input.add_look(deg_to_rad(20.0), 0.0)
	await seconds(0.3)
	gun.heat = 0.0
	gun.ammo = 250
	var pitch0: float = p.input.look_pitch
	var last_cam: Vector3 = p.camera.global_position
	var jolt := 0.0
	p.input.fire_held = true
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500:
		await frames(1)
		jolt = maxf(jolt, p.camera.global_position.distance_to(last_cam))
		last_cam = p.camera.global_position
	p.input.fire_held = false
	await seconds(0.8)
	check(wc.is_aiming and jolt < 0.01, "steady sight picture while firing (max %.3f m/frame)" % jolt)
	check(absf(p.input.look_pitch - pitch0) < deg_to_rad(0.2), "recoil doesn't drag the aim down at the elevation limit")
	p.input.aim_held = false

	# Off the gun: camera back, heat bar hidden.
	p.input.request_interact()
	await physics(3)
	await frames(3)
	check(p.get_mounted_gun() == null and p.camera.position.length() < 0.001, "camera back to normal off the gun")
	check(not hud.heat_row.visible, "heat bar only on the Maxim")

	# Bad generated sounds removed (owner's request): reload and hurt use real recordings only.
	for w: WeaponData in [wc.loadout[0], wc.loadout[1], gun.data]:
		check(w.reload_sound == null and not w.recording_name.is_empty(), "%s: no generated reload sound, recordings name '%s'" % [w.display_name, w.recording_name])
	check(hud.hurt_sound.stream == null or RecordedSounds.get_sounds("hurt").size() > 0, "no generated hurt sound")

	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit()
