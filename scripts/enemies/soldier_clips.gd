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
## HR2 reactions (Enemy.Reaction). BODY, BLAST, LOW and BLOW (MC1) are made for a shot from straight in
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
	# MC1 rifle-butt blow: the head snaps back and aside, the chest follows, the rifle is knocked
	# off aim and the left hand lets go; he staggers back on soft knees, then recovers.
	6: {"length": 0.8, "keys": [
		[0.0, {}],
		[0.06, {B.SPINE: Vector3(0.38, -0.35, 0.14), B.HEAD: Vector3(0.55, -0.6, 0.35), "hips": -0.02,
				"rifle": Vector3(0.4, -0.45, 0.0), "rifle_pos": Vector3(0.0, 0.05, 0.1), "hand_l": 0.6}],
		[0.3, {B.SPINE: Vector3(0.28, -0.3, 0.12), B.HEAD: Vector3(0.2, -0.45, 0.25), "hips": -0.1,
				B.THIGH_L: Vector3(0.25, 0, 0), B.SHIN_L: Vector3(-0.45, 0, 0),
				B.THIGH_R: Vector3(0.15, 0, 0), B.SHIN_R: Vector3(-0.3, 0, 0),
				"rifle": Vector3(-0.3, -0.4, 0.0), "rifle_pos": Vector3(0.0, -0.08, 0.06), "hand_l": 0.9}],
		[0.55, {B.SPINE: Vector3(0.1, -0.1, 0.04), B.HEAD: Vector3(0.05, -0.12, 0.06), "hips": -0.05,
				B.THIGH_L: Vector3(0.1, 0, 0), B.SHIN_L: Vector3(-0.2, 0, 0), "rifle": Vector3(-0.1, 0, 0), "hand_l": 0.3}],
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


# ------------------------------------------------------------------ HR3: deaths
## The falls (Enemy.Death). Unlike the reactions these are WHOLE poses, not changes: every key
## says where things ARE. The first key (time 0) is always "how he stood when he was hit" – the
## SoldierVisual takes a snapshot – so the fall starts from running, aiming, kneeling… alike.
## A key may hold:
##   a bone              → Vector3 turns (radians, as above)
##   "hips"              → hip height (metres; standing 0.95)
##   "hand_r", "hand_l"  → where the hands are (chest space; only after the rifle has dropped –
##                          before that they stay on the rifle)
##   "pitch"             → the whole body tipped round his feet (radians; + = backwards, onto
##                          his back; − = forwards, face down)
##   "move"              → the whole body moved (metres, his own frame: −z = forwards)
##   "lift"              → the whole body lifted (metres; thrown by a blast, or so he lies ON
##                          the snow, not in it)
## A value a key leaves out is held from the key before (or blended on to the next key that has it).
## Each clip also has "length", "contact" (the moment he hits the ground: thud, blood stain) and
## "rifle_drop" (the rifle leaves his hands). A death has a "front" clip (falls forwards) and
## maybe a "back" one (falls on his back); sideways falls are these, turned (SoldierVisual).

## Lying on his back: one knee up, arms flung out, head to one side.
static func _lie_back() -> Dictionary:
	return {"pitch": 1.5, "lift": 0.05, "hips": 0.95, B.SPINE: Vector3(0.05, 0, 0), B.HEAD: Vector3(0.15, 0.55, 0),
		B.THIGH_L: Vector3(0.05, 0, 0.08), B.SHIN_L: Vector3(-0.05, 0, 0),
		B.THIGH_R: Vector3(0.55, 0, -0.1), B.SHIN_R: Vector3(-0.95, 0, 0),
		B.FOOT_L: Vector3(-0.35, 0, 0), B.FOOT_R: Vector3(-0.2, 0, 0),
		"hand_r": Vector3(0.74, 0.3, 0.1), "hand_l": Vector3(-0.42, -0.1, 0.14)} # (+z = down into the snow)


## Face down: head turned to one side, one arm up by the head, the other along the body.
static func _lie_front() -> Dictionary:
	return {"pitch": -1.5, "lift": 0.12, "hips": 0.95, B.SPINE: Vector3(-0.05, 0, 0), B.HEAD: Vector3(-0.1, 0.8, 0),
		B.THIGH_L: Vector3(-0.05, 0, 0.1), B.SHIN_L: Vector3(-0.35, 0, 0),
		B.THIGH_R: Vector3(0.15, 0, -0.08), B.SHIN_R: Vector3(-0.1, 0, 0),
		B.FOOT_L: Vector3(-0.8, 0, 0), B.FOOT_R: Vector3(-0.8, 0, 0),
		"hand_r": Vector3(0.42, 0.55, -0.3), "hand_l": Vector3(-0.3, -0.35, -0.12)}


static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate()
	out.merge(b, true)
	return out


static func _clip(length: float, contact: float, rifle_drop: float, keys: Array) -> Dictionary:
	return {"length": length, "contact": contact, "rifle_drop": rifle_drop, "keys": keys}


static var _deaths: Dictionary = {}


## All the falls: {Enemy.Death: {"front": clip, "back": clip (or missing)}}.
static func deaths() -> Dictionary:
	if not _deaths.is_empty():
		return _deaths
	var D := Enemy.Death
	var hands_head: Dictionary = {"hand_r": SoldierMesh.BONE_REST[B.HEAD] + Vector3(0.14, 0.08, -0.08),
		"hand_l": SoldierMesh.BONE_REST[B.HEAD] + Vector3(-0.14, 0.08, -0.08)}
	_deaths = {
		# Body: staggers 1–2 steps away from the shot, knees give, falls away (back or front).
		D.STAGGER: {
			"back": _clip(1.2, 0.95, 0.3, [
				[0.25, {"pitch": 0.12, "move": Vector3(0, 0, 0.28), "hips": 0.92, B.SPINE: Vector3(0.35, 0, 0),
					B.HEAD: Vector3(0.25, 0, 0), B.THIGH_L: Vector3(-0.35, 0, 0), B.SHIN_L: Vector3(-0.3, 0, 0),
					B.THIGH_R: Vector3(0.2, 0, 0), B.SHIN_R: Vector3(-0.15, 0, 0)}],
				[0.5, {"pitch": 0.22, "move": Vector3(0, 0, 0.55), "hips": 0.8, B.SPINE: Vector3(0.2, 0, 0),
					B.THIGH_L: Vector3(0.35, 0, 0), B.SHIN_L: Vector3(-0.9, 0, 0),
					B.THIGH_R: Vector3(0.15, 0, 0), B.SHIN_R: Vector3(-0.6, 0, 0),
					"hand_r": Vector3(0.45, -0.1, -0.1), "hand_l": Vector3(-0.4, -0.05, -0.2)}],
				[0.75, {"pitch": 0.85, "move": Vector3(0, 0, 0.72), "hips": 0.82, "lift": 0.05,
					"hand_r": Vector3(0.6, 0.2, -0.05), "hand_l": Vector3(-0.5, 0.15, -0.2)}],
				[0.95, _with(_lie_back(), {"move": Vector3(0, 0, 0.78), "pitch": 1.56, "lift": 0.03})],
				[1.2, _with(_lie_back(), {"move": Vector3(0, 0, 0.78)})],
			]),
			"front": _clip(1.2, 0.95, 0.3, [
				[0.25, {"pitch": -0.12, "move": Vector3(0, 0, -0.3), "hips": 0.92, B.SPINE: Vector3(-0.4, 0, 0),
					B.HEAD: Vector3(0.1, 0, 0), B.THIGH_L: Vector3(0.45, 0, 0), B.SHIN_L: Vector3(-0.35, 0, 0),
					B.THIGH_R: Vector3(-0.2, 0, 0), B.SHIN_R: Vector3(-0.3, 0, 0)}],
				[0.5, {"pitch": -0.25, "move": Vector3(0, 0, -0.6), "hips": 0.78, B.SPINE: Vector3(-0.45, 0, 0),
					B.THIGH_L: Vector3(0.5, 0, 0), B.SHIN_L: Vector3(-1.0, 0, 0),
					B.THIGH_R: Vector3(0.3, 0, 0), B.SHIN_R: Vector3(-0.8, 0, 0),
					"hand_r": Vector3(0.3, -0.2, -0.35), "hand_l": Vector3(-0.3, -0.2, -0.35)}],
				[0.75, {"pitch": -0.85, "move": Vector3(0, 0, -0.75), "hips": 0.85, "lift": 0.05,
					"hand_r": Vector3(0.3, 0.2, -0.5), "hand_l": Vector3(-0.3, 0.1, -0.5)}],
				[0.95, _with(_lie_front(), {"move": Vector3(0, 0, -0.8), "pitch": -1.56, "lift": 0.08})],
				[1.2, _with(_lie_front(), {"move": Vector3(0, 0, -0.8)})],
			]),
		},
		# Head: drops at once – knees fold straight down, then tips forward (or sideways, turned).
		D.CRUMPLE: {
			"front": _clip(0.9, 0.7, 0.08, [
				[0.15, {"hips": 0.6, B.THIGH_L: Vector3(1.2, 0, 0), B.SHIN_L: Vector3(-1.9, 0, 0),
					B.THIGH_R: Vector3(1.1, 0, 0), B.SHIN_R: Vector3(-1.8, 0, 0), B.SPINE: Vector3(-0.3, 0, 0),
					B.HEAD: Vector3(0.6, 0, 0), "hand_r": Vector3(0.3, -0.45, -0.1), "hand_l": Vector3(-0.3, -0.45, -0.1)}],
				[0.35, {"hips": 0.45, "pitch": -0.25, B.THIGH_L: Vector3(1.5, 0, 0), B.SHIN_L: Vector3(-2.2, 0, 0),
					B.THIGH_R: Vector3(1.45, 0, 0), B.SHIN_R: Vector3(-2.1, 0, 0), B.SPINE: Vector3(-0.5, 0, 0)}],
				[0.7, _with(_lie_front(), {"move": Vector3(0, 0, -0.35), "pitch": -1.56, "lift": 0.08,
					B.THIGH_L: Vector3(0.3, 0, 0.1), B.SHIN_L: Vector3(-0.9, 0, 0), B.THIGH_R: Vector3(0.2, 0, 0),
					B.SHIN_R: Vector3(-0.6, 0, 0), "hand_r": Vector3(0.25, -0.3, -0.2)})],
				[0.9, _with(_lie_front(), {"move": Vector3(0, 0, -0.35), B.THIGH_L: Vector3(0.3, 0, 0.1),
					B.SHIN_L: Vector3(-0.9, 0, 0), B.THIGH_R: Vector3(0.2, 0, 0), B.SHIN_R: Vector3(-0.6, 0, 0),
					"hand_r": Vector3(0.25, -0.3, -0.2)})],
			]),
		},
		# Legs: the left knee gives, he goes down onto it, then falls forward over it.
		D.KNEE: {
			"front": _clip(1.1, 0.85, 0.3, [
				[0.2, {"hips": 0.55, B.THIGH_L: Vector3(-0.1, 0, 0), B.SHIN_L: Vector3(-1.45, 0, 0),
					B.THIGH_R: Vector3(1.2, 0, 0), B.SHIN_R: Vector3(-1.3, 0, 0), B.SPINE: Vector3(-0.3, 0, -0.15),
					B.HEAD: Vector3(0.3, 0, 0)}],
				[0.5, {"hips": 0.5, "pitch": -0.25, B.SPINE: Vector3(-0.55, 0, -0.1),
					"hand_r": Vector3(0.3, -0.35, -0.35), "hand_l": Vector3(-0.3, -0.35, -0.35)}],
				[0.85, _with(_lie_front(), {"move": Vector3(0, 0, -0.3), "pitch": -1.56, "lift": 0.08,
					B.THIGH_R: Vector3(0.5, 0, -0.1), B.SHIN_R: Vector3(-0.9, 0, 0)})],
				[1.1, _with(_lie_front(), {"move": Vector3(0, 0, -0.3), B.THIGH_R: Vector3(0.5, 0, -0.1),
					B.SHIN_R: Vector3(-0.9, 0, 0)})],
			]),
		},
		# Running: carried on, pitches face-first (hands out), slides a little in the snow.
		D.RUN: {
			"front": _clip(0.9, 0.45, 0.1, [
				[0.15, {"pitch": -0.45, "move": Vector3(0, 0, -0.55), B.SPINE: Vector3(-0.4, 0, 0),
					B.HEAD: Vector3(0.3, 0, 0), B.THIGH_L: Vector3(0.6, 0, 0), B.SHIN_L: Vector3(-0.6, 0, 0),
					B.THIGH_R: Vector3(-0.5, 0, 0), B.SHIN_R: Vector3(-0.8, 0, 0)}],
				[0.45, _with(_lie_front(), {"move": Vector3(0, 0, -1.25), "pitch": -1.56, "lift": 0.08,
					B.SHIN_R: Vector3(-0.7, 0, 0), "hand_r": Vector3(0.3, 0.45, -0.45), "hand_l": Vector3(-0.3, 0.4, -0.45)})],
				[0.9, _with(_lie_front(), {"move": Vector3(0, 0, -1.7), "hand_r": Vector3(0.38, 0.55, -0.35),
					"hand_l": Vector3(-0.35, 0.45, -0.35)})],
			]),
		},
		# Was kneeling: slumps forward (or sideways, turned), legs stay bent.
		D.KNEEL: {
			"front": _clip(0.8, 0.6, 0.15, [
				[0.2, {"hips": 0.5, B.SPINE: Vector3(-0.55, 0, 0), B.HEAD: Vector3(0.45, 0, 0)}],
				[0.6, _with(_lie_front(), {"move": Vector3(0, 0, -0.2), "pitch": -1.5, "lift": 0.08,
					B.THIGH_L: Vector3(0.7, 0, 0.1), B.SHIN_L: Vector3(-1.3, 0, 0),
					B.THIGH_R: Vector3(-0.1, 0, 0), B.SHIN_R: Vector3(-0.7, 0, 0)})],
				[0.8, _with(_lie_front(), {"move": Vector3(0, 0, -0.2),
					B.THIGH_L: Vector3(0.7, 0, 0.1), B.SHIN_L: Vector3(-1.3, 0, 0),
					B.THIGH_R: Vector3(-0.1, 0, 0), B.SHIN_R: Vector3(-0.7, 0, 0)})],
			]),
		},
		# Fire: drops the rifle, hands to his head, staggers, goes to his knees, collapses curled up.
		D.FIRE: {
			"front": _clip(1.4, 1.2, 0.05, [
				[0.3, _with(hands_head, {"move": Vector3(0, 0, -0.2), "hips": 0.9, B.SPINE: Vector3(-0.25, 0.2, 0),
					B.HEAD: Vector3(0.35, 0, 0), B.THIGH_L: Vector3(0.4, 0, 0), B.SHIN_L: Vector3(-0.3, 0, 0),
					B.THIGH_R: Vector3(-0.2, 0, 0), B.SHIN_R: Vector3(-0.3, 0, 0)})],
				[0.6, _with(hands_head, {"move": Vector3(0, 0, -0.4), "hips": 0.85, B.SPINE: Vector3(0.15, -0.2, 0),
					B.HEAD: Vector3(-0.2, 0, 0), B.THIGH_L: Vector3(-0.2, 0, 0), B.SHIN_L: Vector3(-0.4, 0, 0),
					B.THIGH_R: Vector3(0.4, 0, 0), B.SHIN_R: Vector3(-0.3, 0, 0)})],
				[0.9, _with(hands_head, {"move": Vector3(0, 0, -0.45), "hips": 0.5, B.SPINE: Vector3(-0.45, 0, 0),
					B.HEAD: Vector3(0.4, 0, 0), B.THIGH_L: Vector3(1.4, 0, 0), B.SHIN_L: Vector3(-2.0, 0, 0),
					B.THIGH_R: Vector3(1.3, 0, 0), B.SHIN_R: Vector3(-1.9, 0, 0)})],
				[1.2, _with(hands_head, {"move": Vector3(0, 0, -0.6), "pitch": -1.45, "lift": 0.1, "hips": 0.85,
					B.SPINE: Vector3(-0.35, 0, 0), B.HEAD: Vector3(0.3, 0.6, 0), B.THIGH_L: Vector3(0.9, 0, 0.1),
					B.SHIN_L: Vector3(-1.4, 0, 0), B.THIGH_R: Vector3(0.7, 0, 0), B.SHIN_R: Vector3(-1.2, 0, 0),
					B.FOOT_L: Vector3(-0.6, 0, 0), B.FOOT_R: Vector3(-0.6, 0, 0)})],
				[1.4, {"lift": 0.12}],
			]),
		},
		# Blast: thrown off his feet away from the burst, arms flung, lands flat.
		D.BLAST: {
			"back": _clip(0.7, 0.5, 0.02, [
				[0.12, {"pitch": 0.5, "move": Vector3(0, 0, 0.4), "lift": 0.3, B.SPINE: Vector3(0.4, 0, 0),
					B.HEAD: Vector3(0.35, 0, 0), B.THIGH_L: Vector3(0.5, 0, 0), B.SHIN_L: Vector3(-0.6, 0, 0),
					B.THIGH_R: Vector3(0.35, 0, 0), B.SHIN_R: Vector3(-0.5, 0, 0),
					"hand_r": Vector3(0.5, 0.45, 0.1), "hand_l": Vector3(-0.5, 0.45, 0.1)}],
				[0.35, {"pitch": 1.3, "move": Vector3(0, 0, 1.0), "lift": 0.25}],
				[0.5, _with(_lie_back(), {"move": Vector3(0, 0, 1.1), "pitch": 1.56, "lift": 0.03})],
				[0.7, _with(_lie_back(), {"move": Vector3(0, 0, 1.15)})],
			]),
			"front": _clip(0.7, 0.5, 0.02, [
				[0.12, {"pitch": -0.5, "move": Vector3(0, 0, -0.4), "lift": 0.3, B.SPINE: Vector3(-0.4, 0, 0),
					B.HEAD: Vector3(0.2, 0, 0), B.THIGH_L: Vector3(-0.3, 0, 0), B.SHIN_L: Vector3(-0.6, 0, 0),
					B.THIGH_R: Vector3(0.2, 0, 0), B.SHIN_R: Vector3(-0.5, 0, 0),
					"hand_r": Vector3(0.45, 0.4, -0.2), "hand_l": Vector3(-0.45, 0.4, -0.2)}],
				[0.35, {"pitch": -1.3, "move": Vector3(0, 0, -1.0), "lift": 0.25}],
				[0.5, _with(_lie_front(), {"move": Vector3(0, 0, -1.1), "pitch": -1.56, "lift": 0.08})],
				[0.7, _with(_lie_front(), {"move": Vector3(0, 0, -1.15)})],
			]),
		},
		# No room to fall: sinks down, sits with his back to the wall (+z = behind him), head down.
		D.SLUMP: {
			"back": _clip(1.0, 0.7, 0.1, [
				[0.3, {"hips": 0.62, B.SPINE: Vector3(0.2, 0, 0), B.HEAD: Vector3(-0.2, 0, 0),
					B.THIGH_L: Vector3(0.9, 0, 0), B.SHIN_L: Vector3(-1.5, 0, 0),
					B.THIGH_R: Vector3(0.85, 0, 0), B.SHIN_R: Vector3(-1.4, 0, 0),
					"hand_r": Vector3(0.3, -0.4, -0.15), "hand_l": Vector3(-0.3, -0.4, -0.15)}],
				[0.7, {"hips": 0.2, "move": Vector3(0, 0, 0.15), B.SPINE: Vector3(0.35, 0, 0), B.HEAD: Vector3(-0.55, 0.2, 0),
					B.THIGH_L: Vector3(1.45, 0, 0.1), B.SHIN_L: Vector3(-0.35, 0, 0),
					B.THIGH_R: Vector3(1.3, 0, -0.15), B.SHIN_R: Vector3(-0.7, 0, 0),
					B.FOOT_L: Vector3(0.2, 0, 0), B.FOOT_R: Vector3(0.1, 0, 0),
					"hand_r": Vector3(0.28, -0.45, -0.3), "hand_l": Vector3(-0.35, -0.5, -0.05)}],
				[1.0, {"hips": 0.18, B.HEAD: Vector3(-0.65, 0.25, 0)}],
			]),
		},
	}
	for kind in _deaths:
		for variant in _deaths[kind]:
			_build_tracks(_deaths[kind][variant])
	return _deaths


## Per value, its own list of [time, value] (from the keys that set it) – so a value one key
## leaves out is blended from the last key that had it to the next one.
static func _build_tracks(clip: Dictionary) -> void:
	var tracks: Dictionary = {}
	for key in clip.keys:
		for name in key[1]:
			if not tracks.has(name):
				tracks[name] = []
			var v: Variant = key[1][name]
			if name is int:
				v = Quaternion.from_euler(v)
			tracks[name].append([key[0], v])
	clip["tracks"] = tracks


## HR3: the clip for death `kind` falling forwards (`back` false) or on his back. Falls back to
## the other one if that kind has only one. Empty for PRONE / NONE.
static func death_clip(kind: int, back: bool) -> Dictionary:
	var d: Dictionary = deaths().get(kind, {})
	if d.is_empty():
		return {}
	if back and d.has("back"):
		return d.back
	return d.get("front", d.get("back", {}))


## HR3: the pose of `clip` at `t` seconds. `start` = the snapshot of how he stood (same names:
## bones as Quaternions, "hips", "hand_r", "hand_l"; "pitch" / "move" / "lift" start at 0).
## Returns the same names, every one blended smoothly key to key.
static func sample_death(clip: Dictionary, t: float, start: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var tracks: Dictionary = clip.tracks
	for name in tracks:
		var track: Array = tracks[name]
		var zero: Variant = start.get(name, _zero_of(track[0][1]))
		var prev_t: float = 0.0
		var prev_v: Variant = zero
		var value: Variant = track[track.size() - 1][1]
		for k in track:
			if t <= (k[0] as float):
				var f: float = smoothstep(0.0, 1.0, (t - prev_t) / maxf(k[0] - prev_t, 0.001))
				value = prev_v.slerp(k[1], f) if prev_v is Quaternion else lerp(prev_v, k[1], f)
				break
			prev_t = k[0]
			prev_v = k[1]
		out[name] = value
	return out


static func _zero_of(v: Variant) -> Variant:
	if v is Quaternion:
		return Quaternion.IDENTITY
	if v is Vector3:
		return Vector3.ZERO
	return 0.0
