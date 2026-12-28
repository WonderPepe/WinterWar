extends Node
## L4: turns the output of tools/bunker/make_mesh.py (raw numbers in /tmp/bunker) into the game's files.
## Not part of the game; run again only when the bunker's shape or light changes (tools/bunker/README.md):
##   godot --headless --path . --script tools/run.gd -- tools/build_bunker.gd [work folder]
## Writes
##   assets/models/bunker/bunker_inside.res, bunker_outside.res   (one surface each)
##   assets/models/bunker/bunker_shadow.res   plain boxes: what throws the bunker's shadow (nobody sees them)
##   resources/materials/bunker_inside.tres, bunker_outside.tres  (only if they don't exist yet)
## and tidies the baked level parts around it (doing it twice changes nothing):
##   levels/baked/trench_mesh.res               the room's old flat log walls are taken out (logs stand there now)
##   levels/baked/snow_trench_lips / floor_drifts_mesh.res   no snow in the doorway (the plank floor lies there)
## Collision is NOT touched: the walls' shape is still levels/baked/bunker_shape.res + trench_shape.res.

const OUT := "res://assets/models/bunker/"
const MAT := "res://resources/materials/"
const DOORWAY := AABB(Vector3(0.40, -3.0, 61.55), Vector3(1.60, 3.6, 0.84)) ## world metres
const PASSAGE := AABB(Vector3(0.40, -3.0, 61.55), Vector3(1.60, 2.6, 2.35)) ## the short way from the trench to the door


func _ready() -> void:
	var work := "/tmp/bunker"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("/"):
			work = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for part: String in ["inside", "outside"]:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		var p := "%s/%s." % [work, part]
		arr[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes(p + "v").to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = FileAccess.get_file_as_bytes(p + "n").to_vector3_array()
		arr[Mesh.ARRAY_TANGENT] = FileAccess.get_file_as_bytes(p + "t").to_float32_array()
		arr[Mesh.ARRAY_TEX_UV] = FileAccess.get_file_as_bytes(p + "uv").to_vector2_array()
		arr[Mesh.ARRAY_COLOR] = FileAccess.get_file_as_bytes(p + "c").to_color_array()
		arr[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(p + "i").to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_name(0, "wood")
		mesh.surface_set_material(0, _material(part))
		var err := ResourceSaver.save(mesh, OUT + "bunker_%s.res" % part, ResourceSaver.FLAG_COMPRESS)
		print("bunker_%s.res: %d triangles (%s)" % [part, arr[Mesh.ARRAY_INDEX].size() / 3, error_string(err)])
	_shadow()
	_filter("trench_mesh", func(mat: Material, _c: Vector3) -> bool: return not mat.resource_path.ends_with("/bunker_logs.tres"))
	_filter("snow_trench_lips_mesh", func(_mat: Material, c: Vector3) -> bool: return not DOORWAY.has_point(c))
	_filter("snow_floor_drifts_mesh", func(_mat: Material, c: Vector3) -> bool: return not PASSAGE.has_point(c))
	get_tree().quit()


## The logs themselves throw no shadow (16 000 triangles twice); these ten boxes do, a little inside them.
func _shadow() -> void:
	var boxes: Array[AABB] = []
	for b: Array in [
			[-2.98, -0.66, -0.10, 1.12, -2.72, -2.28], [0.66, 2.98, -0.10, 1.12, -2.72, -2.28], # front wall beside the firing hole
			[-0.70, 0.70, -0.10, 0.075, -2.72, -2.28], [-0.70, 0.70, 0.58, 1.12, -2.72, -2.28], # below and above it
			[-2.96, -2.54, -0.10, 1.12, -2.72, 2.72], [2.54, 2.96, -0.10, 1.12, -2.72, 2.72], # side walls
			[-2.98, 0.44, -0.10, 1.12, 2.28, 2.72], [1.96, 2.98, -0.10, 1.12, 2.28, 2.72], # back wall beside the door
			[0.40, 2.00, 0.88, 1.12, 2.28, 2.72], [-3.28, 3.28, 1.12, 1.66, -3.0, 3.0]]: # above the door, the roof
		boxes.append(AABB(Vector3(b[0], b[2], b[4]), Vector3(b[1] - b[0], b[3] - b[2], b[5] - b[4])))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		var box := BoxMesh.new()
		box.size = b.size
		st.append_from(box, 0, Transform3D(Basis(), b.get_center()))
	var err := ResourceSaver.save(st.commit(), OUT + "bunker_shadow.res", ResourceSaver.FLAG_COMPRESS)
	print("bunker_shadow.res: %d boxes (%s)" % [boxes.size(), error_string(err)])


func _material(part: String) -> Material:
	var path := MAT + "bunker_%s.tres" % part
	if not ResourceLoader.exists(path):
		var m := ShaderMaterial.new()
		m.shader = load("res://resources/shaders/bunker_%s.gdshader" % part)
		m.set_shader_parameter("albedo_texture", load("res://assets/textures/bunker_wood.png"))
		m.set_shader_parameter("normal_texture", load("res://assets/textures/bunker_wood_normal.png"))
		ResourceSaver.save(m, path)
		m.take_over_path(path)
		return m
	return load(path)


## Keeps the triangles for which `keep(material, middle of the triangle)` is true; empty surfaces go.
## (These meshes lie at the level's origin, so their corners are world positions.)
func _filter(file: String, keep: Callable) -> void:
	var path := "res://levels/baked/%s.res" % file
	var old: ArrayMesh = load(path)
	var new := ArrayMesh.new()
	var gone := 0
	for s in old.get_surface_count():
		var arr := old.surface_get_arrays(s)
		var mat := old.surface_get_material(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var has_index: bool = arr[Mesh.ARRAY_INDEX] != null
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if has_index else PackedInt32Array(range(v.size()))
		var kept := PackedInt32Array()
		for i in range(0, ix.size(), 3):
			if keep.call(mat, (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0):
				kept.append_array([ix[i], ix[i + 1], ix[i + 2]])
			else:
				gone += 1
		if kept.is_empty():
			continue
		if kept.size() != ix.size():
			arr[Mesh.ARRAY_INDEX] = kept
		new.add_surface_from_arrays(old.surface_get_primitive_type(s), arr)
		var n := new.get_surface_count() - 1
		new.surface_set_material(n, mat)
		new.surface_set_name(n, old.surface_get_name(s))
	if gone > 0:
		ResourceSaver.save(new, path, ResourceSaver.FLAG_COMPRESS)
	print("%s: %d triangles taken out, %d surfaces" % [file, gone, new.get_surface_count()])
