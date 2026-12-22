extends Node3D
## A defeated actor falls, slides away from the blow and sinks into the ground. Only this client sees it.

const Motion = preload("res://scripts/asset_motion_3d.gd")
const LIE_SECONDS := 7.0
const SINK_SECONDS := 1.3
const GRAVITY := 9.8
const FRICTION := 5.2
const FALL_SPEED := 1.45

var _visual: Node3D
var _ground: Callable
var _blocked: Callable
var _landed: Callable
var _velocity := Vector2.ZERO
var _delay := 0.0
var _age := 0.0
var _tip := 0.0
var _tip_speed := 0.0
var _tip_side := 1.0
var _thickness := 0.0
var _humanoid := false
var _hit_ground := false
var _tilt := Basis.IDENTITY

## `ground` returns a surface point, `blocked` tests a position and `landed` reports the impact point.
func setup(visual: Node3D, at: Transform3D, push: Vector2, delay: float, thickness: float,
		ground: Callable, blocked: Callable, landed: Callable) -> void:
	name = "FallenBody"
	transform = at
	_visual = visual
	_ground = ground
	_blocked = blocked
	_landed = landed
	_velocity = push
	_delay = delay
	_thickness = thickness
	add_child(visual)
	var animation := Motion.player_for(visual)
	_humanoid = animation != null and animation.has_animation(&"Death")
	if push.length_squared() > 0.01:
		if _humanoid:
			# The clip falls backwards, so the body has to face the attacker.
			rotation.y = atan2(-push.x, -push.y)
		else:
			_tip_side = -1.0 if (global_basis.inverse() * Vector3(push.x, 0.0, push.y)).x > 0.0 else 1.0
	_tilt = basis
	if delay <= 0.0:
		_collapse()

func _collapse() -> void:
	var animation := Motion.player_for(_visual)
	if _humanoid:
		animation.speed_scale = 1.0
		Motion.play(animation, &"Death", false, 0.07, FALL_SPEED, true)
	else:
		if animation != null:
			animation.pause()
		_tip_speed = 2.4

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			_collapse()
		return
	_age += delta
	_slide(delta)
	if not _humanoid:
		_tip_over(delta)
	elif not _hit_ground and _age > 0.62:
		_land()
	var settle := smoothstep(0.35, 0.8, _age)
	basis = _tilt.slerp(_slope() * _tilt, settle)
	var surface: Vector3 = _ground.call(Vector2(position.x, position.z))
	position.y = surface.y - 0.45 * smoothstep(LIE_SECONDS, LIE_SECONDS + SINK_SECONDS, _age)
	if _age >= LIE_SECONDS + SINK_SECONDS:
		queue_free()

func _slide(delta: float) -> void:
	if _velocity.is_zero_approx():
		return
	var point := Vector2(position.x, position.z)
	var next := point + _velocity * delta
	if _blocked.call(next):
		# Walls stop the body and return a little of the push.
		_velocity *= -0.2
	else:
		position.x = next.x
		position.z = next.y
	_velocity = _velocity.move_toward(Vector2.ZERO, FRICTION * delta)

func _tip_over(delta: float) -> void:
	# An inverted pendulum gains speed as it leans, then bounces once or twice on its side.
	_tip_speed += (4.0 + GRAVITY * 3.0 * sin(_tip)) * delta
	_tip += _tip_speed * delta
	if _tip >= PI * 0.5:
		_tip = PI * 0.5
		if not _hit_ground:
			_land()
		_tip_speed = -_tip_speed * 0.28 if _tip_speed > 1.1 else 0.0
	_visual.rotation.z = _tip * _tip_side
	_visual.position.y = _thickness * sin(_tip)

func _land() -> void:
	_hit_ground = true
	_landed.call(position)

func _slope() -> Basis:
	var point := Vector2(position.x, position.z)
	var east: Vector3 = _ground.call(point + Vector2(0.3, 0.0)) - _ground.call(point - Vector2(0.3, 0.0))
	var south: Vector3 = _ground.call(point + Vector2(0.0, 0.3)) - _ground.call(point - Vector2(0.0, 0.3))
	var normal := south.cross(east).normalized()
	return Basis(Quaternion(Vector3.UP, normal))
