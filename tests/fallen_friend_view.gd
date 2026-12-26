extends SceneTree
## Two whole games side by side over ENet: one hero falls, the other helps, then time runs out for the second fall.
## godot --path . --fixed-fps 30 -s tests/fallen_friend_view.gd -- --port=24731 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var options := {}
var extent := Vector2i(1280, 760)
var host: Dictionary
var guest: Dictionary
var sim: Sim
var filmed := 0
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
	var port := int(options.get("port", "24731"))
	var path := "user://fallen-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Подъём", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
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
		game.client.view.zoom_by(2.0)
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
	await _pass(40)
	await _shoot("0-ryadom")

	var id: String = guest.client.own_id
	sim.damage_player(id, 500.0)
	await _until(func() -> bool: return guest.client._is_down() and host.client.frame.get("fallen", {}).has(id), "both games learn of the fall")
	_check(guest.client.fallen_view.visible and guest.client.fallen_view.is_down(), "the fallen player sees the countdown")
	_check(not guest.client.death_screen.visible, "and no death screen")
	await _pass(75)
	var lying: Dictionary = host.client.view._entities["players:" + id]
	_check(lying.prone and lying.animation.current_animation == SnowMotion.REST, "the friend sees a lying hero: %s" % lying.animation.current_animation)
	_check(host.client._interaction_target() == {"action": "lift", "id": id} and "Ярослав" in host.client.hud.interaction_hint, "and a hint: " + host.client.hud.interaction_hint)
	await _shoot("1-upal")

	_place(host, middle + Vector2(-26.0, 0.0))
	await _pass(20)
	_check(host.client.fallen_view.visible, "the mark stays when the friend is far away")
	await _shoot("2-daleko")
	_place(host, middle + Vector2(-1.1, 0.0))
	await _pass(20)

	host.client.gather()
	await _until(func() -> bool: return host.client.player_record().has("lifting"), "the same key starts to help")
	await _pass(35)
	var helper: Dictionary = host.client.view._entities["players:" + host.client.own_id]
	_check(helper.animation.current_animation == SnowMotion.TEND, "the helper kneels: %s" % helper.animation.current_animation)
	_check(guest.client.frame.fallen[id].helped, "the fallen player sees that help has come")
	await _shoot("3-podnimaet")
	await _until(func() -> bool: return not guest.client._is_down(), "the hero gets up")
	_check(float(guest.client.player_record().health) > 0.0 and int(guest.client.player_record().respawns) == 0, "alive and in the same place")
	await _pass(8)
	await _shoot("4-vstal")
	await _pass(60)
	lying = host.client.view._entities["players:" + id]
	_check(not guest.client.fallen_view.visible and not lying.prone, "the countdown is gone and the hero stands")

	await _until(func() -> bool: return sim.clock > float(sim.intents[id].get("grace_until", 0.0)), "the shelter ends")
	sim.damage_player(id, 500.0)
	await _pass(60)
	sim.fallen._lying[id].left = 0.2
	await _until(func() -> bool: return guest.client.death_screen.visible, "without help the death screen comes")
	_check(not guest.client.fallen_view.visible, "instead of the countdown")
	await _pass(10)
	await _shoot("5-ne-uspeli")
	_finish()

func _finish() -> void:
	print("FALLEN_FRIEND_VIEW_OK" if _passed else "FALLEN_FRIEND_VIEW_FAILED")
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
