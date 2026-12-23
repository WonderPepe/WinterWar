extends Node
## MP2d: the loading warm-up shows one small sample of every kind of material in the battle (the browser needs a
## shader with and one without a lamp for each), single things and MultiMesh / particles apart, and cleans up.
var _fails: int = 0


func _ready() -> void:
	await get_tree().process_frame
	for mobile in [true, false]:
		MobileBattle.active = mobile
		RunSave.active = false
		NetworkManager.start_single_player()
		var game: Node = load("res://scenes/game.tscn").instantiate()
		get_tree().root.add_child(game)
		var samples: Node = null
		for i in 30:
			await get_tree().process_frame
			samples = get_tree().root.find_child("ShaderSamples", true, false)
			if samples and samples.get_child_count() > 1:
				break
		var where: String = "mobile" if mobile else "campaign"
		_check(samples != null, where + ": the samples are made")
		if samples:
			var single: Dictionary = {}
			var many: Dictionary = {}
			for s in samples.get_children():
				if s is MeshInstance3D:
					single[ShaderWarmup._shader_of(((s as MeshInstance3D).mesh as QuadMesh).material)] = true
				elif s is MultiMeshInstance3D:
					many[ShaderWarmup._shader_of(((s as MultiMeshInstance3D).multimesh.mesh as QuadMesh).material)] = true
			_check(samples.get_child_count() == single.size() + many.size() + 1, where + ": every kind once (%d single, %d many)" % [single.size(), many.size()])
			var missing: int = 0
			for node in game.get_node("Level").find_children("*", "GeometryInstance3D", true, false):
				if mobile and ShaderWarmup._not_on_phones(str(node.get_path())):
					continue
				var group: Dictionary = many if node is MultiMeshInstance3D or node is CPUParticles3D else single
				for m in ShaderWarmup._materials_of(node):
					if not group.has(ShaderWarmup._shader_of(m)):
						missing += 1
			_check(missing == 0, where + ": nothing in the level is left out (%d missing)" % missing)
			_check(many.size() >= 3, where + ": the spruces and the effects are among them")
		var gone: bool = false
		for i in 200:
			await get_tree().process_frame
			if get_tree().root.find_child("ShaderSamples", true, false) == null:
				gone = true
				break
		_check(gone, where + ": the samples are gone after the warm-up")
		game.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	MobileBattle.active = false
	print("RESULT: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	get_tree().quit(1 if _fails else 0)


func _check(ok: bool, what: String) -> void:
	print("  OK   " if ok else "  FAIL ", what)
	if not ok:
		_fails += 1
