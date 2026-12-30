extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Saves = preload("res://scripts/save_system.gd")
const World = preload("res://scripts/world_system.gd")
const HOST_TOKEN := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const ALLY_TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const THIRD_TOKEN := "cccccccccccccccccccccccccccccccccccccccccccccccc"

class ClearWorld extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

var path := "user://team-settlement-%d.json" % Time.get_ticks_usec()
var results := {}
var ids := {}
var frames := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not await _shared_village() or not _migrate_old_villages() or not _rebuild_destroyed_center():
		return
	print("TEAM_SETTLEMENT_OK shared villages, remote construction, siege lock, persisted outposts and resumed construction")
	quit(0)

func _shared_village() -> bool:
	var port_probe := PacketPeerUDP.new()
	if not _check(port_probe.bind(0, "127.0.0.1") == OK, "find a free test port"):
		return false
	var port := port_probe.get_local_port()
	port_probe.close()
	var host := _peer("Host")
	var guest := _peer("Ally")
	var third := _peer("Third")
	if not _check(host.host_named("Team town", "127.0.0.1", port, "Host", HOST_TOKEN, {}, path).is_empty()
			and guest.connect_to("127.0.0.1", port, "Ally", ALLY_TOKEN) == OK
			and third.connect_to("127.0.0.1", port, "Third", THIRD_TOKEN) == OK, "open a three-player lobby"):
		return false
	if not await _wait_for(func() -> bool: return host.lobby_state.get("rows", []).size() == 3, "stage both clients"):
		return false
	var sim: RefCounted = host.simulation
	sim.world = ClearWorld.new(1848)
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return ids.size() == 3 and frames.size() == 3, "enter the shared world"):
		return false
	var owner: String = sim.settlement_owner(ids.Host)
	var leader: Dictionary = sim.data.players[ids.Host]
	var teammate: Dictionary = sim.data.players[ids.Ally]
	var third_player: Dictionary = sim.data.players[ids.Third]
	if not _check(sim.settlement_owner(ids.Ally) == owner and sim.settlement_owner(ids.Third) == owner
			and [teammate, third_player].all(func(player: Dictionary) -> bool:
				return int(leader.spawn_x) == int(player.spawn_x) and int(leader.spawn_y) == int(player.spawn_y)),
			"all players start together with a common settlement identity"):
		return false
	_stand(leader, Vector2i(0, 2))
	_stand(teammate, Vector2i(1, 2))
	_stand(third_player, Vector2i(2, 2))
	_supply(leader, "settlement_center")
	_supply(teammate, "settlement_center")
	host.send_action("found", [])
	if not await _wait_for(func() -> bool: return results.Host == "placed", "the host places the village center"):
		return false
	guest.send_action("found", [])
	if not await _wait_for(func() -> bool: return results.Ally == "settled", "the team cannot place a duplicate center"):
		return false
	var altar: String = sim.footprint[Vector2i.ZERO]
	var second_site := Vector2i(-22, 0)
	_stand(teammate, second_site + Sim.BUILDINGS.settlement_center.entrance)
	var before_duplicate := Pack.summary(teammate.bag)
	results.Ally = ""
	guest.send_action("build", ["settlement_center", second_site])
	if not await _wait_for(func() -> bool: return results.Ally == "settled",
			"the catalog also rejects a second center while the first is under construction"):
		return false
	if not _check(not sim.footprint.has(second_site) and Pack.summary(teammate.bag) == before_duplicate,
			"rejected team center reserves no land and charges no materials"):
		return false
	_stand(teammate, Vector2i(1, 2))
	third.send_action("work", [altar])
	if not await _wait_for(func() -> bool: return results.Third == "working", "a third player helps with the center"):
		return false
	guest.send_action("work", [altar])
	if not await _wait_for(func() -> bool: return sim.data.settlements.has(owner), "the others finishes the host's center"):
		return false
	if not await _wait_for(func() -> bool:
		return (frames.Host.get("own_settlement", {}).get("owner") == owner
			and frames.Ally.get("own_settlement", {}).get("owner") == owner and frames.Third.get("own_settlement", {}).get("owner") == owner),
		"all three players receive the same village"):
		return false
	_stand(teammate, second_site + Sim.BUILDINGS.settlement_center.entrance)
	results.Ally = ""
	guest.send_action("found", [])
	if not await _wait_for(func() -> bool: return results.Ally == "settled",
			"a completed village also prevents founding a second one elsewhere"):
		return false
	if not _check(int(sim.building_counts(owner).counts.settlement_center) == 1
			and Pack.summary(teammate.bag) == before_duplicate, "one team retains a single paid village center"):
		return false
	_supply(teammate, "house")
	_stand(leader, Vector2i(6, 3))
	_stand(teammate, Vector2i(7, 3))
	guest.send_action("build", ["house", Vector2i(6, 0)])
	if not await _wait_for(func() -> bool: return results.Ally == "placed", "the guest can use the team's finished center to build a house"):
		return false
	var house: String = sim.footprint[Vector2i(6, 0)]
	host.send_action("work", [house])
	if not await _wait_for(func() -> bool: return float(sim.data.buildings[house].progress) >= 100.0, "the host completes the guest's house"):
		return false
	var building: Dictionary = sim.data.buildings[house]
	building.hp = float(building.hp) - 2.0
	_supply(teammate, "house")
	_stand(teammate, Vector2i(6, 2))
	guest.send_action("work", [house])
	if not await _wait_for(func() -> bool: return float(building.hp) >= 120.0, "allies can repair team structures"):
		return false
	var chest: String = sim.place_building(owner, "warehouse", Vector2i(9, 0), {})
	sim.data.buildings[chest].progress = 100.0
	sim.data.buildings[chest].stock.wood = 7
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[chest])
	_stand(teammate, entrance)
	_stand(third_player, entrance)
	if not await _wait_for(func() -> bool:
		return frames.Ally.get("storages", {}).has(chest) and frames.Third.get("storages", {}).has(chest),
		"the stock is shared with everyone nearby"):
		return false
	results.Third = ""
	third.send_action("stock_move", [chest, ["wood", -1], 2])
	guest.send_action("stock_move", [chest, ["wood", -1], 3])
	if not await _wait_for(func() -> bool: return (results.Ally == "withdrawn:3" and results.Third == "withdrawn:2"
			and int(sim.data.buildings[chest].stock.wood) == 2), "the common chest serves two players at once"):
		return false
	if not await _build_fence_line(host, guest, sim, leader, teammate, owner):
		return false
	var other_site := Vector2i(22, 0)
	_stand(third_player, other_site + Sim.BUILDINGS.settlement_center.entrance)
	_supply(third_player, "settlement_center")
	third.send_action("found", [])
	if not await _wait_for(func() -> bool: return results.Third == "settled" and not sim.footprint.has(other_site),
			"no player founds a separate village"):
		return false
	guest.close()
	third.close()
	host.close()
	var restored := Sim.new()
	if not _check(restored.open(0, path).is_empty() and restored.data.settlements.size() == 1
			and int(restored.building_counts(owner).counts.settlement_center) == 1,
			"reopen the world with its single village"):
		return false
	var guest_id := restored.login(2, ALLY_TOKEN, "Ally")
	var returning: Dictionary = restored.data.players[guest_id]
	_stand(returning, Vector2i(6, 2))
	var damaged: Dictionary = restored.data.buildings[house]
	damaged.hp = float(damaged.hp) - 2.0
	return _check(damaged.owner == owner and restored.settlement_owner(guest_id) == owner
			and restored.work_at(guest_id, returning, house) == "working",
			"a returning player keeps access to the shared village")

func _build_fence_line(host: Node, guest: Node, sim: RefCounted, leader: Dictionary, teammate: Dictionary, owner: String) -> bool:
	var first := Vector2i(-5, 1)
	var last := Vector2i(-3, 2)
	var cells: Array[Vector2i] = [first, Vector2i(-4, 1), Vector2i(-3, 1), last]
	var price: Dictionary = Sim.Placement.fence_cost("wood_fence", cells.size())
	leader.bag = Pack.new_bag()
	for item: String in price:
		Pack.add(leader.bag, item, int(price[item]) - 1)
	var work_cell := Vector2i(-5, 2)
	_stand(leader, work_cell)
	_stand(teammate, work_cell)
	host.send_action("fence_line", ["wood_fence", [first, last], true])
	if not await _wait_for(func() -> bool: return results.Host == "cost", "reject the entire fence when any material is missing"):
		return false
	if not _check(not sim.footprint.has(first) and not sim.footprint.has(last)
			and int(Pack.summary(leader.bag).wood) == int(price.wood) - 1, "failed placement leaves stock and terrain unchanged"):
		return false
	for item: String in price:
		Pack.add(leader.bag, item, 1)
	await create_timer(0.45).timeout
	host.send_action("fence_line", ["wood_fence", [first, last], true])
	if not await _wait_for(func() -> bool: return results.Host == "fence_placed:4", "place the four-section corner together"):
		return false
	var anchor_id: String = sim.footprint[first]
	for cell in cells:
		var segment: Dictionary = sim.data.buildings[sim.footprint[cell]]
		if not _check(segment.owner == owner and segment.fence_line == anchor_id, "all sections share the team's construction line"):
			return false
	guest.send_action("work", [anchor_id])
	if not await _wait_for(func() -> bool: return float(sim.data.buildings[anchor_id].progress) == 100.0,
			"the teammate starts building at the first cell"):
		return false
	guest.send_action("work_stop", [])
	if not await _wait_for(func() -> bool: return results.Ally == "work_stopped", "pause work after the first section"):
		return false
	var restored := Sim.new()
	if not _check(sim.save() == OK and restored.open(0, path).is_empty()
			and restored.next_fence_segment(owner, anchor_id) == sim.next_fence_segment(owner, anchor_id),
			"reload the unfinished line in the same construction order"):
		return false
	guest.send_action("work", [anchor_id])
	if not await _wait_for(func() -> bool: return sim.next_fence_segment(owner, anchor_id).is_empty(),
			"resume at the same finished section and complete the line"):
		return false
	return _check(Sim.position(teammate) == Vector2(work_cell) and Pack.summary(leader.bag).wood == 0,
			"complete all sections from one cell and only pay once")

func _migrate_old_villages() -> bool:
	var old_path := path.get_basename() + "-v12.json"
	var sim := Sim.new()
	if not _check(sim.open(1848, old_path).is_empty(), "create the migration fixture"):
		return false
	sim.data.layout = World.COMPACT_LAYOUT
	sim.world = World.new(1848, World.COMPACT_LAYOUT)
	var first := sim.login(1, HOST_TOKEN, "Host")
	var second := sim.login(2, ALLY_TOKEN, "Ally")
	var solo := sim.login(3, THIRD_TOKEN, "Solo")
	var first_center := _old_center(sim, "team_2", Vector2i.ZERO, 20.0)
	var second_center := _old_center(sim, "team_3", Vector2i(20, 0), 50.0)
	var solo_center := _old_center(sim, solo, Vector2i(45, 0), 60.0)
	var stock := sim.place_building("team_3", "warehouse", Vector2i(22, 0), {})
	sim.data.buildings[stock].progress = 100.0
	sim.data.buildings[stock].stock.stone = 17
	sim.data.players[first].team = 2
	sim.data.players[second].team = 3
	sim.data.players[solo].team = 0
	sim.data.npcs["n_solo"] = {"owner": solo, "name": "Мира", "x": 46, "y": 3, "role": "idle", "arrived": true}
	sim.data.raids_repelled = {"team_2": 1, solo: 3}
	sim.data.match_winner_team = 2
	sim.data.version = Saves.SMITH_VERSION
	for player: Dictionary in sim.data.players.values():
		player.bag = player.bag.slice(0, Pack.LEGACY_SLOT_COUNT)
	if not _check(sim.save() == OK, "write an old v12 world with two team villages and a lone player's village"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(0, old_path).is_empty(), "load an old v12 world"):
		return false
	var owner := restored.settlement_owner(first)
	var village: Dictionary = restored.data.settlements.get(owner, {})
	if not _check(restored.data.version == Saves.VERSION and int(restored.data.layout) == World.COMPACT_LAYOUT
			and restored.data.settlements.size() == 1 and village.get("outposts", []).size() == 2
			and float(village.founded_at) == 20.0
			and restored.altar_id(owner) == first_center and restored.altar_id(owner, Vector2(20, 2)) == second_center
			and restored.altar_id(owner, Vector2(45, 2)) == solo_center,
			"the oldest village leads and the other two become its outposts"):
		return false
	if not _check(restored.data.buildings.values().all(func(building: Dictionary) -> bool: return building.owner in [owner, ""])
			and restored.data.buildings[stock].stock.stone == 17 and restored.data.npcs.n_solo.owner == owner
			and int(restored.data.raids_repelled[owner]) == 3 and restored.data.raids_repelled.size() == 1
			and not restored.data.has("match_winner_team"),
			"buildings, stock, residents and raid progress move to the shared village, the old victory is forgotten"):
		return false
	var visitor: Dictionary = restored.data.players[restored.login(3, THIRD_TOKEN, "Solo")]
	_stand(visitor, Vector2i(restored.entrance_of(restored.data.buildings[stock])))
	if not _check(restored.command(3, "stock_move", [stock, ["stone", -1], 2]) == "withdrawn:2",
			"the former lone player uses the chest of another village"):
		return false
	if not _check(restored.save() == OK, "save the united world"):
		return false
	var again := Sim.new()
	return _check(again.open(0, old_path).is_empty() and again.data.settlements.size() == 1
			and again.data.settlements[owner].outposts.size() == 2 and again.altar_id(owner) == first_center,
			"loading the united world again changes nothing")

func _rebuild_destroyed_center() -> bool:
	var siege_path := path.get_basename() + "-siege.json"
	var sim := Sim.new()
	if not _check(sim.open(1848, siege_path).is_empty(), "create siege village fixture"):
		return false
	sim.world = ClearWorld.new(1848)
	var defender_id := sim.login(1, HOST_TOKEN, "Defender")
	var ally_id := sim.login(2, ALLY_TOKEN, "Ally")
	var third_id := sim.login(3, THIRD_TOKEN, "Third")
	var defender: Dictionary = sim.data.players[defender_id]
	var ally: Dictionary = sim.data.players[ally_id]
	var owner := sim.settlement_owner(defender_id)
	var entrance: Vector2i = Sim.BUILDINGS.settlement_center.entrance
	defender.spawn_x = 0
	defender.spawn_y = 0
	_stand(ally, Vector2i(-4, 2))
	_supply(defender, "campfire")
	_supply(defender, "shelter")
	_stand(defender, Vector2i(5, 2))
	var camp_cell := Vector2i(5, 1)
	if not _check(sim.build(defender_id, defender, "campfire", camp_cell) == "placed"
			and sim.build(defender_id, defender, "shelter", Vector2i(6, 1)) == "placed"
			and sim.build(defender_id, defender, "warehouse", Vector2i(7, 1)) == "found_first",
			"before the first village, permit the starter campfire and shelter"):
		return false
	var campfire: String = sim.footprint[camp_cell]
	sim.data.buildings[campfire].progress = 100.0
	sim.data.buildings[sim.footprint[Vector2i(6, 1)]].progress = 100.0
	_stand(defender, entrance)
	_supply(defender, "settlement_center")
	if not _check(sim.command(1, "found", []) == "placed", "place the team's center through the normal command"):
		return false
	var center_id: String = sim.footprint[Vector2i.ZERO]
	var center: Dictionary = sim.data.buildings[center_id]
	center.progress = 100.0
	sim.building_finished(center)
	var outpost := sim.place_building(owner, "settlement_center", Vector2i(20, 0), {})
	sim.data.buildings[outpost].progress = 100.0
	sim.building_finished(sim.data.buildings[outpost])
	var village: Dictionary = sim.data.settlements[owner].duplicate(true)
	var work := _prepare_siege_work(sim, defender_id, ally_id)
	if work.is_empty():
		return false
	if not _strike_center(sim, center_id):
		return false
	var damaged_village: Dictionary = sim.data.settlements.get(owner, {})
	if not _check(not sim.footprint.has(Vector2i.ZERO) and sim.data.buildings.has(outpost)
			and damaged_village.get("name") == village.name and damaged_village.get("founded_at") == village.founded_at
			and damaged_village.get("outposts") == village.outposts
			and _rebuild_flags(sim, defender_id, true, false) and _rebuild_flags(sim, ally_id, true, false)
			and _rebuild_flags(sim, third_id, true, false),
			"the main falls, preserving the historical outpost and settlement identity and locking construction for everyone"):
		return false
	if not _assert_siege_pause(sim, defender_id, ally_id, work, campfire):
		return false
	_supply(ally, "settlement_center")
	if not _preview_close_replacement(sim, ally_id, ally):
		return false
	_stand(ally, entrance)
	if not _check(sim.command(2, "found", []) == "placed", "an ally may replace the center at the cleared site"):
		return false
	var replacement: String = sim.footprint[Vector2i.ZERO]
	_supply(defender, "settlement_center")
	_stand(defender, Vector2i(-22, 2))
	var bag_before := Pack.summary(defender.bag)
	if not _check(sim.command(1, "build", ["settlement_center", Vector2i(-22, 0)]) == "settled"
			and Pack.summary(defender.bag) == bag_before and _rebuild_flags(sim, ally_id, true, true),
			"one unfinished replacement reserves the center without unlocking normal construction"):
		return false
	if not _check(sim.save() == OK, "save while a replacement is still under construction"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(0, siege_path).is_empty(), "reopen the interrupted village"):
		return false
	restored.world = ClearWorld.new(1848)
	defender_id = restored.login(1, HOST_TOKEN, "Defender")
	ally_id = restored.login(2, ALLY_TOKEN, "Ally")
	defender = restored.data.players[defender_id]
	ally = restored.data.players[ally_id]
	if not _check(_rebuild_flags(restored, defender_id, true, true) and restored.data.buildings.has(outpost)
			and float(restored.data.buildings[replacement].progress) == 0.0,
			"loading a completed outpost and a foundation preserves the lock"):
		return false
	if not _strike_center(restored, replacement, false):
		return false
	if not _check(_rebuild_flags(restored, ally_id, true, false) and not restored.footprint.has(Vector2i.ZERO),
			"destroying the unfinished replacement keeps the lock and releases its site"):
		return false
	_stand(defender, entrance)
	if not _check(restored.command(1, "found", []) == "placed", "the team can retry its replacement"):
		return false
	replacement = restored.footprint[Vector2i.ZERO]
	if not _check(restored.command(1, "work", [replacement]) == "working", "the player may work on the replacement"):
		return false
	restored.advance(0.25)
	var new_center: Dictionary = restored.data.buildings[replacement]
	if not _check(float(new_center.progress) > 0.0 and float(new_center.progress) < 100.0
			and _rebuild_flags(restored, ally_id, true, true), "partial player work keeps the village locked"):
		return false
	for step in 16:
		if float(new_center.progress) == 100.0:
			break
		restored.advance(0.25)
	if not _check(float(new_center.progress) == 100.0 and _rebuild_flags(restored, ally_id, false, false)
			and restored.altar_id(owner) == replacement and restored.data.buildings.has(outpost),
			"only finishing the replacement restores the main center and unlocks both allies"):
		return false
	var chest: Dictionary = restored.data.buildings[work.chest]
	for step in 48:
		if float(chest.progress) == 100.0:
			break
		restored.advance(0.25)
	return _check(float(chest.progress) == 100.0,
			"the worker queue resumes and completes the old chest without another order (progress %.1f)" % float(chest.progress))


func _prepare_siege_work(sim: RefCounted, defender_id: String, ally_id: String) -> Dictionary:
	var owner: String = sim.settlement_owner(defender_id)
	var defender: Dictionary = sim.data.players[defender_id]
	var ally: Dictionary = sim.data.players[ally_id]
	_supply(ally, "warehouse")
	var far_cell := Vector2i(-18, 0)
	if not _check(sim.build(ally_id, ally, "warehouse", far_cell) == "too_far", "placement still requires player proximity"):
		return {}
	_stand(ally, far_cell + Vector2i.DOWN * 4)
	if not _check(sim.build(ally_id, ally, "warehouse", far_cell) == "placed", "place a chest well outside the former radius"):
		return {}
	sim.data.buildings[sim.footprint[far_cell]].progress = 100.0
	var chest_cell := Vector2i(-6, 0)
	_supply(ally, "warehouse")
	_stand(ally, chest_cell + Vector2i.DOWN * 4)
	if not _check(sim.build(ally_id, ally, "warehouse", chest_cell) == "placed", "queue a chest near the resident"):
		return {}
	var chest: String = sim.footprint[chest_cell]
	var chest_entry: Vector2i = sim.entrance_of(sim.data.buildings[chest])
	sim.send_rescued_resident(owner, {"name": "Builder"}, "", chest_entry, chest_entry)
	var resident: String = sim.data.npcs.keys()[0]
	var fence_cell := Vector2i(-5, 6)
	_stand(defender, fence_cell + Vector2i.DOWN)
	var line_price := Sim.Placement.fence_cost("wood_fence", 2)
	for item: String in line_price:
		Pack.add(defender.bag, item, line_price[item])
	if not _check(sim.command(1, "fence_line", ["wood_fence", [fence_cell, fence_cell + Vector2i.RIGHT], true]) == "fence_placed:2",
			"place a two-section line before the siege"):
		return {}
	var line: String = sim.footprint[fence_cell]
	var upgrade_cell := Vector2i(3, 4)
	var fence: String = sim.place_building(owner, "wood_fence", upgrade_cell, {})
	sim.data.buildings[fence].progress = 100.0
	_stand(ally, upgrade_cell + Vector2i.DOWN)
	_supply(ally, "stone_fence")
	if not _check(sim.command(2, "upgrade_fence", [fence]) == "fence_upgrade_started"
			and sim.command(2, "work", [fence]) == "working" and sim.command(1, "work", [line]) == "working",
			"both players begin separate construction work"):
		return {}
	sim.advance(0.25)
	if not _check(sim.worker_system.routes.get(resident, {}).get("target") == chest
			and float(sim.data.buildings[chest].progress) > 0.0
			and float(sim.data.buildings[line].progress) > 0.0 and float(sim.data.buildings[fence].upgrade_progress) > 0.0,
			"the resident, the fence line and the paid upgrade all make progress before the siege"):
		return {}
	return {"chest": chest, "line": line, "fence": fence}


func _assert_siege_pause(sim: RefCounted, defender_id: String, ally_id: String, work: Dictionary, campfire: String) -> bool:
	var ally: Dictionary = sim.data.players[ally_id]
	var chest: Dictionary = sim.data.buildings[work.chest]
	var line: Dictionary = sim.data.buildings[work.line]
	var fence: Dictionary = sim.data.buildings[work.fence]
	var previous := [float(chest.progress), float(line.progress), float(fence.upgrade_progress)]
	for step in 4:
		sim.advance(0.25)
	if not _check([float(chest.progress), float(line.progress), float(fence.upgrade_progress)] == previous,
			"ongoing resident and player work pauses without losing progress"):
		return false
	var frame: Dictionary = sim.snapshot(ally_id)
	var rebuild_problem := "rebuild_center_first"
	if not _check(Sim.Placement.progression_code(frame, Sim.BUILDINGS.campfire) == rebuild_problem
			and sim.command(2, "build", ["campfire", Vector2i(7, 4)]) == rebuild_problem
			and sim.command(1, "fence_line", ["wood_fence", [Vector2i(-8, 4), Vector2i(-7, 4)], true]) == rebuild_problem
			and sim.command(1, "work", [work.line]) == rebuild_problem
			and sim.command(2, "work", [work.fence]) == rebuild_problem,
			"preview and commands refuse starter placement, fence lines and continued work during recovery"):
		return false
	_stand(ally, sim.entrance_of(chest))
	if not _check(sim.work_at(ally_id, ally, work.chest) == rebuild_problem, "an ally cannot restart the stalled chest"):
		return false
	fence.hp -= 10.0
	for item in ["log", "wood", "fiber", "firewood"]:
		sim.Pack.add(ally.bag, item, 2)
	var fence_hp := float(fence.hp)
	var upgrade_progress := float(fence.upgrade_progress)
	_stand(ally, sim.entrance_of(fence))
	if not _check(sim.work_at(ally_id, ally, work.fence) == "working", "a paused upgrade still permits repairs to its fence"):
		return false
	sim.advance(0.25)
	if not _check(float(fence.hp) > fence_hp and float(fence.upgrade_progress) == upgrade_progress,
			"repair restores fence health without advancing its paused upgrade"):
		return false
	var hearth: Dictionary = sim.data.buildings[campfire]
	hearth.hp -= 10.0
	_stand(ally, sim.entrance_of(hearth))
	if not _check(sim.work_at(ally_id, ally, campfire) == "working", "allies can still repair finished buildings"):
		return false
	var before := float(hearth.hp)
	sim.advance(0.25)
	return _check(float(hearth.hp) > before and sim.intents[defender_id].get("work_on", "").is_empty(),
			"repair applies while the interrupted fence line no longer has active work")


func _strike_center(sim: RefCounted, center: String, finished := true) -> bool:
	# The mark goes at once: a world that lost its center before game over existed still plays on and rebuilds.
	return _check(sim.npc_attack_building(Vector2(-1, 0), center, 1000.0) == "building_destroyed" and sim.data.erase("game_over") == finished,
			"a raider destroys the designated center, and only a finished one ends the game")


func _rebuild_flags(sim: RefCounted, actor: String, required: bool, placed: bool) -> bool:
	var owner: String = sim.settlement_owner(actor)
	var frame: Dictionary = sim.snapshot(actor)
	return (sim.center_rebuild_required(owner) == required and sim.center_rebuild_placed(owner) == placed
		and frame.get("center_rebuild_required") == required and frame.get("center_rebuild_placed") == placed)


func _preview_close_replacement(sim: RefCounted, ally_id: String, ally: Dictionary) -> bool:
	var cell := Vector2i(15, 3)
	_stand(ally, cell + Sim.BUILDINGS.settlement_center.entrance)
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(ally_id)
	frame.build_counts = {"warehouse": 64, "settlement_center": 1}
	if not _check(Sim.Placement.preview(sim.world, frame, ally_id, "settlement_center", cell).is_empty(),
			"preview allows replacement near a historical outpost in a large village"):
		return false
	frame.center_rebuild_placed = true
	return _check(Sim.Placement.preview(sim.world, frame, ally_id, "settlement_center", cell) == "settled",
			"preview still refuses a second replacement in a large village")

func _old_center(sim: RefCounted, owner: String, cell: Vector2i, founded_at: float) -> String:
	var id: String = sim.place_building(owner, "settlement_center", cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.data.settlements[owner] = {"owner": owner, "name": owner, "x": cell.x, "y": cell.y, "founded_at": founded_at}
	return id

func _peer(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	results[label] = ""
	session.feedback.connect(func(code: String) -> void: results[label] = code)
	session.welcomed.connect(func(id: String, _seed: int) -> void: ids[label] = id)
	session.snapshot_received.connect(func(frame: Dictionary) -> void: frames[label] = frame)
	return session

func _stand(player: Dictionary, cell: Vector2i) -> void:
	player.x = cell.x
	player.y = cell.y

func _supply(player: Dictionary, kind: String) -> void:
	var materials: Dictionary = Sim.BUILDINGS[kind].cost()
	for item: String in materials:
		Pack.add(player.bag, item, materials[item])

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 6500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("TEAM_SETTLEMENT_FAILED ", description, " feedback ", results)
		quit(1)
	return okay
