extends RefCounted
## L5: where the trench has log walls and where it is bare earth. The walls that stop bullets are the same flat ones
## everywhere; this tells the effects what is really there. The same places as in tools/trench/make_mesh.py – change both.

const LOGS: Array[Vector2] = [Vector2(0.0, 17.5), Vector2(-31.0, 3.2), Vector2(-64.0, 5.0), Vector2(-23.5, 5.0), Vector2(24.0, 5.0), Vector2(64.0, 5.0)] ## x of the middle, half length: bunker, ammunition niche, firing positions
const HALF: float = 5.5 ## the half finished walls reach this far beyond the log walls
const REAR_HALF: Array[Vector2] = [Vector2(66.0, 1.5), Vector2(81.5, 3.5)] ## z of the middle, half length: half finished parts of the two ways to the rear


## 2 = log walls, 1 = half finished, 0 = bare earth (x, z in the world).
static func zone(x: float, z: float) -> int:
	if z > 66.5:
		for r in REAR_HALF:
			if absf(x) < 60.0 and absf(z - r.x) < r.y:
				return 1
		return 0
	var d := INF
	for r in LOGS:
		d = minf(d, absf(x - r.x) - r.y)
	return 2 if d < 0.0 else (1 if d < HALF else 0)


## A bullet hit something wooden and standing still: was it the wall of the trench? Returns [place, direction, surface]:
## on the round logs for a log wall (they bulge 5.4 cm out of the flat wall, one every 20 cm), "earth" where there is
## no wood, and the same three values anywhere else.
static func hit(pos: Vector3, normal: Vector3, surface: String) -> Array:
	if surface != "wood" or absf(normal.y) > 0.3 or pos.y > 0.0 or pos.y < -1.41 or pos.z < 52.0:
		return [pos, normal, surface]
	if absf(pos.x) < 2.6 and pos.z < 61.9:
		return [pos, normal, surface] # the bunker's room (bunker_room.gd)
	var kind := zone(pos.x, pos.z)
	if kind == 0 or (kind == 1 and pos.y > -0.75):
		return [pos + normal * 0.06, normal, "earth"]
	var dy: float = pos.y + 0.1 - roundf((pos.y + 0.1) / 0.2) * 0.2
	var out: float = sqrt(maxf(0.104 * 0.104 - dy * dy, 0.0001))
	return [pos + normal * (out - 0.05), (normal * out + Vector3.UP * dy).normalized(), surface]
