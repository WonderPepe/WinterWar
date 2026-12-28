extends SceneTree
## Bakes the CSG trench and bunker (levels/source/trench_csg.tscn) into plain meshes and
## collision shapes in levels/baked/. Run it after editing the CSG source, then rebuild the
## level and re-bake the navigation mesh:
##   godot --headless --path . --script tools/bake_csg.gd
## L4: afterwards run tools/build_bunker.gd too (it takes the bunker room's flat log walls out of the trench mesh)
## and L5: tools/build_trench.gd (it takes the trench's old flat walls out; new trench line -> new tools/trench/wall_lines.json).

func _initialize() -> void:
	run()

func run() -> void:
	var src: Node = load("res://levels/source/trench_csg.tscn").instantiate()
	root.add_child(src)
	for i in 3:
		await process_frame
	DirAccess.make_dir_recursive_absolute("res://levels/baked")
	for n in ["Trench", "Bunker"]:
		var csg := src.get_node(n) as CSGShape3D
		var mesh: ArrayMesh = csg.bake_static_mesh()
		var shape: ConcavePolygonShape3D = csg.bake_collision_shape()
		var tris: int = 0
		for s in mesh.get_surface_count():
			tris += mesh.surface_get_array_index_len(s) / 3 if mesh.surface_get_array_index_len(s) > 0 else mesh.surface_get_array_len(s) / 3
		if n != "Bunker": # L4: only its shape is used, the picture comes from tools/build_bunker.gd
			ResourceSaver.save(mesh, "res://levels/baked/%s_mesh.res" % n.to_lower(), ResourceSaver.FLAG_COMPRESS)
		ResourceSaver.save(shape, "res://levels/baked/%s_shape.res" % n.to_lower(), ResourceSaver.FLAG_COMPRESS)
		print("%s: %d surfaces, %d triangles, %d collision faces" % [n, mesh.get_surface_count(), tris, shape.get_faces().size() / 3])
	quit()
