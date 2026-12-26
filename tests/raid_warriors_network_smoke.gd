extends "res://tests/siege_network_smoke.gd"
## Two players against the new raiders over ENet: both see the shield, the aim, the arrow, the torch and the fire.
## godot --headless --path . -s tests/raid_warriors_network_smoke.gd -- --port=24698

const Warriors = preload("res://scripts/raid_warriors.gd")

func _run() -> void:
	var port := 24698
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
	var host := _session("Host")
	var guest := _session("Guest")
	var seen := {"host": {}, "guest": {}}
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest.welcomed.connect(func(id: String, _seed: int) -> void: guest_id = id)
	host.snapshot_received.connect(func(frame: Dictionary) -> void:
		host_frame = frame
		_note(frame, seen.host))
	guest.snapshot_received.connect(func(frame: Dictionary) -> void:
		guest_frame = frame
		_note(frame, seen.guest))
	var path := "user://warriors-net-%d.json" % Time.get_ticks_usec()
	_check(host.host_named("Набег", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty(), "A host")
	_check(guest.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "A guest")
	await _wait_for(func() -> bool: return not guest.lobby_state.is_empty(), "The guest waits in the room")
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return not guest_frame.is_empty() and not host_frame.is_empty(), "Both are in the world"):
		_finish()
		return
	var sim: RefCounted = host.simulation
	Worlds.settle(sim, host_id, 4, "oakwood")
	for id: String in sim.data.npcs.keys():
		sim.data.npcs.erase(id)
	sim.calendar_offset += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	await _wait_for(func() -> bool: return guest_frame.get("raid", {}).get("state", "") == "active", "The raid begins for the guest")
	for id: String in sim.data.bandits.keys():
		if not sim.data.bandits[id].variant in ["shieldman", "arsonist", "bowman"] and sim.data.bandits[id].get("raid_id", "") != "":
			sim.data.bandits.erase(id)
	var kinds := {}
	for id: String in sim.data.bandits:
		if sim.data.bandits[id].get("raid_id", "") != "":
			kinds[sim.data.bandits[id].variant] = id
			sim.data.bandits[id].health = 5000.0
			sim.data.bandits[id].max_health = 5000.0
	_check(kinds.size() == 3, "All three kinds have come")
	var met := func(who: String, what: String) -> bool: return seen[who].has(what)
	await _wait_for(func() -> bool:
		_guard(sim)
		return ["host", "guest"].all(func(who: String) -> bool: return met.call(who, "arrow") and met.call(who, "torch")), "Both see an arrow and a torch in the air", 1400)
	for id: String in seen.guest.get("arrow", {}):
		if seen.host.arrow.has(id):
			_check(seen.host.arrow[id] == seen.guest.arrow[id], "The arrow flies the same way for both")
	await _wait_for(func() -> bool:
		_guard(sim)
		return met.call("host", "fire") and met.call("guest", "fire"), "Both see the house burn")
	# The guest strikes the shield, then the back. Everybody stands still for that.
	var foe: Dictionary = sim.data.bandits[kinds.shieldman]
	for id: String in sim.data.bandits.keys():
		if id != kinds.shieldman and sim.data.bandits[id].get("raid_id", "") != "":
			sim.data.bandits.erase(id)
	var strike := func(front: bool) -> void:
		var side := Vector2(foe.facing_x, foe.facing_y) * (1.0 if front else -1.0)
		var place: Vector2 = Sim.position(foe) + side
		sim.data.players[guest_id].x = place.x
		sim.data.players[guest_id].y = place.y
		sim.raid.hit(kinds.shieldman, 100.0, place, true)
	strike.call(true)
	await _wait_for(func() -> bool: return guest_frame.get("bandits", {}).get(kinds.shieldman, {}).get("blocked", false), "The guest sees the block")
	var before := float(foe.health)
	strike.call(false)
	_check(before - float(foe.health) >= 99.0, "The back is open")
	sim.raid.hit(kinds.shieldman, 100000.0, Sim.position(foe), true)
	await _wait_for(func() -> bool: return guest_frame.get("raid", {}).get("repelled", false), "The guest hears that the raid is repelled")
	for suffix: String in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("RAID_WARRIORS_NETWORK")
	_finish()

func _note(frame: Dictionary, seen: Dictionary) -> void:
	for missile: Dictionary in frame.get("raid", {}).get("missiles", []):
		seen.get_or_add(missile.kind, {})[missile.id] = [missile.from, missile.to]
	for building: Dictionary in frame.get("buildings", {}).values():
		if building.has("burning"):
			seen.fire = true
