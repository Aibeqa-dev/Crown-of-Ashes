extends RefCounted
## Builds the front crawl and the treading clip from hand paths, so both arms bend like real ones.
## Bones have no rest rotation: x is sideways, y points to the head and z to the chest side.
## A swimmer lies face down, so z points to the bottom and -z out of the water.

const LIBRARY := &"water"
const SWIM := &"water/Swim"
const TREAD := &"water/Tread"
const SWIM_SECONDS := 1.12
const TREAD_SECONDS := 1.7
const SAMPLES := 28
const ROLL := 27.0
const KICKS := 3.0
# Moment in the cycle, hand relative to the shoulder (outward, to the head, down) and elbow direction.
const CRAWL := [
	[0.00, Vector3(-0.03, 0.49, -0.03), Vector3(1.0, 0.0, -0.5)],
	[0.12, Vector3(-0.01, 0.52, 0.08), Vector3(1.0, 0.0, -0.4)],
	[0.26, Vector3(0.06, 0.35, 0.33), Vector3(1.0, 0.4, -0.3)],
	[0.40, Vector3(-0.03, 0.00, 0.42), Vector3(1.0, 0.2, -0.2)],
	[0.53, Vector3(0.05, -0.34, 0.27), Vector3(1.0, 0.0, -0.4)],
	[0.63, Vector3(0.12, -0.46, 0.02), Vector3(0.8, 0.0, -1.0)],
	[0.75, Vector3(0.25, -0.20, -0.17), Vector3(0.5, -0.1, -1.0)],
	[0.88, Vector3(0.18, 0.24, -0.17), Vector3(0.6, 0.0, -1.0)],
]
# Upright: the hands press the water outward and back in, just under the surface.
const SCULL := [
	[0.00, Vector3(0.10, -0.20, 0.38), Vector3(1.0, -0.5, -0.4)],
	[0.25, Vector3(0.29, -0.15, 0.34), Vector3(0.7, -0.8, -0.5)],
	[0.50, Vector3(0.41, -0.19, 0.18), Vector3(0.4, -1.0, -0.5)],
	[0.75, Vector3(0.27, -0.25, 0.33), Vector3(0.8, -0.8, -0.4)],
]

# The clips depend only on the rig, and all people share one.
static var _libraries := {}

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
		library.add_animation(&"Swim", _clip(path, rig, SWIM_SECONDS, _crawl_pose))
		library.add_animation(&"Tread", _clip(path, rig, TREAD_SECONDS, _tread_pose))
		_libraries[path] = library
	player.add_animation_library(LIBRARY, _libraries[path])

static func _clip(path: NodePath, rig: Skeleton3D, seconds: float, pose: Callable) -> Animation:
	var clip := Animation.new()
	clip.length = seconds
	clip.loop_mode = Animation.LOOP_LINEAR
	var tracks: Dictionary[String, int] = {}
	for step in SAMPLES + 1:
		var bones: Dictionary = pose.call(rig, float(step % SAMPLES) / SAMPLES)
		for bone: String in bones:
			if not tracks.has(bone):
				tracks[bone] = clip.add_track(Animation.TYPE_ROTATION_3D)
				clip.track_set_path(tracks[bone], NodePath("%s:%s" % [path, bone]))
			clip.rotation_track_insert_key(tracks[bone], seconds * step / SAMPLES, bones[bone])
	return clip

static func _crawl_pose(rig: Skeleton3D, phase: float) -> Dictionary:
	# The body rolls toward the arm that pulls, which lifts the other shoulder out of the water.
	var roll := -ROLL * cos(TAU * (phase - 0.78))
	var hips := roll * 0.4
	# One breath per cycle, under the recovering arm. Otherwise the face looks ahead.
	var breath := pow(maxf(0.0, cos(TAU * (phase - 0.74))), 2.0)
	var pose := {
		"Pelvis": _euler(0.0, hips, 0.0),
		"Chest": _euler(-5.0, roll - hips, 0.0),
		"Head": _euler(0.0, -roll - breath * 62.0, 0.0) * _euler(lerpf(-34.0, -14.0, breath), 0.0, 0.0),
	}
	_arm(pose, rig, "R", CRAWL, phase)
	_arm(pose, rig, "L", CRAWL, phase + 0.5)
	for side: String in ["R", "L"]:
		var beat := TAU * (phase * KICKS + (0.0 if side == "R" else 0.5))
		# The knee follows the hip a little later, so the kick runs down the leg like a whip.
		pose["Thigh" + side] = _euler(3.0 - 13.0 * sin(beat), -hips * 0.5, 0.0)
		pose["Shin" + side] = _euler(15.0 + 14.0 * sin(beat + 1.1), 0.0, 0.0)
		pose["Foot" + side] = _euler(52.0 + 12.0 * sin(beat + 2.0), 0.0, 0.0)
	return pose

static func _tread_pose(rig: Skeleton3D, phase: float) -> Dictionary:
	var sway := sin(TAU * phase)
	var pose := {
		"Pelvis": _euler(0.0, 0.0, 0.0),
		"Chest": _euler(2.0, 4.0 * sway, 0.0),
		"Head": _euler(-14.0, -4.0 * sway, 0.0),
	}
	_arm(pose, rig, "R", SCULL, phase)
	_arm(pose, rig, "L", SCULL, phase + 0.08)
	for side: String in ["R", "L"]:
		var out := 1.0 if side == "L" else -1.0
		var beat := TAU * (phase + (0.0 if side == "R" else 0.5))
		pose["Thigh" + side] = _euler(-34.0 + 16.0 * sin(beat), 0.0, out * (13.0 + 8.0 * cos(beat)))
		pose["Shin" + side] = _euler(48.0 + 26.0 * sin(beat + 1.2), 0.0, 0.0)
		pose["Foot" + side] = _euler(28.0, 0.0, 0.0)
	return pose

static func _arm(pose: Dictionary, rig: Skeleton3D, side: String, path: Array, phase: float) -> void:
	var shoulder := rig.get_bone_global_rest(rig.find_bone("Arm" + side)).origin
	var elbow := rig.get_bone_global_rest(rig.find_bone("Fore" + side)).origin
	var palm := rig.get_bone_global_rest(rig.find_bone("Palm" + side)).origin
	var upper := elbow - shoulder
	var lower := palm - elbow
	var mirror := Vector3(signf(shoulder.x), 1.0, 1.0)
	var spot := _along(path, phase)
	var hand: Vector3 = spot[0] * mirror
	var pole: Vector3 = spot[1] * mirror
	var reach := clampf(hand.length(), absf(upper.length() - lower.length()) + 0.02, (upper.length() + lower.length()) * 0.985)
	var ahead := hand.normalized()
	pole = (pole - ahead * pole.dot(ahead)).normalized()
	var along := (reach * reach + upper.length_squared() - lower.length_squared()) / (2.0 * reach)
	var bend := ahead * along + pole * sqrt(maxf(0.0, upper.length_squared() - along * along))
	var hinge := bend.cross(ahead * reach - bend).normalized()
	var rest_hinge := upper.cross(lower).normalized()
	var turn := _frame(bend, hinge) * _frame(upper, rest_hinge).inverse()
	var fold := _frame(ahead * reach - bend, hinge) * _frame(lower, rest_hinge).inverse()
	pose["Arm" + side] = turn.get_rotation_quaternion()
	pose["Fore" + side] = (turn.inverse() * fold).get_rotation_quaternion()

static func _frame(direction: Vector3, hinge: Vector3) -> Basis:
	var y := direction.normalized()
	return Basis(hinge.cross(y).normalized() * -1.0, y, hinge).orthonormalized()

# A smooth closed curve through the listed moments.
static func _along(path: Array, phase: float) -> Array[Vector3]:
	phase = fposmod(phase, 1.0)
	var count := path.size()
	var index := count - 1
	while float(path[index][0]) > phase:
		index -= 1
	var start: float = path[index][0]
	var finish: float = path[(index + 1) % count][0] + (1.0 if index == count - 1 else 0.0)
	var share := (phase - start) / (finish - start)
	var result: Array[Vector3] = []
	for part in [1, 2]:
		var a: Vector3 = path[index][part]
		result.append(a.cubic_interpolate(path[(index + 1) % count][part],
			path[posmod(index - 1, count)][part], path[(index + 2) % count][part], share))
	return result

static func _euler(x: float, y: float, z: float) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z)))
