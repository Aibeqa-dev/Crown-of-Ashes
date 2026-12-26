extends SkeletonModifier3D
## Lowers a hero to a squat or a sneaking walk on top of any clip, so blows and work look right from a crouch too.
## The feet stay where the clip puts them, and the legs bend between them and the lowered hips.

const Motion = preload("res://scripts/character_motion_3d.gd")
const BONES := ["Root", "Pelvis", "Spine", "Chest", "Neck", "Head", "ArmL", "ArmR", "ForeL", "ForeR",
	"ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR"]
const BLEND_RATE := 5.5
# How far the hips come down while sneaking and while sitting still, in the units of the rig.
const SNEAK_DROP := 0.24
const SIT_DROP := 0.37
const HIPS_BACK := 0.11
# One foot goes ahead of the other when the hero sits still.
const STEP_AHEAD := 0.15
const STEP_ASIDE := 0.04

var _bones: Dictionary[String, int] = {}
var _wanted := 0.0
var _still_wanted := 1.0
var _down := 0.0
var _still := 1.0

func setup(rig: Skeleton3D) -> void:
	name = "CrouchPose"
	active = false
	for bone: String in BONES:
		_bones[bone] = rig.find_bone(bone)
	rig.add_child(self)

func drive(crouching: bool, moving: bool, at_once: bool) -> void:
	_wanted = 1.0 if crouching else 0.0
	_still_wanted = 0.0 if moving else 1.0
	if at_once:
		_down = _wanted
		_still = _still_wanted
	active = (_down > 0.0 or _wanted > 0.0) and _bones.values().min() >= 0

func depth() -> float:
	return _down

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	_down = move_toward(_down, _wanted, delta * BLEND_RATE)
	_still = move_toward(_still, _still_wanted, delta * BLEND_RATE)
	if _down <= 0.0:
		return
	var weight := smoothstep(0.0, 1.0, _down)
	var sitting := smoothstep(0.0, 1.0, _still) * weight
	var feet: Dictionary[String, Transform3D] = {}
	for side: String in ["L", "R"]:
		feet[side] = rig.get_bone_global_pose(_bones["Foot" + side])
	var root: int = _bones["Root"]
	rig.set_bone_pose_position(root, rig.get_bone_pose_position(root)
		+ Vector3(0.0, -lerpf(SNEAK_DROP * weight, SIT_DROP * weight, sitting), -HIPS_BACK * weight))
	# The back leans over the knees while the eyes stay on the way ahead.
	_turn(rig, "Pelvis", 0.22 * weight)
	_turn(rig, "Spine", 0.20 * weight)
	_turn(rig, "Chest", 0.14 * weight)
	_turn(rig, "Neck", -0.20 * weight)
	_turn(rig, "Head", -0.26 * weight)
	for side: String in ["L", "R"]:
		_turn(rig, "Arm" + side, -0.34 * weight)
		_turn(rig, "Fore" + side, -0.45 * weight)
		var sign := 1.0 if side == "L" else -1.0
		var target := feet[side].origin + Vector3(STEP_ASIDE, 0.0, STEP_AHEAD) * sign * sitting
		Motion.reach_foot(rig, _bones, side, feet[side], target)

func _turn(rig: Skeleton3D, bone: String, pitch: float) -> void:
	var index: int = _bones[bone]
	rig.set_bone_pose_rotation(index, Quaternion(Vector3.RIGHT, pitch) * rig.get_bone_pose_rotation(index))
