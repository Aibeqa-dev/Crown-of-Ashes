extends "res://tests/local_client.gd"
## Chooses between a campfire and a log beside it with the pointer, the key and a click in the real client.

const Pack = preload("res://scripts/pack_inventory.gd")

func _run() -> void:
	if not await _open_client():
		return
	building("settlement_center", Vector2i(-1, -9))
	var camp := building("campfire", Vector2i(0, 0))
	var entrance := Vector2(sim.entrance_of(sim.data.buildings[camp]))
	var fire := Vector2(sim.data.buildings[camp].x, sim.data.buildings[camp].y)
	player.x = entrance.x
	player.y = entrance.y
	var beside := entrance + Vector2(1.2, 0.9)
	sim.data.drops["log"] = {"item": "log", "qty": 2, "x": beside.x, "y": beside.y, "expires": 1e9}
	await settle()
	client.view.close_up(9.0)
	client.view.snap_focus(entrance)
	aim(fire)
	if not _check(client.interaction._interaction_target() == {"action": "building", "id": camp}, "the campfire under the pointer wins over a log beside the hero"):
		return
	await picture("koster")
	await press()
	if not _check(client.panel == "building_use" and client.active_building == camp and sim.data.drops.has("log"), "E opens the campfire and leaves the log"):
		return
	client.toggle_panel("")
	aim(beside)
	if not _check(client.interaction._interaction_target() == {"action": "pickup", "id": "log"}, "the log under the pointer is picked up"):
		return
	await picture("brevno")
	# The pointer rests on bare ground: the closer of the two answers.
	aim(fire + (fire - beside).normalized() * 4.0)
	if not _check(client.interaction._interaction_target().get("id") == camp, "bare ground on the side of the campfire"):
		return
	aim(beside + Vector2(3.0, 0.0))
	if not _check(client.interaction._interaction_target().get("id") == "log", "bare ground on the side of the log"):
		return
	aim(fire)
	client.primary()
	if not _check(client.panel == "building_use" and client.active_building == camp, "a click opens the campfire"):
		return
	client.building_actions._building_action("recipes")
	if not _check(client.panel == "inventory", "and its recipes"):
		return
	client.toggle_panel("")
	client.frame["bandits"] = {"foe": {"x": fire.x + 3.0, "y": fire.y, "health": 100.0}}
	client.primary()
	if not _check(client.panel.is_empty(), "a click strikes while a foe is near"):
		return
	client.frame["bandits"] = {}
	aim(beside)
	client.primary()
	await settle()
	if not _check(not sim.data.drops.has("log") and int(Pack.summary(player.bag).get("log", 0)) == 2, "a click picks up the log (%s)" % feedback):
		return
	var forge := building("smith", Vector2i(-6, 4))
	entrance = Vector2(sim.entrance_of(sim.data.buildings[forge]))
	player.x = entrance.x
	player.y = entrance.y
	sim.data.drops["stone"] = {"item": "stone", "qty": 5, "x": entrance.x + 1.0, "y": entrance.y + 0.6, "expires": 1e9}
	await settle()
	client.view.close_up(9.0)
	client.view.snap_focus(entrance)
	aim(Vector2(sim.data.buildings[forge].x, sim.data.buildings[forge].y))
	if not _check(client.interaction._interaction_target() == {"action": "building", "id": forge}, "the forge under the pointer wins over stones"):
		return
	await picture("verstak")
	print("INTERACTION_PICK_OK campfire and log by pointer, key and click")
	client._quit_client()

func aim(place: Vector2) -> void:
	client.pointer_position = client.view.camera.unproject_position(client.view._ground(place))
	client.interaction._update_interaction_hint()
	print("hint: ", client.hud.interaction_hint, " | ", client.view._hint.text if client.view._hint.visible else "")

func press() -> void:
	for state in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.keycode = KEY_E
		event.pressed = state
		root.push_input(event, true)
	await settle()
