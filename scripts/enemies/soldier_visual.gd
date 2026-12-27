class_name SoldierVisual
extends Node3D
## What a Soviet soldier looks like and how he moves (the "Visual" child of Enemy).
##
## The body is the SoldierMesh on a Skeleton3D. This script poses the bones in code every
## frame: walking/running legs (SV1: with the feet bending at the ankle), kneeling to fire, rifle carried / held forward / shouldered,
## recoil, and the arms always reaching for the rifle (simple "IK": we place the hands and
## work out the elbows). It also plays his breath vapour when you are near, and his
## footsteps if there are recordings (see FootstepSounds).
##
## Runs on EVERY computer and only reads what the host syncs (position, state, kneeling),
## so all players see the same soldier doing the same thing.
##
## V10b: a few seconds after he falls, this node leaves the soldier and is kept by the
## BodyKeeper as a plain picture (`become_body`) – the body stays on the field, the soldier
## node itself is removed as before. V10c: once he lies still the BodyKeeper "bakes" him
## (`bake_body`): the pose is frozen into a plain shape, the skeleton goes, and the keeper draws
## him together with other bodies in one batch.

const B := SoldierMesh.Bone

@export var pose_speed: float = 10.0 ## How fast he changes from one pose to another.
@export var stride_m: float = 0.8 ## Distance per step.
@export var effects_distance: float = 30.0 ## Footsteps and breath only when you are this close.
@export var material: ShaderMaterial ## soldier.gdshader; each soldier gets his own copy (coat tint).
@export var kind: EnemyData.Kind = EnemyData.Kind.RIFLEMAN ## Used when there is no Enemy parent (warm-up, screenshots).
## V10b: this long after he fell (he lies still by then) the body is handed to the BodyKeeper.
@export var body_after: float = 3.5
## V10c: further away than this he is posed every 2nd frame, beyond twice this every 3rd – from
## that far nobody sees the difference, and posing the bones is most of a soldier's cost.
@export var far_pose_distance: float = 60.0

var muzzle: Marker3D ## Where his shots come from (follows the rifle).
var is_body: bool = false ## V10b: true once this is only a body kept by the BodyKeeper.
var baked: Array = [] ## V10c: the frozen body (mesh arrays in this node's space) once baked; empty before.

var _enemy: Enemy
var _skeleton: Skeleton3D
var _mesh: MeshInstance3D
var _footsteps: AudioStreamPlayer3D
var _breath: CPUParticles3D
var _step_sounds: Array[AudioStream] = []
var _last_pos: Vector3
var _speed: float = 0.0
var _phase: float = 0.0 # walk cycle, one step = PI
var _kick: float = 0.0
var _hit: float = 0.0
var _hit_yaw: float = 0.0 # HR1: where the last wound came from (0 = in front, + = his right)
var _hit_size: float = 1.0 # HR1: how big the flinch is (a harder hit = bigger)
## HR1: how he was killed, from the host's show_death (kept for the fall, HR3). `has_death_info`
## stays false if it never came (then the fall uses the old defaults).
var has_death_info: bool = false
var last_hit_zone: int = 0 ## HR1: Enemy.HitZone of the last wound.
var death_zone: int = 0 ## HR1: Enemy.HitZone of the killing hit.
var death_yaw: float = 0.0 ## HR1: where it came from (as Enemy.yaw_from).
var death_cause: int = 0 ## HR1: Enemy.DamageCause.
## HR2: the wound reaction playing now (an Enemy.Reaction, 0 = none) and how far into it (s).
var clip_kind: int = 0
var clip_time: float = 0.0
var _clip_mirror: bool = false
var _clip_yaw: float = 0.0
var _clip_size: float = 1.0
## HR3: the fall. `death_kind` (Enemy.Death) and `death_fall_yaw` (the way he falls, as
## Enemy.yaw_from) come from the host's show_death; `death_time` = seconds into the fall.
var death_kind: int = 0
var death_fall_yaw: float = 0.0
var death_time: float = 0.0
var death_started: bool = false
var death_contact: bool = false ## HR3: he has hit the ground (thud, blood stain).
var _death: Dictionary = {}       # the clip (SoldierClips.death_clip)
var _death_start: Dictionary = {} # snapshot of his pose when he was hit
var _death_twist: float = 0.0     # how far the clip is turned round (radians) to fall the right way
var _death_slope: Quaternion = Quaternion.IDENTITY # lies along the ground's slope at the end
var _death_vary: Dictionary = {}  # small per-soldier changes to the final pose
var _death_side: float = 1.0      # which side the rifle lands on
var _death_rifle_pos: Vector3
var _death_rifle_rot: Quaternion
var _rifle_from: Transform3D      # the rifle in the world when it left his hands…
var _rifle_to: Transform3D        # …and where it comes to rest in the snow
var _rifle_dropped: bool = false
var _last_grip: Vector3           # where the hands were last frame (chest space)
var _last_fore_end: Vector3
## HR3: on another computer the host's show_death may come a moment after he turned DEAD: hold
## the pose this long for it, then fall the default way.
const DEATH_INFO_WAIT: float = 0.3
const RIFLE_FALL_TIME: float = 0.5 ## HR3: seconds from his hands to the snow.
## HR4: the little bounce after he lands – how long (s), how high the body (m), the head's nod and
## the hands' lift (radians / m), and the rifle's own small bounce when it hits the snow.
const SETTLE_TIME: float = 0.3
const SETTLE_LIFT: float = 0.05 ## (the curve peaks at ~0.6 of it: ~3 cm)
const SETTLE_HEAD: float = 0.18
const SETTLE_HANDS: float = 0.05
const RIFLE_BOUNCE: float = 0.025
const RIFLE_BOUNCE_TIME: float = 0.15
var landing_puffs: int = 0 ## HR4: snow puffs made when he landed (tests).
var _voice: AudioStreamPlayer3D # HR4: his last cry (only made if a "death…" recording exists)
const DEATH_BONES: Array = [SoldierMesh.Bone.HIPS, SoldierMesh.Bone.SPINE, SoldierMesh.Bone.HEAD,
	SoldierMesh.Bone.THIGH_L, SoldierMesh.Bone.SHIN_L, SoldierMesh.Bone.THIGH_R, SoldierMesh.Bone.SHIN_R,
	SoldierMesh.Bone.FOOT_L, SoldierMesh.Bone.FOOT_R]
var _was_dead: bool = false
var _dead_time: float = 0.0 # seconds since he fell (V10b)
var _breath_timer: float = 0.0
var _rot: Dictionary = {} # bone -> current Quaternion (smoothed)
var _rifle_pos: Vector3
var _rifle_rot: Quaternion = Quaternion.IDENTITY
var _hips_y: float = 0.95
var _whistle: float = 0.0 # officer: > 0 while the whistle is at his mouth
var _throw_t: float = 0.0 # GR1: seconds into a grenade throw (0 = not throwing)
var _hand_grenade: Node3D # GR1: the F-1 in his right hand during the wind-up (made when first needed)
var _rng := RandomNumberGenerator.new()
var _tint: Color = Color(1, 1, 1) # his coat tint
var _snow_cover: float = 0.0 # V10b/V10c: snow on the body
static var _sources: Dictionary = {} # MP2b: ArrayMesh -> its arrays (see source_arrays)
var _bake_bones: Array[Transform3D] = [] # MP2b: freezing the pose, step by step (bake_step)
var _bake_verts: PackedVector3Array
var _bake_normals: PackedVector3Array
var _bake_colors: PackedColorArray
var _bake_at: int = 0
var _pose_wait: int = 0 # V10c: frames left before the next pose (far away)
var _pose_delta: float = 0.0 # V10c: time gathered since the last pose

# Coats were not all the same colour: grey-brown, greener, darker.
const COAT_TINTS: Array[Color] = [Color(1, 1, 1), Color(0.92, 0.97, 0.9), Color(1.05, 1.0, 0.95),
		Color(0.85, 0.85, 0.85), Color(0.95, 0.92, 0.98)]


func _ready() -> void:
	_rng.randomize()
	_pose_wait = _rng.randi() % 3 # far soldiers are not all posed on the same frame
	_enemy = get_parent() as Enemy
	if _enemy and _enemy.data:
		kind = _enemy.data.kind
	_skeleton = Skeleton3D.new()
	_skeleton.name = "Skeleton"
	add_child(_skeleton)
	SoldierMesh.setup_skeleton(_skeleton)
	_mesh = MeshInstance3D.new()
	_mesh.name = "Body"
	_mesh.mesh = SoldierMesh.get_mesh(kind)
	_skeleton.add_child(_mesh)
	_mesh.skeleton = NodePath("..")
	if material:
		var m: ShaderMaterial = material.duplicate()
		_tint = COAT_TINTS[_rng.randi() % COAT_TINTS.size()]
		m.set_shader_parameter("coat_tint", _tint)
		_mesh.material_override = m
	_skeleton.scale = Vector3.ONE * _rng.randf_range(0.95, 1.06) # not all the same height

	var attach := BoneAttachment3D.new()
	attach.name = "RifleAttach"
	_skeleton.add_child(attach)
	attach.bone_name = SoldierMesh.BONE_NAMES[B.RIFLE]
	muzzle = Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = SoldierMesh.muzzle_for(kind)
	attach.add_child(muzzle)

	for i in SoldierMesh.BONE_NAMES.size():
		_rot[i] = Quaternion.IDENTITY
	_rifle_pos = SoldierMesh.BONE_REST[B.RIFLE]
	_last_pos = global_position

	if _enemy:
		_footsteps = AudioStreamPlayer3D.new()
		_footsteps.bus = &"SFX"
		_footsteps.unit_size = 3.0
		_footsteps.volume_db = -8.0
		add_child(_footsteps)
		_step_sounds = FootstepSounds.get_sounds("snow")
		_breath = make_breath_emitter()
		_breath.position = Vector3(0, 1.6, -0.15)
		add_child(_breath)
		_breath_timer = _rng.randf_range(0.0, 3.0)


## The recoil kick when he fires (called on every computer).
func play_fire() -> void:
	_kick = 1.0


## Hit but still alive: he flinches away from the shot for a moment (HR1: `from_yaw` as
## Enemy.yaw_from, `strength` 0–1 = the share of his health the hit took).
## HR2 `reaction`: an Enemy.Reaction byte from the host – the clip (stumble, knee giving way…)
## to play on top of his pose (0 = only the flinch).
func play_hit(zone: int = 0, from_yaw: float = 0.0, strength: float = 0.25, reaction: int = 0) -> void:
	_hit = 1.0
	last_hit_zone = zone
	_hit_yaw = from_yaw
	_hit_size = clampf(0.6 + strength * 1.6, 0.6, 1.4) # Suomi round ≈ 1.0, a big hit ≈ 1.4
	var kind: int = reaction & 15
	if SoldierClips.reaction_length(kind) > 0.0:
		clip_kind = kind
		clip_time = 0.0
		_clip_mirror = (reaction & Enemy.REACTION_MIRROR) != 0
		_clip_yaw = from_yaw
		_clip_size = 1.12 if (reaction & Enemy.REACTION_VARIANT) != 0 else 0.92 # a little variety


## HR1: he was killed (sent just before he turns DEAD). Only kept here for now – HR3 uses it.
## HR3: + `kind` (Enemy.Death) and `fall_yaw` – which fall the host chose and which way.
func play_death(zone: int, from_yaw: float, cause: int, kind: int = 0, fall_yaw: float = 0.0) -> void:
	clip_kind = 0
	death_kind = kind
	death_fall_yaw = fall_yaw
	if kind == Enemy.Death.PRONE:
		# Lying already: stays down, one small jerk (HR2's slump).
		clip_kind = Enemy.Reaction.LOW
		clip_time = 0.0
		_clip_yaw = from_yaw
		_clip_mirror = false
		_clip_size = 1.0
	has_death_info = true
	death_zone = zone
	death_yaw = from_yaw
	death_cause = cause


## Officer: whistle to the mouth for a moment.
func play_whistle() -> void:
	_whistle = 1.4


func _process(delta: float) -> void:
	if _enemy == null:
		return # e.g. used by the shader warm-up: just stand there
	var pos: Vector3 = _enemy.global_position
	var moved: Vector3 = pos - _last_pos
	moved.y = 0.0
	_last_pos = pos
	var instant: float = moved.length() / maxf(delta, 0.0001)
	_speed = lerpf(_speed, minf(instant, 8.0), clampf(delta * 8.0, 0.0, 1.0))
	var steps_before: int = int(_phase / PI)
	_phase += moved.length() / stride_m * PI
	var cam_dist: float = _camera_distance()
	var near: bool = cam_dist < effects_distance
	if near and int(_phase / PI) != steps_before and _speed > 0.5:
		_play_step()
	if near and _enemy.state != Enemy.State.DEAD:
		_breath_timer -= delta
		if _breath_timer <= 0.0:
			if Settings.show_breath:
				_breath.restart()
			_breath_timer = _rng.randf_range(2.0, 3.5) if _speed < 2.5 else _rng.randf_range(1.0, 1.6)
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	_hit = move_toward(_hit, 0.0, delta * 3.0)
	if clip_kind != 0:
		clip_time += delta
		if clip_time >= SoldierClips.reaction_length(clip_kind) \
				or (_enemy.state == Enemy.State.DEAD and death_kind != Enemy.Death.PRONE):
			clip_kind = 0
	if death_started:
		death_time += delta
	_whistle = maxf(_whistle - delta, 0.0)
	var dead: bool = _enemy.state == Enemy.State.DEAD
	if dead and not _was_dead:
		_play_death_voice() # HR4 (every way of dying)
	if dead and not _was_dead and near and not _step_sounds.is_empty() and _falls_old_way():
		# The thud of the body falling into the snow (HR3: a fall clip thuds when he lands).
		_footsteps.stream = _step_sounds[0]
		_footsteps.pitch_scale = 0.55
		_footsteps.volume_db = -2.0
		get_tree().create_timer(0.45).timeout.connect(_footsteps.play)
	_was_dead = dead
	# V10c: far away he is posed less often (with the time gathered meanwhile).
	_pose_delta += delta
	_pose_wait -= 1
	if _pose_wait <= 0:
		_pose_wait = 1 if cam_dist < far_pose_distance or cam_dist == INF else (2 if cam_dist < far_pose_distance * 2.0 else 3)
		_pose(_pose_delta)
		_pose_delta = 0.0
	if dead:
		_dead_time += delta
		if _dead_time >= body_after:
			hand_over_body()


## V10b: he lies still now – the BodyKeeper takes this node over (on this computer). Without a
## BodyKeeper (tests, the benchmark) the body goes when the soldier node is removed, as before.
func hand_over_body() -> void:
	if is_body:
		return
	var keeper := get_tree().get_first_node_in_group("body_keeper") as BodyKeeper
	if keeper:
		keeper.take(self)
	else:
		_dead_time = -INF # nobody to hand it to: don't ask again


## V10b: from now on this is only a picture of a body: no posing, no sounds, no breath, no
## shadow, and not drawn at all beyond `hide_distance_m`. Called by the BodyKeeper.
func become_body(hide_distance_m: float, shadows: bool) -> void:
	is_body = true
	_enemy = null
	set_process(false)
	if _footsteps:
		_footsteps.queue_free()
		_footsteps = null
	if _breath:
		_breath.queue_free()
		_breath = null
	if _voice:
		_voice.queue_free()
		_voice = null
	if _mesh:
		if not shadows:
			_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.visibility_range_end = hide_distance_m


## V10b: how much snow lies on the body (0 = none … 1 = nearly covered). A baked body (V10c)
## only keeps the number – the BodyKeeper puts it into the batch.
func set_snow_cover(amount: float) -> void:
	_snow_cover = clampf(amount, 0.0, 1.0)
	var m: ShaderMaterial = (_mesh.material_override as ShaderMaterial) if _mesh else null
	if m:
		m.set_shader_parameter("snow_cover", _snow_cover)


func get_snow_cover() -> float:
	return _snow_cover


## V10c: the material of this soldier (the BodyKeeper copies it once for its batches).
func get_material() -> ShaderMaterial:
	return (_mesh.material_override as ShaderMaterial) if _mesh else null


## V10c: freezes the pose he lies in into a plain shape (`baked`), all at once (the tests; the BodyKeeper
## does it in small steps: `bake_step`).
func bake_body() -> void:
	while not bake_step(INF):
		pass
	drop_picture()


## MP2b: works on freezing the pose for at most `budget_ms`, then goes on at the next call. True = done, the
## shape is in `baked`. Every corner of the soldier's shape is moved by the bones it hangs on. (Godot's own
## `bake_mesh_from_current_skeleton_pose` reads the shape back from the graphics card, twice per body: on a
## phone the processor then waits for the whole picture – a jerk at every fallen soldier.)
func bake_step(budget_ms: float) -> bool:
	if not baked.is_empty() or _mesh == null:
		return true
	var src: Array = source_arrays(_mesh.mesh as ArrayMesh)
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	if _bake_bones.is_empty():
		for b in _skeleton.get_bone_count():
			_bake_bones.append(_skeleton.get_bone_global_pose(b) * _skeleton.get_bone_global_rest(b).affine_inverse())
		_bake_verts = PackedVector3Array()
		_bake_verts.resize(verts.size())
		_bake_normals = _bake_verts.duplicate()
		_bake_colors = (src[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
		_bake_at = 0
	var normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = src[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / maxi(verts.size(), 1) # 4 bones per corner
	var tinted: bool = _tint != Color(1, 1, 1)
	var started: int = Time.get_ticks_usec()
	var total: int = verts.size()
	while _bake_at < total:
		var until: int = mini(_bake_at + 64, total)
		for i in range(_bake_at, until):
			var at: int = i * per
			var w: float = weights[at]
			var t: Transform3D = _bake_bones[bones[at]]
			if w > 0.999: # hangs on one bone only (most corners)
				_bake_verts[i] = t * verts[i]
				_bake_normals[i] = t.basis * normals[i]
			else:
				var v := Vector3.ZERO
				var n := Vector3.ZERO
				for k in per:
					w = weights[at + k]
					if w > 0.0:
						t = _bake_bones[bones[at + k]]
						v += (t * verts[i]) * w
						n += (t.basis * normals[i]) * w
				_bake_verts[i] = v
				_bake_normals[i] = n.normalized()
			if tinted:
				var c: Color = _bake_colors[i]
				if c.a > 0.75: # greatcoat (see soldier.gdshader)
					_bake_colors[i] = Color(c.r * _tint.r, c.g * _tint.g, c.b * _tint.b, c.a)
		_bake_at = until
		if _bake_at < total and (Time.get_ticks_usec() - started) / 1000.0 >= budget_ms:
			return false
	var xf: Transform3D = global_transform.affine_inverse() * _mesh.global_transform
	var nxf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
	baked.resize(Mesh.ARRAY_MAX)
	baked[Mesh.ARRAY_VERTEX] = xf * _bake_verts
	baked[Mesh.ARRAY_NORMAL] = nxf * _bake_normals
	baked[Mesh.ARRAY_COLOR] = _bake_colors
	baked[Mesh.ARRAY_TEX_UV] = src[Mesh.ARRAY_TEX_UV]
	baked[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	_bake_bones.clear()
	_bake_verts = PackedVector3Array()
	_bake_normals = PackedVector3Array()
	_bake_colors = PackedColorArray()
	return true


## MP2b: the soldier's own picture (skeleton, mesh) goes – once his batch draws him.
func drop_picture() -> void:
	if _mesh == null:
		return
	for c in get_children():
		c.queue_free()
	_skeleton = null
	_mesh = null
	_hand_grenade = null
	muzzle = null


## MP2b: a soldier shape's numbers, read from the graphics card once per kind (behind the loading screen:
## ShaderWarmup) and kept.
static func source_arrays(mesh: ArrayMesh) -> Array:
	if not _sources.has(mesh):
		_sources[mesh] = mesh.surface_get_arrays(0)
	return _sources[mesh]


func _is_near_camera() -> bool:
	return _camera_distance() < effects_distance


## How far the camera of this computer is (very far without a camera).
func _camera_distance() -> float:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position.distance_to(global_position) if cam else INF


func _play_step() -> void:
	if _step_sounds.is_empty():
		return
	_footsteps.stream = _step_sounds[_rng.randi() % _step_sounds.size()]
	_footsteps.pitch_scale = _rng.randf_range(0.9, 1.1)
	_footsteps.volume_db = -14.0 if _enemy.is_crouching else -8.0 # EC1: quieter when crouching
	_footsteps.play()


## HR3: true if he dies the old way: he was lying flat (he just goes limp where he lies).
func _falls_old_way() -> bool:
	return death_kind == Enemy.Death.PRONE or (not has_death_info and _enemy.is_prone)


# ------------------------------------------------------------------ posing
func _pose(delta: float) -> void:
	var state: Enemy.State = _enemy.state
	var dead: bool = state == Enemy.State.DEAD
	if dead and not _falls_old_way():
		_pose_death()
		return
	var prone: bool = _enemy.is_prone # lying flat (also stays flat when killed lying down)
	var moving: bool = _speed > 0.4 and not dead and not prone
	var kneel: bool = _enemy.is_kneeling and not moving and not dead and not prone
	var crouch: bool = _enemy.is_crouching and not kneel and not dead and not prone # EC1
	var attacking: bool = state == Enemy.State.ATTACK or state == Enemy.State.ALERT or state == Enemy.State.ASSAULT
	# GR1: a grenade throw – he stands, rifle down in his left hand, and swings his right arm.
	var throwing: bool = _enemy.is_throwing and not dead and not prone
	_throw_t = _throw_t + delta if throwing else 0.0
	_update_hand_grenade(throwing)
	if throwing:
		moving = false
		kneel = false
		crouch = false
	# MC2: a bayonet charge – upright, rifle levelled; pulled back; driven forward in a lunge.
	var bayonet: int = _enemy.bayonet_phase if not dead and not prone else Enemy.BayonetPhase.NONE
	if bayonet != Enemy.BayonetPhase.NONE:
		kneel = false
		crouch = false

	# Targets for this frame.
	var t := {}
	var hips_y: float = 0.95
	var lean: float = 0.0 # forward lean of the upper body (radians)
	var head_extra: float = 0.0
	if prone:
		# Flat on the snow: the whole body tips forward at the hips, chest a little up, legs apart.
		hips_y = PRONE_HIPS_Y
		t[B.HIPS] = _x(PRONE_HIPS_PITCH)
		t[B.THIGH_L] = Quaternion(Vector3.BACK, -0.14)
		t[B.THIGH_R] = Quaternion(Vector3.BACK, 0.14)
		t[B.SHIN_L] = _x(-0.12)
		t[B.SHIN_R] = _x(-0.25)
		lean = -PRONE_CHEST_UP if not dead else 0.0
		head_extra = 0.75 if not dead else 0.1 # look ahead, not into the snow
	elif dead:
		pass # limp: everything goes back to straight, the Enemy tips the whole body over
	elif kneel:
		# Left foot forward, right knee on the snow.
		hips_y = 0.53
		t[B.THIGH_L] = _x(1.45)
		t[B.SHIN_L] = _x(-1.5)
		t[B.THIGH_R] = _x(-0.15)
		t[B.SHIN_R] = _x(-1.45)
		lean = 0.12
	elif crouch:
		# EC1: bent low – knees well bent, upper body forward, head up to look ahead. Moving: short
		# steps from that bent stance (the hips bob a little).
		lean = CROUCH_LEAN
		head_extra = 0.3
		if moving:
			var c_amp: float = clampf(_speed * 0.12, 0.18, 0.34)
			var c_s: float = sin(_phase)
			t[B.THIGH_L] = _x(CROUCH_THIGH + c_s * c_amp)
			t[B.THIGH_R] = _x(CROUCH_THIGH - c_s * c_amp)
			t[B.SHIN_L] = _x(CROUCH_SHIN - maxf(0.0, cos(_phase)) * c_amp)
			t[B.SHIN_R] = _x(CROUCH_SHIN - maxf(0.0, -cos(_phase)) * c_amp)
			hips_y = CROUCH_HIPS_Y + 0.03 + absf(cos(_phase)) * 0.02
		else:
			t[B.THIGH_L] = _x(CROUCH_THIGH + 0.2) # left foot a little forward
			t[B.SHIN_L] = _x(CROUCH_SHIN - 0.15)
			t[B.THIGH_R] = _x(CROUCH_THIGH - 0.1)
			t[B.SHIN_R] = _x(CROUCH_SHIN - 0.25)
			hips_y = CROUCH_HIPS_Y
	elif moving:
		var amp: float = clampf(_speed * 0.15, 0.22, 0.52)
		var s: float = sin(_phase)
		t[B.THIGH_L] = _x(s * amp)
		t[B.THIGH_R] = _x(-s * amp)
		t[B.SHIN_L] = _x(-maxf(0.0, cos(_phase)) * amp * 1.4)
		t[B.SHIN_R] = _x(-maxf(0.0, -cos(_phase)) * amp * 1.4)
		hips_y = 0.95 - 0.02 + absf(cos(_phase)) * 0.025
		lean = 0.05 + _speed * 0.05
	match bayonet:
		Enemy.BayonetPhase.CHARGE:
			lean = maxf(lean, 0.3) # running in, bent forward behind the bayonet
		Enemy.BayonetPhase.WINDUP, Enemy.BayonetPhase.RECOVER:
			lean = -0.05 # drawn back, weight on the rear foot, left foot forward
			hips_y = 0.9
			t[B.THIGH_L] = _x(0.35)
			t[B.SHIN_L] = _x(-0.3)
			t[B.THIGH_R] = _x(-0.3)
			t[B.SHIN_R] = _x(-0.2)
		Enemy.BayonetPhase.THRUST, Enemy.BayonetPhase.PIN:
			lean = 0.35 # the lunge: left knee forward and bent, right leg pushing out behind
			hips_y = 0.84
			t[B.THIGH_L] = _x(0.75)
			t[B.SHIN_L] = _x(-0.65)
			t[B.THIGH_R] = _x(-0.45)
			t[B.SHIN_R] = _x(-0.1)
	if throwing:
		var swing: Dictionary = _throw_swing()
		lean = swing.lean
		t[B.THIGH_L] = _x(0.3) # left foot forward, weight going onto it
		t[B.SHIN_L] = _x(-0.15)
		t[B.THIGH_R] = _x(-0.25)
	# Negative = top of the body forward. HR1: a hit pushes the top AWAY from the shot – back for
	# one from the front, forward from behind, sideways from the side (roll round his forward axis).
	var flinch: float = _hit * 0.35 * _hit_size * (0.3 if clip_kind != 0 else 1.0) # HR2: the clip does the big move
	t[B.SPINE] = Quaternion(Vector3.BACK, flinch * sin(_hit_yaw) * 0.8) * _x(-lean + flinch * cos(_hit_yaw))
	if not prone:
		t[B.HIPS] = Quaternion.IDENTITY
	t[B.HEAD] = _x(lean * 0.6 + (0.08 if kneel else 0.0) + head_extra) # keep looking ahead
	# SV1: the feet bend at the ankle – soles flat when the knees bend, toes push off when walking,
	# pointed when lying down; the knee he kneels on rests on his toes.
	if prone:
		t[B.FOOT_L] = _x(-0.45)
		t[B.FOOT_R] = _x(-0.5)
	elif dead:
		t[B.FOOT_L] = _x(-0.3)
		t[B.FOOT_R] = _x(-0.3)
	elif kneel:
		t[B.FOOT_L] = SoldierMesh.foot_pose(t[B.THIGH_L], t[B.SHIN_L], 1.0)
		t[B.FOOT_R] = _x(-0.35)
	else:
		var flat: float = 0.9 if crouch else (0.6 if moving else 1.0)
		var push: float = 0.35 if moving else 0.0
		t[B.FOOT_L] = SoldierMesh.foot_pose(t.get(B.THIGH_L, Quaternion.IDENTITY), t.get(B.SHIN_L, Quaternion.IDENTITY),
				flat, -push * maxf(0.0, -sin(_phase)))
		t[B.FOOT_R] = SoldierMesh.foot_pose(t.get(B.THIGH_R, Quaternion.IDENTITY), t.get(B.SHIN_R, Quaternion.IDENTITY),
				flat, -push * maxf(0.0, sin(_phase)))

	# Where the rifle is (relative to the chest).
	var rifle_pos: Vector3
	var rifle_rot: Quaternion
	var officer: bool = kind == EnemyData.Kind.OFFICER
	if prone:
		# Lying down: the weapon points straight ahead, level, butt in the right shoulder
		# (killed: it lies on its side in the snow next to him).
		# Worked out in skeleton space, then turned into chest (spine) space.
		var spine_xf: Transform3D = Transform3D(Basis(t[B.HIPS]), Vector3(0, hips_y, 0)) \
				* Transform3D(Basis(t[B.SPINE]), SoldierMesh.BONE_REST[B.SPINE])
		var shoulder: Vector3 = spine_xf * SoldierMesh.BONE_REST[B.UPPER_ARM_R]
		var offset := Vector3(-0.12, 0.04, -0.38)
		if officer:
			offset = Vector3(-0.1, 0.02, -0.48)
		elif kind == EnemyData.Kind.MG_GUNNER:
			offset = Vector3(-0.13, -0.02, -0.4) # the bipod stands in the snow
		var weapon_xf := Transform3D(Basis.IDENTITY, shoulder + offset)
		if dead:
			weapon_xf = Transform3D(Basis.from_euler(Vector3(0.0, 0.45, 1.5)), Vector3(0.38, 0.05, -0.45))
		var local: Transform3D = spine_xf.affine_inverse() * weapon_xf
		rifle_pos = local.origin
		rifle_rot = local.basis.get_rotation_quaternion()
	elif officer and not dead:
		if attacking and not moving:
			rifle_pos = Vector3(0.17, 0.44, -0.52) # pistol held out at arm's length
			rifle_rot = Quaternion.IDENTITY
		else:
			rifle_pos = Vector3(0.24, 0.02, -0.18) # pistol down by his side
			rifle_rot = _x(-0.9)
	elif dead:
		# The Enemy tips the whole body over, so the weapon must lie ALONG the body (its long
		# axis = the body's up axis), a little way to the side. Then it ends up flat on the snow
		# next to him instead of pointing at the sky. (z = 0: not under him if he fell forwards.)
		rifle_pos = Vector3(0.42, -0.25, 0.0)
		rifle_rot = Quaternion.from_euler(Vector3(PI / 2.0, 0.12, 0.0))
	elif attacking and not moving:
		rifle_pos = Vector3(0.09, 0.47, -0.38) # shouldered, aiming
		rifle_rot = Quaternion.IDENTITY
	elif attacking:
		rifle_pos = Vector3(0.1, 0.12, -0.3) # held forward, bayonet first
		rifle_rot = Quaternion.from_euler(Vector3(0.12, 0.0, 0.0))
	else:
		# Carried across the chest ("port arms"): muzzle up and to the left.
		rifle_pos = Vector3(0.02, 0.2, -0.22)
		rifle_rot = Quaternion(Basis.looking_at(Vector3(-0.55, 0.78, -0.3).normalized(), Vector3.FORWARD))
	if crouch and not officer:
		# EC1: the chest leans forward, so tip the rifle back up – level when aiming, a little
		# down while moving (bayonet first, held low).
		rifle_rot = _x(lean * (1.0 if attacking and not moving else 0.75)) * rifle_rot
	if throwing:
		rifle_pos = Vector3(-0.3, -0.12, -0.18) # hanging in his left hand, muzzle forward and down
		rifle_rot = _x(-0.55)
	if bayonet != Enemy.BayonetPhase.NONE and not officer:
		# (Chest space: `_x(lean)` turns the rifle back to level against the leaning chest.)
		match bayonet:
			Enemy.BayonetPhase.CHARGE:
				rifle_pos = Vector3(0.08, 0.16, -0.36) # levelled at the hip, bayonet first
				rifle_rot = _x(lean * 0.9)
			Enemy.BayonetPhase.WINDUP:
				rifle_pos = Vector3(0.14, 0.2, -0.04) # pulled right back
				rifle_rot = _x(lean + 0.06)
			Enemy.BayonetPhase.THRUST, Enemy.BayonetPhase.PIN:
				rifle_pos = Vector3(0.03, 0.12, -0.7) # driven forward at belly height
				rifle_rot = _x(lean - 0.06)
			Enemy.BayonetPhase.RECOVER:
				rifle_pos = Vector3(0.1, 0.17, -0.28) # pulling it back
				rifle_rot = _x(lean)
	# Recoil: the rifle jumps back and up.
	rifle_pos += rifle_rot * Vector3(0, 0.02, 0.07) * _kick
	rifle_rot = rifle_rot * _x(0.18 * _kick)

	var w: float = clampf(delta * pose_speed, 0.0, 1.0)
	# HR2: a wound reaction is laid on top AFTER the smoothing, so its quick jerk stays quick.
	var clip: Dictionary = _clip_pose()
	for bone in [B.HIPS, B.SPINE, B.HEAD, B.THIGH_L, B.SHIN_L, B.THIGH_R, B.SHIN_R, B.FOOT_L, B.FOOT_R]:
		var target: Quaternion = t.get(bone, Quaternion.IDENTITY)
		_rot[bone] = (_rot[bone] as Quaternion).slerp(target, w)
		var q: Quaternion = _rot[bone]
		if clip.has(bone):
			q = (clip[bone] as Quaternion) * q
		_skeleton.set_bone_pose_rotation(bone, q)
	_hips_y = lerpf(_hips_y, hips_y, w)
	_skeleton.set_bone_pose_position(B.HIPS, Vector3(0, _hips_y + float(clip.get("hips", 0.0)), 0))
	# MC2: the wind-up and the thrust are quick – the rifle follows them three times as fast.
	var rifle_w: float = w * (3.0 if bayonet == Enemy.BayonetPhase.WINDUP or bayonet == Enemy.BayonetPhase.THRUST else 1.0)
	_rifle_pos = _rifle_pos.lerp(rifle_pos, clampf(rifle_w + _kick, 0.0, 1.0))
	_rifle_rot = _rifle_rot.slerp(rifle_rot, clampf(rifle_w + _kick, 0.0, 1.0))
	var shown_pos: Vector3 = _rifle_pos + (clip.get("rifle_pos", Vector3.ZERO) as Vector3)
	var shown_rot: Quaternion = (clip.get("rifle", Quaternion.IDENTITY) as Quaternion) * _rifle_rot
	_skeleton.set_bone_pose_position(B.RIFLE, shown_pos)
	_skeleton.set_bone_pose_rotation(B.RIFLE, shown_rot)

	# Arms: right hand on the grip, left hand under the fore-end (dead: hanging down).
	var rifle_xf := Transform3D(Basis(shown_rot), shown_pos)
	var grip: Vector3 = rifle_xf * Vector3(0.0, -0.05, 0.12)
	var fore_end: Vector3 = rifle_xf * Vector3(0.0, -0.03, -0.3)
	if officer:
		grip = rifle_xf * Vector3(0.0, -0.035, 0.035)
		# Left hand: free (a little forward), or the whistle at his mouth.
		fore_end = Vector3(-0.2, 0.05, -0.12) if not prone else rifle_xf * Vector3(-0.08, -0.06, 0.15)
		if _whistle > 0.0 and not dead:
			fore_end = SoldierMesh.BONE_REST[B.HEAD] + Vector3(-0.02, 0.12, -0.13)
	elif kind == EnemyData.Kind.MG_GUNNER:
		grip = rifle_xf * Vector3(0.0, -0.08, 0.1)
		# Lying behind the DP: left hand holds the butt; otherwise under the shroud.
		fore_end = rifle_xf * (Vector3(0.0, -0.06, 0.24) if prone else Vector3(0.0, -0.025, -0.2))
	if dead and not prone:
		grip = SoldierMesh.BONE_REST[B.UPPER_ARM_R] + Vector3(0.05, -0.55, 0.0)
		fore_end = SoldierMesh.BONE_REST[B.UPPER_ARM_L] + Vector3(-0.05, -0.55, 0.0)
	var hand_l: float = float(clip.get("hand_l", 0.0))
	if hand_l > 0.0 and not officer:
		# HR2: the left hand lets go of the rifle and drops to his side for a moment.
		fore_end = fore_end.lerp(SoldierMesh.BONE_REST[B.UPPER_ARM_L] + Vector3(-0.1, -0.5, -0.08), clampf(hand_l, 0.0, 1.0))
	var pole_r := Vector3(0.5, -1.0, 0.4)
	if throwing:
		grip = _throw_swing().hand # GR1: the throwing arm
		fore_end = rifle_xf * Vector3(0.0, -0.03, -0.08)
		pole_r = Vector3(0.8, -0.3, 0.6) # elbow out to the side and back
	_reach(B.UPPER_ARM_R, B.FOREARM_R, grip, pole_r)
	_reach(B.UPPER_ARM_L, B.FOREARM_L, fore_end, Vector3(-0.6, -1.0, 0.2))
	_last_grip = grip
	_last_fore_end = fore_end


# ------------------------------------------------------------------ HR3: the fall
## One frame of the fall: the whole body (tipped, moved, turned, laid on the slope), the bones,
## the hands, the rifle on its own way to the snow; the thud and the blood when he lands.
func _pose_death() -> void:
	if not death_started:
		if not has_death_info and _dead_time < DEATH_INFO_WAIT:
			return # (another computer: the host's message is on its way – hold still a moment)
		_start_death()
	var clip: Dictionary = _death
	var t: float = minf(death_time, clip.length)
	var pose: Dictionary = SoldierClips.sample_death(clip, t, _death_start)
	var settle: float = smoothstep(0.0, clip.contact, t) # 0 → 1 by the time he lands
	# HR4: one small bounce after he lands (0 → 1 → 0); the head and hands a moment behind.
	# (from the real time: the bounce may run on past the clip's end)
	var bounce: float = settle_bounce(death_time - clip.contact)
	var bounce_late: float = settle_bounce(death_time - clip.contact - 0.06)
	# The whole body: tipped round his feet, moved, turned to fall the right way, on the slope.
	var pitch: float = pose.get("pitch", 0.0)
	var root := Transform3D(Basis(Quaternion.IDENTITY.slerp(_death_slope, clampf(absf(pitch) / 1.4, 0.0, 1.0))), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, Vector3.UP * (float(pose.get("lift", 0.0)) + SETTLE_LIFT * bounce)) \
			* Transform3D(Basis(Vector3.UP, _death_twist * settle), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, pose.get("move", Vector3.ZERO)) \
			* Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.ZERO)
	transform = root
	# Bones.
	for bone in DEATH_BONES:
		var q: Quaternion = pose.get(bone, _death_start.get(bone, Quaternion.IDENTITY))
		if _death_vary.has(bone):
			q = q * Quaternion.from_euler((_death_vary[bone] as Vector3) * settle)
		if bone == B.HEAD and bounce_late > 0.0:
			q = q * _x(SETTLE_HEAD * bounce_late * signf(pitch)) # nods away from the ground, falls back
		_skeleton.set_bone_pose_rotation(bone, q)
	var hips_y: float = pose.get("hips", _death_start.hips)
	_skeleton.set_bone_pose_position(B.HIPS, Vector3(0, hips_y, 0))
	# The rifle: in his hands until it drops, then on its own path to the snow.
	var spine_xf: Transform3D = Transform3D(Basis(_skeleton.get_bone_pose_rotation(B.HIPS)), Vector3(0, hips_y, 0)) \
			* Transform3D(Basis(_skeleton.get_bone_pose_rotation(B.SPINE)), SoldierMesh.BONE_REST[B.SPINE])
	var hands_free: float = 0.0
	if t < clip.rifle_drop:
		_skeleton.set_bone_pose_position(B.RIFLE, _death_rifle_pos)
		_skeleton.set_bone_pose_rotation(B.RIFLE, _death_rifle_rot)
	else:
		var skel: Transform3D = _skeleton.global_transform
		if not _rifle_dropped:
			_rifle_dropped = true
			_rifle_from = skel * spine_xf * Transform3D(Basis(_death_rifle_rot), _death_rifle_pos)
			_rifle_to = _rifle_rest_place()
		var k: float = clampf((death_time - clip.rifle_drop) / RIFLE_FALL_TIME, 0.0, 1.0)
		var at: Vector3 = _rifle_from.origin.lerp(_rifle_to.origin, 1.0 - (1.0 - k) * (1.0 - k)) # sideways: quick, then slower
		at.y = lerpf(_rifle_from.origin.y, _rifle_to.origin.y, k * k) # down: falling, faster and faster
		var since_land: float = death_time - clip.rifle_drop - RIFLE_FALL_TIME
		if since_land > 0.0 and since_land < RIFLE_BOUNCE_TIME:
			at.y += RIFLE_BOUNCE * sin(PI * since_land / RIFLE_BOUNCE_TIME) # HR4: hops once off the snow
		var world := Transform3D(Basis(_rifle_from.basis.get_rotation_quaternion().slerp(_rifle_to.basis.get_rotation_quaternion(), k)), at)
		var local: Transform3D = spine_xf.affine_inverse() * (skel.affine_inverse() * world)
		_skeleton.set_bone_pose_position(B.RIFLE, local.origin)
		_skeleton.set_bone_pose_rotation(B.RIFLE, local.basis.get_rotation_quaternion())
		hands_free = smoothstep(clip.rifle_drop, clip.rifle_drop + 0.25, t)
	var hand_r: Vector3 = _death_start.hand_r
	var hand_l: Vector3 = _death_start.hand_l
	hand_r = hand_r.lerp(pose.get("hand_r", hand_r), hands_free)
	hand_l = hand_l.lerp(pose.get("hand_l", hand_l), hands_free)
	if bounce_late > 0.0:
		# HR4: the hands lift a little off the snow and drop back (lying on his back the ground is
		# behind him, +z in chest space; face down it is in front, −z).
		var up_from_ground := Vector3(0, 0, -signf(pitch) * SETTLE_HANDS * bounce_late)
		hand_r += up_from_ground
		hand_l += up_from_ground
	_reach(B.UPPER_ARM_R, B.FOREARM_R, hand_r, Vector3(0.5, -1.0, 0.4))
	_reach(B.UPPER_ARM_L, B.FOREARM_L, hand_l, Vector3(-0.6, -1.0, 0.2))
	if not death_contact and t >= clip.contact:
		death_contact = true
		_on_ground(spine_xf)


## HR3: the fall begins – which clip, turned which way, a snapshot of how he stands now.
func _start_death() -> void:
	death_started = true
	death_time = 0.0
	var h: int = absi(hash(str(_enemy.name)))
	var kind: int = death_kind
	var fall: float = death_fall_yaw
	if not has_death_info or kind == Enemy.Death.NONE:
		kind = Enemy.Death.STAGGER # the host's message never came: the same default on every computer
		fall = PI if h % 10 < 7 else 0.0
		death_kind = kind
		death_fall_yaw = fall
	var back: bool = cos(fall) < 0.0 or kind == Enemy.Death.SLUMP
	_death = SoldierClips.death_clip(kind, back)
	var has_back: bool = SoldierClips.deaths()[kind].has("back") and _death == SoldierClips.deaths()[kind].back
	var made_for: float = PI if has_back else 0.0 # the way the clip itself falls
	_death_twist = wrapf(made_for - fall, -PI, PI)
	_death_side = 1.0 if h % 2 == 0 else -1.0
	# How he stands now (bones, hips, hands, rifle) – the fall starts from here.
	_death_start = {"hips": _skeleton.get_bone_pose_position(B.HIPS).y, "hand_r": _last_grip, "hand_l": _last_fore_end}
	for bone in DEATH_BONES:
		_death_start[bone] = _skeleton.get_bone_pose_rotation(bone)
	_death_rifle_pos = _skeleton.get_bone_pose_position(B.RIFLE)
	_death_rifle_rot = _skeleton.get_bone_pose_rotation(B.RIFLE)
	# A little different for every soldier, so the bodies don't all lie alike.
	var r := RandomNumberGenerator.new()
	r.seed = h
	_death_vary = {B.HEAD: Vector3(0, r.randf_range(-0.35, 0.35), 0), B.SPINE: Vector3(0, r.randf_range(-0.15, 0.15), 0),
		B.THIGH_L: Vector3(r.randf_range(-0.15, 0.2), 0, r.randf_range(-0.08, 0.08)),
		B.THIGH_R: Vector3(r.randf_range(-0.15, 0.25), 0, r.randf_range(-0.08, 0.08))}
	# The ground where his body will lie: lie along its slope (one ray down).
	_death_slope = Quaternion.IDENTITY
	var middle: Vector3 = _final_local(Vector3(0, 0, 0.9 if has_back else -0.9))
	var hit: Dictionary = _ground_below(_enemy.global_transform * middle)
	if not hit.is_empty() and absf((hit.position as Vector3).y - _enemy.global_position.y) < 0.6:
		var n: Vector3 = (_enemy.global_transform.basis.inverse() * (hit.normal as Vector3)).normalized()
		if n.angle_to(Vector3.UP) < deg_to_rad(30.0):
			_death_slope = Quaternion(Vector3.UP, n)
	_rifle_dropped = false
	death_contact = false


## HR3: a point given in the clip's own frame (after its last "move") in his (the Enemy's) space.
func _final_local(p: Vector3) -> Vector3:
	var move: Vector3 = Vector3.ZERO
	var tracks: Dictionary = _death.tracks
	if tracks.has("move"):
		move = tracks.move[tracks.move.size() - 1][1]
	return Basis(Vector3.UP, _death_twist) * (move + p)


func _ground_below(point: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var from: Vector3 = point + Vector3.UP * 1.2
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1) # 1 = the world layer
	return get_world_3d().direct_space_state.intersect_ray(q)


## HR3: where the rifle comes to rest: in the snow beside him, flat on its side, roughly along him.
func _rifle_rest_place() -> Transform3D:
	var back: bool = _death.has("tracks") and _death.tracks.has("pitch") and float(_death.tracks.pitch[_death.tracks.pitch.size() - 1][1]) > 0.0
	var local: Vector3 = _final_local(Vector3(0.45 * _death_side, 0.0, 0.7 if back else -0.7))
	var world: Vector3 = _enemy.global_transform * local
	var hit: Dictionary = _ground_below(world)
	world.y = ((hit.position as Vector3).y if not hit.is_empty() else _enemy.global_position.y) + 0.03
	var yaw: float = _enemy.global_rotation.y + _death_twist + 0.5 * _death_side
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI / 2.0 * _death_side), world)


## HR3: he has hit the ground – the thud, and a blood stain spreading under his chest.
func _on_ground(spine_xf: Transform3D) -> void:
	var near: bool = _is_near_camera()
	if near and not _step_sounds.is_empty():
		_footsteps.stream = _step_sounds[0]
		_footsteps.pitch_scale = 0.55
		_footsteps.volume_db = -2.0
		_footsteps.play()
	var stain: bool = death_kind != Enemy.Death.SLUMP and has_death_info and _death_cause_bleeds()
	if not stain and not near:
		return
	var effects := get_tree().get_first_node_in_group("impact_effects") as ImpactEffects
	var skel: Transform3D = _skeleton.global_transform
	var chest: Vector3 = skel * (spine_xf * Vector3(0, 0.2, 0))
	var hit: Dictionary = _ground_below(chest) # (one ray: the stain and the puffs use it)
	if effects == null or hit.is_empty():
		return
	if stain:
		effects.spawn_stain(hit.position, hit.normal)
	if near:
		# HR4: snow powder bursts up where he hits the ground (the bullet-hit snow spray): chest and
		# hips; a hard landing (blast, running) also at the knees; sitting down only at the hips.
		var ground_y: float = (hit.position as Vector3).y
		var hips: Vector3 = skel * Vector3(0, _skeleton.get_bone_pose_position(B.HIPS).y, 0)
		var points: Array[Vector3] = [hips]
		if death_kind != Enemy.Death.SLUMP:
			points.append(chest)
		if death_kind == Enemy.Death.BLAST or death_kind == Enemy.Death.RUN:
			points.append(skel * (_skeleton.get_bone_global_pose(B.SHIN_L).origin))
		for p in points:
			effects.spawn_landing_puff(Vector3(p.x, ground_y, p.z), hit.normal)
			landing_puffs += 1


## HR4: the settle bounce `s` seconds after he landed: 0 → 1 → 0 within SETTLE_TIME (0 outside).
static func settle_bounce(s: float) -> float:
	if s <= 0.0 or s >= SETTLE_TIME:
		return 0.0
	return sin(PI * s / SETTLE_TIME) * (1.0 - s / SETTLE_TIME)


## HR4: his last cry, if the owner has put "death…" recordings in assets/audio/recorded/ (a
## random one, a slightly different pitch each time; silence without them). Only near the camera.
func _play_death_voice() -> void:
	var cry: AudioStream = RecordedSounds.pick("death")
	if cry == null or not _is_near_camera() or is_body:
		return
	if _voice == null:
		_voice = AudioStreamPlayer3D.new()
		_voice.name = "DeathVoice"
		_voice.bus = &"SFX"
		_voice.unit_size = 4.0
		add_child(_voice)
	_voice.position = Vector3(0, 1.5, 0)
	_voice.stream = cry
	_voice.pitch_scale = _rng.randf_range(0.92, 1.08)
	_voice.play()


func _death_cause_bleeds() -> bool:
	return Enemy.causes_bleeding(death_cause)


## HR2: the wound reaction's pose now, ready to lay on top: bones and the rifle as Quaternions,
## "hips" / "hand_l" as numbers, "rifle_pos" as a Vector3. Empty when no reaction plays.
## BODY, BLAST and LOW are made for a shot from the front: the upper body's tilt is turned round
## to point away from the real shot, and their twist is made for a shot from his right.
func _clip_pose() -> Dictionary:
	if clip_kind == 0:
		return {}
	var raw: Dictionary = SoldierClips.sample(clip_kind, clip_time, _clip_mirror, _clip_size)
	var aimed: bool = clip_kind == Enemy.Reaction.BODY or clip_kind == Enemy.Reaction.BLAST or clip_kind == Enemy.Reaction.LOW \
			or clip_kind == Enemy.Reaction.BLOW
	var side: float = sin(_clip_yaw) # 1 = from his right, -1 = left, 0 = front or back
	var turn := Quaternion(Vector3.UP, -_clip_yaw)
	var out: Dictionary = {}
	for key in raw:
		var v: Variant = raw[key]
		if key is int:
			var e: Vector3 = v
			if aimed:
				e.y *= side
			var q: Quaternion = Quaternion.from_euler(e)
			if aimed and (key == B.SPINE or key == B.HEAD):
				q = turn * q * turn.inverse() # tip away from where the shot came from
			out[key] = q
		elif key == "rifle":
			var r: Vector3 = v
			if aimed:
				r.y *= side
			out[key] = Quaternion.from_euler(r)
		else:
			out[key] = v
	return out


## GR1: the throwing arm at this moment of the throw: {hand: chest-space point, lean: radians}.
## Arm back and up behind the head → fast swing over the shoulder (the grenade leaves the hand
## at `grenade_release_at`) → follow through down in front of him.
func _throw_swing() -> Dictionary:
	var release: float = _enemy.data.grenade_release_at if _enemy and _enemy.data else 0.62
	var windup: float = _enemy.data.grenade_windup if _enemy and _enemy.data else 1.0
	var back := Vector3(0.3, 0.72, 0.34)   # cocked: hand high behind the shoulder
	var front := Vector3(0.18, 0.78, -0.4) # let go: arm up and forward
	var down := Vector3(0.12, 0.12, -0.38) # follow-through
	var cock_end: float = release * 0.7
	if _throw_t < cock_end:
		var k: float = smoothstep(0.0, 1.0, _throw_t / cock_end)
		return {"hand": Vector3(0.2, 0.25, -0.15).lerp(back, k), "lean": lerpf(0.0, -0.18, k)}
	if _throw_t < release:
		var k: float = (_throw_t - cock_end) / (release - cock_end)
		return {"hand": back.lerp(front, k * k), "lean": lerpf(-0.18, 0.3, k)}
	var k: float = smoothstep(0.0, 1.0, (_throw_t - release) / maxf(windup - release, 0.01))
	return {"hand": front.lerp(down, k), "lean": lerpf(0.3, 0.1, k)}


## GR1: the grenade in his right hand – shown from the start of the throw until it leaves the hand.
func _update_hand_grenade(throwing: bool) -> void:
	var release: float = _enemy.data.grenade_release_at if _enemy and _enemy.data else 0.62
	var show: bool = throwing and _throw_t < release
	if show and _hand_grenade == null:
		var attach := BoneAttachment3D.new()
		attach.name = "HandAttach"
		_skeleton.add_child(attach)
		attach.bone_name = SoldierMesh.BONE_NAMES[B.FOREARM_R]
		_hand_grenade = GrenadeManager.make_grenade(true)
		_hand_grenade.position = Vector3(0.0, -SoldierMesh.ARM_LOWER + 0.03, -0.02)
		attach.add_child(_hand_grenade)
	if _hand_grenade:
		_hand_grenade.visible = show


## Two-bone arm (shared with the Finns' PlayerBody: SoldierMesh.reach).
func _reach(upper: int, fore: int, target: Vector3, pole: Vector3) -> void:
	SoldierMesh.reach(_skeleton, upper, fore, target, pole)


const PRONE_HIPS_Y: float = 0.2
const CROUCH_HIPS_Y: float = 0.6 ## EC1: hip height while crouching (standing 0.95, kneeling 0.53).
const CROUCH_THIGH: float = 1.1 ## EC1: thighs forward (radians)...
const CROUCH_SHIN: float = -1.8 ## ...shins folded back.
const CROUCH_LEAN: float = 0.55 ## EC1: upper body forward (radians).
const PRONE_HIPS_PITCH: float = -1.45 ## Whole body tipped forward (radians).
const PRONE_CHEST_UP: float = 0.3 ## Chest lifted off the snow (radians).


func _x(angle: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, angle)


## Small white puffs in front of the mouth (frost). Also used by the player.
static func make_breath_emitter() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Breath"
	p.emitting = false
	p.one_shot = true
	p.amount = 4
	p.lifetime = 1.2
	p.explosiveness = 1.0 # Q1 (see ArtilleryBarrage._burst)
	p.local_coords = false
	p.direction = Vector3(0, -0.1, -1)
	p.spread = 25.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.5
	p.damping_min = 0.3
	p.damping_max = 0.5
	p.gravity = Vector3(0.15, 0.12, 0.05)
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.95, 0.97, 1.0, 0.12)) # a faint white puff, nothing more
	fade.set_color(1, Color(0.95, 0.97, 1.0, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = ImpactEffects.make_soft_texture()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ImpactEffects.web_fallback(p)
	return p
