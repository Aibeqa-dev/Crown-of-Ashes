extends "res://tests/two_sessions.gd"
## Two players over ENet: one builds traps and lights the tar, both see the same.
## godot --headless --path . -s tests/traps_network_smoke.gd -- --port=24745

const Traps = preload("res://scripts/trap_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

func _run() -> void:
	if not await _start("Ловушки", "traps-net", 24745):
		_finish()
		return
	var sim: RefCounted = host.simulation
	sim.data.bandits.clear()
	for camp: Dictionary in sim.data.rescue_camps.values():
		camp.guards.clear()
	sim.data.first_raid.due_minute = 1 << 40
	sim.data.first_raid.due_at = 1.0e12
	sim.calendar_offset = 20.0 - sim.clock
	var player: Dictionary = sim.data.players[guest_id]
	var place := Vector2i(sim.position(player).round())
	Worlds.clear_glade(sim, place)
	player.merge({"x": place.x, "y": place.y}, true)
	var owner: String = sim.settlement_owner(guest_id)
	var altar: String = sim.place_building(owner, "settlement_center", place + Vector2i(-4, -4), {})
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	for item: String in ["wood", "log", "rope", "iron_ingot", "firewood", "animal_fat"]:
		Pack.add(player.bag, item, 6)
	var free: Array[Vector2i] = []
	for y in range(-2, 5, 2):
		for x in range(-2, 5, 2):
			if (x or y) and sim.can_build_at(place + Vector2i(x, y), false):
				free.append(place + Vector2i(x, y))
	_check(free.size() >= 3, "Room for three traps")
	var spots := {Traps.PIT: free[0], Traps.JAWS: free[1], Traps.TAR: free[2]}
	await _wait_for(func() -> bool: return guest_frame.get("completed", {}).has("settlement_center"), "The guest hears of the settlement")
	for kind: String in spots:
		# The host takes one building command at a time.
		await create_timer(0.7).timeout
		guest.send_action("build", [kind, spots[kind], 0])
		await _wait_for(func() -> bool: return _trap(guest_frame, spots[kind]).get("type") == kind, "The guest places %s" % kind)
		_trap(sim.data, spots[kind]).merge({"progress": 100.0, "hp": float(Economy.BUILDINGS[kind].hit_points)}, true)
	await _wait_for(func() -> bool: return spots.keys().all(func(kind: String) -> bool:
		return float(_trap(host_frame, spots[kind]).get("progress", 0.0)) >= 100.0 and float(_trap(guest_frame, spots[kind]).get("progress", 0.0)) >= 100.0), "Both see three traps")
	var camp: String = sim.data.rescue_camps.keys()[0]
	for kind: String in spots:
		sim.data.bandits[kind] = {"raid_id": "", "camp_id": camp, "variant": "", "x": float(spots[kind].x), "y": float(spots[kind].y), "health": 400.0,
			"max_health": 400.0, "state": "idle", "swing_until": 0.0, "attack_at": 1.0e9, "facing_x": 0.0, "facing_y": 1.0}
	for kind: String in [Traps.PIT, Traps.JAWS]:
		await _wait_for(func() -> bool:
			return [host_frame, guest_frame].all(func(frame: Dictionary) -> bool:
				return _trap(frame, spots[kind]).has("sprung") and frame.bandits.get(kind, {}).get("held") == kind), "Both see who is caught in %s" % kind)
	Pack.add(player.bag, "bow", 1)
	Pack.add(player.bag, "arrow", 5)
	for index in player.bag.size():
		if player.bag[index].get("item") == "bow":
			player.equipped = index
	player.morale = 90.0
	player.stamina = 100.0
	await create_timer(0.4).timeout
	guest.send_action("bow_draw", [1])
	await create_timer(1.2).timeout
	guest.send_action("bow_release", [(Vector2(spots[Traps.TAR]) - sim.position(player)).normalized(), sim.footprint[spots[Traps.TAR]], 1])
	await _wait_for(func() -> bool:
		return [host_frame, guest_frame].all(func(frame: Dictionary) -> bool:
			return _trap(frame, spots[Traps.TAR]).has("alight") and frame.bandits.get(Traps.TAR, {}).get("ablaze", false)), "The guest shoots at the tar, both see it burn")
	sim.data.bandits.clear()
	player.x = float(spots[Traps.JAWS].x) + 1.0
	player.y = float(spots[Traps.JAWS].y)
	await create_timer(0.4).timeout
	guest.send_action("work", [sim.footprint[spots[Traps.JAWS]]])
	await _wait_for(func() -> bool:
		return [host_frame, guest_frame].all(func(frame: Dictionary) -> bool: return not _trap(frame, spots[Traps.JAWS]).has("sprung")), "The guest sets the jaws again")
	_finish()

static func _trap(frame: Dictionary, cell: Vector2i) -> Dictionary:
	for building: Dictionary in frame.get("buildings", {}).values():
		if Vector2i(Vector2(building.x, building.y).round()) == cell:
			return building
	return {}
