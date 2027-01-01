extends RefCounted
## Builds the clips for the end of a fight: a raider drops to both knees, waits there and gets up again,
## and a hero strikes the last blow with both hands: from above, from the side, out of a full turn or out of a leap. The poses are described in snow_motion_3d.gd.

const AssetMotion = preload("res://scripts/asset_motion_3d.gd")
const Pose = preload("res://scripts/snow_motion_3d.gd")

const LIBRARY := &"finish"
const DROP := &"finish/Drop"
const KNEEL := &"finish/Kneel"
const RISE := &"finish/Rise"
const STRIKES := {"above": &"finish/Above", "side": &"finish/Side", "spin": &"finish/Spin", "leap": &"finish/Leap"}
const DROP_SECONDS := 0.75
const KNEEL_SECONDS := 2.4
const RISE_SECONDS := 0.8
const SECONDS := {"above": 1.05, "side": 1.05, "spin": 1.20, "leap": 1.25}
## Moments when the knees reach the ground and when the blade reaches the raider.
const KNEES_DOWN := 0.34
const BLOWS := {"above": 0.42, "side": 0.40, "spin": 0.54, "leap": 0.58}
const ANKLE := Pose.ANKLE

static var _libraries: Dictionary[NodePath, AnimationLibrary] = {}

static func install(model: Node3D, player: AnimationPlayer) -> void:
	AssetMotion.add_computed(model, player, LIBRARY, _libraries, _library)

static func _library(path: NodePath, rig: Skeleton3D) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	library.add_animation(&"Drop", Pose._clip(path, rig, DROP_SECONDS, false, Pose._along.bind(_drop_keys())))
	library.add_animation(&"Kneel", Pose._clip(path, rig, KNEEL_SECONDS, true, _kneel))
	library.add_animation(&"Rise", Pose._clip(path, rig, RISE_SECONDS, false, Pose._along.bind(_rise_keys())))
	var strikes := {"above": _above_keys(), "side": _side_keys(), "spin": _spin_keys(), "leap": _leap_keys()}
	for blow: String in strikes:
		library.add_animation(str(STRIKES[blow]).get_file(), Pose._clip(path, rig, SECONDS[blow], false, _strike.bind(strikes[blow])))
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

# Every last blow starts and ends with both hands on the handle in front of the body.
# `tool` tells where the weapon points, `edge` where its edge looks, and `spin` how far the whole hero has turned around.
static func _ready_to_strike() -> Dictionary:
	var ready := _standing()
	for hand: String in ["handL", "handR"]:
		ready.erase(hand)
	ready.merge({"grip": Vector3(-0.20, 0.92, 0.26), "tool": Vector3(0.1, 0.6, 0.8), "edge": Vector3(0.0, -0.8, 0.6), "spin": Vector3.ZERO})
	return ready

static func _strike(time: float, keys: Array) -> Dictionary:
	var places := Pose._along(time, keys)
	var tool: Vector3 = places.tool.normalized()
	var edge: Vector3 = (places.edge - tool * tool.dot(places.edge)).normalized()
	# A tool lies in the hand as held_item_3d.gd puts it there: along the thumb, with the edge at the knuckles.
	var palm := Basis(edge.cross(-tool), -edge, tool).orthonormalized().get_rotation_quaternion()
	places["palmR"] = palm
	places["palmL"] = palm
	places["handR"] = places.grip
	places["handL"] = places.grip - tool * 0.15 + Vector3(0.05, 0.0, 0.0)
	_turn_around(places, Quaternion(Vector3.UP, deg_to_rad(places.spin.y)))
	return places

static func _turn_around(places: Dictionary, spin: Quaternion) -> void:
	for part: String in ["hips", "handL", "handR", "elbowL", "elbowR", "footL", "footR", "kneeL", "kneeR"]:
		places[part] = spin * (places[part] as Vector3)
	for part: String in ["palmL", "palmR"]:
		places[part] = spin * (places[part] as Quaternion)
	for part: String in ["turn", "soleL", "soleR"]:
		places[part] = (spin * Pose._turned(places[part])).get_euler() * 180.0 / PI

# The weapon goes up behind the head and comes down with the whole body.
static func _above_keys() -> Array:
	var ready := _ready_to_strike()
	return [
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
		[BLOWS.above, {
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
		[SECONDS.above, ready],
	]

# The body winds up to the right, and the blade crosses at the height of a kneeling man's neck.
static func _side_keys() -> Array:
	var ready := _ready_to_strike()
	return [
		[0.0, ready],
		[0.20, {
			"hips": Vector3(-0.05, 0.76, -0.05), "turn": Vector3(2, -26, 0), "spine": Vector3(2, -18, 0), "chest": Vector3(0, -22, 0), "head": Vector3(4, 52, 0),
			"grip": Vector3(-0.44, 1.14, -0.02), "tool": Vector3(-0.55, 0.40, -0.75), "edge": Vector3(-0.8, 0.1, 0.6),
			"footL": Vector3(0.15, ANKLE, 0.20), "footR": Vector3(-0.20, ANKLE, -0.20), "soleR": Vector3(0, -40, 0),
		}],
		[0.31, {
			"hips": Vector3(-0.02, 0.73, 0.03), "turn": Vector3(7, -10, 0), "spine": Vector3(8, -8, 0), "chest": Vector3(6, -10, 0), "head": Vector3(0, 24, 0),
			"grip": Vector3(-0.40, 1.06, 0.34), "tool": Vector3(-0.95, 0.12, 0.25), "edge": Vector3(0.25, 0.0, 0.95),
			"footL": Vector3(0.17, 0.16, 0.32),
		}],
		[BLOWS.side, {
			"hips": Vector3(0.03, 0.68, 0.11), "turn": Vector3(11, 12, 0), "spine": Vector3(11, 10, 0), "chest": Vector3(9, 12, 0), "head": Vector3(-6, -22, 0),
			"grip": Vector3(-0.02, 0.86, 0.66), "tool": Vector3(0.05, -0.06, 1.0), "edge": Vector3(1.0, 0.0, -0.05),
			"footL": Vector3(0.19, ANKLE, 0.38), "footR": Vector3(-0.18, 0.13, -0.24), "soleR": Vector3(16, -30, 0),
		}],
		[0.50, {
			"hips": Vector3(0.06, 0.67, 0.12), "turn": Vector3(11, 30, 0), "spine": Vector3(9, 18, 0), "chest": Vector3(7, 20, 0), "head": Vector3(-6, -48, 0),
			"grip": Vector3(0.40, 0.84, 0.42), "tool": Vector3(0.95, -0.05, 0.25), "edge": Vector3(0.25, 0.0, -0.95),
		}],
		[0.72, {
			"hips": Vector3(0.06, 0.69, 0.11), "turn": Vector3(9, 34, 0), "spine": Vector3(7, 20, 0), "chest": Vector3(5, 20, 0), "head": Vector3(-4, -54, 0),
			"grip": Vector3(0.46, 0.86, 0.26), "tool": Vector3(0.90, -0.25, -0.20), "edge": Vector3(-0.20, 0.0, -0.90),
		}],
		[SECONDS.side, ready],
	]

# A full turn on the left foot. The blade follows at arm's length and gathers speed, and the turn ends in the blow.
static func _spin_keys() -> Array:
	var ready := _ready_to_strike()
	var done := ready.duplicate()
	done["spin"] = Vector3(0, 360, 0)
	return [
		[0.0, ready],
		[0.14, {
			"hips": Vector3(-0.03, 0.74, 0.0), "turn": Vector3(5, -12, 0), "spine": Vector3(5, -14, 0), "chest": Vector3(3, -16, 0), "head": Vector3(0, 30, 0),
			"grip": Vector3(-0.36, 1.00, 0.22), "tool": Vector3(-0.90, 0.10, 0.10), "edge": Vector3(0.10, 0.0, 0.90),
			"footL": Vector3(0.12, ANKLE, 0.12), "footR": Vector3(-0.18, ANKLE, -0.16), "spin": Vector3(0, -22, 0),
		}],
		[0.34, {
			"hips": Vector3(0.02, 0.77, 0.0), "turn": Vector3(7, -6, -4), "spine": Vector3(7, -10, 0), "chest": Vector3(5, -12, 0), "head": Vector3(0, 46, 0),
			"grip": Vector3(-0.42, 1.04, 0.28), "tool": Vector3(-0.98, 0.05, 0.15), "edge": Vector3(0.15, 0.0, 0.98),
			"footL": Vector3(0.06, ANKLE, 0.04), "footR": Vector3(-0.22, 0.34, -0.20), "soleR": Vector3(40, -10, 0), "spin": Vector3(0, 165, 0),
		}],
		[0.46, {
			"hips": Vector3(0.01, 0.72, 0.05), "turn": Vector3(9, -2, 0), "spine": Vector3(9, -6, 0), "chest": Vector3(7, -8, 0), "head": Vector3(0, 24, 0),
			"grip": Vector3(-0.36, 1.02, 0.42), "tool": Vector3(-0.85, 0.02, 0.50), "edge": Vector3(0.50, 0.0, 0.85),
			"footR": Vector3(-0.20, 0.20, 0.02), "soleR": Vector3(14, -10, 0), "spin": Vector3(0, 300, 0),
		}],
		[BLOWS.spin, {
			"hips": Vector3(0.0, 0.66, 0.11), "turn": Vector3(12, 8, 0), "spine": Vector3(12, 8, 0), "chest": Vector3(9, 10, 0), "head": Vector3(-8, -14, 0),
			"grip": Vector3(-0.02, 0.84, 0.66), "tool": Vector3(0.05, -0.06, 1.0), "edge": Vector3(1.0, 0.0, -0.05),
			"footL": Vector3(0.16, 0.13, -0.24), "soleL": Vector3(16, 24, 0), "footR": Vector3(-0.17, ANKLE, 0.34), "soleR": Vector3(0, -8, 0), "spin": Vector3(0, 352, 0),
		}],
		[0.65, {
			"hips": Vector3(0.04, 0.63, 0.12), "turn": Vector3(13, 30, 0), "spine": Vector3(11, 18, 0), "chest": Vector3(8, 20, 0), "head": Vector3(-8, -48, 0),
			"grip": Vector3(0.40, 0.84, 0.42), "tool": Vector3(0.95, -0.15, 0.25), "edge": Vector3(0.25, 0.0, -0.95), "spin": Vector3(0, 360, 0),
		}],
		[0.88, {
			"hips": Vector3(0.04, 0.65, 0.11), "turn": Vector3(11, 32, 0), "spine": Vector3(9, 18, 0), "chest": Vector3(6, 20, 0), "head": Vector3(-6, -50, 0),
			"grip": Vector3(0.45, 0.80, 0.28), "tool": Vector3(0.90, -0.30, -0.15), "edge": Vector3(-0.15, 0.0, -0.90),
		}],
		[SECONDS.spin, done],
	]

# The hero crouches, leaps with the weapon behind the head and lands together with the blow.
static func _leap_keys() -> Array:
	var ready := _ready_to_strike()
	return [
		[0.0, ready],
		[0.15, {
			"hips": Vector3(0.0, 0.58, -0.06), "turn": Vector3(22, -6, 0), "spine": Vector3(16, -4, 0), "chest": Vector3(10, -4, 0), "head": Vector3(-30, 8, 0),
			"grip": Vector3(-0.22, 0.76, 0.32), "tool": Vector3(-0.1, 0.75, 0.6), "edge": Vector3(0.0, -0.6, 0.75),
			"footL": Vector3(0.14, ANKLE, 0.12), "footR": Vector3(-0.15, ANKLE, -0.12),
		}],
		[0.27, {
			"hips": Vector3(0.0, 1.06, 0.0), "turn": Vector3(2, -6, 0), "spine": Vector3(-4, -5, 0), "chest": Vector3(-8, -5, 0), "head": Vector3(6, 8, 0),
			"grip": Vector3(-0.10, 1.74, 0.24), "tool": Vector3(0.0, 0.98, -0.15), "edge": Vector3(0.0, 0.15, 0.98),
			"footL": Vector3(0.14, 0.50, 0.14), "footR": Vector3(-0.15, 0.30, -0.16), "soleL": Vector3(20, 8, 0), "soleR": Vector3(55, -8, 0),
		}],
		[0.41, {
			"hips": Vector3(0.0, 1.36, 0.03), "turn": Vector3(-8, -6, 0), "spine": Vector3(-12, -5, 0), "chest": Vector3(-16, -5, 0), "head": Vector3(28, 8, 0),
			"grip": Vector3(-0.07, 2.18, 0.0), "tool": Vector3(0.05, 0.25, -0.97), "edge": Vector3(0.0, 0.97, 0.25),
			"footL": Vector3(0.15, 0.94, 0.26), "footR": Vector3(-0.16, 0.78, -0.36), "soleL": Vector3(18, 8, 0), "soleR": Vector3(80, -8, 0),
		}],
		[BLOWS.leap, {
			"hips": Vector3(0.02, 0.70, 0.12), "turn": Vector3(22, 4, 0), "spine": Vector3(22, 3, 0), "chest": Vector3(18, 3, 0), "head": Vector3(-14, -5, 0),
			"grip": Vector3(-0.03, 0.92, 0.68), "tool": Vector3(0.0, 0.10, 1.0), "edge": Vector3(0.0, -1.0, 0.10),
			"footL": Vector3(0.17, ANKLE, 0.36), "footR": Vector3(-0.17, 0.15, -0.24), "soleL": Vector3(0, 8, 0), "soleR": Vector3(24, -14, 0),
		}],
		[0.69, {
			"hips": Vector3(0.02, 0.47, 0.13), "turn": Vector3(30, 6, 0), "spine": Vector3(28, 4, 0), "chest": Vector3(20, 4, 0), "head": Vector3(-26, -6, 0),
			"grip": Vector3(0.0, 0.42, 0.66), "tool": Vector3(0.05, -0.40, 0.92), "edge": Vector3(0.0, -0.92, -0.40),
			"footR": Vector3(-0.17, 0.13, -0.34), "soleR": Vector3(52, -10, 0),
		}],
		[0.92, {
			"hips": Vector3(0.02, 0.52, 0.12), "turn": Vector3(26, 6, 0), "spine": Vector3(24, 4, 0), "chest": Vector3(17, 4, 0), "head": Vector3(-20, -6, 0),
			"grip": Vector3(0.0, 0.48, 0.62), "tool": Vector3(0.05, -0.35, 0.93), "edge": Vector3(0.0, -0.93, -0.35),
		}],
		[SECONDS.leap, ready],
	]
