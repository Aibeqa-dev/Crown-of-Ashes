extends SkeletonModifier3D
## A wounded hero falls like a loose body and then rolls over into the lying clip that a friend finds.
## The skeleton restores the clip pose after each frame, so the clips stay unchanged.

const Ragdoll = preload("res://scripts/ragdoll_3d.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const ROLL_SECONDS := 0.8

var _ground: Callable
var _blocked: Callable
var _push := Vector2.ZERO
var _ragdoll: Ragdoll
var _space := Transform3D.IDENTITY
var _age := 0.0

func setup(push: Vector2, ground: Callable, blocked: Callable) -> void:
	name = "FallPose"
	_push = push
	_ground = ground
	_blocked = blocked

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if rig == null or is_queued_for_deletion():
		return
	delta = minf(delta, 0.05)
	_age += delta
	if _age >= Drifts.FALL_SECONDS + ROLL_SECONDS:
		queue_free()
		return
	var count := rig.get_bone_count()
	var root := rig.find_bone("Root")
	var seat := rig.get_bone_pose_position(root)
	var turns: Array[Quaternion] = []
	for bone in count:
		turns.append(rig.get_bone_pose_rotation(bone))
	if _ragdoll == null:
		_space = rig.global_transform
		var into := _space.basis.inverse()
		_ragdoll = Ragdoll.new()
		_ragdoll.setup(rig, into * Vector3(_push.x, 0.2, _push.y), Vector3.ZERO, randf_range(-1.2, 1.2))
	var hips := _space * _ragdoll.center()
	_ragdoll.advance(delta, func(point: Vector3) -> float:
		var at := _space * point
		return (_ground.call(Vector2(at.x, at.z)).y - _space.origin.y) / _space.basis.y.length(),
		_blocked.call(Vector2(hips.x, hips.z)))
	_ragdoll.pose(Vector3.ZERO)
	# The node may turn or move while the body falls.
	var back := rig.global_transform.affine_inverse() * _space
	rig.set_bone_pose_position(root, back * rig.get_bone_pose_position(root))
	rig.set_bone_pose_rotation(root, back.basis.get_rotation_quaternion() * rig.get_bone_pose_rotation(root))
	var roll := smoothstep(Drifts.FALL_SECONDS, Drifts.FALL_SECONDS + ROLL_SECONDS, _age)
	if roll > 0.0:
		rig.set_bone_pose_position(root, rig.get_bone_pose_position(root).lerp(seat, roll))
		for bone in count:
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(turns[bone], roll))
