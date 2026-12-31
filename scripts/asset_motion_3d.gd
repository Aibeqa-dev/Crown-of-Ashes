extends RefCounted

const STATIC_PATH := "res://art/models/%s.glb"
const MOTION_PATH := "res://art/motion_models/%s.glb"
const LOCAL_LIBRARIES := &"local_motion_libraries"

static var _shared_libraries := {}

static func model_path(id: String, animated := false) -> String:
	var path := MOTION_PATH % id
	if animated and ResourceLoader.exists(path, "PackedScene"):
		return path
	return STATIC_PATH % id

static func player_for(model: Node3D) -> AnimationPlayer:
	if not is_instance_valid(model):
		return null
	var players := model.find_children("*", "AnimationPlayer", true, false)
	return players[0] as AnimationPlayer if not players.is_empty() else null

static func play(player: AnimationPlayer, clip: StringName, loop := false, blend := 0.08, speed := 1.0, restart := false) -> bool:
	if not is_instance_valid(player) or not player.has_animation(clip):
		return false
	var mode := Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if player.get_animation(clip).loop_mode != mode:
		set_local_loop_mode(player, clip, mode)
	if not restart and player.is_playing() and player.current_animation == clip:
		return true
	player.play(clip, blend, speed)
	if restart:
		player.seek(0.0, true)
	else:
		player.advance(0.0)
	return true

static func set_local_loop_mode(player: AnimationPlayer, clip: StringName, mode: Animation.LoopMode) -> void:
	var parts := str(clip).split("/", false, 1)
	var name := StringName(parts[0]) if parts.size() == 2 else &""
	var entry := StringName(parts[-1])
	local_library(player, name).get_animation(entry).loop_mode = mode

static func local_library(player: AnimationPlayer, name: StringName) -> AnimationLibrary:
	var library := player.get_animation_library(name)
	var local_libraries: Dictionary = player.get_meta(LOCAL_LIBRARIES, {})
	# Imported scenes share their libraries. Change only this player's copy.
	if not local_libraries.has(name):
		library = _copy_of(library)
		_adopt(player, name, library, local_libraries)
	return library

## People repeat the same clips, so they share one copy of them and nobody copies all the clips on arrival.
## A clip that some play once and others play in a loop must be among the `own` ones.
static func share_library(player: AnimationPlayer, name: StringName, own: Array) -> void:
	var local_libraries: Dictionary = player.get_meta(LOCAL_LIBRARIES, {})
	if local_libraries.has(name):
		return
	var library := player.get_animation_library(name)
	if not _shared_libraries.has(library):
		_shared_libraries[library] = _copy_of(library)
	var shared: AnimationLibrary = _shared_libraries[library]
	var local := AnimationLibrary.new()
	for clip: StringName in shared.get_animation_list():
		var animation := shared.get_animation(clip)
		local.add_animation(clip, animation.duplicate() if clip in own else animation)
	_adopt(player, name, local, local_libraries)

static func _copy_of(library: AnimationLibrary) -> AnimationLibrary:
	var copy := AnimationLibrary.new()
	for clip: StringName in library.get_animation_list():
		copy.add_animation(clip, library.get_animation(clip).duplicate())
	return copy

static func _adopt(player: AnimationPlayer, name: StringName, library: AnimationLibrary, local_libraries: Dictionary) -> void:
	player.remove_animation_library(name)
	player.add_animation_library(name, library)
	local_libraries[name] = true
	player.set_meta(LOCAL_LIBRARIES, local_libraries)

## Gives a person clips that are computed from the bones. They depend only on the rig, so all people share what `made` keeps.
static func add_computed(model: Node3D, player: AnimationPlayer, name: StringName, made: Dictionary, compute: Callable) -> void:
	if player == null or player.has_animation_library(name):
		return
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var animation_root := player.get_node_or_null(player.root_node)
	if rigs.is_empty() or animation_root == null:
		return
	var path := animation_root.get_path_to(rigs[0])
	if not made.has(path):
		made[path] = compute.call(path, rigs[0])
	player.add_animation_library(name, made[path])
