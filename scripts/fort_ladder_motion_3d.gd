extends RefCounted
## Alternates opposing hands and feet between fixed rungs on the existing hero rig.

const WallLadder = preload("res://scripts/fort_ladder_path.gd")
const LIMBS := [
	["ArmL", "ForeL", "PalmL"], ["ArmR", "ForeR", "PalmR"],
	["ThighL", "ShinL", "FootL"], ["ThighR", "ShinR", "FootR"],
]

var _rig: Skeleton3D
var _limbs: Array[Vector3i] = []
var _entry := {}

func _init(rig: Skeleton3D) -> void:
	_rig = rig
	if not is_instance_valid(_rig):
		return
	for names: Array in LIMBS:
		var chain := Vector3i(_rig.find_bone(names[0]), _rig.find_bone(names[1]), _rig.find_bone(names[2]))
		if mini(chain.x, mini(chain.y, chain.z)) < 0:
			_limbs.clear()
			return
		_limbs.append(chain)
		for joint: int in [chain.x, chain.y, chain.z]:
			_entry[joint] = _rig.get_bone_pose_rotation(joint)

func apply_pose(face: Vector3, outward: Vector3, rise: float, lift: float, weight: float) -> void:
	if _limbs.is_empty() or not is_instance_valid(_rig):
		return
	for joint: int in _entry:
		_rig.reset_bone_pose(joint)
	_rig.force_update_all_bone_transforms()
	var across := outward.cross(Vector3.UP)
	for index in _limbs.size():
		var hand := index < 2
		var side := 1.0 if index % 2 == 0 else -1.0
		var alternate := index == 1 or index == 2
		var width := 0.15 if hand else 0.094
		var rung := _rung(lift + (0.77 if hand else 0.13), rise, alternate)
		var contact := face + across * width * side + Vector3.UP * (rung.x + (0.0 if hand else 0.047))
		contact += outward * (rung.y + (0.018 if hand else 0.062))
		var bend := across * side * 0.5 - Vector3.UP * 0.7 + outward * 0.65 if hand else -outward
		var local_bend := _rig.global_basis.inverse() * bend
		_reach(_limbs[index], _rig.to_local(contact), local_bend, hand)
	for joint: int in _entry:
		var posed := _rig.get_bone_pose_rotation(joint)
		_rig.set_bone_pose_rotation(joint, (_entry[joint] as Quaternion).slerp(posed, weight))
	_rig.force_update_all_bone_transforms()

func finish() -> void:
	if not is_instance_valid(_rig):
		return
	for joint: int in _entry:
		_rig.set_bone_pose_rotation(joint, _entry[joint])

## A grip stays on the same rung until its moving phase. The reversed climb visits the same grips.
static func _rung(reach: float, rise: float, alternate: bool) -> Vector2:
	var max_rung := maxi(0, floori((rise + 0.04 - WallLadder.FIRST_RUNG) / WallLadder.RUNG_SPACING))
	var phase := 1 if alternate else 0
	var stride := 2.0 * WallLadder.RUNG_SPACING
	var cursor := (reach - WallLadder.FIRST_RUNG - phase * WallLadder.RUNG_SPACING) / stride
	var rung := floori(cursor) * 2 + phase
	var from := clampi(rung, 0, max_rung)
	var to := clampi(rung + 2, 0, max_rung)
	var travel := smoothstep(0.50, 0.98, cursor - floorf(cursor))
	var height := WallLadder.FIRST_RUNG + lerpf(from, to, travel) * WallLadder.RUNG_SPACING
	return Vector2(height, sin(travel * PI) * 0.060 if from != to else 0.0)

func _reach(chain: Vector3i, goal: Vector3, bend: Vector3, hand: bool) -> void:
	var joint := _rig.get_bone_global_pose(chain.x).origin
	var upper := _rig.get_bone_pose_position(chain.y)
	var lower := _rig.get_bone_pose_position(chain.z)
	var first := upper.length()
	var second := lower.length()
	var span := goal - joint
	if span.length_squared() < 0.000001 or minf(first, second) < 0.001:
		return
	var direction := span.normalized()
	var pole := (bend - direction * bend.dot(direction)).normalized()
	if pole.is_zero_approx():
		pole = direction.cross(Vector3.RIGHT).normalized()
	var distance := clampf(span.length(), absf(first - second) + 0.001, first + second - 0.001)
	var along := (first * first - second * second + distance * distance) / (2.0 * distance)
	var elbow := direction * along + pole * sqrt(maxf(0.0, first * first - along * along))
	_point_bone(chain.x, upper, elbow)
	_rig.force_update_all_bone_transforms()
	_point_bone(chain.y, lower, direction * distance - elbow)
	if not hand:
		_rig.force_update_all_bone_transforms()
		var parent := _rig.get_bone_global_pose(chain.y).basis.orthonormalized()
		var boot := _rig.get_bone_global_rest(chain.z).basis.orthonormalized()
		_rig.set_bone_pose_rotation(chain.z, (parent.inverse() * boot).get_rotation_quaternion())

func _point_bone(bone: int, from: Vector3, direction: Vector3) -> void:
	var global_basis := _rig.get_bone_global_pose(bone).basis.orthonormalized()
	var turn := Quaternion((global_basis * from).normalized(), direction.normalized())
	var parent := _rig.get_bone_parent(bone)
	var parent_basis := _rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	_rig.set_bone_pose_rotation(bone, (parent_basis.inverse() * Basis(turn) * global_basis).get_rotation_quaternion())
