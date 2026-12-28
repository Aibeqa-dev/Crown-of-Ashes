extends SceneTree
## Two whole games side by side over ENet: both hear of an event, see its mark, reach it and share the outcome.
## godot --path . --fixed-fps 30 -s tests/map_events_view.gd -- --port=24741 [--only=trader] [--out=/folder] [--size=1280x760]   (needs a window)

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
	var port := int(options.get("port", "24741"))
	var path := "user://map-events-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("События", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_finish()
		return
	sim = host.session.simulation
	Village.settle(sim, host.client.own_id, 0.0, {"bandage": 2})
	sim.calendar_offset = 30.0 - sim.clock
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(1.6)
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
	await _pass(20)
	for kind: String in ["caravan", "trader", "wolves"]:
		if options.get("only", kind) == kind:
			await call("_" + kind)
	_finish()

func _begin(kind: String) -> Dictionary:
	sim.data.map_events.active.clear()
	_check(sim.map_events.begin(kind), kind + " begins")
	var id: String = sim.data.map_events.active.keys()[0]
	await _until(func() -> bool: return guest.client.known_events.has(id) and host.client.known_events.has(id), "both hear of it")
	var notice: String = guest.client.hud.toast_label.text
	_check(not notice.is_empty() and not notice.contains("%"), "the guest reads: " + notice)
	_check(guest.client.hud.mini_map.events.has(id) and host.client.hud.mini_map.events.has(id), "it is on the small maps")
	return sim.data.map_events.active[id]

func _visit(event: Dictionary, away: Vector2) -> void:
	var place := Vector2(event.x, event.y)
	# Wild wolves of the neighbourhood would spoil the picture.
	for id: String in sim.data.animals.keys():
		if not id.begins_with("event_"):
			sim.wildlife.remove(id)
	for hero: Dictionary in sim.data.players.values():
		hero.health = 100.0
	_place(host, place + away)
	_place(guest, place + away + Vector2(1.2, 0.6))
	await _pass(45)

func _caravan() -> void:
	var event := await _begin("caravan")
	guest.client.toggle_panel("map")
	await _pass(30)
	var marks: Dictionary = guest.client.hud.main_map.events
	_check(marks.size() == 1 and marks.values()[0].title.begins_with("Караван с добычей · 7:"), "the big map tells how long it waits")
	await _shoot("map")
	guest.client.toggle_panel("")
	await _visit(event, Vector2(0.4, 6.0))
	await _shoot("caravan-guarded")
	for guard: String in sim.data.rescue_camps[event.camp].guards.duplicate():
		sim.rescue.hit(guard, 999.0, Vector2.ZERO, true)
	await _visit(event, Vector2(0.0, 1.1))
	var target: Dictionary = guest.client._interaction_target()
	_check(target.get("action") == "open_chest", "the guest is offered the chest")
	guest.client.gather()
	await _until(func() -> bool: return sim.data.rescue_camps[event.camp].chest.opened, "the guest opens it")
	await _pass(40)
	await _shoot("caravan-open")

func _trader() -> void:
	var event := await _begin("trader")
	await _visit(event, Vector2(0.0, 1.2))
	for game in [host, guest]:
		game.client.view.zoom_by(2.2)
	await _pass(20)
	_check(guest.client._interaction_target().get("action") == "tend", "the guest is offered to help")
	await _shoot("trader-hurt")
	guest.client.gather()
	await _until(func() -> bool: return guest.client.hud.toast_label.text.contains("бинт"), "without a bandage the guest learns what to bring")
	host.client.gather()
	await _until(func() -> bool: return event.get("result") == "won", "the host helps")
	await _until(func() -> bool: return guest.client.known_events.values().has("won"), "the guest hears of it")
	await _pass(60)
	await _shoot("trader-saved")

func _wolves() -> void:
	var event := await _begin("wolves")
	await _visit(event, Vector2(0.0, 7.0))
	_check(guest.client.frame.animals.keys().any(func(id: String) -> bool: return id.begins_with("event_")), "the guest sees the pack")
	await _shoot("wolves")
	for wolf: String in event.pack.duplicate():
		sim.wildlife.hit(wolf, 999.0, Vector2.ZERO)
	await _until(func() -> bool: return guest.client.hud.toast_label.text.contains("перебита"), "the guest hears that the pack is beaten")

func _finish() -> void:
	print("MAP_EVENTS_VIEW_OK" if _passed else "MAP_EVENTS_VIEW_FAILED")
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
