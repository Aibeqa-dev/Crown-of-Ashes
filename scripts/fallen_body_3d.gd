extends Node3D
## A defeated actor falls, slides away from the blow and sinks into the ground. Only this client sees it.

const Motion = preload("res://scripts/asset_motion_3d.gd")
const Ragdoll = preload("res://scripts/ragdoll_3d.gd")
const Cloth = preload("res://scripts/cloth_springs_3d.gd")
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
var _momentum := Vector2.ZERO
var _detailed := false
var _cloth: Cloth
var _ragdoll: Ragdoll
var _space := Transform3D.IDENTITY
var _origin := Vector3.ZERO

## `ground` returns a surface point, `blocked` tests a position and `landed` reports the impact point.
## With details a person falls as a loose body, otherwise the recorded fall is played.
func setup(visual: Node3D, at: Transform3D, push: Vector2, delay: float, thickness: float,
		ground: Callable, blocked: Callable, landed: Callable, momentum := Vector2.ZERO, detailed := false, cloth: Cloth = null) -> void:
	name = "FallenBody"
	transform = at
	_visual = visual
	_ground = ground
	_blocked = blocked
	_landed = landed
	_velocity = push
	_delay = delay
	_thickness = thickness
	_momentum = momentum
	_detailed = detailed
	_cloth = cloth
	add_child(visual)
	var animation := Motion.player_for(visual)
	_humanoid = animation != null and animation.has_animation(&"Death")
	if push.length_squared() > 0.01 and not (_humanoid and detailed):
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
	if _humanoid and _detailed:
		_let_fall(animation)
	elif _humanoid:
		animation.speed_scale = 1.0
		Motion.play(animation, &"Death", false, 0.07, FALL_SPEED, true)
	else:
		if animation != null:
			animation.pause()
		_tip_speed = 2.4

func _let_fall(animation: AnimationPlayer) -> void:
	var rig := _visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	animation.pause()
	if _cloth == null:
		_cloth = Cloth.new()
		_cloth.setup(rig)
		_cloth.enable(true)
	_cloth.go_limp()
	_space = rig.global_transform
	_origin = position
	var into := _space.basis.inverse()
	var push := _velocity
	if push.length_squared() < 0.01:
		push = Vector2.from_angle(randf() * TAU) * 0.7
	_ragdoll = Ragdoll.new()
	_ragdoll.setup(rig, into * Vector3(push.x, 0.25, push.y), into * Vector3(_momentum.x, 0.0, _momentum.y) * 0.8, randf_range(-1.6, 1.6))

func _fall_loose(delta: float) -> void:
	var hips := _space * _ragdoll.center()
	_ragdoll.advance(delta, func(point: Vector3) -> float:
		var at := _space * point
		return (_ground.call(Vector2(at.x, at.z)).y - _space.origin.y) / _space.basis.y.length(),
		_blocked.call(Vector2(hips.x, hips.z)))
	hips = _space * _ragdoll.center()
	position = _ground.call(Vector2(hips.x, hips.z))
	_ragdoll.pose(_space.basis.inverse() * (position - _origin))
	if _ragdoll.landed and not _hit_ground:
		_land()

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			_collapse()
		return
	_age += delta
	if _ragdoll != null:
		if not _ragdoll.asleep:
			_fall_loose(delta)
		position.y = _ground.call(Vector2(position.x, position.z)).y - 0.45 * _sinking()
		if _age >= LIE_SECONDS + SINK_SECONDS:
			queue_free()
		return
	_slide(delta)
	if not _humanoid:
		_tip_over(delta)
	elif not _hit_ground and _age > 0.62:
		_land()
	var settle := smoothstep(0.35, 0.8, _age)
	basis = _tilt.slerp(_slope() * _tilt, settle)
	var surface: Vector3 = _ground.call(Vector2(position.x, position.z))
	position.y = surface.y - 0.45 * _sinking()
	if _age >= LIE_SECONDS + SINK_SECONDS:
		queue_free()

func _sinking() -> float:
	return smoothstep(LIE_SECONDS, LIE_SECONDS + SINK_SECONDS, _age)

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
