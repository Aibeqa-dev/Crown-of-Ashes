extends "res://tests/pickup_view.gd"
## Two whole games side by side over ENet: the guest takes buildings down with the mouse, and the host sees them go.
## godot --path . --fixed-fps 30 -s tests/demolish_view.gd -- --port=24741 [--out=/folder] [--size=1280x760]   (needs a window)

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24741"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Снос", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://demolish-view-%d.json" % Time.get_ticks_usec()).is_empty()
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
	var village: String = sim.settlement_owner(guest.client.own_id)
	var middle := _open_ground()
	var cell := Vector2i(middle)
	var fences: Array[String] = []
	for step in range(-1, 2):
		var id: String = sim.place_building(village, "wood_fence", cell + Vector2i(step, -1), {}, 0, guest.client.own_id)
		sim.data.buildings[id].progress = 100.0
		fences.append(id)
	_place(host, middle + Vector2(-1.1, 1.0))
	_place(guest, middle + Vector2(0.0, 1.0))
	sim.data.players[guest.client.own_id].bag = Pack.new_bag()
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(1.6)
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
	await _until(func() -> bool: return guest.client.frame.buildings.has(fences[2]) and guest.client.view._entities.has("buildings:" + fences[1]), "the guest sees the fence")
	await _pass(25)

	var client: Node = guest.client
	client.toggle_panel("build")
	await _pass(5)
	_check(client.hud.demolish_option.is_visible_in_tree(), "the building panel offers demolition")
	await _shoot("panel")
	client.hud.demolish_option.pressed.emit()
	_check(client.demolishing and client.panel.is_empty(), "the button starts it and closes the panel")
	_point_at(client, fences[1])
	await _pass(5)
	_check(client.view._preview != null and client.view._preview.name == "DemolitionMark", "the building under the pointer is marked")
	_check(client.hud.preview_info.visible and client.hud.preview_cost.visible, "with what comes back")
	await _shoot("fence")
	client.primary()
	await _until(func() -> bool: return [sim.data, host.client.frame, client.frame].all(
		func(side: Dictionary) -> bool: return not side.buildings.has(fences[1])), "one click takes it down for both players")
	_check(sim.data.buildings.has(fences[0]) and sim.data.buildings.has(fences[2]), "and leaves its neighbours alone")
	_check(int(Pack.summary(sim.data.players[client.own_id].bag).wood) == 1, "half of the wood is in the backpack")
	_check(client.demolishing, "the tool stays in the hand")
	await _shoot("gone")

	var store := ""
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == "warehouse":
			store = id
	var record: Dictionary = sim.data.buildings[store]
	_place(guest, Vector2(sim.entrance_of(record)))
	await _pass(30)
	_point_at(client, store)
	await _pass(3)
	client.primary()
	client.primary()
	await _pass(12)
	_check(sim.data.buildings.has(store), "a warehouse asks first, and a double click is no answer")
	await _shoot("warehouse")
	client.demolish_asked = store
	client.demolish_asked_msec = Time.get_ticks_msec() - 1000
	client.primary()
	await _until(func() -> bool: return not sim.data.buildings.has(store) and not client.frame.buildings.has(store), "the second click takes it down")
	await _pass(5)
	await _shoot("warehouse-gone")

	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	client._unhandled_input(press)
	_check(not client.demolishing and client.view._preview == null and not client.hud.preview_info.visible, "the right button puts the tool away")
	_check(client._play_key(KEY_X) and client.demolishing, "X takes it again")
	client._play_key(KEY_X)
	_check(not client.demolishing, "and puts it away")
	print("DEMOLISH_VIEW_OK" if _passed else "DEMOLISH_VIEW_FAILED")
	quit(0 if _passed else 1)

func _point_at(client: Node, id: String) -> void:
	var node: Node3D = client.view._entities["buildings:" + id].node
	client.pointer_position = client.view.camera.unproject_position(node.position + Vector3.UP * 0.4)
	_check(client.view.building_under_cursor(client.pointer_position) == id, "the pointer finds the building")
