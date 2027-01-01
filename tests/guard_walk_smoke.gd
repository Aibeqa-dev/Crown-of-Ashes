extends "res://tests/world_physics_smoke.gd"
## A hero who holds a block walks with the legs and keeps the arms up, also backwards and with low graphics.

const GuardMotion = preload("res://scripts/guard_motion_3d.gd")

func _run() -> void:
	for quality: String in ["high", "low"]:
		await _open()
		view.set_display_preferences(quality, false, "E")
		_check_guard(quality)
	if _passed:
		print("GUARD_WALK_OK stands, walks ahead and backwards with the block, and lowers it")
	quit(0 if _passed else 1)

func _check_guard(quality: String) -> void:
	var hero: Dictionary = frame.players.rival
	hero.block = true
	hero.facing_x = 1.0
	hero.facing_y = 0.0
	_sync()
	_advance(0.4)
	var entity: Dictionary = view._entities["players:rival"]
	var animation: AnimationPlayer = entity.animation
	_check(animation.current_animation == &"Block", quality + ": stands in the block, not in " + animation.current_animation)
	_go(hero, 0.2)
	_check(animation.current_animation == GuardMotion.WALK, quality + ": walks with the block, not in " + animation.current_animation)
	_check(animation.speed_scale > 0.0, quality + ": steps ahead")
	_check_clip(animation)
	_go(hero, -0.2)
	_check(animation.current_animation == GuardMotion.WALK and animation.speed_scale < 0.0, quality + ": steps back when he backs away")
	hero.block = false
	_go(hero, 0.2)
	_check(animation.current_animation in [&"Walk", &"Run"], quality + ": lowers the arms, not in " + animation.current_animation)

func _go(hero: Dictionary, step: float) -> void:
	for _index in 10:
		hero.x += step
		_sync()
		_advance(0.15)

func _check_clip(animation: AnimationPlayer) -> void:
	var clip := animation.get_animation(GuardMotion.WALK)
	var walk := animation.get_animation(&"Walk")
	var block := animation.get_animation(&"Block")
	_check(is_equal_approx(clip.length, walk.length) and clip.get_track_count() == walk.get_track_count(), "the clip lasts one walk")
	for bone: String in GuardMotion.ARMS + ["ThighL", "ThighR", "ShinL", "ShinR"]:
		var source := block if bone in GuardMotion.ARMS else walk
		for share: float in [0.0, 0.3, 0.7]:
			var at := clip.length * share
			var wanted := source.rotation_track_interpolate(GuardMotion.arm_track(source, bone), 0.0 if source == block else at)
			var got := clip.rotation_track_interpolate(GuardMotion.arm_track(clip, bone), at)
			_check(absf(wanted.dot(got)) > 0.9999, bone + " moves as it should")
	var chest := _chest(block, 0.0)
	for share: float in [0.0, 0.3, 0.7]:
		_check(chest.angle_to(_chest(clip, clip.length * share)) < 0.03, "the chest faces the enemy as in the block")
	for bone: String in ["ArmL", "ArmR"]:
		var turn := block.rotation_track_interpolate(GuardMotion.arm_track(block, bone), 0.0)
		_check(turn.angle_to(Quaternion.IDENTITY) < deg_to_rad(120.0), bone + " is not twisted in the shoulder")

func _chest(clip: Animation, at: float) -> Quaternion:
	var turn := Quaternion.IDENTITY
	for bone: String in ["Pelvis", "Spine", "Chest"]:
		turn *= clip.rotation_track_interpolate(GuardMotion.arm_track(clip, bone), at)
	return turn
