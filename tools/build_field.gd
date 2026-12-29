extends Node
## F1: makes the battlefield in front of the trench: ground (folds, craters, road), tank stones, boulders, wire, stumps,
## shot-off trunks, logs, pines, telegraph poles, bushes. Not part of the game; run again only to change the field:
##   godot --headless --path . --script tools/run.gd -- tools/build_field.gd
##   godot --headless --path . --script tools/bake_nav.gd        (the soldiers' walking map – always after it!)
##   godot --headless --path . --script tools/run.gd -- tools/test_field.gd
## Writes levels/baked/field_data.res and assets/models/field/*.res (the level scene links to them).
## Everything is random with fixed seeds: the same numbers give the same field.

const DATA := "res://levels/baked/field_data.res"
const MODELS := "res://assets/models/field/"
const MATERIALS := "res://resources/materials/"
const SIZE := 300 ## The map (TerrainGenerator.size_m).

# --- How much of everything (the owner's second mockup, 29 Dec 2026) ---
const CRATERS := 26
const BOULDER_GROUPS := 46
const TALL_TRUNKS := 78 ## Trunks with the top shot off, 2.4 – 7.5 m.
const STUMPS := 380 ## Stumps and thin broken trunks.
const THIN_SHARE := 0.36 ## Share of thin broken trunks among them.
const LOGS := 74 ## Broken: splintered at both ends.
const PINES := 8 ## Whole pines, only near the forest where the enemies come from (z < PINES_BEHIND_Z).
const PINES_BEHIND_Z := -78.0
const BARE_PINES := 7 ## Tall bare pine trunks out on the field ...
const BROKEN_PINES := 7 ## ... and pines broken in two, the crown lying beside the trunk.
const BUSHES := 420 ## Places for bushes ...
const BUSHES_KEPT := 4 ## ... only every 4th gets one (owner, 29 Dec 2026: they hide the enemy and would not have survived the shelling).
const BUSH_HEIGHT := Vector2(0.40, 0.65) ## Knee high at most: "almost height of enemy waist" was too tall (owner).
const FAR_WOOD_LEFT_OUT := 4 ## Farther out than FAR_Z every 4th stump and every 4th log is left out (owner: at most 25 %).
const GRASS := 85 ## Tufts of dry grass – beyond the tank stones only.
const PLANTS_FROM_STONES := 6.0 ## Owner: no heather, grass or bushes between the trench and the tank stones. Plants begin this far beyond their middle.
const LOST_STONES := 0.08 ## Share of the tank stones that are missing.
const RISE_M := 4.4 ## The field rises this much towards the forest, so that it is tilted towards the trench.

## The tank lanes: nothing taller than snow closer than 2.2 m to their middle. 1, 3 and 5 are the level's TankRoute1..3;
## 2, 4 and 6 are kept free for F2 (six routes). Forest edge -> gap in the stones -> trench.
const LANES := [
	[Vector2(-68, -106), Vector2(-62, -60), Vector2(-54, -15), Vector2(-48, 14), Vector2(-46, 32), Vector2(-44, 49)],
	[Vector2(-68, -106), Vector2(-60, -60), Vector2(-42, -22), Vector2(-25, 12), Vector2(-22, 31), Vector2(-24, 49)],
	[Vector2(6, -106), Vector2(-4, -64), Vector2(-6, -30), Vector2(3, 0), Vector2(4, 24), Vector2(6, 49)],
	[Vector2(6, -106), Vector2(0, -64), Vector2(12, -28), Vector2(27, 11), Vector2(28, 30), Vector2(26, 49)],
	[Vector2(74, -106), Vector2(69, -58), Vector2(58, -10), Vector2(51, 17), Vector2(48, 33), Vector2(46, 49)],
	[Vector2(74, -106), Vector2(67, -60), Vector2(46, -26), Vector2(28, 10), Vector2(27, 30), Vector2(26, 49)],
]
const ROAD := 2 ## The road runs along this lane.
const POLE_BESIDE := 6.2 ## The telegraph poles stand this far beside the road ...
const POLE_FIRST_Z := 30.0
const POLE_EVERY := 36.0 ## ... and this far apart.

const STUMPS_MATTER_Z := -8.0 ## Farther out than this nobody walks round stumps and thin trunks (you can't see it from the
## trench, and each hole makes the walking map bigger and finding a way slower).

const PIECE := 75.0 ## The meshes are cut into pieces this wide, so that what is out of view is not drawn.
const FAR_Z := -20.0 ## Pieces farther out than this throw no shadow (the sun's shadows end before them).
const BARK := 0.0
const BROKEN := 0.5
const STONE := 1.0
# The four pictures in field_plants.png and how they are used.
const BUSH := Rect2(0.0, 0.0, 0.5, 0.5)
const DRY_GRASS := Rect2(0.5, 0.0, 0.5, 0.5)
const BUSH_2 := Rect2(0.0, 0.5, 0.5, 0.5)
const PINE_BRANCH := Rect2(0.5, 0.5, 0.5, 0.5)

var ter: TerrainGenerator
var data := FieldData.new()
var rng := RandomNumberGenerator.new()
var lanes: Array[PackedVector2Array] = []
var craters: Array[Vector4] = [] # x, z, radius, depth
var folds := FastNoiseLite.new()
var spread := FastNoiseLite.new() # where things stand close together and where they don't
var taken: Array[Vector3] = [] # x, z, radius: places that are used
var parts: Dictionary = {} # "kind|column|row" -> arrays
var counts: Dictionary = {}
var leave_out: bool = false ## The thing being made now is planned but not built, so everything else keeps its place.


func _ready() -> void:
	ter = load("res://scripts/world/terrain_generator.gd").new()
	var level: Node = load("res://levels/test_level.tscn").instantiate()
	ter.noise = (level.get_node("Terrain") as TerrainGenerator).noise
	level.free()
	folds.seed = 5
	folds.frequency = 0.05
	folds.fractal_octaves = 2
	spread.seed = 9
	spread.frequency = 0.045
	spread.fractal_octaves = 3
	for l: Array in LANES:
		lanes.append(_curve(l))
	_dig_craters()
	_shape_ground()
	ter.field = data
	rng.seed = 1212
	var shards: Array = []
	for k in 7:
		shards.append(_rock(true, k))
	var rounds: Array = []
	for k in 3:
		rounds.append(_rock(false, k + 9))
	_tank_stones(shards)
	_boulders(rounds)
	_wire()
	_barriers()
	_tall_trunks()
	_stumps()
	_logs()
	_pines()
	_telegraph()
	_plants()
	_save()
	ter.free()
	get_tree().quit()


# ------------------------------------------------------------------ the plan
## The middle of the four rows of tank stones (z) at x.
static func stone_line(x: float) -> float:
	return 19.0 + 2.6 * sin(x * 0.045 + 0.6) + 1.4 * sin(x * 0.11)


static func _curve(points: Array) -> PackedVector2Array:
	var c := Curve2D.new()
	for i in points.size():
		var t: Vector2 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) / 6.0
		c.add_point(points[i], -t, t)
	c.bake_interval = 1.0
	return c.get_baked_points()


func _to_lane(i: int, p: Vector2) -> float:
	var best: float = INF
	for q in lanes[i]:
		best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


func _to_lanes(p: Vector2) -> float:
	var best: float = INF
	for i in lanes.size():
		best = minf(best, _to_lane(i, p))
	return best


func _on_lane(i: int, z: float) -> Vector2:
	var best := lanes[i][0]
	for q in lanes[i]:
		if absf(q.y - z) < absf(best.y - z):
			best = q
	return best


func _pole_places() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var z: float = POLE_FIRST_Z
	while z > -150.0:
		# (the nearest one stands farther aside: not in the middle of the Maxim's field of fire)
		out.append(Vector2((_on_lane(ROAD, z).x if z > -106.0 else 6.0) - POLE_BESIDE - (8.0 if z > 20.0 else 0.0), z))
		z -= POLE_EVERY
	return out


func _is_free(p: Vector2, radius: float, from_lanes: float) -> bool:
	if _to_lanes(p) < from_lanes or _in_crater(p):
		return false
	for t in taken:
		if Vector2(t.x, t.y).distance_to(p) < radius + t.z:
			return false
	return true


func _count(what: String) -> void:
	counts[what] = counts.get(what, 0) + 1
	if leave_out:
		counts[what + " left out"] = counts.get(what + " left out", 0) + 1
	leave_out = false


## Leave this one out if it is the `every`-th of its kind.
func _thin_out(what: String, every: int) -> void:
	counts[what + " seen"] = counts.get(what + " seen", 0) + 1
	leave_out = counts[what + " seen"] % every == 0


# ------------------------------------------------------------------ ground
func _dig_craters() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var poles := _pole_places()
	var tries: int = 0
	while craters.size() < CRATERS and tries < 4000:
		tries += 1
		var p := Vector2(r.randf_range(-105, 105), r.randf_range(-85, 43))
		var radius: float = r.randf_range(1.9, 3.6)
		var ok: bool = _to_lanes(p) >= radius + 2.6 and absf(p.y - stone_line(p.x)) >= radius + 4.5
		for c in craters:
			ok = ok and p.distance_to(Vector2(c.x, c.y)) >= radius + c.z + 1.0
		for pole in poles:
			ok = ok and p.distance_to(pole) >= radius * 1.5 + 0.8
		if ok:
			craters.append(Vector4(p.x, p.y, radius, radius * r.randf_range(0.24, 0.31)))


## Distance from a crater's middle in crater radii (1 = the edge); the edge is uneven, not a circle.
static func _crater_distance(c: Vector4, p: Vector2) -> float:
	var v := p - Vector2(c.x, c.y)
	var a: float = v.angle()
	return v.length() / c.z * (1.0 + 0.13 * sin(a * 2.0 + c.x) + 0.09 * sin(a * 3.0 + c.y * 1.7) + 0.05 * sin(a * 5.0 + c.x * 0.7))


func _in_crater(p: Vector2) -> bool:
	for c in craters:
		if _crater_distance(c, p) < 1.25:
			return true
	return false


func _shape_ground() -> void:
	var n: int = SIZE + 1
	data.points = n
	data.lift_mm.resize(n * n * 2)
	data.earth.resize(n * n)
	data.road.resize(n * n)
	for iz in n:
		for ix in n:
			var p := Vector2(ix - SIZE / 2.0, iz - SIZE / 2.0)
			var i: int = iz * n + ix
			data.lift_mm.encode_s16(i * 2, roundi(_lift(p) * 1000.0))
			var earth: float = 0.0
			for c in craters:
				if absf(p.x - c.x) < 9.0 and absf(p.y - c.y) < 9.0:
					earth = maxf(earth, (1.0 - smoothstep(0.80, 1.65, _crater_distance(c, p))) * 0.92)
			data.earth[i] = roundi(earth * 255.0)
			data.road[i] = roundi((1.0 - smoothstep(1.6, 3.1, _to_lane(ROAD, p))) * 255.0) if p.y < 50.0 and absf(p.x) < 25.0 else 0


func _lift(p: Vector2) -> float:
	if p.y > 58.0:
		return 0.0
	var h: float = folds.get_noise_2dv(p) * lerpf(0.45, 0.95, clampf((20.0 - p.y) / 60.0, 0.0, 1.0)) * smoothstep(-125.0, -100.0, p.y)
	h -= 0.30 * exp(-pow((p.y - stone_line(p.x) + 0.5) / 6.5, 2.0)) # the stones stand in a shallow dip: you see over them
	for c in craters:
		if absf(p.x - c.x) < 9.0 and absf(p.y - c.y) < 9.0:
			var d: float = _crater_distance(c, p)
			if d < 1.0:
				h -= c.w * (1.0 - d * d)
			if d < 2.0:
				h += 0.17 * exp(-pow((d - 1.15) / 0.27, 2.0)) # the thrown-up edge
	# The trench's flat strip must stay as it is: towards it all this fades out like the hills do.
	h *= smoothstep(0.0, 1.0, clampf((52.0 - p.y) / ter.blend_margin, 0.0, 1.0))
	h += RISE_M * pow(clampf((24.0 - p.y) / 126.0, 0.0, 1.0), 0.9) * smoothstep(-148.0, -112.0, p.y)
	h += 0.22 * smoothstep(50.0, 42.0, p.y) * smoothstep(-20.0, 10.0, p.y)
	return h * (1.0 - smoothstep(108.0, 149.0, absf(p.x))) # flat again at the sides of the map


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, ter.get_height(p.x, p.y) if p.y < 51.5 else 0.0, p.y)


# ------------------------------------------------------------------ stones
## One kind of stone: [triangles [corners, normals]]. A ball with flat faces cut off; tank stones are tall and pointed.
func _rock(tank_stone: bool, number: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = number * 31 + 5
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 5
	var arrays := ball.get_mesh_arrays()
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var cuts: Array = []
	for i in (7 if tank_stone else 5):
		var a: float = r.randf() * TAU
		var up: float = r.randf_range(-0.1, 0.75) if tank_stone else r.randf_range(0.0, 0.9)
		cuts.append([Vector3(cos(a), up, sin(a)).normalized(), r.randf_range(0.5, 0.8) if tank_stone else r.randf_range(0.75, 0.92)])
	var lean := Vector2(r.randf_range(-0.28, 0.28), r.randf_range(-0.15, 0.15))
	var bumps := FastNoiseLite.new()
	bumps.seed = number
	bumps.frequency = 0.9
	var top: float = r.randf_range(0.45, 0.85)
	var wide: float = r.randf_range(0.58, 0.78)
	var cap: float = r.randf_range(0.72, 1.0)
	var slant: float = r.randf_range(-0.55, 0.55)
	var points := PackedVector3Array()
	for c in corners:
		var v: Vector3 = c * (1.0 + bumps.get_noise_3dv(c * 1.3 + Vector3(0.01, 0, 0)) * (0.35 if tank_stone else 0.22))
		for cut: Array in cuts:
			v -= cut[0] * maxf(v.dot(cut[0]) - cut[1], 0.0)
		if tank_stone:
			var t: float = clampf((v.y + 0.2) / 1.1, 0.0, 1.0)
			var s: float = lerpf(1.0, top, pow(t, 1.7))
			v = Vector3(v.x * wide * s + lean.x * t, minf(v.y, cap + v.x * slant), v.z * 0.50 * s + lean.y * t)
		else:
			v = Vector3(v.x, v.y * 0.72, v.z * 0.82)
		points.append(v)
	var faces: Array = []
	var normals: Array[Vector3] = []
	for i in range(0, index.size(), 3):
		var a: Vector3 = points[index[i]]
		var b: Vector3 = points[index[i + 1]]
		var c: Vector3 = points[index[i + 2]]
		var n: Vector3 = -(b - a).cross(c - a)
		if n.length() < 0.0001 or maxf(a.y, maxf(b.y, c.y)) < -0.15:
			continue # (deep in the snow)
		faces.append([a, b, c])
		normals.append(n.normalized())
	# Round over gentle bends, sharp over hard edges.
	var out: Array = []
	for i in faces.size():
		var own: Array[Vector3] = []
		for k in 3:
			var sum := Vector3.ZERO
			for j in faces.size():
				if normals[i].dot(normals[j]) > (0.80 if tank_stone else 0.55):
					for q: Vector3 in faces[j]:
						if q.distance_squared_to(faces[i][k]) < 0.000001:
							sum += normals[j]
							break
			own.append(sum.normalized() if sum.length() > 0.01 else normals[i])
		out.append([faces[i], own])
	return out


## Puts a stone: its picture into the piece it belongs to, its shape into the data.
func _put_rock(rock: Array, key: String, at: Vector3, size: Vector3, turn: Vector2) -> void:
	var basis_now := Basis(Vector3.UP, turn.x) * Basis(Vector3.RIGHT, turn.y)
	var into: Array = _part("prop", at)
	var tint: float = rng.randf_range(0.25, 0.85)
	for face: Array in rock:
		var v: Array[Vector3] = []
		var n: Array[Vector3] = []
		var c: Array[Color] = []
		for k in 3:
			var q: Vector3 = basis_now * (face[0][k] * size) + at
			v.append(q)
			n.append((basis_now * (face[1][k] / size)).normalized())
			c.append(Color(clampf((q.y - at.y) / 0.8, 0.0, 1.0), tint, clampf(0.62 + (q.y - at.y) * 0.6, 0.62, 1.0), STONE))
		_triangle(into, v, n, c, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	if not _shape_index.has(key):
		var corners: Dictionary = {}
		for face: Array in rock:
			for q: Vector3 in face[0]:
				corners[(q * size).snappedf(0.01)] = true
		_shape_index[key] = data.rock_shapes.size()
		data.rock_shapes.append(PackedVector3Array(corners.keys()))
	data.rock_kind.append(_shape_index[key])
	data.rock_at.append(at)
	data.rock_turn.append(turn)

var _shape_index: Dictionary = {}
const STONE_SIZES: Array[Vector2] = [Vector2(0.80, 0.72), Vector2(0.87, 0.80), Vector2(0.94, 0.88), Vector2(1.01, 0.96)] # wide, high
const BOULDER_SIZES: Array[float] = [0.35, 0.50, 0.68, 0.86, 1.06]


## Four staggered rows, 2.7 m from stone to stone: ~1.7 m of free snow for a man, too narrow for a T-26 (2.4 m).
func _tank_stones(rocks: Array) -> void:
	var x: float = -118.0
	while x < 118.0:
		for row in 4:
			var px: float = x + (1.35 if row % 2 else 0.0) + rng.randf_range(-0.18, 0.18)
			var p := Vector2(px, stone_line(px) + (row - 1.5) * 2.5 + rng.randf_range(-0.2, 0.2))
			if rng.randf() < LOST_STONES or _to_lanes(p) < 2.95:
				continue
			var s: int = rng.randi() % STONE_SIZES.size()
			var kind: int = rng.randi() % rocks.size()
			var at: Vector3 = _ground(p) - Vector3(0, 0.06, 0)
			_put_rock(rocks[kind], "t%d_%d" % [kind, s], at, Vector3(STONE_SIZES[s].x, STONE_SIZES[s].y, STONE_SIZES[s].x),
					Vector2(rng.randf() * TAU, rng.randfn(0.0, 0.07)))
			taken.append(Vector3(p.x, p.y, 0.48))
			_walk_round(at, 0.48)
			_count("tank stones")
		x += 2.7
	# Beside each gap a few stones lie on their side, pushed away.
	for lane in lanes:
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var on: Vector2 = lane[0]
				for q in lane:
					if absf(q.y - (stone_line(q.x) + k * 5.0 - 3.0)) < absf(on.y - (stone_line(on.x) + k * 5.0 - 3.0)):
						on = q
				var p: Vector2 = on + Vector2(side * rng.randf_range(3.2, 3.9), rng.randf_range(-1.0, 1.0))
				if not _is_free(p, 0.55, 2.9):
					continue
				var kind: int = rng.randi() % rocks.size()
				_put_rock(rocks[kind], "t%d_2" % kind, _ground(p), Vector3(STONE_SIZES[2].x, STONE_SIZES[2].y, STONE_SIZES[2].x),
						Vector2(rng.randf() * TAU, 1.0))
				taken.append(Vector3(p.x, p.y, 0.6))
				_walk_round(_ground(p), 0.6)
				_count("tank stones")


func _boulders(rocks: Array) -> void:
	for g in BOULDER_GROUPS:
		var middle := Vector2(rng.randf_range(-120, 120), rng.randf_range(-100, 41))
		for k in rng.randi_range(1, 5):
			var p: Vector2 = middle + Vector2(rng.randfn(0.0, 2.2), rng.randfn(0.0, 1.8))
			var step: int = rng.randi_range(2, 4) if k == 0 else rng.randi_range(0, 3)
			if p.y > 26.0:
				step = 0 # nothing tall near the trench: it would hide the field
			var s: float = BOULDER_SIZES[step]
			if absf(p.y - stone_line(p.x)) < 6.0 or not _is_free(p, s + 1.15, s + 2.1):
				continue
			var kind: int = rng.randi() % rocks.size()
			var at: Vector3 = _ground(p) - Vector3(0, s * 0.12, 0)
			_put_rock(rocks[kind], "b%d_%d" % [kind, step], at, Vector3(s, s * 0.95, s), Vector2(rng.randf() * TAU, 0.0))
			_count("boulders")
			if s > 0.4:
				taken.append(Vector3(p.x, p.y, s * 0.82))
				_walk_round(at, s * 0.82)


# ------------------------------------------------------------------ wood
## A round piece of wood from `a` to `b`. `broken` = both the end's colour and its splinters (m).
func _wood(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, ground: float, tint: float, closed: bool = true, splinters: float = 0.0) -> void:
	if leave_out:
		return
	var into: Array = _part("prop", a)
	var along: Vector3 = b - a
	var length: float = along.length()
	along /= length
	var u: Vector3 = along.cross(Vector3.FORWARD if absf(along.z) < 0.8 else Vector3.RIGHT).normalized()
	var w: Vector3 = along.cross(u)
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	var out: Array[Vector3] = []
	for i in sides + 1:
		var an: float = TAU * (i % sides) / sides
		var d: Vector3 = u * cos(an) + w * sin(an)
		out.append(d)
		low.append(a + d * r0)
		high.append(b + d * r1 + along * (splinters * absf(sin(an * 1.5 + tint * 9.0))))
	var col := func(p: Vector3, what: float) -> Color: return Color(clampf((p.y - ground) / 0.8, 0.0, 1.0), tint, 1.0, what)
	var round_pictures: float = maxf(1.0, roundf(r0 * 10.0))
	for i in sides:
		var u0: float = round_pictures * i / sides
		var u1: float = round_pictures * (i + 1) / sides
		_triangle(into, [low[i], low[i + 1], high[i + 1]], [out[i], out[i + 1], out[i + 1]],
				[col.call(low[i], BARK), col.call(low[i + 1], BARK), col.call(high[i + 1], BARK)], [Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, length)])
		_triangle(into, [low[i], high[i + 1], high[i]], [out[i], out[i + 1], out[i]],
				[col.call(low[i], BARK), col.call(high[i + 1], BARK), col.call(high[i], BARK)], [Vector2(u0, 0), Vector2(u1, length), Vector2(u0, length)])
		if closed:
			_triangle(into, [b, high[i], high[i + 1]], [along, along, along],
					[col.call(b, BROKEN), col.call(high[i], BROKEN), col.call(high[i + 1], BROKEN)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


## Something you can hit.
func _solid(a: Vector3, b: Vector3, radius: float) -> void:
	if leave_out:
		return
	data.wood_from.append(a)
	data.wood_to.append(b)
	data.wood_radius.append(radius)


func _walk_round(at: Vector3, radius: float) -> void:
	data.walk_at.append(at)
	data.walk_size.append(Vector3(maxf(radius, 0.1), 0.0, 0.0))


## A long thing from `a` to `b` that soldiers walk round.
func _walk_along(a: Vector3, b: Vector3, half_width: float) -> void:
	if leave_out:
		return
	data.walk_at.append((a + b) * 0.5)
	data.walk_size.append(Vector3(Vector2(b.x - a.x, b.z - a.z).length() * 0.5, half_width, -atan2(b.z - a.z, b.x - a.x)))


func _twig(from: Vector3, angle: float, up: float, length: float, radius: float, tint: float) -> void:
	_wood(from, from + Vector3(cos(angle), up, sin(angle)) * length, radius, radius * 0.33, 3, -100.0, tint, false)


## Trunks with the top shot off: a splintered break, some broken branches, on some the top still hangs from it.
func _tall_trunks() -> void:
	var tries: int = 0
	while counts.get("tall trunks", 0) < TALL_TRUNKS and tries < 6000:
		tries += 1
		var p := Vector2(rng.randf_range(-128, 128), rng.randf_range(-106, 12))
		if rng.randf() > 0.55 + spread.get_noise_2d(p.x * 0.6 + 50.0, p.y * 0.6) * 1.8 or not _is_free(p, 1.6, 2.7):
			continue
		var height: float = rng.randf_range(2.4, 4.4) if rng.randf() < 0.6 else rng.randf_range(4.4, 7.5)
		var r: float = rng.randf_range(0.13, 0.21)
		var tint: float = rng.randf_range(0.2, 0.8)
		var foot: Vector3 = _ground(p)
		var a: Vector3 = foot - Vector3(0, 0.1, 0)
		var up := Vector3(rng.randfn(0.0, 0.05), 1.0, rng.randfn(0.0, 0.05)).normalized()
		var top: Vector3 = a + up * height
		_wood(a, top, r * 1.2, r * 0.72, 7, foot.y, tint, true, rng.randf_range(0.35, 0.8))
		for k in rng.randi_range(2, 4): # long splinters
			var an: float = rng.randf() * TAU
			var o: Vector3 = Vector3(cos(an), 0, sin(an)) * r * 0.45
			_wood(top + o - up * 0.1, top + o * 1.5 + up * rng.randf_range(0.4, 1.0), r * 0.28, 0.012, 3, foot.y, 0.9)
		for k in rng.randi_range(2, 7):
			_twig(a + up * height * rng.randf_range(0.4, 0.95), rng.randf() * TAU, rng.randf_range(-0.35, 0.25), rng.randf_range(0.3, 1.2), 0.032, tint)
		_solid(a, top, r)
		_walk_round(a, r)
		taken.append(Vector3(p.x, p.y, r))
		_count("tall trunks")
		if rng.randf() < 0.4:
			var an: float = rng.randf() * TAU
			var end := p + Vector2(cos(an), sin(an)) * height * rng.randf_range(0.68, 0.86)
			if _to_lanes(end) > 3.0 and _to_lanes((p + end) * 0.5) > 3.0 and not _in_crater(end):
				var tip: Vector3 = _ground(end) + Vector3(0, 0.08, 0)
				_wood(top - up * 0.15, tip, r * 0.68, 0.05, 6, foot.y, tint)
				for k in 6:
					_twig(top.lerp(tip, rng.randf_range(0.25, 0.95)), rng.randf() * TAU, rng.randf_range(0.1, 0.8), rng.randf_range(0.3, 0.9), 0.025, tint)
				_solid(top - up * 0.15, tip, r * 0.5)
				_walk_along(a, tip, 0.12)
				taken.append(Vector3((p.x + end.x) * 0.5, (p.y + end.y) * 0.5, p.distance_to(end) * 0.5))


func _stumps() -> void:
	var made: int = 0
	var tries: int = 0
	while made < STUMPS and tries < 9000:
		tries += 1
		var p := Vector2(rng.randf_range(-130, 130), rng.randf_range(-112, 46))
		# More towards the forest, in loose groups, few among the tank stones.
		if rng.randf() > lerpf(1.0, 0.30, smoothstep(-70.0, 40.0, p.y)) * (0.75 + spread.get_noise_2d(p.x * 0.7, p.y * 0.7 + 90.0) * 1.6):
			continue
		if absf(p.y - stone_line(p.x)) < 5.4 and rng.randf() < 0.7 or not _is_free(p, 0.4, 2.3):
			continue
		var thin: bool = rng.randf() < THIN_SHARE and p.y < 24.0
		var r: float = rng.randf_range(0.055, 0.10) if thin else rng.randf_range(0.11, 0.20)
		var height: float = rng.randf_range(0.8, 2.6) if thin else rng.randf_range(0.28, 0.6)
		if p.y > 28.0:
			height = minf(height, 0.30)
		if not thin and p.y < FAR_Z:
			_thin_out("far stumps", FAR_WOOD_LEFT_OUT)
		var foot: Vector3 = _ground(p)
		var a: Vector3 = foot - Vector3(0, 0.1, 0)
		var up := Vector3(rng.randfn(0.0, 0.07), 1.0, rng.randfn(0.0, 0.07)).normalized()
		var b: Vector3 = a + up * (height + 0.1)
		_wood(a, b, r * 1.25, r * (0.75 if thin else 0.95), 5 if thin else 6, foot.y, rng.randf(), true, height * 0.1 if thin else 0.0)
		_solid(a, b, r)
		if p.y > STUMPS_MATTER_Z:
			_walk_round(a, r)
		taken.append(Vector3(p.x, p.y, r))
		_count("thin broken trunks" if thin else "stumps")
		made += 1


func _logs() -> void:
	var tries: int = 0
	while counts.get("logs", 0) < LOGS and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-115, 115), rng.randf_range(-105, 40))
		var length: float = rng.randf_range(2.6, 7.0)
		var half: Vector2 = Vector2.from_angle(rng.randf() * TAU) * length * 0.5
		if absf(p.y - stone_line(p.x)) < 6.0 + length * 0.5:
			continue
		if not (_is_free(p, 1.0, 3.0) and _is_free(p + half, 0.9, 2.6) and _is_free(p - half, 0.9, 2.6)):
			continue
		if p.y < FAR_Z:
			_thin_out("far logs", FAR_WOOD_LEFT_OUT)
		var r: float = rng.randf_range(0.10, 0.19)
		var a: Vector3 = _ground(p - half) + Vector3(0, r * 0.6, 0)
		var b: Vector3 = _ground(p + half) + Vector3(0, r * 0.6 + (rng.randf_range(0.15, 0.5) if rng.randf() < 0.3 else 0.0), 0)
		var tint: float = rng.randf()
		var middle: Vector3 = a.lerp(b, 0.45) # two halves: a splintered break at each end
		_wood(middle, a, r * 0.86, r, 6, minf(a.y, b.y) - 0.1, tint, true, rng.randf_range(0.1, 0.45))
		_wood(middle, b, r * 0.86, r * 0.7, 6, minf(a.y, b.y) - 0.1, tint, true, rng.randf_range(0.1, 0.55))
		for k in rng.randi_range(0, 3):
			_twig(a.lerp(b, rng.randf_range(0.3, 0.95)), rng.randf() * TAU, 1.6, rng.randf_range(0.2, 0.45), 0.035, rng.randf())
		_solid(a, b, r * 0.85)
		_walk_along(a, b, r)
		taken.append(Vector3(p.x, p.y, length * 0.5))
		_count("logs")


## Whole pines at the forest's edge; out on the field bare trunks and pines broken in two (owner, 29 Dec 2026).
func _pines() -> void:
	var tries: int = 0
	while counts.get("whole pines", 0) < PINES and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-125, 125), rng.randf_range(-106, PINES_BEHIND_Z))
		if not _is_free(p, 4.0, 3.5):
			continue
		var tint: float = rng.randf_range(0.3, 0.8)
		var t: Array[Vector3] = _pine_trunk(p, rng.randf_range(8.0, 13.0), tint, 0.0)
		for k in 13:
			var up: float = lerpf(0.55, 0.98, k / 12.0)
			_crown_branch(t[1].lerp(t[2], up * 2.0 - 1.0), rng.randf() * TAU, rng.randf_range(1.5, 2.6) * lerpf(1.1, 0.55, k / 12.0))
		_count("whole pines")
	tries = 0
	while counts.get("bare pine trunks", 0) < BARE_PINES and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-122, 122), rng.randf_range(-76, 6))
		if not _is_free(p, 3.0, 3.5):
			continue
		var tint: float = rng.randf_range(0.3, 0.8)
		var t: Array[Vector3] = _pine_trunk(p, rng.randf_range(6.5, 10.0), tint, 0.6)
		for k in 9:
			var up: float = rng.randf_range(0.4, 0.95)
			_twig(t[1].lerp(t[2], up * 2.0 - 1.0) if up > 0.5 else t[0].lerp(t[1], up * 2.0), rng.randf() * TAU,
					rng.randf_range(-0.3, 0.4), rng.randf_range(0.3, 1.3), 0.03, tint)
		_count("bare pine trunks")
	tries = 0
	while counts.get("broken pines", 0) < BROKEN_PINES and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(-118, 118), rng.randf_range(-74, 4))
		var angle: float = rng.randf() * TAU
		var stands: float = rng.randf_range(2.2, 4.5)
		var from: Vector2 = p + Vector2.from_angle(angle) * rng.randf_range(0.8, 1.6) # the crown lies beside the trunk
		var to: Vector2 = from + Vector2.from_angle(angle + rng.randf_range(-0.3, 0.3)) * rng.randf_range(4.5, 6.5)
		var middle: Vector2 = (from + to) * 0.5
		if not (_is_free(p, 1.5, 3.2) and _is_free(middle, 3.0, 5.2) and _is_free(to, 1.0, 4.0)):
			continue
		var tint: float = rng.randf_range(0.3, 0.8)
		var foot: Vector3 = _ground(p)
		var a: Vector3 = foot - Vector3(0, 0.1, 0)
		var top: Vector3 = a + Vector3(rng.randfn(0.0, 0.1), stands, rng.randfn(0.0, 0.1))
		_wood(a, top, 0.19, 0.14, 6, foot.y, tint, true, 0.6)
		for k in 3:
			_wood(top - Vector3(0, 0.1, 0), top + Vector3(rng.randfn(0.0, 0.09), rng.randf_range(0.5, 1.1), rng.randfn(0.0, 0.09)), 0.045, 0.012, 3, foot.y, 0.9)
		_solid(a, top, 0.16)
		_walk_round(a, 0.2)
		var c: Vector3 = _ground(from) + Vector3(0, 0.22, 0)
		var d: Vector3 = _ground(to) + Vector3(0, 0.45, 0)
		_wood(d, c, 0.05, 0.13, 6, minf(c.y, d.y) - 0.2, tint, true, 0.5)
		for k in 11:
			_crown_branch(c.lerp(d, rng.randf_range(0.3, 1.0)), rng.randf() * TAU, rng.randf_range(0.8, 1.6))
		_solid(c, d, 0.11)
		_walk_along(c, d, 0.5)
		taken.append(Vector3(p.x, p.y, 0.3))
		taken.append(Vector3(middle.x, middle.y, from.distance_to(to) * 0.5))
		_count("broken pines")


## A tall, slightly bent trunk: returns foot, middle, top.
func _pine_trunk(p: Vector2, height: float, tint: float, splinters: float) -> Array[Vector3]:
	var foot: Vector3 = _ground(p)
	var a: Vector3 = foot - Vector3(0, 0.1, 0)
	var top: Vector3 = a + Vector3(rng.randfn(0.0, 0.4), height, rng.randfn(0.0, 0.4))
	var mid: Vector3 = a.lerp(top, 0.5) + Vector3(rng.randfn(0.0, 0.12), 0.0, rng.randfn(0.0, 0.12))
	_wood(a, mid, 0.18, 0.13, 6, foot.y, tint, false)
	_wood(mid, top, 0.13, 0.04 if splinters <= 0.0 else 0.08, 6, foot.y, tint, splinters > 0.0, splinters)
	_solid(a, mid, 0.15)
	_solid(mid, top, 0.09)
	_walk_round(a, 0.2)
	taken.append(Vector3(p.x, p.y, 0.2))
	return [a, mid, top]


## A pine branch with needles: two crossed pictures.
func _crown_branch(from: Vector3, angle: float, size: float) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	_branch(from, dir, Vector3.UP, size)
	_branch(from, dir, dir.cross(Vector3.UP).normalized() * 0.9 + Vector3(0, 0.3, 0), size)


func _telegraph() -> void:
	var tops: Array[Vector3] = []
	var poles := _pole_places()
	for i in poles.size():
		var foot: Vector3 = _ground(poles[i])
		var a: Vector3 = foot - Vector3(0, 0.2, 0)
		var leaning: bool = i == 1 # shot: no wires to it
		var up := Vector3(rng.randfn(0.0, 0.035), 1.0, rng.randfn(0.0, 0.035)).normalized()
		if leaning:
			up = Vector3(0.28, 1.0, 0.1).normalized()
		var top: Vector3 = a + up * 6.6
		_wood(a, top, 0.13, 0.09, 6, foot.y, 0.2)
		_solid(a, top, 0.11)
		_walk_round(a, 0.13)
		taken.append(Vector3(poles[i].x, poles[i].y, 0.13))
		if not leaning:
			var arm: Vector3 = top - up * 0.35
			_wood(arm - Vector3(0.75, 0, 0), arm + Vector3(0.75, 0, 0), 0.05, 0.05, 4, foot.y, 0.2)
			for x: float in [-0.65, -0.3, 0.3, 0.65]:
				_wood(arm + Vector3(x, 0.05, 0), arm + Vector3(x, 0.19, 0), 0.025, 0.025, 3, foot.y, 1.0, false)
		tops.append(Vector3.INF if leaning else top - up * 0.2)
		_count("telegraph poles")
	for i in tops.size() - 1:
		if tops[i] == Vector3.INF or tops[i + 1] == Vector3.INF:
			continue
		for x: float in [-0.65, 0.65]:
			var last: Vector3 = tops[i] + Vector3(x, 0, 0)
			for k in range(1, 9):
				var t: float = k / 8.0
				var q: Vector3 = tops[i].lerp(tops[i + 1], t) + Vector3(x, -2.8 * t * (1.0 - t), 0)
				_wood(last, q, 0.012, 0.012, 3, -100.0, 0.1, false)
				last = q


# ------------------------------------------------------------------ wire
## A fence on the Finnish side of the stones with an opening every 20 m and at every gap.
func _wire() -> void:
	var x: float = -112.0
	var last := Vector3.INF
	while x < 112.0:
		var p := Vector2(x, stone_line(x) + 7.0 + sin(x * 0.3) * 0.5)
		if fposmod(x + 6.0, 20.0) < 4.4 or _to_lanes(p) < 3.4 or rng.randf() < 0.06:
			last = Vector3.INF
		else:
			var foot: Vector3 = _ground(p)
			var up := Vector3(rng.randfn(0.0, 0.08), 1.0, rng.randfn(0.0, 0.08)).normalized()
			_wood(foot - Vector3(0, 0.1, 0), foot + up * 1.1, 0.045, 0.038, 4, foot.y, 0.25)
			taken.append(Vector3(p.x, p.y, 0.06))
			if last != Vector3.INF:
				_picture("wire", last + Vector3(0, 0.08, 0), foot + Vector3(0, 0.08, 0), 0.98, Rect2(0, 0, 1, 1), 0.5, 0.0)
				data.wire_from.append(last)
				data.wire_to.append(foot)
				_walk_along(last, foot, 0.08)
				_count("wire fences (3 m)")
			last = foot
		x += 2.9


## "Spanish riders": crossed poles with wire, beside the gaps.
func _barriers() -> void:
	for spec: Vector3 in [Vector3(-4.5, 21.5, 0.2), Vector3(-8.3, 20.4, 0.35), Vector3(10.2, 22.6, -0.3), Vector3(13.6, 21.0, -0.15),
			Vector3(-53.6, 19.2, 0.1), Vector3(-30.5, 21.8, 0.3), Vector3(33.6, 23.4, -0.25), Vector3(56.2, 24.4, -0.2),
			Vector3(59.6, 23.4, 0.1), Vector3(-57.4, 18.6, 0.3)]:
		var p := Vector2(spec.x, spec.y)
		if _to_lanes(p) < 3.2:
			continue
		var d := Vector3(cos(spec.z), 0.0, sin(spec.z))
		var side := Vector3(-d.z, 0.0, d.x)
		var c: Vector3 = _ground(p)
		_wood(c - d * 1.6 + Vector3(0, 0.62, 0), c + d * 1.6 + Vector3(0, 0.66, 0), 0.05, 0.045, 5, c.y, 0.3)
		for e: float in [-1.35, -0.1, 1.3]:
			for s: float in [-1.0, 1.0]:
				_wood(c + d * (e + rng.randfn(0.0, 0.06)) + side * 0.62 * s - Vector3(0, 0.05, 0),
						c + d * (e + rng.randfn(0.0, 0.06)) - side * 0.5 * s + Vector3(0, 1.22, 0), 0.05, 0.04, 5, c.y, rng.randf())
		_picture("wire", c - d * 1.5 + side * 0.3 + Vector3(0, 0.1, 0), c + d * 1.5 + side * 0.3 + Vector3(0, 0.1, 0), 1.0, Rect2(0, 0, 1, 1), 0.5, 0.0)
		data.wire_from.append(c - d * 1.6)
		data.wire_to.append(c + d * 1.6)
		_walk_along(c - d * 1.6, c + d * 1.6, 0.6)
		taken.append(Vector3(p.x, p.y, 1.6))
		_count("crossed-pole barriers")


# ------------------------------------------------------------------ plants
func _plants() -> void:
	var tries: int = 0
	while counts.get("grass", 0) < GRASS and tries < 30000:
		tries += 1
		var p := Vector2(rng.randf_range(-115, 115), rng.randf_range(-85, 16))
		if _to_lane(ROAD, p) < 2.4 or _in_crater(p) or p.y > stone_line(p.x) - PLANTS_FROM_STONES:
			continue
		var s: float = rng.randf_range(0.45, 0.95)
		_tuft(p, s * 1.25, s * 0.78, DRY_GRASS, 1.0)
		_count("grass")
	tries = 0
	while counts.get("bushes", 0) < BUSHES and tries < 9000:
		tries += 1
		var p := Vector2(rng.randf_range(-125, 125), rng.randf_range(-105, 16))
		if rng.randf() > 0.25 + spread.get_noise_2d(p.x * 0.8 + 300.0, p.y * 0.8) * 2.2 or _to_lanes(p) < 2.6 or _in_crater(p) \
				or p.y > stone_line(p.x) - PLANTS_FROM_STONES:
			continue
		counts["bush places seen"] = counts.get("bush places seen", 0) + 1
		leave_out = counts["bush places seen"] % BUSHES_KEPT != 0
		var s: float = rng.randf_range(BUSH_HEIGHT.x, BUSH_HEIGHT.y)
		_tuft(p, s * 1.15, s, BUSH if rng.randf() < 0.55 else BUSH_2, 1.0)
		_count("bushes")


## Two crossed pictures standing on the ground.
func _tuft(p: Vector2, width: float, height: float, picture: Rect2, fades: float) -> void:
	var foot: Vector3 = _ground(p) - Vector3(0, height * 0.10 + 0.02, 0)
	var an: float = rng.randf() * TAU
	var tint: float = rng.randf()
	var uv: Rect2 = picture.grow(-0.004)
	if rng.randf() < 0.5:
		uv = Rect2(uv.end.x, uv.position.y, -uv.size.x, uv.size.y) # mirrored
	for k in 2:
		var d := Vector3(cos(an + PI * k / 2.0), 0.0, sin(an + PI * k / 2.0)) * width * 0.5
		_picture("plants", foot - d, foot + d, height, uv, tint, fades)


## An upright picture from `a` to `b`, `height` tall.
func _picture(kind: String, a: Vector3, b: Vector3, height: float, uv: Rect2, tint: float, fades: float) -> void:
	_flat_picture(kind, a, b, Vector3(0, height, 0), uv, Color(0.0, tint, fades, 0.0))


func _branch(from: Vector3, dir: Vector3, up: Vector3, size: float) -> void:
	var a: Vector3 = from - up * size * 0.36
	_flat_picture("plants", a, a + dir * size, up * size, PINE_BRANCH.grow(-0.004), Color(1.0, rng.randf(), 0.0, 0.35))


func _flat_picture(kind: String, a: Vector3, b: Vector3, up: Vector3, uv: Rect2, c: Color) -> void:
	if leave_out:
		return
	var into: Array = _part(kind, a)
	var n: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP]
	var cc: Array[Color] = [c, c, c]
	var t0 := Vector2(uv.position.x, uv.end.y)
	var t1 := uv.end
	var t2 := Vector2(uv.end.x, uv.position.y)
	_triangle(into, [a, b, b + up], n, cc, [t0, t1, t2])
	_triangle(into, [a, b + up, a + up], n, cc, [t0, t2, uv.position])


# ------------------------------------------------------------------ meshes
func _part(kind: String, at: Vector3) -> Array:
	var column: int = clampi(floori(at.x / PIECE) + 2, 0, 3)
	var key: String = "%s_%s_%d" % [kind, "near" if at.z >= FAR_Z else "far", column + 1]
	if not parts.has(key):
		parts[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
	return parts[key]


func _triangle(into: Array, v: Array, n: Array, c: Array, uv: Array) -> void:
	var order: Array[int] = [0, 1, 2]
	if (v[1] - v[0]).cross(v[2] - v[0]).dot(n[0] + n[1] + n[2]) > 0.0:
		order = [0, 2, 1] # Godot: clockwise = the front
	for i in order:
		into[0].append(v[i])
		into[1].append(n[i])
		into[2].append(c[i])
		into[3].append(uv[i])


func _material(kind: String) -> ShaderMaterial:
	var path: String = MATERIALS + "field_%s.tres" % kind
	if ResourceLoader.exists(path):
		return load(path)
	var m := ShaderMaterial.new()
	if kind == "prop":
		m.shader = load("res://resources/shaders/field_prop.gdshader")
		m.set_shader_parameter("stone_texture", load("res://assets/textures/field_stone.png"))
		m.set_shader_parameter("bark_texture", load("res://assets/textures/bark.png"))
		m.set_shader_parameter("noise_texture", load("res://assets/textures/snow_mask.png"))
	else:
		m.shader = load("res://resources/shaders/field_plants.gdshader")
		m.set_shader_parameter("albedo_texture", load("res://assets/textures/field_%s.png" % kind))
		m.set_shader_parameter("texture_pixels", 1024.0 if kind == "plants" else 512.0)
	ResourceSaver.save(m, path)
	m.take_over_path(path)
	return m


func _save() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MODELS))
	var all: Dictionary = {}
	var names: PackedStringArray = []
	for key: String in parts:
		var kind: String = key.get_slice("_", 0)
		var p: Array = parts[key]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = p[0]
		arrays[Mesh.ARRAY_NORMAL] = p[1]
		arrays[Mesh.ARRAY_COLOR] = p[2]
		arrays[Mesh.ARRAY_TEX_UV] = p[3]
		var st := SurfaceTool.new()
		st.create_from_arrays(arrays)
		st.index() # equal corners are stored once
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		mesh.surface_set_material(0, _material(kind))
		var err: Error = ResourceSaver.save(mesh, MODELS + "field_%s.res" % key, ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("%s: %s" % [key, error_string(err)])
		all[kind] = all.get(kind, 0) + p[0].size() / 3
		names.append(key)
	var err: Error = ResourceSaver.save(data, DATA, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("field_data: %s" % error_string(err))
	names.sort()
	print("pieces: ", ", ".join(names))
	print("triangles: ", all)
	print("on the field: ", counts, ", craters: ", craters.size())
	print("stone shapes: %d, stones: %d, wood: %d, wire: %d, to walk round: %d" % [data.rock_shapes.size(), data.rock_at.size(),
			data.wood_from.size(), data.wire_from.size(), data.walk_at.size()])
