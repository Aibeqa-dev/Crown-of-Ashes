extends RefCounted
## Builds the clips for the end of a fight: a raider drops to both knees, waits there and gets up again,
## and a hero strikes the last blow from above with both hands. The poses are described in snow_motion_3d.gd.

const AssetMotion = preload("res://scripts/asset_motion_3d.gd")
const Pose = preload("res://scripts/snow_motion_3d.gd")

const LIBRARY := &"finish"
const DROP := &"finish/Drop"
const KNEEL := &"finish/Kneel"
const RISE := &"finish/Rise"
const STRIKE := &"finish/Strike"
const DROP_SECONDS := 0.75
const KNEEL_SECONDS := 2.4
const RISE_SECONDS := 0.8
const STRIKE_SECONDS := 1.05
## Moments when the knees reach the ground and when the blade reaches the raider.
const KNEES_DOWN := 0.34
const BLOW := 0.42
const ANKLE := Pose.ANKLE

static var _libraries: Dictionary[NodePath, AnimationLibrary] = {}

static func install(model: Node3D, player: AnimationPlayer) -> void:
	AssetMotion.add_computed(model, player, LIBRARY, _libraries, _library)

static func _library(path: NodePath, rig: Skeleton3D) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	library.add_animation(&"Drop", Pose._clip(path, rig, DROP_SECONDS, false, Pose._along.bind(_drop_keys())))
	library.add_animation(&"Kneel", Pose._clip(path, rig, KNEEL_SECONDS, true, _kneel))
	library.add_animation(&"Rise", Pose._clip(path, rig, RISE_SECONDS, false, Pose._along.bind(_rise_keys())))
	library.add_animation(&"Strike", Pose._clip(path, rig, STRIKE_SECONDS, false, _strike))
	return library

static func _standing() -> Dictionary:
	return {
		"hips": Vector3(0.0, 0.825, 0.0), "turn": Vector3.ZERO, "spine": Vector3(2, 0, 0), "chest": Vector3.ZERO, "head": Vector3.ZERO,
		"handL": Vector3(0.38, 0.83, 0.10), "handR": Vector3(-0.38, 0.83, 0.10),
		"elbowL": Vector3(1, -0.2, -0.7), "elbowR": Vector3(-1, -0.2, -0.7),
		"footL": Vector3(0.13, ANKLE, 0.05), "footR": Vector3(-0.13, ANKLE, -0.04),
		"kneeL": Vector3(0.2, 0, 1), "kneeR": Vector3(-0.2, 0, 1), "soleL": Vector3(0, 8, 0), "soleR": Vector3(0, -8, 0),
	}

# Out of breath: the body hangs forward, the left hand holds the wound and the right one leans on the thigh.
static func _kneel(phase: float) -> Dictionary:
	var breath := sin(TAU * phase * 2.0)
	var sway := sin(TAU * phase)
	return {
		"hips": Vector3(0.012 * sway, 0.375 + 0.004 * breath, -0.10), "turn": Vector3(9, 0, 2.0 * sway),
		"spine": Vector3(20.0 - 2.0 * breath, 3, 1.5 * sway), "chest": Vector3(15.0 - 3.0 * breath, 5, 2),
		"head": Vector3(24.0 + 3.0 * breath, -6.0 + 3.0 * sway, 4),
		"handL": Vector3(0.06, 0.62 + 0.006 * breath, 0.25), "handR": Vector3(-0.25, 0.36, 0.26),
		"elbowL": Vector3(1, -0.2, -0.3), "elbowR": Vector3(-1, 0.1, -0.5),
		"footL": Vector3(0.15, 0.10, -0.40), "footR": Vector3(-0.15, 0.10, -0.43),
		"kneeL": Vector3(0.35, -0.7, 1), "kneeR": Vector3(-0.35, -0.7, 1),
		"soleL": Vector3(104, -6, 0), "soleR": Vector3(104, 6, 0),
	}

# The blow shakes him, the legs give way, and the body still goes on down after the knees have hit the ground.
static func _drop_keys() -> Array:
	return [
		[0.0, _standing()],
		[0.10, {
			"hips": Vector3(0.0, 0.77, -0.05), "turn": Vector3(-5, 4, 2), "spine": Vector3(-6, 5, 0), "chest": Vector3(-9, 7, 0),
			"head": Vector3(-20, 4, 4), "handL": Vector3(0.44, 0.96, 0.16), "handR": Vector3(-0.50, 0.92, 0.10),
		}],
		[0.22, {
			"hips": Vector3(0.0, 0.60, -0.05), "turn": Vector3(4, 2, 0), "spine": Vector3(6, 3, 0), "chest": Vector3(4, 5, 0),
			"head": Vector3(-4, 0, 2), "handL": Vector3(0.30, 0.84, 0.24), "handR": Vector3(-0.44, 0.72, 0.14),
			"footL": Vector3(0.14, 0.17, -0.20), "footR": Vector3(-0.14, 0.17, -0.25), "soleL": Vector3(56, 0, 0), "soleR": Vector3(60, 0, 0),
			"kneeL": Vector3(0.3, -0.3, 1), "kneeR": Vector3(-0.3, -0.3, 1),
		}],
		[KNEES_DOWN, {
			"hips": Vector3(0.0, 0.425, -0.07), "turn": Vector3(8, 0, 0), "spine": Vector3(13, 2, 0), "chest": Vector3(9, 4, 0),
			"head": Vector3(14, -2, 3), "handL": Vector3(0.14, 0.70, 0.28), "handR": Vector3(-0.34, 0.50, 0.20),
			"footL": Vector3(0.15, 0.10, -0.40), "footR": Vector3(-0.15, 0.10, -0.43), "soleL": Vector3(104, -6, 0), "soleR": Vector3(104, 6, 0),
			"kneeL": Vector3(0.35, -0.7, 1), "kneeR": Vector3(-0.35, -0.7, 1),
		}],
		[0.50, {
			"hips": Vector3(0.0, 0.345, -0.11), "turn": Vector3(13, 0, 0), "spine": Vector3(27, 3, 0), "chest": Vector3(21, 5, 1),
			"head": Vector3(32, -5, 4), "handL": Vector3(0.06, 0.57, 0.28), "handR": Vector3(-0.25, 0.34, 0.27),
		}],
		[DROP_SECONDS, _kneel(0.0)],
	]

static func _rise_keys() -> Array:
	return [
		[0.0, _kneel(0.0)],
		[0.28, {
			"hips": Vector3(0.0, 0.50, -0.08), "turn": Vector3(24, 0, -3), "spine": Vector3(20, 0, 0), "chest": Vector3(12, -3, 0), "head": Vector3(-20, 0, 0),
			"handL": Vector3(0.24, 0.50, 0.36), "handR": Vector3(-0.32, 0.46, 0.26),
			"footL": Vector3(0.14, ANKLE, 0.16), "footR": Vector3(-0.13, 0.12, -0.40), "soleL": Vector3(0, 6, 0), "soleR": Vector3(78, 0, 0),
			"kneeL": Vector3(0.25, 0, 1), "kneeR": Vector3(-0.1, -0.3, 1),
		}],
		[0.55, {
			"hips": Vector3(0.0, 0.70, 0.02), "turn": Vector3(15, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(8, 0, 0), "head": Vector3(-14, 0, 0),
			"handL": Vector3(0.36, 0.72, 0.24), "handR": Vector3(-0.42, 0.72, 0.18),
			"footL": Vector3(0.13, ANKLE, 0.10), "footR": Vector3(-0.13, 0.16, -0.14), "soleR": Vector3(30, -5, 0), "kneeR": Vector3(-0.2, 0, 1),
		}],
		[RISE_SECONDS, _standing()],
	]

# Both hands on the handle: the weapon goes up behind the head and comes down with the whole body.
# `tool` tells where it points, and `edge` where its edge looks.
static func _strike(time: float) -> Dictionary:
	var ready := _standing()
	ready.merge({"grip": Vector3(-0.20, 0.92, 0.26), "tool": Vector3(0.1, 0.6, 0.8), "edge": Vector3(0.0, -0.8, 0.6)})
	for hand: String in ["handL", "handR"]:
		ready.erase(hand)
	var places := Pose._along(time, [
		[0.0, ready],
		[0.16, {
			"hips": Vector3(0.0, 0.79, -0.05), "turn": Vector3(-4, -10, 0), "spine": Vector3(-6, -8, 0), "chest": Vector3(-9, -8, 0), "head": Vector3(8, 14, 0),
			"grip": Vector3(-0.12, 1.42, 0.22), "tool": Vector3(0.05, 0.95, -0.3), "edge": Vector3(0.0, 0.3, 0.95),
			"footL": Vector3(0.15, ANKLE, 0.16), "footR": Vector3(-0.16, ANKLE, -0.16),
		}],
		[0.31, {
			"hips": Vector3(0.0, 0.81, -0.03), "turn": Vector3(-7, -8, 0), "spine": Vector3(-10, -7, 0), "chest": Vector3(-14, -6, 0), "head": Vector3(18, 10, 0),
			"grip": Vector3(-0.07, 1.66, 0.06), "tool": Vector3(0.05, 0.35, -0.94), "edge": Vector3(0.0, 0.94, 0.35),
			"footL": Vector3(0.15, 0.17, 0.26), "soleL": Vector3(-8, 8, 0),
		}],
		[BLOW, {
			"hips": Vector3(0.02, 0.69, 0.12), "turn": Vector3(18, 6, 0), "spine": Vector3(20, 4, 0), "chest": Vector3(17, 4, 0), "head": Vector3(-8, -6, 0),
			"grip": Vector3(-0.03, 0.92, 0.66), "tool": Vector3(0.0, 0.10, 1.0), "edge": Vector3(0.0, -1.0, 0.10),
			"footL": Vector3(0.15, ANKLE, 0.34), "footR": Vector3(-0.16, 0.14, -0.20), "soleL": Vector3(0, 8, 0), "soleR": Vector3(20, -14, 0),
		}],
		[0.52, {
			"hips": Vector3(0.02, 0.62, 0.15), "turn": Vector3(25, 8, 0), "spine": Vector3(26, 5, 0), "chest": Vector3(20, 5, 0), "head": Vector3(-16, -6, 0),
			"grip": Vector3(0.0, 0.56, 0.60), "tool": Vector3(0.05, -0.55, 0.83), "edge": Vector3(0.0, -0.83, -0.55),
		}],
		[0.74, {
			"hips": Vector3(0.02, 0.64, 0.14), "turn": Vector3(22, 7, 0), "spine": Vector3(23, 4, 0), "chest": Vector3(17, 4, 0), "head": Vector3(-10, -5, 0),
			"grip": Vector3(-0.01, 0.58, 0.58), "tool": Vector3(0.05, -0.45, 0.88), "edge": Vector3(0.0, -0.88, -0.45),
		}],
		[STRIKE_SECONDS, ready],
	])
	var tool: Vector3 = places.tool.normalized()
	var edge: Vector3 = (places.edge - tool * tool.dot(places.edge)).normalized()
	# A tool lies in the hand as held_item_3d.gd puts it there: along the thumb, with the edge at the knuckles.
	var palm := Basis(edge.cross(-tool), -edge, tool).orthonormalized().get_rotation_quaternion()
	places["palmR"] = palm
	places["palmL"] = palm
	places["handR"] = places.grip
	places["handL"] = places.grip - tool * 0.15 + Vector3(0.05, 0.0, 0.0)
	return places
