extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: the guest crouches with Ctrl, sneaks, strikes and stands up.
## godot --path . --fixed-fps 30 -s tests/crouch_view.gd -- --port=24751 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)


var _hips_standing := 0.0
var _low := {}

func _run() -> void:
	if not await _start("Тихо", "crouch-view", 24751):
		_finish()
		return
	var middle := _meet(3.0)
	# Both games read the same keyboard, so only the guest listens to it.
	for action: String in host.client.settings.values.keys:
		host.client.settings.values.keys[action] = KEY_NONE
	await _pass(40)
	await _shoot("0-ryadom")

	for game in [host, guest]:
		_watch(game.client.view._entities["players:" + guest.client.own_id])
	await _pass(5)
	_hips_standing = _hips(host.client.view._entities["players:" + guest.client.own_id])
	var id: String = guest.client.own_id
	var key := "players:" + id
	_press(KEY_CTRL, true)
	await _until(func() -> bool: return bool(host.client.frame.players[id].get("crouch", false)), "Ctrl reaches the friend's game")
	await _pass(25)
	for game in [host, guest]:
		var seen: Dictionary = game.client.view._entities[key]
		_check(seen.crouch and seen.crouch_pose.depth() == 1.0, "both games show a squat")
		_check(_hips(seen) < 0.7 * _hips_standing, "with the hips low: %.2f of %.2f" % [_hips(seen), _hips_standing])
	await _shoot("1-sidit")
	_press(KEY_D, true)
	var start := Sim.position(sim.data.players[id])
	await _pass(12)
	for step in 4:
		await _pass(4)
		await _shoot("2-kradyotsya-%d" % step)
	var pace := Sim.position(sim.data.players[id]).distance_to(start) / (28.0 / 30.0)
	_check(pace > 0.8 and pace < 1.9, "sneaks slowly: %.2f" % pace)
	_check(guest.client.view._entities[key].animation.current_animation == &"Walk", "with a walking clip")
	_check(guest.client.prediction.position.distance_to(Sim.position(sim.data.players[id])) < 0.4, "and the guest predicts the way")
	_press(KEY_D, false)
	await _pass(15)
	guest.client.primary()
	await _pass(8)
	await _shoot("3-udar")
	_press(KEY_CTRL, false)
	await _until(func() -> bool: return not host.client.frame.players[id].crouch, "the key is released")
	await _pass(25)
	_check(host.client.view._entities[key].crouch_pose.depth() == 0.0 and _hips(host.client.view._entities[key]) > 0.95 * _hips_standing, "the hero stands again")
	await _shoot("4-vstal")
	for game in [host, guest]:
		game.client.view._reduced_motion = true
		game.client.view.motion.preferences(true, true, game.client.view._entities)
	_press(KEY_CTRL, true)
	await _pass(25)
	_check(host.client.view._entities[key].crouch_pose.depth() == 1.0 and _hips(host.client.view._entities[key]) < 0.7 * _hips_standing, "the squat stays with reduced motion")
	_press(KEY_CTRL, false)
	_finish()

func _hips(entity: Dictionary) -> float:
	var rig: Skeleton3D = entity.visual.find_children("*", "Skeleton3D", true, false)[0]
	return _low[rig] if _low.has(rig) else 0.0

# The skeleton shows the changed pose only while it runs its modifiers.
func _watch(entity: Dictionary) -> void:
	var rig: Skeleton3D = entity.visual.find_children("*", "Skeleton3D", true, false)[0]
	rig.skeleton_updated.connect(func() -> void: _low[rig] = rig.get_bone_global_pose(rig.find_bone("Pelvis")).origin.y)

func _press(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
