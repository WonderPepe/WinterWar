extends "res://tools/build_maxim_mount.gd"
## W5 (owner, 24 Dec 2026): builds the Maxim's handgrip after his picture – steel plate with catch and safety strip, two
## checkered wooden grips with knurled caps, and the thumb trigger (a lever with an oval, ringed button).
## Not part of the game; run again only to change the shape:
##   godot --headless --path . --script tools/run.gd -- tools/build_maxim_grip.gd [textures]
## With "textures" it only paints the two wood pictures (then run --import before building the meshes).
## Writes maxim_handgrip.res (steel + wood, fixed to `Pivot`) and maxim_trigger.res (0 = its hinge) = 3 draw calls.
## Sizes in metres, `Pivot`'s space (0 = where the gun turns, +z towards the gunner). Moving a grip or the button also means
## moving GripR / GripL and the thumb points in maxim_mg.tscn; `tools/test_w5.gd` checks that the hands still fit.

const X: float = 0.0715 ## the grips' middle, left and right
const GZ: float = 0.453
const PIV := Vector3(0, 0.022, 0.405) ## the lever's hinge = `Pivot/Trigger`
const PADY: float = 0.0695 ## the button's middle and its rear face, at rest
const PADZ: float = 0.460
const GUNMETAL := Color(0.3, 0.31, 0.32)
const WOOD := Color(0.23, 0.125, 0.06) ## owner: dark brown
const GRIP_LOW: float = -0.040 ## the wood's ends
const GRIP_TOP: float = 0.118


func _ready() -> void:
	_rng.seed = 7
	if OS.get_cmdline_user_args().has("textures"):
		_paint_wood()
		get_tree().quit()
		return
	_static_part()
	for s: float in [-1.0, 1.0]:
		_grip_steel(Vector3(X * s, 0, GZ))
	var mesh := ArrayMesh.new()
	_add_surface(mesh, "maxim_grip_steel")
	for s: float in [-1.0, 1.0]:
		_grip_wood(Vector3(X * s, 0, GZ))
	_add_surface(mesh, "maxim_grip_wood")
	_write(mesh, "maxim_handgrip")
	_lever_part()
	mesh = ArrayMesh.new()
	_add_surface(mesh, "maxim_grip_steel")
	_write(mesh, "maxim_trigger")
	get_tree().quit()


func _static_part() -> void:
	var g: Color = GUNMETAL
	_box(Vector3(0, 0.0605, 0.3865), Vector3(0.147, 0.182, 0.005), OLIVE * 0.62, 0.002) # closes the holes of the old grips
	_box(Vector3(0, 0.0605, 0.3915), Vector3(0.083, 0.187, 0.007), g, 0.0012) # the plate
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * 0.038, 0.150, 0.396), Vector3(0.007, 0.01, 0.006), g * 1.15, 0.001)
	_box(Vector3(0, 0.1455, 0.396), Vector3(0.05, 0.009, 0.006), g * 0.85, 0.0015)
	_box(Vector3(0, 0.1515, 0.401), Vector3(0.03, 0.013, 0.009), g * 1.25, 0.003) # top catch
	# safety strip
	_box(Vector3(0, 0.1205, 0.399), Vector3(0.018, 0.042, 0.007), g * 1.3, 0.0012)
	for k in 5:
		_rod(Vector3(-0.009, 0.1205 - k * 0.0026, 0.4028), Vector3(0.009, 0.1205 - k * 0.0026, 0.4028), 0.0011, 0.0011, g * 1.5, 6)
	_box(Vector3(0, 0.0945, 0.397), Vector3(0.022, 0.02, 0.005), g * 1.2, 0.001)
	_rod(Vector3(0, 0.0955, 0.398), Vector3(0, 0.0955, 0.4012), 0.003, 0.0026, STEEL, 10)
	for s: float in [-1.0, 1.0]:
		# upper arm: foot on the plate, then back and out to the grip
		_box(Vector3(s * 0.027, 0.124, 0.398), Vector3(0.022, 0.026, 0.008), g, 0.002)
		_rod(Vector3(s * 0.0225, 0.1185, 0.401), Vector3(s * 0.0225, 0.1185, 0.4055), 0.0042, 0.0042, STEEL, 6)
		_bar(Vector3(s * 0.03, 0.131, 0.4), Vector3(s * 0.049, 0.1365, 0.42), 0.013, 0.007, g)
		_bar(Vector3(s * 0.047, 0.1365, 0.418), Vector3(s * X, 0.1385, GZ), 0.014, 0.007, g)
		# lower arm
		_box(Vector3(s * 0.026, -0.0325, 0.397), Vector3(0.026, 0.012, 0.008), g, 0.002)
		_bar(Vector3(s * 0.03, -0.0335, 0.4), Vector3(s * 0.056, -0.037, 0.425), 0.014, 0.006, g)
		_bar(Vector3(s * 0.054, -0.037, 0.423), Vector3(s * X, -0.040, GZ), 0.015, 0.006, g)
		# hinge block of the lever
		_box(Vector3(s * 0.0125, 0.022, 0.4), Vector3(0.005, 0.027, 0.018), g * 1.1, 0.0012)
		_rod(Vector3(s * 0.015, 0.022, 0.405), Vector3(s * 0.021, 0.022, 0.405), 0.0048, 0.0042, STEEL, 12)
	_rod(PIV + Vector3(-0.0148, 0, 0), PIV + Vector3(0.0148, 0, 0), 0.0072, 0.0072, STEEL * 0.8, 16)


## A flat bar between two points.
func _bar(a: Vector3, b: Vector3, w: float, h: float, col: Color) -> void:
	var d := b - a
	var yaw := atan2(d.x, d.z)
	var pitch := -asin(d.normalized().y)
	_box((a + b) / 2.0, Vector3(w, h, d.length() + 0.004), col, 0.0015, Vector3(pitch, yaw, 0))


## Everything that moves, seen from its hinge.
func _lever_part() -> void:
	var c := STEEL * 0.95
	var y0 := PADY - PIV.y
	var pz := PADZ - PIV.z
	# long arm down, with its nose
	_box(Vector3(0, -0.024, 0.010), Vector3(0.0105, 0.058, 0.005), c, 0.0012)
	_rod(Vector3(0, -0.052, 0.010), Vector3(0, -0.060, 0.010), 0.004, 0.0028, c, 10)
	_box(Vector3(0, 0.0, 0.0085), Vector3(0.013, 0.014, 0.006), c, 0.0015)
	_box(Vector3(0, 0.0105, 0.0105), Vector3(0.0105, 0.012, 0.005), c, 0.0012)
	# the open ring under the pad
	for k in 16:
		var t0 := deg_to_rad(-90.0 - 125.0 + 250.0 * k / 16.0)
		var t1 := deg_to_rad(-90.0 - 125.0 + 250.0 * (k + 1) / 16.0)
		var cc := Vector3(0, 0.031, 0.0125)
		_rod(cc + Vector3(cos(t0), sin(t0), 0) * 0.0155, cc + Vector3(cos(t1), sin(t1), 0) * 0.0155, 0.0036, 0.0036, c, 8)
	# two stems back to the pad
	for s: float in [-1.0, 1.0]:
		_rod(Vector3(s * 0.0125, 0.040, 0.0125), Vector3(s * 0.009, y0, pz - 0.006), 0.0036, 0.0036, c, 8)
	# the pad: an oval button with rings turned into it
	_pad(Vector3(0, y0, pz), c * 1.12)


func _pad(at: Vector3, col: Color) -> void:
	var prof := [] # [share of the radius, z]
	prof.append([0.0, 0.0008])
	for k in 6:
		var r0 := (k + 0.35) / 6.5
		var r1 := (k + 0.85) / 6.5
		prof.append([r0, 0.0006 - 0.0008 * r0])
		prof.append([(r0 + r1) / 2.0, -0.0009 - 0.0008 * r0])
		prof.append([r1, 0.0006 - 0.0008 * r1])
	prof.append([0.96, -0.0008])
	prof.append([1.0, -0.0025])
	prof.append([0.99, -0.0055])
	prof.append([0.9, -0.0065])
	prof.append([0.0, -0.0065])
	var rx := 0.024
	var ry := 0.0142
	var n := 28
	for i in prof.size() - 1:
		var a: Array = prof[i]
		var b: Array = prof[i + 1]
		var dn := Vector2(a[1] - b[1], b[0] * rx - a[0] * rx).normalized() # (radial, z)
		var shade := 0.6 if i % 3 == 2 and i < 18 else 1.0
		var first := _v.size()
		for k in n + 1:
			var t := TAU * k / n
			for q in [a, b]:
				_vertex(at + Vector3(cos(t) * rx * q[0], sin(t) * ry * q[0], q[1]), Vector3(cos(t) * dn.x, sin(t) * dn.x, dn.y).normalized(), Vector2(0.1 + q[0] * 0.05, 0.6 + 0.02 * k / n), col * shade)
		for k in n:
			var j := first + k * 2
			_tri(j, j + 1, j + 3)
			_tri(j, j + 3, j + 2)


func _grip_steel(at: Vector3) -> void:
	# steel: knurled cap of the oil-brush, ferrules
	for r in [[0.139, 0.1465, 0.0235, 0.0235], [0.1465, 0.1485, 0.0235, 0.018], [0.1485, 0.1495, 0.018, 0.006], [0.1495, 0.153, 0.0055, 0.002],
			[0.1355, 0.139, 0.0185, 0.0185], [0.118, 0.1355, 0.0195, 0.0188], [-0.055, -0.04, 0.0195, 0.0195], [-0.0575, -0.055, 0.0175, 0.0195]]:
		_rod(at + Vector3(0, r[0], 0), at + Vector3(0, r[1], 0), r[2], r[3], GUNMETAL * (1.25 if r[2] > 0.02 else 1.0), 28)
	for k in 44: # knurling
		var t := TAU * k / 44
		_rod(at + Vector3(cos(t), 0, sin(t)) * 0.0236 + Vector3(0, 0.1398, 0), at + Vector3(cos(t), 0, sin(t)) * 0.0236 + Vector3(0, 0.1458, 0), 0.0011, 0.0011, GUNMETAL * 1.45, 4)


## The barrel-shaped wood between the steel ends. Its steel ends hide the open tube.
func _grip_wood(at: Vector3) -> void:
	var rows: int = 12
	var sides: int = 28
	var first: int = _v.size()
	for j in rows + 1:
		var t: float = float(j) / rows
		var slope: float = 0.003 * PI * cos(PI * t) / (GRIP_TOP - GRIP_LOW)
		for k in sides + 1:
			var a: float = TAU * k / sides
			var out := Vector3(cos(a), 0, sin(a))
			_vertex(at + out * grip_radius(t) + Vector3(0, lerpf(GRIP_LOW, GRIP_TOP, t), 0), (out - Vector3.UP * slope).normalized(),
					Vector2(float(k) / sides, t), Color.WHITE)
	for j in rows:
		for k in sides:
			var i: int = first + j * (sides + 1) + k
			_tri(i, i + 1, i + sides + 2) # (_tri turns every face outwards – the mockup's grips were see-through)
			_tri(i, i + sides + 2, i + sides + 1)


## The wood's radius, `t` 0 = lower end ... 1 = upper end.
static func grip_radius(t: float) -> float:
	return 0.0188 + 0.003 * sin(PI * t)


## Takes what has been built so far as one more surface.
func _add_surface(mesh: ArrayMesh, material: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in _v.size():
		st.set_normal(_n[k])
		st.set_uv(_uv[k])
		st.set_color(_c[k])
		st.add_vertex(_v[k])
	for i in _i:
		st.add_index(i)
	if material == "maxim_grip_wood":
		st.generate_tangents() # (for the checkering's normal map)
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, load("res://resources/materials/%s.tres" % material))
	print("%s: %d triangles" % [material, _i.size() / 3])
	_v.clear()
	_n.clear()
	_uv.clear()
	_c.clear()
	_i.clear()


func _write(mesh: ArrayMesh, file: String) -> void:
	print(file, " ", mesh.get_aabb(), " ", error_string(ResourceSaver.save(mesh, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)))


## The checkering (diamonds cut into the wood, a plain band at each end) and the grain.
func _paint_wood() -> void:
	var w := 512
	var h := 640
	var hgt := Image.create(w, h, false, Image.FORMAT_RGB8)
	var alb := Image.create(w, h, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.seed = 3
	for y in h:
		for x in w:
			var u := float(x) / w
			var v := float(y) / h
			var e := 0.0
			var edge := smoothstep(0.035, 0.05, v) * (1.0 - smoothstep(0.95, 0.965, v))
			var d1 := fposmod(u * 16.0 + v * 13.0, 1.0)
			var d2 := fposmod(u * 16.0 - v * 13.0, 1.0)
			var g1 := minf(d1, 1.0 - d1)
			var g2 := minf(d2, 1.0 - d2)
			var diamond := smoothstep(0.03, 0.17, minf(g1, g2))
			e = lerpf(1.0, diamond, edge)
			var grain := 0.5 + 0.5 * noise.get_noise_2d(x * 3.0, y * 0.35)
			hgt.set_pixel(x, y, Color(e, e, e))
			var c := WOOD.darkened(0.25).lerp(WOOD.lightened(0.12), grain)
			alb.set_pixel(x, y, c * lerpf(0.42, 1.0, e))
	hgt.bump_map_to_normal_map(2.5)
	alb.save_png("res://assets/textures/maxim_grip_wood.png")
	hgt.save_png("res://assets/textures/maxim_grip_wood_normal.png")
	print("wood painted")
