extends "res://tests/world_physics_smoke.gd"
## What the player sees of the new raiders: bodies, the shield on the arm, the drawn bow, the torch, and arrows and torches in the air.

const Warriors = preload("res://scripts/raid_warriors.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")

func _run() -> void:
	await _open()
	for kind: String in Warriors.KINDS:
		_check_body(kind)
	await _open()
	await _check_block()
	await _open()
	_check_aim("bowman", &"Shoot")
	_check_aim("arsonist", &"Attack")
	await _open()
	_check_missiles()
	await _open()
	_check_reduced()
	if _passed:
		print("RAID_WARRIORS_VIEW_OK bodies, names, shield, aim, arrows, torches and reduced motion")
	quit(0 if _passed else 1)

func _arrive(kind: String) -> Dictionary:
	frame.bandits[kind] = {"x": 3.0, "y": 0.0, "health": 80.0, "max_health": 80.0, "held_item": Warriors.KINDS[kind].weapon, "variant": kind,
		"facing_x": -1.0, "facing_y": 0.0, "swing_until": 0.0, "state": "advance"}
	_sync()
	_advance(0.1)
	return view._entities["bandits:" + kind]

func _check_body(kind: String) -> void:
	var entity := _arrive(kind)
	_check(entity.nameplate.text == Warriors.text(kind, "", "ru"), kind + " has a name")
	var held := Avatar.held_node(entity.visual)
	_check(held != null and held.shown == Warriors.KINDS[kind].weapon, kind + " holds a weapon")
	_check(is_instance_valid(held._guard) == (kind == "shieldman"), kind + ": only the shieldman has a shield")
	if kind == "arsonist":
		_check(held._model.find_child("Flame", true, false) != null, "the torch burns")
		frame.bandits[kind].held_item = Warriors.KNIFE
		_sync()
		_advance(0.1)
		_check(held.shown == Warriors.KNIFE, "after the throw he takes a knife")
	frame.bandits.erase(kind)
	_sync()

func _check_block() -> void:
	var entity := _arrive("shieldman")
	_advance(0.3)
	_check(entity.animation.current_animation == &"Block", "he waits behind the shield")
	var held := Avatar.held_node(entity.visual)
	held._process(1.0)
	var face: Vector3 = (held._hands.L.transform * held._guard.transform).basis.z
	_check(face.normalized().z > 0.95, "the face of the shield looks ahead: %s" % face)
	for _index in 8:
		frame.bandits.shieldman.x += 0.2
		_sync()
		_advance(0.13)
		await process_frame
	_check(entity.animation.current_animation in [&"Walk", &"Run"] and entity.body_motion.guarding and entity.body_motion._guard_pose.size() == 4, "he carries the shield before him while walking")
	entity.body_motion._process_modification_with_delta(0.2)
	_check(entity.body_motion._guard > 0.5, "his arm takes the pose of a block")
	frame.bandits.shieldman.health = 78.0
	frame.bandits.shieldman.blocked = true
	_sync()
	_check(entity.animation.current_animation != &"Hit", "a blocked blow does not make him flinch")
	frame.bandits.shieldman.health = 50.0
	frame.bandits.shieldman.erase("blocked")
	_sync()
	_check(entity.animation.current_animation == &"Hit", "a blow in the back does")

func _check_aim(kind: String, clip: StringName) -> void:
	var entity := _arrive(kind)
	frame.bandits[kind].aim = 1.0
	_sync()
	var animation: AnimationPlayer = entity.animation
	_play(animation, 0.5)
	var half := animation.current_animation_position
	_check(animation.current_animation == clip and half > 0.05 and half < 0.4, "%s prepares: %.2f" % [kind, half])
	frame.bandits[kind].erase("aim")
	frame.bandits[kind].swing_until = frame.game_time + 0.38
	_sync()
	_play(animation, 0.1)
	_check(animation.current_animation == clip and animation.current_animation_position > half, kind + " finishes the same movement")
	_check(_children(Arrow).is_empty(), "the arrow is shown once, by the clock of the server")

func _play(animation: AnimationPlayer, seconds: float) -> void:
	_advance(seconds)
	animation.advance(seconds)

func _check_missiles() -> void:
	frame.raid = {"missiles": [
		{"id": "a", "kind": "arrow", "from": [6.0, 0.0], "to": [2.0, 3.0], "at": frame.game_time + 1.0, "flight": 1.0, "high": true},
		{"id": "t", "kind": "torch", "from": [6.0, 2.0], "to": [2.0, 5.0], "at": frame.game_time + 1.0, "flight": 1.0, "target": "b1"}]}
	_sync()
	var missiles: Node3D = view._missiles
	_check(missiles.count() == 2, "an arrow and a torch fly")
	missiles._process(0.34)
	var arrow: Node3D = missiles._flying.a.node
	_check(arrow.position.y > 2.0 and absf(arrow.position.x - 4.0) < 0.2, "the arrow passes above the fence: %.2f" % arrow.position.y)
	frame.raid = {}
	_sync()
	_check(missiles.count() == 0 and missiles._stuck.size() == 1, "the arrow stays in the ground")
	missiles._process(3.0)
	_check(missiles._stuck.is_empty() and arrow.is_queued_for_deletion(), "and disappears")

func _check_reduced() -> void:
	view.set_display_preferences("low", true, "E")
	_arrive("bowman")
	frame.bandits.bowman.aim = 1.0
	_sync()
	_advance(0.2)
	frame.bandits.erase("bowman")
	_sync()
	_check(not view._entities.has("bandits:bowman"), "with reduced motion the raider just disappears")
