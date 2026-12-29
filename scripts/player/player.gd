class_name Player
extends CharacterBody3D
## Player logic: movement, sprint/stamina, crouch, jump, climbing out of the trench (C1),
## deep snow, health, death.
##
## The node's NAME is the peer id of the person controlling it ("1" = host).
## Movement is calculated only on the host (the "authority" for game state).
## Other computers receive the result through the StateSync MultiplayerSynchronizer.
## Input never comes from the keyboard directly - it comes from the PlayerInput child.

signal health_changed(new_health: int)
signal stamina_changed(new_stamina: float)
signal died(player: Player)   ## Emitted on the host when health reaches 0.
signal resupplied ## Emitted on the player's own computer after taking from an ammo crate.
signal respawned(player: Player)
signal hurt_from(source: Vector3) ## On the player's own computer: where a hit came from.

@export_group("Movement")
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 6.5
@export var crouch_speed: float = 2.0
@export var deep_snow_multiplier: float = 0.5 ## Speed is multiplied by this in deep snow.
@export var jump_velocity: float = 4.5
@export var ground_acceleration: float = 12.0
@export var air_acceleration: float = 2.0

@export_group("Stamina")
@export var max_stamina: float = 100.0
@export var stamina_drain: float = 20.0 ## Per second while sprinting.
@export var stamina_regen: float = 15.0 ## Per second while not sprinting.
@export var stamina_regen_delay: float = 1.0 ## Seconds to wait before regenerating.
@export var min_stamina_to_sprint: float = 15.0 ## Needed to START sprinting again.

@export_group("Crouch")
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.1
@export var stand_eye_height: float = 1.6
@export var crouch_eye_height: float = 0.95
@export var crouch_change_speed: float = 6.0

@export_group("Health")
@export var max_health: int = 100

@export_group("Bayonet (MC2)")
## Run through by a Soviet bayonet: the health runs out over this many seconds – no moving, no
## shooting, no bandage, and killing the Soviet doesn't save you (owner: no escape).
@export var bayonet_death_time: float = 5.0 ## MC4: the dramatic death scene takes 5 s (owner).
@export var bayonet_first_damage: int = 40 ## The stab itself; the rest runs out over the time above.

@export_group("Bandages")
@export var max_bandages: int = 2 ## Per life; the ammo crates give new ones.
@export var bandage_heal: int = 50
@export var bandage_time: float = 3.0 ## Seconds; no shooting meanwhile.

# --- Synced from the host to everyone by StateSync ---
var health: int = 100:
	set(value):
		health = value
		health_changed.emit(health)
var stamina: float = 100.0:
	set(value):
		stamina = value
		stamina_changed.emit(stamina)
var is_crouching: bool = false
var is_sprinting: bool = false
var god_mode: bool = false ## Debug (F1): take no damage.
var is_dead: bool = false:
	set = _set_dead
var kills: int = 0
var deaths: int = 0
var mounted_gun_path: NodePath = NodePath() ## The mounted gun we are using (empty = none).
var bandages: int = 2
var is_bandaging: bool = false
var is_climbing: bool = false ## C1: hauling himself over a trench edge (hands busy, no shooting).
## MC2: a Soviet bayonet is in him (synced) – pinned, dying slowly (see `start_bayoneted`).
var is_bayoneted: bool = false
var bayoneted_by: Enemy = null ## Host: the Soviet holding the bayonet (may die meanwhile).
var _bayonet_left: float = 0.0 # host: seconds until he dies
var _bayonet_hp: float = 0.0 # host: health when the stab went in (after the first damage)

var _bandage_timer: float = 0.0

var _deep_snow_count: int = 0 # how many deep-snow zones we are standing in
var _regen_timer: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var input: PlayerInput = $PlayerInput
var _shake: float = 0.0 # camera shake (artillery), local
@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var ceiling_check: ShapeCast3D = $CeilingCheck
@onready var snow_particles: CPUParticles3D = $SnowParticles
@onready var weapons: WeaponController = $WeaponController
@onready var molotov: MolotovHandler = $Molotov
@onready var climb: ClimbHandler = $Climb
var grab: GrenadeGrabHandler ## GR2: picking up a live grenade and throwing it back (made in _ready).
var body: PlayerBody ## NET2b: the Finnish soldier the other players see (made in _ready).
var melee: MeleeHandler ## MC1: the rifle-butt blow (made in _ready).
var bayonet_death: BayonetDeathScene ## MC4: the dramatic bayonet death (made in _ready).


func _enter_tree() -> void:
	# The player who owns this node controls its PlayerInput (and InputSync below it).
	$PlayerInput.set_multiplayer_authority(get_peer_id())


func _ready() -> void:
	add_to_group("players")
	grab = GrenadeGrabHandler.new()
	grab.name = "GrenadeGrab"
	add_child(grab)
	melee = MeleeHandler.new()
	melee.name = "Melee"
	add_child(melee)
	bayonet_death = BayonetDeathScene.new()
	bayonet_death.name = "BayonetDeath"
	add_child(bayonet_death)
	body = PlayerBody.new()
	body.name = "Body"
	add_child(body) # shows itself only on the other players' computers
	collision.shape = collision.shape.duplicate() # each player needs its own capsule to resize
	health = max_health
	stamina = max_stamina
	bandages = max_bandages
	var local: bool = is_local_player()
	camera.current = local
	if local and TouchControls.active:
		# MB1: the mobile battle only – on-screen buttons + gyro aiming for this player.
		var touch := TouchControls.new()
		touch.name = "Touch"
		add_child(touch)
		var gyro := GyroInput.new()
		gyro.name = "Gyro"
		add_child(gyro)
	snow_particles.emitting = local        # each player only simulates their own snowfall
	snow_particles.amount = Settings.preset().snow_amount
	var weather := get_tree().get_first_node_in_group("weather") as DuskLight
	if weather:
		weather.apply_quality() # this battle's snowfall and wind (B3)


## Peer id of the person controlling this player.
func get_peer_id() -> int:
	return str(name).to_int()


## True if this player is controlled on THIS computer.
func is_local_player() -> bool:
	return get_peer_id() == multiplayer.get_unique_id()


## The mounted gun (Maxim) this player is using, or null.
func get_mounted_gun() -> MountedGun:
	if mounted_gun_path.is_empty():
		return null
	return get_node_or_null(mounted_gun_path) as MountedGun


## The nearest ammo crate within reach, or null (also used by the HUD prompt).
## Q6: `only_needed` = skip a crate that has nothing for him (he is full).
func find_ammo_crate(only_needed: bool = false) -> AmmoCrate:
	var best: AmmoCrate = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("ammo_crates"):
		var crate := node as AmmoCrate
		var dist: float = global_position.distance_to(crate.global_position)
		if dist <= crate.use_distance and dist < best_dist and (not only_needed or crate.is_needed_by(self)):
			best = crate
			best_dist = dist
	return best


## T2: the nearest box of Molotov cocktails within reach, or null (also used by the HUD prompt).
func find_molotov_crate(only_needed: bool = false) -> MolotovCrate:
	var best: MolotovCrate = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("molotov_crates"):
		var crate := node as MolotovCrate
		var dist: float = global_position.distance_to(crate.global_position)
		if dist <= crate.use_distance and dist < best_dist and (not only_needed or crate.is_needed_by(self)):
			best = crate
			best_dist = dist
	return best


## Host: add health (bandage, or patched up between waves).
func heal(amount: int) -> void:
	if multiplayer.is_server() and not is_dead:
		health = mini(health + amount, max_health)


## The nearest free mounted gun within reach, or null (also used by the HUD prompt).
func find_usable_gun() -> MountedGun:
	var best: MountedGun = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("mounted_guns"):
		var gun := node as MountedGun
		var dist: float = global_position.distance_to(gun.seat.global_position)
		if gun.is_free() and dist <= gun.use_distance and dist < best_dist:
			best = gun
			best_dist = dist
	return best


func is_in_deep_snow() -> bool:
	return _deep_snow_count > 0


## The ground shakes (a shell landed): 0..~1.5, local camera only.
func add_shake(amount: float) -> void:
	_shake = clampf(maxf(_shake, amount), 0.0, 1.5)


func get_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _process(delta: float) -> void:
	# Looking is applied every frame on every computer (smooth mouse look).
	rotation.y = input.look_yaw
	head.rotation.x = input.look_pitch
	_update_crouch_shape(delta)
	# Death camera: sink to the ground and tilt the head sideways.
	# (C1: climbing leans the head a little, like heaving the body over the edge.)
	# (MC2: on the bayonet the head slowly sags to the side and down.)
	var roll: float = 0.5 if is_dead else (0.22 if is_bayoneted else (0.09 if is_climbing else 0.0))
	head.rotation.z = move_toward(head.rotation.z, roll, delta * (2.0 if is_dead else (0.15 if is_bayoneted else 0.6)))
	# Shaking ground (artillery): the camera jolts a little, then settles.
	_shake = maxf(_shake - delta * 1.8, 0.0)
	var amp: float = _shake * _shake * 0.035
	camera.rotation = Vector3(randf_range(-amp, amp), randf_range(-amp, amp) * 0.6, randf_range(-amp, amp) * 0.8)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return # only the host moves players; others get the position from StateSync
	rotation.y = input.look_yaw
	if is_dead:
		# Dead: no control, just fall to the ground and stop.
		climb.cancel()
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= _gravity * delta
		input.consume_jump()
		input.consume_interact()
		input.consume_bandage()
		move_and_slide()
		return
	if is_bayoneted:
		_bayoneted_step(delta) # MC2: pinned on the bayonet, dying – nothing else
		return
	if is_climbing:
		# C1: on the way over the trench edge - nothing else until he stands on top.
		input.consume_jump()
		input.consume_interact()
		input.consume_bandage()
		climb.update(delta)
		return
	_update_bandage(delta)
	if _handle_mounted_gun():
		return
	_update_crouch_state()
	_apply_gravity_and_jump(delta)
	if is_climbing:
		return # (just started: the climb moves him from the next frame on)
	_update_sprint_and_stamina(delta)
	_apply_movement(delta)
	move_and_slide()


## Host: B starts a bandage; after `bandage_time` seconds it heals. No shooting meanwhile.
func _update_bandage(delta: float) -> void:
	if input.consume_bandage() and not is_bandaging and bandages > 0 and health < max_health and not is_bayoneted \
			and not molotov.is_selected() and not grab.is_busy(): # (T2: not with a bottle in the hand; GR2: nor a grenade)
		is_bandaging = true
		_bandage_timer = bandage_time
	if is_bandaging:
		_bandage_timer -= delta
		if _bandage_timer <= 0.0:
			is_bandaging = false
			bandages -= 1
			heal(bandage_heal)


## How far a bandage is (0..1), for the HUD (only exact on the host; fine for a progress bar).
func get_bandage_progress() -> float:
	return 1.0 - clampf(_bandage_timer / bandage_time, 0.0, 1.0) if is_bandaging else 0.0


## Host: F uses or leaves a mounted gun, or takes ammo from a crate.
## While on the gun the player stays at its seat.
## Returns true while mounted (then normal movement is skipped).
func _handle_mounted_gun() -> bool:
	var gun := get_mounted_gun()
	if input.consume_interact():
		if gun and MobileBattle.active:
			# MB2: the mobile battle's THROW BACK – off the gun, grab the grenade (if one is in reach),
			# throw it out; MobileBattle puts him back on the gun. Otherwise he stays on the gun.
			gun.release()
			if grab.try_grab():
				return false
			gun.mount(self)
			return true
		if gun:
			gun.release()
			return false
		if grab.try_grab():
			return false # GR2: a live grenade at your feet comes before anything else
		var usable := find_usable_gun()
		if usable and molotov.can_put_away():
			molotov.put_away()
			usable.mount(self)
			gun = usable
		elif usable == null:
			var crate := find_ammo_crate(true)
			var bottles := find_molotov_crate(true)
			if bottles and (crate == null or global_position.distance_to(bottles.global_position) < global_position.distance_to(crate.global_position)):
				bottles.give(self)
			elif crate:
				crate.resupply(self)
	if gun == null:
		return false
	global_position = gun.seat.global_position
	velocity = Vector3.ZERO
	# MB2: in the mobile battle the gunner can duck below the firing hole (no firing, safe from shells).
	is_crouching = MobileBattle.active and input.crouch_held
	is_sprinting = false
	input.consume_jump()
	_regen_timer -= get_physics_process_delta_time()
	if _regen_timer <= 0.0 and stamina < max_stamina:
		stamina = minf(stamina + stamina_regen * get_physics_process_delta_time(), max_stamina)
	return true


func _update_crouch_state() -> void:
	if input.crouch_held:
		is_crouching = true
	elif is_crouching and not ceiling_check.is_colliding():
		is_crouching = false # only stand up if there's room above our head


func _apply_gravity_and_jump(delta: float) -> void:
	var wants_jump: bool = input.consume_jump()
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif wants_jump and climb.try_start():
		pass # C1: a wall too high to jump onto - he climbs it instead (also from a crouch)
	elif wants_jump and not is_crouching:
		velocity.y = jump_velocity * (0.6 if is_in_deep_snow() else 1.0)


func _update_sprint_and_stamina(delta: float) -> void:
	var moving_forward: bool = input.move_dir.y < -0.1
	var can_start: bool = is_sprinting or stamina >= min_stamina_to_sprint
	is_sprinting = input.sprint_held and moving_forward and not is_crouching and not input.aim_held \
			and stamina > 0.0 and can_start

	if is_sprinting:
		stamina = maxf(stamina - stamina_drain * delta, 0.0)
		_regen_timer = stamina_regen_delay
	elif stamina < max_stamina:
		_regen_timer -= delta
		if _regen_timer <= 0.0:
			stamina = minf(stamina + stamina_regen * delta, max_stamina)


func _apply_movement(delta: float) -> void:
	var speed: float = walk_speed
	if is_crouching:
		speed = crouch_speed
	elif is_sprinting:
		speed = sprint_speed
	if is_in_deep_snow():
		speed *= deep_snow_multiplier
	speed *= weapons.get_move_multiplier() # slower while aiming down the sights

	# Turn the 2D input (x = right, y = back) into a world direction using our facing.
	var direction: Vector3 = transform.basis * Vector3(input.move_dir.x, 0.0, input.move_dir.y)
	direction.y = 0.0
	direction = direction.normalized() * minf(input.move_dir.length(), 1.0)
	var target: Vector3 = direction * speed
	var accel: float = ground_acceleration if is_on_floor() else air_acceleration
	var weight: float = clampf(accel * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)


## Smoothly resizes the capsule and moves the camera for crouching (runs on every computer).
func _update_crouch_shape(delta: float) -> void:
	var capsule := collision.shape as CapsuleShape3D
	var target_height: float = crouch_height if is_crouching else stand_height
	capsule.height = move_toward(capsule.height, target_height, crouch_change_speed * delta)
	collision.position.y = capsule.height / 2.0 # keep the feet on the ground
	var target_eye: float = crouch_eye_height if is_crouching else stand_eye_height
	var eye_speed: float = crouch_change_speed
	if is_dead:
		target_eye = 0.3
	elif is_bayoneted:
		target_eye -= 0.45 # MC2: sagging on the bayonet, slowly
		eye_speed = 0.2
	head.position.y = move_toward(head.position.y, target_eye, eye_speed * delta)


## Called on the host when this player is hit. Returns true if the hit was fatal.
func take_damage(amount: float, _attacker_id: int, _hit_position: Vector3, _hit_normal: Vector3) -> bool:
	if is_bayoneted:
		return false # MC4: on the bayonet the death scene runs its 5 s – nothing else can cut it short
	if not multiplayer.is_server() or is_dead or god_mode:
		return false
	health = maxi(health - roundi(amount), 0)
	if health > 0:
		return false
	_kill()
	return true


## Host: health reached 0.
func _kill() -> void:
	health = 0
	is_bandaging = false
	is_bayoneted = false
	bayoneted_by = null
	deaths += 1
	is_dead = true
	died.emit(self) # the Game starts the respawn timer


## Host (MC2): a Soviet's bayonet went in. Returns false if it can't (dead already, god mode).
## From now on he can't move, shoot, bandage or throw; his health runs out over
## `bayonet_death_time` and nothing saves him – not even killing the Soviet (owner's decision).
func start_bayoneted(by: Enemy) -> bool:
	if not multiplayer.is_server() or is_dead or god_mode or is_bayoneted:
		return false
	var gun := get_mounted_gun()
	if gun:
		gun.release()
	climb.cancel()
	is_bandaging = false
	is_sprinting = false
	weapons.is_reloading = false
	is_bayoneted = true
	bayoneted_by = by
	_bayonet_left = bayonet_death_time
	health = maxi(health - bayonet_first_damage, 1)
	_bayonet_hp = health
	if by:
		notify_hurt.rpc_id(get_peer_id(), by.global_position) # (the damage indicator)
	return true


## Host (MC2): one frame on the bayonet – held where he is, the health running out.
func _bayoneted_step(delta: float) -> void:
	input.consume_jump()
	input.consume_interact()
	input.consume_bandage()
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= _gravity * delta
	move_and_slide()
	_bayonet_left -= delta
	if _bayonet_left <= 0.0:
		_kill()
		return
	# Down in a few steps (each one a red flash on his screen), not every frame.
	var share: float = _bayonet_left / maxf(bayonet_death_time, 0.01)
	var target: int = maxi(ceili(_bayonet_hp * share / 10.0) * 10, 1)
	if target < health:
		health = target


## The host tells the player's computer that a crate refilled ammo and bandages (HUD message).
@rpc("authority", "call_local", "reliable")
func notify_resupplied() -> void:
	resupplied.emit()


## The host tells the hit player's computer where the shot came from (damage indicator).
@rpc("authority", "call_local", "unreliable")
func notify_hurt(source: Vector3) -> void:
	hurt_from.emit(source)


## Host only: bring the player back to life at the given place.
func respawn(at: Transform3D) -> void:
	if not multiplayer.is_server():
		return
	var gun := get_mounted_gun()
	if gun:
		gun.release()
	global_transform = at
	velocity = Vector3.ZERO
	health = max_health
	stamina = max_stamina
	is_crouching = false
	is_sprinting = false
	is_bandaging = false
	is_bayoneted = false
	bayoneted_by = null
	climb.cancel()
	bandages = max_bandages
	molotov.reset() # (T2: bottles have to be fetched from the box again)
	grab.reset()
	melee.reset()
	weapons.refill_ammo()
	is_dead = false
	input.set_look.rpc_id(get_peer_id(), at.basis.get_euler().y, 0.0) # the owner controls the view
	respawned.emit(self)


## Runs on every computer when is_dead changes (StateSync).
func _set_dead(value: bool) -> void:
	is_dead = value
	# Dead bodies are ignored by bullets and other bodies; keep colliding with the ground only.
	collision_layer = 0 if is_dead else 0b10
	collision_mask = 0b1100001 if is_dead else 0b1100111 # (+ field and wire, F1)
	# (NET2b: the PlayerBody falls over by itself when it sees is_dead.)


# --- Called by DeepSnowZone areas ---
func enter_deep_snow() -> void:
	_deep_snow_count += 1


func exit_deep_snow() -> void:
	_deep_snow_count = maxi(_deep_snow_count - 1, 0)
