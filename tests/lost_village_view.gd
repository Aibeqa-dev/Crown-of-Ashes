extends "res://tests/pickup_view.gd"
## Two whole games side by side over ENet in the abandoned village: barbarians around the square, the victory,
## the repaired post with its people, the ledger, the map and a raid on the post.
## godot --path . --fixed-fps 30 -s tests/lost_village_view.gd -- --port=24781 [--out=/folder] [--size=900x860] [--zoom=1.0]   (needs a window)

const Lost = preload("res://scripts/lost_village.gd")

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24781"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Пост", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://lost-village-view-%d.json" % Time.get_ticks_usec()).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_finish()
		return
	sim = host.session.simulation
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	sim.calendar_offset = 60.0 - sim.clock
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.0")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
	await _pass(10)
	_check(not guest.client.frame.village.seen, "the map has an unknown mark")
	var place := Lost.record(sim)
	var square := Vector2(place.x, place.y)
	var guards: Array = sim.data.rescue_camps[Lost.ID].guards
	for guard: String in guards:
		sim.data.bandits[guard].attack_at = INF
	_place(host, square + Vector2(1.0, 5.6))
	_place(guest, square + Vector2(-1.0, 3.0))
	await _until(func() -> bool: return guest.client.frame.village.seen and guest.client.view._entities.has("camps:" + Lost.ID), "the guest sees the village")
	await _until(func() -> bool: return guards.any(func(guard: String) -> bool: return guest.client.view._entities.has("bandits:" + guard)), "and its barbarians")
	await _pass(20)
	await _shoot("village-held")
	for guard: String in guards.duplicate():
		sim.rescue.hit(guard, 1000.0, square, true)
	await _until(func() -> bool: return guest.client.known_village.get("held", false) and host.client.known_village.get("held", false), "both hear of the victory")
	await _pass(30)
	_check(not guest.client.view._entities.has("camps:" + Lost.ID), "the camp fire is out")
	await _shoot("village-free")
	for id: String in place.buildings.values():
		var building: Dictionary = sim.data.buildings[id]
		building.hp = Sim.BUILDINGS[building.type].hit_points
	await _until(func() -> bool: return guest.client.view._entities["buildings:" + str(place.buildings.house_1)].wear == 0.0, "the houses are repaired")
	await _pass(20)
	await _shoot("village-repaired")
	var door := Vector2(sim.entrance_of(sim.data.buildings[Lost.hall(sim)]))
	_place(guest, door + Vector2(0.3, 0.3))
	_place(host, door + Vector2(1.5, 1.5))
	await _until(func() -> bool: return guest.client.frame.resident_book.available, "the ledger of the post is at hand")
	guest.client.toggle_panel("resident_book")
	host.client.toggle_panel("map")
	await _pass(12)
	_check(guest.client.panel == "resident_book" and guest.client.resident_book.post_button.visible, "the ledger has the button")
	await _shoot("village-ledger")
	guest.client.resident_book.post_button.pressed.emit()
	await _until(func() -> bool: return sim.data.npcs.values().any(func(npc: Dictionary) -> bool: return not npc.get("post", false) and not npc.get("arrived", true)) or guest.client.resident_book.feedback.text != "", "the button sends the resident or tells why not")
	guest.client.toggle_panel("")
	host.client.toggle_panel("")
	sim.data.first_raid.serial = 3
	sim.clock += maxf(0.0, float(sim.data.first_raid.due_at) - 40.0 - sim.calendar_time())
	await _until(func() -> bool: return guest.client.hud.raid_alarm.visible, "the warning is on the screen")
	await _pass(6)
	await _shoot("village-warning")
	sim.clock += 45.0
	await _until(func() -> bool: return sim.data.first_raid.state == "active", "a raid comes")
	_check(sim.data.first_raid.target == Lost.hall(sim), "to the post")
	var raiders: Array = sim.raid.living_ids(sim, sim.data.first_raid.id)
	for index in raiders.size():
		sim.data.bandits[raiders[index]].merge({"x": square.x - 2.0 + index % 6, "y": square.y + 3.0 + index / 6}, true)
	await _pass(25)
	await _shoot("village-raid")
	print("LOST_VILLAGE_VIEW_OK" if _passed else "LOST_VILLAGE_VIEW_FAILED")
	quit(0 if _passed else 1)
