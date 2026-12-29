@tool
class_name TerrainGenerator
extends StaticBody3D
## Builds the snowy ground: a grid of mesh tiles for drawing and a HeightMapShape3D for collision.
##
## Heights come from noise for now. Later you can put an image made from real
## elevation data into `heightmap` and the same code will use it instead.
## "@tool" means this script also runs inside the editor, so you can see the terrain there.
## The generated nodes are NOT saved into the scene file (it would be huge); they are
## rebuilt every time the scene opens.

@export_tool_button("Rebuild terrain") var rebuild_action: Callable = build

@export var size_m: int = 300 ## Width and depth of the square map, in metres (1 vertex per metre).
@export var noise: FastNoiseLite ## Random "hilliness" pattern.
@export var noise_amplitude: float = 4.0 ## How high the hills are (metres up and down).
@export var finnish_side_rise: float = 2.0 ## Ground behind the trench rises gently by this much.
@export var snow_material: Material
@export var edge_height: float = -0.3 ## Height at the map border; a flat "horizon" ground continues from here.
@export var edge_falloff_m: float = 25.0 ## Hills fade out over this distance near the border.
@export var horizon_size_m: float = 1500.0 ## How far the flat horizon ground reaches (hidden by fog).
## TR1: the drawn ground is cut into this many tiles per side, so Godot can skip the tiles that are
## outside the camera's view. Every tile keeps every 1 m point at its exact height (no simpler
## far-away versions), so the snow you see is always exactly where the collision ground is.
@export_range(1, 16) var tiles_per_side: int = 4

@export_group("Heightmap (real elevation data, later)")
@export var heightmap: Texture2D ## Grey image: black = lowest, white = highest. Leave empty to use noise.
@export var heightmap_min_m: float = 0.0
@export var heightmap_max_m: float = 20.0

@export_group("Frozen bog in front of the trench")
@export var bog_z_start: float = -120.0 ## Bog runs between these two Z values.
@export var bog_z_end: float = 40.0
@export var bog_flatness: float = 0.2 ## 0 = perfectly flat, 1 = as hilly as elsewhere.
@export var bog_height: float = -0.6 ## Bog sits a little lower than the trench line.

@export_group("Battlefield (F1)")
## Folds, craters and the road in front of the trench, made by tools/build_field.gd. Empty = the plain hills.
@export var field: FieldData
@export var field_ice: float = 0.25 ## How much of the bog's blown-clean ice still shows with the field on it.

@export_group("Trench earthworks")
## Area (x, z, width, depth) covered by the CSG "earth slab" of the trench.
## Inside it the ground is lowered to become the trench floor.
@export var trench_area: Rect2 = Rect2(-105, 52, 210, 18)
## L3: the earth strips of the two communication trenches that zigzag back from the line
## (same idea: inside them the ground is lowered to the trench floor).
@export var extra_trench_areas: Array[Rect2] = [Rect2(-47, 68, 14, 45.5), Rect2(33, 68, 14, 45.5)]
@export var trench_depth: float = 1.4 ## Trench floor is this far below the ground level (y = 0).
@export var blend_margin: float = 14.0 ## Metres over which hills fade into the flat trench area.

var _image: Image


func _ready() -> void:
	build()


## Returns the ground height (y) at a world x/z position. Other scripts
## (forest, snow drifts, enemies later) use this to place things on the ground.
func get_height(x: float, z: float) -> float:
	var natural: float = _natural_height(x, z)
	var outside: float = INF
	for r in _all_trench_areas():
		outside = minf(outside, _distance_outside(r, x, z))
	if outside <= 0.0:
		# Inside a slab: lowered floor, except the outermost edge (hidden inside the slab walls).
		return -trench_depth if _on_trench_floor(x, z) else 0.0
	var t: float = smoothstep(0.0, 1.0, outside / blend_margin)
	return lerpf(0.0, natural, t) + (field.lift_at(x, z) if field else 0.0)


## Rebuilds the mesh and the collision shape.
func build() -> void:
	if noise == null:
		noise = FastNoiseLite.new()
	_image = null
	if heightmap != null:
		_image = heightmap.get_image()
		if _image.is_compressed():
			_image.decompress()

	# Remove what we generated last time.
	for child in get_children():
		if child.has_meta("generated"):
			child.free()

	var n: int = size_m + 1           # vertices per side
	var half: float = size_m / 2.0
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in n:
		for ix in n:
			heights[iz * n + ix] = get_height(ix - half, iz - half)

	_add_mesh(heights, n, half)
	_add_collision(heights, n)
	_add_horizon(half)


func _all_trench_areas() -> Array[Rect2]:
	var list: Array[Rect2] = [trench_area]
	list.append_array(extra_trench_areas)
	return list


## Inside one of the earth slabs (not its outer 0.5 m edge): the ground is the trench floor here.
func _on_trench_floor(x: float, z: float) -> bool:
	for r in _all_trench_areas():
		if r.grow(-0.5).has_point(Vector2(x, z)):
			return true
	return false


func _natural_height(x: float, z: float) -> float:
	var h: float
	if _image != null:
		h = _sample_heightmap(x, z)
	else:
		h = noise.get_noise_2d(x, z) * noise_amplitude
	# Flatten the frozen bog.
	var bog_w: float = _bog_weight(z)
	h = lerpf(h, bog_height + h * bog_flatness, bog_w)
	# Finnish side (behind the trench, +z) rises a little.
	h += finnish_side_rise * smoothstep(trench_area.end.y, trench_area.end.y + 50.0, z)
	# Fade to a flat height at the border so the horizon ground fits seamlessly.
	var to_edge: float = size_m / 2.0 - maxf(absf(x), absf(z))
	return lerpf(edge_height, h, smoothstep(0.0, edge_falloff_m, to_edge))


func _bog_weight(z: float) -> float:
	return smoothstep(bog_z_start - 15.0, bog_z_start, z) * (1.0 - smoothstep(bog_z_end, bog_z_end + 15.0, z))


func _sample_heightmap(x: float, z: float) -> float:
	var u: float = clampf((x / size_m) + 0.5, 0.0, 1.0) * (_image.get_width() - 1)
	var v: float = clampf((z / size_m) + 0.5, 0.0, 1.0) * (_image.get_height() - 1)
	var value: float = _image.get_pixel(int(u), int(v)).r  # nearest pixel, good enough for now
	return lerpf(heightmap_min_m, heightmap_max_m, value)


func _distance_outside(r: Rect2, x: float, z: float) -> float:
	var dx: float = maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
	var dz: float = maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)


func _add_mesh(heights: PackedFloat32Array, n: int, half: float) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	uvs.resize(n * n)
	var shade_h := heights.duplicate()
	for iz in n:
		for ix in n:
			if _on_trench_floor(ix - half, iz - half):
				shade_h[iz * n + ix] = 0.0
	# Vertex colours tell the snow shader what is where:
	# red below 1 = ice on the bog, green below 1 = trampled, dirty snow (trench floor),
	# blue below 1 = earth of a crater, alpha below 1 = the road (F1).
	for iz in n:
		for ix in n:
			var i: int = iz * n + ix
			var x: float = ix - half
			var z: float = iz - half
			verts[i] = Vector3(x, heights[i], z)
			# Normal from the height difference of the neighbours (2 m apart). The drop to the
			# trench floor is left out (V2): it is hidden inside the earth slab, and it used to
			# tilt the light on the ground along the slab's edges, which showed as lines.
			var hl: float = shade_h[iz * n + maxi(ix - 1, 0)]
			var hr: float = shade_h[iz * n + mini(ix + 1, n - 1)]
			var hd: float = shade_h[maxi(iz - 1, 0) * n + ix]
			var hu: float = shade_h[mini(iz + 1, n - 1) * n + ix]
			normals[i] = Vector3(hl - hr, 2.0, hd - hu).normalized()
			# Icy patches on the bog (wind has blown the snow away), trampled snow in the trench.
			var patch: float = smoothstep(0.05, 0.35, noise.get_noise_2d(x * 3.0 + 500.0, z * 3.0))
			var ice: float = patch * _bog_weight(z) * 0.85
			var dirt: float = 0.7 if _on_trench_floor(x, z) else 0.0
			colors[i] = Color(1.0 - ice, 1.0 - dirt, 1.0)
			if field:
				var earth: float = field.earth[i] / 255.0
				colors[i] = Color(1.0 - ice * field_ice * (1.0 - earth), 1.0 - dirt, 1.0 - earth, 1.0 - field.road[i] / 255.0)
			uvs[i] = Vector2(x, z) * 0.25

	# Cut the grid into tiles. Neighbouring tiles share their edge row of points (same position,
	# normal and colour), so there are no cracks or light seams between them.
	var tiles := Node3D.new()
	tiles.name = "GroundTiles"
	tiles.set_meta("generated", true)
	add_child(tiles)
	var count: int = clampi(tiles_per_side, 1, size_m)
	for tz in count:
		for tx in count:
			var x0: int = roundi(float(tx) * size_m / count)
			var x1: int = roundi(float(tx + 1) * size_m / count)
			var z0: int = roundi(float(tz) * size_m / count)
			var z1: int = roundi(float(tz + 1) * size_m / count)
			var mi := MeshInstance3D.new()
			mi.name = "Tile_%d_%d" % [tx, tz]
			mi.mesh = _tile_mesh(verts, normals, colors, uvs, n, x0, x1, z0, z1)
			# The gentle ground hardly casts visible shadows, but drawing its triangles again
			# into the shadow map is expensive - so it only receives shadows.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tiles.add_child(mi)


## One tile: the grid points x0..x1, z0..z1 (grid indices, both ends included) of the whole map.
## Built straight from arrays, so it has no LOD versions (Godot only makes those on import).
func _tile_mesh(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, n: int, x0: int, x1: int, z0: int, z1: int) -> ArrayMesh:
	var w: int = x1 - x0 + 1
	var d: int = z1 - z0 + 1
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tc := PackedColorArray()
	var tu := PackedVector2Array()
	tv.resize(w * d)
	tn.resize(w * d)
	tc.resize(w * d)
	tu.resize(w * d)
	for iz in d:
		for ix in w:
			var src: int = (z0 + iz) * n + x0 + ix
			var dst: int = iz * w + ix
			tv[dst] = verts[src]
			tn[dst] = normals[src]
			tc[dst] = colors[src]
			tu[dst] = uvs[src]
	var indices := PackedInt32Array()
	indices.resize((w - 1) * (d - 1) * 6)
	var k: int = 0
	for iz in d - 1:
		for ix in w - 1:
			var a: int = iz * w + ix
			var b: int = a + 1
			var c: int = a + w
			var e: int = c + 1
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
			indices[k + 3] = b; indices[k + 4] = e; indices[k + 5] = c
			k += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tv
	arrays[Mesh.ARRAY_NORMAL] = tn
	arrays[Mesh.ARRAY_COLOR] = tc
	arrays[Mesh.ARRAY_TEX_UV] = tu
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, snow_material)
	return mesh


func _add_collision(heights: PackedFloat32Array, n: int) -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.name = "GroundCollision"
	cs.shape = shape
	cs.set_meta("generated", true)
	add_child(cs)


## A flat ring of snow around the map so you never see the edge of the world.
## It has no collision; invisible walls in the level keep players inside.
func _add_horizon(half: float) -> void:
	var far: float = horizon_size_m
	var y: float = edge_height
	# Four rectangles around the map: (min x, min z, max x, max z)
	var rects: Array[Rect2] = [
		Rect2(-far, -far, 2.0 * far, far - half),   # north strip
		Rect2(-far, half, 2.0 * far, far - half),   # south strip
		Rect2(-far, -half, far - half, 2.0 * half), # west strip
		Rect2(half, -half, far - half, 2.0 * half), # east strip
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_color(Color.WHITE)
	for r in rects:
		var a := Vector3(r.position.x, y, r.position.y)
		var b := Vector3(r.end.x, y, r.position.y)
		var c := Vector3(r.position.x, y, r.end.y)
		var d := Vector3(r.end.x, y, r.end.y)
		for v in [a, b, c, b, d, c]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "HorizonMesh"
	mi.mesh = st.commit()
	mi.material_override = snow_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("generated", true)
	add_child(mi)
