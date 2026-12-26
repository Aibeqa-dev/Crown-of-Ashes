extends SceneTree
## Two whole games side by side over ENet: both heroes dress from the equipment page and see each other in armour.
## godot --path . --fixed-fps 30 -s tests/hero_gear_view.gd -- --port=24731 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

const IRON := ["iron_helmet", "iron_pauldrons", "iron_armor", "iron_gloves", "iron_greaves", "iron_boots", "herb_amulet", "might_ring", "swift_ring"]
const LEATHER := ["leather_helmet", "wolf_mantle", "leather_armor", "leather_gloves", "leather_greaves", "leather_boots", "fang_amulet"]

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
	var path := "user://gear-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Снаряжение", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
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
	var own: String = host.client.own_id
	var bag: Array = sim.data.players[own].bag
	bag[0] = {"item": "iron_sword", "qty": 1}
	for index in IRON.size():
		bag[8 + index] = {"item": IRON[index], "qty": 1}
	bag[8 + IRON.size()] = {"item": "wolf_mantle", "qty": 1}
	var guest_bag: Array = sim.data.players[id].bag
	guest_bag[0] = {"item": "iron_sword", "qty": 1}
	for index in LEATHER.size():
		guest_bag[8 + index] = {"item": LEATHER[index], "qty": 1}
	await _until(func() -> bool: return host.client.inventory_view.bag[8].get("item") == IRON[0] and guest.client.inventory_view.bag[8].get("item") == LEATHER[0], "the armour is in the bags")
	for game in [host, guest]:
		_portrait(game).render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.client.toggle_panel("inventory")
	guest.client.toggle_panel("inventory")
	var page: Control = host.client.inventory_view
	page.select_slot(8)
	await _pass(20)
	await _shoot("1-sumka")
	for index in IRON.size():
		page.select_slot(8 + index)
		page.clothing_button.pressed.emit()
		await _until(func() -> bool: return IRON[index] in page.worn_gear.values(), IRON[index] + " goes on from the page")
		await _pass(10)  # the server takes five such orders in a second
	for index in LEATHER.size():
		guest.client.inventory_view.bag_slots[index].used.emit(8 + index)
		await _until(func() -> bool: return LEATHER[index] in guest.client.inventory_view.worn_gear.values(), LEATHER[index] + " goes on with a double click")
		await _pass(10)  # the server takes five such orders in a second
	page.select_slot(8 + IRON.size())
	await _pass(20)
	await _shoot("2-odeto")
	host.client.toggle_panel("")
	guest.client.toggle_panel("")
	await _pass(40)
	for pair: Array in [[host, id, "Gear_wolf_mantle"], [host, own, "Gear_iron_armor"], [guest, own, "Gear_iron_armor"], [guest, id, "Gear_wolf_mantle"]]:
		var seen: Dictionary = pair[0].client.view._entities["players:" + pair[1]]
		_check(seen.visual.find_child("AvatarPart_" + pair[2], true, false) != null, "%s is seen by %s" % [pair[2], pair[0].window.name])
	await _shoot("3-ryadom")
	_check(int(host.client.player_record().max_health) == 155, "iron and the herb amulet give 155 health")
	_finish()

func _finish() -> void:
	print("HERO_GEAR_VIEW_OK" if _passed else "HERO_GEAR_VIEW_FAILED")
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
		# The limit of messages counts real seconds, and frames here are slow.
		host.session.budgets.clear()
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
			_portrait(game).render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw

## The hero of the equipment page is one more slow picture.
func _portrait(game: Dictionary) -> SubViewport:
	return game.client.inventory_view.avatar_preview.get_node("CharacterViewport")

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
