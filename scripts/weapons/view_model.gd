class_name ViewModel
extends Node3D
## The first-person model of a weapon (only drawn for the player on this computer).
## Plays simple code-driven animations: recoil kick, bolt cycling, reloading, raising.
## Expected children: Model (with AimPoint, Muzzle/MuzzleFlash, Muzzle/FlashLight, and the
## hand positions GripR / GripL / BoltGrip used by FirstPersonArms).
## The visible gun is an imported 3D model (Model/Mesh). Its moving parts are found by
## name when the game starts (`bolt_part_names`), and loose extra parts can be hidden.

## Cocking: the moment the cocking sound should start (WeaponController plays it).
signal cock_sound_cue

@export var bolt: Node3D ## Optional part that slides back when the bolt is worked.
## Parts of the imported model that form the bolt: they are gathered into one "Bolt" node.
@export var bolt_part_names: PackedStringArray = PackedStringArray()
## Parts of the imported model that should not be shown (e.g. loose cartridges).
@export var hidden_part_names: PackedStringArray = PackedStringArray()
@export var bolt_travel: float = 0.08 ## How far the bolt slides back (metres).
## Bolt-action: the handle is turned up this far (degrees) before the bolt is pulled back.
@export var bolt_roll_deg: float = 80.0
## The bolt's own axis (a point on it, Model space): the bolt turns around the line through
## this point along z. Mosin: measured from the glTF parts (x = 0 is the middle of the rifle).
@export var bolt_roll_pivot: Vector3 = Vector3(0.0, 0.0447, 0.0)
@export var flash_duration: float = 0.05
@export var ads_eye_distance: float = 0.3 ## When aiming, the rear sight sits this far in front of the eye.
@export var hip_offset: Vector3 = Vector3.ZERO ## Moves this gun from the standard hip position.
@export var reload_with_right_hand: bool = false ## Which hand fetches new ammo (Mosin: right, Suomi: left).
## Part of the imported model that is the magazine (Suomi: the drum). If set, the left hand
## holds it (GripL is on it) and the reload really changes it: pull it out, drop it, fetch a
## new one from the pouch and push it in. Empty = the hand only dips to the pouch.
@export var magazine_part_name: String = ""
@export var reload_offset: Vector3 = Vector3(-0.03, -0.12, 0.05) ## Where the gun is moved while reloading.
@export var reload_rotation_deg: Vector3 = Vector3(15.0, 0.0, -35.0) ## How the gun is turned while reloading (degrees).
@export var magazine_pull_m: float = 0.14 ## How far the magazine is pulled down out of the gun.
@export var magazine_drop_lifetime: float = 15.0 ## Seconds a dropped magazine stays on the ground.
## Part of the imported model that is the cocking handle (Suomi). It does NOT move when firing
## (open bolt, non-reciprocating handle). The right hand pulls it back and lets it snap forward
## when the gun is not cocked: first time it is taken out (each life) and after an empty drum.
## A reload with rounds left skips it. Empty = no cocking.
@export var cocking_handle_part_name: String = ""
@export var cocking_travel: float = 0.045 ## How far the cocking handle is pulled back (metres).
## Where the gun is moved / how it is turned while cocking, so the handle at the rear is in view.
@export var cock_offset: Vector3 = Vector3(0.02, 0.03, -0.07)
@export var cock_rotation_deg: Vector3 = Vector3(0.0, 12.0, -30.0)
## Part of the imported model that is an empty case: a copy flies out of Model/EjectionPort
## at every shot. Empty = no cases.
@export var eject_case_part_name: String = ""
## AR1b: how the mittens' thumbs are turned on this gun (degrees, Euler XYZ in hand space, around
## FirstPersonArms.THUMB_BASE): x turns the thumb from along the fingers up the thumb side, y
## swings it towards / away from the palm. Zero = the mitten as it is built.
@export var thumb_right_deg: Vector3 = Vector3.ZERO
@export var thumb_left_deg: Vector3 = Vector3.ZERO
## AR2: the right trigger finger on this gun (degrees, Euler, hand space, around
## FirstPersonArms.INDEX_BASE): straight along the side outside the trigger guard, and on the
## trigger. WeaponController.trigger_finger blends between them (0.6 = resting on the guard).
@export var index_outside_deg: Vector3 = Vector3.ZERO
@export var index_trigger_deg: Vector3 = Vector3.ZERO
## AR3: how much of the bolt handle's turn the right hand follows (1 = all of it; the Mosin's
## 80° wrung the wrist). The hand stays on the knob either way.
@export_range(0.0, 1.0) var bolt_hand_roll_share: float = 1.0
## AR3: on the way from the grip to the bolt / cocking knob (and back) the hand passes this far
## (Model space) from the straight line – up and out, so it goes over the receiver, not through it.
@export var bolt_hand_lift: Vector3 = Vector3.ZERO
@export_group("Rifle-butt blow (MC1)")
## Pulled back and turned before the blow (offset in metres, turn in degrees x/y/z)...
@export var melee_windup_offset: Vector3 = Vector3(0.08, -0.05, 0.08)
@export var melee_windup_rotation_deg: Vector3 = Vector3(-10.0, -30.0, -20.0)
## ...and where the gun is when the butt lands: swung round, the butt forward at head height,
## the muzzle back over the left shoulder (left hand up by the face, right hand forward).
@export var melee_strike_offset: Vector3 = Vector3(-0.42, 0.34, -0.04)
@export var melee_strike_rotation_deg: Vector3 = Vector3(23.0, 157.0, -20.0)
@export_group("")

const MAX_DROPPED_MAGAZINES: int = 4
## Magazine reload, as parts of the reload time: [pulled out, dropped, at the pouch,
## new one in the hand, under the gun, pushed in].
## (A reload that ends with cocking runs the magazine change a little faster: `play_reload`.)
const MAG_STEPS: Array[float] = [0.24, 0.27, 0.42, 0.49, 0.66, 0.76]
const MAG_PULL_START: float = 0.12
const MAG_GRAB_AT: float = 0.46 # the new magazine appears in the hand (at the pouch)
## Where the reloading hand goes (the ammo pouch), in the space of the node holding the gun.
const POUCH_RIGHT := Vector3(0.12, -0.5, 0.25)
const POUCH_LEFT := Vector3(-0.3, -0.5, 0.2)
## Cocking, in seconds. The gun first turns so the handle is in view (COCK_POSE_TIME); from
## then on: the hand goes to the knob, pulls the handle back, lets go, the handle snaps forward,
## the hand and the gun go back to rest.
const COCK_POSE_TIME: float = 0.25
const COCK_HAND_TIME: float = 0.18   # hand from the grip to the knob
const COCK_PULL_START: float = 0.15  # the pull starts (the hand is on the knob)
const COCK_PULL_TIME: float = 0.2
const COCK_RELEASE_AT: float = 0.5   # the hand lets go
const COCK_SNAP_TIME: float = 0.06   # the handle snaps forward
const COCK_HAND_BACK_TIME: float = 0.3
const COCK_BACK_TIME: float = 0.35   # the gun back to rest (starts just after the snap)
const COCK_END: float = COCK_RELEASE_AT + COCK_SNAP_TIME + 0.05 + COCK_BACK_TIME
## The recorded cocking sound (cock_suomi…) has its loud clack this far in: it is started so
## that the clack lands when the handle is fully back (its rattle then matches the snap forward).
const COCK_SOUND_CLACK_AT: float = 0.12
const CASE_POOL_SIZE: int = 12 # empty cases in flight at most (reused, never more nodes)
const CASE_LIFETIME: float = 0.5 # seconds a case is visible
const CASE_GRAVITY: float = 9.8

static var _dropped_magazines: Array[Node3D] = []

## 0..1: how far the right hand has moved from the grip to the bolt handle (bolt-action).
var bolt_hand: float = 0.0
## 0..1: how far the reloading hand has gone down to the ammo pouch.
var reload_hand: float = 0.0
## 0..1 through a magazine change (only guns with `magazine_part_name`); < 0 = not changing.
var magazine_progress: float = -1.0

## Where the rear sight is when the model is at rest (used to line up the sights).
var aim_point_rest: Vector3

# Animation offsets that tweens change; combined with the recoil kick each frame.
var anim_offset: Vector3 = Vector3.ZERO
var anim_rotation: Vector3 = Vector3.ZERO

var _kick_back: float = 0.0
var _kick_rotation: float = 0.0
var _flash_until: float = 0.0
var _bolt_rest: Vector3
var _bolt_roll: float = 0.0   # radians the bolt handle is turned up (0 = handle to the right)
var _bolt_slide: float = 0.0  # metres the bolt is pulled back
var _tween: Tween
var _hand_tween: Tween
var _grip_r: Node3D
var _grip_l: Node3D
var _bolt_grip: Node3D
var _bolt_grip_rest: Basis # AR3: its turn in Model space before the handle is turned up
var _magazine: Node3D            # holder node for the magazine part (moves with the hand)
var _magazine_rest: Transform3D  # its place in the gun (Model space)
var _magazine_in_hand: Transform3D # the magazine relative to the left hand (GripL)
var _magazine_last_pos: Vector3
var _magazine_velocity: Vector3
var _cocking_handle: Node3D      # holder node for the cocking handle part (slides along +z)
var _cock: float = 0.0           # metres the cocking handle is pulled back
## Open bolt: false until the handle has been pulled (a fresh gun at every spawn is not cocked).
var is_cocked: bool = false
## True while the cocking animation runs (WeaponController: no aiming meanwhile).
var is_cocking: bool = false
var _case_template: Node3D       # hidden copy of the case part (centred on its holder)
var _cases: Array[Node3D] = []   # the pool of holders (children of this view model)
var _case_xform: Array[Transform3D] = [] # where each case is, in the space of our parent
var _case_velocity: Array[Vector3] = []  # (parent space)
var _case_spin: Array[Vector3] = []
var _case_age: Array[float] = []
var _next_case: int = 0
var _ejection_port: Node3D

@onready var model: Node3D = $Model
@onready var flash: Node3D = $Model/Muzzle/MuzzleFlash
@onready var flash_light: OmniLight3D = $Model/Muzzle/FlashLight


func _ready() -> void:
	_prepare_imported_model()
	aim_point_rest = ($Model/AimPoint as Node3D).position
	flash.visible = false
	flash_light.visible = false
	if bolt:
		_bolt_rest = bolt.position
	_grip_r = get_node_or_null("Model/GripR")
	_grip_l = get_node_or_null("Model/GripL")
	_bolt_grip = get_node_or_null("Model/BoltGrip")
	if _bolt_grip:
		_bolt_grip_rest = _bolt_grip.transform.basis # (still a child of Model here)
	if _bolt_grip and bolt:
		_bolt_grip.reparent(bolt, true) # the hand rides along with the bolt
	elif _bolt_grip and _cocking_handle:
		_bolt_grip.reparent(_cocking_handle, true) # ... or with the cocking handle (Suomi)
	_ejection_port = get_node_or_null("Model/EjectionPort") # no port = no cases fly out
	if _magazine and _grip_l:
		_magazine_in_hand = _grip_l.transform.affine_inverse() * _magazine_rest


## Where the hands go this frame: [right, left] as global transforms ([] = no grip points).
func get_hand_grips() -> Array[Transform3D]:
	if _grip_r == null or _grip_l == null:
		return []
	var r: Transform3D = _grip_r.global_transform
	var l: Transform3D = _grip_l.global_transform
	if _bolt_grip and bolt_hand > 0.0:
		r = _hand_to_knob(r, smoothstep(0.0, 1.0, bolt_hand))
	if magazine_progress >= 0.0 and _magazine:
		l = model.global_transform * _left_hand_on_magazine(magazine_progress)
	elif reload_hand > 0.0:
		var t: float = smoothstep(0.0, 1.0, reload_hand)
		var holder := get_parent() as Node3D
		if reload_with_right_hand:
			r = r.interpolate_with(Transform3D(r.basis, holder.global_transform * POUCH_RIGHT), t)
		else:
			l = l.interpolate_with(Transform3D(l.basis, holder.global_transform * POUCH_LEFT), t)
	return [r, l]


## AR2: the trigger finger half-curled round a bolt or cocking knob (hand space).
const INDEX_KNOB_DEG := Vector3(0.0, 0.0, -35.0)


## The fingers' turns this frame [right thumb, left thumb, right trigger finger]
## (FirstPersonArms). AR1b: a hand that leaves its grip (bolt, cocking knob, pouch, drum change)
## lets its thumb relax back to the built pose. AR2: `trigger` 0 = finger outside the guard,
## 1 = on the trigger (WeaponController); on a bolt / cocking knob it curls round the knob.
func get_finger_turns(trigger: float = 0.0) -> Array[Basis]:
	var r_free: float = bolt_hand
	var l_free: float = 0.0
	if reload_with_right_hand:
		r_free = maxf(r_free, reload_hand)
	else:
		l_free = reload_hand
	if magazine_progress >= 0.0:
		l_free = 1.0
	var index: Basis = _turn(index_outside_deg).slerp(_turn(index_trigger_deg), clampf(trigger, 0.0, 1.2))
	index = index.slerp(_turn(INDEX_KNOB_DEG), smoothstep(0.0, 1.0, bolt_hand))
	return [_thumb_turn(thumb_right_deg, r_free), _thumb_turn(thumb_left_deg, l_free), index]


static func _turn(deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))


static func _thumb_turn(deg: Vector3, free: float) -> Basis:
	var on_gun := Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))
	return on_gun.slerp(Basis.IDENTITY, smoothstep(0.0, 1.0, clampf(free, 0.0, 1.0)))


## AR3: the right hand on its way from the grip `r` to the bolt / cocking knob (`t` 0 → 1): it
## swings out by `bolt_hand_lift` on the way (a curve, not a straight line through the gun) and
## on the knob it turns only `bolt_hand_roll_share` of the handle's turn.
func _hand_to_knob(r: Transform3D, t: float) -> Transform3D:
	var knob: Transform3D = _bolt_grip.global_transform
	var unturned: Basis = model.global_basis * _bolt_grip_rest
	var on_knob := Transform3D(unturned.orthonormalized().slerp(knob.basis.orthonormalized(), bolt_hand_roll_share), knob.origin)
	var mid: Vector3 = (r.origin + on_knob.origin) * 0.5 + model.global_basis * bolt_hand_lift
	var pos: Vector3 = r.origin.lerp(mid, t).lerp(mid.lerp(on_knob.origin, t), t) # (quadratic curve)
	return Transform3D(r.basis.orthonormalized().slerp(on_knob.basis, t), pos)


## The left hand during a magazine change, in Model space. `u` = 0..1 through the reload.
func _left_hand_on_magazine(u: float) -> Transform3D:
	var grip: Transform3D = _grip_l.transform
	var below := grip.translated(Vector3(-0.015, -magazine_pull_m, 0.02)) # magazine pulled out
	var holder := get_parent() as Node3D
	var pouch_pos: Vector3 = (model.global_transform.affine_inverse() * holder.global_transform) * POUCH_LEFT
	var pouch := Transform3D(grip.basis, pouch_pos)
	# Key poses and the times they are reached.
	var times: Array[float] = [MAG_PULL_START]
	times.append_array(MAG_STEPS)
	var poses: Array[Transform3D] = [grip, below, below, pouch, pouch, below, grip]
	if u <= times[0]:
		return grip
	for i in range(1, times.size()):
		if u < times[i]:
			var t: float = smoothstep(times[i - 1], times[i], u)
			return poses[i - 1].interpolate_with(poses[i], t)
	return grip


## True while the hand has a magazine: the old one until it is dropped, the new one after
## it was taken from the pouch.
func _magazine_in_hand_at(u: float) -> bool:
	return u < MAG_STEPS[1] or u >= MAG_GRAB_AT


func _process(delta: float) -> void:
	# The kick springs back to rest.
	var settle: float = clampf(delta * 12.0, 0.0, 1.0)
	_kick_back = lerpf(_kick_back, 0.0, settle)
	_kick_rotation = lerpf(_kick_rotation, 0.0, settle)
	model.position = anim_offset + Vector3(0.0, 0.0, _kick_back)
	model.rotation = anim_rotation + Vector3(_kick_rotation, 0.0, 0.0)
	var flashing: bool = _now() < _flash_until
	flash.visible = flashing
	flash_light.visible = flashing
	if _magazine:
		_update_magazine(delta)
	if not _cases.is_empty():
		_update_cases(delta)


## Moves the magazine with the left hand during a reload (and drops the old one).
func _update_magazine(delta: float) -> void:
	if magazine_progress < 0.0:
		_magazine.transform = _magazine_rest
		_magazine.visible = true
	else:
		_magazine.visible = _magazine_in_hand_at(magazine_progress)
		_magazine.transform = _left_hand_on_magazine(magazine_progress) * _magazine_in_hand
	# How fast the magazine moves (a dropped one keeps that speed).
	var pos: Vector3 = _magazine.global_position
	if delta > 0.0:
		_magazine_velocity = ((pos - _magazine_last_pos) / delta).limit_length(4.0)
	_magazine_last_pos = pos


## Sets the magazine-change progress; drops the old magazine when the hand lets go of it.
func _set_magazine_progress(u: float) -> void:
	var before: float = magazine_progress
	magazine_progress = u
	if before >= 0.0 and before < MAG_STEPS[1] and u >= MAG_STEPS[1] and is_visible_in_tree():
		_drop_magazine()


## The empty magazine falls to the ground: a copy of the part on a small physics body
## (only on this computer – nobody else sees your view model anyway).
func _drop_magazine() -> void:
	var body := RigidBody3D.new()
	body.name = "DroppedMagazine"
	body.collision_layer = 0
	body.collision_mask = 1 # the world only (not players or enemies)
	body.mass = 1.0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = magazine_radius()
	cylinder.height = 0.05
	shape.shape = cylinder
	shape.rotation = Vector3(PI / 2.0, 0.0, 0.0) # the drum's axis is the gun's z axis
	body.add_child(shape)
	var copy: Node3D = _magazine.duplicate()
	copy.transform = Transform3D.IDENTITY
	copy.visible = true
	body.add_child(copy)
	var parent: Node = get_tree().get_first_node_in_group("game")
	if parent == null:
		parent = get_tree().root
	parent.add_child(body)
	body.global_transform = Transform3D(_magazine.global_basis.orthonormalized(), _magazine.global_position)
	body.linear_velocity = _magazine_velocity + Vector3(randf_range(-0.3, 0.3), -0.8, 0.0)
	body.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-4, 4))
	# Keep only the newest few (forget ones already freed, e.g. after "Play again").
	var kept: Array[Node3D] = []
	for i in _dropped_magazines.size():
		if is_instance_valid(_dropped_magazines[i]):
			kept.append(_dropped_magazines[i])
	kept.append(body)
	while kept.size() > MAX_DROPPED_MAGAZINES:
		kept.pop_front().queue_free()
	_dropped_magazines = kept
	# (a connection to a freed node goes away by itself, so an early free is fine)
	get_tree().create_timer(magazine_drop_lifetime).timeout.connect(body.queue_free)


## Rough radius of the magazine (for the dropped copy's collision shape).
func magazine_radius() -> float:
	var r: float = 0.03
	for mi in _magazine.find_children("*", "VisualInstance3D", true, false):
		var vi := mi as VisualInstance3D
		var to_mag: Transform3D = _magazine.global_transform.affine_inverse() * vi.global_transform
		var box: AABB = to_mag * vi.get_aabb()
		r = maxf(r, maxf(box.size.x, box.size.y) * 0.5)
	return r


## Sets up the imported model: hide extra parts, build the Bolt node, no shadows.
func _prepare_imported_model() -> void:
	var mesh_root: Node = get_node_or_null("Model/Mesh")
	if mesh_root == null:
		return
	for part_name in hidden_part_names:
		var part := mesh_root.find_child(part_name, true, false) as Node3D
		if part:
			part.visible = false
	if magazine_part_name != "":
		var mag_part := mesh_root.find_child(magazine_part_name, true, false) as Node3D
		if mag_part:
			# A holder node at the magazine's centre, so it can move (and spin when dropped).
			_magazine = Node3D.new()
			_magazine.name = "Magazine"
			model.add_child(_magazine)
			_magazine.position = _centre_in_model(mag_part)
			mag_part.reparent(_magazine, true)
			_magazine_rest = _magazine.transform
	if bolt == null and not bolt_part_names.is_empty():
		var new_bolt := Node3D.new()
		new_bolt.name = "Bolt"
		model.add_child(new_bolt)
		for part_name in bolt_part_names:
			var part := mesh_root.find_child(part_name, true, false) as Node3D
			if part:
				part.reparent(new_bolt, true) # keep where it is, but move with the bolt now
		bolt = new_bolt
	if cocking_handle_part_name != "":
		var handle_part := mesh_root.find_child(cocking_handle_part_name, true, false) as Node3D
		if handle_part:
			_cocking_handle = Node3D.new()
			_cocking_handle.name = "CockingHandle"
			model.add_child(_cocking_handle)
			handle_part.reparent(_cocking_handle, true)
	if eject_case_part_name != "":
		var case_part := mesh_root.find_child(eject_case_part_name, true, false) as Node3D
		if case_part:
			_make_case_pool(case_part)
	# A gun held in front of the camera must not throw shadows on the world.
	for mi in mesh_root.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Centre of a part's meshes in Model space.
func _centre_in_model(part: Node3D) -> Vector3:
	var box := AABB()
	var first: bool = true
	for mi in part.find_children("*", "VisualInstance3D", true, false):
		var vi := mi as VisualInstance3D
		var b: AABB = (model.global_transform.affine_inverse() * vi.global_transform) * vi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.get_center() if not first else model.to_local(part.global_position)


func play_fire(kick_back_m: float, kick_rotation_deg: float) -> void:
	_kick_back += kick_back_m
	_kick_rotation += deg_to_rad(kick_rotation_deg)
	_flash_until = _now() + flash_duration
	flash.rotation.z = randf() * TAU # vary the flash shape a little
	if not _cases.is_empty() and _ejection_port:
		_eject_case()


## Empty cases: one hidden copy of the case part is made into a small pool of holders, moved by
## a few lines of maths each frame – no physics bodies (850 rounds a minute would be far too
## many). They fly in the space of the WeaponHolder (it moves with the camera), not in the
## world: walking or jumping must not change how they fly – always out to the right.
func _make_case_pool(case_part: Node3D) -> void:
	var centre: Vector3 = _centre_in_model(case_part)
	var in_model: Transform3D = model.global_transform.affine_inverse() * case_part.global_transform
	_case_template = case_part.duplicate() as Node3D
	for child in _case_template.get_children():
		if not child is VisualInstance3D:
			child.free() # the bullet: only the empty case flies out
	# The case's own axis points up (y) in the gun; lay it along the gun's x axis (sideways).
	var lay := Basis(Vector3.BACK, PI / 2.0)
	_case_template.transform = Transform3D(lay * in_model.basis, lay * (in_model.origin - centre))
	_case_template.visible = true
	for i in CASE_POOL_SIZE:
		var holder := Node3D.new()
		holder.name = "Case%d" % i
		holder.visible = false
		holder.add_child(_case_template.duplicate())
		add_child(holder)
		_cases.append(holder)
		_case_xform.append(Transform3D.IDENTITY)
		_case_velocity.append(Vector3.ZERO)
		_case_spin.append(Vector3.ZERO)
		_case_age.append(CASE_LIFETIME)


## Throws the next case of the pool out of the ejection port (to the right, a little up and back).
func _eject_case() -> void:
	var i: int = _next_case
	_next_case = (_next_case + 1) % _cases.size()
	var holder: Node3D = _cases[i]
	var to_parent: Transform3D = _parent_space().affine_inverse()
	var b: Basis = (to_parent.basis * model.global_basis).orthonormalized()
	_case_xform[i] = Transform3D(b, to_parent * _ejection_port.global_position)
	holder.transform = transform.affine_inverse() * _case_xform[i]
	holder.visible = true
	_case_age[i] = 0.0
	_case_velocity[i] = b * Vector3(randf_range(1.6, 2.2), randf_range(0.6, 1.0), randf_range(0.1, 0.4))
	_case_spin[i] = b * Vector3(randf_range(-6.0, 6.0), randf_range(-8.0, 8.0), randf_range(14.0, 22.0))


func _update_cases(delta: float) -> void:
	for i in _cases.size():
		if _case_age[i] >= CASE_LIFETIME:
			continue
		var holder: Node3D = _cases[i]
		_case_age[i] += delta
		if _case_age[i] >= CASE_LIFETIME:
			holder.visible = false
			continue
		_case_velocity[i].y -= CASE_GRAVITY * delta # "down" of the view
		var x: Transform3D = _case_xform[i]
		x.origin += _case_velocity[i] * delta
		var spin: Vector3 = _case_spin[i]
		if spin.length_squared() > 0.0:
			x.basis = Basis(spin.normalized(), spin.length() * delta) * x.basis
		_case_xform[i] = x
		holder.transform = transform.affine_inverse() * x # (this view model moves when aiming)


## The space the cases fly in: our parent's (the WeaponHolder under the camera).
func _parent_space() -> Transform3D:
	var p := get_parent() as Node3D
	return p.global_transform if p else Transform3D.IDENTITY


## How many cases are flying right now (tests).
func cases_in_flight() -> int:
	var n: int = 0
	for age in _case_age:
		if age < CASE_LIFETIME:
			n += 1
	return n


## Bolt-action: the handle turns up, the bolt is pulled back, pushed forward, the handle turns
## down again. The timing (fractions of `duration`) follows the clicks of the recorded sound
## (bolt_mosin…), which starts 0.25 × duration into the cycle (WeaponController).
func play_bolt_cycle(duration: float) -> void:
	_restart_tween()
	_tween.set_parallel(true)
	# The rifle is canted a little while the bolt is worked.
	var tilt := Vector3(0.0, 0.0, deg_to_rad(-20.0))
	_tween.tween_property(self, "anim_rotation", tilt, duration * 0.16).set_delay(duration * 0.08)
	_tween.tween_property(self, "anim_rotation", Vector3.ZERO, duration * 0.16).set_delay(duration * 0.80)
	if bolt:
		var roll: float = deg_to_rad(bolt_roll_deg)
		# 1. handle up   2. pull back (slows down at the end)   3. push forward (speeds up)   4. handle down
		_tween.tween_method(_set_bolt_roll, 0.0, roll, duration * 0.096).set_delay(duration * 0.224)
		_tween.tween_method(_set_bolt_slide, 0.0, bolt_travel, duration * 0.144) \
				.set_delay(duration * 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_method(_set_bolt_slide, bolt_travel, 0.0, duration * 0.11) \
				.set_delay(duration * 0.53).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_method(_set_bolt_roll, roll, 0.0, duration * 0.112).set_delay(duration * 0.688)
	# The right hand goes to the knob, rides along with the bolt and comes back.
	if _bolt_grip:
		_hand_tween = create_tween()
		_hand_tween.tween_property(self, "bolt_hand", 1.0, duration * 0.16).set_delay(duration * 0.06)
		_hand_tween.tween_property(self, "bolt_hand", 0.0, duration * 0.16).set_delay(duration * 0.58)


func _set_bolt_roll(value: float) -> void:
	_bolt_roll = value
	_apply_bolt()


func _set_bolt_slide(value: float) -> void:
	_bolt_slide = value
	_apply_bolt()


## Puts the bolt where `_bolt_roll` / `_bolt_slide` say: turned around its own axis, then slid back.
func _apply_bolt() -> void:
	if bolt == null:
		return
	var turn := Basis(Vector3.BACK, _bolt_roll) # +z: the handle on the right (+x) swings up (+y)
	bolt.basis = turn
	bolt.position = _bolt_rest + bolt_roll_pivot - turn * bolt_roll_pivot + Vector3(0.0, 0.0, _bolt_slide)


## Reload: move and tilt the weapon (`reload_offset` / `reload_rotation_deg`), then bring it back.
## `cock` (open bolt, WeaponController: the drum was empty or the gun not cocked yet): the
## reload ends with the cocking handle; the magazine change is a little faster to make room.
func play_reload(duration: float, cock: bool = false) -> void:
	_restart_tween()
	_tween.set_parallel(true)
	var turn := Vector3(deg_to_rad(reload_rotation_deg.x), deg_to_rad(reload_rotation_deg.y), deg_to_rad(reload_rotation_deg.z))
	_tween.tween_property(self, "anim_offset", reload_offset, duration * 0.15)
	_tween.tween_property(self, "anim_rotation", turn, duration * 0.15)
	var mag_time: float = duration
	cock = cock and _cocking_handle != null
	if cock:
		var start: float = maxf(duration - COCK_END - 0.04, duration * 0.5)
		_add_cocking(start)
		# The drum must be in before the gun turns for cocking.
		mag_time = minf(duration, (start - COCK_POSE_TIME) / MAG_STEPS[-1])
	else:
		_tween.chain().tween_property(self, "anim_offset", Vector3.ZERO, duration * 0.15).set_delay(duration * 0.7)
		_tween.tween_property(self, "anim_rotation", Vector3.ZERO, duration * 0.15).set_delay(duration * 0.7)
	_hand_tween = create_tween()
	if _magazine and _grip_l:
		# The left hand pulls the magazine out, drops it, takes a new one and pushes it in.
		_set_magazine_progress(0.0)
		_hand_tween.tween_method(_set_magazine_progress, 0.0, 1.0, mag_time)
		_hand_tween.tween_callback(_set_magazine_progress.bind(-1.0))
		return
	# One hand goes down to the ammo pouch and comes back with a clip.
	_hand_tween.tween_property(self, "reload_hand", 1.0, duration * 0.2).set_delay(duration * 0.08)
	_hand_tween.tween_property(self, "reload_hand", 0.0, duration * 0.25).set_delay(duration * 0.15)


## Cocking (open bolt): the gun turns so the handle (right side, rear) is in view, the right hand
## takes the knob, pulls the handle back against the spring (fast first, slower at the end),
## lets go – it snaps forward with a small knock – and hand and gun go back to rest.
## Added to the parallel `_tween`; `start` = seconds from now when the gun is in the cocking pose.
func _add_cocking(start: float) -> void:
	var turn := Vector3(deg_to_rad(cock_rotation_deg.x), deg_to_rad(cock_rotation_deg.y), deg_to_rad(cock_rotation_deg.z))
	var pose_from: float = maxf(start - COCK_POSE_TIME, 0.0)
	_tween.tween_callback(_set_cocking.bind(true)).set_delay(pose_from)
	_tween.tween_property(self, "anim_offset", cock_offset, start - pose_from).set_delay(pose_from)
	_tween.tween_property(self, "anim_rotation", turn, start - pose_from).set_delay(pose_from)
	if _bolt_grip:
		_tween.tween_property(self, "bolt_hand", 1.0, COCK_HAND_TIME).set_delay(start)
		_tween.tween_property(self, "bolt_hand", 0.0, COCK_HAND_BACK_TIME) \
				.set_delay(start + COCK_RELEASE_AT + COCK_SNAP_TIME)
	var sound_at: float = maxf(start + COCK_PULL_START + COCK_PULL_TIME - COCK_SOUND_CLACK_AT, 0.0)
	_tween.tween_callback(cock_sound_cue.emit).set_delay(sound_at)
	_tween.tween_method(_set_cock, 0.0, cocking_travel, COCK_PULL_TIME) \
			.set_delay(start + COCK_PULL_START).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_cock, cocking_travel, 0.0, COCK_SNAP_TIME) \
			.set_delay(start + COCK_RELEASE_AT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_cock_knock).set_delay(start + COCK_RELEASE_AT + COCK_SNAP_TIME)
	var back_at: float = start + COCK_RELEASE_AT + COCK_SNAP_TIME + 0.05
	_tween.tween_property(self, "anim_offset", Vector3.ZERO, COCK_BACK_TIME).set_delay(back_at)
	_tween.tween_property(self, "anim_rotation", Vector3.ZERO, COCK_BACK_TIME).set_delay(back_at)
	_tween.tween_callback(_set_cocking.bind(false)).set_delay(start + COCK_END)


func _set_cocking(value: bool) -> void:
	is_cocking = value


## True if this gun has to be cocked before it can fire (open bolt, not cocked yet).
func needs_cocking() -> bool:
	return _cocking_handle != null and not is_cocked


## Seconds from the start of the cocking pose until the gun is back at rest.
func cock_time() -> float:
	return COCK_POSE_TIME + COCK_END


func _set_cock(value: float) -> void:
	_cock = value
	if _cocking_handle:
		_cocking_handle.position = Vector3(0.0, 0.0, _cock)


## The handle hits its front stop: the whole gun gives a small knock. The gun is cocked now.
func _cock_knock() -> void:
	is_cocked = true
	_kick_back += 0.006
	_kick_rotation += deg_to_rad(0.6)


## MC1: the rifle-butt blow. The gun is pulled back and turned (`melee_windup_*`), then the
## butt is driven forward at head height (`melee_strike_*`, reached at `hit_at`), held a moment
## and brought back to rest by `duration`. The hands stay on their grips (the arms follow).
## Kills any reload / bolt movement that was playing (the WeaponController restarts a reload).
func play_melee(duration: float, hit_at: float) -> void:
	_restart_tween()
	_tween.set_parallel(true)
	var wind: float = hit_at * 0.45
	var windup_rot := _deg3(melee_windup_rotation_deg)
	var strike_rot := _deg3(melee_strike_rotation_deg)
	_tween.tween_property(self, "anim_offset", melee_windup_offset, wind).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "anim_rotation", windup_rot, wind).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "anim_offset", melee_strike_offset, hit_at - wind).set_delay(wind) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "anim_rotation", strike_rot, hit_at - wind).set_delay(wind) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var back_at: float = hit_at + 0.08
	var back: float = maxf(duration - back_at, 0.05)
	_tween.tween_property(self, "anim_offset", Vector3.ZERO, back).set_delay(back_at) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "anim_rotation", Vector3.ZERO, back).set_delay(back_at) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## MC1: a jolt through the gun when the blow lands (metres back, degrees up).
func add_kick(back_m: float, rotation_deg: float) -> void:
	_kick_back += back_m
	_kick_rotation += deg_to_rad(rotation_deg)


static func _deg3(v: Vector3) -> Vector3:
	return Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))


## Weapon switched in: start low and raise it. `cock`: then pull the cocking handle (the first
## time the gun is taken out in this life).
func play_raise(duration: float = 0.35, cock: bool = false) -> void:
	_restart_tween()
	anim_offset = Vector3(0, -0.25, 0)
	anim_rotation = Vector3(deg_to_rad(-30), 0, 0)
	_tween.set_parallel(true)
	_tween.tween_property(self, "anim_offset", Vector3.ZERO, duration).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "anim_rotation", Vector3.ZERO, duration).set_ease(Tween.EASE_OUT)
	if cock and _cocking_handle:
		_add_cocking(duration + COCK_POSE_TIME)


func _restart_tween() -> void:
	if _tween:
		_tween.kill()
	if _hand_tween:
		_hand_tween.kill()
	bolt_hand = 0.0
	reload_hand = 0.0
	magazine_progress = -1.0
	_bolt_roll = 0.0
	_bolt_slide = 0.0
	_apply_bolt()
	_set_cock(0.0)
	is_cocking = false
	_tween = create_tween()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
