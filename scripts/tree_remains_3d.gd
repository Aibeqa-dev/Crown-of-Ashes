extends Node3D
## What is left of a felled tree: the stump and the trunk, which lies in one piece or in several.

const Trunk = preload("res://scripts/falling_trunk.gd")

## Reports the base of the trunk and the direction it fell in.
signal landed(base: Vector3, along: Vector3)
## Reports where the trunk met a building and whether it broke.
signal struck(at: Vector3, broken: bool)
## Reports the first hard landing of a piece and its speed.
signal touched(at: Vector3, speed: float)

const FALL_SECONDS := Trunk.FALL_SECONDS
const SETTLE_SECONDS := 0.62
const STUMP_SECONDS := 15.0
const DOWNED_SECONDS := 15.0
const TOTAL_SECONDS := FALL_SECONDS + DOWNED_SECONDS
const FRESH_WOOD := Color("c9a06a")
## Height in the world at which the middle of a lying crown rests.
const LYING := 0.18
## The share of leaves that a trunk loses when it breaks.
const TORN := 0.4
const LANDING_SPEED := 1.6

var _stump: Node3D
var _falling: Node3D
var _tree: Node3D
var _trunk: Trunk
var _parts: Array[Node3D] = []
var _dropping: Array[float] = []
var _age := 0.0
var _reduce_motion := false
var _fall_progress := -1.0
var _reported := false

static var _splinter: CylinderMesh

## Without a trunk the tree falls on level ground.
func setup(stump: Node3D, tree: Node3D, age: float, reduce_motion: bool, trunk: Trunk = null) -> void:
	_stump = stump
	_stump.name = "Stump"
	add_child(_stump)
	_falling = Node3D.new()
	_falling.name = "FallingTree"
	_falling.add_child(tree)
	_tree = tree
	_trunk = trunk if trunk != null and trunk.is_loose() else null
	# The roots stay in the ground with the stump.
	for part in _meshes(tree):
		part.set_instance_shader_parameter(&"felled", 1.0)
	add_child(_falling)
	_reported = reduce_motion or age >= (FALL_SECONDS if _trunk == null else _trunk.contact + 0.3)
	sync_age(age, reduce_motion)

func sync_age(age: float, reduce_motion: bool) -> void:
	# A delayed snapshot may advance the visual clock but should never replay the fall.
	_age = maxf(_age, age)
	_reduce_motion = reduce_motion
	_update_pose()

func _process(delta: float) -> void:
	_age += delta
	_update_pose()

func _update_pose() -> void:
	if _trunk != null:
		_follow_trunk()
	else:
		var length := FALL_SECONDS + SETTLE_SECONDS
		var progress := length if _reduce_motion else minf(_age, length)
		if progress > _fall_progress:
			_fall_progress = progress
			var fall := _fall_amount(progress)
			_falling.rotation.z = fall * PI * 0.5
			_falling.position.y = minf(fall, 1.0) * LYING
		if not _reported and _age >= FALL_SECONDS:
			_reported = true
			landed.emit(position, -basis.x)
	if _stump.visible and _age >= STUMP_SECONDS:
		_stump.hide()
	if _falling.visible and _age >= TOTAL_SECONDS:
		_falling.hide()
		set_process(false)

func _follow_trunk() -> void:
	var seconds := Trunk.FALL_SECONDS + Trunk.LOOSE_SECONDS if _reduce_motion else _age
	if seconds > _trunk.age:
		_trunk.advance(seconds - _trunk.age)
	if _trunk.pieces.is_empty():
		_falling.rotation.z = _trunk.lean()
		return
	if _parts.is_empty():
		_take_apart()
		if not _reported:
			_reported = true
			if _trunk.hits_wall:
				var up := _trunk.along * sin(_trunk.contact_lean) + Vector3.UP * cos(_trunk.contact_lean)
				struck.emit(_trunk.base + up * _trunk.contact_reach, _trunk.broken)
			else:
				landed.emit(position, -basis.x)
	for index in _parts.size():
		_place(_parts[index], index)

func _place(part: Node3D, index: int) -> void:
	var piece := _trunk.pieces[index]
	var way := (piece.b - piece.a).normalized()
	# The model still stands on its root, so the root of the whole tree is where this piece would have grown from.
	var pose := Transform3D(Basis(piece.turn) * Basis(Vector3.UP, rotation.y) * Basis.from_scale(scale), piece.a - way * piece.from)
	part.transform = transform.affine_inverse() * pose
	var drop := piece.speed().y
	if _dropping[index] < -LANDING_SPEED and drop > _dropping[index] * 0.4 and not _reduce_motion:
		touched.emit((piece.a + piece.b) * 0.5, -_dropping[index])
	_dropping[index] = drop

func _take_apart() -> void:
	_falling.rotation = Vector3.ZERO
	_falling.position = Vector3.ZERO
	for index in _trunk.pieces.size():
		var piece := _trunk.pieces[index]
		var part := Node3D.new()
		part.name = "Piece%d" % index
		var model: Node3D = _tree if index == _trunk.pieces.size() - 1 else _tree.duplicate()
		if model == _tree:
			_falling.remove_child(_tree)
		part.add_child(model)
		_falling.add_child(part)
		_parts.append(part)
		_dropping.append(0.0)
		if _trunk.pieces.size() == 1:
			continue
		var originals := _meshes(_tree)
		var copies := _meshes(model)
		for number in copies.size():
			var mesh := copies[number]
			for parameter: StringName in [&"felled", &"charred"]:
				mesh.set_instance_shader_parameter(parameter, originals[number].get_instance_shader_parameter(parameter))
			var stretch := _tree.transform.basis.get_scale().y * scale.y
			mesh.set_instance_shader_parameter(&"kept", Vector2(
				-100.0 if index == 0 else piece.from / stretch, 100.0 if index == _trunk.pieces.size() - 1 else piece.to / stretch))
			mesh.set_instance_shader_parameter(&"torn", TORN)
		if index > 0:
			_add_splinter(part, piece.from / scale.y, -1.0)
		if index < _trunk.pieces.size() - 1:
			_add_splinter(part, piece.to / scale.y, 1.0)

## Closes the end of a broken trunk with pale wood.
func _add_splinter(part: Node3D, height: float, way: float) -> void:
	if _splinter == null:
		_splinter = CylinderMesh.new()
		_splinter.top_radius = 0.35
		_splinter.bottom_radius = 1.0
		_splinter.height = 1.0
		_splinter.radial_segments = 7
		_splinter.rings = 1
		var wood := StandardMaterial3D.new()
		wood.albedo_color = FRESH_WOOD
		wood.roughness = 0.9
		_splinter.material = wood
	var bore := _bore_at(height)
	var spike := MeshInstance3D.new()
	spike.mesh = _splinter
	spike.scale = Vector3(bore.z, 0.08, bore.z)
	spike.rotation.x = 0.0 if way > 0.0 else PI
	spike.position = Vector3(bore.x, height + way * 0.035, bore.y)
	part.add_child(spike)

## The middle of the trunk (x, y) and its radius (z) at this height, read from the bark.
func _bore_at(height: float) -> Vector3:
	for mesh in _meshes(_tree):
		var points: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var pose := _tree.transform if mesh == _tree else _tree.transform * mesh.transform
		var below := []
		var above := []
		for point in points:
			var place := pose * point
			# Branches reach far out, the trunk stays near the middle.
			if Vector2(place.x, place.z).length() < 0.22:
				(below if place.y < height else above).append(place)
		if below.is_empty() or above.is_empty():
			continue
		below.sort_custom(func(one: Vector3, other: Vector3) -> bool: return one.y > other.y)
		above.sort_custom(func(one: Vector3, other: Vector3) -> bool: return one.y < other.y)
		var low := _ring(below.slice(0, 6))
		var high := _ring(above.slice(0, 6))
		var share := clampf(inverse_lerp(low[0].y, high[0].y, height), 0.0, 1.0) if high[0].y > low[0].y else 0.0
		var middle: Vector3 = low[0].lerp(high[0], share)
		return Vector3(middle.x, middle.z, clampf(lerpf(low[1], high[1], share), 0.03, 0.09))
	return Vector3(0.0, 0.0, 0.05)

static func _ring(points: Array) -> Array:
	var middle := Vector3.ZERO
	for point: Vector3 in points:
		middle += point / points.size()
	var radius := 0.0
	for point: Vector3 in points:
		radius += Vector2(point.x - middle.x, point.z - middle.z).length() / points.size()
	return [middle, radius]

static func _meshes(model: Node3D) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for part: Node in [model] + model.find_children("*", "MeshInstance3D", true, false):
		if part is MeshInstance3D:
			found.append(part)
	return found

# The branches spring back twice after the trunk has landed.
static func _fall_amount(age: float) -> float:
	if age < FALL_SECONDS:
		return Trunk.tipped(age)
	var rest := (age - FALL_SECONDS) / SETTLE_SECONDS
	return 1.0 if rest >= 1.0 else 1.0 - absf(sin(rest * TAU)) * 0.055 * (1.0 - rest) * (1.0 - rest)
