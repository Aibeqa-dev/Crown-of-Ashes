extends SkeletonModifier3D
## Adds inertia, breathing, glances and gestures on top of the imported clips.
## The skeleton restores the clip pose after each frame, so the clips stay unchanged.

const LEAN_STIFFNESS := 90.0
const LEAN_DAMPING := 11.0
const FLINCH_STIFFNESS := 130.0
const FLINCH_DAMPING := 12.0
const GAZE_RATE := 5.5
const GAZE_YAW_LIMIT := 1.15
const GAZE_PITCH_LIMIT := 0.45
const GESTURE_BLEND := 0.24
const STAND_BONES := ["Root", "Chest", "Head", "ArmL", "ArmR", "ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR"]
# Euler degrees. "swing" is added to "bone" at the given rate.
# Upper arms stay below shoulder height: the clothed meshes tear when raised further.
const GESTURES := {
	&"wave": {"seconds": 1.9, "rate": 11.0, "bone": "ForeL", "swing": Vector3(0, 0, 24),
		"pose": {"ArmL": Vector3(-14, 0, -62), "ForeL": Vector3(-20, 0, -84)}},
	&"stretch": {"seconds": 2.4, "rate": 3.0, "bone": "Chest", "swing": Vector3(5, 0, 0),
		"pose": {"ArmL": Vector3(8, 0, -66), "ArmR": Vector3(8, 0, 66), "ForeL": Vector3(0, 0, -70), "ForeR": Vector3(0, 0, 70), "Chest": Vector3(-11, 0, 0), "Head": Vector3(-14, 0, 0)}},
	&"look_around": {"seconds": 2.8, "rate": 2.3, "bone": "Head", "swing": Vector3(0, 46, 0), "pose": {"Head": Vector3.ZERO}},
}

var gesture: StringName = &""
## Leg swing compared with the clip.
var stride_target := 1.0

var _bones: Dictionary[String, int] = {}
var _phase := 0.0
var _exertion := 0.0
var _exertion_target := 0.0
var _lean := Vector2.ZERO
var _lean_speed := Vector2.ZERO
var _lean_target := Vector2.ZERO
var _flinch := Vector2.ZERO
var _flinch_speed := Vector2.ZERO
var _gaze := Vector2.ZERO
var _gaze_target := Vector2.ZERO
var _stride := 1.0
var _calm := 1.0
var _calm_target := 1.0
var _standing := true
var _gesture_age := 0.0

func setup(rig: Skeleton3D, seed_value: int) -> void:
	name = "CharacterMotion"
	_phase = float(posmod(seed_value, 628)) * 0.01
	for index in rig.get_bone_count():
		_bones[String(rig.get_bone_name(index))] = index
	for bone: String in STAND_BONES + ["Pelvis", "ForeL", "ForeR"]:
		if not _bones.has(bone):
			active = false
	rig.add_child(self)

## Velocity and acceleration use the character's own axes: x is sideways and y is forward.
func drive(velocity: Vector2, acceleration: Vector2, turn_rate: float, running: bool, standing: bool) -> void:
	_standing = standing
	var pitch := clampf(velocity.y * 0.016 + acceleration.y * 0.012, -0.24, 0.24)
	var roll := clampf(turn_rate * velocity.y * 0.014 + acceleration.x * 0.012, -0.22, 0.22)
	_lean_target = Vector2(pitch, -roll) if standing else Vector2.ZERO
	if running or not standing:
		cancel_gesture()
	_exertion_target = 1.0 if running else 0.0

## Direction is where the blow pushes the character, in the character's own axes.
func strike(direction: Vector2, strength: float) -> void:
	cancel_gesture()
	_flinch_speed += Vector2(direction.y, -direction.x) * 6.5 * strength
	_lean_speed += Vector2(direction.y, -direction.x) * 1.8 * strength

func look(yaw: float, pitch: float) -> void:
	_gaze_target = Vector2(clampf(yaw, -GAZE_YAW_LIMIT, GAZE_YAW_LIMIT), clampf(pitch, -GAZE_PITCH_LIMIT, GAZE_PITCH_LIMIT))

## Actions need the clip's own arm and head pose.
func set_busy(busy: bool) -> void:
	_calm_target = 0.0 if busy else 1.0
	if busy:
		cancel_gesture()

func play_gesture(clip: StringName) -> void:
	if gesture.is_empty() and GESTURES.has(clip):
		gesture = clip
		_gesture_age = 0.0

func cancel_gesture() -> void:
	if not gesture.is_empty():
		_gesture_age = maxf(_gesture_age, float(GESTURES[gesture].seconds) - GESTURE_BLEND)

func settle() -> void:
	_lean = Vector2.ZERO
	_lean_speed = Vector2.ZERO
	_flinch = Vector2.ZERO
	_flinch_speed = Vector2.ZERO
	_gaze = Vector2.ZERO
	_gaze_target = Vector2.ZERO
	gesture = &""

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	_advance(minf(delta, 0.05))
	if _standing and _stride > 1.005:
		_lengthen_stride(rig)
	var breath := sin(_phase)
	var depth := 0.014 + 0.05 * _exertion
	_turn(rig, "Root", Vector3(_lean.x, 0.0, _lean.y))
	_turn(rig, "Chest", Vector3(-breath * depth + _flinch.x, _gaze.x * 0.24, _flinch.y))
	# The head stays level while the body leans.
	_turn(rig, "Head", Vector3(_gaze.y + breath * depth * 0.6 - _lean.x * 0.6 + _flinch.x * 0.7,
		_gaze.x * 0.76, _flinch.y * 0.7 - _lean.y * 0.6))
	_turn(rig, "ArmL", Vector3(0.0, 0.0, -breath * depth * 1.3))
	_turn(rig, "ArmR", Vector3(0.0, 0.0, breath * depth * 1.3))
	if not gesture.is_empty():
		_apply_gesture(rig)

func _advance(delta: float) -> void:
	_exertion = move_toward(_exertion, _exertion_target, delta * (0.22 if _exertion_target > _exertion else 0.15))
	_phase = fposmod(_phase + delta * lerpf(1.7, 5.2, _exertion), TAU)
	_calm = move_toward(_calm, _calm_target if _standing else 0.0, delta * 6.0)
	_stride = lerpf(_stride, stride_target if _standing else 1.0, 1.0 - exp(-8.0 * delta))
	_lean_speed += ((_lean_target - _lean) * LEAN_STIFFNESS - _lean_speed * LEAN_DAMPING) * delta
	_lean = (_lean + _lean_speed * delta).limit_length(0.4)
	_flinch_speed += (-_flinch * FLINCH_STIFFNESS - _flinch_speed * FLINCH_DAMPING) * delta
	_flinch = (_flinch + _flinch_speed * delta).limit_length(0.65)
	_gaze = _gaze.lerp(_gaze_target * _calm, 1.0 - exp(-GAZE_RATE * delta))
	if not gesture.is_empty():
		_gesture_age += delta
		if _gesture_age >= float(GESTURES[gesture].seconds):
			gesture = &""

func _lengthen_stride(rig: Skeleton3D) -> void:
	var before := _lowest_foot(rig)
	for bone: String in ["ThighL", "ThighR", "ShinL", "ShinR"]:
		_swing_more(rig, bone, _stride)
	for bone: String in ["ArmL", "ArmR"]:
		_swing_more(rig, bone, 1.0 + (_stride - 1.0) * 0.5)
	# Wider steps lift the feet, so lower the body until the standing foot is back on the ground.
	var root: int = _bones["Root"]
	rig.set_bone_pose_position(root, rig.get_bone_pose_position(root) + Vector3.UP * (before - _lowest_foot(rig)))

func _lowest_foot(rig: Skeleton3D) -> float:
	var lowest := INF
	for side: String in ["L", "R"]:
		var pose := Transform3D.IDENTITY
		for bone: String in ["Pelvis", "Thigh" + side, "Shin" + side, "Foot" + side]:
			pose *= rig.get_bone_pose(_bones[bone])
		lowest = minf(lowest, pose.origin.y)
	return lowest

func _swing_more(rig: Skeleton3D, bone: String, amount: float) -> void:
	var index: int = _bones[bone]
	var pose := rig.get_bone_pose_rotation(index)
	if pose.w < 0.0:
		pose = -pose
	var angle := pose.get_angle()
	if angle > 0.001:
		rig.set_bone_pose_rotation(index, Quaternion(pose.get_axis().normalized(), angle * amount))

func _apply_gesture(rig: Skeleton3D) -> void:
	var move: Dictionary = GESTURES[gesture]
	var length: float = move.seconds
	var weight := smoothstep(0.0, GESTURE_BLEND, _gesture_age) * (1.0 - smoothstep(length - GESTURE_BLEND, length, _gesture_age))
	var pose: Dictionary = move.pose
	for bone: String in pose:
		var angles: Vector3 = pose[bone]
		if bone == move.bone:
			angles += move.swing * sin(_gesture_age * float(move.rate))
		var index: int = _bones[bone]
		var target := Quaternion.from_euler(Vector3(deg_to_rad(angles.x), deg_to_rad(angles.y), deg_to_rad(angles.z)))
		rig.set_bone_pose_rotation(index, rig.get_bone_pose_rotation(index).slerp(target, weight))

func _turn(rig: Skeleton3D, bone: String, angles: Vector3) -> void:
	var index: int = _bones[bone]
	rig.set_bone_pose_rotation(index, Quaternion.from_euler(angles) * rig.get_bone_pose_rotation(index))
