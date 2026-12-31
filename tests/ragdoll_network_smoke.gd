extends "res://tests/two_games.gd"
## Two whole games over ENet: wolves are killed when there is no room for loot, and both games see the bodies.
## godot --headless --path . --fixed-fps 30 -s tests/ragdoll_network_smoke.gd -- --port=24791

const Falling = preload("res://scripts/fallen_body_3d.gd")

func _run() -> void:
	extent = Vector2i(320, 200)
	if not await _start("Тела", "ragdoll-net", 24791):
		quit(1)
		return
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
	_finish()

func _bodies(game: Dictionary) -> int:
	return game.client.view.motion.get_children().filter(func(child: Node) -> bool: return child is Falling).size()
