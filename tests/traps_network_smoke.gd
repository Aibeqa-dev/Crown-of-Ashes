extends SceneTree
## Two players over ENet: one builds traps and lights the tar, both see the same.
## godot --headless --path . -s tests/traps_network_smoke.gd -- --port=24745

const Network = preload("res://scripts/network_system.gd")
const Traps = preload("res://scripts/trap_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var host_id := ""
var guest_id := ""
var host_frame := {}
var guest_frame := {}
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var port := 24745
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
	var host := _session("Host")
	var guest := _session("Guest")
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest.welcomed.connect(func(id: String, _seed: int) -> void: guest_id = id)
	host.snapshot_received.connect(func(frame: Dictionary) -> void:
		host_frame = frame)
	guest.snapshot_received.connect(func(frame: Dictionary) -> void:
		guest_frame = frame)
	_check(host.host_named("Ловушки", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://traps-net-%d.json" % Time.get_ticks_usec()).is_empty(), "A host")
	_check(guest.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "A guest")
	await _wait_for(func() -> bool: return not guest.lobby_state.is_empty(), "The guest waits in the room")
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return not guest_frame.is_empty() and not host_frame.is_empty(), "Both are in the world"):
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

func _finish() -> void:
	print("TRAPS_NETWORK_OK" if _passed else "TRAPS_NETWORK_FAILED")
	quit(0 if _passed else 1)

func _session(title: String) -> Node:
	var branch := Node.new()
	branch.name = title
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	return session

func _wait_for(done: Callable, message: String) -> bool:
	for _index in 160:
		if done.call():
			return _check(true, message)
		await create_timer(0.05).timeout
	return _check(false, message)

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
