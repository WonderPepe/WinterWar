@tool
class_name Battlefield
extends Node3D
## F1: the field in front of the trench – tank stones, boulders, shot-off trunks, logs, wire, bushes. The pictures are the
## meshes under "Pieces" (made by tools/build_field.gd); this script makes what you can bump into and shoot at.
##
## Nobody gets stuck: stones and wood have their own physics layer. Bullets, grenades, the enemy's sight and the player
## notice it, the soldiers' bodies do NOT. They walk round the things only because the walking map (navigation mesh)
## has holes there – so nothing on the field can ever hold a soldier.

const LAYER: int = 1 << 5 ## Physics layer 6 "field": stones and wood. Stops bullets, sight, blasts and the player.
const WIRE_LAYER: int = 1 << 6 ## Physics layer 7 "wire": stops only the player.
const WALK_HEIGHT: float = 2.4 ## Obstacles on the walking map are this tall, so nobody is led over a low log.

@export var data: FieldData
@export var plants_material: ShaderMaterial
@export var plant_distance: float = 120.0 ## Bushes and grass are drawn up to this far away (quality setting).

var _cylinders: Dictionary = {} # "radius|length" -> shape: things of the same size share one


func _ready() -> void:
	add_to_group("battlefield")
	set_plant_distance(plant_distance)
	if data == null:
		return
	if Engine.is_editor_hint():
		add_walking_obstacles() # so that "Bake NavigationMesh" in the editor sees them
		return
	_add_stones()
	_add_wood()
	_add_wire()


## Bushes and grass fade out at `metres`; pieces that are surely farther away are not drawn at all.
func set_plant_distance(metres: float) -> void:
	plant_distance = metres
	if plants_material:
		plants_material.set_shader_parameter("fade_end", metres)
	for piece in get_tree().get_nodes_in_group("field_plants"):
		(piece as GeometryInstance3D).visibility_range_end = metres + 60.0


func _new_body(body_name: String, layer: int, surface: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta("surface", surface)
	return body


## One body holds all stones: a ray quickly finds the right one (the engine sorts them).
func _add_stones() -> void:
	var body := _new_body("Stones", LAYER, "stone")
	var shapes: Array[ConvexPolygonShape3D] = []
	for points in data.rock_shapes:
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		shapes.append(shape)
	for i in data.rock_at.size():
		var turn: Vector2 = data.rock_turn[i]
		var basis_now := Basis(Vector3.UP, turn.x) * Basis(Vector3.RIGHT, turn.y)
		_put(body, shapes[data.rock_kind[i]], Transform3D(basis_now, data.rock_at[i]))
	add_child(body)


func _add_wood() -> void:
	var body := _new_body("Wood", LAYER, "wood")
	for i in data.wood_from.size():
		var from: Vector3 = data.wood_from[i]
		var along: Vector3 = data.wood_to[i] - from
		_put(body, _cylinder(data.wood_radius[i], along.length()), Transform3D(_pointing(along), from + along * 0.5))
	add_child(body)


func _add_wire() -> void:
	var body := _new_body("Wire", WIRE_LAYER, "wood")
	for i in data.wire_from.size():
		var from: Vector3 = data.wire_from[i]
		var along: Vector3 = data.wire_to[i] - from
		var box := BoxShape3D.new()
		box.size = Vector3(along.length(), 1.3, 0.25)
		var flat := Vector3(along.x, 0.0, along.z).normalized()
		_put(body, box, Transform3D(Basis(flat, Vector3.UP, flat.cross(Vector3.UP)), from + along * 0.5 + Vector3.UP * 0.6))
	add_child(body)


## For the walking map only: a tall post or box wherever soldiers have to walk round something
## (tools/bake_nav.gd and the editor's "Bake NavigationMesh" button).
func add_walking_obstacles() -> void:
	var body := _new_body("WalkingObstacles", 1, "wood") # layer 1: the only one the navigation bake reads
	body.add_to_group("navigation_source")
	for i in data.walk_at.size():
		var size: Vector3 = data.walk_size[i]
		var shape: Shape3D
		if size.y <= 0.0:
			shape = _cylinder(size.x, WALK_HEIGHT)
		else:
			var box := BoxShape3D.new()
			box.size = Vector3(size.x * 2.0, WALK_HEIGHT, size.y * 2.0)
			shape = box
		_put(body, shape, Transform3D(Basis(Vector3.UP, size.z), data.walk_at[i] + Vector3.UP * 0.8))
	add_child(body)


func _put(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var shape_owner: int = body.create_shape_owner(body)
	body.shape_owner_set_transform(shape_owner, at)
	body.shape_owner_add_shape(shape_owner, shape)


func _cylinder(radius: float, length: float) -> CylinderShape3D:
	var r: float = snappedf(radius, 0.01)
	var l: float = snappedf(length, 0.1)
	var key: String = "%.2f|%.1f" % [r, l]
	if not _cylinders.has(key):
		var c := CylinderShape3D.new()
		c.radius = r
		c.height = l
		_cylinders[key] = c
	return _cylinders[key]


## A cylinder stands along y: this turns it to lie along `along`.
static func _pointing(along: Vector3) -> Basis:
	var y: Vector3 = along.normalized()
	var x: Vector3 = y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))
