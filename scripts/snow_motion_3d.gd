extends RefCounted
## Builds the clips of a person in deep snow: wading, falling, crawling, resting and getting up.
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
const WADE_SECONDS := 0.88
const CRAWL_SECONDS := 1.20
const REST_SECONDS := 3.6
const SAMPLES := 40
# World units in one unit of the rig.
const RIG_SCALE := 0.90 / 1.619
# Moments of the fall when the knees and the chest hit the snow.
const KNEES_DOWN := 0.30
const LANDING := 0.60
const STAND_UP := 0.80
const ANKLE := 0.121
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
	for step in SAMPLES + 1:
		var at := seconds * step / SAMPLES
		# Loops are described by their phase, single moves by seconds.
		var places: Dictionary = pose.call(float(step % SAMPLES) / SAMPLES if loop else at)
		var bones := _bend(rig, places)
		clip.position_track_insert_key(0, at, places.hips - Vector3.UP * hip_height)
		for bone in rig.get_bone_count():
			clip.rotation_track_insert_key(bone + 1, at, bones.get(rig.get_bone_name(bone), Quaternion.IDENTITY))
	return clip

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
			foot.y += 0.075 * (1.0 - smoothstep(0.0, 0.3, share)) + 0.36 * pow(sin(PI * clampf(share, 0.0, 1.0)), 0.8)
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
		"turn": Vector3(80.0 + 3.0 * cos(beat - 0.6), 0.0, 0.0),
		# Along a lying spine y rolls the body and z bends it sideways.
		"hipsway": Vector3(0.0, 9.0 * lean, 10.0 * bend),
		"spine": Vector3(8.0, -5.0 * lean, -10.0 * bend),
		"chest": Vector3(-6.0 - 4.0 * cos(beat - 1.2), -10.0 * lean, -10.0 * bend),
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
			hand.z = lerpf(0.83, 0.83 - reach, pull / STANCE)
			hand.y -= 0.03 * sin(PI * pull / STANCE)
		else:
			var share := (pull - STANCE) / (1.0 - STANCE)
			hand.z = lerpf(0.83 - reach, 0.83, smoothstep(0.0, 0.95, share))
			hand.y += 0.17 * sin(PI * pow(share, 0.8))
			hand.x += out * 0.12 * sin(PI * share)
		places["hand" + side] = hand
		places["elbow" + side] = Vector3(out, 0.25, -0.5)
		# The knee carries the hips. The shin and the foot drag behind it.
		var push := fposmod(phase + (0.0 if side == "L" else 0.5) - 0.06, 1.0)
		var knee := Vector3(out * 0.15, 0.07, 0.0)
		var lift := 0.0
		if push < STANCE:
			knee.z = lerpf(0.13, 0.13 - reach, push / STANCE)
		else:
			var share := (push - STANCE) / (1.0 - STANCE)
			knee.z = lerpf(0.13 - reach, 0.13, smoothstep(0.0, 1.0, share))
			lift = sin(PI * share)
			knee.y += 0.07 * lift
			knee.x += out * 0.13 * lift
		places["foot" + side] = knee + Vector3(-out * 0.02, 0.02 + 0.05 * lift, -0.35)
		places["knee" + side] = Vector3(out * (0.25 + 0.5 * lift), -1.0, 0.55)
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
			"hips": Vector3(0.0, 0.39, -0.10), "turn": Vector3(62, 0, 0), "hipsway": Vector3.ZERO,
			"spine": Vector3(4, 0, 0), "chest": Vector3(-6, 0, 0), "head": Vector3(-34, 0, 0),
			"handL": Vector3(0.24, 0.05, 0.60), "handR": Vector3(-0.24, 0.05, 0.62),
			"elbowL": Vector3(1, 0.2, -0.6), "elbowR": Vector3(-1, 0.2, -0.6),
			"footL": Vector3(0.18, 0.16, -0.24), "footR": Vector3(-0.14, 0.09, -0.42),
			"kneeL": Vector3(0.5, 0.2, 1), "kneeR": Vector3(-0.15, -0.7, 1), "soleL": Vector3(60, 6, 0), "soleR": Vector3(100, 0, 0),
		}],
		[0.46, {
			"hips": Vector3(-0.01, 0.46, -0.06), "turn": Vector3(40, 0, -3), "spine": Vector3(14, 0, 0), "chest": Vector3(6, -4, 0),
			"head": Vector3(-30, 0, 0),
			"handL": Vector3(0.25, 0.50, 0.40), "handR": Vector3(-0.27, 0.12, 0.44),
			"footL": Vector3(0.14, ANKLE, 0.16), "footR": Vector3(-0.13, 0.12, -0.40),
			"kneeL": Vector3(0.25, 0, 1), "kneeR": Vector3(-0.1, -0.3, 1), "soleL": Vector3(0, 6, 0), "soleR": Vector3(78, 0, 0),
		}],
		[0.68, {
			"hips": Vector3(0.02, 0.60, 0.05), "turn": Vector3(32, 0, 0), "spine": Vector3(16, 0, 0), "chest": Vector3(8, 2, 0),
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
		_reach(pose, rig, ["Arm" + side, "Fore" + side, "Palm" + side], chest, shoulder,
			places["hand" + side], places["elbow" + side], Vector3.ZERO)
		var hip := hips + pelvis * _offset(rig, "Thigh" + side)
		var shin := _reach(pose, rig, ["Thigh" + side, "Shin" + side, "Foot" + side], pelvis, hip,
			places["foot" + side], places["knee" + side], Vector3.RIGHT)
		pose["Foot" + side] = shin.inverse() * _turned(places["sole" + side])
	_drape(pose, clampf(cos(deg_to_rad(places.turn.x)), 0.0, 1.0))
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

# Skirts follow the legs under them. On a lying person the cloak keeps to the back.
static func _drape(pose: Dictionary[String, Quaternion], upright: float) -> void:
	var rest := Quaternion.IDENTITY
	var left := pose["ThighL"]
	var right := pose["ThighR"]
	var hem := lerpf(0.35, 1.0, upright)
	pose["Skirt0a"] = rest.slerp(left.slerp(right, 0.5), 0.85)
	for side: Array in [[left, 1, 2, 3], [right, 7, 6, 5]]:
		pose["Skirt%da" % side[1]] = rest.slerp(side[0], 0.85)
		pose["Skirt%da" % side[2]] = rest.slerp(side[0], 0.65 * hem)
		pose["Skirt%da" % side[3]] = rest.slerp(side[0], 0.35 * hem * hem)
	# The back of the skirt is pressed to the legs, or it would stick out through the cloak.
	for chain in [3, 4, 5]:
		pose["Skirt%da" % chain] = _turned(Vector3(-15.0 * (1.0 - upright), 0.0, 0.0)) * pose.get("Skirt%da" % chain, rest)
	var raised := (pose["Spine"] * pose["Chest"]).inverse()
	for chain in 3:
		pose["Cloak%da" % chain] = rest.slerp(raised, 0.3 * (1.0 - upright))
		# It sags over the hips instead of standing out like a board.
		for link in ["b", "c", "d"]:
			pose["Cloak%d%s" % [chain, link]] = _turned(Vector3(-5.5 * (1.0 - upright), 0.0, 0.0))

static func _turned(degrees: Vector3) -> Quaternion:
	return Quaternion.from_euler(degrees * PI / 180.0)
