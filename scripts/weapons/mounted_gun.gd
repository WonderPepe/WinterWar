class_name MountedGun
extends StaticBody3D
## A heavy machine gun on a fixed mount (the Maxim in the bunker).
##
## Walk up to it and press F (action "interact") to use it; press F again to leave.
## Multiplayer-ready like the hand weapons:
## - The HOST decides who is on the gun (`user_id`, one player at a time), owns the ammo
##   and does the hit raycast (via the user's WeaponController, `resolve_shot`).
## - The USER's computer decides when the trigger fires and plays the effects at once.
## - Everyone turns the gun to where its user is looking (look angles are synced anyway).
## The parts of the imported model that turn with the aim get a new parent, `TurnPivot`, at
## start; it follows `Pivot` (the aim) every frame. 
## MP1: the imported model is 27 separate parts = 27 draw calls. At start the parts that never move
## against each other are joined (`_join_parts`), and the belt's cartridges / empty cases are drawn
## by a `GunBelt` (gun_belt.gd, two MultiMeshes) that really runs (W4c), out EMPTY on the left.
## Water cooling: every shot heats the water jacket (`heat`, synced). Long bursts make it
## steam, and at full heat the gun is OVERHEATED until it has cooled down to about half.
## Children used: Pivot/Muzzle, Pivot/SightEye (right mouse = look through the sights),
## Pivot/GripR, Pivot/GripL, Pivot/BeltGrip (hands), Pivot/SteamPoint, Pivot/Trigger (thumb trigger, W5).

const GunBelt = preload("res://scripts/weapons/gun_belt.gd")

@export var data: WeaponData ## Fire rate, damage, belt size, sounds...
@export var traverse_left_deg: float = 35.0 ## How far the gun turns to the left...
@export var traverse_right_deg: float = 35.0 ## ...and to the right (the firing slit limits this).
@export var elevation_min_deg: float = -6.0 ## Lowest aim (the firing slit limits this).
@export var elevation_max_deg: float = 5.0
@export var use_distance: float = 1.8 ## How close (to SeatPoint) you must be to take the gun.
@export var infinite_belts: bool = true ## The bunker has plenty of ammunition boxes.
## Names of the imported model's parts that turn with the gun (everything else stays put).
@export var turning_part_names: PackedStringArray = PackedStringArray()
@export var hidden_part_names: PackedStringArray = PackedStringArray()
@export var empty_belt_mesh: Mesh ## W4b: one empty loop of the belt – what comes out on the left (no case in it).
@export var flash_duration: float = 0.05
@export_range(0.0, 1.0) var sight_kick_share: float = 0.25 ## How much of the recoil push the aiming eye follows.
## W5: the imported model's own block grips and trigger (every triangle that reaches further back than this, metres in
## Pivot's space) are left out; `Pivot/Handgrip` and `Pivot/Trigger` take their place. 0 = keep everything.
@export var model_ends_at_z: float = 0.0
@export_group("Thumb trigger (W5)")
@export var trigger_turn_deg: float = 11.0 ## How far the lever turns on its hinge (the button moves about 1 cm).
@export var trigger_press_time: float = 0.06 ## Seconds from rest to fully pressed – the first shot waits for this...
@export var trigger_release_time: float = 0.22 ## ...and back.
## Middle of the right thumb's tip in Pivot's space (left: mirrored): at rest, and touching the button.
@export var thumb_rest: Vector3 = Vector3(0.029, 0.0905, 0.5)
@export var thumb_on_button: Vector3 = Vector3(0.0165, 0.0725, 0.4755)
@export var thumb_push: Vector3 = Vector3(0.0, -0.001, -0.0095) ## How it moves on with the button.

const TOUCH_AT: float = 0.65 ## The thumbs reach the button after this share of the press; the rest pushes it in.

# --- Synced from the host by GunSync ---
var user_id: int = 0 ## Peer id of the player on the gun, 0 = free.
var ammo: int = 250 ## Rounds left in the belt.
var is_reloading: bool = false:
	set = _set_is_reloading
var heat: float = 0.0 ## 0 = cold water jacket ... 1 = boiling: overheated.
var is_overheated: bool = false

var _reload_timer: float = 0.0   # host
var _server_next_fire: float = 0.0 # host
var _flash_until: float = 0.0
var _kick: float = 0.0
var _pivot_rest: Vector3
var _smoke: CPUParticles3D
var _smoke_until: float = 0.0
var _last_shot_time: float = -10.0 # host: slower cooling while firing
var _reload_started: float = -10.0
var _turn_pivot: Node3D
var trigger_press: float = 0.0 ## W5: 0 = thumbs at rest ... 1 = trigger pressed (picture only, worked out on every computer).
var right_hand_off: float = 0.0 ## W5: how far the right hand has left its grip for the new belt (0..1).
var shot_waiting: bool = false ## W5, the gunner's computer: clicked, the thumbs are on their way, the round comes when the button is in.
var _pressed_until: float = 0.0 # another player's gun: pressed until his next shot
var _turn_offset: Transform3D # TurnPivot relative to Pivot (includes the model's scale)
var _belt: GunBelt # W4c: the running belt
var _steam: CPUParticles3D
var _steam_mat: StandardMaterial3D

@onready var pivot: Node3D = $Pivot
@onready var muzzle: Node3D = $Pivot/Muzzle
@onready var flash: Node3D = $Pivot/Muzzle/MuzzleFlash
@onready var flash_light: OmniLight3D = $Pivot/Muzzle/FlashLight
@onready var seat: Marker3D = $SeatPoint
@onready var exit_point: Marker3D = $ExitPoint
@onready var shot_audio: AudioStreamPlayer3D = $ShotAudio
@onready var mech_audio: AudioStreamPlayer3D = $MechAudio
@onready var steam_audio: AudioStreamPlayer3D = $SteamAudio
@onready var sight_eye: Node3D = $Pivot/SightEye
@onready var grip_r: Node3D = $Pivot/GripR
@onready var grip_l: Node3D = $Pivot/GripL
@onready var belt_grip: Node3D = $Pivot/BeltGrip
@onready var trigger_lever: Node3D = get_node_or_null("Pivot/Trigger")


func _ready() -> void:
	add_to_group("mounted_guns")
	if data:
		ammo = data.magazine_size
	flash.visible = false
	flash_light.visible = false
	_pivot_rest = pivot.position
	_prepare_model()
	# Long bursts leave a haze of gun smoke in front of the slit.
	_smoke = ImpactEffects.make_smoke_emitter(ImpactEffects.make_soft_texture())
	_smoke.one_shot = false
	_smoke.explosiveness = 0.0
	_smoke.amount = 10
	_smoke.lifetime = 1.4
	_smoke.initial_velocity_min = 3.0 # pushed out through the slit, away from the gunner
	_smoke.initial_velocity_max = 5.0
	_smoke.gravity = Vector3(0.1, 0.25, 0.0)
	((_smoke.mesh as PrimitiveMesh).material as StandardMaterial3D).albedo_color.a = 0.15
	_smoke.emitting = false
	_smoke.direction = Vector3.FORWARD # muzzle space: out of the barrel
	muzzle.add_child(_smoke)
	var hiss := steam_audio.stream as AudioStreamWAV
	if hiss:
		hiss.loop_mode = AudioStreamWAV.LOOP_FORWARD
		hiss.loop_end = int(hiss.get_length() * hiss.mix_rate) # in samples
	_steam = make_steam_emitter()
	_steam_mat = (_steam.mesh as PrimitiveMesh).material as StandardMaterial3D
	get_node("Pivot/SteamPoint").add_child(_steam)


## Hides extra parts and gives the turning parts of the imported model their TurnPivot.
func _prepare_model() -> void:
	var model: Node = get_node_or_null("Model")
	if model == null:
		return
	for part_name in hidden_part_names:
		var part := model.find_child(part_name, true, false) as Node3D
		if part:
			part.visible = false
	var parts: Array[Node3D] = []
	for part_name in turning_part_names:
		var part := model.find_child(part_name, true, false) as Node3D
		if part:
			parts.append(part)
	if parts.is_empty():
		return
	# TurnPivot sits at the Pivot point but inside the model, so the moved parts keep the
	# model's units – the belt animation's numbers stay valid (only shifted).
	var parts_parent: Node3D = parts[0].get_parent()
	_turn_pivot = Node3D.new()
	_turn_pivot.name = "TurnPivot"
	parts_parent.add_child(_turn_pivot)
	_turn_pivot.global_position = pivot.global_position
	for part in parts:
		if part.get_parent() == parts_parent:
			part.reparent(_turn_pivot, true)
	_turn_offset = pivot.global_transform.affine_inverse() * _turn_pivot.global_transform
	_rest_belt(model)
	_simplify_model(parts_parent)


## MP1: fewer draw calls for the same picture. The parts' nodes stay, hidden;
## only what draws them changes.
func _simplify_model(parts_parent: Node3D) -> void:
	var fixed: Array[MeshInstance3D] = []
	var turning: Array[MeshInstance3D] = []
	var full: Array[MeshInstance3D] = []
	var empty: Array[MeshInstance3D] = []
	for node in parts_parent.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var part_name: String = mi.get_parent().name
		if not _turn_pivot.is_ancestor_of(mi):
			fixed.append(mi)
		elif part_name.begins_with("pociskpusty"):
			empty.append(mi) # an empty case
		elif part_name.begins_with("pocisk"):
			full.append(mi) # a cartridge
		else:
			turning.append(mi)
	_join_parts(fixed, parts_parent, "JoinedMount")
	_join_parts(turning, _turn_pivot, "JoinedGun")
	if not full.is_empty() and not empty.is_empty():
		_belt = GunBelt.new()
		_turn_pivot.add_child(_belt)
		_belt.setup(full, empty, empty_belt_mesh)
		for mi: MeshInstance3D in full + empty:
			mi.visible = false


## W5: a part's triangles without the model's own grips and trigger (see model_ends_at_z).
func _cut_index(src: Array, to_pivot: Transform3D) -> PackedInt32Array:
	var index: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	if model_ends_at_z <= 0.0:
		return index
	var points: PackedVector3Array = to_pivot * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var kept := PackedInt32Array()
	for t in range(0, index.size(), 3):
		if maxf(points[index[t]].z, maxf(points[index[t + 1]].z, points[index[t + 2]].z)) < model_ends_at_z:
			kept.append_array([index[t], index[t + 1], index[t + 2]])
	return kept


## Joins parts that never move against each other into one mesh with one surface per material.
## (Not with SurfaceTool.append_from: some parts are stretched, and it bends their normals – the light
## on the gun changed.)
func _join_parts(list: Array[MeshInstance3D], parent: Node3D, node_name: String) -> void:
	if list.is_empty():
		return
	var surfaces := {} # material -> the joined arrays
	for mi in list:
		var to_parent: Transform3D = parent.global_transform.affine_inverse() * mi.global_transform
		for i in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(i)
			if not surfaces.has(mat):
				surfaces[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(),
						"uv": PackedVector2Array(), "i": PackedInt32Array()}
			var src: Array = mi.mesh.surface_get_arrays(i)
			if parent == _turn_pivot:
				src[Mesh.ARRAY_INDEX] = _cut_index(src, pivot.global_transform.affine_inverse() * mi.global_transform)
			_append_surface(surfaces[mat], src, to_parent)
		mi.visible = false
	var joined := ArrayMesh.new()
	for mat: Material in surfaces:
		var d: Dictionary = surfaces[mat]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = d.v
		arrays[Mesh.ARRAY_NORMAL] = d.n
		arrays[Mesh.ARRAY_TANGENT] = d.t
		arrays[Mesh.ARRAY_TEX_UV] = d.uv
		arrays[Mesh.ARRAY_INDEX] = d.i
		joined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		joined.surface_set_material(joined.get_surface_count() - 1, mat)
	var out := MeshInstance3D.new()
	out.name = node_name
	out.mesh = joined
	parent.add_child(out)


## Adds one part's surface, moved to its place, to the joined arrays.
func _append_surface(d: Dictionary, src: Array, xf: Transform3D) -> void:
	var first: int = (d.v as PackedVector3Array).size()
	d.v.append_array(xf * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	d.uv.append_array(src[Mesh.ARRAY_TEX_UV])
	var normal_basis: Basis = xf.basis.inverse().transposed() # right for stretched parts too
	for n: Vector3 in (src[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		d.n.append((normal_basis * n).normalized())
	var t: PackedFloat32Array = src[Mesh.ARRAY_TANGENT]
	for k in range(0, t.size(), 4):
		var dir: Vector3 = (xf.basis * Vector3(t[k], t[k + 1], t[k + 2])).normalized()
		d.t.append_array([dir.x, dir.y, dir.z, t[k + 3]])
	for index: int in (src[Mesh.ARRAY_INDEX] as PackedInt32Array):
		d.i.append(first + index)


## Puts the belt's parts where the model's own feed animation starts (GunBelt takes its path from there); the
## animation itself isn't used: it stood still for half of every shot.
func _rest_belt(model: Node) -> void:
	var ap := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap == null or not ap.has_animation(&"Animation"):
		return
	var anim: Animation = ap.get_animation(&"Animation")
	for t in anim.get_track_count():
		var path: NodePath = anim.track_get_path(t)
		var part := _turn_pivot.get_node_or_null(NodePath(path.get_name(path.get_name_count() - 1))) as Node3D
		if part == null or anim.track_get_key_count(t) == 0:
			continue
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				part.position = (anim.track_get_key_value(t, 0) as Vector3) - _turn_pivot.position
			Animation.TYPE_ROTATION_3D:
				part.quaternion = anim.track_get_key_value(t, 0)
	ap.queue_free()


## Steam from the water jacket: white wisps rising and drifting with the wind.
static func make_steam_emitter() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Steam"
	p.emitting = false
	p.amount = 16
	p.lifetime = 1.6
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.7
	p.gravity = Vector3(0.25, 0.45, 0.1) # rises, the wind takes it
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.96, 0.97, 0.98, 0.2))
	fade.set_color(1, Color(0.96, 0.97, 0.98, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = ImpactEffects.make_soft_texture()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ImpactEffects.web_fallback(p) # fixed material colour (particle colours turn black on some GPUs)
	return p


## Where the eye goes when aiming through the sights (global). The gun's recoil push moves the
## sights only a little here (a quarter): with the full push, the view jolted back and forth at
## every round and looked as if the aim dropped out.
func get_sight_eye_position() -> Vector3:
	var pivot_pos: Vector3 = _pivot_rest + pivot.basis.z * _kick * sight_kick_share
	return global_transform * (pivot_pos + pivot.basis * sight_eye.position)


## Where the gunner's hands go this frame: [right, left] as global transforms.
## While a new belt goes in, the right hand works the feed block.
func get_hand_grips() -> Array[Transform3D]:
	var r: Transform3D = grip_r.global_transform
	right_hand_off = 0.0
	if is_reloading and data:
		var t: float = Time.get_ticks_msec() / 1000.0 - _reload_started
		var w: float = smoothstep(0.0, 0.6, t) * (1.0 - smoothstep(data.reload_time - 0.7, data.reload_time - 0.1, t))
		right_hand_off = w
		r = r.interpolate_with(belt_grip.global_transform, w)
	return [r, grip_l.global_transform]


## W5: where the middle of the right thumb's tip is now (Pivot's space; the left thumb is its mirror image).
func get_thumb_tip() -> Vector3:
	var reach: float = smoothstep(0.0, 1.0, minf(trigger_press / TOUCH_AT, 1.0))
	return thumb_rest.lerp(thumb_on_button, reach) + thumb_push * _button_in()


## How far the button is pushed in (0..1): only once the thumbs touch it.
func _button_in() -> float:
	return clampf((trigger_press - TOUCH_AT) / (1.0 - TOUCH_AT), 0.0, 1.0)


## W5: the thumbs and the trigger follow the mouse button; on the other computers the gun's own shots.
func _update_trigger(delta: float, user: Player) -> void:
	if trigger_lever == null:
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	var pressed: bool = now < _pressed_until
	if user and user.is_local_player():
		pressed = user.weapons.is_pressing_spade_trigger()
	if pressed:
		trigger_press = minf(trigger_press + delta / trigger_press_time, 1.0)
	elif trigger_press > 0.0:
		trigger_press = maxf(trigger_press - delta / trigger_release_time, 0.0)
	trigger_lever.rotation.x = -deg_to_rad(trigger_turn_deg) * _button_in()


## Left/right direction the gun points when centred (radians, like PlayerInput.look_yaw).
func get_base_yaw() -> float:
	return global_rotation.y


func get_user() -> Player:
	if user_id == 0:
		return null
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p and p.get_peer_id() == user_id:
			return p
	return null


func is_free() -> bool:
	return user_id == 0


## Keeps a view direction inside what the gun can reach (used by the user's PlayerInput).
func clamp_look(yaw: float, pitch: float) -> Vector2:
	var base: float = get_base_yaw()
	# Positive = turned to the left (Godot turns counter-clockwise seen from above).
	var rel: float = clampf(wrapf(yaw - base, -PI, PI), -deg_to_rad(traverse_right_deg), deg_to_rad(traverse_left_deg))
	return Vector2(base + rel, clampf(pitch, deg_to_rad(elevation_min_deg), deg_to_rad(elevation_max_deg)))


func _process(delta: float) -> void:
	if multiplayer.is_server():
		_host_process(delta)
	# Turn the gun towards where its user looks (on every computer).
	var user := get_user()
	if user:
		var look: Vector2 = clamp_look(user.input.look_yaw, user.input.look_pitch)
		pivot.rotation = Vector3(look.y, wrapf(look.x - get_base_yaw(), -PI, PI), 0.0)
	_update_trigger(delta, user)
	_kick = lerpf(_kick, 0.0, clampf(delta * 18.0, 0.0, 1.0))
	pivot.position = _pivot_rest + pivot.basis.z * _kick # recoil pushes the gun back
	if _turn_pivot:
		_turn_pivot.global_transform = pivot.global_transform * _turn_offset
	if _belt and data:
		var reload: float = clampf((Time.get_ticks_msec() / 1000.0 - _reload_started) / data.reload_time, 0.0, 1.0) if is_reloading else -1.0
		_belt.run(delta, ammo, data.magazine_size, reload, data.get_shot_interval())
	_update_steam()
	var flashing: bool = Time.get_ticks_msec() / 1000.0 < _flash_until
	flash.visible = flashing
	flash_light.visible = flashing and user != null and user.is_local_player()
	_smoke.emitting = Time.get_ticks_msec() / 1000.0 < _smoke_until


# ------------------------------------------------------------------ host side
## Host: put `player` on the gun.
func mount(player: Player) -> void:
	if not multiplayer.is_server() or not is_free():
		return
	user_id = player.get_peer_id()
	player.mounted_gun_path = player.get_path_to(self)
	player.global_position = seat.global_position
	player.velocity = Vector3.ZERO
	player.input.set_look.rpc_id(user_id, get_base_yaw(), 0.0) # face down the barrel


func _update_steam() -> void:
	var steaming: bool = data != null and data.heat_per_shot > 0.0 and heat >= data.steam_heat
	_steam.emitting = steaming
	if steaming:
		var t: float = inverse_lerp(data.steam_heat, 1.0, heat)
		_steam_mat.albedo_color.a = lerpf(0.06, 0.22, t) * (1.4 if is_overheated else 1.0)
		if not steam_audio.playing:
			steam_audio.play()
		steam_audio.volume_db = lerpf(-24.0, -10.0, t)
	elif steam_audio.playing:
		steam_audio.stop()


## Host: the user leaves the gun (also used when the user dies or disconnects).
func release() -> void:
	if not multiplayer.is_server():
		return
	var user := get_user()
	user_id = 0
	is_reloading = false
	if user:
		user.mounted_gun_path = NodePath()
		if not user.is_dead:
			user.global_position = exit_point.global_position
			user.velocity = Vector3.ZERO


func _host_process(delta: float) -> void:
	if user_id != 0:
		var user := get_user()
		if user == null or user.is_dead:
			release() # the user died or left the game
	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			ammo = data.magazine_size
			is_reloading = false
	# The water jacket cools down (faster when hot, slower while still firing).
	if heat > 0.0 and data:
		var firing: bool = Time.get_ticks_msec() / 1000.0 - _last_shot_time < 0.3
		var rate: float = data.cooling_rate * (data.firing_cooling_multiplier if firing else 1.0)
		heat = maxf(heat - heat * rate * delta, 0.0)
		if heat < 0.002:
			heat = 0.0
		if is_overheated and heat <= data.overheat_recover_heat:
			is_overheated = false


## Host: a new belt (R).
func start_reload() -> void:
	if not multiplayer.is_server() or is_reloading or ammo >= data.magazine_size or not infinite_belts:
		return
	_reload_timer = data.reload_time
	is_reloading = true


## The user asks the host to fire one round.
@rpc("any_peer", "call_local", "reliable")
func server_fire(origin: Vector3, direction: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var shooter: int = multiplayer.get_remote_sender_id()
	var user := get_user()
	var now: float = Time.get_ticks_msec() / 1000.0
	if user == null or shooter != user_id or user.is_dead or is_reloading or is_overheated or ammo <= 0 or now < _server_next_fire:
		return
	_server_next_fire = now + data.get_shot_interval() * 0.8 # small tolerance for network jitter
	_last_shot_time = now
	if data.heat_per_shot > 0.0:
		heat = minf(heat + data.heat_per_shot, 1.0)
		if heat >= 1.0:
			is_overheated = true
	if origin.distance_to(user.camera.global_position) > 2.0:
		origin = user.camera.global_position # don't trust a far-away origin
	ammo -= 1
	user.weapons.resolve_shot(origin, direction, data, [get_rid()])
	remote_fire_effects.rpc()


@rpc("authority", "call_remote", "unreliable")
func remote_fire_effects() -> void:
	var user := get_user()
	if user and user.is_local_player():
		return # the user already played them
	_show_fire(false)


# ------------------------------------------------------------------ effects
## The user's computer: flash, sound and kick right away.
func play_local_fire() -> void:
	_show_fire(true)


func _show_fire(local: bool) -> void:
	_flash_until = Time.get_ticks_msec() / 1000.0 + flash_duration
	_smoke_until = Time.get_ticks_msec() / 1000.0 + 0.3
	if not local:
		_pressed_until = Time.get_ticks_msec() / 1000.0 + 0.2
		trigger_press = 1.0 # (his button is in at the very moment of the shot)
	flash.rotation.z = randf() * TAU
	_kick = 0.025 if local else 0.015
	if data and data.fire_sound:
		shot_audio.stream = data.fire_sound
		shot_audio.play()


func _set_is_reloading(value: bool) -> void:
	var started: bool = value and not is_reloading
	is_reloading = value
	if started:
		_reload_started = Time.get_ticks_msec() / 1000.0
	var sound: AudioStream = data.get_reload_sound() if data else null
	if started and is_node_ready() and sound:
		mech_audio.stream = sound
		mech_audio.play()
