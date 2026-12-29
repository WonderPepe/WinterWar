@tool
class_name FieldData
extends Resource
## F1: everything the battlefield needs besides its pictures, worked out once by tools/build_field.gd and saved in
## levels/baked/field_data.res: how the ground is shaped, where the craters and the road are, and where the stones,
## trunks and wire stand. Never edited by hand.

@export var points: int = 301 ## Ground points per side (1 per metre, like TerrainGenerator).
## How many millimetres each ground point is higher (+) or lower (−) than the plain hills (two bytes per point).
@export var lift_mm: PackedByteArray
@export var earth: PackedByteArray ## Bare earth of the craters, 0 … 255 per ground point.
@export var road: PackedByteArray ## Packed snow of the road, 0 … 255 per ground point.

@export_group("Stones")
@export var rock_shapes: Array[PackedVector3Array] ## The corner points of each kind of stone.
@export var rock_kind: PackedInt32Array ## Which shape each stone has.
@export var rock_at: PackedVector3Array
@export var rock_turn: PackedVector2Array ## How each stone is turned (radians): round itself, tipped over.

@export_group("Wood")
@export var wood_from: PackedVector3Array ## Trunks, stumps, logs and poles: both ends …
@export var wood_to: PackedVector3Array
@export var wood_radius: PackedFloat32Array ## … and how thick.

@export_group("Wire")
@export var wire_from: PackedVector3Array ## Wire fences and crossed-pole barriers (they only stop the player).
@export var wire_to: PackedVector3Array

@export_group("Walking map")
@export var walk_at: PackedVector3Array ## What the soldiers have to walk round.
@export var walk_size: PackedVector3Array ## Half length, half width (0 = round, half length is the radius), turn.

var _lift: PackedFloat32Array


## How much higher (m) the ground is at a world x/z position than the plain hills. Between the points it is flat
## like the drawn ground's triangles, so things placed with it stand exactly on the snow.
func lift_at(x: float, z: float) -> float:
	if _lift.size() != points * points:
		_unpack()
	var gx: float = clampf(x + (points - 1) * 0.5, 0.0, points - 1.001)
	var gz: float = clampf(z + (points - 1) * 0.5, 0.0, points - 1.001)
	var ix: int = int(gx)
	var iz: int = int(gz)
	var fx: float = gx - ix
	var fz: float = gz - iz
	var i: int = iz * points + ix
	var b: float = _lift[i + 1]
	var c: float = _lift[i + points]
	if fx + fz <= 1.0:
		var a: float = _lift[i]
		return a + fx * (b - a) + fz * (c - a)
	var e: float = _lift[i + points + 1]
	return e + (1.0 - fx) * (c - e) + (1.0 - fz) * (b - e)


func _unpack() -> void:
	var n: int = points * points
	_lift.resize(n)
	for i in n:
		_lift[i] = lift_mm.decode_s16(i * 2) * 0.001
