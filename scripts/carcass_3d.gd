extends RefCounted
## A falling animal: the trunk is a stiff frame of points, the head and the legs hang on it as loose rods.
## Works like ragdoll_3d.gd, but for models made of separate parts. Places are in the space of the model.

const STEP := 1.0 / 90.0
# In world units, the same fall as in ragdoll_3d.gd.
const GRAVITY := 6.4
const REST_SPEED := 0.12
const NECK := 0
const RUMP := 1
const TOP := 2
const HIPS := 3
const FOOT_RADIUS := 0.03
# The legs give way to one side, so that the animal does not sit down on its belly.
const TOPPLE := 1.7
const TOPPLE_SECONDS := 1.6
const LYING := 0.40

var landed := false
var asleep := false
## More of them hold the shape better and cost more time.
var passes := 5

var _body: Node3D
var _head: Node3D
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _at := PackedVector3Array()
var _before := PackedVector3Array()
var _rest := PackedVector3Array()
var _radius := PackedFloat32Array()
var _light := PackedFloat32Array()
# Pairs of points with their distance. The stiff ones always keep it, the others only do not come closer.
var _links := PackedInt32Array()
var _lengths := PackedFloat32Array()
var _limits := PackedInt32Array()
var _least := PackedFloat32Array()
var _start: Dictionary[Node3D, Transform3D] = {}
var _trunk := 0
var _skull := 0
var _knees := PackedInt32Array()
var _feet := PackedInt32Array()
var _frame_rest := Basis.IDENTITY
var _middle_rest := Vector3.ZERO
var _aside := Vector3.ZERO
var _half := 0.1
var _gravity := GRAVITY
var _age := 0.0
var _left := 0.0
var _still := 0.0

## True for a model that is built of the parts which this class can move.
static func fits(model: Node3D) -> bool:
	return model.has_node(^"Body/Head") and model.has_node(^"Leg1")

## Push and motion are speeds in the space of the model, `size` is its scale.
func setup(model: Node3D, push: Vector3, motion: Vector3, size: float) -> void:
	_gravity = GRAVITY / size
	_body = model.get_node(^"Body")
	_head = _body.get_node(^"Head")
	while model.has_node("Leg%d" % _legs.size()):
		var leg: Node3D = model.get_node("Leg%d" % _legs.size())
		_legs.append(leg)
		_shins.append(leg.get_node_or_null(^"Shin"))
	var bulk := _bounds(_body)
	var half := bulk.size.x * 0.43
	_half = half
	# The drawn mesh hangs below its joint by the place of the joint in the model.
	var neck := _joint(_head)
	_add(neck, _body.transform * _head.position, half * 0.8, 0.5)
	for place: Vector3 in [Vector3(0.0, bulk.get_center().y, bulk.position.z + half * 0.6), Vector3(0.0, bulk.end.y - half * 0.7, bulk.get_center().z)]:
		_add(place, _body.transform * place, half * (0.9 if _at.size() == RUMP else 0.7), 0.4)
	for leg in _legs:
		var hip := _joint(leg)
		_add(hip, leg.position, maxf(0.04, half - absf(hip.x)), 0.5)
	_trunk = _at.size()
	for a in _trunk:
		for b in range(a + 1, _trunk):
			_link(a, b)
	_skull = _at.size()
	var skull := _bounds(_head).get_center()
	_add(skull, _body.transform * (_head.transform * (skull - neck)), half * 0.55, 0.9)
	_link(NECK, _skull)
	_keep_off(_skull, RUMP, 0.80)
	_keep_off(_skull, TOP, 0.75)
	for index in _legs.size():
		var leg := _legs[index]
		var shin := _shins[index]
		var hip := _rest[HIPS + index]
		var joint := HIPS + index
		if shin != null:
			var knee := _joint(shin)
			_knees.append(_at.size())
			_add(knee, leg.transform * (knee - hip), 0.045, 0.9)
			_link(joint, _at.size() - 1)
			joint = _at.size() - 1
			_feet.append(_at.size())
			var foot := Vector3(knee.x, FOOT_RADIUS, knee.z)
			_add(foot, leg.transform * (shin.transform * (foot - knee)), FOOT_RADIUS, 1.0)
			_keep_off(_feet[index], HIPS + index, 0.62)
			_keep_off(_knees[index], TOP, 0.88)
		else:
			_knees.append(-1)
			_feet.append(_at.size())
			var foot := Vector3(hip.x, FOOT_RADIUS, _bounds(leg).get_center().z)
			_add(foot, leg.transform * (foot - hip), FOOT_RADIUS, 1.0)
		_link(joint, _feet[index])
		_keep_off(_feet[index], TOP, 0.85)
	# A pair of legs does not cross.
	for index in range(0, _legs.size() - 1, 2):
		_keep_off(_feet[index], _feet[index + 1], 0.45)
	_frame_rest = _frame(_rest)
	_middle_rest = _middle(_rest)
	for part: Node3D in [_body, _head] + _legs + _shins:
		if part != null:
			_start[part] = part.transform
	var side := push.x if absf(push.x) > 0.15 else (1.0 if randf() < 0.5 else -1.0)
	_aside = _body.transform.basis.x.normalized() * signf(side)
	_before = _at.duplicate()
	var tall := maxf(0.1, _rest[TOP].y)
	for point in _at.size():
		var height := clampf(_at[point].y / tall, 0.0, 1.2)
		var speed := motion + (push + _aside * 0.7) * height
		_before[point] = _at[point] - speed * STEP

# The place of a joint in the model at rest.
static func _joint(part: Node3D) -> Vector3:
	return -(part.get_child(0) as MeshInstance3D).position

static func _bounds(part: Node3D) -> AABB:
	return (part.get_child(0) as MeshInstance3D).mesh.get_aabb()

func _add(rest: Vector3, now: Vector3, radius: float, lightness: float) -> void:
	_rest.append(rest)
	_at.append(now)
	_radius.append(radius)
	_light.append(lightness)

func _link(a: int, b: int) -> void:
	_links.append(a)
	_links.append(b)
	_lengths.append(_rest[a].distance_to(_rest[b]))

func _keep_off(a: int, b: int, share: float) -> void:
	_limits.append(a)
	_limits.append(b)
	_least.append(_rest[a].distance_to(_rest[b]) * share)

## `ground` gives the height of the surface below a point of the model space.
func advance(delta: float, ground: Callable, blocked: bool) -> void:
	if asleep:
		return
	_age += delta
	_left = minf(_left + delta, STEP * 4.0)
	var floors := PackedFloat32Array()
	for index in _at.size():
		floors.append(float(ground.call(_at[index])) + _radius[index])
	if _age == delta:
		# On a slope an animal topples downhill.
		var rise := floors[HIPS + 1] - floors[HIPS]
		if absf(rise) > 0.1 * _rest[HIPS].distance_to(_rest[HIPS + 1]):
			_aside = _body.transform.basis.x.normalized() * -signf(rise)
	while _left >= STEP:
		_left -= STEP
		_step(floors, blocked)

func _step(floors: PackedFloat32Array, blocked: bool) -> void:
	var fastest := 0.0
	var roll := Vector3.ZERO
	var middle := _middle(_at)
	if _age < TOPPLE_SECONDS and _frame(_at).y.y > LYING:
		roll = Vector3.UP.cross(_aside) * (TOPPLE * _gravity / _half * STEP * STEP)
	# The legs hold a little longer than the mind.
	var fall := Vector3.DOWN * _gravity * STEP * STEP * lerpf(0.35, 1.0, smoothstep(0.0, 0.25, _age))
	for point in _at.size():
		var speed := (_at[point] - _before[point]) * 0.995
		if blocked:
			speed.x *= -0.1
			speed.z *= -0.1
		_before[point] = _at[point]
		_at[point] += speed + fall
		if point < _trunk:
			_at[point] += roll.cross(_before[point] - middle)
		fastest = maxf(fastest, speed.length())
	for _pass in passes:
		for index in _lengths.size():
			_part(_links[index * 2], _links[index * 2 + 1], _lengths[index], false)
		for index in _least.size():
			_part(_limits[index * 2], _limits[index * 2 + 1], _least[index], true)
		for point in _at.size():
			if _at[point].y < floors[point]:
				_touch(point, floors[point])
	_still = _still + STEP if fastest < REST_SPEED * STEP * (1.0 if _age < 2.2 else 4.0) else 0.0
	if _still > 0.35 or _age > 5.0:
		asleep = true

func _part(a: int, b: int, length: float, only_push: bool) -> void:
	var line := _at[b] - _at[a]
	var distance := line.length()
	if distance < 0.0001 or (only_push and distance >= length):
		return
	var fix := line * ((distance - length) / distance / (_light[a] + _light[b]))
	_at[a] += fix * _light[a]
	_at[b] -= fix * _light[b]

func _touch(point: int, lowest: float) -> void:
	_at[point].y = lowest
	var slide := _at[point] - _before[point]
	_before[point] = _at[point] - Vector3(slide.x * 0.93, minf(slide.y, 0.0) * -0.10, slide.z * 0.93)
	if point < _trunk:
		landed = true

func center() -> Vector3:
	return _middle(_at)

func _middle(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for index in _trunk:
		sum += points[index]
	return sum / _trunk

func _frame(points: PackedVector3Array) -> Basis:
	var side := points[HIPS + 1] - points[HIPS]
	if _legs.size() > 3:
		side += points[HIPS + 3] - points[HIPS + 2]
	var ahead := (points[NECK] - points[RUMP]).normalized()
	var up := ahead.cross(side).normalized()
	return Basis(up.cross(ahead), up, ahead)

## Writes the pose. `shift` moves the model space along with the node that carries the body.
func pose(shift: Vector3) -> void:
	var ease := smoothstep(0.0, 0.12, _age)
	var turn := _frame(_at) * _frame_rest.inverse()
	var trunk := Transform3D(turn, _middle(_at) - turn * _middle_rest - shift)
	_place(_body, trunk, ease)
	var neck := _rest[NECK]
	var skull := _aim(turn, _rest[_skull] - neck, _at[_skull] - trunk * neck - shift)
	_place(_head, trunk.affine_inverse() * Transform3D(skull, trunk * neck), ease)
	for index in _legs.size():
		var hip := HIPS + index
		var knee := _knees[index]
		var end := knee if knee >= 0 else _feet[index]
		var top := trunk * _rest[hip]
		var leg := Transform3D(_aim(turn, _rest[end] - _rest[hip], _at[end] - shift - top), top)
		_place(_legs[index], leg, ease)
		if knee >= 0:
			var bend := leg * (_rest[knee] - _rest[hip])
			var foot := _feet[index]
			var shin := Transform3D(_aim(leg.basis, _rest[foot] - _rest[knee], _at[foot] - shift - bend), bend)
			_place(_shins[index], leg.affine_inverse() * shin, ease)

func _place(part: Node3D, to: Transform3D, ease: float) -> void:
	part.transform = _start[part].interpolate_with(to, ease) if ease < 1.0 else to

static func _aim(parent: Basis, rest: Vector3, now: Vector3) -> Basis:
	return Basis(Quaternion((parent * rest).normalized(), now.normalized())) * parent
