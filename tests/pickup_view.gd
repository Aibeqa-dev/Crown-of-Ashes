extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: each hero dies in turn, and only the owner can take the backpack back.
## godot --path . --fixed-fps 30 -s tests/pickup_view.gd -- --port=24731 [--out=/folder] [--size=1280x760]   (needs a window)


func _run() -> void:
	if not await _start("Рюкзаки", "pickup-view", 24731):
		_finish()
		return
	var middle := _meet(2.0)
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
		_check(other.client.view.picks.get_nearby_drop_id().is_empty() and other.client.interaction._interaction_target().get("id") != pack_id, "the key does not offer a foreign backpack")
		_check(owner.client.view.picks.get_nearby_drop_id() == pack_id, "the owner is offered it")
		await _shoot(title + "-1")
		other.client.session.send_action("pickup", [pack_id])
		await _pass(20)
		_check(sim.data.death_packs.has(pack_id) and stranger.bag == Pack.new_bag(), "even a direct request does not open it")
		owner.client.interaction.gather()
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
