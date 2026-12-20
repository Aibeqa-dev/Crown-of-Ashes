extends RefCounted

const LIBRARY := &"water"
const SWIM := &"water/Swim"
const TREAD := &"water/Tread"

static func install(model: Node3D, player: AnimationPlayer) -> void:
	if player == null or player.has_animation_library(LIBRARY):
		return
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var animation_root := player.get_node_or_null(player.root_node)
	if rigs.is_empty() or animation_root == null:
		return
	var rig: Skeleton3D = rigs[0]
	var path := animation_root.get_path_to(rig)
	var library := AnimationLibrary.new()
	library.add_animation(&"Swim", _stroke(path))
	library.add_animation(&"Tread", _tread(path))
	player.add_animation_library(LIBRARY, library)

static func _stroke(path: NodePath) -> Animation:
	var clip := Animation.new()
	clip.length = 0.92
	clip.loop_mode = Animation.LOOP_LINEAR
	_pair(clip, path, "Arm", [Vector3(-146, 0, 8), Vector3(-93, -11, 27),
		Vector3(-18, -8, 37), Vector3(-77, 13, 36)], 2)
	_pair(clip, path, "Fore", [Vector3(-18, 0, 1), Vector3(-36, 4, 7),
		Vector3(-20, 4, 9), Vector3(-81, 0, 9)], 2)
	_pair(clip, path, "Thigh", [Vector3(-16, 0, 5), Vector3(11, 0, 5),
		Vector3(16, 0, 5), Vector3(-11, 0, 5)], 2)
	_pair(clip, path, "Shin", [Vector3(9, 0, 0), Vector3(28, 0, 0),
		Vector3(13, 0, 0), Vector3(7, 0, 0)], 2)
	_rotations(clip, path, "Chest", [Vector3(0, -9, 2), Vector3.ZERO, Vector3(0, 9, -2), Vector3.ZERO])
	_rotations(clip, path, "Head", [Vector3(-25, 3, 0), Vector3(-27, 0, 0),
		Vector3(-25, -3, 0), Vector3(-27, 0, 0)])
	return clip

static func _tread(path: NodePath) -> Animation:
	var clip := Animation.new()
	clip.length = 1.24
	clip.loop_mode = Animation.LOOP_LINEAR
	_pair(clip, path, "Arm", [Vector3(-42, 6, 62), Vector3(-30, 4, 71),
		Vector3(-29, -13, 51), Vector3(-48, -11, 52)], 2)
	_pair(clip, path, "Fore", [Vector3(-66, 0, 7), Vector3(-37, 0, 7),
		Vector3(-58, 0, 5), Vector3(-84, 0, 5)], 2)
	_pair(clip, path, "Thigh", [Vector3(-20, 0, 14), Vector3(2, 0, 12),
		Vector3(14, 0, 9), Vector3(-6, 0, 10)], 2)
	_pair(clip, path, "Shin", [Vector3(24, 0, 0), Vector3(31, 0, 0),
		Vector3(17, 0, 0), Vector3(11, 0, 0)], 2)
	_rotations(clip, path, "Chest", [Vector3(0, 3, 1), Vector3.ZERO, Vector3(0, -3, -1), Vector3.ZERO])
	_rotations(clip, path, "Head", [Vector3(-12, 0, 0)])
	return clip

static func _pair(clip: Animation, path: NodePath, bone: String, poses: Array, phase: int) -> void:
	_rotations(clip, path, bone + "R", poses)
	_rotations(clip, path, bone + "L", poses, phase, -1.0)

static func _rotations(clip: Animation, path: NodePath, bone: String, poses: Array, phase := 0, mirror := 1.0) -> void:
	var track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track, NodePath("%s:%s" % [path, bone]))
	for step in range(poses.size() + 1):
		var angles: Vector3 = poses[(step + phase) % poses.size()]
		var radians := Vector3(deg_to_rad(angles.x), deg_to_rad(angles.y * mirror), deg_to_rad(angles.z * mirror))
		clip.rotation_track_insert_key(track, clip.length * float(step) / poses.size(), Quaternion.from_euler(radians))
