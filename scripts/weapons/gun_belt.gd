extends Node3D
## W4c: the Maxim's running belt (child "Belt" of the gun's TurnPivot, made in code by MountedGun).
## Picture only: every computer works it out from the gun's synced `ammo` and `is_reloading`.
##
## - Every round moves the belt by one step, evenly over the time of a shot. (The model's own animation
##   stood still for half of each shot and then jumped back: with equal pieces that looked like no movement.)
## - Right: the rounds that are left come up out of the box; the last ones run up into the gun.
## - Left: the empty belt grows with every round, hangs down to the table and piles up there in folds.
## - A new belt (`reload` 0…1): the old one is pulled out and slides off the table, the new one comes up out
##   of the box, its tab comes out on the left.
## Two MultiMeshes = two draw calls. Nothing is worked out while the belt is still.
##
## Lengths are the model's units (0.0135 m); `k` counts steps along the belt, 0 = at the gun.

const TAB: int = 3 ## empty loops that show on the left with a full belt (the end put through the gun)
const RIGHT_MAX: int = 14
const HANG_MAX: int = 23 ## newest empty loops, worked out one by one
const PILE: int = 20 ## loops lying on the table at most (then the top fold is reused)
const PER_FOLD: int = 5
const STEP_Y: float = 2.27
const TABLE_Y: float = -29.6 ## a loop's middle when it lies on the table
const FOLDS: Array[Vector2] = [Vector2(0.0, -0.4), Vector2(0.0, 1.7), Vector2(1.5, 0.6), Vector2(1.5, 2.5)] ## (height, towards the gunner) of each fold
const LOWEST_K: float = 13.0 ## further down than this a cartridge is inside the box

var _right_path: Array[Transform3D] = [] # [0] = the cartridge next to the gun
var _left_path: Array[Transform3D] = []
var _right: MultiMesh
var _left: MultiMesh
var _slots: Array[Transform3D] = [] # where each loop of the pile lies
var _ammo: int = -1
var _feed: float = 0.0 # steps the belt still has to run (0 = it stands)
var _swing: float = 0.0
var _clock: float = 0.0
var _drawn: String = "" # what the still picture shows


func setup(cartridges: Array[MeshInstance3D], cases: Array[MeshInstance3D], empty_loop: Mesh) -> void:
	name = "Belt"
	_right_path = _path_of(cartridges)
	_left_path = _path_of(cases)
	_right = _make("Cartridges", cartridges[0].mesh, cartridges[0].get_active_material(0), RIGHT_MAX)
	_left = _make("EmptyBelt", empty_loop, cases[0].get_active_material(0), HANG_MAX + PILE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1921
	var lying: Basis = _left_path[-1].basis
	for id in PILE:
		var fold: int = floori(float(id) / PER_FOLD)
		var j: int = id % PER_FOLD
		if fold % 2 == 1:
			j = PER_FOLD - 1 - j # there and back
		var at := Vector3(_left_path[-1].origin.x - 0.6 - 2.1 * j, TABLE_Y + FOLDS[fold].x, _left_path[-1].origin.z + FOLDS[fold].y)
		at += Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.35, 0.35))
		_slots.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, PI / 2.0 + rng.randf_range(-0.3, 0.3)) * lying, at))


## The parts' places in the model, from the gun outwards.
func _path_of(list: Array[MeshInstance3D]) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for mi in list:
		out.append((mi.get_parent() as Node3D).transform * mi.transform)
	out.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return absf(a.origin.x) - a.origin.y < absf(b.origin.x) - b.origin.y)
	return out


func _make(node_name: String, mesh: Mesh, material: Material, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-60, -110, -10), Vector3(90, 130, 25)) # (else worked out again at every change)
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return mm


## Every frame. `reload` = how far the change of belts is (0…1), below 0 = none.
func run(delta: float, ammo: int, full: int, reload: float, shot_interval: float) -> void:
	if _right == null:
		return
	if _ammo >= 0 and ammo < _ammo:
		_feed = minf(_feed + (_ammo - ammo), 1.6)
		_swing = 1.0
	elif ammo > _ammo:
		_feed = 0.0 # a new belt
	_ammo = ammo
	var state: String = "%d" % ammo
	if reload < 0.0 and _feed <= 0.0 and _swing <= 0.0 and state == _drawn:
		return # the belt stands still
	_feed = maxf(_feed - delta / maxf(shot_interval, 0.01), 0.0)
	_swing = maxf(_swing - delta * 1.2, 0.0)
	_clock += delta
	_drawn = state if reload < 0.0 and _feed <= 0.0 and _swing <= 0.0 else ""
	_draw_right(ammo, reload)
	_draw_left(full - ammo + TAB, reload)


func _draw_right(rounds: int, reload: float) -> void:
	var offset: float = _feed
	if reload >= 0.46:
		rounds = RIGHT_MAX # the new belt comes up out of the box
		offset = LOWEST_K * (1.0 - smoothstep(0.46, 0.66, reload))
	elif reload >= 0.0:
		offset += (LOWEST_K + 1.0) * smoothstep(0.08, 0.3, reload) # what was left goes back into it
	var n: int = 0
	for i in mini(rounds, RIGHT_MAX):
		var k: float = i + offset
		if k > LOWEST_K:
			break
		_right.set_instance_transform(n, _along(_right_path, k))
		n += 1
	_right.visible_instance_count = n


func _draw_left(loops: int, reload: float) -> void:
	var pulled: float = 0.0
	var gone: float = 0.0
	var feed: float = _feed
	if reload >= 0.46:
		loops = TAB # the new belt's end, put through the gun
		feed = (TAB + 1.0) * (1.0 - smoothstep(0.66, 0.78, reload))
	elif reload >= 0.0:
		pulled = smoothstep(0.08, 0.3, reload) * HANG_MAX
		gone = clampf((reload - 0.3) / 0.14, 0.0, 1.0)
	if gone >= 1.0:
		_left.visible_instance_count = 0
		return
	# The old belt slides over the table's left edge and drops.
	var away := Vector3(-34.0 * gone, -90.0 * pow(maxf(gone - 0.55, 0.0) / 0.45, 2.0), 0.0)
	var n: int = 0
	for id in clampi(loops - HANG_MAX, 0, PILE): # the oldest: lying still under the others
		_left.set_instance_transform(n, _slots[id].translated(away))
		n += 1
	# How many steps hang between the gun and the top of the pile (it grows).
	var pile_top: float = FOLDS[-1].x * clampf((loops - feed - 30.0) / PER_FOLD, 0.0, 1.0)
	var hang: float = (_left_path.size() - 1) + (_left_path[-1].origin.y - (TABLE_Y + pile_top)) / STEP_Y
	for i in mini(loops, HANG_MAX):
		var k: float = i - feed + pulled
		if k < -1.0:
			continue # still inside the gun
		var id: int = loops - 1 - i # counted from the belt's first loop
		var xf: Transform3D = _along(_left_path, minf(k, hang))
		var low: float = clampf((k - 3.0) / 14.0, 0.0, 1.0)
		xf.origin.x += sin(_clock * 13.0 - k * 0.35) * _swing * low * 0.55
		xf.origin.z += sin(_clock * 9.0 - k * 0.3) * _swing * low * 0.45
		if k > hang:
			var slot: int = id if id < PILE else PILE - PER_FOLD + (id % PER_FOLD)
			xf = xf.interpolate_with(_slots[slot], minf(k - hang, 1.0))
		xf.origin += away
		_left.set_instance_transform(n, xf)
		n += 1
	_left.visible_instance_count = n


## A place `k` steps along a path; before its start: on into the gun, after its end: straight down.
func _along(path: Array[Transform3D], k: float) -> Transform3D:
	if k <= 0.0:
		return path[0].translated(Vector3((path[0].origin.x - path[1].origin.x) * -k, 0.0, 0.0))
	var last: int = path.size() - 1
	if k >= last:
		return path[last].translated(Vector3(0.0, -STEP_Y * (k - last), 0.0))
	var i: int = int(k)
	var t: float = k - i
	if t < 0.001:
		return path[i]
	return path[i].interpolate_with(path[i + 1], t)
