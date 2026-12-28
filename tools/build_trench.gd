extends Node
## L5: turns the output of tools/trench/make_mesh.py (raw numbers in /tmp/trench_l5) into the game's files.
## Not part of the game; run again only when the trench's picture changes (tools/trench/README.md):
##   godot --headless --path . --script tools/run.gd -- tools/build_trench.gd [work folder]
## Writes assets/models/trench/trench_01 … 12.res (two surfaces each: earth, wood), the two materials if they don't
## exist yet, and takes the old flat log walls out of levels/baked/trench_mesh.res (ground and ramps stay in it).
## Collision and navmesh are NOT touched.

const OUT := "res://assets/models/trench/"
const MAT := "res://resources/materials/"
const PIECES := 12


func _ready() -> void:
	var work := "/tmp/trench_l5"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("/"):
			work = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var all := 0
	for k in PIECES:
		var mesh := ArrayMesh.new()
		for part: String in ["earth", "wood"]:
			var p := "%s/%02d_%s." % [work, k, part]
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes(p + "v").to_vector3_array()
			arr[Mesh.ARRAY_NORMAL] = FileAccess.get_file_as_bytes(p + "n").to_vector3_array()
			arr[Mesh.ARRAY_TANGENT] = FileAccess.get_file_as_bytes(p + "t").to_float32_array()
			arr[Mesh.ARRAY_TEX_UV] = FileAccess.get_file_as_bytes(p + "uv").to_vector2_array()
			arr[Mesh.ARRAY_COLOR] = FileAccess.get_file_as_bytes(p + "c").to_color_array()
			arr[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(p + "i").to_int32_array()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			mesh.surface_set_name(mesh.get_surface_count() - 1, part)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _material(part))
			all += arr[Mesh.ARRAY_INDEX].size() / 3
		var err := ResourceSaver.save(mesh, OUT + "trench_%02d.res" % (k + 1), ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("trench_%02d.res: %s" % [k + 1, error_string(err)])
	print("%d pieces, %d triangles" % [PIECES, all])
	_take_out_old_walls()
	get_tree().quit()


func _material(part: String) -> Material:
	var path := MAT + "trench_%s.tres" % part
	if not ResourceLoader.exists(path):
		var m := ShaderMaterial.new()
		m.shader = load("res://resources/shaders/trench_%s.gdshader" % part)
		var sheet: String = "trench_earth" if part == "earth" else "bunker_wood"
		m.set_shader_parameter("albedo_texture", load("res://assets/textures/%s.png" % sheet))
		m.set_shader_parameter("normal_texture", load("res://assets/textures/%s_normal.png" % sheet))
		m.set_shader_parameter("noise_texture", load("res://assets/textures/snow_mask.png"))
		ResourceSaver.save(m, path)
		m.take_over_path(path)
		return m
	return load(path)


func _take_out_old_walls() -> void:
	var path := "res://levels/baked/trench_mesh.res"
	var old: ArrayMesh = load(path)
	var new := ArrayMesh.new()
	for s in old.get_surface_count():
		var mat := old.surface_get_material(s)
		if mat.resource_path.ends_with("/trench_wall_logs.tres") or mat.resource_path.ends_with("/bunker_logs.tres"):
			continue
		new.add_surface_from_arrays(old.surface_get_primitive_type(s), old.surface_get_arrays(s))
		new.surface_set_material(new.get_surface_count() - 1, mat)
	if new.get_surface_count() < old.get_surface_count():
		ResourceSaver.save(new, path, ResourceSaver.FLAG_COMPRESS)
	print("trench_mesh: %d of %d surfaces kept" % [new.get_surface_count(), old.get_surface_count()])
