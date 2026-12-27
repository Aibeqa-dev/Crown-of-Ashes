extends Node3D

const WorldModels = preload("res://scripts/world_models_3d.gd")
const Line = preload("res://scripts/fence_line.gd")
const ARM_LENGTH := 0.54

var _models: WorldModels
var _model_id: String
var _height: float
var _collides: bool
var _full: Node3D
var _directions: Array[Vector2i] = []
var _arms: Array[Node3D] = []
var _shapes: Array[CollisionShape3D] = []

func setup(models: WorldModels, model_id: String, height: float, animated := false, collides := true) -> Node3D:
	_models = models
	_model_id = model_id
	_height = height
	_collides = collides
	_full = _make_model(animated)
	$Visual.add_child(_full)
	var barrier := $Barrier/CollisionShape3D as CollisionShape3D
	var box := barrier.shape.duplicate() as BoxShape3D
	box.size.y = height
	barrier.shape = box
	barrier.position.y = height * 0.5
	barrier.disabled = not collides
	return _full

func has_junction() -> bool:
	return not _directions.is_empty()

func set_connections(neighbors: Array[Vector2i]) -> bool:
	var junction := neighbors.size() > 2 or (neighbors.size() == 2 and neighbors[0] + neighbors[1] != Vector2i.ZERO)
	var directions: Array[Vector2i] = []
	if junction:
		directions = neighbors
	if directions == _directions:
		return false
	_directions = directions.duplicate()
	for arm in _arms:
		$Visual.remove_child(arm)
		arm.queue_free()
	for shape in _shapes:
		$Barrier.remove_child(shape)
		shape.queue_free()
	_arms.clear()
	_shapes.clear()
	_full.visible = not junction
	$Barrier/CollisionShape3D.set_deferred("disabled", junction or not _collides)
	for direction in _directions:
		_add_arm(direction)
	return true

## Takes the heights of both ends over the node: the left and the right one along the X axis.
func follow_ground(left: float, right: float) -> void:
	$Visual.transform = Line.lean(1.0, left, right)

## The same for a corner: the height of its middle and of the edge at the end of every arm.
func follow_ground_at_corner(middle: float, edges: Dictionary[Vector2i, float]) -> void:
	$Visual.transform = Transform3D.IDENTITY
	for index in _arms.size():
		var slope := (edges[_directions[index]] - middle) / 0.5
		var arm := _arms[index]
		# The arm starts a little behind the middle.
		var start := middle - slope * (ARM_LENGTH - 0.5)
		var along := Vector3(_directions[index].x, 0.0, _directions[index].y)
		var lean := Line.lean(ARM_LENGTH, start, middle + slope * 0.5)
		var turn := Transform3D(Basis(Vector3.UP, atan2(-along.z, along.x)), along * (0.5 - ARM_LENGTH * 0.5))
		arm.transform = turn * lean * Transform3D(Basis.from_scale(Vector3(ARM_LENGTH, 1.0, 1.0)))

func _add_arm(direction: Vector2i) -> void:
	# Each arm reaches the cell edge and overlaps the center to close the joint.
	var arm := Node3D.new()
	arm.position = Vector3(direction.x, 0.0, direction.y) * (0.5 - ARM_LENGTH * 0.5)
	arm.rotation.y = atan2(-float(direction.y), float(direction.x))
	arm.scale.x = ARM_LENGTH
	arm.add_child(_make_model())
	$Visual.add_child(arm)
	_arms.append(arm)
	if _collides:
		var barrier := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(ARM_LENGTH, _height, 0.31 if _model_id == "stone_wall" else 0.22)
		barrier.shape = box
		barrier.position = arm.position + Vector3.UP * _height * 0.5
		barrier.rotation.y = arm.rotation.y
		$Barrier.add_child(barrier)
		_shapes.append(barrier)

func _make_model(animated := false) -> Node3D:
	var model := _models.instantiate_model(_model_id, animated)
	_models.fit_model(model, Vector2.ONE, _height)
	return model
