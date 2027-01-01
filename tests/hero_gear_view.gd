extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: both heroes dress from the equipment page and see each other in armour.
## godot --path . --fixed-fps 30 -s tests/hero_gear_view.gd -- --port=24731 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)


const IRON := ["iron_helmet", "iron_pauldrons", "iron_armor", "iron_gloves", "iron_greaves", "iron_boots", "herb_amulet", "might_ring", "swift_ring"]
const LEATHER := ["leather_helmet", "wolf_mantle", "leather_armor", "leather_gloves", "leather_greaves", "leather_boots", "fang_amulet"]

func _run() -> void:
	if not await _start("Снаряжение", "gear-view", 24731):
		_finish()
		return
	var middle := _meet(2.0)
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

func _pass(frames: int) -> void:
	for index in frames:
		await process_frame
		# The limit of messages counts real seconds, and frames here are slow.
		host.session.budgets.clear()
		if options.has("film") and index % 2 == 0:
			await _draw(1)
			_both().save_jpg(options.out.path_join("film-%04d.jpg" % filmed), 0.9)
			filmed += 1

func _draw(frames: int) -> void:
	for _index in frames:
		for game in [host, guest]:
			game.window.render_target_update_mode = SubViewport.UPDATE_ONCE
			_portrait(game).render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw

## The hero of the equipment page is one more slow picture.
func _portrait(game: Dictionary) -> SubViewport:
	return game.client.inventory_view.avatar_preview.find_child("CharacterViewport", true, false)
