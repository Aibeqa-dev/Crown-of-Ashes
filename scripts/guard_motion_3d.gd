extends RefCounted
## Builds the clip of a hero who walks with a raised guard: the legs of the walk and the arms of the block.

const AssetMotion = preload("res://scripts/asset_motion_3d.gd")

const LIBRARY := &"guard"
const WALK := &"guard/Walk"
const ARMS := ["ClavL", "ArmL", "ForeL", "PalmL", "ClavR", "ArmR", "ForeR", "PalmR"]
const SAMPLES := 40

static var _libraries: Dictionary[NodePath, AnimationLibrary] = {}

static func install(model: Node3D, player: AnimationPlayer) -> void:
	if player.has_animation(&"Walk") and player.has_animation(&"Block"):
		AssetMotion.add_computed(model, player, LIBRARY, _libraries,
			_library.bind(player.get_animation(&"Walk"), player.get_animation(&"Block")))

static func _library(_path: NodePath, _rig: Skeleton3D, walk: Animation, block: Animation) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	library.add_animation(&"Walk", with_arms(walk, block, false))
	return library

## A copy of a walk with the arms of another clip: as they are at its start, or moving once through it in every walk.
static func with_arms(walk: Animation, source: Animation, moving: bool) -> Animation:
	var clip := walk.duplicate(true) as Animation
	clip.loop_mode = Animation.LOOP_LINEAR
	for bone: String in ARMS:
		var held := arm_track(source, bone)
		if held < 0:
			continue
		var old := arm_track(clip, bone)
		if old >= 0:
			clip.remove_track(old)
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, source.track_get_path(held))
		for step in (SAMPLES + 1 if moving else 1):
			var share := float(step) / SAMPLES
			clip.rotation_track_insert_key(track, clip.length * share, source.rotation_track_interpolate(held, source.length * share))
	return clip

static func arm_track(clip: Animation, bone: String) -> int:
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D \
				and String(clip.track_get_path(track).get_concatenated_subnames()) == bone:
			return track
	return -1
