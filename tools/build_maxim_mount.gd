extends Node
## W4 (owner, 23 Dec 2026: "the Maxim does not need wheels in the bunker"): builds the Maxim's mount –
## the Finnish M/21 tripod on a gun table, with spare belt boxes and a cooling-water can on the shelf.
## Not part of the game; run again only to change the mount's shape:
##   godot --headless --path . --script tools/run.gd -- tools/build_maxim_mount.gd
## Writes two meshes (used by scenes/weapons/maxim_mg.tscn), one material for both = 2 draw calls:
##   maxim_mount.res   table, tripod, boxes, step (stands still; the gun's own space, 0 = the gun's place)
##   maxim_cradle.res  the cradle, the band round the water jacket, the elevating screw (turns with `Pivot`)
##   maxim_belt_empty.res  W4b: one empty loop of the belt (the model's own fired piece without its brass case)
## The front wall's inner face is at z = -0.10 and the firing slit's sill at y = 0.238: everything that stands
## still must stay behind / below them. Sizes in metres.

const OUT: String = "res://assets/models/weapons/maxim_mount/"
const PIVOT_Y: float = 0.28755 ## `Pivot` in maxim_mg.tscn
const FLOOR: float = -1.262
const TOP: float = -0.13 ## the table's top
# Vertex colours (× the texture)
const PLANK := Color(0.62, 0.47, 0.33)
const LOG := Color(0.45, 0.33, 0.23)
const OLIVE := Color(0.27, 0.31, 0.2)
const DARK := Color(0.15, 0.155, 0.155)
const STEEL := Color(0.52, 0.53, 0.54)

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_rng.seed = 1939
	_table()
	_tripod()
	_belt_box()
	_save("maxim_mount", true)
	_cradle()
	_save("maxim_cradle", false)
	_empty_belt()
	get_tree().quit()


# ------------------------------------------------------------------ the parts
func _table() -> void:
	for k in 4: # four thick planks, from the wall to the gunner
		var col: Color = PLANK * _rng.randf_range(0.85, 1.1)
		_box(Vector3(0.05 + _rng.randf_range(-0.012, 0.012), TOP - 0.025, -0.003 + k * 0.177), Vector3(1.0, 0.05, 0.171), col, 0.006)
	for x: float in [-0.36, 0.46]:
		for z: float in [-0.02, 0.54]:
			_rod(Vector3(x, FLOOR, z), Vector3(x, TOP - 0.05, z), 0.062, 0.056, LOG * _rng.randf_range(0.9, 1.1), 12, true)
		_box(Vector3(x, FLOOR + 0.3, 0.26), Vector3(0.07, 0.07, 0.5), LOG, 0.006)
		_rod(Vector3(x, FLOOR + 0.42, 0.02), Vector3(x, TOP - 0.12, 0.5), 0.028, 0.026, LOG * 0.95, 8, true) # brace
	for z: float in [-0.02, 0.54]:
		_box(Vector3(0.05, TOP - 0.11, z), Vector3(0.94, 0.12, 0.07), LOG, 0.008)
	for k in 3: # the shelf
		_box(Vector3(0.05, FLOOR + 0.348, 0.1 + k * 0.165), Vector3(0.9, 0.026, 0.158), PLANK * _rng.randf_range(0.7, 0.85), 0.004)
	_box(Vector3(0.0, FLOOR + 0.145, 0.85), Vector3(0.8, 0.05, 0.46), PLANK * 0.85, 0.008) # the gunner's step
	for x: float in [-0.32, 0.32]:
		_box(Vector3(x, FLOOR + 0.06, 0.85), Vector3(0.1, 0.12, 0.42), LOG, 0.006)
	# On the shelf: spare belts and the cooling water.
	var shelf: float = FLOOR + 0.361
	for k in 3:
		_spare_box(Vector3(-0.23 + k * 0.155, shelf, 0.27 + _rng.randf_range(-0.02, 0.02)))
	_water_can(Vector3(0.33, shelf, 0.27))


func _spare_box(at: Vector3) -> void:
	var col: Color = OLIVE * _rng.randf_range(0.9, 1.12)
	_box(at + Vector3(0, 0.105, 0), Vector3(0.115, 0.21, 0.35), col, 0.005)
	_box(at + Vector3(0, 0.221, 0), Vector3(0.123, 0.022, 0.358), col * 0.92, 0.005) # lid
	_box(at + Vector3(0, 0.185, 0.18), Vector3(0.03, 0.06, 0.01), DARK, 0.002) # catch
	for z: float in [-0.05, 0.05]:
		_rod(at + Vector3(0, 0.23, z), at + Vector3(0, 0.255, z), 0.005, 0.005, DARK, 6)
	_rod(at + Vector3(0, 0.255, -0.055), at + Vector3(0, 0.255, 0.055), 0.007, 0.007, DARK, 6)


func _water_can(at: Vector3) -> void:
	_rod(at, at + Vector3(0, 0.2, 0), 0.085, 0.085, OLIVE * 1.05, 18)
	_rod(at + Vector3(0, 0.2, 0), at + Vector3(0, 0.245, 0), 0.085, 0.035, OLIVE * 1.05, 18)
	_rod(at + Vector3(0, 0.245, 0), at + Vector3(0, 0.27, 0), 0.032, 0.032, DARK, 12) # cap
	for y: float in [0.012, 0.1, 0.19]:
		_rod(at + Vector3(0, y - 0.006, 0), at + Vector3(0, y + 0.006, 0), 0.0885, 0.0885, OLIVE * 0.85, 18) # hoops
	_rod(at + Vector3(0.05, 0.215, 0.05), at + Vector3(0.1, 0.275, 0.1), 0.014, 0.01, OLIVE, 8) # spout
	_ring(at + Vector3(0, 0.24, 0), 0.055, 0.005, DARK, Basis(Vector3.UP, PI / 4)) # carrying handle


func _tripod() -> void:
	var hub := Vector3(0, 0.09, 0)
	_rod(hub + Vector3(0, -0.055, 0), hub + Vector3(0, 0.05, 0), 0.05, 0.042, OLIVE, 16)
	_rod(hub + Vector3(0, 0.05, 0), hub + Vector3(0, 0.082, 0), 0.056, 0.056, DARK, 16) # the turning head
	for s: float in [-1.0, 1.0]:
		var a := hub + Vector3(s * 0.04, -0.005, -0.018)
		var foot := Vector3(s * 0.385, TOP + 0.014, -0.045)
		_rod(a, foot, 0.022, 0.017, OLIVE, 12)
		_foot(foot)
		_rod(a.lerp(foot, 0.06), a.lerp(foot, 0.14), 0.028, 0.027, DARK, 12) # clamp
		# The metal grip loop for carrying (M/21).
		var along := (foot - a).normalized()
		var up := Vector3(0, 0, 1).cross(along).normalized() * s
		_ring(a.lerp(foot, 0.62) + up * 0.02, 0.036, 0.0055, DARK, Basis(along, up, along.cross(up)))
	var rear := Vector3(0, TOP + 0.014, 0.575)
	var r0 := hub + Vector3(0, -0.02, 0.03)
	_rod(r0, r0.lerp(rear, 0.62), 0.027, 0.025, OLIVE, 12)
	_rod(r0.lerp(rear, 0.6), rear, 0.018, 0.018, STEEL, 12) # the telescoping part
	_rod(r0.lerp(rear, 0.575), r0.lerp(rear, 0.635), 0.033, 0.033, DARK, 12)
	_rod(r0.lerp(rear, 0.605) + Vector3(0.02, 0, 0), r0.lerp(rear, 0.605) + Vector3(0.07, 0, 0), 0.006, 0.006, STEEL, 6) # its locking lever
	_foot(rear)
	# The traverse arc: the cradle's screw slides along it when the gun turns (±21°).
	_arc(Vector3(0, 0.062, 0), 0.325, 0.36, 0.012, 0.45, OLIVE)
	for s: float in [-1.0, 1.0]:
		_rod(hub + Vector3(s * 0.03, -0.02, 0.03), Vector3(s * 0.142, 0.054, 0.305), 0.011, 0.01, OLIVE, 8)


func _foot(at: Vector3) -> void:
	_rod(at + Vector3(0, -0.014, 0), at + Vector3(0, -0.002, 0), 0.044, 0.04, DARK, 14)
	_rod(at + Vector3(0, -0.004, 0), at + Vector3(0, 0.012, 0), 0.026, 0.02, DARK, 10)


## The open box the belt comes out of. (Under the belt: x ≈ 0.12, z ≈ 0.03.)
func _belt_box() -> void:
	var c := Vector3(0.212, TOP, 0.062)
	var h: float = 0.335
	for s: float in [-1.0, 1.0]:
		_box(c + Vector3(s * 0.102, h / 2.0, 0), Vector3(0.01, h, 0.124), OLIVE, 0.002)
		_box(c + Vector3(0, h / 2.0, s * 0.058), Vector3(0.2, h, 0.01), OLIVE, 0.002)
	_box(c + Vector3(0, h * 0.45, 0), Vector3(0.196, 0.01, 0.11), DARK * 0.5, 0.0) # (dark inside)
	for y: float in [0.14, 0.86]:
		for s: float in [-1.0, 1.0]:
			_box(c + Vector3(s * 0.1075, h * y, 0), Vector3(0.004, 0.02, 0.128), DARK, 0.0)
			_box(c + Vector3(0, h * y, s * 0.0635), Vector3(0.219, 0.02, 0.004), DARK, 0.0)
	_box(c + Vector3(0.143, h - 0.055, 0), Vector3(0.012, 0.125, 0.122), OLIVE * 0.95, 0.002, Vector3(0, 0, 0.5)) # the lid, hanging open


## In `Pivot`'s space (0 = where the gun turns), so it turns and tilts with the gun.
func _cradle() -> void:
	var o := Vector3(0, -PIVOT_Y, 0)
	_rod(o + Vector3(0, 0.337, -0.172), o + Vector3(0, 0.337, -0.14), 0.064, 0.064, DARK, 24) # the band round the water jacket
	_box(o + Vector3(0, 0.271, -0.122), Vector3(0.042, 0.02, 0.1), DARK, 0.002)
	_box(o + Vector3(0, 0.232, -0.078), Vector3(0.05, 0.09, 0.016), DARK, 0.002)
	for s: float in [-1.0, 1.0]:
		_box(o + Vector3(s * 0.036, 0.203, 0.15), Vector3(0.011, 0.044, 0.46), OLIVE, 0.002)
		_rod(o + Vector3(s * 0.04, 0.205, 0.0), o + Vector3(s * 0.05, 0.205, 0.0), 0.017, 0.017, DARK, 10)
	_box(o + Vector3(0, 0.184, 0.15), Vector3(0.076, 0.01, 0.46), OLIVE * 0.9, 0.0)
	_box(o + Vector3(0, 0.156, 0.16), Vector3(0.056, 0.046, 0.11), OLIVE, 0.004) # the spare-bolt box
	_rod(o + Vector3(0, 0.026, 0.342), o + Vector3(0, 0.185, 0.342), 0.012, 0.012, STEEL, 10) # elevating screw
	_rod(o + Vector3(0, 0.14, 0.342), o + Vector3(0, 0.18, 0.342), 0.021, 0.021, DARK, 10)
	_rod(o + Vector3(0, 0.104, 0.342), o + Vector3(0, 0.114, 0.342), 0.046, 0.046, DARK, 18) # its hand wheel
	for k in 4:
		var d := Vector3(cos(k * PI / 2.0), 0, sin(k * PI / 2.0)) * 0.038
		_rod(o + Vector3(0, 0.114, 0.342) + d, o + Vector3(0, 0.124, 0.342) + d, 0.007, 0.006, STEEL, 6)


## W4b (owner: "bullets are still in the belt when it has been fired"): a Maxim pulls every cartridge out of
## the belt, so on the left the belt comes out EMPTY. The model's fired piece has a brass case in its loop: only the
## grey loop is kept (told apart by the texture's colour under each triangle). The gun gives it the material.
func _empty_belt() -> void:
	var model: Node = load("res://assets/models/weapons/maxim/model.gltf").instantiate()
	var piece := model.find_child("pociskpusty_23", true, false).get_child(0) as MeshInstance3D
	var src: Array = piece.mesh.surface_get_arrays(0)
	var img: Image = ((piece.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var uvs: PackedVector2Array = src[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kept: int = 0
	for t in range(0, index.size(), 3):
		var uv: Vector2 = (uvs[index[t]] + uvs[index[t + 1]] + uvs[index[t + 2]]) / 3.0
		var c: Color = img.get_pixelv(Vector2i(uv.posmod(1.0) * Vector2(img.get_size() - Vector2i.ONE)))
		if c.r - c.b > 0.12:
			continue # brass
		kept += 1
		for k in 3:
			var i: int = index[t + k]
			st.set_normal(src[Mesh.ARRAY_NORMAL][i])
			st.set_uv(uvs[i])
			st.add_vertex(src[Mesh.ARRAY_VERTEX][i])
	st.index()
	st.generate_tangents()
	var err: int = ResourceSaver.save(st.commit(), OUT + "maxim_belt_empty.res", ResourceSaver.FLAG_COMPRESS)
	print("maxim_belt_empty: %d of %d triangles kept, saved %s" % [kept, index.size() / 3, error_string(err)])
	model.free()


# ------------------------------------------------------------------ shapes
## A UV strip for a new face: `u` along the grain (1 m = the whole picture, tiles), `v` stays inside the wood
## (upper) or the paint (lower) half.
func _strip(col: Color, width: float) -> Vector2:
	var wood: bool = col.r > col.b * 1.6
	var room: float = maxf(0.46 - width, 0.0)
	return Vector2(_rng.randf(), (0.02 if wood else 0.52) + _rng.randf() * room)


func _vertex(p: Vector3, n: Vector3, uv: Vector2, col: Color) -> int:
	_v.append(p)
	_n.append(n)
	_uv.append(uv)
	_c.append(Color(clampf(col.r, 0, 1), clampf(col.g, 0, 1), clampf(col.b, 0, 1)))
	return _v.size() - 1


## Clockwise seen from outside (Godot's front face).
func _tri(a: int, b: int, c: int) -> void:
	var face := (_v[c] - _v[a]).cross(_v[b] - _v[a])
	if face.dot(_n[a] + _n[b] + _n[c]) < 0.0:
		_i.append_array([a, c, b])
	else:
		_i.append_array([a, b, c])


## A box with small rounded-looking edges (`bevel`): six faces, and strips between them that share the faces'
## vertices, so the light runs softly over the edge.
func _box(c: Vector3, size: Vector3, col: Color, bevel: float, euler := Vector3.ZERO) -> void:
	var basis := Basis.from_euler(euler)
	var h := size / 2.0
	var grain: int = size.max_axis_index()
	var ids := {} # [axis, sign, corner signs of the other two] -> vertex
	for axis in 3:
		var a: int = (axis + 1) % 3
		var b: int = (axis + 2) % 3
		var u_axis: int = a if (a == grain or (b != grain and size[a] >= size[b])) else b
		var v_axis: int = b if u_axis == a else a
		for s: int in [-1, 1]:
			var n := Vector3.ZERO
			n[axis] = s
			var start: Vector2 = _strip(col, size[v_axis])
			for sa: int in [-1, 1]:
				for sb: int in [-1, 1]:
					var p := Vector3.ZERO
					p[axis] = s * h[axis]
					p[a] = sa * (h[a] - bevel)
					p[b] = sb * (h[b] - bevel)
					var uv := start + Vector2(p[u_axis] + h[u_axis], minf(p[v_axis] + h[v_axis], 0.45))
					var key := Vector3i.ZERO
					key[axis] = s
					key[a] = sa
					key[b] = sb
					ids[[axis, key]] = _vertex(c + basis * p, basis * n, uv, col)
			var q := []
			for pair: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var key := Vector3i.ZERO
				key[axis] = s
				key[a] = pair.x
				key[b] = pair.y
				q.append(ids[[axis, key]])
			_tri(q[0], q[1], q[2])
			_tri(q[0], q[2], q[3])
	if bevel <= 0.0:
		return
	for axis in 3: # the twelve edges (each runs along `axis`)
		var a: int = (axis + 1) % 3
		var b: int = (axis + 2) % 3
		for sa: int in [-1, 1]:
			for sb: int in [-1, 1]:
				var k0 := Vector3i.ZERO
				k0[axis] = -1
				k0[a] = sa
				k0[b] = sb
				var k1 := k0
				k1[axis] = 1
				_tri(ids[[a, k0]], ids[[a, k1]], ids[[b, k1]])
				_tri(ids[[a, k0]], ids[[b, k1]], ids[[b, k0]])
	for x: int in [-1, 1]: # the eight corners
		for y: int in [-1, 1]:
			for z: int in [-1, 1]:
				var k := Vector3i(x, y, z)
				_tri(ids[[0, k]], ids[[1, k]], ids[[2, k]])


## A round bar from `a` (radius ra) to `b` (radius rb) with flat ends.
func _rod(a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides: int, log_ends := false) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var length: float = a.distance_to(b)
	var around: float = minf(TAU * maxf(ra, rb), 0.45)
	var start: Vector2 = _strip(col, around)
	var tilt: float = (ra - rb) / length
	var first: int = _v.size()
	for k in sides + 1:
		var t: float = TAU * k / sides
		var out := x * cos(t) + z * sin(t)
		var n := (out + y * tilt).normalized()
		var v: float = around * k / sides
		_vertex(a + out * ra, n, start + Vector2(0, v), col)
		_vertex(b + out * rb, n, start + Vector2(length, v), col)
	for k in sides:
		var i: int = first + k * 2
		_tri(i, i + 1, i + 3)
		_tri(i, i + 3, i + 2)
	for end: int in [0, 1]:
		var n: Vector3 = y if end == 1 else -y
		var r: float = rb if end == 1 else ra
		var at: Vector3 = b if end == 1 else a
		var c_end: Color = col * 1.25 if log_ends else col
		var uv0: Vector2 = _strip(col, minf(r * 2.0, 0.4)) + Vector2(r, r)
		var f: int = _v.size()
		for k in sides:
			var t: float = TAU * k / sides
			_vertex(at + (x * cos(t) + z * sin(t)) * r, n, uv0 + Vector2(cos(t), sin(t)) * r, c_end)
		for k in range(1, sides - 1):
			_tri(f, f + k, f + k + 1)


## A ring in the basis' x/y plane.
func _ring(c: Vector3, radius: float, thick: float, col: Color, basis: Basis) -> void:
	var around: int = 16
	var sides: int = 6
	var start: Vector2 = _strip(col, 0.04)
	var first: int = _v.size()
	for k in around + 1:
		var t: float = TAU * k / around
		var out := basis.x * cos(t) + basis.y * sin(t)
		for j in sides + 1:
			var w: float = TAU * j / sides
			var n := (out * cos(w) + basis.z * sin(w)).normalized()
			_vertex(c + out * radius + n * thick, n, start + Vector2(radius * t, 0.035 * j / sides), col)
	for k in around:
		for j in sides:
			var i: int = first + k * (sides + 1) + j
			_tri(i, i + 1, i + sides + 2)
			_tri(i, i + sides + 2, i + sides + 1)


## A flat curved bar round `c` (towards +z), from -half to +half radians.
func _arc(c: Vector3, r0: float, r1: float, height: float, half: float, col: Color) -> void:
	var parts: int = 14
	var start: Vector2 = _strip(col, 0.05)
	for face in 4: # top, bottom, inner, outer
		var first: int = _v.size()
		for k in parts + 1:
			var t: float = lerpf(-half, half, float(k) / parts)
			var out := Vector3(sin(t), 0, cos(t))
			var up := Vector3(0, height / 2.0, 0)
			var pair: Array = [[out * r0 + up, out * r1 + up, Vector3.UP], [out * r0 - up, out * r1 - up, Vector3.DOWN],
					[out * r0 - up, out * r0 + up, -out], [out * r1 - up, out * r1 + up, out]][face]
			_vertex(c + pair[0], pair[2], start + Vector2(t * r1, 0), col)
			_vertex(c + pair[1], pair[2], start + Vector2(t * r1, 0.035), col)
		for k in parts:
			var i: int = first + k * 2
			_tri(i, i + 1, i + 3)
			_tri(i, i + 3, i + 2)


## Shade that never moves, baked into the vertex colours: under the table top and near the floor.
func _shade(p: Vector3) -> float:
	var s: float = 1.0
	if p.y < TOP - 0.045 and p.z < 0.64:
		s = lerpf(0.74, 0.95, clampf((TOP - 0.05 - p.y) / 0.8, 0.0, 1.0))
	return s * lerpf(0.72, 1.0, clampf((p.y - FLOOR) / 0.25, 0.0, 1.0))


func _save(file: String, shaded: bool) -> void:
	if shaded:
		for k in _v.size():
			var s: float = _shade(_v[k])
			_c[k] = Color(_c[k].r * s, _c[k].g * s, _c[k].b * s)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, load("res://resources/materials/maxim_mount.tres"))
	var err: int = ResourceSaver.save(mesh, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s: %d triangles, %d vertices, box %s, saved %s" % [file, _i.size() / 3, _v.size(), mesh.get_aabb(), error_string(err)])
	_v.clear()
	_n.clear()
	_uv.clear()
	_c.clear()
	_i.clear()
