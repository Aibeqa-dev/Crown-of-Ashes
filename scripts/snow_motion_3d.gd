extends RefCounted
## Builds the clips of a person in deep snow: wading, falling, crawling, resting and getting up.
## The axes are those of swim_motion_3d.gd. A lying person faces down, so z points into the snow.

const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")

const LIBRARY := &"snow"
const WADE := &"snow/Wade"
const FALL := &"snow/Fall"
const CRAWL := &"snow/Crawl"
const REST := &"snow/Rest"
const RISE := &"snow/Rise"
const WADE_SECONDS := 0.92
const CRAWL_SECONDS := 1.15
const REST_SECONDS := 3.2
const SAMPLES := 28
# The body lies on the snow and has turned this far from standing.
const TILT := 1.46
const LANDING := 0.56
const STAND_UP := 0.72
# Moment, thigh, shin and foot in degrees. The foot stands from 0 to 0.5 and is pulled out of the snow after that.
const STEPS := [
	[0.00, Vector3(-34, 14, 18)], [0.25, Vector3(-8, 10, -2)], [0.50, Vector3(20, 14, 4)],
	[0.63, Vector3(-14, 78, 26)], [0.77, Vector3(-68, 98, 22)], [0.90, Vector3(-60, 48, 14)],
]
# Moment, hand relative to the shoulder (outward, to the head, down) and elbow direction.
const PULLS := [
	[0.00, Vector3(0.00, 0.46, 0.10), Vector3(1.0, 0.0, -0.3)],
	[0.28, Vector3(0.05, 0.31, 0.17), Vector3(1.0, -0.2, 0.0)],
	[0.55, Vector3(0.12, 0.08, 0.20), Vector3(1.0, -0.6, 0.0)],
	[0.70, Vector3(0.20, 0.12, 0.08), Vector3(1.0, -0.6, -0.4)],
	[0.86, Vector3(0.14, 0.36, -0.02), Vector3(1.0, -0.1, -0.6)],
]

static var _libraries: Dictionary[NodePath, AnimationLibrary] = {}

static func install(model: Node3D, player: AnimationPlayer) -> void:
	if player == null or player.has_animation_library(LIBRARY):
		return
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var animation_root := player.get_node_or_null(player.root_node)
	if rigs.is_empty() or animation_root == null:
		return
	var rig: Skeleton3D = rigs[0]
	var path := animation_root.get_path_to(rig)
	if not _libraries.has(path):
		var library := AnimationLibrary.new()
		library.add_animation(&"Wade", _clip(path, rig, WADE_SECONDS, true, _wade_pose))
		library.add_animation(&"Fall", _clip(path, rig, Drifts.FALL_SECONDS, false, _fall_pose))
		library.add_animation(&"Crawl", _clip(path, rig, CRAWL_SECONDS, true, _crawl_pose))
		library.add_animation(&"Rest", _clip(path, rig, REST_SECONDS, true, _rest_pose))
		library.add_animation(&"Rise", _clip(path, rig, Drifts.RISE_SECONDS, false, _rise_pose))
		_libraries[path] = library
	player.add_animation_library(LIBRARY, _libraries[path])

## How far the body has gone from standing (0) to lying (1) at a moment of a stage.
static func prone_share(stage: String, age: float) -> float:
	match stage:
		Drifts.FALL:
			return pow(clampf((age - 0.10) / (LANDING - 0.10), 0.0, 1.0), 2.2)
		Drifts.CRAWL:
			return 1.0
		Drifts.RISE:
			return 1.0 - smoothstep(0.16, STAND_UP, age)
	return 0.0

# Every bone gets a track, so nothing is left over from the previous clip.
static func _clip(path: NodePath, rig: Skeleton3D, seconds: float, loop: bool, pose: Callable) -> Animation:
	var clip := Animation.new()
	clip.length = seconds
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var root := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(root, NodePath("%s:Root" % path))
	for bone in rig.get_bone_count():
		clip.track_set_path(clip.add_track(Animation.TYPE_ROTATION_3D), NodePath("%s:%s" % [path, rig.get_bone_name(bone)]))
	var ground := _lowest_foot(rig, {})
	for step in SAMPLES + 1:
		var moment := float(step) / SAMPLES
		var bones: Dictionary = pose.call(rig, fposmod(moment, 1.0) if loop else moment)
		_drape(bones)
		var at := seconds * moment
		# A standing person keeps the lower foot on the ground. A lying one rests on the body.
		var upright := float(bones.get("upright", 1.0))
		clip.position_track_insert_key(root, at, Vector3.UP * (ground - _lowest_foot(rig, bones)) * upright)
		for bone in rig.get_bone_count():
			clip.rotation_track_insert_key(bone + 1, at, bones.get(rig.get_bone_name(bone), Quaternion.IDENTITY))
	return clip

static func _lowest_foot(rig: Skeleton3D, pose: Dictionary) -> float:
	var lowest := INF
	for side: String in ["L", "R"]:
		var place := Transform3D.IDENTITY
		for bone: String in ["Pelvis", "Thigh" + side, "Shin" + side, "Foot" + side, "Toe" + side]:
			place *= Transform3D(Basis(pose.get(bone, Quaternion.IDENTITY)), rig.get_bone_rest(rig.find_bone(bone)).origin)
			if bone.begins_with("Foot"):
				# The heel is as far below the ankle as the toes.
				lowest = minf(lowest, (place * Vector3(0.0, -0.097, -0.04)).y)
		lowest = minf(lowest, place.origin.y)
	return lowest

# Skirts follow the legs under them.
static func _drape(pose: Dictionary) -> void:
	var left: Quaternion = pose.get("ThighL", Quaternion.IDENTITY)
	var right: Quaternion = pose.get("ThighR", Quaternion.IDENTITY)
	var rest := Quaternion.IDENTITY
	# Under the cloak of a lying person the hem stays flat.
	var hem := lerpf(0.35, 1.0, float(pose.get("upright", 1.0)))
	pose["Skirt1a"] = rest.slerp(left, 0.85)
	pose["Skirt2a"] = rest.slerp(left, 0.65 * hem)
	pose["Skirt3a"] = rest.slerp(left, 0.35 * hem * hem)
	pose["Skirt7a"] = rest.slerp(right, 0.85)
	pose["Skirt6a"] = rest.slerp(right, 0.65 * hem)
	pose["Skirt5a"] = rest.slerp(right, 0.35 * hem * hem)
	if hem < 1.0:
		# The chest is raised, but the cloak still lies along the back.
		var spine: Quaternion = pose.get("Spine", Quaternion.IDENTITY)
		var raised: Quaternion = (spine * pose.get("Chest", Quaternion.IDENTITY)).inverse()
		for chain in 3:
			pose["Cloak%da" % chain] = rest.slerp(raised, 0.6 * (1.0 - float(pose.upright)))
	pose["Skirt0a"] = rest.slerp(left.slerp(right, 0.5), 0.85)

static func _wade_pose(_rig: Skeleton3D, phase: float) -> Dictionary:
	var sway := sin(TAU * phase)
	var twist := cos(TAU * phase)
	var pose := {
		"Pelvis": SwimMotion.euler(4.0, -7.0 * twist, 4.0 * sway),
		"Spine": SwimMotion.euler(9.0, 3.0 * twist, -4.0 * sway),
		"Chest": SwimMotion.euler(8.0, 9.0 * twist, -5.0 * sway),
		"Head": SwimMotion.euler(-6.0, -5.0 * twist, 4.0 * sway),
		# The arms are held wide for balance.
		"ArmL": SwimMotion.euler(-14.0 + 20.0 * twist, 0.0, 30.0 - 12.0 * sway),
		"ArmR": SwimMotion.euler(-14.0 - 20.0 * twist, 0.0, -30.0 - 12.0 * sway),
		"ForeL": SwimMotion.euler(-34.0, 0.0, 8.0),
		"ForeR": SwimMotion.euler(-34.0, 0.0, -8.0),
	}
	for side: String in ["L", "R"]:
		var leg := _along(STEPS, phase + (0.0 if side == "L" else 0.5))
		var out := 1.0 if side == "L" else -1.0
		pose["Thigh" + side] = SwimMotion.euler(leg.x, 0.0, out * (4.0 + maxf(0.0, -leg.x - 34.0) * 0.25))
		pose["Shin" + side] = SwimMotion.euler(leg.y, 0.0, 0.0)
		pose["Foot" + side] = SwimMotion.euler(leg.z, 0.0, 0.0)
	return pose

static func _crawl_pose(rig: Skeleton3D, phase: float) -> Dictionary:
	# The body bends toward the knee that is drawn up.
	var bend := cos(TAU * (phase - 0.12))
	var pose := {
		"upright": 0.0,
		"Pelvis": SwimMotion.euler(0.0, 9.0 * bend, 7.0 * bend),
		"Spine": SwimMotion.euler(-5.0, -3.0 * bend, -7.0 * bend),
		"Chest": SwimMotion.euler(-11.0, -9.0 * bend, -7.0 * bend),
		"Neck": SwimMotion.euler(-14.0, 0.0, 3.0 * bend),
		"Head": SwimMotion.euler(-24.0, 4.0 * bend, 4.0 * bend),
	}
	# The right hand reaches out together with the left knee.
	SwimMotion.bend_arm(pose, rig, "R", PULLS, phase)
	SwimMotion.bend_arm(pose, rig, "L", PULLS, phase + 0.5)
	_draw_knee(pose, "L", _knee(phase))
	_draw_knee(pose, "R", _knee(phase + 0.5))
	return pose

# The knee comes up while the hand reaches and pushes back while the hand pulls.
static func _knee(phase: float) -> float:
	phase = fposmod(phase, 1.0)
	return 1.0 - smoothstep(0.10, 0.55, phase) if phase < 0.62 else smoothstep(0.62, 1.0, phase)

static func _draw_knee(pose: Dictionary, side: String, amount: float) -> void:
	var out := 1.0 if side == "L" else -1.0
	# The leg slides over the snow sideways, with the inner side of the foot down.
	pose["Thigh" + side] = SwimMotion.euler(0.0, 0.0, out * lerpf(7.0, 62.0, amount)) \
		* SwimMotion.euler(lerpf(-5.0, -14.0, amount), out * lerpf(8.0, 66.0, amount), 0.0)
	pose["Shin" + side] = SwimMotion.euler(lerpf(8.0, 82.0, amount), 0.0, 0.0)
	pose["Foot" + side] = SwimMotion.euler(lerpf(58.0, 22.0, amount), 0.0, 0.0)

static func _lying(rig: Skeleton3D, hands: Vector3, elbow: Vector3, chest: float) -> Dictionary:
	var pose := {
		"upright": 0.0,
		"Pelvis": Quaternion.IDENTITY,
		"Spine": SwimMotion.euler(-chest * 0.4, 0.0, 0.0),
		"Chest": SwimMotion.euler(-chest, 0.0, 0.0),
		"Neck": SwimMotion.euler(-14.0, 0.0, 0.0),
		"Head": SwimMotion.euler(-22.0, 0.0, 0.0),
	}
	for side: String in ["L", "R"]:
		SwimMotion.bend_arm(pose, rig, side, [[0.0, hands, elbow]], 0.0)
		_draw_knee(pose, side, 0.12)
	return pose

static func _rest_pose(rig: Skeleton3D, phase: float) -> Dictionary:
	# Tired, on the forearms: deep breaths and a look around.
	var breath := sin(TAU * phase * 2.0)
	var pose := _lying(rig, Vector3(0.02, 0.34, 0.17), Vector3(1.0, -0.3, 0.0), 12.0 + 2.5 * breath)
	pose["Head"] = SwimMotion.euler(-24.0 + 4.0 * breath, 16.0 * sin(TAU * phase), 0.0)
	return pose

static func _fall_pose(rig: Skeleton3D, moment: float) -> Dictionary:
	var stuck := _wade_pose(rig, 0.0)
	# The leg stays in the snow while the body goes on, and the hands fly forward.
	var trip := {
		"upright": 1.0,
		"Pelvis": SwimMotion.euler(10.0, 0.0, 3.0),
		"Spine": SwimMotion.euler(12.0, 0.0, 0.0),
		"Chest": SwimMotion.euler(6.0, -8.0, 0.0),
		"Head": SwimMotion.euler(-26.0, 0.0, 0.0),
		"ThighL": SwimMotion.euler(-38.0, 0.0, 6.0), "ShinL": SwimMotion.euler(58.0, 0.0, 0.0), "FootL": SwimMotion.euler(4.0, 0.0, 0.0),
		"ThighR": SwimMotion.euler(-10.0, 0.0, -6.0), "ShinR": SwimMotion.euler(62.0, 0.0, 0.0), "FootR": SwimMotion.euler(24.0, 0.0, 0.0),
	}
	SwimMotion.bend_arm(trip, rig, "L", [[0.0, Vector3(0.16, 0.20, 0.36), Vector3(1.0, -0.5, 0.0)]], 0.0)
	SwimMotion.bend_arm(trip, rig, "R", [[0.0, Vector3(0.22, 0.06, 0.38), Vector3(1.0, -0.5, 0.0)]], 0.0)
	var flat := _lying(rig, Vector3(0.10, 0.42, 0.06), Vector3(1.0, 0.0, -0.2), -2.0)
	flat["Head"] = SwimMotion.euler(-6.0, 10.0, 0.0)
	var landing := LANDING / Drifts.FALL_SECONDS
	return _between([[0.0, stuck], [landing * 0.55, trip], [landing, flat], [landing + 0.12, flat], [1.0, _rest_pose(rig, 0.0)]], moment)

static func _rise_pose(rig: Skeleton3D, moment: float) -> Dictionary:
	var push := _lying(rig, Vector3(0.10, 0.05, 0.38), Vector3(0.8, -1.0, 0.0), 14.0)
	push["ThighL"] = SwimMotion.euler(-70.0, 0.0, 10.0)
	push["ShinL"] = SwimMotion.euler(96.0, 0.0, 0.0)
	push["ThighR"] = SwimMotion.euler(-18.0, 0.0, -8.0)
	push["ShinR"] = SwimMotion.euler(52.0, 0.0, 0.0)
	push["upright"] = 0.3
	var kneel := {
		"upright": 1.0,
		"Pelvis": SwimMotion.euler(12.0, 0.0, 0.0),
		"Spine": SwimMotion.euler(16.0, 0.0, 0.0),
		"Chest": SwimMotion.euler(10.0, 0.0, 0.0),
		"Head": SwimMotion.euler(-18.0, 0.0, 0.0),
		"ThighL": SwimMotion.euler(-88.0, 0.0, 9.0), "ShinL": SwimMotion.euler(92.0, 0.0, 0.0), "FootL": SwimMotion.euler(-14.0, 0.0, 0.0),
		"ThighR": SwimMotion.euler(-34.0, 0.0, -7.0), "ShinR": SwimMotion.euler(84.0, 0.0, 0.0), "FootR": SwimMotion.euler(10.0, 0.0, 0.0),
		"ArmL": SwimMotion.euler(-38.0, 0.0, 6.0), "ForeL": SwimMotion.euler(-30.0, 0.0, 0.0),
		"ArmR": SwimMotion.euler(-30.0, 0.0, -8.0), "ForeR": SwimMotion.euler(-24.0, 0.0, 0.0),
	}
	return _between([[0.0, _rest_pose(rig, 0.0)], [0.30, push], [0.66, kneel], [1.0, {"upright": 1.0}]], moment)

# Eases from one listed pose to the next.
static func _between(poses: Array, moment: float) -> Dictionary:
	var index := 0
	while index < poses.size() - 2 and float(poses[index + 1][0]) <= moment:
		index += 1
	var share := smoothstep(float(poses[index][0]), float(poses[index + 1][0]), moment)
	var from: Dictionary = poses[index][1]
	var to: Dictionary = poses[index + 1][1]
	var result := {"upright": lerpf(float(from.get("upright", 1.0)), float(to.get("upright", 1.0)), share)}
	for pose: Dictionary in [from, to]:
		for bone: String in pose:
			if bone != "upright" and not result.has(bone):
				var start: Quaternion = from.get(bone, Quaternion.IDENTITY)
				result[bone] = start.slerp(to.get(bone, Quaternion.IDENTITY), share)
	return result

static func _along(path: Array, phase: float) -> Vector3:
	phase = fposmod(phase, 1.0)
	var count := path.size()
	var index := count - 1
	while float(path[index][0]) > phase:
		index -= 1
	var start: float = path[index][0]
	var finish: float = path[(index + 1) % count][0] + (1.0 if index == count - 1 else 0.0)
	var from: Vector3 = path[index][1]
	return from.cubic_interpolate(path[(index + 1) % count][1], path[posmod(index - 1, count)][1],
		path[(index + 2) % count][1], (phase - start) / (finish - start))
