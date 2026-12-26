extends Node3D

## Reports the base of the trunk and the direction it fell in.
signal landed(base: Vector3, along: Vector3)

const FALL_SECONDS := 1.15
const SETTLE_SECONDS := 0.62
const FALL_GROWTH := 4.2
const STUMP_SECONDS := 15.0
const DOWNED_SECONDS := 15.0
const TOTAL_SECONDS := FALL_SECONDS + DOWNED_SECONDS

var _stump: Node3D
var _falling: Node3D
var _age := 0.0
var _reduce_motion := false
var _fall_progress := -1.0
var _reported := false

func setup(stump: Node3D, tree: Node3D, age: float, reduce_motion: bool) -> void:
	_stump = stump
	_stump.name = "Stump"
	add_child(_stump)
	_falling = Node3D.new()
	_falling.name = "FallingTree"
	_falling.add_child(tree)
	# The roots stay in the ground with the stump.
	for part: Node in tree.find_children("*", "MeshInstance3D", true, false) + [tree]:
		if part is MeshInstance3D:
			part.set_instance_shader_parameter(&"felled", 1.0)
	add_child(_falling)
	_reported = reduce_motion or age >= FALL_SECONDS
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
	var length := FALL_SECONDS + SETTLE_SECONDS
	var progress := length if _reduce_motion else minf(_age, length)
	if progress > _fall_progress:
		_fall_progress = progress
		var fall := _fall_amount(progress)
		_falling.rotation.z = fall * PI * 0.5
		_falling.position.y = minf(fall, 1.0) * 0.18
	if not _reported and _age >= FALL_SECONDS:
		_reported = true
		landed.emit(position, -basis.x)
	if _stump.visible and _age >= STUMP_SECONDS:
		_stump.hide()
	if _falling.visible and _age >= TOTAL_SECONDS:
		_falling.hide()
		set_process(false)

# A toppling trunk gains speed exponentially, then its branches spring back twice.
static func _fall_amount(age: float) -> float:
	if age < FALL_SECONDS:
		return (cosh(FALL_GROWTH * age / FALL_SECONDS) - 1.0) / (cosh(FALL_GROWTH) - 1.0)
	var rest := (age - FALL_SECONDS) / SETTLE_SECONDS
	return 1.0 if rest >= 1.0 else 1.0 - absf(sin(rest * TAU)) * 0.055 * (1.0 - rest) * (1.0 - rest)
