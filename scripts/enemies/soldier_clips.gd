class_name SoldierClips
extends RefCounted
## HR2: short hand-made movements ("clips") for the Soviet soldier, as data. Each clip is a list
## of key poses with a time for each; SoldierVisual blends from one key to the next and lays the
## result ON TOP of his normal pose (so all values are changes, and every clip starts and ends at
## zero – he blends out of it back into whatever he is doing).
##
## A key pose can change:
##   a bone (SoldierMesh.Bone)   → Vector3(x, y, z): turns in radians round his right / up /
##                                 forward axis (x + = top of that bone tips back, like a hit
##                                 from the front pushes him)
##   "hips"                      → how much his hips go down (metres, negative = down)
##   "rifle"                     → Vector3: the rifle turned away from where he aimed (radians)
##   "rifle_pos"                 → Vector3: the rifle moved (metres, chest space)
##   "hand_l"                    → 0…1: the left hand lets go of the rifle and drops
##
## HR2 reactions (Enemy.Reaction). BODY, BLAST and LOW are made for a shot from straight in
## front; SoldierVisual turns the upper body's x / z changes round to point away from the real
## shot, and `y` (a twist) is made for a shot from his RIGHT (turned the other way from the left,
## none from the front). STUMBLE and LEGS are made for the LEFT side; mirrored = the right side.
## (HR3 adds the deaths here.)

const B := SoldierMesh.Bone

const REACTIONS: Dictionary = {
	# Standing / crouched, body or head: jerks away from the shot and twists, knees soften, rifle
	# knocked off aim; back up again.
	1: {"length": 0.5, "keys": [
		[0.0, {}],
		[0.07, {B.SPINE: Vector3(0.42, -0.3, 0.0), B.HEAD: Vector3(0.25, -0.1, 0.0), "hips": -0.03,
				"rifle": Vector3(0.25, -0.25, 0.0), "rifle_pos": Vector3(0.0, 0.04, 0.08)}],
		[0.2, {B.SPINE: Vector3(0.3, -0.35, 0.0), B.HEAD: Vector3(-0.05, -0.1, 0.0), "hips": -0.07,
				B.THIGH_L: Vector3(0.18, 0, 0), B.SHIN_L: Vector3(-0.35, 0, 0),
				B.THIGH_R: Vector3(0.12, 0, 0), B.SHIN_R: Vector3(-0.25, 0, 0),
				"rifle": Vector3(-0.2, -0.3, 0.0), "rifle_pos": Vector3(0.0, -0.06, 0.06), "hand_l": 0.3}],
		[0.5, {}],
	]},
	# Running: a stumbling step – pitches forward, the left hand lets go and drops, the left leg
	# shoots forward to catch him, he dips and comes back up.
	2: {"length": 0.6, "keys": [
		[0.0, {}],
		[0.1, {B.SPINE: Vector3(-0.35, 0.0, 0.1), B.HEAD: Vector3(0.25, 0, 0), "hips": -0.06,
				B.THIGH_L: Vector3(0.45, 0, 0), B.SHIN_L: Vector3(-0.3, 0, 0), B.THIGH_R: Vector3(-0.3, 0, 0),
				"rifle": Vector3(-0.3, 0.0, 0.1), "rifle_pos": Vector3(0.0, -0.08, 0.0), "hand_l": 1.0}],
		[0.28, {B.SPINE: Vector3(-0.55, 0.0, 0.15), B.HEAD: Vector3(0.4, 0, 0), "hips": -0.2,
				B.THIGH_L: Vector3(0.9, 0, 0), B.SHIN_L: Vector3(-0.9, 0, 0),
				B.THIGH_R: Vector3(-0.35, 0, 0), B.SHIN_R: Vector3(-0.7, 0, 0),
				"rifle": Vector3(-0.3, 0.0, 0.15), "rifle_pos": Vector3(0.0, -0.1, 0.02), "hand_l": 1.0}],
		[0.45, {B.SPINE: Vector3(-0.2, 0.0, 0.05), B.HEAD: Vector3(0.15, 0, 0), "hips": -0.06,
				B.THIGH_L: Vector3(0.3, 0, 0), B.SHIN_L: Vector3(-0.3, 0, 0),
				"rifle": Vector3(-0.2, 0, 0), "hand_l": 0.5}],
		[0.6, {}],
	]},
	# Legs: the left knee gives way – he drops nearly onto it (right foot forward), leans over the
	# hurt leg, rifle down; holds a moment, then pushes himself back up.
	3: {"length": 0.9, "keys": [
		[0.0, {}],
		[0.12, {B.THIGH_L: Vector3(0.25, 0, 0), B.SHIN_L: Vector3(-0.9, 0, 0), "hips": -0.18,
				B.SPINE: Vector3(-0.25, 0.0, -0.15), B.HEAD: Vector3(0.15, 0, 0),
				"rifle": Vector3(-0.2, 0.0, 0.0), "rifle_pos": Vector3(0.0, -0.06, 0.0)}],
		[0.35, {B.THIGH_L: Vector3(-0.1, 0, 0), B.SHIN_L: Vector3(-1.45, 0, 0),
				B.THIGH_R: Vector3(1.2, 0, 0), B.SHIN_R: Vector3(-1.3, 0, 0), "hips": -0.38,
				B.SPINE: Vector3(-0.35, 0.0, -0.2), B.HEAD: Vector3(0.35, 0, 0),
				"rifle": Vector3(-0.25, 0.0, 0.1), "rifle_pos": Vector3(0.0, -0.08, 0.02), "hand_l": 0.6}],
		[0.6, {B.THIGH_L: Vector3(-0.05, 0, 0), B.SHIN_L: Vector3(-1.35, 0, 0),
				B.THIGH_R: Vector3(1.1, 0, 0), B.SHIN_R: Vector3(-1.2, 0, 0), "hips": -0.35,
				B.SPINE: Vector3(-0.25, 0.0, -0.12), B.HEAD: Vector3(0.3, 0, 0),
				"rifle": Vector3(-0.2, 0.0, 0.05), "rifle_pos": Vector3(0.0, -0.06, 0.0), "hand_l": 0.3}],
		[0.9, {}],
	]},
	# Kneeling / lying / at the gun: slumps a little away from the shot, rights himself.
	4: {"length": 0.4, "keys": [
		[0.0, {}],
		[0.1, {B.SPINE: Vector3(0.3, -0.15, 0.0), B.HEAD: Vector3(0.3, 0, 0), "hips": -0.02,
				"rifle": Vector3(0.25, -0.2, 0.0), "rifle_pos": Vector3(0.0, 0.03, 0.05)}],
		[0.22, {B.SPINE: Vector3(0.2, -0.2, 0.0), B.HEAD: Vector3(0.1, 0, 0),
				"rifle": Vector3(-0.15, -0.15, 0.0)}],
		[0.4, {}],
	]},
	# Grenade blast: like the body hit but harder and longer – thrown back a step, knees give a lot.
	5: {"length": 0.8, "keys": [
		[0.0, {}],
		[0.08, {B.SPINE: Vector3(0.6, -0.25, 0.0), B.HEAD: Vector3(0.35, 0, 0), "hips": -0.06,
				"rifle": Vector3(0.5, -0.3, 0.0), "rifle_pos": Vector3(0.0, 0.06, 0.1), "hand_l": 0.5}],
		[0.3, {B.SPINE: Vector3(0.35, -0.3, 0.0), B.HEAD: Vector3(-0.1, 0, 0), "hips": -0.18,
				B.THIGH_L: Vector3(0.45, 0, 0), B.SHIN_L: Vector3(-0.8, 0, 0),
				B.THIGH_R: Vector3(0.3, 0, 0), B.SHIN_R: Vector3(-0.6, 0, 0),
				"rifle": Vector3(-0.35, -0.3, 0.0), "rifle_pos": Vector3(0.0, -0.1, 0.06), "hand_l": 1.0}],
		[0.55, {B.SPINE: Vector3(0.1, -0.1, 0.0), "hips": -0.08,
				B.THIGH_L: Vector3(0.2, 0, 0), B.SHIN_L: Vector3(-0.35, 0, 0),
				"rifle": Vector3(-0.15, 0, 0), "hand_l": 0.4}],
		[0.8, {}],
	]},
}

## The bones a clip may turn, and their mirror bone (left ↔ right).
const MIRROR_BONE: Dictionary = {
	B.THIGH_L: B.THIGH_R, B.THIGH_R: B.THIGH_L, B.SHIN_L: B.SHIN_R, B.SHIN_R: B.SHIN_L,
	B.FOOT_L: B.FOOT_R, B.FOOT_R: B.FOOT_L, B.UPPER_ARM_L: B.UPPER_ARM_R, B.UPPER_ARM_R: B.UPPER_ARM_L,
	B.FOREARM_L: B.FOREARM_R, B.FOREARM_R: B.FOREARM_L,
}


## The length of reaction `kind` (seconds; 0 = no clip).
static func reaction_length(kind: int) -> float:
	return (REACTIONS[kind].length as float) if REACTIONS.has(kind) else 0.0


## The pose of reaction `kind` at `t` seconds: a Dictionary like a key pose, blended smoothly
## between the two keys around `t` (missing values = 0). `mirrored`: left and right swapped.
## `size`: everything bigger / smaller (1 = as made).
static func sample(kind: int, t: float, mirrored: bool = false, size: float = 1.0) -> Dictionary:
	if not REACTIONS.has(kind):
		return {}
	var keys: Array = REACTIONS[kind].keys
	if t <= 0.0 or t >= (keys[keys.size() - 1][0] as float):
		return {}
	var i: int = 1
	while i < keys.size() - 1 and (keys[i][0] as float) < t:
		i += 1
	var t0: float = keys[i - 1][0]
	var t1: float = keys[i][0]
	var k: float = smoothstep(0.0, 1.0, (t - t0) / maxf(t1 - t0, 0.001))
	var a: Dictionary = keys[i - 1][1]
	var b: Dictionary = keys[i][1]
	var out: Dictionary = {}
	for key in a.keys() + b.keys():
		if out.has(key):
			continue
		var va: Variant = a.get(key, Vector3.ZERO if not (key is String and (key == "hips" or key == "hand_l")) else 0.0)
		var vb: Variant = b.get(key, Vector3.ZERO if not (key is String and (key == "hips" or key == "hand_l")) else 0.0)
		var v: Variant = lerp(va, vb, k)
		if key is String and key == "hand_l":
			out[key] = v # a share, not a size
		else:
			out[key] = v * size
	return _mirror(out) if mirrored else out


## Left and right swapped: the leg / arm bones change sides, and turns round the up and forward
## axes (and moves to the side) change sign.
static func _mirror(pose: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in pose:
		var v: Variant = pose[key]
		if v is Vector3:
			v = Vector3(v.x, -v.y, -v.z) if key is int or key == "rifle" else Vector3(-v.x, v.y, v.z)
		out[MIRROR_BONE.get(key, key)] = v
	return out
