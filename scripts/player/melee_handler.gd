class_name MeleeHandler
extends Node
## MC1: close combat – hit a Soviet with the butt of your rifle (V or the middle mouse button).
##
## The swing takes `swing_time` s; the blow lands `hit_at` s in. Only ONE soldier can be hit:
## the nearest living one within `reach_m` in front of your view (inside `cone_deg`), with
## nothing solid between (no hitting through the trench wall or the bunker wall). He takes
## `damage` (owner: 35 – three blows kill a fresh soldier) and reels back (Enemy.Reaction.BLOW).
## Not on the Maxim, not with a Molotov or a grenade in the hand, not while climbing or
## bandaging. A reload is cut short and starts again after the swing.
##
## Made in code by the Player (child "Melee" on every computer).
## Who does what (multiplayer):
## - The OWNER's computer starts the picture at once (no waiting for the network) and asks the
##   host (`request_swing`).
## - The HOST checks it is allowed, times the swing itself and decides the hit; it tells the
##   other computers to show the swing (`show_swing`) and the owner whether it landed.
## The kills count as "Melee kills" on the end screen (host counts, sent to the owner).
## MC3: with the puukko in the hand (key 1) the same button – and the fire button – stabs instead:
## the knife's own numbers (`WeaponData` "Close combat": shorter reach, quicker, 70 from the front,
## 100 from behind or into a reeling soldier, no stagger, blood – `Enemy.DamageCause.KNIFE`).

@export var reach_m: float = 1.8 ## How far the butt reaches (from your eyes to the soldier's body).
@export var cone_deg: float = 70.0 ## Full width of the "reach" in front of the view (degrees).
@export var damage: float = 35.0 ## Owner (2026-11-30): 35, so close combat is intensive.
@export var swing_time: float = 0.6 ## Seconds from the key to the gun back at rest...
@export var hit_at: float = 0.2 ## ...the blow lands this far in...
@export var recover_time: float = 0.25 ## ...and this long after the swing before the next one.
@export var noise_radius_m: float = 10.0 ## Soldiers this close hear the blow.

## Soviets this player killed with the rifle butt in this run (end screen; host counts).
var kills: int = 0:
	set = _set_kills
## Host, for tests: the soldier the last blow hit (null = a miss) and how many swings landed.
var last_target: Enemy = null
var blows_landed: int = 0
var last_damage: float = 0.0 ## Host, for tests: the damage of the last blow / stab that landed.

var player: Player
var _shown: bool = false # the swing is being shown (every computer)
var _shown_t: float = 0.0
## The swing being shown / run now: its length and when it lands (stock or knife – MC3).
var shown_time: float = 0.6
var shown_hit_at: float = 0.2
var _host_time: float = 0.6
var _host_hit_at: float = 0.2
var _host_knife: bool = false
var _host_active: bool = false # host: a swing is running
var _host_t: float = 0.0
var _host_struck: bool = false
var _host_ready_at: float = 0.0 # host: when the next swing may start
var _resume_reload: bool = false # host: a reload was cut short – start it again afterwards


func _ready() -> void:
	player = get_parent() as Player


## True if the hands are free for a swing (a hand weapon held, nothing else going on).
## Works on every computer (it only reads synced state).
func can_swing() -> bool:
	return not player.is_dead and not player.is_climbing and not player.is_bandaging and not player.is_bayoneted \
			and player.get_mounted_gun() == null and not player.molotov.is_selected() \
			and not player.grab.is_busy() and player.weapons.current_slot < player.weapons.loadout.size() \
			and not player.weapons.is_raising()


## True while the gun is being swung (no firing or aiming meanwhile).
func is_swinging() -> bool:
	return _shown or _host_active


## 0…1 through the swing being shown (for the pictures), -1 = no swing.
func swing_progress() -> float:
	return clampf(_shown_t / shown_time, 0.0, 1.0) if _shown else -1.0


## MC3: the knife in the hand now (its numbers), or null = the rifle butt.
func _knife() -> WeaponData:
	var w: WeaponData = player.weapons.get_current_weapon()
	return w if w != null and w.is_melee else null


## Owner's computer: V / middle mouse was pressed.
func press() -> void:
	if not can_swing() or _shown:
		return
	_start_picture()
	request_swing.rpc_id(1)


## Owner → host: "I swing now". The host checks and runs the swing.
@rpc("any_peer", "call_local", "reliable")
func request_swing() -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != player.get_peer_id():
		return # nobody may swing someone else's rifle
	# (A little early is fine: the owner's clock started his swing before the message came.)
	if _host_active or _now() < _host_ready_at - 0.1 or not can_swing():
		return
	_host_active = true
	_host_t = 0.0
	_host_struck = false
	var knife := _knife()
	_host_knife = knife != null
	_host_time = knife.melee_swing_time if knife else swing_time
	_host_hit_at = knife.melee_hit_at if knife else hit_at
	_host_ready_at = _now() + _host_time + (knife.melee_recover_time if knife else recover_time)
	if player.weapons.is_reloading:
		player.weapons.is_reloading = false # cut short – starts again after the swing
		_resume_reload = true
	show_swing.rpc()
	if not player.is_local_player():
		_start_picture() # (the host's own copy of a guest's player)


## Host → the other computers: this player swings now (his body shows it).
@rpc("authority", "call_remote", "reliable")
func show_swing() -> void:
	if player.is_local_player():
		return # the owner started it himself already
	_start_picture()


## Host → the owner: the blow landed (a jolt in the hands).
@rpc("authority", "call_local", "reliable")
func blow_landed() -> void:
	if player.is_local_player():
		player.add_shake(0.45)
		var vm: ViewModel = player.weapons.get_view_model()
		if vm:
			vm.add_kick(-0.02, 2.5)


## Host: reset on respawn / new day.
func reset() -> void:
	_host_active = false
	_shown = false
	_resume_reload = false


func _start_picture() -> void:
	var knife := _knife()
	shown_time = knife.melee_swing_time if knife else swing_time
	shown_hit_at = knife.melee_hit_at if knife else hit_at
	_shown = true
	_shown_t = 0.0
	if player.is_local_player():
		var vm: ViewModel = player.weapons.get_view_model()
		if vm:
			vm.play_melee(shown_time, shown_hit_at)


func _physics_process(delta: float) -> void:
	if _shown:
		_shown_t += delta
		if _shown_t >= shown_time or player.is_dead:
			_shown = false
	if not _host_active or not multiplayer.is_server():
		return
	_host_t += delta
	if player.is_dead:
		_host_active = false
		_resume_reload = false
		return
	if not _host_struck and _host_t >= _host_hit_at:
		_host_struck = true
		_strike()
	if _host_t >= _host_time:
		_host_active = false
		if _resume_reload:
			_resume_reload = false
			player.weapons.start_reload_now()


## Host: the blow lands – find the one soldier it hits.
func _strike() -> void:
	var knife: WeaponData = player.weapons.loadout[WeaponController.KNIFE_SLOT] \
			if _host_knife and player.weapons.loadout.size() > WeaponController.KNIFE_SLOT else null
	var target: Dictionary = find_target(knife.melee_reach_m if knife else reach_m)
	last_target = target.get("enemy", null)
	get_tree().call_group("enemies", "hear_noise", player.global_position, player.global_position,
			knife.noise_radius_m if knife else noise_radius_m)
	if last_target == null:
		return
	blows_landed += 1
	var at: Vector3 = target.point
	var normal: Vector3 = (player.camera.global_position - at).normalized()
	var amount: float = damage
	var cause: int = Enemy.DamageCause.MELEE
	if knife:
		# MC3: the puukko – deadlier from behind or into a soldier who is reeling.
		cause = Enemy.DamageCause.KNIFE
		amount = knife.melee_damage_behind if (is_behind(last_target) or last_target.is_reeling()) else knife.melee_damage
	last_damage = amount
	var killed: bool = last_target.take_damage(amount, player.get_peer_id(), at, normal, cause)
	if killed:
		player.kills += 1
		kills += 1
	player.weapons.confirm_hit.rpc_id(player.get_peer_id(), killed, Enemy.HitZone.BODY)
	blow_landed.rpc_id(player.get_peer_id())


## Host: the soldier a blow would hit now: {enemy, point} (empty = none). The nearest living
## soldier whose body (an upright line through his capsule, as tall as he stands / crouches /
## kneels / lies) comes within `reach_m` of the eyes, inside the cone, with a clear line.
func find_target(reach: float = -1.0) -> Dictionary:
	if reach < 0.0:
		reach = reach_m
	var eye: Vector3 = player.camera.global_position
	var forward: Vector3 = -player.camera.global_basis.z
	var half_cone: float = deg_to_rad(cone_deg * 0.5)
	var space := player.get_world_3d().direct_space_state
	var best: Dictionary = {}
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e.state == Enemy.State.DEAD:
			continue
		var top: float = e.body_height()
		var a: Vector3 = e.global_position + Vector3.UP * minf(0.3, top * 0.5)
		var b: Vector3 = e.global_position + Vector3.UP * maxf(top - 0.25, top * 0.5)
		var point: Vector3 = Geometry3D.get_closest_point_to_segment(eye, a, b)
		var dist: float = eye.distance_to(point) - e.body_radius()
		if dist > reach or dist >= best_dist:
			continue
		var to: Vector3 = point - eye
		if to.length() > 0.01 and forward.angle_to(to) > half_cone:
			# (Right up against him the centre line can be off to the side: still a hit.)
			if eye.distance_to(point) > e.body_radius() + 0.35:
				continue
		var q := PhysicsRayQueryParameters3D.create(eye, point, 1 | Battlefield.LAYER) # walls, sandbags, bunker, stones
		q.exclude = [player.get_rid()]
		if not space.intersect_ray(q).is_empty():
			continue
		best = {"enemy": e, "point": point - to.normalized() * minf(e.body_radius(), to.length() * 0.5)}
		best_dist = dist
	return best


## MC3: is the player behind `e` (more than 100° from where he faces)?
func is_behind(e: Enemy) -> bool:
	var to: Vector3 = player.global_position - e.global_position
	to.y = 0.0
	var facing: Vector3 = -e.global_basis.z
	facing.y = 0.0
	return to.length() > 0.01 and facing.angle_to(to) > deg_to_rad(100.0)


func _set_kills(value: int) -> void:
	kills = value
	if multiplayer.is_server() and is_inside_tree() and not player.is_local_player():
		sync_kills.rpc_id(player.get_peer_id(), value)


@rpc("authority", "call_remote", "reliable")
func sync_kills(value: int) -> void:
	kills = value


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
