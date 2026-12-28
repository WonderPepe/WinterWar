extends StaticBody3D
## L4: the log bunker. Its walls you can't walk through are the same as before; this script only takes care of
## the picture: the weather's haze would lie as a grey veil over the gun, its table and the ammunition boxes in the
## dark room (the logs themselves have none, see bunker_inside.gdshader), so their materials are drawn without it.
## Seen from outside they fade into the fog again, like the room behind them: worked out here once per thing (they are
## small), as a share of the fog's colour added to their materials. Runs on every computer; nothing here is synced.

## What stands in the room (nodes beside this one in the level).
@export var things_inside: Array[NodePath] = [^"../MaximMG", ^"../AmmoCrateBunker"]
@export_range(0.1, 1.0) var dimmed: float = 0.72 ## The table and the boxes get this share of their brightness (the room is dark).

const TABLE: String = "maxim_mount.tres" ## The gun table's material (the gun itself keeps its brightness).

var _own: Dictionary = {} # material -> its copy without haze (each only once, so nothing extra is drawn)
var _colors: Dictionary = {} # that copy -> its own colour in clear air
var _haze: float = 0.0
var _haze_color := Color.BLACK
var _wait: float = 0.0


func _ready() -> void:
	_clear_the_air.call_deferred() # after the Maxim has joined its parts (MP1)


## Ten times a second: how much fog lies between the viewer and the room? None while he stands in it.
func _process(delta: float) -> void:
	_wait -= delta
	var camera := get_viewport().get_camera_3d()
	if _wait > 0.0 or camera == null:
		return
	_wait = 0.1
	var env := get_viewport().find_world_3d().environment
	if env == null:
		return
	var haze: float = haze_for(to_local(camera.global_position), env.fog_density if env.fog_enabled else 0.0)
	if absf(haze - _haze) < 0.015 and env.fog_light_color.is_equal_approx(_haze_color):
		return # (nothing to see: leave the materials alone)
	_haze = haze
	_haze_color = env.fog_light_color
	for m: BaseMaterial3D in _colors:
		_show_haze(m)


## The same sum as in bunker_inside.gdshader, for the middle of the room (`eye` in the bunker's own space).
static func haze_for(eye: Vector3, density: float) -> float:
	var outside := (eye - Vector3(0.0, -0.2, 0.0)).abs() - Vector3(2.5, 1.2, 2.25)
	var away: float = Vector3(maxf(outside.x, 0.0), maxf(outside.y, 0.0), maxf(outside.z, 0.0)).length()
	return 1.0 - exp(-density * maxf(eye.length() - 7.0 * (1.0 - smoothstep(0.0, 1.5, away)), 0.0))


func _show_haze(m: BaseMaterial3D) -> void:
	var c: Color = _colors[m]
	m.albedo_color = Color(c * (1.0 - _haze), c.a)
	m.emission = _haze_color
	m.emission_energy_multiplier = _haze


func _clear_the_air() -> void:
	for path in things_inside:
		var thing := get_node_or_null(path)
		if thing == null:
			continue
		for node in thing.find_children("*", "GeometryInstance3D", true, false):
			var g := node as GeometryInstance3D
			if g.material_override is BaseMaterial3D:
				g.material_override = _without_haze(g.material_override, thing is AmmoCrate)
			var mesh_node := g as MeshInstance3D
			if mesh_node and mesh_node.mesh:
				for s in mesh_node.mesh.get_surface_count():
					var m := mesh_node.get_active_material(s)
					if m is BaseMaterial3D:
						mesh_node.set_surface_override_material(s, _without_haze(m, thing is AmmoCrate))


func _without_haze(m: BaseMaterial3D, dim: bool) -> BaseMaterial3D:
	if m.disable_fog or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return m # already done, or something that shines by itself (muzzle flash)
	if not _own.has(m):
		var copy := m.duplicate() as BaseMaterial3D
		copy.disable_fog = true
		if dim or m.resource_path.ends_with(TABLE):
			copy.albedo_color = Color(m.albedo_color * dimmed, m.albedo_color.a)
		if not copy.emission_enabled: # always on, so the material's shader never changes during a battle
			copy.emission_enabled = true
			_colors[copy] = copy.albedo_color
			_show_haze(copy)
		_own[m] = copy
	return _own[m]


## The walls stop bullets on flat planes, but the logs you see bulge out of them by up to 5.6 cm (and the planks
## round the firing hole by 7-9 cm): a bullet hole on the plane would be hidden inside the wood. Returns the place
## and the direction of the wood's real surface; anywhere else the same two values come back.
## (Same numbers as tools/bunker/make_mesh.py: logs of radius 10.6 cm, 5 cm behind the plane, one every 20 cm.)
static func on_the_logs(pos: Vector3, normal: Vector3) -> Array[Vector3]:
	var p := pos - Vector3(0.0, 0.0, 59.5) # the bunker's own space
	if absf(normal.y) > 0.3 or absf(p.x) > 3.05 or absf(p.z) > 2.8 or p.y < -1.4 or p.y > 1.06:
		return [pos, normal]
	var front_back: bool = absf(normal.z) > absf(normal.x)
	var inner: bool = absf(p.x) < 2.55 and absf(p.z) < 2.3
	if front_back and p.z < -2.0 and absf(p.x) < 0.98 and p.y > 0.0 and p.y < 0.72:
		return [pos + normal * (0.095 if inner else 0.075), normal]
	var shift: float = 0.1 if not front_back and not inner else 0.0 # outside, the side walls lie half a log higher
	var dy: float = p.y - shift - roundf((p.y - shift) / 0.2) * 0.2
	var out: float = sqrt(maxf(0.106 * 0.106 - dy * dy, 0.0001))
	return [pos + normal * (out - 0.05), (normal * out + Vector3.UP * dy).normalized()]
