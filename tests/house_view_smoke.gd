extends "res://tests/local_client.gd"
## Presses E at the own house, at a friend's house and at the warehouse in the real client.

const Pack = preload("res://scripts/pack_inventory.gd")

func _run() -> void:
	if not await _open_client():
		return
	sim.data.players["friend"] = player.duplicate(true)
	sim.data.players.friend.name = "Мирон"
	sim.data.players.friend.credential = "friend"
	building("settlement_center", Vector2i(-1, -4))
	var own := building("player_house", Vector2i(-4, 0), client.own_id)
	var foreign := building("player_house", Vector2i(3, 0), "friend")
	var store := building("warehouse", Vector2i(0, 3))
	sim.data.buildings[own].stock = {"iron_sword": 1, "bow": 1, "arrow": 40, "bandage": 6, "roast_venison": 3, "leather": 4}
	sim.data.buildings[own].stock["bow@9"] = 1
	sim.data.buildings[foreign].stock = {"iron_ore": 9}
	sim.data.buildings[store].stock = {"log": 60, "firewood": 120, "stone": 85, "raw_venison": 12, "eggs": 7, "raw_meat": 5}
	Pack.add(player.bag, "stone", 12)
	Pack.add(player.bag, "wood", 30)
	Pack.add(player.bag, "bandage", 94)
	if not await use(own, "own") or not _check(client.panel == "storage" and client.active_storage_id == own
			and client.chest_view._rest.visible and client.chest_view._title.text == client.hud.building_name("player_house")
			and client.chest_view._home_actions.visible and not client.chest_view._top_up.disabled
			and not client.chest_view._store_all.disabled, "E opens the belongings in the own house"):
		return
	if not _check(client.chest_view._stock_slots.any(func(slot: Button) -> bool:
			return slot.entry.get("item") == "bow" and slot.entry.get("durability") == 9),
			"the house previews the next worn bow before the pristine one"):
		return
	await picture("dom")
	client.chest_view._selected = client.chest_view._stock_slots[0].entry
	client._stock_move(["arrow", -1], 40)
	await settle()
	if not _check(int(Pack.summary(player.bag).get("arrow", 0)) == 40, "take arrows from the house (%s)" % feedback):
		return
	client.chest_view._top_up.pressed.emit()
	await settle()
	var stock: Dictionary = sim.data.buildings[own].stock
	if not _check(stock.bandage == 99 and int(Pack.summary(player.bag).get("bandage", 0)) == 1
			and client.chest_view._top_up.disabled and not client.chest_view._store_all.disabled, "top up existing stacks (%s)" % feedback):
		return
	client.chest_view._store_all.pressed.emit()
	await settle()
	if not _check(stock.bandage == 100 and stock.stone == 12 and stock.wood == 30 and stock.arrow == 40
			and client.chest_view._store_all.disabled, "store the rest in one click (%s)" % feedback):
		return
	client.chest_view._rest.pressed.emit()
	await settle()
	if not _check(player.get("home_building") == own, "rest from the same window (%s)" % feedback):
		return
	client.toggle_panel("")
	if not await use(foreign, "foreign") or not _check(client.panel == "building_use" and not client.frame.storages.has(foreign)
			and client.hud.interaction_title.text == "Дом хранителя · Мирон", "a friend's house stays closed"):
		return
	await picture("chuzhoy-dom")
	client.toggle_panel("")
	if not await use(store, "store") or not _check(client.panel == "storage" and client.active_storage_id == store
			and not client.chest_view._rest.visible and not client.chest_view._home_actions.visible, "E opens the warehouse"):
		return
	await picture("sklad")
	client.toggle_panel("")
	client.toggle_panel("build")
	await settle()
	if not _check(client.hud.build_rows.warehouse.visible and not client.hud.build_rows.has("chest"), "the warehouse is offered from the start"):
		return
	await picture("stroyka")
	print("HOUSE_VIEW_OK own house, friend's house and warehouse on E")
	client._quit_client()

func use(id: String, label: String) -> bool:
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[id])
	player.x = entrance.x
	player.y = entrance.y
	await settle()
	# At a friend's house the pointer rests on the walls. Elsewhere the nearest door decides.
	client.pointer_position = Vector2(4, 4)
	if label == "foreign":
		var middle := Vector2(entrance) - Vector2(0.0, 1.2)
		client.pointer_position = client.view.camera.unproject_position(client.view._ground(middle))
	client.interaction._update_interaction_hint()
	print(label, " hint: ", client.hud.interaction_hint)
	if label == "own":
		await picture("podskazka")
	for state in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.keycode = KEY_E
		event.pressed = state
		root.push_input(event, true)
	await settle()
	return true
