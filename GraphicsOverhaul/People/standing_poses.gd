extends RefCounted
## Longer idle clips: a person shifts weight, folds the arms, rests the hands on the belt or behind the back.
## A posture names the places of the hips, hands and feet, and scripts/snow_motion_3d.gd bends the limbs to reach them.
## Places are in the units of the rig: y is the height, z points ahead, x to the left.

const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const ANKLE := SnowMotion.ANKLE
const CHANGE_SECONDS := 1.2
const CHANGE_STEPS := 8
const HOLD_STEPS := 5
const BASE := {
	"hips": Vector3(0.0, 0.828, 0.0), "turn": Vector3.ZERO, "spine": Vector3(2, 0, 0), "chest": Vector3.ZERO, "head": Vector3.ZERO,
	"handL": Vector3(0.31, 0.79, 0.07), "handR": Vector3(-0.31, 0.79, 0.07),
	"elbowL": Vector3(1, 0, -0.8), "elbowR": Vector3(-1, 0, -0.8),
	"footL": Vector3(0.115, ANKLE, 0.04), "footR": Vector3(-0.115, ANKLE, -0.02),
	"kneeL": Vector3(0.12, 0, 1), "kneeR": Vector3(-0.12, 0, 1), "soleL": Vector3(0, 10, 0), "soleR": Vector3(0, -10, 0),
}
const LEAN_LEFT := {
	"hips": Vector3(0.050, 0.822, 0.0), "turn": Vector3(0, 4, 4), "spine": Vector3(2, -2, -4), "chest": Vector3(0, -2, -3),
	"footL": Vector3(0.10, ANKLE, 0.0), "footR": Vector3(-0.17, ANKLE, 0.09), "soleR": Vector3(0, -24, 0),
}
const LEAN_RIGHT := {
	"hips": Vector3(-0.050, 0.822, 0.0), "turn": Vector3(0, -4, -4), "spine": Vector3(2, 2, 4), "chest": Vector3(0, 2, 3),
	"footR": Vector3(-0.10, ANKLE, 0.0), "footL": Vector3(0.17, ANKLE, 0.09), "soleL": Vector3(0, 24, 0),
}
const HANDS := {
	"rest": {},
	"belt": {"handL": Vector3(0.215, 0.955, 0.07), "handR": Vector3(-0.215, 0.955, 0.07),
		"elbowL": Vector3(1, 0, -0.35), "elbowR": Vector3(-1, 0, -0.35)},
	"left_belt": {"handL": Vector3(0.215, 0.955, 0.07), "elbowL": Vector3(1, 0, -0.35)},
	"clasped": {"handL": Vector3(0.045, 0.90, 0.215), "handR": Vector3(-0.045, 0.885, 0.235),
		"elbowL": Vector3(1, -0.3, -0.4), "elbowR": Vector3(-1, -0.3, -0.4), "head": Vector3(4, 0, 0)},
	"behind": {"handL": Vector3(0.05, 0.90, -0.185), "handR": Vector3(-0.05, 0.88, -0.20),
		"elbowL": Vector3(1, 0, -0.7), "elbowR": Vector3(-1, 0, -0.7), "chest": Vector3(-4, 0, 0)},
	"folded": {"handL": Vector3(-0.115, 1.085, 0.225), "handR": Vector3(0.115, 1.055, 0.255),
		"elbowL": Vector3(1, -0.8, 0.1), "elbowR": Vector3(-1, -0.8, 0.1), "chest": Vector3(-3, 0, 0)},
	"thinking": {"handL": Vector3(-0.10, 1.045, 0.23), "handR": Vector3(-0.035, 1.315, 0.205),
		"elbowL": Vector3(1, -0.8, 0.1), "elbowR": Vector3(-0.35, -1, 0.35), "head": Vector3(8, 6, 3)},
}
## Every clip lists its postures: hands, the leg that carries the weight, seconds.
const FREE := [
	[["rest", LEAN_LEFT, 6.0], ["folded", LEAN_LEFT, 9.0], ["rest", LEAN_RIGHT, 5.0]],
	[["belt", LEAN_RIGHT, 8.0], ["rest", BASE, 4.0], ["left_belt", LEAN_LEFT, 8.0]],
	[["behind", BASE, 9.0], ["behind", LEAN_RIGHT, 6.0], ["rest", LEAN_LEFT, 5.0]],
	[["clasped", BASE, 8.0], ["clasped", LEAN_LEFT, 6.0], ["rest", LEAN_RIGHT, 5.0]],
	[["thinking", LEAN_RIGHT, 6.0], ["folded", LEAN_RIGHT, 6.0], ["rest", BASE, 6.0]],
]
## With a tool in the right hand that arm hangs as in the clip of the game.
const ARMED := [
	[["left_belt", LEAN_RIGHT, 8.0], ["rest", LEAN_LEFT, 6.0], ["rest", BASE, 4.0]],
	[["rest", LEAN_LEFT, 7.0], ["rest", LEAN_RIGHT, 7.0], ["left_belt", LEAN_LEFT, 6.0]],
]

static var _clips: Dictionary[String, Animation] = {}

## The clip belongs to everyone who stands like this. `own` is the idle clip of the game.
static func clip(rig: Skeleton3D, own: Animation, armed: bool, choice: int) -> Animation:
	var list: Array = ARMED if armed else FREE
	var index := posmod(choice, list.size())
	var key := "%s%d" % [armed, index]
	if not _clips.has(key):
		_clips[key] = _build(rig, own, list[index], armed)
	return _clips[key]

## Makes every clip ahead of time, because each one takes long enough to stop the picture for a moment.
static func prepare(rig: Skeleton3D, own: Animation) -> void:
	for armed: bool in [false, true]:
		for choice in (ARMED if armed else FREE).size():
			clip(rig, own, armed, choice)

static func _build(rig: Skeleton3D, own: Animation, moments: Array, armed: bool) -> Animation:
	var path := ""
	for track in own.get_track_count():
		var target := own.track_get_path(track)
		if target.get_subname_count() > 0:
			path = String(target.get_concatenated_names())
			break
	var made := Animation.new()
	made.loop_mode = Animation.LOOP_LINEAR
	var times: Array[float] = []
	var poses: Array[Dictionary] = []
	var hips: Array[Vector3] = []
	var at := 0.0
	for index in moments.size():
		var now := _places(moments[index])
		var next := _places(moments[(index + 1) % moments.size()])
		var hold: float = moments[index][2]
		for step in HOLD_STEPS:
			_note(rig, now, at + hold * step / HOLD_STEPS, times, poses, hips)
		at += hold
		for step in CHANGE_STEPS:
			var share := float(step) / CHANGE_STEPS
			var between := {}
			for part: String in now:
				# The hands settle after the hips.
				var late := 0.15 if part.begins_with("hand") else 0.0
				between[part] = now[part].lerp(next[part], smoothstep(late, 0.85 + late, share))
			_note(rig, between, at + CHANGE_SECONDS * share, times, poses, hips)
		at += CHANGE_SECONDS
	made.length = at
	times.append(at)
	poses.append(poses[0])
	hips.append(hips[0])
	var root := made.add_track(Animation.TYPE_POSITION_3D)
	made.track_set_path(root, NodePath(path + ":Root"))
	var hip_height := rig.get_bone_global_rest(rig.find_bone("Pelvis")).origin.y
	for index in times.size():
		made.position_track_insert_key(root, times[index], hips[index] - Vector3.UP * hip_height)
	for bone in rig.get_bone_count():
		var name := rig.get_bone_name(bone)
		var target := NodePath("%s:%s" % [path, name])
		var track := made.add_track(Animation.TYPE_ROTATION_3D)
		made.track_set_path(track, target)
		var source := own.find_track(target, Animation.TYPE_ROTATION_3D)
		# The hand on a tool and the fingers keep the grip of the game.
		if source >= 0 and (name.begins_with("Palm") or (armed and name in ["ArmR", "ForeR", "ClavR"])):
			made.rotation_track_insert_key(track, 0.0, own.rotation_track_interpolate(source, 0.0))
			continue
		for index in times.size():
			made.rotation_track_insert_key(track, times[index], poses[index].get(name, Quaternion.IDENTITY))
	return made

static func _note(rig: Skeleton3D, places: Dictionary, at: float, times: Array[float], poses: Array[Dictionary], hips: Array[Vector3]) -> void:
	times.append(at)
	poses.append(SnowMotion._bend(rig, places))
	hips.append(places.hips)

static func _places(moment: Array) -> Dictionary:
	var places := BASE.duplicate()
	places.merge(moment[1], true)
	places.merge(HANDS[moment[0]], true)
	# Hands that touch the body move with it.
	if moment[0] != "rest":
		for hand: String in ["handL", "handR"]:
			places[hand] += Vector3(places.hips.x * 0.8, 0.0, 0.0)
	return places
