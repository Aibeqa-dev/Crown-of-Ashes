extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Network = preload("res://scripts/network_system.gd")
const RaidRules = preload("res://scripts/raid_rules.gd")
const ResidentFixture = preload("res://tests/resident_fixture.gd")
const World = preload("res://scripts/world_system.gd")
const HOST_KEY := "abababababababababababababababababababababababab"
const GUEST_KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"

var host_frame := {}
var guest_frame := {}

class SiegeWorld extends World:
	var eastern_edge := 34

	func is_walkable(cell: Vector2i) -> bool:
		return cell.x >= -12 and cell.x <= eastern_edge and absi(cell.y) <= 6 and (cell.x != 1 or absi(cell.y) <= 1)

	func resource_at(_cell: Vector2i) -> String:
		return ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var path := "user://first-raid-%s.json" % Time.get_ticks_usec()
	var network_path := path.trim_suffix(".json") + "-net.json"
	var late_path := path.trim_suffix(".json") + "-late.json"
	var siege_path := path.trim_suffix(".json") + "-siege.json"
	if not check_schedules(path) or not check_battle(path) or not check_late_altar(late_path) \
			or not check_siege(siege_path) or not await check_network(network_path):
		return
	for file in [path, network_path, late_path, siege_path]:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file + suffix))
	print("RAID_SMOKE_OK seed schedules, overdue trigger, reachable spawn, guard and player combat, siege breach and retargeting, reload, group IDs, loot and ENet snapshots")
	quit(0)

func check_schedules(path: String) -> bool:
	var days := {}
	var sizes := {}
	var minutes := {}
	for seed in [1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144, 233, 1848, 742190]:
		var sim := Sim.new()
		if not check(sim.open(seed, path).is_empty(), "open a seeded raid schedule"):
			return false
		var plan: Dictionary = sim.data.first_raid
		var day := int(plan.day)
		var minute := int(plan.minute)
		var group := int(plan.size)
		var scheduled_minutes := Calendar.minutes(float(plan.due_at) + 0.001)
		if not check(day in [4, 5] and group in [7, 8] and scheduled_minutes == (day - 1) * 1440 + minute,
				"schedule uses the selected displayed day, minute and group size"):
			return false
		days[day] = true
		sizes[group] = true
		minutes[minute] = true
	return check(days.size() == 2 and sizes.size() == 2 and minutes.size() > 2, "multiple seeds produce both days, both sizes and varied times")

func check_battle(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, path).is_empty(), "open the battle world"):
		return false
	var owner := sim.login(1, HOST_KEY, "Алёна")
	var altar := finish_building(sim, owner, "settlement_center", Vector2i.ZERO)
	var home := finish_building(sim, owner, "house", Vector2i(3, 2))
	finish_building(sim, owner, "watchtower", Vector2i(-3, 2))
	var door := sim.entrance_of(sim.data.buildings[altar])
	var player: Dictionary = sim.data.players[owner]
	move_to(player, Vector2(door))
	Pack.add(player.bag, "stone_sword", 1)
	if not check(ResidentFixture.arriving(sim, owner, "Мира") == "rescued" and not home.is_empty(), "accept a rescued resident at the settlement"):
		return false
	var guard_id: String = sim.data.npcs.keys()[0]
	for step in 32:
		sim.advance(0.25)
		if sim.data.npcs[guard_id].get("arrived", true):
			break
	if not check(sim.command(1, "resident_task", [guard_id, {"kind": "guard"}]) == "task_assigned", "assign the guard through the book command"):
		return false
	sim.data.npcs[guard_id].tool = "stone_sword"
	var due := float(sim.data.first_raid.due_at)
	var raid_id: String = sim.data.first_raid.id
	var size := int(sim.data.first_raid.size)
	sim.clock = due - 4.0
	if not check(sim.save() == OK, "persist before the attack"):
		return false
	sim = Sim.new()
	if not check(sim.open(0, path).is_empty() and is_equal_approx(float(sim.data.first_raid.due_at), due) and sim.data.first_raid.id == raid_id,
			"reload before the raid without rerolling"):
		return false
	owner = sim.login(1, HOST_KEY, "Алёна")
	player = sim.data.players[owner]
	sim.advance(1.0)
	if not check(living_members(sim, raid_id).is_empty() and sim.raid.summary().state == "scheduled", "stay quiet before the scheduled moment"):
		return false
	sim.advance(5.0)
	if not check(sim.raid.summary().state == "active" and sim.raid.summary().remaining == size, "cross the deadline in one update and spawn every bandit"):
		return false
	var members := living_members(sim, raid_id)
	var starting_cells := {}
	for id: String in members:
		var bandit: Dictionary = sim.data.bandits[id]
		var cell := Vector2i(Sim.position(bandit).round())
		if not check(bandit.raid_id == raid_id and Vector2(cell).length() > Placement.TERRITORY and not starting_cells.has(cell)
				and sim.can_move(Vector2(cell)) and not sim.world.find_path(cell, door, sim.footprint, 3000).is_empty(),
				"distinct walkable spawn outside the border with a path to the altar"):
			return false
		starting_cells[cell] = true
	var first: String = members[0]
	var initial_pos := Sim.position(sim.data.bandits[first])
	for step in 8:
		sim.advance(0.25)
	if not check(Sim.position(sim.data.bandits.get(first, {"x": INF, "y": INF})) != initial_pos, "bandits move after spawning"):
		return false
	var target: Dictionary = sim.data.bandits[first]
	var guard: Dictionary = sim.data.npcs[guard_id]
	move_to(guard, Sim.position(target))
	var old_health := float(target.health)
	for step in 8:
		sim.advance(0.25)
		if float(target.health) < old_health or not sim.data.bandits.has(first):
			break
	if not check(float(target.health) < old_health or not sim.data.bandits.has(first), "the assigned guard hits a bandit through NPC combat"):
		return false
	var victim: String = living_members(sim, raid_id)[0]
	move_to(player, Sim.position(sim.data.bandits[victim]) + Vector2(5, 0))
	if not check(player_strike(sim, player, victim) == "miss", "a player cannot hit beyond melee reach"):
		return false
	var done := ""
	for attempt in 5:
		move_to(player, Sim.position(sim.data.bandits[victim]))
		done = player_strike(sim, player, victim)
		if done == "bandit_defeated":
			break
	if not check(done == "bandit_defeated", "the player can defeat a bandit using the existing attack action"):
		return false
	var left := living_members(sim, raid_id)
	var remaining_health := {}
	for id in left:
		remaining_health[id] = float(sim.data.bandits[id].health)
	var dropped: int = sim.data.drops.size()
	if not check(dropped > 0 and sim.raid.hit(victim, 100, Sim.position(player)) == "miss" and sim.data.drops.size() == dropped,
			"each defeated bandit gives loot only once"):
		return false
	if not check(left.size() < size and left.size() > 0 and sim.save() == OK, "save a raid in progress"):
		return false
	sim = Sim.new()
	if not check(sim.open(0, path).is_empty() and sim.raid.summary().remaining == left.size() and living_members(sim, raid_id) == left,
			"reload the same living group instead of spawning a fresh group"):
		return false
	for id in left:
		if not check(is_equal_approx(float(sim.data.bandits[id].health), remaining_health[id]), "reload surviving bandits with their remaining health"):
			return false
	sim.data.bandits.other = {"raid_id": "other_raid", "x": 50, "y": 50, "health": 100.0, "max_health": 100.0, "state": "idle"}
	for id in left:
		if not check(sim.raid.hit(id, 1000, Sim.position(sim.data.bandits[id])) == "bandit_defeated", "defeat a surviving member"):
			return false
	sim.advance(0.25)
	if not check(sim.raid.summary().state == "completed" and sim.raid.summary().remaining == 0 and sim.data.bandits.has("other"),
			"complete only the scheduled group when its last member falls") or not check(sim.save() == OK, "save the victory"):
		return false
	var finished := Sim.new()
	if not check(finished.open(0, path).is_empty(), "reload the completed raid"):
		return false
	finished.advance(900.0)
	var next: Dictionary = finished.data.first_raid
	return check(next.id != raid_id and next.state == "scheduled" and int(next.wave) == 2 and int(next.size) > size \
			and float(next.due_at) >= finished.calendar_time() + 2.0 * Calendar.DAY_SECONDS - 1.0 and living_members(finished, raid_id).is_empty(),
		"a repelled raid never respawns its own group and is followed by a larger one after at least two days")

func check_late_altar(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(55, path).is_empty(), "open a second raid world"):
		return false
	var owner := sim.login(1, HOST_KEY, "Алёна")
	var altar := sim.place_building(owner, "settlement_center", Vector2i.ZERO, {})
	var plan: Dictionary = sim.data.first_raid
	sim.clock = float(plan.due_at) - 0.25
	sim.advance(0.25)
	if not check(plan.state == "awaiting_settlement" and living_members(sim, plan.id).is_empty(), "the exact deadline waits for a finished altar"):
		return false
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	sim.advance(0.25)
	return check(plan.state == "active" and plan.target == altar and sim.raid.summary().remaining == int(plan.size),
		"the delayed raid starts once with its scheduled size after the altar is ready")

func check_siege(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, path).is_empty(), "open the siege world"):
		return false
	var player_id := sim.login(1, HOST_KEY, "Алёна", {}, 1)
	var outsider_id := sim.login(2, GUEST_KEY, "Богдан", {}, 2)
	var owner := sim.settlement_owner(player_id)
	var outsider := sim.settlement_owner(outsider_id)
	var terrain := SiegeWorld.new()
	sim.world = terrain
	var player: Dictionary = sim.data.players[player_id]
	move_to(player, Vector2(2, 0))
	move_to(sim.data.players[outsider_id], Vector2(-12, 6))
	var center := finish_building(sim, owner, "settlement_center", Vector2i(4, -1))
	var house := finish_building(sim, owner, "house", Vector2i(6, -2))
	var distant_house := finish_building(sim, owner, "house", Vector2i(32, 4))
	var foreign_house := finish_building(sim, outsider, "house", Vector2i(-1, 1))
	var gate := finish_building(sim, owner, "wood_fence", Vector2i(1, 0))
	finish_building(sim, owner, "wood_fence", Vector2i(1, -1))
	finish_building(sim, owner, "wood_fence", Vector2i(1, 1))
	Pack.add(player.bag, "wood", 4)
	Pack.add(player.bag, "rope", 1)
	if not check(sim.convert_gate(owner, player, gate) == "gate_converted", "build a wide gate across the only passage"):
		return false
	var barrier: Dictionary = sim.data.buildings[gate]
	var gate_cells := Placement.building_cells(barrier)
	var entry: Vector2i = sim.entrance_of(sim.data.buildings[center])
	if not check(gate_cells.size() == 3 and sim.world.find_path(Vector2i.ZERO, entry, sim.navigation_blockers()).is_empty(),
			"the closed gate cuts off the center"):
		return false
	barrier.hp = 8.0
	sim.data.buildings[center].hp = 4.0
	sim.data.buildings[house].hp = 8.0
	var foreign_health := float(sim.data.buildings[foreign_house].hp)
	var distant_health := float(sim.data.buildings[distant_house].hp)
	var raid: Dictionary = sim.data.first_raid
	# With the short east bank, every cell inside the closed gate is in town territory.
	terrain.eastern_edge = 7
	sim.clock = float(raid.due_at) - RaidRules.SIM_STEP
	siege_step(sim)
	var spawned := living_members(sim, raid.id)
	if not check(raid.state == "active" and spawned.size() == int(raid.size)
			and spawned.all(func(id: String) -> bool: return float(sim.data.bandits[id].x) < 1.0),
			"the scheduled raiders spawn outside a fully enclosed settlement"):
		return false
	for id in spawned:
		sim.data.bandits.erase(id)
	terrain.eastern_edge = 34
	# Use a single attacker for the exact damage and cooldown assertions.
	var raider := "siege_bandit"
	sim.data.bandits[raider] = {"raid_id": raid.id, "x": 0.0, "y": 0.0, "health": RaidRules.BANDIT_HEALTH, "state": "advance"}
	sim.data.bandits.other = {"raid_id": "unrelated_raid", "x": -12, "y": -6, "health": 42.0, "state": "idle"}

	move_to(player, Vector2(0, -1))
	var health := float(player.health)
	siege_step(sim)
	if not check(float(player.health) == health - RaidRules.BANDIT_DAMAGE and float(barrier.hp) == 8.0,
			"a nearby player takes priority over the obstructing gate"):
		return false
	move_to(player, Vector2(-12, -6))
	if not check(siege_until(sim, func() -> bool: return float(barrier.hp) < 8.0) and float(barrier.hp) == 4.0,
			"the first structural swing damages the obstructing gate by four"):
		return false
	var actor: Dictionary = sim.data.bandits[raider]
	if not check(float(actor.swing_until) > sim.clock and float(actor.facing_x) > 0.0,
			"the raider faces the gate and starts the visible swing"):
		return false
	for step in 4:
		siege_step(sim)
	if not check(float(barrier.hp) == 4.0 and sim.data.buildings.has(gate), "structural swings respect the shared attack cooldown"):
		return false
	var follower := {"raid_id": raid.id, "x": 0.0, "y": -1.0, "health": RaidRules.BANDIT_HEALTH, "state": "advance",
		"attack_at": sim.clock + RaidRules.BANDIT_SWING_INTERVAL * 2.0}
	sim.data.bandits.siege_follower = follower
	if not check(siege_until(sim, func() -> bool: return not sim.data.buildings.has(gate))
			and gate_cells.all(func(cell: Vector2i) -> bool: return sim.can_move(Vector2(cell)) and not sim.navigation_blockers().has(cell)),
			"destroying the gate releases every tile of its passage"):
		return false
	if not check(siege_until(sim, func() -> bool: return not sim.data.buildings.has(center))
			and float(actor.x) > 1.0 and float(follower.x) > 1.0, "both raiders replan through the breach and the center is destroyed"):
		return false
	if not check(siege_until(sim, func() -> bool: return raid.target == house) and raid.state == "active",
			"the raid switches to another building of the same settlement"):
		return false
	var anchor := Vector2(raid.siege_origin[0], raid.siege_origin[1])
	if not check(sim.save() == OK, "save the raiders after they switch away from the destroyed center"):
		return false
	sim = Sim.new()
	if not check(sim.open(1848, path).is_empty(), "reload the siege after the center is gone"):
		return false
	sim.world = terrain
	raid = sim.data.first_raid
	var saved_anchor: Array = raid.get("siege_origin", [])
	if not check(raid.target == house and saved_anchor.size() == 2 \
			and Vector2(saved_anchor[0], saved_anchor[1]) == anchor and raid.state == "active",
			"reloading keeps the replacement objective and the original siege area"):
		return false
	if not check(siege_until(sim, func() -> bool: return raid.state == "completed")
			and not sim.data.buildings.has(house) and sim.raid.summary().remaining == 0,
			"the raid ends after the last local target is destroyed"):
		return false
	return check(float(sim.data.buildings[foreign_house].hp) == foreign_health
			and float(sim.data.buildings[distant_house].hp) == distant_health and sim.data.bandits.has("other"),
			"neither a third-party building nor a distant same-owner building nor an unrelated raid is removed")

func siege_step(sim: RefCounted) -> void:
	sim.clock += RaidRules.SIM_STEP
	sim.raid.advance(RaidRules.SIM_STEP)

func siege_until(sim: RefCounted, condition: Callable) -> bool:
	for step in 240:
		if condition.call():
			return true
		siege_step(sim)
	return condition.call()

func check_network(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, path).is_empty(), "prepare multiplayer world"):
		return false
	var owner := sim.login(1, HOST_KEY, "Алёна")
	var guest := sim.login(2, GUEST_KEY, "Богдан")
	var altar := finish_building(sim, owner, "settlement_center", Vector2i.ZERO)
	var door: Vector2i = sim.entrance_of(sim.data.buildings[altar])
	move_to(sim.data.players[owner], Vector2(door))
	move_to(sim.data.players[guest], Vector2(door + Vector2i.RIGHT))
	sim.clock = float(sim.data.first_raid.due_at) - 0.75
	if not check(sim.save() == OK, "save a network world just before the raid"):
		return false
	var probe := PacketPeerUDP.new()
	if not check(probe.bind(0, "127.0.0.1") == OK, "reserve a port for two peers"):
		return false
	var port := probe.get_local_port()
	probe.close()
	var host := session_for("RaidHost")
	var observer := session_for("RaidObserver")
	host.snapshot_received.connect(func(frame: Dictionary) -> void: host_frame = frame)
	observer.snapshot_received.connect(func(frame: Dictionary) -> void: guest_frame = frame)
	observer.lobby_updated.connect(func(_state: Dictionary) -> void: observer.enter_running_world(), CONNECT_ONE_SHOT)
	if not check(host.host_named("Деревня", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path, 1848).is_empty()
			and host.confirm_host_start() and observer.connect_to("127.0.0.1", port, "Богдан", GUEST_KEY) == OK, "start a host and join with a second client"):
		return false
	var deadline := Time.get_ticks_msec() + 6500
	while Time.get_ticks_msec() < deadline and not matching_raid():
		await process_frame
	if not check(matching_raid(), "both peers see the same active raid ID, remaining count and bandit IDs"):
		return false
	var defeated: String = raid_members(host_frame)[0]
	var after := int(host_frame.raid.remaining) - 1
	var authority: RefCounted = host.simulation
	if not check(authority.raid.hit(defeated, 1000, Sim.position(authority.data.bandits[defeated])) == "bandit_defeated", "the host removes one bandit"):
		return false
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and (not matching_raid() or int(host_frame.raid.remaining) != after):
		await process_frame
	if not check(matching_raid() and int(host_frame.raid.remaining) == after and not guest_frame.bandits.has(defeated),
			"both peers remove the same bandit and decrement the counter"):
		return false
	observer.close()
	host.close(false)
	return true

func matching_raid() -> bool:
	if host_frame.get("raid", {}).get("state") != "active" or guest_frame.get("raid", {}).get("state") != "active":
		return false
	var host_members := raid_members(host_frame)
	var guest_members := raid_members(guest_frame)
	return host_frame.raid.id == guest_frame.raid.id and host_frame.raid.remaining == guest_frame.raid.remaining \
		and host_members.size() == int(host_frame.raid.remaining) and host_members == guest_members

func raid_members(frame: Dictionary) -> Array[String]:
	var members: Array[String] = []
	for id: String in frame.bandits:
		if frame.bandits[id].get("raid_id") == frame.raid.id:
			members.append(id)
	members.sort()
	return members

func session_for(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	return session

func player_strike(sim: RefCounted, player: Dictionary, victim: String) -> String:
	sim.clock += 0.7
	player.stamina = 100.0
	return sim.command(1, "attack", [Vector2.DOWN, victim])

func finish_building(sim: RefCounted, owner: String, kind: String, cell: Vector2i) -> String:
	var id: String = sim.place_building(owner, kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func living_members(sim: RefCounted, raid_id: String) -> Array[String]:
	var ids: Array[String] = []
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.raid_id == raid_id and float(bandit.health) > 0.0:
			ids.append(id)
	ids.sort()
	return ids

func move_to(actor: Dictionary, point: Vector2) -> void:
	actor.x = point.x
	actor.y = point.y

func check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("RAID_SMOKE_FAILED ", label)
		quit(1)
	return ok
