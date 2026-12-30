extends Node3D
## A defeated actor falls as a loose body, slides away from the blow and sinks into the ground. Only this client sees it.

const Motion = preload("res://scripts/asset_motion_3d.gd")
const Ragdoll = preload("res://scripts/ragdoll_3d.gd")
const Carcass = preload("res://scripts/carcass_3d.gd")
const Cloth = preload("res://scripts/cloth_springs_3d.gd")
const LIE_SECONDS := 7.0
const SINK_SECONDS := 1.3
# When a volley or a flood kills many at once, their bodies are worked out more roughly.
const MANY := 8
const ROUGH_PASSES := 3

static var _falling := 0

var _visual: Node3D
var _ground: Callable
var _blocked: Callable
var _landed: Callable
var _push := Vector2.ZERO
var _momentum := Vector2.ZERO
var _delay := 0.0
var _age := 0.0
var _hit_ground := false
var _cloth: Cloth
# A Ragdoll or a Carcass.
var _loose: RefCounted
var _space := Transform3D.IDENTITY
var _origin := Vector3.ZERO

## `ground` returns a surface point, `blocked` tests a position and `landed` reports the impact point.
func setup(visual: Node3D, at: Transform3D, push: Vector2, delay: float,
		ground: Callable, blocked: Callable, landed: Callable, momentum := Vector2.ZERO, cloth: Cloth = null) -> void:
	name = "FallenBody"
	transform = at
	_visual = visual
	_ground = ground
	_blocked = blocked
	_landed = landed
	_push = push
	_delay = delay
	_momentum = momentum
	_cloth = cloth
	add_child(visual)
	if delay <= 0.0:
		_collapse()

## Starts to sink at once, to make room for others.
func leave() -> void:
	_age = maxf(_age, LIE_SECONDS)

func _exit_tree() -> void:
	if _loose != null and not _loose.asleep:
		_falling -= 1

func _collapse() -> void:
	_let_go()
	if _loose != null:
		_falling += 1
		if _falling > MANY:
			_loose.passes = ROUGH_PASSES

func _let_go() -> void:
	var animation := Motion.player_for(_visual)
	if animation != null:
		animation.pause()
	_origin = position
	var push := _push
	if push.length_squared() < 0.01:
		push = Vector2.from_angle(randf() * TAU) * 0.7
	if Carcass.fits(_visual):
		_space = _visual.global_transform
		var into := _space.basis.inverse()
		var carcass := Carcass.new()
		carcass.setup(_visual, into * Vector3(push.x, 0.2, push.y) * 0.6, into * Vector3(_momentum.x, 0.0, _momentum.y) * 0.8,
			_space.basis.y.length())
		_loose = carcass
		return
	var rigs := _visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return
	var rig: Skeleton3D = rigs[0]
	if _cloth == null:
		_cloth = Cloth.new()
		_cloth.setup(rig)
	_cloth.enable(true)
	_cloth.go_limp()
	_space = rig.global_transform
	var into := _space.basis.inverse()
	var ragdoll := Ragdoll.new()
	ragdoll.setup(rig, into * Vector3(push.x, 0.25, push.y), into * Vector3(_momentum.x, 0.0, _momentum.y) * 0.8, randf_range(-1.6, 1.6))
	_loose = ragdoll

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			_collapse()
		return
	_age += delta
	if _loose != null and not _loose.asleep:
		_fall(delta)
	position.y = _ground.call(Vector2(position.x, position.z)).y - 0.45 * smoothstep(LIE_SECONDS, LIE_SECONDS + SINK_SECONDS, _age)
	if _age >= LIE_SECONDS + SINK_SECONDS:
		queue_free()

func _fall(delta: float) -> void:
	var middle: Vector3 = _space * _loose.center()
	_loose.advance(delta, func(point: Vector3) -> float:
		var at := _space * point
		return (_ground.call(Vector2(at.x, at.z)).y - _space.origin.y) / _space.basis.y.length(),
		_blocked.call(Vector2(middle.x, middle.z)))
	middle = _space * _loose.center()
	position = _ground.call(Vector2(middle.x, middle.z))
	if _loose.asleep:
		_falling -= 1
	_loose.pose(_space.basis.inverse() * (position - _origin))
	if _loose.landed and not _hit_ground:
		_hit_ground = true
		_landed.call(position)
