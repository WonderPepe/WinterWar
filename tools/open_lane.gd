extends RefCounted
## For the tests (F1): stones and trunks stand all over the field now. Finds an x near `x` where nothing stands between two men.

## A free line along z from `z_from` to `z_to` at `height_from` / `height_to` above the ground, `width` m to each side; INF = none.
static func x_near(tree: SceneTree, x: float, z_from: float, z_to: float, height_from: float = 0.4, height_to: float = 1.0, width: float = 0.8) -> float:
	var terrain := tree.get_first_node_in_group("terrain") as TerrainGenerator
	var space := terrain.get_world_3d().direct_space_state
	for step in 120:
		var at: float = x + (step + 1) / 2 * 0.5 * (1.0 if step % 2 else -1.0)
		var free: bool = true
		for side: float in [-width, 0.0, width]:
			var a := Vector3(at + side, terrain.get_height(at + side, z_from) + height_from, z_from)
			var b := Vector3(at + side, terrain.get_height(at + side, z_to) + height_to, z_to)
			free = free and space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1 | Battlefield.LAYER)).is_empty()
		if free:
			return at
	return INF
