extends RefCounted
## Builds the clips of a person in deep snow: wading, falling, crawling, resting, striking from the ground and getting up.
## The strokes of a shovel are here as well, because both hands have to stay on its shaft.
## A wounded hero falls, lies and gets up the same way on any ground, and a friend kneels beside them.
## Every pose names the places of the hips, hands and feet, and the limbs bend to reach them.
## So a planted hand or foot stays where it is while the body moves over it.
## Places are in the units of the rig: y is the height above the snow, z points ahead, x to the left.

const Drifts = preload("res://scripts/snow_drifts.gd")

const LIBRARY := &"snow"
const WADE := &"snow/Wade"
const FALL := &"snow/Fall"
const CRAWL := &"snow/Crawl"
const REST := &"snow/Rest"
const RISE := &"snow/Rise"
const STRIKE := &"snow/Strike"
const TEND := &"snow/Tend"
const SLEEP := &"snow/Sleep"
const WAKE := &"snow/Wake"
const DIG := &"snow/Dig"
const SIT := &"snow/Sit"
## At the fire in the evening, see resident_routine.gd.
const EAT := &"snow/Eat"
const TALK := &"snow/Talk"
const SEATED := [SIT, EAT, TALK]
const WADE_SECONDS := 0.88
const CRAWL_SECONDS := 1.20
const REST_SECONDS := 3.6
const STRIKE_SECONDS := 0.95
const TEND_SECONDS := 1.5
const SLEEP_SECONDS := 4.0
const DIG_SECONDS := 1.6
const SIT_SECONDS := 4.0
const EAT_SECONDS := 2.6
const TALK_SECONDS := 3.2
# When the blade enters the ground.
const DIG_BITE := 0.55
# From the hand on the shaft to the hand on the end of the handle, and from the wrist to the middle of the fist.
const SHAFT := 0.38
const FIST := 0.055
const SAMPLES := 40
# World units in one unit of the rig.
const RIG_SCALE := 0.90 / 1.619
# Moments of the fall when the knees and the chest hit the snow.
const KNEES_DOWN := 0.30
const LANDING := 0.60
const STAND_UP := 0.80
const ANKLE := 0.121
# Chains of a skirt around the body, and how far its cloth is from the chains: front, front side, side, back side, back.
const SKIRTS := 8
const SKIRT_GAP: Array[float] = [0.035, 0.045, 0.09, 0.03, 0.015]
const SKIRT_HALF_WIDTH := 0.09
const SKIRT_MOST := 2.3
# Shape of a leg in trousers and boots, with a little room: the share of the way along the bone and the thickness there.
const THIGH: Array[Vector2] = [Vector2(0.15, 0.13), Vector2(0.32, 0.13), Vector2(0.49, 0.127), Vector2(0.66, 0.123), Vector2(0.83, 0.113), Vector2(1.0, 0.103)]
const SHIN: Array[Vector2] = [Vector2(0.2, 0.103), Vector2(0.4, 0.107), Vector2(0.6, 0.107), Vector2(0.8, 0.095), Vector2(1.0, 0.08)]
const SIDES := {"L": 1.0, "R": -1.0}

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
		library.add_animation(&"Wade", _clip(path, rig, WADE_SECONDS, true, _wade))
		library.add_animation(&"Fall", _clip(path, rig, Drifts.FALL_SECONDS, false, _along.bind(_fall_keys())))
		library.add_animation(&"Crawl", _clip(path, rig, CRAWL_SECONDS, true, _crawl))
		library.add_animation(&"Rest", _clip(path, rig, REST_SECONDS, true, _rest))
		library.add_animation(&"Rise", _clip(path, rig, Drifts.RISE_SECONDS, false, _along.bind(_rise_keys())))
		library.add_animation(&"Strike", _clip(path, rig, STRIKE_SECONDS, false, _along.bind(_strike_keys())))
		library.add_animation(&"Tend", _clip(path, rig, TEND_SECONDS, true, _tend))
		library.add_animation(&"Sleep", _clip(path, rig, SLEEP_SECONDS, true, _sleep))
		library.add_animation(&"Wake", _clip(path, rig, Drifts.WAKE_SECONDS, false, _along.bind(_wake_keys())))
		library.add_animation(&"Sit", _clip(path, rig, SIT_SECONDS, true, _sit))
		library.add_animation(&"Eat", _clip(path, rig, EAT_SECONDS, true, _eat))
		library.add_animation(&"Talk", _clip(path, rig, TALK_SECONDS, true, _talk))
		library.add_animation(&"Dig", _clip(path, rig, DIG_SECONDS, true, _dig))
		_libraries[path] = library
	player.add_animation_library(LIBRARY, _libraries[path])

## How far the body has gone from standing on the ground (0) to lying on the snow (1) at a moment of a stage.
static func prone_share(stage: String, age: float) -> float:
	match stage:
		Drifts.FALL:
			return smoothstep(0.08, LANDING, age)
		Drifts.CRAWL:
			return 1.0
		Drifts.RISE:
			return 1.0 - smoothstep(0.25, STAND_UP, age)
		Drifts.SLEEP:
			return 1.0
		Drifts.WAKE:
			return 1.0 - smoothstep(2.3, 4.0, age)
	return 0.0

# Every bone gets a track, so nothing is left over from the previous clip.
static func _clip(path: NodePath, rig: Skeleton3D, seconds: float, loop: bool, pose: Callable) -> Animation:
	var clip := Animation.new()
	clip.length = seconds
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	clip.track_set_path(clip.add_track(Animation.TYPE_POSITION_3D), NodePath("%s:Root" % path))
	for bone in rig.get_bone_count():
		clip.track_set_path(clip.add_track(Animation.TYPE_ROTATION_3D), NodePath("%s:%s" % [path, rig.get_bone_name(bone)]))
	var hip_height := rig.get_bone_global_rest(rig.find_bone("Pelvis")).origin.y
	var poses: Array[Dictionary] = []
	for step in SAMPLES + 1:
		var at := seconds * step / SAMPLES
		# Loops are described by their phase, single moves by seconds.
		var places: Dictionary = pose.call(float(step % SAMPLES) / SAMPLES if loop else at)
		poses.append(_bend(rig, places))
		clip.position_track_insert_key(0, at, places.hips - Vector3.UP * hip_height)
	for bone in rig.get_bone_count():
		var name := rig.get_bone_name(bone)
		var turns: Array[Quaternion] = []
		for bones in poses:
			turns.append(bones.get(name, Quaternion.IDENTITY))
		if name.begins_with("Skirt") or name.begins_with("Cloak"):
			_soften(turns, loop)
		for step in SAMPLES + 1:
			clip.rotation_track_insert_key(bone + 1, seconds * step / SAMPLES, turns[step])
	return clip

# Cloth has weight: it does not jump when a leg reaches it.
static func _soften(turns: Array[Quaternion], loop: bool) -> void:
	for round in 6:
		var before := turns.duplicate()
		for step in turns.size():
			var last := posmod(step - 1, SAMPLES) if loop else maxi(step - 1, 0)
			var next := (step + 1) % SAMPLES if loop else mini(step + 1, SAMPLES)
			turns[step] = before[last].slerp(before[next], 0.5).slerp(before[step], 0.5)

# ---- Moves

static func _wade(phase: float) -> Dictionary:
	# One heavy push per step: the body drops onto the new leg, then climbs over it.
	var beat := 2.0 * TAU * phase
	var sway := sin(TAU * phase)
	var twist := cos(TAU * phase)
	var places := {
		"hips": Vector3(0.045 * sway, 0.775 - 0.035 * cos(beat - 0.5), 0.035 * sin(beat - 0.6)),
		"turn": Vector3(9.0 + 3.0 * cos(beat), -9.0 * twist, 5.0 * sway),
		"spine": Vector3(9.0 + 3.0 * cos(beat - 0.4), 5.0 * twist, -4.0 * sway),
		"chest": Vector3(7.0 + 2.0 * cos(beat - 0.8), 13.0 * twist, -6.0 * sway),
		"head": Vector3(-13.0 - 4.0 * cos(beat - 1.0), -8.0 * twist, 4.0 * sway),
	}
	var stride := Drifts.WADE_SPEED * WADE_SECONDS / RIG_SCALE
	for side: String in SIDES:
		var out: float = SIDES[side]
		var step := fposmod(phase + (0.0 if side == "L" else 0.5), 1.0)
		const STANCE := 0.56
		var reach := stride * STANCE
		var foot := Vector3(out * 0.13, ANKLE, 0.0)
		var pitch := 0.0
		if step < STANCE:
			var share := step / STANCE
			foot.z = lerpf(0.54, -0.46, share) * reach
			pitch = 38.0 * smoothstep(0.65, 1.0, share)
			foot.y += 0.075 * smoothstep(0.65, 1.0, share)
		else:
			# The foot is pulled straight up out of its hole before it swings over the snow.
			var share := (step - STANCE) / (1.0 - STANCE)
			foot.z = lerpf(-0.46, 0.54, smoothstep(0.12, 0.92, share)) * reach
			foot.y += 0.075 * (1.0 - smoothstep(0.0, 0.3, share)) + 0.29 * pow(sin(PI * clampf(share, 0.0, 1.0)), 0.8)
			foot.x += out * 0.07 * sin(PI * share)
			pitch = 38.0 * (1.0 - smoothstep(0.15, 0.75, share)) - 12.0 * smoothstep(0.7, 1.0, share)
		places["foot" + side] = foot
		places["knee" + side] = Vector3(out * 0.22, 0.0, 1.0)
		places["sole" + side] = Vector3(pitch, out * 8.0, 0.0)
		# The arms balance: the opposite one goes ahead and up.
		var swing := -cos(TAU * step - 0.35)
		places["hand" + side] = Vector3(out * (0.50 - 0.07 * swing), 1.00 + 0.09 * swing + 0.03 * cos(beat - 1.2), 0.16 + 0.25 * swing)
		places["elbow" + side] = Vector3(out, -0.5, -0.7)
	return places

static func _crawl(phase: float) -> Dictionary:
	# On elbows and knees. The right arm works together with the left leg.
	var beat := 2.0 * TAU * phase
	var lean := sin(TAU * (phase - 0.03))
	var bend := cos(TAU * (phase - 0.03))
	var places := {
		"hips": Vector3(0.04 * lean, 0.325 + 0.018 * cos(beat), -0.10 + 0.045 * sin(beat - 0.9)),
		"turn": Vector3(75.0 + 3.0 * cos(beat - 0.6), 0.0, 0.0),
		# Along a lying spine y rolls the body and z bends it sideways.
		"hipsway": Vector3(0.0, 9.0 * lean, 10.0 * bend),
		"spine": Vector3(11.0, -5.0 * lean, -10.0 * bend),
		"chest": Vector3(-4.0 - 4.0 * cos(beat - 1.2), -10.0 * lean, -10.0 * bend),
		"head": Vector3(-46.0 + 7.0 * cos(beat - 1.8), 4.0 * lean, 7.0 * bend),
	}
	var stride := Drifts.CRAWL_SPEED * CRAWL_SECONDS / RIG_SCALE
	const STANCE := 0.58
	var reach := stride * STANCE
	for side: String in SIDES:
		var out: float = SIDES[side]
		var pull := fposmod(phase + (0.0 if side == "R" else 0.5), 1.0)
		var hand := Vector3(out * 0.20, 0.045, 0.0)
		if pull < STANCE:
			hand.z = lerpf(0.81, 0.81 - reach, pull / STANCE)
			hand.y -= 0.03 * sin(PI * pull / STANCE)
		else:
			var share := (pull - STANCE) / (1.0 - STANCE)
			hand.z = lerpf(0.81 - reach, 0.81, smoothstep(0.0, 0.95, share))
			hand.y += 0.17 * sin(PI * pow(share, 0.8))
			hand.x += out * 0.12 * sin(PI * share)
		places["hand" + side] = hand
		places["elbow" + side] = Vector3(out, 0.25, -0.5)
		# The knee carries the hips. The shin and the foot drag behind it.
		var push := fposmod(phase + (0.0 if side == "L" else 0.5) - 0.06, 1.0)
		var knee := Vector3(out * 0.15, 0.07, 0.0)
		var lift := 0.0
		if push < STANCE:
			knee.z = lerpf(0.07, 0.07 - reach, push / STANCE)
		else:
			var share := (push - STANCE) / (1.0 - STANCE)
			knee.z = lerpf(0.07 - reach, 0.07, smoothstep(0.0, 1.0, share))
			lift = sin(PI * share)
			knee.y += 0.07 * lift
			knee.x += out * 0.07 * lift
		places["foot" + side] = knee + Vector3(-out * 0.02, 0.02 + 0.05 * lift, -0.35)
		places["knee" + side] = Vector3(out * (0.25 + 0.25 * lift), -1.0, 0.55)
		places["sole" + side] = Vector3(128.0 - 14.0 * lift, 0.0, 0.0)
	return places

static func _rest(phase: float) -> Dictionary:
	# Out of breath, on the forearms, with a look around.
	var breath := sin(TAU * phase * 3.0)
	var places := _crawl(0.0)
	places.hips = Vector3(0.0, 0.29 + 0.008 * breath, -0.12)
	places.turn = Vector3(80.0, 0.0, 0.0)
	places.hipsway = Vector3.ZERO
	places.spine = Vector3(8.0 - 2.0 * breath, 0.0, 0.0)
	places.chest = Vector3(-8.0 - 4.0 * breath, 0.0, 0.0)
	places.head = Vector3(-30.0 + 7.0 * breath, 6.0 * sin(TAU * phase), 20.0 * sin(TAU * phase))
	for side: String in SIDES:
		var out: float = SIDES[side]
		places["hand" + side] = Vector3(out * 0.15, 0.045, 0.72 if side == "R" else 0.62)
		places["foot" + side] = Vector3(out * 0.16, 0.08, -0.42 if side == "L" else -0.56)
		places["knee" + side] = Vector3(out * 0.35, -1.0, 0.55)
		places["sole" + side] = Vector3(128.0, 0.0, 0.0)
	return places

# Flat on the chest with a cheek on the ground, one arm by the head. Only the back rises and falls.
static func _sleep(phase: float) -> Dictionary:
	var breath := 0.5 - 0.5 * cos(TAU * phase)
	return {
		"hips": Vector3(0.0, 0.155, 0.0), "turn": Vector3(90, 0, 0), "hipsway": Vector3(0, 4, 3),
		"spine": Vector3(-1.5 * breath, 0, 4), "chest": Vector3(-3.0 - 2.0 * breath, 0, 5),
		"head": Vector3(-6.0 + 2.0 * breath, 62, 6),
		"handL": Vector3(0.36, 0.045, 0.66), "handR": Vector3(-0.42, 0.045, 0.08),
		"elbowL": Vector3(1, 0.05, -0.3), "elbowR": Vector3(-1, 0.1, 0.1),
		"footL": Vector3(0.26, 0.085, -0.52), "footR": Vector3(-0.13, 0.08, -0.70),
		"kneeL": Vector3(1, -0.5, 0.4), "kneeR": Vector3(-0.3, -1, 0.3),
		"soleL": Vector3(142, 24, 0), "soleR": Vector3(148, -14, 0),
	}

# The head comes up and looks around, the arms push, the knees come under the body, and the legs lift it.
static func _wake_keys() -> Array:
	return [
		[0.0, _sleep(0.0)],
		[0.45, {"head": Vector3(-10, 54, 4), "handL": Vector3(0.34, 0.05, 0.64)}],
		[0.95, {
			"chest": Vector3(-12, 0, 3), "head": Vector3(-34, 16, 2), "handL": Vector3(0.30, 0.045, 0.62), "handR": Vector3(-0.40, 0.045, 0.22),
		}],
		[1.45, {
			"spine": Vector3(-4, 0, 0), "chest": Vector3(-15, 0, 0), "head": Vector3(-38, -10, -20), "handR": Vector3(-0.32, 0.045, 0.50),
		}],
		[1.95, {
			"hips": Vector3(0.0, 0.165, 0.0), "hipsway": Vector3.ZERO, "spine": Vector3(-10, 0, 0), "chest": Vector3(-20, 0, 0),
			"head": Vector3(-24, 8, 16),
			"handL": Vector3(0.27, 0.045, 0.52), "handR": Vector3(-0.27, 0.045, 0.50),
			"elbowL": Vector3(1, 0.4, -0.6), "elbowR": Vector3(-1, 0.4, -0.6),
			"footL": Vector3(0.20, 0.09, -0.58), "footR": Vector3(-0.15, 0.08, -0.68), "soleL": Vector3(140, 8, 0),
		}],
		[2.45, {
			"hips": Vector3(0.0, 0.36, -0.10), "turn": Vector3(66, 0, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(-4, 0, 0),
			"head": Vector3(-14, 0, 0),
			"handL": Vector3(0.25, 0.05, 0.56), "handR": Vector3(-0.25, 0.05, 0.54),
			"footL": Vector3(0.16, 0.09, -0.46), "footR": Vector3(-0.15, 0.09, -0.48),
			"kneeL": Vector3(0.3, -0.7, 1), "kneeR": Vector3(-0.2, -0.7, 1), "soleL": Vector3(110, 4, 0), "soleR": Vector3(110, -4, 0),
		}],
		[2.95, {
			"hips": Vector3(-0.01, 0.50, -0.10), "turn": Vector3(34, 0, -3), "spine": Vector3(18, 0, 0), "chest": Vector3(12, -4, 0),
			"head": Vector3(-8, 0, 0),
			"handL": Vector3(0.24, 0.46, 0.38), "handR": Vector3(-0.28, 0.08, 0.46),
			"footL": Vector3(0.14, ANKLE, 0.16), "footR": Vector3(-0.13, 0.12, -0.40),
			"kneeL": Vector3(0.25, 0, 1), "kneeR": Vector3(-0.1, -0.3, 1), "soleL": Vector3(0, 6, 0), "soleR": Vector3(78, 0, 0),
		}],
		[3.4, {
			"hips": Vector3(0.02, 0.56, 0.02), "turn": Vector3(24, 0, 0), "spine": Vector3(22, 0, 0), "chest": Vector3(14, 2, 0),
			"head": Vector3(-18, 0, 0),
			"handL": Vector3(0.23, 0.57, 0.34), "handR": Vector3(-0.30, 0.48, 0.30),
			"elbowL": Vector3(1, 0, -0.8), "elbowR": Vector3(-1, 0, -0.8),
			"footL": Vector3(0.13, ANKLE, 0.13), "footR": Vector3(-0.12, 0.19, -0.27), "soleR": Vector3(52, 0, 0),
		}],
		[3.9, {
			"hips": Vector3(0.0, 0.79, 0.02), "turn": Vector3(9, 0, 0), "spine": Vector3(9, 0, 0), "chest": Vector3(5, 0, 0),
			"head": Vector3(-6, 14, 0),
			"handL": Vector3(0.38, 0.82, 0.16), "handR": Vector3(-0.42, 0.84, 0.16),
			"footL": Vector3(0.12, ANKLE, 0.07), "footR": Vector3(-0.12, 0.13, -0.01), "soleR": Vector3(8, -5, 0),
			"kneeR": Vector3(-0.15, 0, 1),
		}],
		[4.25, {"hips": Vector3(0.0, 0.825, 0.0), "turn": Vector3(2, 0, 0), "spine": Vector3(2, 0, 0), "head": Vector3(-2, -22, 0)}],
		[Drifts.WAKE_SECONDS, {
			"hips": Vector3(0.0, 0.832, 0.0), "turn": Vector3.ZERO, "spine": Vector3(2, 0, 0), "chest": Vector3.ZERO, "head": Vector3.ZERO,
			"handL": Vector3(0.38, 0.83, 0.06), "handR": Vector3(-0.38, 0.83, 0.06),
			"footL": Vector3(0.12, ANKLE, 0.03), "footR": Vector3(-0.12, ANKLE, -0.02), "soleL": Vector3(0, 5, 0), "soleR": Vector3(0, -5, 0),
		}],
	]

# On one knee over a wounded friend, the hands pull and press by turns.
static func _tend(phase: float) -> Dictionary:
	var pull := sin(TAU * phase)
	var places := {
		"hips": Vector3(0.0, 0.47 + 0.012 * pull, -0.02), "turn": Vector3(24.0 - 3.0 * pull, 0.0, 0.0),
		"spine": Vector3(20.0 - 3.0 * pull, 3.0 * pull, 0.0), "chest": Vector3(15.0, 7.0 * pull, 0.0),
		"head": Vector3(4.0, -4.0 * pull, 0.0),
		"footL": Vector3(0.15, ANKLE, 0.22), "footR": Vector3(-0.13, 0.12, -0.38),
		"kneeL": Vector3(0.35, 0.0, 1.0), "kneeR": Vector3(-0.1, -0.4, 1.0),
		"soleL": Vector3(0.0, 8.0, 0.0), "soleR": Vector3(78.0, 0.0, 0.0),
	}
	for side: String in SIDES:
		var out: float = SIDES[side]
		places["hand" + side] = Vector3(out * 0.14, 0.27 + 0.05 * out * pull, 0.60 - 0.05 * out * pull)
		places["elbow" + side] = Vector3(out, 0.1, -0.6)
	return places

# On the ground with the knees up and the forearms on them, tired but at ease.
static func _sit(phase: float) -> Dictionary:
	var breath := sin(TAU * phase)
	var places := {
		"hips": Vector3(0.0, 0.135, -0.16), "turn": Vector3(-8.0, 0.0, 0.0),
		"spine": Vector3(18.0 + 1.5 * breath, 0.0, 0.0), "chest": Vector3(14.0 - 2.0 * breath, 0.0, 0.0),
		"head": Vector3(-8.0 + 2.0 * breath, 9.0 * sin(TAU * phase + 0.7), 0.0),
	}
	for side: String in SIDES:
		var out: float = SIDES[side]
		places["foot" + side] = Vector3(out * 0.17, ANKLE, 0.36 + 0.03 * out)
		places["knee" + side] = Vector3(out * 0.30, 1.0, 0.35)
		places["sole" + side] = Vector3(0.0, 10.0 * out, 0.0)
		places["hand" + side] = Vector3(out * 0.15, 0.40 + 0.006 * breath, 0.33)
		places["elbow" + side] = Vector3(out, -0.3, -0.5)
	return places

# The bowl stays in the left hand over the lap, and the right hand goes from it to the mouth.
static func _eat(phase: float) -> Dictionary:
	var places := _sit(phase)
	var lift := smoothstep(0.12, 0.34, phase) * (1.0 - smoothstep(0.52, 0.74, phase))
	places["spine"] = Vector3(16.0, 0.0, 0.0)
	places["chest"] = Vector3(12.0 + 3.0 * lift, 0.0, 0.0)
	places["head"] = Vector3(6.0 - 6.0 * lift, 0.0, 0.0)
	places["handL"] = Vector3(0.05, 0.42, 0.30)
	places["elbowL"] = Vector3(1.0, -0.6, -0.4)
	places["handR"] = Vector3(-0.08, 0.50, 0.30).lerp(Vector3(-0.07, 0.72, 0.24), lift)
	places["elbowR"] = Vector3(-1.0, -0.5 + 0.3 * lift, -0.3)
	return places

# One hand tells the story, the other rests on the knee.
static func _talk(phase: float) -> Dictionary:
	var places := _sit(phase)
	var wave := sin(TAU * phase)
	var beat := sin(2.0 * TAU * phase + 0.6)
	places["spine"] = Vector3(12.0, 4.0 * wave, 0.0)
	places["chest"] = Vector3(9.0, 6.0 * wave, 0.0)
	places["head"] = Vector3(-5.0 + 4.0 * beat, 16.0 * wave, 0.0)
	places["handR"] = Vector3(-0.26 - 0.05 * wave, 0.58 + 0.05 * beat, 0.34 + 0.04 * wave)
	places["elbowR"] = Vector3(-1.0, -0.6, -0.4)
	return places

# The blade goes down, the handle prises the soil loose, and the load flies to the left.
static func _dig(phase: float) -> Dictionary:
	var ready := {
		"hips": Vector3(0.0, 0.76, 0.0), "turn": Vector3(12, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(12, 0, 0), "head": Vector3(-4, 0, 0),
		"footL": Vector3(0.15, ANKLE, 0.26), "footR": Vector3(-0.15, 0.13, -0.20), "soleL": Vector3(0, 12, 0), "soleR": Vector3(10, -24, 0),
		"kneeL": Vector3(0.3, 0, 1), "kneeR": Vector3(-0.35, 0, 1),
		"elbowL": Vector3(1, -0.3, -0.5), "elbowR": Vector3(-1, -0.2, -0.5),
		"grip": Vector3(-0.08, 0.68, 0.52), "shaft": Vector3(0.0, -0.70, 0.71),
	}
	var places := _along(phase * DIG_SECONDS, [
		[0.0, ready],
		[0.30, {
			"hips": Vector3(0.0, 0.79, -0.02), "turn": Vector3(6, -4, 0), "spine": Vector3(7, -3, 0), "chest": Vector3(6, -4, 0),
			"grip": Vector3(-0.09, 0.82, 0.48), "shaft": Vector3(0.0, -0.80, 0.60),
		}],
		[DIG_BITE, {
			"hips": Vector3(0.01, 0.67, 0.12), "turn": Vector3(29, 0, 0), "spine": Vector3(24, 0, 0), "chest": Vector3(17, 0, 0), "head": Vector3(-26, 0, 0),
			"footR": Vector3(-0.15, 0.17, -0.20), "soleR": Vector3(30, -24, 0),
			"grip": Vector3(-0.05, 0.42, 0.72), "shaft": Vector3(0.0, -0.80, 0.60),
		}],
		[0.84, {
			"hips": Vector3(0.0, 0.66, 0.0), "turn": Vector3(27, -3, 0), "spine": Vector3(22, -3, 0),
			"grip": Vector3(-0.05, 0.40, 0.62), "shaft": Vector3(0.0, -0.45, 0.89),
		}],
		[1.08, {
			"hips": Vector3(0.0, 0.76, -0.02), "turn": Vector3(9, 4, 0), "spine": Vector3(9, 6, 0), "chest": Vector3(8, 8, 0), "head": Vector3(-2, 0, 0),
			"footR": Vector3(-0.15, 0.13, -0.20), "soleR": Vector3(10, -24, 0),
			"grip": Vector3(-0.02, 0.74, 0.46), "shaft": Vector3(0.15, -0.12, 0.98),
		}],
		[1.26, {
			"hips": Vector3(0.03, 0.77, 0.0), "turn": Vector3(8, 16, 0), "spine": Vector3(7, 13, 0), "chest": Vector3(6, 17, 0), "head": Vector3(4, 6, 0),
			"grip": Vector3(0.12, 0.86, 0.46), "shaft": Vector3(0.62, 0.10, 0.77),
		}],
		[DIG_SECONDS, ready],
	])
	var shaft: Vector3 = places.shaft.normalized()
	# The width of the blade stays level. Both thumbs point to it, and the fingers close from both sides.
	var level := shaft.cross(Vector3.RIGHT.slerp(Vector3.UP.cross(shaft).normalized(), 0.8)).normalized()
	for side: String in SIDES:
		var fingers := level.cross(shaft) * -float(SIDES[side])
		var palm := Basis((-fingers).cross(shaft), -fingers, shaft).orthonormalized()
		places["palm" + side] = palm.get_rotation_quaternion()
		places["hand" + side] = places.grip - shaft * (SHAFT if side == "L" else 0.0) - fingers * FIST
	return places

# The front foot is caught, the knees sink, the arms catch the body, and the chest drops into the snow.
static func _fall_keys() -> Array:
	var stuck := _wade(0.10)
	return [
		[0.0, stuck],
		[0.14, {
			"hips": Vector3(0.03, 0.72, 0.13), "turn": Vector3(20, -6, 5), "spine": Vector3(16, 4, -4), "chest": Vector3(12, 10, -5),
			"head": Vector3(-26, -4, 3),
			"handL": Vector3(0.50, 1.06, 0.34), "handR": Vector3(-0.56, 1.18, 0.20),
			"footL": Vector3(0.13, ANKLE, 0.20), "footR": Vector3(-0.14, 0.18, -0.36), "soleR": Vector3(48, -8, 0),
		}],
		[KNEES_DOWN, {
			"hips": Vector3(0.02, 0.47, 0.20), "turn": Vector3(38, -3, 2), "spine": Vector3(16, 0, 0), "chest": Vector3(8, 4, 0),
			"head": Vector3(-38, 0, 0),
			"handL": Vector3(0.34, 0.62, 0.74), "handR": Vector3(-0.38, 0.72, 0.66),
			"elbowL": Vector3(1, -0.3, -0.3), "elbowR": Vector3(-1, -0.3, -0.3),
			"footL": Vector3(0.14, 0.12, -0.12), "footR": Vector3(-0.15, 0.10, -0.32),
			"soleL": Vector3(62, 6, 0), "soleR": Vector3(96, -6, 0),
		}],
		[0.46, {
			"hips": Vector3(0.0, 0.40, 0.22), "turn": Vector3(66, 0, 0), "spine": Vector3(8, 0, 0), "chest": Vector3(-2, 0, 0),
			"head": Vector3(-44, 0, 0),
			"handL": Vector3(0.27, 0.07, 0.84), "handR": Vector3(-0.30, 0.10, 0.90),
			"elbowL": Vector3(1, 0.3, -0.4), "elbowR": Vector3(-1, 0.3, -0.4),
			"footL": Vector3(0.15, 0.10, -0.24), "footR": Vector3(-0.16, 0.09, -0.36),
			"soleL": Vector3(110, 4, 0), "soleR": Vector3(122, -4, 0), "kneeL": Vector3(0.3, -0.6, 1), "kneeR": Vector3(-0.3, -0.6, 1),
		}],
		[LANDING, {
			"hips": Vector3(0.0, 0.25, 0.14), "turn": Vector3(94, 0, 0), "spine": Vector3(0, 0, 3), "chest": Vector3(0, 0, 4),
			"head": Vector3(-8, 14, 6),
			"handL": Vector3(0.33, 0.04, 0.88), "handR": Vector3(-0.28, 0.04, 0.98),
			"footL": Vector3(0.18, 0.11, -0.42), "footR": Vector3(-0.17, 0.20, -0.50),
			"soleL": Vector3(130, 0, 0), "soleR": Vector3(136, 0, 0), "kneeL": Vector3(0.5, -1, 0.5), "kneeR": Vector3(-0.4, -1, 0.5),
		}],
		[0.72, {
			"hips": Vector3(0.0, 0.175, 0.10), "turn": Vector3(90, 0, 0), "spine": Vector3(-3, 0, 3), "chest": Vector3(-4, 0, 4),
			"head": Vector3(-14, 18, 6),
			"footL": Vector3(0.20, 0.08, -0.54), "footR": Vector3(-0.19, 0.09, -0.58),
		}],
		[0.96, {
			"hips": Vector3(0.0, 0.17, 0.08), "turn": Vector3(90, 0, 0), "chest": Vector3(-6, 0, 3), "head": Vector3(-16, 12, 4),
			"handL": Vector3(0.30, 0.04, 0.84), "handR": Vector3(-0.26, 0.04, 0.92),
		}],
		[Drifts.FALL_SECONDS, _crawl(0.0)],
	]

# The hands push the chest up, one foot comes forward, and the leg lifts the body.
static func _rise_keys() -> Array:
	return [
		[0.0, _crawl(0.0)],
		[0.24, {
			"hips": Vector3(0.0, 0.42, -0.10), "turn": Vector3(56, 0, 0), "hipsway": Vector3.ZERO,
			"spine": Vector3(8, 0, 0), "chest": Vector3(-2, 0, 0), "head": Vector3(-34, 0, 0),
			"handL": Vector3(0.24, 0.05, 0.60), "handR": Vector3(-0.24, 0.05, 0.62),
			"elbowL": Vector3(1, 0.2, -0.6), "elbowR": Vector3(-1, 0.2, -0.6),
			"footL": Vector3(0.18, 0.16, -0.24), "footR": Vector3(-0.14, 0.09, -0.42),
			"kneeL": Vector3(0.5, 0.2, 1), "kneeR": Vector3(-0.15, -0.7, 1), "soleL": Vector3(60, 6, 0), "soleR": Vector3(100, 0, 0),
		}],
		[0.46, {
			"hips": Vector3(-0.01, 0.52, -0.08), "turn": Vector3(26, 0, -3), "spine": Vector3(20, 0, 0), "chest": Vector3(13, -4, 0),
			"head": Vector3(-30, 0, 0),
			"handL": Vector3(0.25, 0.50, 0.40), "handR": Vector3(-0.27, 0.12, 0.44),
			"footL": Vector3(0.14, ANKLE, 0.16), "footR": Vector3(-0.13, 0.12, -0.40),
			"kneeL": Vector3(0.25, 0, 1), "kneeR": Vector3(-0.1, -0.3, 1), "soleL": Vector3(0, 6, 0), "soleR": Vector3(78, 0, 0),
		}],
		[0.68, {
			"hips": Vector3(0.02, 0.60, 0.05), "turn": Vector3(22, 0, 0), "spine": Vector3(20, 0, 0), "chest": Vector3(13, 2, 0),
			"head": Vector3(-26, 0, 0),
			"handL": Vector3(0.24, 0.58, 0.36), "handR": Vector3(-0.34, 0.52, 0.30),
			"elbowL": Vector3(1, 0, -0.8), "elbowR": Vector3(-1, 0, -0.8),
			"footL": Vector3(0.13, ANKLE, 0.13), "footR": Vector3(-0.12, 0.19, -0.27), "soleR": Vector3(52, 0, 0),
		}],
		[0.94, {
			"hips": Vector3(0.0, 0.79, 0.02), "turn": Vector3(10, 0, 0), "spine": Vector3(8, 0, 0), "chest": Vector3(5, 0, 0),
			"head": Vector3(-8, 0, 0),
			"handL": Vector3(0.40, 0.80, 0.16), "handR": Vector3(-0.43, 0.80, 0.14),
			"footL": Vector3(0.12, ANKLE, 0.07), "footR": Vector3(-0.12, 0.15, -0.02), "soleR": Vector3(14, -5, 0),
			"kneeR": Vector3(-0.15, 0, 1),
		}],
		[Drifts.RISE_SECONDS, {
			"hips": Vector3(0.0, 0.832, 0.0), "turn": Vector3.ZERO, "spine": Vector3(2, 0, 0), "chest": Vector3.ZERO, "head": Vector3.ZERO,
			"handL": Vector3(0.38, 0.83, 0.06), "handR": Vector3(-0.38, 0.83, 0.06),
			"footL": Vector3(0.12, ANKLE, 0.03), "footR": Vector3(-0.12, ANKLE, -0.02), "soleL": Vector3(0, 5, 0), "soleR": Vector3(0, -5, 0),
		}],
	]

# Propped up on the left arm, the body rolls back and sweeps the weapon over the snow, high enough to stay out of it.
static func _strike_keys() -> Array:
	var lying := _rest(0.0)
	return [
		[0.0, lying],
		[0.16, {
			"hips": Vector3(0.0, 0.33, -0.12), "turn": Vector3(62, 0, 0), "spine": Vector3(-8, -12, 6), "chest": Vector3(-18, -24, 8),
			"head": Vector3(-22, 16, 0),
			"handL": Vector3(0.24, 0.045, 0.50), "handR": Vector3(-0.52, 0.86, 0.28), "elbowR": Vector3(-1, 0.3, -0.6),
		}],
		[0.30, {
			"hips": Vector3(0.0, 0.33, -0.08), "turn": Vector3(66, 0, 0), "spine": Vector3(-4, 6, -4), "chest": Vector3(-14, 12, -4),
			"head": Vector3(-28, -4, 0),
			"handR": Vector3(-0.16, 0.62, 0.86), "elbowR": Vector3(-1, 0.6, -0.2),
		}],
		[0.44, {
			"spine": Vector3(0, 12, -6), "chest": Vector3(-10, 20, -6), "handR": Vector3(0.22, 0.48, 0.68),
		}],
		[STRIKE_SECONDS, lying],
	]

# A smooth path through the listed moments. A key names only what changes.
static func _along(time: float, keys: Array) -> Dictionary:
	var count := keys.size()
	var index := 0
	while index < count - 2 and float(keys[index + 1][0]) <= time:
		index += 1
	var before := maxi(index - 1, 0)
	var after := mini(index + 2, count - 1)
	var from := float(keys[index][0])
	var span := float(keys[index + 1][0]) - from
	var result := {}
	for part: String in keys[0][1]:
		var a := _value(keys, index, part)
		var b := _value(keys, index + 1, part)
		# Slopes of a monotone curve, so a planted hand does not drift past its place.
		var start := Vector3.ZERO
		var finish := Vector3.ZERO
		if before < index:
			start = _slope(a - _value(keys, before, part), from - float(keys[before][0]), b - a, span)
		if after > index + 1:
			finish = _slope(b - a, span, _value(keys, after, part) - b, float(keys[after][0]) - from - span)
		result[part] = a.bezier_interpolate(a + start * span / 3.0, b - finish * span / 3.0, b, clampf((time - from) / span, 0.0, 1.0))
	return result

static func _slope(first: Vector3, first_span: float, second: Vector3, second_span: float) -> Vector3:
	var slope := Vector3.ZERO
	for axis in 3:
		var a := first[axis] / first_span
		var b := second[axis] / second_span
		if a * b > 0.0:
			slope[axis] = 2.0 * a * b / (a + b)
	return slope

static func _value(keys: Array, index: int, part: String) -> Vector3:
	while index > 0 and not keys[index][1].has(part):
		index -= 1
	return keys[index][1].get(part, Vector3.ZERO)

# ---- From places to bones

static func _bend(rig: Skeleton3D, places: Dictionary) -> Dictionary:
	var pose: Dictionary[String, Quaternion] = {}
	var pelvis := _turned(places.turn) * _turned(places.get("hipsway", Vector3.ZERO))
	pose["Pelvis"] = pelvis
	pose["Spine"] = _turned(places.spine)
	pose["Chest"] = _turned(places.chest)
	pose["Neck"] = _turned(places.head * 0.4)
	pose["Head"] = _turned(places.head * 0.6)
	var hips: Vector3 = places.hips
	var spine: Quaternion = pelvis * pose["Spine"]
	var chest: Quaternion = spine * pose["Chest"]
	var chest_at := hips + pelvis * _offset(rig, "Spine") + spine * _offset(rig, "Chest")
	for side: String in SIDES:
		var shoulder := chest_at + chest * (_offset(rig, "Clav" + side) + _offset(rig, "Arm" + side))
		var fore := _reach(pose, rig, ["Arm" + side, "Fore" + side, "Palm" + side], chest, shoulder,
			places["hand" + side], places["elbow" + side], Vector3.ZERO)
		if places.has("palm" + side):
			pose["Palm" + side] = fore.inverse() * (places["palm" + side] as Quaternion)
		var hip := hips + pelvis * _offset(rig, "Thigh" + side)
		var shin := _reach(pose, rig, ["Thigh" + side, "Shin" + side, "Foot" + side], pelvis, hip,
			places["foot" + side], places["knee" + side], Vector3.RIGHT)
		pose["Foot" + side] = shin.inverse() * _turned(places["sole" + side])
	_drape(pose, rig)
	return pose

static func _offset(rig: Skeleton3D, bone: String) -> Vector3:
	return rig.get_bone_rest(rig.find_bone(bone)).origin

## Bends two bones so that the end reaches a place. Returns the turn of the lower one.
static func _reach(pose: Dictionary[String, Quaternion], rig: Skeleton3D, bones: Array, parent: Quaternion, from: Vector3,
		place: Vector3, pole: Vector3, rest_hinge: Vector3) -> Quaternion:
	var upper := _offset(rig, bones[1])
	var lower := _offset(rig, bones[2])
	if rest_hinge == Vector3.ZERO:
		rest_hinge = upper.cross(lower).normalized()
	var line := place - from
	var reach := clampf(line.length(), absf(upper.length() - lower.length()) + 0.02, (upper.length() + lower.length()) * 0.992)
	var ahead := line.normalized()
	pole = (pole - ahead * pole.dot(ahead)).normalized()
	var along := (reach * reach + upper.length_squared() - lower.length_squared()) / (2.0 * reach)
	var bend := ahead * along + pole * sqrt(maxf(0.0, upper.length_squared() - along * along))
	var hinge := pole.cross(ahead)
	var turn := (_frame(bend, hinge) * _frame(upper, rest_hinge).inverse()).get_rotation_quaternion()
	var fold := (_frame(ahead * reach - bend, hinge) * _frame(lower, rest_hinge).inverse()).get_rotation_quaternion()
	pose[bones[0]] = parent.inverse() * turn
	pose[bones[1]] = turn.inverse() * fold
	return fold

static func _frame(direction: Vector3, hinge: Vector3) -> Basis:
	var y := direction.normalized()
	var x := (hinge - y * hinge.dot(y)).normalized()
	return Basis(x, y, x.cross(y))

# Clothes lie over the legs. The legs are rows of balls, and every chain of the skirt opens until it clears them.
# The other clips only look at the knees (`drape` in art/forge/moves.py), which is too rough for legs bent this far.
static func _drape(pose: Dictionary[String, Quaternion], rig: Skeleton3D) -> void:
	var up := pose["Pelvis"] * Vector3.UP
	# On a lying person nothing hangs, so the cloth keeps to the body.
	var lying := 1.0 - smoothstep(0.35, 0.75, up.y)
	var down := (pose["Pelvis"].inverse() * Vector3.DOWN).lerp(Vector3.DOWN, lying).normalized()
	var legs: Array[Vector4] = []
	for side: String in SIDES:
		var hip := _offset(rig, "Thigh" + side)
		var turn := pose["Thigh" + side]
		var knee := hip + turn * _offset(rig, "Shin" + side)
		var ankle := knee + turn * pose["Shin" + side] * _offset(rig, "Foot" + side)
		for share: Vector2 in THIGH:
			var place := hip.lerp(knee, share.x)
			legs.append(Vector4(place.x, place.y, place.z, share.y))
		for share: Vector2 in SHIN:
			var place := knee.lerp(ankle, share.x)
			legs.append(Vector4(place.x, place.y, place.z, share.y))
	var skirt: Array[Vector4] = []
	for chain in SKIRTS:
		var angle := TAU * chain / SKIRTS
		var out := Vector3(sin(angle), 0.0, cos(angle))
		var axis := Vector3.DOWN.cross(out)
		var gap := SKIRT_GAP[mini(chain, SKIRTS - chain)]
		var hang := clampf(asin(clampf(down.dot(out), -1.0, 1.0)), -0.12, 0.35)
		var root := _offset(rig, "Skirt%da" % chain)
		var turned := 0.0
		for link in 3:
			var name := "Skirt%d%s" % [chain, "abc"[link]]
			var open := _clear(legs, root, out, gap, SKIRT_HALF_WIDTH, hang, 0.24, SKIRT_MOST)
			pose[name] = Quaternion(axis, open - turned)
			turned = open
			if link < 2:
				root += Quaternion(axis, open) * _offset(rig, "Skirt%d%s" % [chain, "bc"[link]])
				skirt.append(Vector4(root.x, root.y, root.z, gap + 0.045))
	# The cloak lies on the back, on the skirt and on the legs, all seen from the chest.
	var to_chest := (pose["Spine"] * pose["Chest"]).inverse()
	var body: Array[Vector4] = [Vector4(0.0, 0.0, 0.0, 0.135), Vector4(0.0, 0.1, 0.0, 0.125), Vector4(0.0, -0.1, 0.0, 0.135)]
	body.append_array(legs)
	body.append_array(skirt)
	for index in body.size():
		var ball := body[index]
		var place := to_chest * (Vector3(ball.x, ball.y, ball.z) - _offset(rig, "Spine")) - pose["Chest"].inverse() * _offset(rig, "Chest")
		body[index] = Vector4(place.x, place.y, place.z, ball.w)
	var falling := ((pose["Pelvis"] * to_chest.inverse()).inverse() * Vector3.DOWN)
	var hanging := clampf(atan2(-falling.z, maxf(-falling.y, 0.2)), -0.3, 0.4)
	for chain in 3:
		var root := _offset(rig, "Cloak%da" % chain)
		var turned := 0.0
		for link in 4:
			var open := _clear(body, root, Vector3.FORWARD, 0.025, 0.09 if chain == 1 else 0.16, hanging, 0.3, 1.2)
			pose["Cloak%d%s" % [chain, "abcd"[link]]] = Quaternion(Vector3.RIGHT, open - turned)
			turned = open
			if link < 3:
				root += Quaternion(Vector3.RIGHT, open) * _offset(rig, "Cloak%d%s" % [chain, "bcd"[link]])

## The least angle from the vertical at which a strip of cloth hanging from a place has every ball behind it.
static func _clear(balls: Array[Vector4], root: Vector3, out: Vector3, gap: float, half_width: float,
		hang: float, length: float, most: float) -> float:
	var open := hang
	for ball in balls:
		var place := Vector3(ball.x, ball.y, ball.z) - root
		var ahead := place.dot(out)
		var aside := maxf(0.0, absf(place.dot(Vector3(out.z, 0.0, -out.x))) - half_width)
		if aside >= ball.w:
			continue
		var far := Vector2(ahead, place.y).length()
		var bulge := sqrt(ball.w * ball.w - aside * aside) - gap
		var toward := atan2(ahead, -place.y)
		var needed := toward + asin(clampf(bulge / maxf(far, 0.001), -1.0, 1.0))
		# What is past the end, right above the cloth or beside it does not touch it.
		var free := maxf(smoothstep(length, length + 0.14, far), smoothstep(2.1, 2.8, absf(toward)))
		free = maxf(free, smoothstep(0.5, 1.0, aside / ball.w))
		open = maxf(open, lerpf(needed, hang, free))
	return minf(open, most)

static func _turned(degrees: Vector3) -> Quaternion:
	return Quaternion.from_euler(degrees * PI / 180.0)
