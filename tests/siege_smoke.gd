extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")

class SiegeWorld extends World:
	var mountain := Vector2i.MAX

	func _terrain_value(cell: Vector2i) -> int:
		return Tile.MOUNTAIN if cell == mountain else Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

var save_path := "user://siege-%d.json" % Time.get_ticks_usec()
var sim: RefCounted
var ids := {}
var responses := {}
var host: Node
var ally: Node
var rival: Node
var defending_owner: String
var opposing_owner: String
var attacker: Dictionary
var defender: Dictionary

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not await _start_world() or not await _swords_and_repair():
		return
	host.set_physics_process(false)
	if not _arrows() or not _settlement_loss() or not _loot_after_reload() or not _camp_bow():
		return
	rival.close()
	ally.close()
	host.close(false)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("SIEGE_SMOKE_OK ENet damage and repair, arrows and cover, wide gates, construction, legacy outposts, rebuilt altar and saved stock loot")
	quit(0)

func _start_world() -> bool:
	var socket := PacketPeerUDP.new()
	if not _check(socket.bind(0, "127.0.0.1") == OK, "find a test port"):
		return false
	var port := socket.get_local_port()
	socket.close()
	host = _peer("Host")
	ally = _peer("Ally")
	rival = _peer("Rival")
	if not _check(host.host_named("Siege", "127.0.0.1", port, "Host", "a".repeat(48), {}, save_path, 1848, 2).is_empty()
			and ally.connect_to("127.0.0.1", port, "Ally", "b".repeat(48), {}, Callable(), 2) == OK
			and rival.connect_to("127.0.0.1", port, "Rival", "c".repeat(48), {}, Callable(), 3) == OK, "open the three-player lobby"):
		return false
	if not await _wait_for(func() -> bool: return host.lobby_state.get("rows", []).size() == 3, "receive the lobby roster"):
		return false
	sim = host.simulation
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return ids.size() == 3, "log in the host and both clients"):
		return false
	sim.world = SiegeWorld.new(1848)
	sim.last_save = INF
	defending_owner = sim.settlement_owner(ids.Host)
	opposing_owner = sim.settlement_owner(ids.Rival)
	attacker = sim.data.players[ids.Rival]
	defender = sim.data.players[ids.Ally]
	return true

func _swords_and_repair() -> bool:
	var fence := _building(defending_owner, "wood_fence", Vector2i(2, 0))
	var own_fence := _building(opposing_owner, "wood_fence", Vector2i(0, 2))
	var unfinished := _building(defending_owner, "wood_fence", Vector2i(3, 0), 45.0)
	var record: Dictionary = sim.data.buildings[fence]
	record.fence_line = fence
	record.fence_step = 0
	sim.data.buildings[unfinished].fence_line = fence
	sim.data.buildings[unfinished].fence_step = 1
	var maximum := float(record.hp)
	_stand(attacker, Vector2.ZERO)
	_stand(defender, Vector2(sim.entrance_of(record)))
	attacker.bag[0] = {"item": "stone_sword", "qty": 1}
	if not await _action(rival, "attack", [Vector2.DOWN, own_fence], "building_allied"):
		return false
	if not _check(float(sim.data.buildings[own_fence].hp) == maximum
			and Pack.remaining_durability(attacker.bag[0]) == Items.weapon_max_uses("stone_sword"), "protect allied structures and the unused weapon"):
		return false
	if not _check(sim.attack(ids.Ally, defender, Vector2.LEFT, fence) == "building_allied"
			and sim.attack(ids.Rival, attacker, Vector2.RIGHT, fence) == "building_hit"
			and is_equal_approx(float(record.hp), maximum - Items.melee_damage("stone_sword")),
			"reject a teammate and deal the normal sword damage to an enemy fence"):
		return false
	if not await _wait_for(func() -> bool: return sim.clock >= float(sim.intents[ids.Rival].get("attack", 0.0)),
			"wait for the server to reopen the attack cooldown"):
		return false
	if not await _action(rival, "attack", [Vector2.RIGHT, fence], "building_hit"):
		return false
	if not await _action(rival, "work", [fence], "denied"):
		return false
	var damaged := float(record.hp)
	if not await _action(ally, "work", [fence], "working"):
		return false
	if not await _wait_for(func() -> bool: return float(record.hp) > damaged, "repair the damaged team fence through ENet"):
		return false
	if not _check(float(sim.data.buildings[unfinished].progress) == 45.0, "repair the clicked segment before building another section of its line"):
		return false
	if not await _action(ally, "work_stop", [], "work_stopped"):
		return false
	attacker.equipped = 7
	if not _check(sim.attack(ids.Rival, attacker, Vector2.RIGHT, fence) == "building_weapon_required", "require a weapon to damage a structure"):
		return false
	attacker.equipped = 0
	return true

func _arrows() -> bool:
	_stand(attacker, Vector2(0, 4))
	attacker.stamina = 100.0
	attacker.morale = 100.0
	attacker.bag[0] = {"item": "bow", "qty": 1, "durabilities": [4]}
	var blocker := _building(defending_owner, "wood_fence", Vector2i(4, 4))
	var gate := _building(defending_owner, "wood_fence", Vector2i(8, 4))
	var cover: Dictionary = sim.data.buildings[blocker]
	var target: Dictionary = sim.data.buildings[gate]
	var gate_health := float(target.hp)
	cover.gate_axis = "z"
	target.gate_axis = "x"
	target.gate_span = Placement.WIDE_GATE_SPAN
	var cells := Placement.building_cells(target)
	for cell: Vector2i in cells:
		sim.footprint[cell] = gate
	if not _check(sim.attack(ids.Rival, attacker, Vector2.RIGHT, gate) == "no_arrows"
			and Pack.remaining_durability(attacker.bag[0]) == 4, "an empty quiver leaves the bow untouched"):
		return false
	Pack.add(attacker.bag, "arrow", 4)
	if not _check(sim.attack(ids.Rival, attacker, Vector2.RIGHT, gate) == "miss" and float(target.hp) == gate_health,
			"a closed gate blocks the shot"):
		return false
	cover.gate_open = true
	sim._sync_gate_passage(cover)
	sim.world.mountain = Vector2i(5, 4)
	if not _check(sim.attack(ids.Rival, attacker, Vector2.RIGHT, gate) == "miss" and float(target.hp) == gate_health,
			"a mountain blocks a shot through an open gate"):
		return false
	sim.world.mountain = Vector2i.MAX
	if not _check(sim.attack(ids.Rival, attacker, Vector2.LEFT, gate) == "miss"
			and Pack.remaining_durability(attacker.bag[0]) == 1 and Pack.summary(attacker.bag).arrow == 1,
			"shots consume ammo and durability even when the aim misses"):
		return false
	if not _check(sim.attack(ids.Rival, attacker, Vector2.RIGHT, gate) == "building_hit"
			and float(target.hp) == gate_health - Items.BOW_DAMAGE and attacker.bag[0].is_empty()
			and Pack.summary(attacker.bag).arrow == 0, "the bow's final shot hits at range and uses the last arrow"):
		return false
	target.gate_open = true
	sim._sync_gate_passage(target)
	sim.navigation_blockers()
	if not _check(sim.npc_attack_building(Vector2(9, 2.8), gate, 200.0) == "building_destroyed"
			and cells.all(func(cell: Vector2i) -> bool:
				return not sim.footprint.has(cell) and not sim.open_gate_cells.has(cell) and not sim.navigation_blockers().has(cell))
			and sim.data.buildings.has(blocker), "destroy exactly the wide gate and clear all three indexed cells"):
		return false
	Pack.add_to_slot(attacker.bag, "bow", 1, 0)
	Pack.add(attacker.bag, "arrow", 2)
	attacker.stamina = 100.0
	_stand(defender, Vector2(9, 7))
	_stand(attacker, Vector2(1, 7))
	defender.health = 100.0
	return _check(sim.attack(ids.Rival, attacker, Vector2.RIGHT, ids.Ally) == "hit"
		and float(defender.health) == 100.0 - Items.BOW_DAMAGE, "hit a player beyond melee range")

func _camp_bow() -> bool:
	_stand(attacker, Vector2(1, 7))
	attacker.stamina = 100.0
	attacker.morale = 100.0
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		if not bandit.has("camp_id") or float(bandit.health) <= Items.BOW_DAMAGE:
			continue
		bandit.x = 6.0
		bandit.y = 7.0
		var health := float(bandit.health)
		var result: String = sim.attack(ids.Rival, attacker, Vector2.RIGHT, id)
		return _check(result == "bandit_hit" and float(bandit.health) == health - Items.BOW_DAMAGE,
			"hit a camp guard beyond melee range (received %s)" % result)
	return _check(false, "find an existing camp guard")

func _settlement_loss() -> bool:
	var center := _building(defending_owner, "settlement_center", Vector2i(12, 4))
	var outpost := _building(defending_owner, "settlement_center", Vector2i(25, 4))
	var surviving_house := _building(defending_owner, "house", Vector2i(24, 5))
	var home := _building(defending_owner, "player_house", Vector2i(29, 8))
	defender.home_building = home
	var destination: Vector2i = sim.entrance_of(sim.data.buildings[surviving_house])
	if not _check(sim.send_rescued_resident(defending_owner, {"name": "Arriving"}, surviving_house,
			Vector2i(20, 6), destination) == "rescued", "give a resident a route with a coordinate target"):
		return false
	var resident: String = sim.data.npcs.keys().back()
	var unfinished := _building(defending_owner, "wood_fence", Vector2i(14, 6), 45.0)
	var remaining_section := _building(defending_owner, "wood_fence", Vector2i(15, 6), 0.0)
	for section: String in [unfinished, remaining_section]:
		sim.data.buildings[section].fence_line = unfinished
		sim.data.buildings[section].fence_step = 0 if section == unfinished else 1
		sim.worker_system.queue_construction(section)
	_stand(defender, Vector2(sim.entrance_of(sim.data.buildings[unfinished])))
	if not _check(sim.work_at(ids.Ally, defender, unfinished) == "working"
			and sim.npc_attack_building(Vector2(14, 7), unfinished, 200.0) == "building_destroyed"
			and not sim.intents[ids.Ally].has("work_on") and not sim.worker_system.construction_sites.has(unfinished)
			and sim.worker_system.routes[resident].target is Vector2i
			and sim.next_fence_segment(defending_owner, unfinished) == remaining_section,
			"remove a damaged construction site without deleting its fence line or leaving work assigned to it"):
		return false
	if not _check(sim.npc_attack_building(Vector2(14.75, 4), center, 200.0) == "building_destroyed"
			and sim.altar_id(defending_owner) == outpost and Sim.position(sim.data.settlements[defending_owner]) == Vector2(12, 4)
			and sim.center_rebuild_required(defending_owner) and not sim.center_rebuild_placed(defending_owner),
			"hit the near edge of a 2x2 center and preserve the outpost without promoting it"):
		return false
	if not _check(sim.npc_attack_building(Vector2(27, 4), outpost, 200.0) == "building_destroyed"
			and sim.center_rebuild_required(defending_owner) and sim.altar_id(defending_owner).is_empty()
			and sim.data.buildings.has(surviving_house), "lose the final altar and retain the settlement and surviving buildings"):
		return false
	if not _check(sim.npc_attack_building(Vector2(29, 10), home, 1000.0) == "building_destroyed"
			and not defender.has("home_building")
			and sim.npc_attack_building(Vector2(24, 6), surviving_house, 200.0) == "building_destroyed"
			and sim.data.npcs.has(resident) and not sim.data.npcs[resident].has("home"),
			"destroy homes without leaving a stale respawn point or removing the resident"):
		return false
	sim.respawn(ids.Ally, defender)
	_stand(defender, Vector2(25, 6))
	for item: String in Sim.BUILDINGS.settlement_center.cost():
		Pack.add(defender.bag, item, int(Sim.BUILDINGS.settlement_center.cost()[item]))
	if not _check(sim.found(ids.Ally, defender) == "placed", "found a replacement on the freed settlement site"):
		return false
	var replacement: String = sim.footprint[Vector2i(25, 4)]
	sim.data.buildings[replacement].progress = 100.0
	sim.building_finished(sim.data.buildings[replacement])
	return _check(sim.altar_id(defending_owner) == replacement and not sim.center_rebuild_required(defending_owner),
		"reuse the original settlement ownership and unlock construction after completing the replacement")

func _loot_after_reload() -> bool:
	var chest := _building(defending_owner, "chest", Vector2i(27, 7))
	var stock: Dictionary = sim.data.buildings[chest].stock
	stock.wood = 7
	stock[Items.stock_key("stone_sword", 13)] = 1
	var resident_id: String = sim.data.npcs.keys().back()
	var resident: Dictionary = sim.data.npcs[resident_id]
	sim.worker_system.jobs.prepare(resident)
	_stand(resident, Vector2(27, 9))
	resident.bag = Pack.new_bag()
	for index in Pack.SLOT_COUNT:
		Pack.add_to_slot(resident.bag, "stone", Pack.STACK_LIMIT, index)
	resident.cargo = {"rope": 2}
	resident.task = {"kind": "transfer", "item": "rope", "source": "", "destination": chest}
	while sim.data.drops.size() < Sim.MAX_GROUND_PILES:
		sim.drop_materials(Vector2(40, 12), {"stone": 1})
	if not _check(sim.npc_attack_building(Vector2(27, 8), chest, 200.0) == "building_destroyed"
			and sim.data.siege_loot[chest].stock.wood == 7 and resident.cargo.is_empty() and resident.task.is_empty()
			and sim.data.siege_loot["%s:%s" % [chest, resident_id]].stock.rope == 2 and sim.save() == OK,
			"retain the stock and a full-bag resident's redirected cargo when all ground piles are taken"):
		return false
	var loaded := Sim.new()
	if not _check(loaded.open(1848, save_path).is_empty() and not loaded.data.buildings.has(chest)
			and loaded.altar_id(defending_owner) == sim.altar_id(defending_owner), "reopen the live world without the destroyed chest"):
		return false
	loaded.world = SiegeWorld.new(1848)
	loaded.last_save = INF
	for _slot in 3:
		loaded.data.drops.erase(loaded.data.drops.keys().front())
	loaded.advance(0.25)
	var piles: Array = loaded.data.drops.values().filter(func(drop: Dictionary) -> bool: return Sim.position(drop) == Vector2(27, 7))
	return _check(piles.size() == 2 and not loaded.data.siege_loot.has(chest)
		and piles.any(func(drop: Dictionary) -> bool: return drop.item == "wood" and int(drop.qty) == 7)
		and piles.any(func(drop: Dictionary) -> bool: return drop.item == "stone_sword" and Pack.remaining_durability(drop) == 13)
		and loaded.data.drops.values().any(func(drop: Dictionary) -> bool:
			return drop.item == "rope" and int(drop.qty) == 2 and Sim.position(drop) == Vector2(27, 9)),
		"release the persisted overflow once with its original amounts and remaining durability")

func _building(owner: String, kind: String, cell: Vector2i, progress := 100.0) -> String:
	var id: String = sim.place_building(owner, kind, cell, {})
	var record: Dictionary = sim.data.buildings[id]
	record.progress = progress
	if progress >= 100.0:
		sim.building_finished(record)
	return id

func _peer(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var peer := Network.new()
	peer.name = "Session"
	branch.add_child(peer)
	peer.welcomed.connect(func(id: String, _seed: int) -> void: ids[label] = id)
	peer.feedback.connect(func(result: String) -> void: responses[label] = result)
	if label != "Host":
		peer.lobby_updated.connect(func(_state: Dictionary) -> void: peer.enter_running_world(), CONNECT_ONE_SHOT)
	return peer

func _action(peer: Node, name: String, arguments: Array, expected: String) -> bool:
	var label: String = peer.get_parent().name
	responses[label] = ""
	peer.send_action(name, arguments)
	if not await _wait_for(func() -> bool: return responses[label] != "", "%s feedback for %s (%s)" % [name, label, expected]):
		return false
	return _check(responses[label] == expected, "%s returned %s, expected %s" % [name, responses[label], expected])

func _wait_for(condition: Callable, message: String) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), message)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		printerr("SIEGE_SMOKE_FAILED ", message)
		quit(1)
	return condition

func _stand(actor: Dictionary, point: Vector2) -> void:
	actor.x = point.x
	actor.y = point.y
