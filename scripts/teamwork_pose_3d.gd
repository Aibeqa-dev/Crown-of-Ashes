extends SkeletonModifier3D
## Moves the arms and the back over any clip when a hero throws a friend up, flies, carries the wounded or pushes a raider.

const CARRY := "carry"
const LEAP := "leap"
const BOOST := "boost"
const PUSH := "push"
const SECONDS := {BOOST: 0.75, PUSH: 0.5}
const BLEND_RATE := 9.0
const BONES := ["Spine", "Chest", "ArmL", "ArmR", "ForeL", "ForeR"]
## Turns forward in radians: the back, the upper arms and the forearms, by the share of the movement.
const KEYS := {
	CARRY: [[0.0, 0.16, -2.0, -1.15]],
	LEAP: [[0.0, 0.05, -2.3, -0.5]],
	BOOST: [[0.0, 0.45, -0.55, -0.35], [0.3, 0.3, -0.9, -0.6], [0.6, -0.12, -2.85, -0.1], [1.0, 0.0, -2.0, -0.4]],
	PUSH: [[0.0, -0.08, -0.45, -1.8], [0.3, 0.28, -1.45, -0.1], [0.65, 0.3, -1.45, -0.1], [1.0, 0.1, -0.8, -0.8]],
}

var _bones: Dictionary[String, int] = {}
var _act := ""
var _age := 0.0
var _wanted := 0.0
var _weight := 0.0

func setup(rig: Skeleton3D) -> void:
	name = "TeamworkPose"
	active = false
	for bone: String in BONES:
		_bones[bone] = rig.find_bone(bone)
	rig.add_child(self)

## A movement that goes by itself to its end.
func play(act: String) -> void:
	_act = act
	_age = 0.0
	_begin()

## A pose that lasts while it is asked for. A single movement goes first.
func hold(act: String) -> void:
	if SECONDS.has(_act) and _age < float(SECONDS[_act]):
		return
	if act.is_empty():
		_wanted = 0.0
	elif act != _act or _wanted == 0.0:
		_act = act
		_begin()

func _begin() -> void:
	_wanted = 1.0
	active = _bones.values().min() >= 0

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	_age += delta
	var share := 0.0
	if SECONDS.has(_act):
		share = _age / float(SECONDS[_act])
		if share >= 1.0:
			_wanted = 0.0
	_weight = move_toward(_weight, _wanted, delta * BLEND_RATE)
	if _weight <= 0.0 and _wanted <= 0.0:
		# The skeleton must not change its list of modifiers while it goes through it.
		set_deferred(&"active", false)
		return
	var pose := _pose(minf(share, 1.0))
	var weight := smoothstep(0.0, 1.0, _weight)
	for bone: String in ["Spine", "Chest"]:
		var index := _bones[bone]
		rig.set_bone_pose_rotation(index, Quaternion(Vector3.RIGHT, pose.x * 0.5 * weight) * rig.get_bone_pose_rotation(index))
	for side: String in ["L", "R"]:
		_turn(rig, "Arm" + side, pose.y, weight)
		_turn(rig, "Fore" + side, pose.z, weight)

## Between two keys of the movement, as back, upper arms and forearms.
func _pose(share: float) -> Vector3:
	var keys: Array = KEYS[_act]
	for index in range(1, keys.size()):
		var before: Array = keys[index - 1]
		var after: Array = keys[index]
		if share <= float(after[0]):
			var between := smoothstep(float(before[0]), float(after[0]), share)
			return Vector3(before[1], before[2], before[3]).lerp(Vector3(after[1], after[2], after[3]), between)
	var last: Array = keys.back()
	return Vector3(last[1], last[2], last[3])

func _turn(rig: Skeleton3D, bone: String, pitch: float, weight: float) -> void:
	var index := _bones[bone]
	var rest := rig.get_bone_rest(index).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(index, rig.get_bone_pose_rotation(index).slerp(Quaternion(Vector3.RIGHT, pitch) * rest, weight))
