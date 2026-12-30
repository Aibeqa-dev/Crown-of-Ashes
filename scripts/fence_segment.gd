extends Node3D

const WorldModels = preload("res://scripts/world_models_3d.gd")
const Line = preload("res://scripts/fence_line.gd")
const Rampart = preload("res://scripts/rampart_mesh_3d.gd")
const ARM_LENGTH := 0.5 - Line.HALF_WIDTH
const EDGES := {Vector2i.UP: Rampart.NORTH, Vector2i.DOWN: Rampart.SOUTH,
	Vector2i.LEFT: Rampart.WEST, Vector2i.RIGHT: Rampart.EAST}

var _stone: bool
var _height: float
var _collides: bool
var _full: MeshInstance3D
var _alternate := false
var _edges := Rampart.NORTH
var _directions: Array[Vector2i] = []
var _arms: Array[Node3D] = []
var _shapes: Array[CollisionShape3D] = []

func setup(_models: WorldModels, model_id: String, height: float, _animated := false, collides := true) -> Node3D:
	_stone = model_id == "stone_wall"
	_height = height
	_collides = collides
	_full = MeshInstance3D.new()
	_full.mesh = Rampart.section(_stone, height, 1.0, _edges)
	$Visual.add_child(_full)
	var barrier := $Barrier/CollisionShape3D as CollisionShape3D
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, height, Rampart.BASE)
	barrier.shape = box
	barrier.position.y = height * 0.5
	barrier.disabled = not collides
	return _full

func has_junction() -> bool:
	return not _directions.is_empty()

func set_connections(neighbors: Array[Vector2i], outside := -1, stairs := Vector2i.ZERO, alternate := false) -> bool:
	var junction := neighbors.size() > 2 or (neighbors.size() == 2 and neighbors[0] + neighbors[1] != Vector2i.ZERO)
	var directions: Array[Vector2i] = []
	var edges := Rampart.NORTH if outside < 0 else Rampart.SOUTH
	if junction:
		directions = neighbors
		edges = 0
		for side: Vector2i in EDGES:
			if side not in neighbors and side != stairs and side != Vector2i(-stairs.y, stairs.x):
				edges |= EDGES[side]
	if directions == _directions and edges == _edges and alternate == _alternate:
		return false
	_edges = edges
	_alternate = alternate
	var length := Rampart.BASE if junction else 1.0
	_full.mesh = Rampart.section(_stone, _height, length, edges, alternate)
	if directions == _directions:
		return true
	_directions = directions.duplicate()
	for arm in _arms:
		$Visual.remove_child(arm)
		arm.queue_free()
	for shape in _shapes:
		$Barrier.remove_child(shape)
		shape.queue_free()
	_arms.clear()
	_shapes.clear()
	$Barrier/CollisionShape3D.shape.size = Vector3(length, _height, Rampart.BASE)
	for direction in _directions:
		_add_arm(direction)
	return true

func follow_ground(left: float, right: float) -> void:
	$Visual.transform = Line.lean(1.0, left, right)

## The entire square turning area stays level. Only the short strips joining it
## to the next bays shear, so a corner never has two overlapping walking decks.
func follow_ground_at_corner(middle: float, edges: Dictionary[Vector2i, float]) -> void:
	$Visual.transform = Transform3D(Basis.IDENTITY, Vector3.UP * middle)
	for index in _arms.size():
		var along := Vector3(_directions[index].x, 0.0, _directions[index].y)
		var lean := Line.lean(ARM_LENGTH, 0.0, edges[_directions[index]] - middle)
		var turn := Transform3D(Basis(Vector3.UP, atan2(-along.z, along.x)), along * (0.5 - ARM_LENGTH * 0.5))
		_arms[index].transform = turn * lean * Transform3D(Basis.from_scale(Vector3(ARM_LENGTH, 1.0, 1.0)))

func surface_offset(local: Vector3) -> float:
	if not has_junction():
		return $Visual.position.y + $Visual.basis.x.y * local.x
	for i in _arms.size():
		var reach := Vector2(local.x, local.z).dot(Vector2(_directions[i]))
		if reach > Line.HALF_WIDTH:
			return $Visual.position.y + _arms[i].basis.x.y * (reach - Line.HALF_WIDTH) / ARM_LENGTH
	return $Visual.position.y

func _add_arm(direction: Vector2i) -> void:
	var arm := Node3D.new()
	arm.position = Vector3(direction.x, 0.0, direction.y) * (0.5 - ARM_LENGTH * 0.5)
	arm.rotation.y = atan2(-float(direction.y), float(direction.x))
	arm.scale.x = ARM_LENGTH
	var strip := MeshInstance3D.new()
	strip.mesh = Rampart.section(_stone, _height, ARM_LENGTH, 0)
	strip.scale.x = 1.0 / ARM_LENGTH
	arm.add_child(strip)
	$Visual.add_child(arm)
	_arms.append(arm)
	if _collides:
		var barrier := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(ARM_LENGTH, _height, Rampart.BASE)
		barrier.shape = box
		barrier.position = arm.position + Vector3.UP * _height * 0.5
		barrier.rotation.y = arm.rotation.y
		$Barrier.add_child(barrier)
		_shapes.append(barrier)
