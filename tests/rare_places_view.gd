extends "res://tests/pickup_view.gd"
## Two whole games side by side over ENet in the rare places: marks on the map, guards and chests, a brazier lit with the
## interact key, burning spirits, and a ballista that shoots at a raid.
## godot --path . --fixed-fps 30 -s tests/rare_places_view.gd -- --port=24771 [--out=/folder] [--size=1280x760] [--stage=shrine] [--zoom=1.9]   (needs a window)

const Places = preload("res://scripts/rare_places.gd")
const Placement = preload("res://scripts/building_placement.gd")

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24771"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Места", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://places-view-%d.json" % Time.get_ticks_usec()).is_empty()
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
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.0")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
	_check(guest.client.frame.places.size() == Places.KINDS.size() and guest.client.frame.places.values().all(func(place: Dictionary) -> bool: return place.kind == ""),
		"the map marks every place as unknown")
	# --stage=shrine plays only one part, so that the parts can run side by side.
	for stage: String in options.get("stage", "smithy,mine,shrine,ballista").split(","):
		match stage:
			"shrine": await _cleanse()
			"ballista": await _ballista()
			_: await _visit(stage)
	for game in [host, guest]:
		game.client.toggle_panel("map")
	await _pass(20)
	await _shoot("map-" + options.get("stage", "all"))
	print("RARE_PLACES_VIEW_OK" if _passed else "RARE_PLACES_VIEW_FAILED")
	quit(0 if _passed else 1)

func _camp(kind: String) -> Dictionary:
	return sim.data.rescue_camps[sim.data.rare_places[kind]]

func _heal() -> void:
	for game in [host, guest]:
		sim.data.players[game.client.own_id].health = 100.0

func _visit(kind: String) -> void:
	var camp := _camp(kind)
	var id: String = sim.data.rare_places[kind]
	var center := Sim.position(camp)
	_place(host, center + Vector2(-3.4, 2.6))
	_place(guest, center + Vector2(0.4, 1.2))
	for guard: String in camp.guards:
		sim.data.bandits[guard].attack_at = INF
	await _until(func() -> bool: return guest.client.view._entities.has("places:" + id) and guest.client.frame.places[id].kind == kind, "the guest sees the " + kind)
	await _until(func() -> bool: return camp.guards.any(func(guard: String) -> bool: return guest.client.view._entities.has("bandits:" + guard)), "and its guards")
	await _pass(20)
	await _shoot(kind + "-guards")
	for guard: String in camp.guards.duplicate():
		sim.rescue.hit(guard, 1000.0, center, true)
	_place(guest, center + Vector2(0.0, 1.0))
	await _until(func() -> bool: return guest.client._interaction_target().get("action", "") == "open_chest", "the chest can be opened")
	guest.client.gather()
	await _until(func() -> bool: return host.client.known_boons.has(Places.KINDS[kind].boon), "both hear of the treasure")
	await _pass(12)
	await _shoot(kind + "-treasure")

func _cleanse() -> void:
	var camp := _camp("shrine")
	var id: String = sim.data.rare_places.shrine
	var center := Sim.position(camp)
	var spots := Places.braziers(camp)
	_place(host, center + Vector2(0.0, 4.5))
	_place(guest, spots[2] + Vector2(-0.3, 0.8))
	await _until(func() -> bool: return guest.client.view._shrines.count() == 4, "the guest sees four spirits")
	await _until(func() -> bool: return guest.client._interaction_target().get("action", "") == "light_brazier", "a brazier is at hand")
	await _pass(6)
	await _shoot("shrine-dark")
	guest.client.gather()
	await _until(func() -> bool: return float(guest.client.frame.shrines[id].kindling[2]) > 0.3, "it catches fire")
	await _until(func() -> bool:
		_heal()
		var rite: Dictionary = sim.rescue.spirits.rite(id, camp)
		if sim.intents[guest.client.own_id].has("kindle"):
			sim.intents[guest.client.own_id].kindle.health = 0.0
		elif not rite.lit[2]:
			guest.client.gather()
		return guest.client.frame.shrines[id].lit[2], "it burns")
	await _until(func() -> bool:
		_heal()
		return sim.rescue.spirits.rite(id, camp).spirits.any(func(spirit: Dictionary) -> bool: return spirit.health < 45.0), "a spirit burns in its light")
	await _pass(4)
	await _shoot("shrine-fire")
	var rite: Dictionary = sim.rescue.spirits.rite(id, camp)
	for index in rite.lit.size():
		rite.lit[index] = true
	await _until(func() -> bool: return guest.client.known_boons.has("walls") and guest.client.view._shrines.count() == 0, "the shrine is clean")
	_place(guest, center + Vector2(0.0, 1.0))
	await _pass(40)
	await _shoot("shrine-clean")

func _ballista() -> void:
	var owner: String = sim.settlement_owner(host.client.own_id)
	var home := Sim.position(sim.data.settlements[owner])
	_place(host, home + Vector2(2, 4))
	_place(guest, home + Vector2(3, 5))
	await _pass(20)
	var middle := _open_ground()
	var id: String = sim.place_building(owner, "ballista", Vector2i(middle), {}, 0, host.client.own_id)
	sim.data.buildings[id].progress = 100.0
	_place(host, middle + Vector2(-1.4, 1.2))
	_place(guest, middle + Vector2(2.4, 1.6))
	await _until(func() -> bool: return guest.client.view._entities.get("buildings:" + id, {}).get("spec", "") == "ballista", "the guest sees the ballista")
	host.client._open_building_use(id)
	guest.client.toggle_panel("build")
	await _pass(10)
	await _shoot("ballista-menu")
	host.client.toggle_panel("")
	guest.client.toggle_panel("")
	sim.clock += maxf(0.0, float(sim.data.first_raid.due_at) - sim.calendar_time()) + 0.01
	await _until(func() -> bool: return sim.data.first_raid.state == "active", "a raid comes")
	var raiders: Array = sim.raid.living_ids(sim, sim.data.first_raid.id)
	for index in raiders.size():
		sim.data.bandits[raiders[index]].merge({"x": middle.x + 5.0 + index * 0.8, "y": middle.y + 2.0 + index % 2, "attack_at": INF}, true)
	await _until(func() -> bool:
		_heal()
		return guest.client.view._missiles.count() > 0, "a bolt flies")
	await _pass(5)
	await _shoot("ballista-shot")
	_check(absf(guest.client.view._entities["buildings:" + id].visual._turret.rotation.y) > 0.2, "the frame has turned to the enemy")
