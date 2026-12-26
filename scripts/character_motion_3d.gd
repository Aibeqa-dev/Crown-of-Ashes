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
const NEEDED_BONES := [
	"Root", "Pelvis", "Spine", "Chest", "Neck", "Head", "ClavL", "ClavR", "ArmL", "ArmR", "ForeL", "ForeR", "PalmR",
	"ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR",
]
const FOOT_REACH := 0.22
# Where the arm that shields the face points, in the axes of the chest: x to the left, z ahead.
const SHIELD_ARM := Vector3(0.28, 0.44, 0.86)
const SHIELD_FORE := Vector3(-0.86, 0.46, 0.20)
const HeldItem = preload("res://scripts/held_item_3d.gd")
const Cloth = preload("res://scripts/cloth_springs_3d.gd")
const Wind = preload("res://scripts/wind.gd")
const GUARD_BONES := ["ClavL", "ArmL", "ForeL", "PalmL"]
# Euler degrees. "swing" is added to "bone" at the given rate.
const GESTURES := {
	&"wave": {"seconds": 1.9, "rate": 11.0, "bone": "ForeL", "swing": Vector3(0, 0, 22),
		"pose": {"ClavL": Vector3(0, 0, 8), "ArmL": Vector3(-20, 0, 52), "ForeL": Vector3(-14, 0, 78)}},
	&"stretch": {"seconds": 2.6, "rate": 3.0, "bone": "Chest", "swing": Vector3(4, 0, 0),
		"pose": {"ClavL": Vector3(0, 0, 12), "ClavR": Vector3(0, 0, -12), "ArmL": Vector3(-24, 0, 78), "ArmR": Vector3(-24, 0, -78),
			"ForeL": Vector3(0, 0, 62), "ForeR": Vector3(0, 0, -62), "Spine": Vector3(-7, 0, 0), "Chest": Vector3(-9, 0, 0), "Head": Vector3(-14, 0, 0)}},
	&"look_around": {"seconds": 2.8, "rate": 2.3, "bone": "Head", "swing": Vector3(0, 46, 0), "pose": {"Head": Vector3.ZERO}},
}

var gesture: StringName = &""
## Leg swing compared with the clip.
var stride_target := 1.0
## Returns the surface point below a position, so that both feet find the slope.
var ground: Callable
var held: HeldItem
## Carries a shield before the body while walking.
var guarding := false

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
var _cloth: Cloth
var _pole := 0.0
var _pole_pose: Array[Quaternion] = []
# The wind in the axes of the world and of the character, and how far the arm is raised against it.
var _wind := Vector2.ZERO
var _push := Vector2.ZERO
var _shield := 0.0
var _shield_target := 0.0
var _shield_pose: Array[Quaternion] = []
var _guard := 0.0
var _guard_pose: Dictionary[int, Quaternion] = {}
var _foot_lift: Dictionary[String, float] = {"L": 0.0, "R": 0.0}

func setup(rig: Skeleton3D, seed_value: int) -> void:
	name = "CharacterMotion"
	_phase = float(posmod(seed_value, 628)) * 0.01
	for index in rig.get_bone_count():
		_bones[String(rig.get_bone_name(index))] = index
	for bone: String in NEEDED_BONES:
		if not _bones.has(bone):
			active = false
			rig.add_child(self)
			return
	rig.add_child(self)
	_cloth = Cloth.new()
	_cloth.setup(rig)
	_pole_pose = _shape_pole_arm(rig)
	_shield_pose = _shape_shield_arm(rig)

## The arm of the shield is held as in the clip of a block.
func learn_guard(block: Animation) -> void:
	for track in block.get_track_count():
		var bone := String(block.track_get_path(track).get_concatenated_subnames())
		if block.track_get_type(track) == Animation.TYPE_ROTATION_3D and bone in GUARD_BONES and _bones.has(bone):
			_guard_pose[_bones[bone]] = block.rotation_track_interpolate(track, 0.0)

## Turns the detailed movement on or off, cloth included.
func enable(on: bool) -> void:
	active = on and not _pole_pose.is_empty()
	if _cloth != null:
		_cloth.enable(active)

## Velocity and acceleration use the character's own axes: x is sideways and y is forward.
func drive(velocity: Vector2, acceleration: Vector2, turn_rate: float, running: bool, standing: bool) -> void:
	_standing = standing
	var pitch := clampf(velocity.y * 0.016 + acceleration.y * 0.012, -0.24, 0.24)
	var roll := clampf(turn_rate * velocity.y * 0.014 + acceleration.x * 0.012, -0.22, 0.22)
	_lean_target = Vector2(pitch, -roll) if standing else Vector2.ZERO
	if running or not standing or velocity.length_squared() > 0.25:
		cancel_gesture()
	_exertion_target = 1.0 if running else 0.0
	if standing:
		# The body leans against the wind.
		_lean_target -= Vector2(_push.y * 0.20, -_push.x * 0.12) * _push.length()

## Leans the character against the wind. Whoever faces a harsh wind holds an arm before the face.
func brace(wind: Vector2, push: Vector2, loaded: bool) -> void:
	_wind = wind
	_push = push
	var power := push.length()
	var facing := -push.y / maxf(power, 0.001)
	_shield_target = 0.0 if loaded else smoothstep(Wind.HARSH - 0.08, Wind.HARSH + 0.08, power) * smoothstep(-0.15, 0.45, facing)
	if _shield_target > 0.3:
		cancel_gesture()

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
	if _cloth != null:
		_cloth.settle()

## Stops steering a defeated body. The clothes keep swinging.
func let_go() -> Cloth:
	active = false
	return _cloth

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	if _cloth != null:
		_cloth.refresh()
		_cloth.wind(Vector3(0.5, 0.0, 0.3) * (sin(_phase) + 0.6 * sin(_phase * 2.0 + 1.0)) * 0.4
			+ Vector3(_wind.x, 0.0, _wind.y) * _wind.length() * (2.6 + 0.8 * sin(_phase * 3.0)))
	_advance(minf(delta, 0.05))
	if _standing and _stride > 1.005:
		_lengthen_stride(rig)
	var breath := sin(_phase)
	var depth := 0.014 + 0.05 * _exertion
	_turn(rig, "Root", Vector3(_lean.x, 0.0, _lean.y))
	_turn(rig, "Spine", Vector3(-breath * depth * 0.4 + _flinch.x * 0.5, _gaze.x * 0.10, _flinch.y * 0.5))
	_turn(rig, "Chest", Vector3(-breath * depth * 0.6 + _flinch.x * 0.6, _gaze.x * 0.16, _flinch.y * 0.6))
	# The head stays level while the body leans.
	var nod := Vector3(_gaze.y + breath * depth * 0.6 - _lean.x * 0.6 + _flinch.x * 0.6,
		_gaze.x * 0.74, _flinch.y * 0.6 - _lean.y * 0.6)
	_turn(rig, "Neck", nod * 0.4)
	_turn(rig, "Head", nod * 0.6)
	_turn(rig, "ClavL", Vector3(0.0, 0.0, breath * depth * 1.1))
	_turn(rig, "ClavR", Vector3(0.0, 0.0, -breath * depth * 1.1))
	_hold_pole(rig, delta)
	_hold_guard(rig, delta)
	_shield_face(rig, delta)
	if not gesture.is_empty():
		_apply_gesture(rig)
	if _standing and ground.is_valid():
		_plant_feet(rig, delta)

# A spear stands upright beside the body: the forearm points ahead with the thumb on top.
func _shape_pole_arm(rig: Skeleton3D) -> Array[Quaternion]:
	var upper := rig.get_bone_rest(_bones["ForeR"]).origin.normalized()
	var lower := rig.get_bone_rest(_bones["PalmR"]).origin.normalized()
	var arm := Quaternion(upper, Vector3(-0.30, -0.95, -0.05).normalized())
	var fore := Quaternion(Vector3.UP, 0.18) * Quaternion(Vector3.RIGHT, deg_to_rad(-88.0)) * Quaternion(lower, Vector3.DOWN)
	var palm := Quaternion(Vector3.RIGHT, deg_to_rad(-88.0))
	return [arm, arm.inverse() * fore, fore.inverse() * palm]

# The upper arm points ahead and up, and the forearm lies across the brow.
func _shape_shield_arm(rig: Skeleton3D) -> Array[Quaternion]:
	var upper := rig.get_bone_rest(_bones["ForeL"]).origin.normalized()
	var arm := Quaternion(upper, SHIELD_ARM.normalized())
	var fore := Quaternion(upper, SHIELD_FORE.normalized())
	return [arm, arm.inverse() * fore]

func _shield_face(rig: Skeleton3D, delta: float) -> void:
	var wanted := _shield_target * _calm if _standing else 0.0
	_shield = move_toward(_shield, wanted, delta * 2.6)
	if _shield <= 0.001:
		return
	var weight := smoothstep(0.0, 1.0, _shield)
	# The gusts tug at the arm.
	var tug := Quaternion(Vector3.RIGHT, 0.05 * sin(_phase * 5.0) * weight)
	for step in 2:
		var bone: int = _bones[["ArmL", "ForeL"][step]]
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(tug * _shield_pose[step], weight))
	_turn(rig, "Head", Vector3(0.16 * weight, 0.0, 0.0))

func _hold_guard(rig: Skeleton3D, delta: float) -> void:
	_guard = move_toward(_guard, 1.0 if guarding and _standing and is_instance_valid(held) and held.is_calm() else 0.0, delta * 5.0)
	if _guard <= 0.0:
		return
	var weight := smoothstep(0.0, 1.0, _guard)
	for bone in _guard_pose:
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(_guard_pose[bone], weight))

func _hold_pole(rig: Skeleton3D, delta: float) -> void:
	var wanted := is_instance_valid(held) and held.is_pole() and held.is_calm() and _standing
	_pole = move_toward(_pole, 1.0 if wanted else 0.0, delta * 5.0)
	if _pole <= 0.0:
		return
	var weight := smoothstep(0.0, 1.0, _pole) * 0.94
	for step in 3:
		var bone: int = _bones[["ArmR", "ForeR", "PalmR"][step]]
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(_pole_pose[step], weight))

# Lowers the body to the lower foot and bends the other knee, so nobody floats on a slope.
func _plant_feet(rig: Skeleton3D, delta: float) -> void:
	var space := rig.global_transform
	var scale_y := space.basis.y.length()
	var feet: Dictionary[String, Transform3D] = {}
	var ease := 1.0 - exp(-14.0 * delta)
	var drop := 0.0
	for side: String in _foot_lift:
		var pose := rig.get_bone_global_pose(_bones["Foot" + side])
		feet[side] = pose
		var at := space * pose.origin
		var surface: Vector3 = ground.call(Vector2(at.x, at.z))
		var lift := clampf((surface.y - space.origin.y) / scale_y, -FOOT_REACH, FOOT_REACH)
		_foot_lift[side] = lerpf(_foot_lift[side], lift, ease)
		drop = minf(drop, _foot_lift[side])
	if absf(_foot_lift["L"]) < 0.008 and absf(_foot_lift["R"]) < 0.008:
		return
	var root: int = _bones["Root"]
	rig.set_bone_pose_position(root, rig.get_bone_pose_position(root) + Vector3.UP * drop)
	for side: String in feet:
		reach_foot(rig, _bones, side, feet[side], feet[side].origin + Vector3.UP * _foot_lift[side])

## Bends a leg so that its foot stands at the target. The foot keeps its own turn.
static func reach_foot(rig: Skeleton3D, bones: Dictionary[String, int], side: String, foot: Transform3D, target: Vector3) -> void:
	var pelvis := rig.get_bone_global_pose(bones["Pelvis"])
	var thigh := pelvis * rig.get_bone_pose(bones["Thigh" + side])
	var shin := thigh * rig.get_bone_pose(bones["Shin" + side])
	var upper := thigh.origin.distance_to(shin.origin)
	var lower := shin.origin.distance_to((shin * rig.get_bone_pose(bones["Foot" + side])).origin)
	var line := target - thigh.origin
	var reach := clampf(line.length(), absf(upper - lower) + 0.01, (upper + lower) * 0.998)
	line = line.normalized()
	var ahead := shin.basis.z - line * shin.basis.z.dot(line)
	if ahead.length_squared() < 0.0001:
		return
	var along := (reach * reach + upper * upper - lower * lower) / (2.0 * reach)
	var knee := thigh.origin + line * along + ahead.normalized() * sqrt(maxf(0.0, upper * upper - along * along))
	var ankle := thigh.origin + line * reach
	var turn := Quaternion((shin.origin - thigh.origin).normalized(), (knee - thigh.origin).normalized())
	var thigh_basis := Basis(turn) * thigh.basis
	var old_ankle := shin * rig.get_bone_pose(bones["Foot" + side]).origin
	var bent := Basis(turn) * shin.basis
	var bend := Quaternion((turn * (old_ankle - shin.origin)).normalized(), (ankle - knee).normalized())
	var shin_basis := Basis(bend) * bent
	rig.set_bone_pose_rotation(bones["Thigh" + side], (pelvis.basis.inverse() * thigh_basis).get_rotation_quaternion())
	rig.set_bone_pose_rotation(bones["Shin" + side], (thigh_basis.inverse() * shin_basis).get_rotation_quaternion())
	rig.set_bone_pose_rotation(bones["Foot" + side], (shin_basis.inverse() * foot.basis).get_rotation_quaternion())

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
