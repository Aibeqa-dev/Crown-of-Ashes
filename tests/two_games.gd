extends "res://tests/checks_aloud.gd"
## Two whole games side by side over ENet in one window, for the checks that look at what both players see.
## Every one of them takes --port=N, --out=/folder for the pictures, --only=135 for some of them, --film, --bare for no interface and --size=1280x760.

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Village = preload("res://tests/winter_worlds.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var options := {}
var extent := Vector2i(1280, 760)
var host: Dictionary
var guest: Dictionary
var sim: Sim
var filmed := 0

## Opens a world on the host, whose hero has this `look`, and lets the guest in. False if they do not get to play.
func _start(world: String, file: String, usual_port: int, look := {}) -> bool:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", usual_port))
	var path := "user://%s-%d.json" % [file, Time.get_ticks_usec()]
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named(world, "127.0.0.1", port, "Алёна", HOST_KEY, look, path).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	sim = host.session.simulation
	return await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play")

## Puts both heroes side by side on free ground near the village in the morning, and tells where.
func _meet(zoom: float) -> Vector2:
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	sim.calendar_offset = 30.0 - sim.clock
	var middle := _open_ground()
	_place(host, middle + Vector2(-1.1, 0.0))
	_place(guest, middle)
	_clear_screens(zoom)
	return middle

func _clear_screens(zoom: float) -> void:
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(zoom)
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
		if options.has("bare"):
			game.client.hud.hide()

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
