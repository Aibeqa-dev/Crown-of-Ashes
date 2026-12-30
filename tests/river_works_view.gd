extends SceneTree
## Two whole games side by side over ENet: the guest breaks and mends a bridge, mends a dam, opens it, and the water takes the raiders in the ford.
## godot --path . --fixed-fps 30 -s tests/river_works_view.gd -- --port=24772 [--out=/folder] [--only=13] [--part=bridge|below|dam] [--size=1280x760] [--bare] [--zoom=1.2]   (needs a window)

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Sites = preload("res://scripts/river_sites.gd")
const Works = preload("res://scripts/river_works.gd")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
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
	var port := int(options.get("port", "24772"))
	var path := "user://river-view-%d.json" % Time.get_ticks_usec()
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
	sim.calendar_offset = 40.0 - sim.clock
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.2")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
		if options.has("bare"):
			game.client.hud.hide()
	Worlds.settle(sim, host.client.own_id, 2, "oakwood")
	if options.get("part", "bridge") == "bridge":
		await _bridge()
	if options.get("part", "below") == "below":
		await _below()
	if options.get("part", "dam") == "dam":
		await _dam()
	_finish()

func _bridge() -> void:
	var id := _nearest(Sites.BRIDGE)
	var site: Dictionary = sim.river.plan[id]
	var middle: Vector2i = site.from + site.along * ((site.length + 1) / 2)
	await _go(host, Vector2(site.near - site.along))
	await _go(guest, Vector2(middle))
	_check(guest.client.world.is_bridged(middle), "the guest knows the bridge")
	var shown: Node3D = guest.client.view._entities["players:" + guest.client.own_id].node
	_check(shown.position.y > World.WATER_SURFACE_Y + 0.05, "stands on the planks at %.2f" % shown.position.y)
	await _shoot("0-bridge")
	await _go(guest, Vector2(site.far))
	guest.client.gather()
	await _until(func() -> bool: return guest.client.player_record().has("river_work"), "the guest breaks it with the interact key")
	await _pass(40)
	await _shoot("1-breaking")
	await _until(func() -> bool: return guest.client.world.is_swimmable(middle) and host.client.world.is_swimmable(middle), "both see it broken")
	await _pass(10)
	await _shoot("2-broken")

## The guest swims below the bridge while the host stands on it.
func _below() -> void:
	var id := _nearest(Sites.BRIDGE)
	var site: Dictionary = sim.river.plan[id]
	sim.data.river_works[id].broken = false
	sim.river._lay(sim)
	var middle: Vector2i = site.from + site.along * ((site.length + 1) / 2)
	var across := Vector2i(absi(site.along.y), absi(site.along.x))
	await _go(host, Vector2(middle - site.along))
	await _go(guest, Vector2(middle + across * 3))
	await _shoot("b-beside")
	for shot: int in 3:
		var place: Vector2 = Vector2(middle) + Vector2(across) * [1.3, 0.0, -1.3][shot]
		var peer: int = sim.sessions.find_key(guest.client.own_id)
		await _until(func() -> bool:
			var there: Vector2 = place - Sim.position(sim.data.players[guest.client.own_id])
			sim.input_for(peer, Vector2.ZERO if there.length() < 0.3 else there.normalized(), false, false)
			return there.length() < 0.3, "swim to %s" % place)
		await _pass(20)
		for game in [host, guest]:
			var seen: Dictionary = game.client.view._entities["players:" + guest.client.own_id]
			_check(seen.swim_pose and is_equal_approx(seen.node.position.y, World.WATER_SURFACE_Y), "the swimmer is in the water, not on the deck, at %.2f" % seen.node.position.y)
		var above: Node3D = guest.client.view._entities["players:" + host.client.own_id].node
		# Beside the bridge on the side of the camera nothing hides the swimmer.
		for game in [host, guest] if shot > 0 else []:
			_check(not game.client.view.river._fades[id].is_solid(), "the planks are see-through")
		_check(above.position.y > World.WATER_SURFACE_Y + 0.05, "the other hero stays on the planks")
		await _shoot("%s-below" % "cde"[shot])
	await _go(guest, Vector2(site.near - site.along * 3))
	await _until(func() -> bool: return host.client.view.river._fades[id].is_solid(), "the bridge is solid again without swimmers")

func _dam() -> void:
	var id := _nearest(Sites.DAM)
	var site: Dictionary = sim.river.plan[id]
	var ford: Dictionary = sim.river.plan[site.ford]
	await _go(host, Vector2(ford.cells[ford.cells.size() / 2]))
	await _go(guest, Vector2(site.near))
	_check(host.client.world.is_ford(ford.cells[0]) and host.client.view._entities["players:" + host.client.own_id].wading, "the host wades")
	await _shoot("3-ruin")
	var player: Dictionary = sim.data.players[guest.client.own_id]
	Pack.add(player.bag, "wood", 10)
	Pack.add(player.bag, "stone", 6)
	guest.client.gather()
	await _until(func() -> bool: return guest.client.player_record().has("river_work"), "the guest mends the dam")
	sim.data.river_works[id].seconds = Works.DAM_SECONDS - 1.0
	await _until(func() -> bool: return guest.client.view.river.states[id].state == Works.FILLING, "it fills up")
	sim.data.river_works[id].at = sim.clock - Works.FILL_SECONDS
	await _until(func() -> bool: return guest.client.view.river.states[id].state == Works.READY, "it is full")
	await _pass(20)
	await _shoot("4-ready")
	# A real raid comes through the ford, the host watches from the bank on the side of the village.
	var raid: Dictionary = sim.data.first_raid
	var inner: Vector2i = ford.near if ford.near.length() < ford.far.length() else ford.far
	var outer: Vector2i = ford.far if inner == ford.near else ford.near
	raid.way = {"id": site.ford, "kind": Sites.FORD, "x": outer.x, "y": outer.y}
	sim.raid.start_raid(sim, raid, int(raid.due_minute))
	_check(raid.state == "active", "the raid starts")
	await _go(host, Vector2(inner + (inner - outer).sign() * 3))
	var cells: Array = ford.cells
	var wading := func() -> Array:
		return sim.raid.living_ids(sim, raid.id).filter(func(raider: String) -> bool: return Vector2i(Sim.position(sim.data.bandits[raider]).round()) in cells)
	var before: int = sim.raid.living_ids(sim, raid.id).size()
	await _until(func() -> bool: return wading.call().size() >= 3, "raiders wade through the ford")
	await _shoot("5-waders")
	guest.client.gather()
	await _until(func() -> bool: return guest.client.view.river.states[id].state == Works.FLOOD, "the guest opens it")
	var due := Works.arrival(site.flood.bed[cells[cells.size() / 2]])
	for shot: int in 4:
		while sim.clock - float(sim.data.river_works[id].get("at", 0.0)) < [0.5, due - 0.1, due + 0.5, due + 1.8][shot]:
			await _pass(1)
		await _shoot("%d-flood" % (6 + shot))
	var left: int = sim.raid.living_ids(sim, raid.id).size()
	_check(left < before, "the water takes them: %d of %d are left" % [left, before])
	_check(guest.client.world.is_swimmable(cells[0]), "the ford is deep now")
	await _pass(10)
	guest.client.toggle_panel("map")
	host.client.toggle_panel("map")
	host.client.hud.main_map.zoom_at(host.client.hud.main_map.size * 0.5, 4.0)
	await _pass(6)
	await _shoot("a-map")

## Puts the hero of this game there and waits until the ground around is ready.
func _go(game: Dictionary, place: Vector2) -> void:
	sim.data.players[game.client.own_id].merge({"x": place.x, "y": place.y, "health": 100.0}, true)
	await _until(func() -> bool:
		var view: Node3D = game.client.view
		return game.client.player_position().distance_to(place) < 0.8 and view._terrain._stale.is_empty() and view._terrain._job_id < 0, "stand at %s" % place)
	await _pass(12)

func _nearest(kind: String) -> String:
	var found := ""
	var closest := INF
	for id in sim.river.plan:
		var site: Dictionary = sim.river.plan[id]
		var distance := Vector2(site.near).length()
		if site.kind == kind and distance < closest and not sim.is_obstacle(site.near) and not sim.is_obstacle(site.far):
			closest = distance
			found = id
	return found

func _finish() -> void:
	print("RIVER_WORKS_VIEW_OK" if _passed else "RIVER_WORKS_VIEW_FAILED")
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
