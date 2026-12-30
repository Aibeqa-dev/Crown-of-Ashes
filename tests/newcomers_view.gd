extends SceneTree
## Two whole games side by side over ENet: both hear of the refugees and see them, and the guest takes one in.
## godot --path . --fixed-fps 30 -s tests/newcomers_view.gd -- --port=24751 [--only=refugees|captive|trader|book] [--out=/folder] [--size=1280x760]   (needs a window)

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
	var port := int(options.get("port", "24751"))
	var path := "user://newcomers-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Беженцы", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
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
	for name: String in ["refugees", "captive", "trader", "book"]:
		if options.get("only", name) == name:
			await call("_" + name)
	_finish()

func _village() -> Vector2:
	return Vector2(sim.entrance_of(sim.data.buildings[sim.altar_id(sim.SHARED_OWNER)]))

func _refugees() -> void:
	for npc: Dictionary in sim.data.npcs.values():
		npc.x = 0.0
		npc.y = 0.0
	sim.data.npcs.clear()
	sim.data.first_raid.wave = 1
	sim.newcomers.raid_repelled(sim.data.first_raid)
	sim.data.newcomers.count = 2
	sim.data.newcomers.due_minute = 0
	var home := _village()
	_place(host, home)
	_place(guest, home + Vector2(1.2, 0.6))
	await _until(func() -> bool: return sim.data.refugees.size() == 2, "two refugees come")
	await _until(func() -> bool: return guest.client.hud.toast_label.text.contains("беженцы"), "the guest hears of them")
	print("  ", guest.client.hud.toast_label.text)
	_check(guest.client.hud.mini_map.events.has("refugees"), "they are on the small map")
	await _pass(1200)
	var id: String = sim.data.refugees.keys()[0]
	var person: Dictionary = sim.data.refugees[id]
	_check(absf(person.x - person.goal_x) + absf(person.y - person.goal_y) < 0.1, "they have come: %s" % person)
	_beside(person)
	for game in [host, guest]:
		game.client.view.zoom_by(1.7)
	await _pass(45)
	_check(guest.client._interaction_target().get("action") == "welcome", "the guest is offered to take them in")
	await _shoot("refugees")
	guest.client.gather()
	await _until(func() -> bool: return sim.data.npcs.size() == 1, "the guest takes one in")
	await _until(func() -> bool: return guest.client.hud.toast_label.text.contains("Беженец принят"), "and reads of it")
	guest.client.toggle_panel("map")
	await _pass(30)
	await _shoot("map")
	guest.client.toggle_panel("")

func _captive() -> void:
	for id: String in sim.data.captives.keys():
		sim.data.rescue_camps[sim.data.captives[id].camp_id].captives.erase(id)
		sim.data.captives.erase(id)
	sim.data.captive_round = 0
	sim.calendar_offset = 4.2 * 480.0 - sim.clock
	await _until(func() -> bool: return sim.data.captives.size() == 1, "a captive with a craft")
	var captive: Dictionary = sim.data.captives.values()[0]
	_place(host, Vector2(captive.x, captive.y) + Vector2(8, 8))
	_place(guest, Vector2(captive.x, captive.y) + Vector2(9, 8))
	for guard: String in sim.data.rescue_camps[captive.camp_id].guards.duplicate():
		sim.rescue.hit(guard, 999.0, Vector2.ZERO, true)
	_beside(captive)
	await _pass(45)
	await _shoot("captive")

func _trader() -> void:
	sim.data.map_events.active.clear()
	_check(sim.map_events.begin("trader"), "the peddler comes")
	var id: String = sim.data.map_events.active.keys()[0]
	var event: Dictionary = sim.data.map_events.active[id]
	for animal: String in sim.data.animals.keys():
		sim.wildlife.remove(animal)
	_beside(event)
	Pack.add(sim.data.players[host.client.own_id].bag, "bandage", 1)
	await _pass(45)
	host.client.gather()
	await _until(func() -> bool: return event.get("result") == "won", "the host helps")
	sim.data.drops.clear()
	await _pass(60)
	_check(guest.client._interaction_target().get("action") == "welcome", "the guest is offered to invite him")
	await _shoot("trader")
	guest.client.gather()
	await _until(func() -> bool: return event.get("joined", false), "he joins")
	await _pass(45)
	await _shoot("trader-walks")

func _book() -> void:
	var home := _village()
	sim.data.npcs.clear()
	var x := -1.5
	for craft: String in ["smith", "hunter", "medic", "trader"]:
		sim.data.npcs[sim.next_id("n")] = {"owner": sim.SHARED_OWNER, "name": "Лавр", "craft": craft, "x": home.x + x, "y": home.y + 1.0, "home": "", "health": 100.0,
			"role": "idle", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
		x += 1.0
	_place(host, home)
	_place(guest, home + Vector2(0.4, 0.2))
	await _pass(30)
	await _shoot("crafts")
	guest.client.toggle_panel("resident_book")
	host.client.toggle_panel("resident_book")
	await _pass(30)
	await _shoot("book")

func _finish() -> void:
	print("NEWCOMERS_VIEW_OK" if _passed else "NEWCOMERS_VIEW_FAILED")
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

## Heroes stand on dry ground beside the person, not in a pond.
func _beside(person: Dictionary) -> void:
	var games := [host, guest]
	for offset: Vector2 in [Vector2(0, 1.1), Vector2(1.1, 0), Vector2(-1.1, 0), Vector2(0, -1.1), Vector2(0.8, 0.8), Vector2(-0.8, -0.8)]:
		var place := Vector2(person.x, person.y) + offset
		if not games.is_empty() and sim.can_move(place) and not sim.world.is_water(Vector2i(place.round())):
			_place(games.pop_front(), place)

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
	print("  the host reads: ", host.client.hud.toast_label.text, " | the guest reads: ", guest.client.hud.toast_label.text)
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
