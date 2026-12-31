extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: the guest sees the price of a repair, pays it and hears why the work stops.
## godot --path . --fixed-fps 30 -s tests/repair_view.gd -- --port=24751 [--out=/folder] [--size=1280x760]   (needs a window)

func _run() -> void:
	if not await _start("Ремонт", "repair-view", 24751):
		_finish()
		return
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	sim.calendar_offset = 30.0 - sim.clock
	for record: Dictionary in sim.data.buildings.values():
		record.stock = {}
	var client: Node = guest.client
	var middle := _open_ground()
	var id: String = sim.place_building(sim.settlement_owner(client.own_id), "stone_fence", Vector2i(middle), {}, 0, client.own_id)
	var fence: Dictionary = sim.data.buildings[id]
	fence.progress = 100.0
	fence.hp = 60.0
	_place(host, middle + Vector2(-1.1, 1.0))
	_place(guest, middle + Vector2(0.0, 1.0))
	var bag: Array = sim.data.players[client.own_id].bag
	bag.assign(Pack.new_bag())
	_clear_screens(1.6)
	await _until(func() -> bool: return client.frame.buildings.has(id) and client.view._entities.has("buildings:" + id), "the guest sees the fence")
	await _pass(25)
	client._open_building_use(id)
	await _pass(8)
	_check("Ремонт · есть / нужно" in client.hud.interaction_status.text, "the window tells the price")
	_check(_repair_button(client).disabled, "without materials the button is off")
	await _shoot("no-materials")
	Pack.add(bag, "stone", 1)
	Pack.add(bag, "clay", 1)
	await _until(func() -> bool: return not _repair_button(client).disabled, "with materials it is on")
	_repair_button(client).pressed.emit()
	await _until(func() -> bool: return client.frame.manual_work == id, "the repair starts")
	await _until(func() -> bool: return client.frame.manual_work == "", "and stops when the stone runs out")
	_check(fence.hp > 60.0 and fence.hp < 260.0, "half way")
	_check(int(client.frame.available_materials.get("stone", 0)) == 0, "the stone is spent")
	await _pass(3)
	await _shoot("ran-out")
	Pack.add(bag, "stone", 5)
	await _until(func() -> bool: return not _repair_button(client).disabled, "more stone turns the button on")
	await _shoot("enough")
	_repair_button(client).pressed.emit()
	await _until(func() -> bool: return [sim.data, host.client.frame, client.frame].all(
		func(side: Dictionary) -> bool: return float(side.buildings[id].hp) == 260.0), "both players see the mended fence")
	await _pass(8)
	_check("Ремонт ·" not in client.hud.interaction_status.text, "and there is no price any more")
	_finish()

func _repair_button(client: Node) -> Button:
	for button: Button in client.hud.interaction_actions.get_children():
		if button.text in ["Ремонтировать", "Остановить ремонт"]:
			return button
	return Button.new()
