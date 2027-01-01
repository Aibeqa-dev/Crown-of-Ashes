extends RefCounted
## Throws a new item from its source to the spot chosen by the server, with a few bounces.

const GRAVITY := 11.0
const BOUNCE := 0.40
const LIFT := 2.5

var _visual: Node3D
var _rest: Transform3D
var _offset := Vector3.ZERO
var _speed := Vector3.ZERO
var _spin := 0.0
var _turn := 0.0
var _wait := 0.0

## The offset runs from the resting place to the source, in the holder's own axes. The item stays out of sight for `wait` seconds.
func setup(visual: Node3D, offset: Vector3, spin: float, wait := 0.0) -> void:
	_visual = visual
	_wait = wait
	visual.visible = wait <= 0.0
	_rest = visual.transform
	_offset = offset
	_spin = spin
	var flight := (LIFT + sqrt(LIFT * LIFT + 2.0 * GRAVITY * maxf(0.0, offset.y))) / GRAVITY
	_speed = Vector3(-offset.x / flight, LIFT, -offset.z / flight)
	# Land with the resting rotation.
	_turn = -spin * flight
	_apply()

func advance(delta: float) -> bool:
	if not is_instance_valid(_visual):
		return false
	if _wait > 0.0:
		_wait -= delta
		_visual.visible = _wait <= 0.0
		return true
	delta = minf(delta, 0.05)
	_speed.y -= GRAVITY * delta
	_offset += _speed * delta
	_turn = move_toward(_turn, 0.0, absf(_spin) * delta)
	if _offset.y <= 0.0 and _speed.y < 0.0:
		_offset = Vector3.ZERO
		_speed = Vector3.UP * -_speed.y * BOUNCE
		if _speed.y < 0.45:
			finish()
			return false
	_apply()
	return true

func finish() -> void:
	if is_instance_valid(_visual):
		_visual.show()
		_visual.transform = _rest

func _apply() -> void:
	var middle := Vector3.UP * 0.12
	var spun := Transform3D(Basis(Vector3.RIGHT, _turn), middle - Basis(Vector3.RIGHT, _turn) * middle)
	_visual.transform = spun * _rest
	_visual.position += _offset
