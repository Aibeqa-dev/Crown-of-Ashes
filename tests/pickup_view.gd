extends SceneTree
## Two whole games side by side over ENet: each hero dies in turn, and only the owner can take the backpack back.
## godot --path . --fixed-fps 30 -s tests/pickup_view.gd -- --port=24731 [--out=/folder] [--size=1280x760]   (needs a window)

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
	var path := "user://pickup-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Рюкзаки", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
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
	await _pass(20)

	for turn in 2:
		var owner: Dictionary = [host, guest][turn]
		var other: Dictionary = [guest, host][turn]
		var title: String = ["host", "guest"][turn]
		var record: Dictionary = sim.data.players[owner.client.own_id]
		var stranger: Dictionary = sim.data.players[other.client.own_id]
		record.bag = Pack.new_bag()
		record.bag[2] = {"item": "stone_sword", "qty": 1}
		record.bag[Pack.HOTBAR_COUNT] = {"item": "log", "qty": 7}
		_place(owner, middle)
		sim.respawn(owner.client.own_id, record)
		var pack_id: String = sim.data.death_packs.keys()[0]
		stranger.bag = Pack.new_bag()
		_place(owner, middle + Vector2(-1.1, 0.0))
		_place(other, middle + Vector2(0.9, 0.0))
		await _until(func() -> bool: return other.client.frame.drops.has(pack_id) and owner.client.frame.drops.has(pack_id), "both see the backpack of the " + title)
		await _pass(20)
		owner.client.death_screen.hide()
		_check(other.client.view.get_nearby_drop_id().is_empty() and other.client._interaction_target().get("id") != pack_id, "the key does not offer a foreign backpack")
		_check(owner.client.view.get_nearby_drop_id() == pack_id, "the owner is offered it")
		await _shoot(title + "-1")
		other.client.session.send_action("pickup", [pack_id])
		await _pass(20)
		_check(sim.data.death_packs.has(pack_id) and stranger.bag == Pack.new_bag(), "even a direct request does not open it")
		owner.client.gather()
		await _until(func() -> bool: return sim.data.death_packs.is_empty(), "the owner takes it with the usual key")
		_check(record.bag[0].get("item") == "stone_sword" and record.bag[Pack.HOTBAR_COUNT].get("item") == "log", "the sword is on the hotbar, logs are in the backpack")
	sim.data.players[host.client.own_id].bag[1] = {}
	await _pass(20)
	host.client.toggle_panel("inventory")
	guest.client.toggle_panel("map")
	await _pass(10)
	await _shoot("map-1")
	var map: Control = guest.client.hud.main_map
	map.zoom_at(map.board_rect.position + (map._tile_size * (middle + Vector2.ONE * 0.5 - Vector2(guest.client.world.map_bounds().position))), 5.0)
	await _pass(5)
	await _shoot("map-2")
	# The host walks away over unexplored ground. The guest still sees the way.
	_place(host, middle + Vector2(70.0, 34.0))
	host.client.toggle_panel("inventory")
	map.reset_zoom()
	await _pass(30)
	_check(guest.client.frame.friends[host.client.own_id].name == "Алёна" and not guest.client.frame.players.has(host.client.own_id), "a friend far away is known only to the map")
	_check(guest.client.hud.map_chart.is_ready(), "the detailed map is ready")
	await _shoot("map-3")
	guest.client.toggle_panel("map")
	host.client.toggle_panel("map")
	host.client.hud.main_map.zoom_at(host.client.hud.main_map.board_rect.get_center(), 1.0)
	await _pass(10)
	await _shoot("map-4")
	_finish()

func _finish() -> void:
	print("PICKUP_VIEW_OK" if _passed else "PICKUP_VIEW_FAILED")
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
	for _index in frames:
		await process_frame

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
	if options.has("out"):
		await _draw(2)
		_both().save_jpg(options.out.path_join(id + ".jpg"), 0.92)
	print("  %s, %.0f s" % [id, Time.get_ticks_msec() * 0.001])

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
