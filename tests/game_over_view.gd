extends "res://tests/two_games.gd"
## Two whole games over ENet: the council yard falls, and both players get the last screen.
## godot --path . --fixed-fps 30 -s tests/game_over_view.gd -- --port=24751 [--out=/folder] [--size=1280x760] [--language=en]

func _run() -> void:
	if not await _start("Конец", "game-over-view", 24751):
		_finish()
		return
	if options.has("language"):
		guest.client.language = options.language
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	var owner: String = sim.settlement_owner(host.client.own_id)
	sim.data.raids_repelled[owner] = 7
	sim.data.td_records = {owner: {"wave": 7, "days": 15, "kills": 96, "bosses": 1, "best_kills": 20, "best_bosses": 1}}
	sim.calendar_offset = 16.0 * Sim.GAME_DAY_SECONDS - sim.clock - 60.0
	sim.data.first_raid.merge({"state": "active", "id": "last", "owner": owner, "wave": 8, "serial": 8, "size": 5, "spawned_count": 0, "reinforcement_at": INF}, true)
	await _pass(10)
	host.client.toggle_panel("build")
	guest.client.pause_view.show()
	_check([host, guest].all(func(game: Dictionary) -> bool: return not game.client.game_over_screen.visible), "nobody sees the end yet")
	sim.ruins._damage_building(sim.altar_id(owner), 1.0e6)
	await _until(func() -> bool: return [host, guest].all(func(game: Dictionary) -> bool: return game.client.game_over_screen.visible), "both see the last screen")
	await _pass(10)
	for game: Dictionary in [host, guest]:
		var client: Node = game.client
		_check(client.panel.is_empty() and not client.pause_view.visible and client._modal_open(), "nothing else is open")
		var record: Dictionary = client.frame.game_over
		_check(int(record.wave) == 8 and int(record.repelled) == 7 and int(record.kills) == 96, "with the same results")
	await _shoot("game-over")
	# A click goes the whole way, as the player makes it.
	var button: Button = guest.client.game_over_screen.menu_button
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		guest.window.push_input(click, true)
	await _until(func() -> bool: return is_instance_valid(guest.client.menu) and not guest.client.game_over_screen.visible, "the button leads the guest to the menu")
	_check(host.client.game_over_screen.visible, "and the host stays where they were")
	_finish()
