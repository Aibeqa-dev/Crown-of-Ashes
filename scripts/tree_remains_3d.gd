extends Node3D

const FALL_SECONDS := 0.82
const STUMP_SECONDS := 15.0
const DOWNED_SECONDS := 15.0
const TOTAL_SECONDS := FALL_SECONDS + DOWNED_SECONDS

var _stump: Node3D
var _falling: Node3D
var _age := 0.0
var _reduce_motion := false
var _fall_progress := -1.0

func setup(stump: Node3D, tree: Node3D, age: float, reduce_motion: bool) -> void:
	_stump = stump
	_stump.name = "Stump"
	add_child(_stump)
	_falling = Node3D.new()
	_falling.name = "FallingTree"
	_falling.add_child(tree)
	add_child(_falling)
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
	var progress := 1.0 if _reduce_motion else clampf(_age / FALL_SECONDS, 0.0, 1.0)
	if progress > _fall_progress:
		_fall_progress = progress
		var fall := progress * progress
		_falling.rotation.z = fall * PI * 0.5
		_falling.position.y = fall * 0.18
	if _stump.visible and _age >= STUMP_SECONDS:
		_stump.hide()
	if _falling.visible and _age >= TOTAL_SECONDS:
		_falling.hide()
		set_process(false)
