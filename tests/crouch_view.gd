extends SceneTree
## Two whole games side by side over ENet: the guest crouches with Ctrl, sneaks, strikes and stands up.
## godot --path . --fixed-fps 30 -s tests/crouch_view.gd -- --port=24751 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var options := {}
var extent := Vector2i(1280, 760)
var host: Dictionary
var guest: Dictionary
var sim: Sim
var filmed := 0
var _hips_standing := 0.0
var _low := {}
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24751"))
	var path := "user://crouch-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Тихо", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_finish()
		return
	sim = host.session.simulation
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	sim.calendar_offset = 30.0 - sim.clock
	var middle := _open_ground()
	_place(host, middle + Vector2(-1.1, 0.0))
	_place(guest, middle)
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(3.0)
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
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

func _finish() -> void:
	print("CROUCH_VIEW_OK" if _passed else "CROUCH_VIEW_FAILED")
	quit(0 if _passed else 1)

func _game(title: String) -> Dictionary:
	var window := SubViewport.new()
	window.name = title
	window.size = extent
	window.own_world_3d = true
	# Drawing two worlds is slow without a video card, so they are drawn only for the pictures.
	window.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(window)
	set_multiplayer(SceneMultiplayer.new(), window.get_path())
	var session := Network.new()
	session.name = "Session"
	window.add_child(session)
	var client: Node = load("res://Client.tscn").instantiate()
	client.bind(session, {"lang": "ru", "skip-prologue": true})
	window.add_child(client)
	return {"window": window, "session": session, "client": client}

func _place(game: Dictionary, place: Vector2) -> void:
	sim.data.players[game.client.own_id].merge({"x": place.x, "y": place.y}, true)

func _open_ground() -> Vector2:
	var center := Sim.position(sim.data.settlements[sim.settlement_owner(host.client.own_id)])
	for ring in range(4, 20):
		for turn in 16:
			var place := (center + Vector2.from_angle(TAU * turn / 16.0) * ring).round()
			var free := true
			for y in range(-2, 3):
				for x in range(-3, 3):
					var cell := Vector2i(place) + Vector2i(x, y)
					free = free and sim.can_move(Vector2(cell)) and not sim.is_obstacle(cell) and sim._obstacle_radius(cell) <= 0.0
			if free:
				return place
	_check(false, "open ground")
	return center

func _pass(frames: int) -> void:
	for index in frames:
		await process_frame
		if options.has("film") and index % 2 == 0:
			await _draw(1)
			_both().save_jpg(options.out.path_join("film-%04d.jpg" % filmed), 0.9)
			filmed += 1

func _until(done: Callable, message: String) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 30000:
		if done.call():
			return _check(true, message)
		await _pass(1)
	return _check(false, message)

func _draw(frames: int) -> void:
	for _index in frames:
		for game in [host, guest]:
			game.window.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw

func _both() -> Image:
	var picture := Image.create_empty(extent.x * 2 + 6, extent.y, false, Image.FORMAT_RGB8)
	for index in 2:
		var part: Image = [host, guest][index].window.get_texture().get_image()
		part.convert(Image.FORMAT_RGB8)
		picture.blit_rect(part, Rect2i(Vector2i.ZERO, extent), Vector2i(index * (extent.x + 6), 0))
	return picture

func _shoot(id: String) -> void:
	if options.has("out") and (not options.has("only") or id.left(1) in options.only):
		await _draw(2)
		_both().save_jpg(options.out.path_join(id + ".jpg"), 0.92)
	print("  %s, %.0f s" % [id, Time.get_ticks_msec() * 0.001])

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
