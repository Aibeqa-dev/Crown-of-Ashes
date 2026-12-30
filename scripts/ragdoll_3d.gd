extends RefCounted
## A falling body: joints are points with weight, bones are fixed distances, and the ground stops both.
## Works in the space of the skeleton at the start of the fall. One unit is a little more than a metre there.

const GRAVITY := 11.5
const STEP := 1.0 / 90.0
const POINTS := ["ThighL", "ThighR", "ArmL", "ArmR", "Head", "Top", "ForeL", "ForeR", "PalmL", "PalmR", "ShinL", "ShinR", "FootL", "FootR"]
const RADIUS := [0.105, 0.105, 0.09, 0.09, 0.08, 0.09, 0.045, 0.045, 0.035, 0.035, 0.055, 0.055, 0.05, 0.05]
const LIGHTNESS := [0.35, 0.35, 0.4, 0.4, 0.6, 0.8, 1.0, 1.0, 1.0, 1.0, 0.8, 0.8, 1.0, 1.0]
const HIP_L := 0
const HIP_R := 1
const ARM_L := 2
const ARM_R := 3
const HEAD := 4
const TOP := 5
# Pairs that always keep their distance.
const LINKS := [
	[0, 1], [2, 3], [0, 2], [1, 3], [0, 3], [1, 2], [4, 2], [4, 3], [4, 0], [4, 1], [5, 4],
	[6, 2], [8, 6], [7, 3], [9, 7], [10, 0], [12, 10], [11, 1], [13, 11],
]
# Pairs that may not come closer than this share of their drafted distance, or at least this far.
const SPREAD := [[5, 2, 0.80], [5, 3, 0.80], [8, 2, 0.42], [9, 3, 0.42], [12, 0, 0.45], [13, 1, 0.45]]
const APART := [[10, 11, 0.15], [12, 13, 0.13], [6, 0, 0.16], [7, 1, 0.16], [8, 0, 0.15], [9, 1, 0.15], [8, 5, 0.13], [9, 5, 0.13]]
const LIMBS := [
	["ArmL", "ForeL", "PalmL"], ["ArmR", "ForeR", "PalmR"], ["ThighL", "ShinL", "FootL"], ["ThighR", "ShinR", "FootR"],
]
const REST_SPEED := 0.12

var landed := false
var asleep := false
## More of them hold the bones better and cost more time.
var passes := 6

var _rig: Skeleton3D
var _bones: Dictionary[String, int] = {}
var _index: Dictionary[String, int] = {}
var _at: PackedVector3Array
var _before: PackedVector3Array
var _rest: PackedVector3Array
var _lengths: PackedFloat32Array
var _spreads: PackedFloat32Array
var _start: Dictionary[int, Quaternion] = {}
var _age := 0.0
var _left := 0.0
var _still := 0.0

## Push and motion are speeds in skeleton space.
func setup(rig: Skeleton3D, push: Vector3, motion: Vector3, twist: float) -> void:
	_rig = rig
	for bone in rig.get_bone_count():
		_bones[String(rig.get_bone_name(bone))] = bone
	for point in POINTS.size():
		var name_: String = POINTS[point]
		_index[name_] = point
		var bone: int = _bones["Head" if name_ == "Top" else name_]
		var tip := Vector3(0.0, 0.17, 0.0) if name_ == "Top" else Vector3.ZERO
		_at.append(rig.get_bone_global_pose(bone) * tip)
		_rest.append(rig.get_bone_global_rest(bone) * tip)
	for link: Array in LINKS:
		_lengths.append(_rest[link[0]].distance_to(_rest[link[1]]))
	for link: Array in SPREAD:
		_spreads.append(_rest[link[0]].distance_to(_rest[link[1]]) * float(link[2]))
	for bone in rig.get_bone_count():
		_start[bone] = rig.get_bone_pose_rotation(bone)
	_before = _at.duplicate()
	for point in _at.size():
		# The blow lands high, so the chest leaves first and the feet hold on for a moment.
		var height := clampf(_at[point].y / 1.3, 0.0, 1.2)
		var speed := motion + push * height * height
		if point == ARM_L:
			speed += Vector3(0.0, 0.0, twist)
		elif point == ARM_R:
			speed -= Vector3(0.0, 0.0, twist)
		_before[point] = _at[point] - speed * STEP

## `ground` gives the height of the surface below a point of skeleton space.
func advance(delta: float, ground: Callable, blocked: bool) -> void:
	if asleep:
		return
	_age += delta
	_left = minf(_left + delta, STEP * 4.0)
	var floors := PackedFloat32Array()
	for point in _at:
		floors.append(ground.call(point))
	while _left >= STEP:
		_left -= STEP
		_step(floors, blocked)

func _step(floors: PackedFloat32Array, blocked: bool) -> void:
	var fastest := 0.0
	# Muscles give up from the legs upward.
	var tonus := 1.0 - smoothstep(0.02, 0.34, _age)
	for point in _at.size():
		var speed := (_at[point] - _before[point]) * 0.995
		if blocked:
			speed.x *= -0.1
			speed.z *= -0.1
		_before[point] = _at[point]
		_at[point] += speed + Vector3.DOWN * GRAVITY * STEP * STEP * (1.0 - tonus * 0.75)
		fastest = maxf(fastest, speed.length() / STEP)
	for _pass in passes:
		_hold_bones()
		_bend_joints()
		_stop_at_ground(floors)
	_still = _still + STEP if fastest < REST_SPEED else 0.0
	if _still > 0.35 or _age > 5.5:
		asleep = true

func _hold_bones() -> void:
	for index in LINKS.size():
		_part(LINKS[index][0], LINKS[index][1], _lengths[index], false)
	for index in SPREAD.size():
		_part(SPREAD[index][0], SPREAD[index][1], _spreads[index], true)
	for link: Array in APART:
		_part(link[0], link[1], link[2], true)

func _part(a: int, b: int, length: float, only_push: bool) -> void:
	var line := _at[b] - _at[a]
	var distance := line.length()
	if distance < 0.0001 or (only_push and distance >= length):
		return
	var total: float = LIGHTNESS[a] + LIGHTNESS[b]
	var fix := line * ((distance - length) / distance / total)
	_at[a] += fix * float(LIGHTNESS[a])
	_at[b] -= fix * float(LIGHTNESS[b])

# Knees bend forward and elbows backward.
func _bend_joints() -> void:
	var hips := _frame(_at[HIP_L] - _at[HIP_R], _at[ARM_L] + _at[ARM_R] - _at[HIP_L] - _at[HIP_R]).z
	for limb: Array in LIMBS:
		var top: int = _index[limb[0]]
		var middle: int = _index[limb[1]]
		var end: int = _index[limb[2]]
		var ahead := hips if String(limb[0]).begins_with("Thigh") else -hips
		var bend := (_at[middle] - (_at[top] + _at[end]) * 0.5).dot(ahead)
		if bend < 0.012:
			var fix := ahead * (0.012 - bend) * 0.5
			_at[middle] += fix
			_at[top] -= fix * 0.3
			_at[end] -= fix * 0.5

func _stop_at_ground(floors: PackedFloat32Array) -> void:
	for point in _at.size():
		var lowest: float = floors[point] + float(RADIUS[point])
		if _at[point].y >= lowest:
			continue
		_at[point].y = lowest
		var slide := _at[point] - _before[point]
		var grip := 0.07 if point < 6 else 0.05
		_before[point] = _at[point] - Vector3(slide.x * (1.0 - grip), minf(slide.y, 0.0) * -0.10, slide.z * (1.0 - grip))
		if point < 6:
			landed = true

func center() -> Vector3:
	return (_at[HIP_L] + _at[HIP_R]) * 0.5

## Writes the pose. `shift` moves the skeleton space along with the node that carries the body.
func pose(shift: Vector3) -> void:
	var ease := smoothstep(0.0, 0.14, _age)
	var trunk := _at[ARM_L] + _at[ARM_R] - _at[HIP_L] - _at[HIP_R]
	var trunk_rest := _rest[ARM_L] + _rest[ARM_R] - _rest[HIP_L] - _rest[HIP_R]
	var pelvis := _frame(_at[HIP_L] - _at[HIP_R], trunk) * _frame(_rest[HIP_L] - _rest[HIP_R], trunk_rest).inverse()
	var chest := _frame(_at[ARM_L] - _at[ARM_R], trunk) * _frame(_rest[ARM_L] - _rest[ARM_R], trunk_rest).inverse()
	var skull := _frame(chest.x, _at[TOP] - _at[HEAD]) * _frame(Vector3.RIGHT, _rest[TOP] - _rest[HEAD]).inverse()
	var spine := Basis(pelvis.get_rotation_quaternion().slerp(chest.get_rotation_quaternion(), 0.5))
	var neck := Basis(chest.get_rotation_quaternion().slerp(skull.get_rotation_quaternion(), 0.5))
	var hips := center() - pelvis * ((_rest[HIP_L] + _rest[HIP_R]) * 0.5 - _rig.get_bone_global_rest(_bones["Pelvis"]).origin)
	var root: int = _bones["Root"]
	var seat := hips - _rig.get_bone_global_rest(_bones["Pelvis"]).origin - shift
	_rig.set_bone_pose_position(root, seat)
	_turn("Root", Basis.IDENTITY, Basis.IDENTITY, ease)
	_turn("Pelvis", Basis.IDENTITY, pelvis, ease)
	_turn("Spine", pelvis, spine, ease)
	_turn("Chest", spine, chest, ease)
	_turn("Neck", chest, neck, ease)
	_turn("Head", neck, skull, ease)
	_turn("ClavL", chest, chest, ease)
	_turn("ClavR", chest, chest, ease)
	for limb: Array in LIMBS:
		var parent := pelvis if String(limb[0]).begins_with("Thigh") else chest
		var upper := _aim(parent, limb[0], limb[1])
		var lower := _aim(upper, limb[1], limb[2])
		_turn(limb[0], parent, upper, ease)
		_turn(limb[1], upper, lower, ease)
		var loose := Basis(Vector3.RIGHT, 0.55) if String(limb[2]).begins_with("Foot") else Basis(Vector3.RIGHT, -0.15)
		_turn(limb[2], lower, lower * loose, ease)

func _aim(parent: Basis, from: String, to: String) -> Basis:
	var rest := (_rest[_index[to]] - _rest[_index[from]]).normalized()
	var now := (_at[_index[to]] - _at[_index[from]]).normalized()
	return Basis(Quaternion((parent * rest).normalized(), now)) * parent

func _turn(bone: String, parent: Basis, pose_: Basis, ease: float) -> void:
	var index: int = _bones[bone]
	var local := (parent.inverse() * pose_).get_rotation_quaternion()
	_rig.set_bone_pose_rotation(index, _start[index].slerp(local, ease) if ease < 1.0 else local)

static func _frame(side: Vector3, up: Vector3) -> Basis:
	var x := side.normalized()
	var z := x.cross(up).normalized()
	return Basis(x, z.cross(x), z)
