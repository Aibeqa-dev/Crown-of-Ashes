extends RefCounted
## Builds the clips of a hero who winds a bandage around the forearm, eats or drinks, standing and on the walk.
## The poses are described in snow_motion_3d.gd.

const AssetMotion = preload("res://scripts/asset_motion_3d.gd")
const Pose = preload("res://scripts/snow_motion_3d.gd")
const GuardMotion = preload("res://scripts/guard_motion_3d.gd")

const LIBRARY := &"use"
const CLIPS := {"bandage": &"use/Bandage", "remedy": &"use/Drink"}
const EAT := &"use/Eat"
const ON_THE_WALK := "Walk"
const BANDAGE_SECONDS := 1.0
const EAT_SECONDS := 0.8
const DRINK_SECONDS := 1.6
## Turns of the roll around the arm in one loop.
const TURNS := 2.0
const ROLL_REACH := 0.085

static var _libraries: Dictionary[NodePath, AnimationLibrary] = {}

static func clip(item: String, moving: bool) -> StringName:
	var name: StringName = CLIPS.get(item, EAT)
	return StringName(name + ON_THE_WALK) if moving else name

static func install(model: Node3D, player: AnimationPlayer) -> void:
	if player.has_animation(&"Walk"):
		AssetMotion.add_computed(model, player, LIBRARY, _libraries, _library.bind(player.get_animation(&"Walk")))

static func _library(path: NodePath, rig: Skeleton3D, walk: Animation) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var made := {
		"Bandage": Pose._clip(path, rig, BANDAGE_SECONDS, true, _bandage),
		"Eat": Pose._clip(path, rig, EAT_SECONDS, true, _eat),
		"Drink": Pose._clip(path, rig, DRINK_SECONDS, true, _drink),
	}
	for name: String in made:
		library.add_animation(name, made[name])
		library.add_animation(name + ON_THE_WALK, GuardMotion.with_arms(walk, made[name], true))
	return library

static func _standing(breath: float) -> Dictionary:
	return {
		"hips": Vector3(0.0, 0.825 + 0.004 * breath, 0.0), "turn": Vector3.ZERO, "spine": Vector3(3, 0, 0), "chest": Vector3(3.0 - breath, 0, 0),
		"footL": Vector3(0.13, Pose.ANKLE, 0.05), "footR": Vector3(-0.13, Pose.ANKLE, -0.04),
		"kneeL": Vector3(0.2, 0, 1), "kneeR": Vector3(-0.2, 0, 1), "soleL": Vector3(0, 8, 0), "soleR": Vector3(0, -8, 0),
	}

# The left forearm lies before the belly, and the right hand carries the roll around it.
static func _bandage(phase: float) -> Dictionary:
	var places := _standing(sin(TAU * phase))
	var angle := TAU * TURNS * phase
	places["head"] = Vector3(24.0, 8.0, 0.0)
	places["handL"] = Vector3(0.02, 1.04, 0.33)
	places["elbowL"] = Vector3(1.0, -0.7, -0.2)
	places["handR"] = Vector3(0.02, 1.08, 0.27) + Vector3(0.0, cos(angle), sin(angle)) * ROLL_REACH
	places["elbowR"] = Vector3(-1.0, -0.5, -0.3)
	return places

# A bite goes up to the mouth and the hand comes back for the next one.
static func _eat(phase: float) -> Dictionary:
	var lift := smoothstep(0.08, 0.36, phase) * (1.0 - smoothstep(0.58, 0.90, phase))
	var places := _standing(0.0)
	places["head"] = Vector3(14.0 - 8.0 * lift, 0.0, 0.0)
	places["handL"] = Vector3(0.13, 1.06, 0.31)
	places["elbowL"] = Vector3(1.0, -0.8, -0.3)
	places["handR"] = Vector3(-0.10, 1.10, 0.31).lerp(Vector3(-0.07, 1.33, 0.20), lift)
	places["elbowR"] = Vector3(-1.0, -0.6, -0.1)
	return places

# One long draught with the head thrown back.
static func _drink(phase: float) -> Dictionary:
	var lift := smoothstep(0.05, 0.30, phase) * (1.0 - smoothstep(0.78, 0.98, phase))
	var places := _standing(0.0)
	places["head"] = Vector3(8.0 - 26.0 * lift, 0.0, 0.0)
	places["handL"] = Vector3(0.30, 0.86, 0.10)
	places["elbowL"] = Vector3(1.0, -0.2, -0.7)
	places["handR"] = Vector3(-0.16, 1.06, 0.30).lerp(Vector3(-0.07, 1.36, 0.21), lift)
	places["elbowR"] = Vector3(-1.0, -0.5, 0.0)
	return places
