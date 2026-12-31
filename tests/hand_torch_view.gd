extends "res://tests/two_games.gd"
## Two whole games side by side over ENet at night: the guest carries a torch, builds with it, and it burns out.
## godot --path . --fixed-fps 30 -s tests/hand_torch_view.gd -- --port=24761 [--out=/folder] [--only=135] [--film] [--size=900x700]   (needs a window)

const Items = preload("res://scripts/inventory_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")

func _run() -> void:
	if not await _start("Факел", "hand-torch", 24761):
		_finish()
		return
	_meet(3.0)
	var night := Calendar.DAY_SECONDS * 0.5
	while not Calendar.is_night(night):
		night += 5.0
	sim.calendar_offset = night + 45.0 - sim.clock
	await _pass(40)
	await _shoot("0-bez-fakela")

	var id: String = guest.client.own_id
	var player: Dictionary = sim.data.players[id]
	player.bag[0] = {"item": Items.TORCH, "qty": 2}
	player.equipped = 0
	await _until(func() -> bool: return _held(host, id) == Items.TORCH and _held(guest, id) == Items.TORCH, "both games show the torch")
	await _pass(20)
	var light := _light(host, id)
	_check(light != null and light.is_visible_in_tree() and light.light_energy > 3.5, "it lights the night")
	await _shoot("1-fakel")

	player.bag[0].durabilities = [15]
	await _until(func() -> bool: return _light(host, id).light_energy < 3.0, "the friend sees it burn low")
	await _shoot("2-dogoraet")
	player.bag[0].durabilities = [1]
	await _until(func() -> bool: return int(guest.client.frame.bag[0].get("qty", 0)) == 1, "the next one is lit")
	await _pass(6)
	_check(_light(host, id).light_energy > 3.5, "and burns bright")
	await _shoot("3-sleduyushchiy")

	guest.client.toggle_panel("inventory")
	guest.client.inventory_view.select_slot(0)
	await _pass(20)
	await _shoot("4-sumka")
	guest.client.toggle_panel("")

	for game in [host, guest]:
		var held: Node = game.client.view.Avatar.held_node(game.client.view._entities["players:" + id].visual)
		held.set_process(false)
		game.client.view._entities["players:" + id].animation.play(&"Build")
		held.follow(0.1)
		_check(held.shown == "hammer" and held.get("_left_torch") != null, "building, the torch is in the left hand")
	await _shoot("5-stroit")
	for game in [host, guest]:
		game.client.view.Avatar.held_node(game.client.view._entities["players:" + id].visual).set_process(true)

	player.bag[0] = {}
	await _until(func() -> bool: return _light(host, id) == null and _light(guest, id) == null, "without a torch it is dark again")
	sim.calendar_offset = 60.0 - sim.clock
	player.bag[0] = {"item": Items.TORCH, "qty": 1}
	await _pass(40)
	await _shoot("6-dnyom")
	_finish()

func _held(game: Dictionary, id: String) -> String:
	return str(game.client.view._entities.get("players:" + id, {}).get("held_item", ""))

func _light(game: Dictionary, id: String) -> OmniLight3D:
	for light: OmniLight3D in game.client.view._entities["players:" + id].visual.find_children("Light", "OmniLight3D", true, false):
		if not light.is_queued_for_deletion():
			return light
	return null
