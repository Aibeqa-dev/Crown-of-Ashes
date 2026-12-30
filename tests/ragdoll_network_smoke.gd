extends "res://tests/pickup_view.gd"
## Two whole games over ENet: wolves are killed when there is no room for loot, and both games see the bodies.
## godot --headless --path . --fixed-fps 30 -s tests/ragdoll_network_smoke.gd -- --port=24791

const Falling = preload("res://scripts/fallen_body_3d.gd")

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	extent = Vector2i(320, 200)
	var port := int(options.get("port", "24791"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Тела", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://ragdoll-net-%d.json" % Time.get_ticks_usec()).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		quit(1)
		return
	sim = host.session.simulation
	var place: Vector2 = Sim.position(sim.data.players[guest.client.own_id])
	for game in [host, guest]:
		sim.intents[game.client.own_id].grace_until = INF
	# The ground is full, so no loot can fall.
	for index in Sim.MAX_GROUND_PILES - sim.data.drops.size():
		sim.data.drops["full%d" % index] = {"x": 400.0, "y": 400.0, "item": "wood", "qty": 1}
	for turn in 4:
		var id := "test_wolf_%d" % turn
		sim.wildlife.add_visitor(id, "wolf", Vector2i(place.round()) + Vector2i(1, 1))
		var seen := func(game: Dictionary) -> bool: return game.client.view._entities.has("animals:" + id)
		if not await _until(func() -> bool: return seen.call(host) and seen.call(guest), "both see wolf %d" % turn):
			break
		# Another moment of the host's turn each time.
		await _pass(3 + turn)
		sim.wildlife.hit(id, 999.0, place)
		await _until(func() -> bool: return _bodies(host) == turn + 1 and _bodies(guest) == turn + 1, "and both see its body")
	print("RAGDOLL_NETWORK_OK" if _passed else "RAGDOLL_NETWORK_FAILED")
	quit(0 if _passed else 1)

func _bodies(game: Dictionary) -> int:
	return game.client.view.motion.get_children().filter(func(child: Node) -> bool: return child is Falling).size()
