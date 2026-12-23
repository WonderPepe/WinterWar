class_name SoldierMesh
extends RefCounted
## Builds the low-poly Soviet soldier (greatcoat, budenovka, boots, Mosin with bayonet) in code.
## G2 variants (EnemyData.Kind): the officer (peaked cap, belts, map case, TT pistol) and the
## machine-gunner (DP-27 with its flat pan magazine and bipod) – same skeleton, own mesh each.
##
## Everything is ONE mesh with a skeleton ("skinning"): each vertex belongs to a bone
## (hips, spine, head, arms, legs, rifle). Moving the bones moves the body parts, and the
## whole soldier is still a single draw call – important with 16 soldiers in a browser.
## The mesh is built once and shared by all soldiers.
##
## Vertex colour: RGB = colour of the part, A = cloth type for the shader
## (1 = greatcoat: gets the per-soldier tint and cloth grain, 0.5 = other cloth, 0 = skin/metal/wood).
## UV = the vertex position (x+z, y) at rest, so the cloth grain doesn't slide when he moves.

## SV1: the hands and feet got their own bones – added at the END so no old number changes.
enum Bone { HIPS, SPINE, HEAD, UPPER_ARM_L, FOREARM_L, UPPER_ARM_R, FOREARM_R, THIGH_L, SHIN_L, THIGH_R, SHIN_R, RIFLE,
		HAND_L, HAND_R, FOOT_L, FOOT_R }

const BONE_NAMES: Array[String] = ["Hips", "Spine", "Head", "UpperArmL", "ForearmL", "UpperArmR", "ForearmR",
		"ThighL", "ShinL", "ThighR", "ShinR", "Rifle", "HandL", "HandR", "FootL", "FootR"]
const BONE_PARENTS: Array[int] = [-1, 0, 1, 1, 3, 1, 5, 0, 7, 0, 9, 1, 4, 6, 8, 10]
## Bone positions relative to their parent bone, standing straight ("rest pose").
const BONE_REST: Array[Vector3] = [
	Vector3(0, 0.95, 0), Vector3(0, 0.05, 0), Vector3(0, 0.48, 0),
	Vector3(-0.21, 0.42, 0), Vector3(0, -0.29, 0), Vector3(0.21, 0.42, 0), Vector3(0, -0.29, 0),
	Vector3(-0.1, -0.03, 0), Vector3(0, -0.43, 0), Vector3(0.1, -0.03, 0), Vector3(0, -0.43, 0),
	Vector3(0.1, 0.15, -0.28),
	Vector3(0, -0.25, 0), Vector3(0, -0.25, 0), # wrists (SV1)
	Vector3(0, -0.39, 0), Vector3(0, -0.39, 0), # ankles, 0.1 m above the ground (SV1)
]
## SV1: how far a foot may bend at the ankle (radians): toes up / toes down.
const ANKLE_UP: float = 0.6
const ANKLE_DOWN: float = -0.9
const ARM_UPPER: float = 0.29
const ARM_LOWER: float = 0.31 # forearm + hand
const MUZZLE: Vector3 = Vector3(0, 0.02, -0.78) ## In rifle-bone space.
const MUZZLE_PISTOL: Vector3 = Vector3(0, 0.012, -0.12)
const MUZZLE_DP27: Vector3 = Vector3(0, 0.012, -0.82)

const COAT := Color(0.43, 0.4, 0.32, 1.0)
const COAT_DARK := Color(0.34, 0.32, 0.25, 1.0)
const TROUSERS := Color(0.3, 0.3, 0.24, 0.5)
const HAT := Color(0.35, 0.34, 0.28, 0.5)
const STAR := Color(0.7, 0.1, 0.08, 0.0)
const BELT := Color(0.22, 0.15, 0.09, 0.0)
const SKIN := Color(0.8, 0.62, 0.52, 0.0)
## SV1: the face. Alpha 0.15 tells soldier.gdshader to paint the face texture on it.
const FACE := Color(0.8, 0.62, 0.52, 0.15)
const BOOT := Color(0.1, 0.09, 0.08, 0.0)
const WOOD := Color(0.36, 0.22, 0.12, 0.0)
const METAL := Color(0.12, 0.12, 0.13, 0.0)
const SNOW := Color(0.9, 0.93, 0.98, 0.0)
const CAP := Color(0.36, 0.36, 0.27, 0.5)
const CAP_BAND := Color(0.5, 0.1, 0.13, 0.0)
const LEATHER := Color(0.3, 0.19, 0.11, 0.0)
const BRASS := Color(0.5, 0.42, 0.22, 0.0) ## SV2: belt buckle.
const COLLAR_TAB := Color(0.5, 0.07, 0.12, 0.0) ## SV2: crimson collar tabs (infantry).

static var _cached: Dictionary = {} # EnemyData.Kind -> ArrayMesh


## Where the shots come from, in rifle-bone space, for each kind of soldier.
static func muzzle_for(kind: int) -> Vector3:
	match kind:
		EnemyData.Kind.OFFICER:
			return MUZZLE_PISTOL
		EnemyData.Kind.MG_GUNNER:
			return MUZZLE_DP27
	return MUZZLE


## Global (skeleton-space) rest position of a bone.
static func rest_global(bone: int) -> Vector3:
	var p := Vector3.ZERO
	var b: int = bone
	while b >= 0:
		p += BONE_REST[b]
		b = BONE_PARENTS[b]
	return p


## Adds the bones to an empty Skeleton3D.
static func setup_skeleton(skeleton: Skeleton3D) -> void:
	skeleton.clear_bones()
	for i in BONE_NAMES.size():
		skeleton.add_bone(BONE_NAMES[i])
	for i in BONE_NAMES.size():
		skeleton.set_bone_parent(i, BONE_PARENTS[i])
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, BONE_REST[i]))
	skeleton.reset_bone_poses()


static func get_mesh(kind: int = 0) -> ArrayMesh:
	if not _cached.has(kind):
		_cached[kind] = _build(kind)
	return _cached[kind]


# ------------------------------------------------------------------ building
static var _st: SurfaceTool
static var _bone_fn: Callable # Vector3 -> [PackedInt32Array, PackedFloat32Array]
static var _color_fn: Callable # NET2b: (Vector3, Color) -> Color, see use_color_fn()


static func _build(kind: int = 0) -> ArrayMesh:
	var officer: bool = kind == EnemyData.Kind.OFFICER
	_st = SurfaceTool.new()
	_st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# --- Spine: chest, belt, pouches, collar, snow on the shoulders ---
	_use_bone(Bone.SPINE)
	# SV1b: an oval chest that rounds over into the shoulders (no more tent-shaped top).
	_lathe(CHEST, 10, COAT)
	_strip_on_lathe(CHEST, FRONT_EDGE_A, 0.012, COAT_DARK) # SV2: the coat's front edge
	_frustum(Vector3(0, 0.975, 0), Vector3(0, 1.04, 0), 0.188, 0.188, 10, BELT, 0.74)
	_box(Vector3(0, 1.007, -0.141), Vector3(0.05, 0.046, 0.01), BRASS) # SV2: belt buckle
	# SV2: the wide fold-down collar, with the crimson infantry tabs at its front ends.
	_lathe(COLLAR, 8, COAT_DARK)
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 0.05, 1.468, -0.112), Vector3(0.032, 0.026, 0.006), COLLAR_TAB, Vector3(-0.55, side * 0.45, side * 0.35))
	_box(Vector3(-0.1, 1.02, -0.13), Vector3(0.08, 0.07, 0.05), BELT)
	_box(Vector3(0.1, 1.02, -0.13), Vector3(0.08, 0.07, 0.05), BELT)
	# Snow lying on the shoulders: thin rounded pads.
	_sphere(Vector3(-0.125, 1.447, 0.0), Vector3(0.065, 0.011, 0.07), 5, 2, SNOW)
	_sphere(Vector3(0.125, 1.447, 0.0), Vector3(0.065, 0.011, 0.07), 5, 2, SNOW)
	if officer:
		# Shoulder strap across the chest, and the map case on the left hip.
		_box(Vector3(0.0, 1.24, -0.155), Vector3(0.035, 0.46, 0.012), LEATHER, Vector3(0, 0, -0.62))
		_box(Vector3(0.0, 1.24, 0.155), Vector3(0.035, 0.46, 0.012), LEATHER, Vector3(0, 0, 0.62))
		_box(Vector3(0.12, 1.02, -0.13), Vector3(0.07, 0.08, 0.05), LEATHER) # pistol holster
	else:
		# Rolled blanket over the left shoulder (Soviet "skatka").
		_frustum(Vector3(-0.17, 1.47, -0.1), Vector3(0.12, 1.08, -0.14), 0.045, 0.045, 8, COAT_DARK)
		_frustum(Vector3(-0.17, 1.47, 0.1), Vector3(0.12, 1.08, 0.14), 0.045, 0.045, 8, COAT_DARK)

	# --- Greatcoat skirt: moves with the hips, the lower part follows the legs a little ---
	_bone_fn = func(p: Vector3) -> Array:
		var leg: float = clampf((0.98 - p.y) / 0.62, 0.0, 1.0) * 0.6
		var side: float = clampf(0.5 + p.x / 0.25, 0.0, 1.0) # 0 = left, 1 = right
		return [PackedInt32Array([Bone.HIPS, Bone.THIGH_L, Bone.THIGH_R, 0]),
			PackedFloat32Array([1.0 - leg, leg * (1.0 - side), leg * side, 0.0])]
	# SV2: the shinel – long (to mid-calf), flaring, soft folds that deepen towards the hem, a pleat
	# down the back; the hollows of the folds are a little darker (vertex colour).
	_color_fn = _skirt_color
	_grid(_skirt_grid(), _skirt_centers(), COAT)
	_color_fn = Callable()
	_strip_on_skirt(FRONT_EDGE_A, 0.012, COAT_DARK) # the front edge, left side over right
	_strip_on_skirt(PI, 0.016, COAT_DARK, SKIRT_PLEAT_FROM) # the back pleat
	_bone_fn = Callable()
	if officer:
		_use_bone(Bone.HIPS)
		_box(Vector3(-0.238, 0.8, -0.02), Vector3(0.04, 0.2, 0.23), LEATHER) # map case

	# --- Head: neck, face, budenovka (pointed cloth helmet) with star, peak and neck flap ---
	# SV1: the neck bends smoothly – its bottom stays with the chest, its top turns with the head.
	_bone_fn = func(p: Vector3) -> Array:
		var k: float = clampf((p.y - 1.47) / 0.07, 0.0, 1.0)
		return [PackedInt32Array([Bone.SPINE, Bone.HEAD, 0, 0]), PackedFloat32Array([1.0 - k, k, 0.0, 0.0])]
	_frustum(Vector3(0, 1.44, 0.005), Vector3(0, 1.505, 0.003), 0.05, 0.048, 6, SKIN)
	_frustum(Vector3(0, 1.505, 0.003), Vector3(0, 1.56, 0.0), 0.048, 0.046, 6, SKIN)
	_bone_fn = Callable()
	_use_bone(Bone.HEAD)
	_build_head()
	if officer:
		# Peaked cap: band, wide flat crown, black peak, star – easy to pick out.
		# SV1b: 12-sided, a crown that bulges a little over the band, a curved peak.
		_frustum(Vector3(0, 1.655, 0), Vector3(0, 1.705, 0), 0.108, 0.11, 12, CAP_BAND)
		_lathe([Vector4(1.703, 0.109, 0.109, 0.0), Vector4(1.74, 0.135, 0.132, 0.002), Vector4(1.765, 0.143, 0.14, 0.0),
				Vector4(1.776, 0.13, 0.127, 0.0), Vector4(1.779, 0.0, 0.0, 0.0)], 12, CAP)
		_brim(Vector3(0, 1.664, 0), -0.95, 0.95, 0.105, 0.158, 0.0, -0.022, 0.009, 6, BOOT)
		_box(Vector3(0, 1.685, -0.111), Vector3(0.03, 0.03, 0.01), STAR)
		_sphere(Vector3(0, 1.776, 0.004), Vector3(0.1, 0.008, 0.095), 8, 2, SNOW)
	else:
		# SV1b: the budenovka – rounded cloth sides that bulge out a little, a soft rounded tip, a
		# curved peak in front and the flap wrapped round the back and sides of the head.
		_lathe(BUDENOVKA, 10, HAT)
		_brim(Vector3(0, 1.655, 0), -0.85, 0.85, 0.11, 0.165, 0.0, -0.014, 0.011, 5, HAT)
		_band(Vector3(0, 0, 0.004), 1.75, 4.53, 0.117, 0.124, 1.655, 1.56, 0.01, 5, HAT)
		var star_r: float = _lathe_radius(BUDENOVKA, 1.728)
		_box(Vector3(0, 1.728, -star_r - 0.003), Vector3(0.035, 0.035, 0.008), STAR, Vector3(0.42, 0, 0))
		_lathe([Vector4(1.83, 0.031, 0.031, 0.006), Vector4(1.852, 0.02, 0.02, 0.008), Vector4(1.866, 0.0, 0.0, 0.009)], 6, SNOW)

	# --- Arms: sleeve (upper), sleeve + cuff + hand (lower) ---
	for side in [-1.0, 1.0]:
		var upper: int = Bone.UPPER_ARM_L if side < 0 else Bone.UPPER_ARM_R
		var fore: int = Bone.FOREARM_L if side < 0 else Bone.FOREARM_R
		var shoulder := rest_global(upper)
		_use_bone(upper)
		_open_ends = true # (the ends are inside the shoulder cap, the elbow and the cuff)
		_frustum(shoulder + Vector3(0, 0.02, 0), shoulder - Vector3(0, ARM_UPPER, 0), 0.062, 0.054, 8, COAT)
		# SV1b: a round shoulder cap on the joint – it turns in place when he lifts the arm.
		_sphere(shoulder + Vector3(-side * 0.004, 0.0, 0.0), Vector3(0.07, 0.068, 0.072), 6, 3, COAT)
		var elbow := rest_global(fore)
		_use_bone(fore)
		# SV2: 8-sided sleeve, a round elbow (no pinching when he bends it), a turned-back cuff.
		_sphere(elbow, Vector3(0.054, 0.05, 0.054), 5, 2, COAT)
		_frustum(elbow + Vector3(0, 0.0, 0), elbow - Vector3(0, 0.22, 0), 0.053, 0.048, 8, COAT)
		_frustum(elbow - Vector3(0, 0.195, 0), elbow - Vector3(0, 0.255, 0), 0.053, 0.06, 8, COAT_DARK)
		_open_ends = false
		_use_bone(Bone.HAND_L if side < 0 else Bone.HAND_R)
		_build_fist(elbow - Vector3(0, 0.25, 0), side)

	# --- Legs: trousers, knee-high boots, feet ---
	for side in [-1.0, 1.0]:
		var thigh: int = Bone.THIGH_L if side < 0 else Bone.THIGH_R
		var shin: int = Bone.SHIN_L if side < 0 else Bone.SHIN_R
		var hip := rest_global(thigh)
		var knee := rest_global(shin)
		_use_bone(thigh)
		_frustum(hip + Vector3(0, 0.03, 0), knee, 0.078, 0.062, 6, TROUSERS)
		_use_bone(shin)
		_frustum(knee + Vector3(0, 0.02, 0), Vector3(knee.x, 0.17, 0), 0.063, 0.055, 8, BOOT)
		_build_boot_foot(knee.x, shin, Bone.FOOT_L if side < 0 else Bone.FOOT_R, BOOT)

	_use_bone(Bone.RIFLE)
	var r := rest_global(Bone.RIFLE)
	if officer:
		# --- TT pistol (the rifle bone is "the weapon" bone) ---
		_box(r + Vector3(0, -0.035, 0.035), Vector3(0.028, 0.085, 0.034), METAL, Vector3(-0.25, 0, 0))
		_box(r + Vector3(0, 0.012, -0.035), Vector3(0.026, 0.032, 0.17), METAL)
	elif kind == EnemyData.Kind.MG_GUNNER:
		_build_dp27(r)
	else:
		_build_mosin(r)

	_st.index() # MP2b: corners that are exactly alike are stored once (4 600 -> 1 400 for a soldier) – same picture, a third of the work
	var mesh := _st.commit()
	_st = null
	return mesh


## SV1: the head – a skull with a jaw and chin, cheekbones, a brow, eye sockets, a nose and ears.
## Built like a sphere whose radius is pushed in and out in places. The front faces −Z.
## Its skin uses FACE (soldier.gdshader paints the eyes, brows and mouth from the face texture).
static func _build_head() -> void:
	var c := HEAD_CENTER
	var segs: int = 12
	var rings: int = 8
	var grid: Array = [] # rows of points, bottom → top
	for r in rings + 1:
		var lat: float = PI * r / rings - PI / 2.0
		var row: Array[Vector3] = []
		for s in segs + 1:
			row.append(c + _head_offset(lat, TAU * s / segs))
		grid.append(row)
	# SV1b: the top quarter of the skull is always inside the hat – not built.
	var centers: Array[Vector3] = []
	for r in grid.size():
		centers.append(c)
	_grid(grid, centers, FACE, rings - 2)
	# Nose: a little wedge from between the eyes down to the tip.
	var z0: float = c.z - HEAD_RADIUS.z
	var top := Vector3(0, 1.627, z0 + 0.006)
	var tip := Vector3(0, 1.584, z0 - 0.017)
	var left := Vector3(-0.017, 1.577, z0 + 0.002)
	var right := Vector3(0.017, 1.577, z0 + 0.002)
	var under := Vector3(0, 1.575, z0 - 0.007)
	for f in [[top, left, tip], [top, tip, right], [left, under, tip], [tip, under, right]]:
		var fn: Vector3 = ((f[1] - f[0]).cross(f[2] - f[0])).normalized()
		if fn.z > 0.0 or (fn.z == 0.0 and fn.y > 0.0):
			fn = -fn
		_tri(f[0], f[1], f[2], fn, fn, fn, FACE)
	# Ears.
	for side in [-1.0, 1.0]:
		_sphere(Vector3(side * (HEAD_RADIUS.x - 0.002), 1.603, c.z + 0.012), Vector3(0.012, 0.027, 0.019), 4, 2, SKIN)


const HEAD_CENTER := Vector3(0, 1.6, -0.005)
## SV1b: the chest, rings from the belt up into the shoulders: (height, half width, half depth, back).
const CHEST: Array = [Vector4(0.99, 0.176, 0.127, 0.0), Vector4(1.31, 0.2, 0.144, 0.0),
		Vector4(1.39, 0.203, 0.145, 0.0), Vector4(1.435, 0.188, 0.135, 0.0), Vector4(1.47, 0.145, 0.105, 0.0),
		Vector4(1.49, 0.085, 0.075, 0.0)]
## SV2: the fold-down collar: up round the neck, folded over and lying out on the shoulders.
const COLLAR: Array = [Vector4(1.43, 0.086, 0.078, 0.006), Vector4(1.503, 0.079, 0.073, 0.008),
		Vector4(1.511, 0.093, 0.086, 0.008), Vector4(1.472, 0.13, 0.116, 0.008), Vector4(1.452, 0.143, 0.126, 0.008)]
## SV2: the greatcoat skirt, belt → hem: (height, half width, half depth). The last ring is the
## inside of the hem (so you see the cloth's thickness from below).
const SKIRT: Array = [Vector3(0.98, 0.177, 0.13), Vector3(0.8, 0.205, 0.155), Vector3(0.55, 0.25, 0.192),
		Vector3(0.31, 0.29, 0.224), Vector3(0.315, 0.272, 0.208)]
const SKIRT_SIDES: int = 16
const SKIRT_FOLDS: int = 8 ## Crests round the skirt (one every 2 sides).
const SKIRT_FOLD_DEPTH: float = 0.07 ## At the hem, as a share of the radius (none at the belt).
const SKIRT_PLEAT_FROM: float = 0.82 ## The back pleat runs from this height down.
const FRONT_EDGE_A: float = -0.13 ## SV2: where the coat closes (angle; 0 = front, − = his right… seen from front: left over right).
## SV1b: the budenovka's rings, from the band up to the rounded tip.
const BUDENOVKA: Array = [Vector4(1.643, 0.113, 0.113, 0.0), Vector4(1.665, 0.119, 0.119, 0.0), Vector4(1.7, 0.113, 0.113, 0.001),
		Vector4(1.75, 0.09, 0.09, 0.003), Vector4(1.8, 0.057, 0.057, 0.005), Vector4(1.84, 0.026, 0.026, 0.007),
		Vector4(1.866, 0.0, 0.0, 0.008)]
const HEAD_RADIUS := Vector3(0.091, 0.106, 0.1)


## Where a point of the head is, from the centre: `lat` −PI/2 (chin) … PI/2 (crown), `a` 0 = front.
static func _head_offset(lat: float, a: float) -> Vector3:
	var h: float = sin(lat)
	var d := Vector3(cos(lat) * sin(a), h, -cos(lat) * cos(a))
	var front: float = maxf(cos(a), 0.0)
	var below: float = smoothstep(0.0, 0.9, -h)
	# Jaw: narrower towards the chin, the back of the jaw narrower still.
	var wx: float = 1.0 - 0.3 * below
	var wz: float = 1.0 - (0.2 * below if cos(a) < 0.0 else 0.0)
	var p := Vector3(d.x * HEAD_RADIUS.x * wx, d.y * HEAD_RADIUS.y, d.z * HEAD_RADIUS.z * wz)
	var out: float = 0.0 # pushed out (+) or in (−) along the surface
	out += 0.008 * pow(front, 4.0) * _bell(h, 0.27, 0.09) # brow
	out -= 0.011 * front * _bell(h, 0.13, 0.08) * _bell(absf(sin(a)), 0.37, 0.13) # eye sockets
	out += 0.006 * _bell(h, -0.08, 0.13) * _bell(absf(sin(a)), 0.62, 0.17) # cheekbones
	out += 0.01 * pow(front, 3.0) * _bell(h, -0.78, 0.17) # chin
	return p + d.normalized() * out


## SV1: where a point of the face is on the face texture (front view: 0.2 m wide, from the hat
## brim at 1.66 m down to 1.49 m). The back of the head gets a corner of the texture, which is
## left empty there (so nothing is painted on it).
static func face_uv(p: Vector3) -> Vector2:
	if p.z > 0.0:
		return Vector2(-1.0, -1.0)
	return Vector2(0.5 + p.x / FACE_UV_WIDTH, (FACE_UV_TOP - p.y) / FACE_UV_HEIGHT)


const FACE_UV_WIDTH: float = 0.2
const FACE_UV_TOP: float = 1.66
const FACE_UV_HEIGHT: float = 0.17


static func _bell(x: float, mid: float, width: float) -> float:
	return exp(-pow((x - mid) / width, 2.0))


## SV1b: turns rows of points (each row a closed ring, first point repeated at the end) into a
## smooth surface – every corner's normal comes from its neighbours, so the light rolls over it.
## `centers[r]` is a point inside row r (to know which way is out). Only rows 0…`last_row`.
static func _grid(grid: Array, centers: Array[Vector3], col: Color, last_row: int = -1) -> void:
	var top: int = grid.size() - 1 if last_row < 0 else mini(last_row, grid.size() - 1)
	var normals: Array = []
	for r in grid.size():
		var row: Array[Vector3] = []
		for s in (grid[r] as Array).size():
			row.append(_grid_normal(grid, centers, r, s))
		normals.append(row)
	for r in top:
		for s in (grid[r] as Array).size() - 1:
			var q: Array[Vector3] = [grid[r][s], grid[r + 1][s], grid[r + 1][s + 1], grid[r][s + 1]]
			var n: Array[Vector3] = [normals[r][s], normals[r + 1][s], normals[r + 1][s + 1], normals[r][s + 1]]
			if q[0].distance_squared_to(q[3]) > 1e-12 or q[1].distance_squared_to(q[2]) > 1e-12:
				if q[1].distance_squared_to(q[2]) > 1e-12:
					_tri(q[0], q[1], q[2], n[0], n[1], n[2], col)
				if q[0].distance_squared_to(q[3]) > 1e-12:
					_tri(q[0], q[2], q[3], n[0], n[2], n[3], col)


static func _grid_normal(grid: Array, centers: Array[Vector3], r: int, s: int) -> Vector3:
	var row: Array = grid[r]
	var n_s: int = row.size() - 1
	var si: int = s % n_s
	var up: int = mini(r + 1, grid.size() - 1)
	var dn: int = maxi(r - 1, 0)
	var across: Vector3 = (row[(si + 1) % n_s] as Vector3) - (row[(si - 1 + n_s) % n_s] as Vector3)
	var along: Vector3 = (grid[up][si] as Vector3) - (grid[dn][si] as Vector3)
	var outward: Vector3 = (row[si] as Vector3) - centers[r]
	if outward.length() < 1e-6: # a pole (a single point): straight on from the next row
		var other: int = r - 1 if r > 0 else r + 1
		outward = (row[si] as Vector3) - centers[other]
	var n: Vector3 = across.cross(along)
	if n.length() < 1e-9 or across.length() < 1e-6:
		return outward.normalized()
	n = n.normalized()
	return n if n.dot(outward) > 0.0 else -n


## SV1b: a round shape built from horizontal rings, bottom to top. Each Vector4 is one ring:
## (height, radius across, radius front-to-back, how far its centre moves back). A ring of
## radius 0 closes the shape (a rounded tip). Normals are smooth.
static func _lathe(profile: Array, sides: int, col: Color) -> void:
	var grid: Array = []
	var centers: Array[Vector3] = []
	for ring in profile:
		var v: Vector4 = ring
		var row: Array[Vector3] = []
		for s in sides + 1:
			var a: float = TAU * s / sides
			row.append(Vector3(sin(a) * v.y, v.x, -cos(a) * v.z + v.w))
		grid.append(row)
		centers.append(Vector3(0, v.x, v.w))
	_grid(grid, centers, col)


## The radius (across) of a lathe profile at height y.
static func _lathe_radius(profile: Array, y: float) -> float:
	for i in profile.size() - 1:
		var a: Vector4 = profile[i]
		var b: Vector4 = profile[i + 1]
		if y >= a.x and y <= b.x:
			return lerpf(a.z, b.z, (y - a.x) / maxf(b.x - a.x, 0.0001))
	return 0.0


## SV2: how deep the skirt's folds are at height y (0 at the belt … 1 at the hem).
static func _skirt_fold(y: float) -> float:
	return clampf((0.98 - y) / 0.67, 0.0, 1.0)


## SV2: the skirt's radius factor at angle a, height y: folds + the back pleat.
static func _skirt_ripple(a: float, y: float) -> float:
	var k: float = _skirt_fold(y)
	var r: float = 1.0 + SKIRT_FOLD_DEPTH * k * cos(SKIRT_FOLDS * a)
	if y < SKIRT_PLEAT_FROM:
		var back: float = wrapf(a - PI, -PI, PI)
		r -= 0.09 * clampf((SKIRT_PLEAT_FROM - y) / 0.2, 0.0, 1.0) * _bell(back, 0.0, 0.2)
	return r


static func _skirt_point(ring: Vector3, a: float) -> Vector3:
	var m: float = _skirt_ripple(a, ring.x)
	return Vector3(sin(a) * ring.y * m, ring.x, -cos(a) * ring.z * m)


static func _skirt_grid() -> Array:
	var grid: Array = []
	for ring in SKIRT:
		var row: Array[Vector3] = []
		for s in SKIRT_SIDES + 1:
			row.append(_skirt_point(ring, TAU * s / SKIRT_SIDES))
		grid.append(row)
	return grid


static func _skirt_centers() -> Array[Vector3]:
	var c: Array[Vector3] = []
	for ring in SKIRT:
		c.append(Vector3(0, ring.x, 0))
	return c


## SV2: vertex colour of the skirt: the hollows of the folds and the back pleat a little darker,
## and a shadow just under the belt.
static func _skirt_color(p: Vector3, c: Color) -> Color:
	if c.a < 0.75:
		return c
	var a: float = atan2(p.x, -p.z)
	var dip: float = 1.0 - _skirt_ripple(a, p.y) # > 0 in a hollow
	var shade: float = clampf(dip * 3.0, 0.0, 0.35)
	if p.y > 0.95:
		shade += 0.1 # under the belt
	return Color(c.r * (1.0 - shade), c.g * (1.0 - shade), c.b * (1.0 - shade), c.a)


## SV2: a thin dark strip lying on the skirt at angle a (front edge, back pleat), from the belt
## (or from height `from`) to the hem.
static func _strip_on_skirt(a: float, width: float, col: Color, from: float = 1.0) -> void:
	var pts: Array[Vector3] = []
	for i in SKIRT.size() - 1: # (not the inside of the hem)
		var ring: Vector3 = SKIRT[i]
		if ring.x > from:
			var next: Vector3 = SKIRT[i + 1]
			if next.x < from:
				pts.append(_skirt_point(ring.lerp(next, (ring.x - from) / (ring.x - next.x)), a))
			continue
		pts.append(_skirt_point(ring, a))
	_strip(pts, width, col)


## SV2: the same on a lathe (the chest).
static func _strip_on_lathe(profile: Array, a: float, width: float, col: Color) -> void:
	var pts: Array[Vector3] = []
	for v4 in profile:
		var v: Vector4 = v4
		if v.x > 1.45:
			break # the collar covers the top
		pts.append(Vector3(sin(a) * v.y, v.x, -cos(a) * v.z + v.w))
	_strip(pts, width, col)


## A ribbon through `pts` (top to bottom or bottom to top), lifted 3 mm off the surface (outward
## from the body's centre line), `width` wide.
static func _strip(pts: Array[Vector3], width: float, col: Color) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var na := Vector3(a.x, 0, a.z).normalized()
		var nb := Vector3(b.x, 0, b.z).normalized()
		var sa: Vector3 = na.cross(Vector3.UP) * width * 0.5
		var sb: Vector3 = nb.cross(Vector3.UP) * width * 0.5
		a += na * 0.003
		b += nb * 0.003
		_tri(a - sa, b - sb, b + sb, na, nb, nb, col)
		_tri(a - sa, b + sb, a + sa, na, nb, na, col)


## SV1b: a curved peak (visor) round the front: from angle a0 to a1 (0 = straight ahead),
## from radius r_in to r_out, dropping `drop` metres at its edge, `thick` thick.
static func _brim(c: Vector3, a0: float, a1: float, r_in: float, r_out: float, rise: float, drop: float,
		thick: float, segs: int, col: Color) -> void:
	for i in segs:
		var pts: Array = []
		for k in [i, i + 1]:
			var a: float = lerpf(a0, a1, float(k) / segs)
			var d := Vector3(sin(a), 0, -cos(a))
			var edge: float = cos(lerpf(-PI / 2.0, PI / 2.0, float(k) / segs)) # narrower at the ends
			var r_o: float = lerpf(r_in + 0.01, r_out, 0.35 + 0.65 * edge)
			pts.append([c + d * r_in + Vector3(0, rise, 0), c + d * r_o + Vector3(0, drop * (0.5 + 0.5 * edge), 0), d])
		var i0: Vector3 = pts[0][0]
		var o0: Vector3 = pts[0][1]
		var i1: Vector3 = pts[1][0]
		var o1: Vector3 = pts[1][1]
		var t := Vector3(0, thick, 0)
		var up0: Vector3 = (pts[0][2] as Vector3).cross(Vector3.UP).cross(o0 - i0).normalized()
		var up1: Vector3 = (pts[1][2] as Vector3).cross(Vector3.UP).cross(o1 - i1).normalized()
		if up0.y < 0.0:
			up0 = -up0
		if up1.y < 0.0:
			up1 = -up1
		_tri(i0 + t, o0 + t, o1 + t, up0, up0, up1, col)  # top
		_tri(i0 + t, o1 + t, i1 + t, up0, up1, up1, col)
		_tri(i0, o1, o0, -up0, -up1, -up0, col)           # underside
		_tri(i0, i1, o1, -up0, -up1, -up1, col)
		var e0: Vector3 = pts[0][2]
		var e1: Vector3 = pts[1][2]
		_tri(o0, o0 + t, o1 + t, e0, e0, e1, col)          # front edge
		_tri(o0, o1 + t, o1, e0, e1, e1, col)


## SV1b: a band of cloth round the head from angle a0 to a1 (0 = front; PI = the back), from
## height y_top (radius r_top) down to y_bot (radius r_bot), `thick` thick – the budenovka's flap.
static func _band(c: Vector3, a0: float, a1: float, r_top: float, r_bot: float, y_top: float, y_bot: float,
		thick: float, segs: int, col: Color) -> void:
	for i in segs:
		var a: float = lerpf(a0, a1, float(i) / segs)
		var b: float = lerpf(a0, a1, float(i + 1) / segs)
		var da := Vector3(sin(a), 0, -cos(a))
		var db := Vector3(sin(b), 0, -cos(b))
		var ta: Vector3 = c + da * r_top + Vector3(0, y_top, 0)
		var tb: Vector3 = c + db * r_top + Vector3(0, y_top, 0)
		var ba: Vector3 = c + da * r_bot + Vector3(0, y_bot, 0)
		var bb: Vector3 = c + db * r_bot + Vector3(0, y_bot, 0)
		_tri(ta, ba, bb, da, da, db, col) # outside
		_tri(ta, bb, tb, da, db, db, col)
		var ia: Vector3 = ba - da * thick
		var ib: Vector3 = bb - db * thick
		_tri(ba, ia, ib, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, col) # bottom edge
		_tri(ba, ib, bb, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, col)
		_tri(ta - da * thick, ib, ia, -da, -db, -da, col) # inside
		_tri(ta - da * thick, tb - db * thick, ib, -da, -db, -db, col)


## SV1b: a rounded boot foot: a squashed egg, flat underneath, narrower and lower at the toe.
static func _rounded_foot(c: Vector3, r: Vector3, col: Color) -> void:
	var segs: int = 8
	var rings: int = 4
	var grid: Array = []
	var centers: Array[Vector3] = []
	for k in rings + 1:
		var lat: float = PI * k / rings - PI / 2.0
		var row: Array[Vector3] = []
		for s in segs + 1:
			var a: float = TAU * s / segs
			var d := Vector3(cos(lat) * sin(a), sin(lat), -cos(lat) * cos(a))
			var toe: float = maxf(-d.z, 0.0) # 0 at the heel … 1 at the tip of the toe
			var p := Vector3(d.x * r.x * (1.0 - 0.22 * toe), d.y * r.y, d.z * r.z)
			if p.y > 0.0:
				p.y *= 1.0 - 0.38 * toe # the toe is lower than the instep
			p.y = maxf(p.y, -r.y + 0.002) # flat sole
			row.append(c + p)
		grid.append(row)
		centers.append(c + Vector3(0, sin(lat) * r.y * 0.5, 0))
	_grid(grid, centers, col)


## SV1: a fist hanging from the wrist (rest pose: arm straight down). The palm faces the body,
## the thumb is in front (−Z) – so when the arm reaches forward, the thumb is on top of the grip.
static func _build_fist(wrist: Vector3, side: float, col: Color = SKIN) -> void:
	_sphere(wrist - Vector3(0, 0.048, 0.0), Vector3(0.026, 0.045, 0.043), 5, 3, col) # back of the hand
	_frustum(wrist + Vector3(-side * 0.012, -0.085, 0.034), wrist + Vector3(-side * 0.012, -0.085, -0.036),
			0.019, 0.019, 5, col) # curled fingers
	_sphere(wrist + Vector3(-side * 0.014, -0.035, -0.04), Vector3(0.013, 0.025, 0.013), 4, 2, col) # thumb


## SV1: the lower boot (the top half blends from the shin to the ankle) and the foot, which
## bends at the ankle.
static func _build_boot_foot(x: float, shin: int, foot: int, col: Color) -> void:
	_bone_fn = func(p: Vector3) -> Array:
		var k: float = clampf((0.17 - p.y) / 0.08, 0.0, 1.0)
		return [PackedInt32Array([shin, foot, 0, 0]), PackedFloat32Array([1.0 - k, k, 0.0, 0.0])]
	_frustum(Vector3(x, 0.175, 0), Vector3(x, 0.07, 0.0), 0.055, 0.052, 8, col)
	_bone_fn = Callable()
	_use_bone(foot)
	_rounded_foot(Vector3(x, 0.046, -0.045), Vector3(0.048, 0.046, 0.128), col)


## Mosin rifle with the long spike bayonet.
static func _build_mosin(r: Vector3) -> void:
	_box(r + Vector3(0, -0.03, 0.25), Vector3(0.045, 0.1, 0.34), WOOD)
	_box(r + Vector3(0, 0.0, -0.2), Vector3(0.04, 0.045, 0.62), WOOD)
	_frustum(r + Vector3(0, 0.02, 0.06), r + Vector3(0, 0.02, -0.78), 0.012, 0.011, 5, METAL)
	_box(r + Vector3(0, 0.025, 0.06), Vector3(0.03, 0.035, 0.12), METAL) # receiver
	_box(r + Vector3(0.04, 0.02, 0.1), Vector3(0.05, 0.012, 0.012), METAL) # bolt handle
	_frustum(r + Vector3(0.012, 0.0, -0.74), r + Vector3(0.012, 0.0, -1.2), 0.007, 0.002, 4, METAL)


## DP-27 light machine gun: wooden butt, receiver, perforated barrel shroud, cone flash
## hider, the flat round pan magazine on top and the bipod.
static func _build_dp27(r: Vector3) -> void:
	_box(r + Vector3(0, -0.035, 0.27), Vector3(0.045, 0.1, 0.3), WOOD)          # butt
	_box(r + Vector3(0, -0.06, 0.1), Vector3(0.035, 0.08, 0.06), WOOD)          # grip
	_box(r + Vector3(0, 0.0, 0.02), Vector3(0.05, 0.065, 0.24), METAL)          # receiver
	_frustum(r + Vector3(0, 0.012, -0.1), r + Vector3(0, 0.012, -0.6), 0.025, 0.025, 8, METAL) # shroud
	_frustum(r + Vector3(0, 0.012, -0.6), r + Vector3(0, 0.012, -0.74), 0.01, 0.01, 5, METAL)  # barrel
	_frustum(r + Vector3(0, 0.012, -0.83), r + Vector3(0, 0.012, -0.73), 0.024, 0.012, 6, METAL) # flash hider
	_frustum(r + Vector3(0, 0.035, 0.0), r + Vector3(0, 0.055, 0.0), 0.13, 0.13, 14, METAL)    # pan
	_frustum(r + Vector3(0, 0.055, 0.0), r + Vector3(0, 0.068, 0.0), 0.05, 0.05, 8, METAL)     # pan centre
	for side in [-1.0, 1.0]:
		_frustum(r + Vector3(0.0, 0.0, -0.52), r + Vector3(side * 0.12, -0.3, -0.64), 0.008, 0.008, 4, METAL)


## SV1: how a foot bends at the ankle for a leg posed `thigh` then `shin` (both turns about X, as
## SoldierVisual and PlayerBody pose them). `flat` 1 = sole flat on the ground, 0 = foot keeps the
## shin's angle; `toes` adds a bend of its own (+ = toes up). Kept within the ankle's range.
static func foot_pose(thigh: Quaternion, shin: Quaternion, flat: float, toes: float = 0.0) -> Quaternion:
	var leg: float = (thigh * shin).get_euler().x
	return Quaternion(Vector3.RIGHT, clampf(-leg * flat + toes, ANKLE_DOWN, ANKLE_UP))


## Two-bone arm: shoulder → elbow → hand. Puts the hand at `target` (chest = spine-bone space)
## with the elbow bending towards `pole`. Used by SoldierVisual and (NET2b) PlayerBody.
static func reach(skeleton: Skeleton3D, upper: int, fore: int, target: Vector3, pole: Vector3) -> void:
	var shoulder: Vector3 = BONE_REST[upper]
	var to_target: Vector3 = target - shoulder
	var dist: float = clampf(to_target.length(), 0.05, ARM_UPPER + ARM_LOWER - 0.001)
	var dir: Vector3 = to_target.normalized()
	var l1: float = ARM_UPPER
	var l2: float = ARM_LOWER
	# Law of cosines: angle between the upper arm and the shoulder→hand line.
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var bend: Vector3 = pole.normalized() - dir * dir.dot(pole.normalized())
	bend = bend.normalized() if bend.length() > 0.001 else Vector3.DOWN
	var elbow: Vector3 = shoulder + dir * (l1 * cos_a) + bend * (l1 * sqrt(1.0 - cos_a * cos_a))
	var hand: Vector3 = shoulder + dir * dist
	var upper_q := Quaternion(Vector3.DOWN, (elbow - shoulder).normalized())
	var fore_q := upper_q.inverse() * Quaternion(Vector3.DOWN, (hand - elbow).normalized())
	skeleton.set_bone_pose_rotation(upper, upper_q)
	skeleton.set_bone_pose_rotation(fore, fore_q)


# ------------------------------------------------------------------ shared building blocks
## Other code-built skinned meshes (FirstPersonArms) use the same helpers:
## begin_build(), use_bone(), frustum()/box()/sphere(), then finish_build().
static func begin_build() -> void:
	_st = SurfaceTool.new()
	_st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS) # must come before begin()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bone_fn = Callable()
	_color_fn = Callable()


static func finish_build() -> ArrayMesh:
	_st.index() # MP2b: corners that are exactly alike are stored once (4 600 -> 1 400 for a soldier) – same picture, a third of the work
	var mesh := _st.commit()
	_st = null
	_color_fn = Callable()
	return mesh


static func use_bone(bone: int) -> void:
	_bone_fn = Callable()
	_use_bone(bone)


## Blended weights: `fn(rest position) -> [PackedInt32Array bones, PackedFloat32Array weights]`
## (4 each) decides per vertex until the next use_bone() (AR1b: the arms' wrists).
static func use_bone_fn(fn: Callable) -> void:
	_bone_fn = fn


## NET2b: `fn(rest position, colour) -> Color` changes each vertex's colour until set back to
## Callable() (the Finn's smock gets grime on the elbows, knees, stomach and hem this way).
static func use_color_fn(fn: Callable) -> void:
	_color_fn = fn


static func frustum(a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color, depth: float = 1.0) -> void:
	_frustum(a, b, ra, rb, sides, col, depth)


static func box(center: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	_box(center, size, col, rot)


static func sphere(center: Vector3, radius: Vector3, segments: int, rings: int, col: Color) -> void:
	_sphere(center, radius, segments, rings, col)


## SV1b: round shapes for other code-built soldiers (FinnMesh): see _lathe() / _rounded_foot().
static func lathe(profile: Array, sides: int, col: Color) -> void:
	_lathe(profile, sides, col)


static func rounded_foot(center: Vector3, radius: Vector3, col: Color) -> void:
	_rounded_foot(center, radius, col)


## One triangle (AR1: the arms' folded sleeves are built from their own rings of points).
static func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	_tri(a, b, c, na, nb, nc, col)


static var _open_ends: bool = false ## SV2: tubes whose ends are hidden (sleeves) are left open.
static var _bones := PackedInt32Array([0, 0, 0, 0])
static var _weights := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])


static func _use_bone(bone: int) -> void:
	_bones = PackedInt32Array([bone, 0, 0, 0])
	_weights = PackedFloat32Array([1.0, 0.0, 0.0, 0.0])


static func _vertex(p: Vector3, n: Vector3, c: Color) -> void:
	if _color_fn.is_valid():
		c = _color_fn.call(p, c)
	_st.set_color(c)
	_st.set_normal(n)
	if absf(c.a - FACE.a) < 0.01:
		_st.set_uv(face_uv(p))
	else:
		_st.set_uv(Vector2(p.x + p.z, p.y))
	if _bone_fn.is_valid():
		var bw: Array = _bone_fn.call(p)
		_st.set_bones(bw[0])
		_st.set_weights(bw[1])
	else:
		_st.set_bones(_bones)
		_st.set_weights(_weights)
	_st.add_vertex(p)


## One triangle; the corner order is fixed so it faces `outward` (Godot: clockwise = front).
static func _tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		_vertex(a, na, col)
		_vertex(c, nc, col)
		_vertex(b, nb, col)
	else:
		_vertex(a, na, col)
		_vertex(b, nb, col)
		_vertex(c, nc, col)


## A tapered tube from a (radius ra) to b (radius rb). `depth` squashes it front-to-back.
static func _frustum(a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color, depth: float = 1.0) -> void:
	var axis: Vector3 = (b - a).normalized()
	var u: Vector3 = Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	u = (u - axis * axis.dot(u)).normalized()
	var v: Vector3 = axis.cross(u).normalized()
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	var normals: Array[Vector3] = []
	for i in sides + 1:
		var ang: float = TAU * i / sides
		var dir: Vector3 = u * cos(ang) + v * sin(ang) * depth
		ring_a.append(a + dir * ra)
		ring_b.append(b + dir * rb)
		normals.append((u * cos(ang) + v * sin(ang) / maxf(depth, 0.01)).normalized())
	for i in sides:
		_tri(ring_a[i], ring_b[i], ring_b[i + 1], normals[i], normals[i], normals[i + 1], col)
		_tri(ring_a[i], ring_b[i + 1], ring_a[i + 1], normals[i], normals[i + 1], normals[i + 1], col)
	# Close the narrow end so you can't look into the tube (not when it is hidden anyway, SV2).
	if _open_ends:
		return
	var tip: Vector3 = b if rb <= ra else a
	var ring: Array[Vector3] = ring_b if rb <= ra else ring_a
	var cap_n: Vector3 = axis if rb <= ra else -axis
	for i in sides:
		_tri(tip, ring[i], ring[i + 1], cap_n, cap_n, cap_n, col)


static func _box(center: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var h: Vector3 = size / 2.0
	var b := Basis.from_euler(rot)
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sgn
			var t := Vector3.ZERO
			t[(axis + 1) % 3] = 1.0
			var bt := Vector3.ZERO
			bt[(axis + 2) % 3] = 1.0
			var c: Vector3 = center + b * (n * h[axis])
			var tu: Vector3 = b * (t * h[(axis + 1) % 3])
			var tv: Vector3 = b * (bt * h[(axis + 2) % 3])
			n = b * n
			_tri(c - tu - tv, c + tu - tv, c + tu + tv, n, n, n, col)
			_tri(c - tu - tv, c + tu + tv, c - tu + tv, n, n, n, col)


static func _sphere(center: Vector3, radius: Vector3, segments: int, rings: int, col: Color) -> void:
	var pts: Array = []
	for r in rings + 1:
		var lat: float = PI * r / rings - PI / 2.0
		var row: Array[Vector3] = []
		for s in segments + 1:
			var lon: float = TAU * s / segments
			row.append(Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon)))
		pts.append(row)
	for r in rings:
		for s in segments:
			var d00: Vector3 = pts[r][s]
			var d01: Vector3 = pts[r][s + 1]
			var d10: Vector3 = pts[r + 1][s]
			var d11: Vector3 = pts[r + 1][s + 1]
			_tri(center + d00 * radius, center + d10 * radius, center + d11 * radius, d00, d10, d11, col)
			_tri(center + d00 * radius, center + d11 * radius, center + d01 * radius, d00, d11, d01, col)
