extends "res://tests/checks_strict.gd"

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Animals = preload("res://scripts/wildlife_catalog.gd")
const Wildlife = preload("res://scripts/wildlife_system.gd")
const ClientScene = preload("res://Client.tscn")
const Network = preload("res://scripts/network_system.gd")
const ResidentFixture = preload("res://tests/resident_fixture.gd")
const World = preload("res://scripts/world_system.gd")
const NONE := Vector2i(1000000, 1000000)
const OWNER_KEY := "abababababababababababababababababababababababab"
const HOST_KEY := "babababababababababababababababababababababababa"

class ConstructionWorld extends World:
	func _terrain_value(cell: Vector2i) -> int:
		return Tile.WATER if cell == Vector2i(0, 3) else Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

class ResourceOrderWorld extends World:
	var sources := {}
	var quantities := {}
	var water := {}

	func _terrain_value(cell: Vector2i) -> int:
		return Tile.WATER if water.has(cell) else Tile.PLAIN

	func resource_at(cell: Vector2i) -> String:
		return sources.get(cell, "")

	func resource_amount(cell: Vector2i, kind: String) -> int:
		return int(quantities.get(cell, 1)) if sources.get(cell) == kind else 0

class StationaryWildlife extends Wildlife:
	func _init(game: RefCounted) -> void:
		super(game)

	func advance(_delta: float) -> void:
		pass

var sim: RefCounted
var client: Node
var player: Dictionary
var owner := ""
var altar := ""
var chest := ""
var kitchen := ""
var tailor := ""
var garden := ""
var origin: Vector2i
var save_path: String

func _run() -> void:
	if not test_resident_equipment() or not test_automatic_construction() or not test_resource_orders():
		return
	var session := Network.new()
	root.add_child(session)
	client = ClientScene.instantiate()
	client.bind(session, {"lang": "ru", "skip-prologue": true})
	root.add_child(client)
	save_path = "user://resident-work-qa-%s.json" % Time.get_ticks_usec()
	if not _check(session.host_solo("Лада", OWNER_KEY, {}, save_path).is_empty(), "open an isolated world"):
		return
	session.set_physics_process(false)
	await process_frame
	owner = client.own_id
	sim = session.simulation
	player = sim.data.players[owner]
	origin = Vector2i(player.spawn_x, player.spawn_y)
	altar = placed("settlement_center")
	chest = placed("warehouse")
	kitchen = placed("kitchen")
	tailor = placed("tailor")
	garden = placed("garden")
	if not _check(not "" in [altar, chest, kitchen, tailor, garden, placed("house"), placed("house"), placed("builder_hut")], "place the settlement fixtures on reachable map tiles"):
		return
	var stock: Dictionary = sim.data.buildings[chest].stock
	stock.merge({"stone_sword": 1, "water": 1, "herbs": 3, "rope": 1, "leather": 1, "seeds": 2, "wood": 6})
	stand(altar)
	if not _check(ResidentFixture.arriving(sim, sim.settlement_owner(owner), "Мира") == "rescued", "send the first rescued resident to their home"):
		return
	var hunter: String = sim.data.npcs.keys()[0]
	report_frame()
	if not _check(not client.frame.resident_book.residents.has(hunter), "the new resident is still on the way"):
		return
	if not _check(ResidentFixture.arriving(sim, sim.settlement_owner(owner), "Вера") == "rescued", "send the second rescued resident to their home"):
		return
	var worker: String = sim.data.npcs.keys()[1]
	if not until(func() -> bool: return sim.data.npcs[worker].get("arrived", true) and sim.data.npcs[hunter].get("arrived", true), 30, "both residents arrive at the altar"):
		return
	for id: String in [hunter, worker]:
		if not _check(action("resident_gear", [id, false]) == "gear_disabled",
				"reserve the supplied leather for the explicit workshop and delivery orders"):
			return
	report_frame()
	client._play_key(client.settings.key("settlement"))
	if not _check(client.panel == "resident_book" and client.resident_book.data.residents.has(hunter), "open the interactive book with the normal binding"):
		return
	var animal := nearby_pig()
	if not _check(animal != NONE, "a real seed-generated pig is reachable"):
		return
	if not _check(task(hunter, {"kind": "hunt", "item": "raw_meat", "source": "pig", "destination": chest,
			"cell": [animal.x, animal.y], "radius": 17, "amount": 2}) == "task_assigned",
			"accept a legacy hunt request with species, area and storage"):
		return
	client.toggle_panel("")
	if not until(func() -> bool: return int(stock.get("raw_meat", 0)) >= 2 and int(stock.get("pig_hide", 0)) >= 1,
			125, "the hunter takes a weapon, kills a wild pig and delivers meat and hide"):
		return
	if not _check(sim.data.npcs[hunter].tool == "stone_sword", "the hunter equipped a weapon drawn from stock"):
		return
	if not _check(task(worker, {"kind": "transfer", "item": "raw_meat", "source": chest, "destination": kitchen, "amount": 2}) != "task_assigned",
			"a workshop keeps nothing, so nobody carries supplies there"):
		return
	stand(kitchen)
	Pack.add(player.bag, "herbs", 1)
	var meat := int(stock.raw_meat)
	if not _check(action("craft", ["roast_meat", kitchen]) == "crafted:roast_meat"
			and int(sim.data.buildings[chest].stock.raw_meat) == meat - int(Pack.RECIPES.roast_meat.raw_meat),
			"cook in the kitchen with meat from the warehouse"):
		return
	stock = sim.data.buildings[chest].stock
	stand(altar)
	if not _check(task(worker, {"kind": "craft", "item": "leather", "source": tailor, "destination": chest}) == "task_assigned", "order the processing of hunted hide"):
		return
	if not test_production_save(worker):
		return
	if not until(func() -> bool: return int(stock.get("leather", 0)) == 2, 40, "process the pig hide into leather at the tailor"):
		return
	if not _check(task(worker, {"kind": "craft", "item": "leather_clothing", "source": tailor, "destination": hunter}) == "task_assigned", "order clothing for the hunter"):
		return
	if not until(func() -> bool: return sim.data.npcs[hunter].get("clothing") == "leather_clothing", 50, "deliver and equip the crafted clothing"):
		return
	report_frame()
	if not _check(client.frame.npcs.get(hunter, {}).get("clothing") == "leather_clothing", "publish worn clothing to the world renderer"):
		return
	if not _check(task(worker, {"kind": "farm", "item": "herbs", "target": garden, "destination": chest, "mode": "cycle"}) == "task_assigned", "assign the garden cycle"):
		return
	if not until(func() -> bool: return not sim.data.buildings[garden].get("crop", {}).is_empty(), 35, "the farmer plants using supplied seeds"):
		return
	sim.data.buildings[garden].crop.ready_at = sim.clock
	if not until(func() -> bool: return int(stock.get("herbs", 0)) >= 5, 35, "the farmer harvests and delivers the crop"):
		return
	if not test_construction(hunter):
		return
	stand(altar)
	if not test_reload():
		return
	session.close(false)
	if not await test_network_job(session, worker):
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("RESIDENT_WORK_OK resource orders, equipment, weapon durability, book, hunt, workshops, farming, construction and ENet job authority")
	quit(0)

func test_resident_equipment() -> bool:
	var game := Sim.new()
	var path := "user://resident-equipment-%s.json" % Time.get_ticks_usec()
	if not _check(game.open(1848, path).is_empty(), "open the resident equipment world"):
		return false
	var terrain := ResourceOrderWorld.new(1848)
	game.world = terrain
	game.last_save = INF
	var actor := game.login(1, OWNER_KEY, "Equipment owner")
	var center := finish_fixture(game, actor, "settlement_center", Vector2i.ZERO)
	var storage := finish_fixture(game, actor, "warehouse", Vector2i(-3, 4))
	var entrance: Vector2i = game.entrance_of(game.data.buildings[center])
	game.data.players[actor].merge({"x": entrance.x, "y": entrance.y}, true)
	var start := Vector2i(2, 6)
	game.send_rescued_resident(game.settlement_owner(actor), {"name": "Hunter"}, "", start, start)
	var id: String = game.data.npcs.keys()[0]
	game.advance(0.25)
	if not _check(game.data.npcs[id].get("auto_gear") == true, "new residents have self-equipment enabled by default"):
		return false
	var stock: Dictionary = game.data.buildings[storage].stock
	stock.merge({"wood": 1, "stone": 2})
	game.data.animals = {
		"first": test_pig(Vector2i(7, 7)),
		"second": test_pig(Vector2i(8, 8)),
		"third": test_pig(Vector2i(9, 9)),
	}
	game.wildlife = StationaryWildlife.new(game)
	if not _check(game.command(1, "resident_gear", [id, false]) == "gear_disabled"
			and game.command(1, "resident_task", [id, {"kind": "hunt", "item": "raw_meat", "amount": 9}]) == "task_assigned"
			and game.save() == OK, "save a hunt with self-equipment explicitly disabled"):
		return false
	game = Sim.new()
	if not _check(game.open(1848, path).is_empty(), "reload the equipment setting and hunt"):
		return false
	game.world = terrain
	game.last_save = INF
	game.wildlife = StationaryWildlife.new(game)
	var resident: Dictionary = game.data.npcs[id]
	stock = game.data.buildings[storage].stock
	if not advance_orders(game, func() -> bool: return resident.get("job_status") == "missing_tool", 10,
			"wait for a weapon with crafting disabled after reload"):
		return false
	if not _check(resident.auto_gear == false and resident.tool.is_empty() and stock.wood == 1 and stock.stone == 2,
			"preserve the disabled setting and leave recipe materials in storage"):
		return false
	if not _check(game.login(1, OWNER_KEY, "Equipment owner") == actor
			and game.command(1, "resident_gear", [id, true]) == "gear_enabled",
			"reenable self-equipment for the same resident"):
		return false
	if not advance_orders(game, func() -> bool: return resident.tool == "stone_knife", 30,
			"craft a hunting knife from local stock despite the unavailable clothing"):
		return false
	if not _check(int(stock.get("wood", 0)) == 0 and int(stock.get("stone", 0)) == 0
			and int(Pack.summary(resident.bag).get("wood", 0)) == 0 and int(Pack.summary(resident.bag).get("stone", 0)) == 0,
			"consume exactly the knife recipe materials"):
		return false
	if not test_hunting_durability(game, id, resident):
		return false
	var cancellation: String = game.command(1, "resident_cancel", [id])
	if not _check(cancellation in ["task_cancelled", "task_pending"], "cancel the hunt before testing clothing"):
		return false
	finish_fixture(game, actor, "tailor", Vector2i(-5, 5))
	stock.merge({"cloth": 3, "rope": 1})
	if not advance_orders(game, func() -> bool: return resident.clothing == "clothing", 45,
			"craft and equip clothing at a local tailor without an explicit craft order"):
		return false
	if not _check(int(stock.get("cloth", 0)) == 0 and int(stock.get("rope", 0)) == 0
			and int(Pack.summary(resident.bag).get("cloth", 0)) == 0 and int(Pack.summary(resident.bag).get("rope", 0)) == 0,
			"consume the clothing recipe materials"):
		return false
	if not test_worn_stock_transfer(game, actor, id, resident, storage):
		return false
	if not test_guard_durability(game, actor, center, id, resident):
		return false
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	return true

func test_hunting_durability(game: RefCounted, id: String, resident: Dictionary) -> bool:
	var jobs: RefCounted = game.worker_system.jobs
	var full := Items.weapon_max_uses("stone_knife")
	if not _check(full > 2 and resident.get("tool_durability", full) == full,
			"equip a newly crafted knife with full durability"):
		return false
	resident.tool_durability = 2
	if not _check(Pack.add_with_durability(resident.bag, "iron_knife", 3) == 1
			and jobs.equip(game, id, resident, ["iron_knife"], "tool")
			and resident.tool_durability == 3 and bag_durability(resident.bag, "stone_knife") == 2,
			"equip the worn iron knife and return the stone knife with its own wear"):
		return false
	if not _check(jobs.equip(game, id, resident, ["stone_knife"], "tool")
			and resident.tool_durability == 2 and bag_durability(resident.bag, "iron_knife") == 3,
			"preserve wear for both instances when swapping back"):
		return false
	if not advance_orders(game, func() -> bool: return float(game.data.animals.first.hp) == 0.0, 25,
			"land the first successful hunting hit"):
		return false
	if not _check(resident.tool == "stone_knife" and resident.tool_durability == 1,
			"spend one use on a successful hunting hit"):
		return false
	if not advance_orders(game, func() -> bool: return float(game.data.animals.second.hp) == 0.0, 30,
			"continue a second hunt without a trip for the first kill"):
		return false
	if not _check(int(resident.task.done) == 0 and int(resident.cargo.get("raw_meat", 0)) > 0
			and resident.tool.is_empty() and bag_durability(resident.bag, "stone_knife") == 0,
			"keep the first harvest in the bag and break the knife at zero uses"):
		return false
	if not advance_orders(game, func() -> bool: return int(resident.task.done) > 0, 40,
			"deliver the combined load after the knife breaks"):
		return false
	var delivered := int(resident.task.done)
	if not advance_orders(game, func() -> bool: return float(game.data.animals.third.hp) == 0.0, 30,
			"take a compatible replacement and resume hunting"):
		return false
	return _check(resident.tool == "iron_knife" and resident.tool_durability == 2,
			"spend a use of the worn replacement") \
		and advance_orders(game, func() -> bool:
			return int(resident.task.get("done", resident.get("last_task", {}).get("done", 0))) > delivered,
			40, "deliver the remaining hunt after the last reachable animal")

func test_worn_stock_transfer(game: RefCounted, actor: String, id: String, resident: Dictionary, source: String) -> bool:
	var destination := finish_fixture(game, actor, "warehouse", Vector2i(4, 4))
	var source_stock: Dictionary = game.data.buildings[source].stock
	var destination_stock: Dictionary = game.data.buildings[destination].stock
	var worn := Items.stock_key("iron_sword", 7)
	source_stock[worn] = 1
	if not _check(game.command(1, "resident_task", [id, {"kind": "transfer", "item": "iron_sword",
			"source": source, "destination": destination, "amount": 1}]) == "task_assigned",
			"order a resident to move the worn sword between chests"):
		return false
	if not advance_orders(game, func() -> bool: return resident.get("job_status") == "completed", 25,
			"finish the one-sword transfer"):
		return false
	if not _check(Items.stock_quantity(source_stock, "iron_sword") == 0
			and int(destination_stock.get(worn, 0)) == 1 and Items.stock_quantity(destination_stock, "iron_sword") == 1
			and int(resident.last_task.done) == 1,
			"deliver one sword with its worn stock category and count exactly one item"):
		return false
	var jobs: RefCounted = game.worker_system.jobs
	return _check(jobs.equip(game, id, resident, ["iron_sword"], "tool") and resident.tool == "iron_sword"
		and resident.tool_durability == 7 and Items.stock_quantity(destination_stock, "iron_sword") == 0,
		"equip the transferred sword with the original seven uses")

func test_guard_durability(game: RefCounted, actor: String, center: String, id: String, resident: Dictionary) -> bool:
	finish_fixture(game, actor, "watchtower", Vector2i(7, 5))
	if not _check(game.command(1, "resident_task", [id, {"kind": "guard"}]) == "task_assigned",
			"assign the equipped resident to guard duty"):
		return false
	var jobs: RefCounted = game.worker_system.jobs
	if not _check(Pack.add(resident.bag, "axe", 1) == 1 and jobs.equip(game, id, resident, ["axe"], "tool"),
			"take an axe and keep the worn iron knife as a spare"):
		return false
	# Old saves recorded used swings on an equipped axe.
	resident.erase("tool_durability")
	resident.tool_wear = {"axe": 35}
	resident.merge({"x": 3, "y": 3}, true)
	var raid: Dictionary = game.data.first_raid
	raid.merge({"state": "active", "owner": game.settlement_owner(actor), "target": center, "spawned_at": game.clock}, true)
	var bandit := {"raid_id": raid.id, "x": 4, "y": 3, "health": 100.0,
		"max_health": 100.0, "state": "advance", "attack_at": game.clock + 20.0}
	game.data.bandits["test_equipment_bandit"] = bandit
	if not advance_orders(game, func() -> bool: return float(bandit.health) < 100.0, 3,
			"land a successful guard strike on a live bandit"):
		return false
	var first_health := 100.0 - Items.melee_damage("axe")
	if not _check(is_equal_approx(float(bandit.health), first_health) and resident.tool.is_empty(),
			"spend the last legacy axe use and retain the axe's ordinary damage"):
		return false
	if not advance_orders(game, func() -> bool: return float(bandit.health) < first_health, 3,
			"continue fighting with the spare from the resident's bag"):
		return false
	return _check(is_equal_approx(float(bandit.health), first_health - Items.melee_damage("iron_knife"))
		and resident.tool == "iron_knife" and resident.tool_durability == 1,
		"spend one use of the worn spare and retain the iron knife's ordinary damage")

func bag_durability(bag: Array, item: String) -> int:
	for slot: Dictionary in bag:
		if slot.get("item") == item:
			return Pack.remaining_durability(slot)
	return 0

func test_resource_orders() -> bool:
	var game := Sim.new()
	var path := "user://resource-orders-%s.json" % Time.get_ticks_usec()
	if not _check(game.open(1848, path).is_empty(), "open an isolated resource order world"):
		return false
	var resource_world := ResourceOrderWorld.new(1848)
	game.world = resource_world
	game.last_save = INF
	var actor := game.login(1, OWNER_KEY, "Worker owner")
	var village := game.settlement_owner(actor)
	var center := finish_fixture(game, village, "settlement_center", Vector2i.ZERO)
	var store := finish_fixture(game, village, "warehouse", Vector2i(-3, 4))
	finish_fixture(game, village, "watchtower", Vector2i(-5, 5))
	var storage: Dictionary = game.data.buildings[store].stock
	storage.merge({"axe": 1, "stone_sword": 1})
	var payer: Dictionary = game.data.players[actor]
	var entrance: Vector2i = game.entrance_of(game.data.buildings[center])
	payer.merge({"x": entrance.x, "y": entrance.y}, true)
	var start := Vector2i(1, 8)
	game.send_rescued_resident(village, {"name": "Resource worker"}, "", start, start)
	var worker: String = game.data.npcs.keys()[0]
	var site_cell := Vector2i(2, 4)
	for item: String in Sim.BUILDINGS.house.cost():
		Pack.add(payer.bag, item, int(Sim.BUILDINGS.house.cost()[item]))
	if not _check(game.command(1, "build", ["house", site_cell]) == "placed", "place a paid project near the resource worker"):
		return false
	var site: String = game.footprint[site_cell]
	game.advance(0.25)
	var workers: Dictionary = game.worker_system.routes
	if not _check(workers.get(worker, {}).get("target") == site, "offer automatic construction to the free resident"):
		return false
	var exhausted := Vector2i(4, 7)
	var detour := Vector2i(23, 0)
	var distant := Vector2i(27, 4)
	resource_world.sources = {exhausted: "wood", Vector2i(7, 7): "wood", Vector2i(10, 8): "wood",
		detour: "wood", distant: "wood"}
	# The only entrance to the enclosed deposit is outside the working radius.
	for x in range(21, 26):
		resource_world.water[Vector2i(x, -2)] = true
		resource_world.water[Vector2i(x, 2)] = true
	for y in range(-1, 2):
		resource_world.water[Vector2i(21, y)] = true
		if y != 0:
			resource_world.water[Vector2i(25, y)] = true
	var open_route := resource_world.find_path(start, detour, game.navigation_blockers())
	if not _check(open_route.any(func(cell: Vector2i) -> bool: return cell.length_squared() > 24 * 24),
			"enclosed deposit is reachable only by leaving the working area"):
		return false
	if not _check(game.command(1, "resident_task", [worker, {"kind": "gather", "item": "log", "amount": 3}]) == "task_assigned"
			and not workers.has(worker), "explicit three-field gather order releases the automatic construction route"):
		return false
	var guard_start := Vector2i(1, 5)
	game.send_rescued_resident(village, {"name": "Guard"}, "", guard_start, guard_start)
	var guard: String = game.data.npcs.keys()[1]
	game.data.npcs[guard].tool = "stone_knife"
	game.clock += 0.40
	if not _check(game.command(1, "resident_task", [guard, {"kind": "guard"}]) == "task_assigned",
			"assign the second resident to guard duty"):
		return false
	var jobs: RefCounted = game.worker_system.jobs
	if not advance_orders(game, func() -> bool: return jobs.gather_targets.get(worker) == exhausted, 15,
			"equip the axe and select the nearest available timber"):
		return false
	if not _check(float(game.data.buildings[site].progress) == 0.0 and not workers.has(worker),
			"keep an actively routed gather order ahead of nearby automatic construction"):
		return false
	game.take_resource(exhausted, "wood", 1)
	if not advance_orders(game, func() -> bool: return int(storage.get("log", 0)) == 2, 40,
			"reselect timber after depletion and deliver two logs to the local chest"):
		return false
	for step in 100:
		game.advance(0.25)
		var route: Dictionary = jobs.routes.get(worker, {})
		if not _check(route.get("path", []).all(func(cell: Vector2i) -> bool: return cell.length_squared() <= 24 * 24),
				"explicit resource routes stay inside the working area"):
			return false
	var resident: Dictionary = game.data.npcs[worker]
	if not _check(int(storage.log) == 2 and int(resident.task.done) == 2 and resident.tool == "axe"
			and game.resource_left(detour, "wood") == 1 and game.resource_left(distant, "wood") == 1
			and game.data.npcs[guard].task.kind == "guard" and float(game.data.buildings[site].progress) == 100.0,
			"finish nearby construction while the gather order is blocked, preserving its quota and the guard duty"):
		return false
	# Preserve the shape and progress of a task created before the work anchor was added.
	resident.task.erase("work_anchor")
	resident.task.merge({"source": "wood", "destination": store, "cell": [24, 0], "radius": 48, "auto_destination": false}, true)
	if not _check(game.save() == OK, "save an in-progress legacy resource order"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(1848, path).is_empty(), "load the saved legacy resource order"):
		return false
	restored.world = resource_world
	restored.last_save = INF
	var restored_stock: Dictionary = restored.data.buildings[store].stock
	for step in 100:
		restored.advance(0.25)
	if not _check(int(restored.data.npcs[worker].task.done) == 2 and int(restored_stock.log) == 2
			and restored.resource_left(detour, "wood") == 1 and restored.resource_left(distant, "wood") == 1,
			"retain delivered progress while refusing the old radius outside the local working area"):
		return false
	resource_world.sources[Vector2i(12, 8)] = "wood"
	if not advance_orders(restored, func() -> bool: return restored.data.npcs[worker].get("job_status") == "completed",
			40, "resume the old order when another local deposit becomes available"):
		return false
	if not _check(int(restored_stock.log) == 3 and int(restored.data.npcs[worker].last_task.done) == 3,
			"finish only the remaining unit of the saved quota"):
		return false
	if not _check(restored.login(2, OWNER_KEY, "Worker owner") == actor, "return as the saved resident owner"):
		return false
	restored.data.players[actor].merge({"x": entrance.x, "y": entrance.y}, true)
	if not test_exact_gather_quota(restored, worker, resource_world, restored_stock):
		return false
	resource_world.water.clear()
	var outpost_cell := Vector2i(38, 0)
	var outpost := finish_fixture(restored, village, "settlement_center", outpost_cell)
	var outpost_store := finish_fixture(restored, village, "warehouse", outpost_cell + Vector2i(0, 5))
	restored.data.buildings[outpost_store].stock.stone_sword = 1
	var hunt_start := outpost_cell + Vector2i(17, 12)
	restored.send_rescued_resident(village, {"name": "Hunter"}, "", hunt_start, hunt_start)
	var hunter: String = restored.data.npcs.keys().back()
	if not test_bounded_hunt(restored, actor, outpost, hunter, restored.data.buildings[outpost_store].stock):
		return false
	if not _check(int(restored_stock.stone_sword) == 1 and int(restored_stock.get("raw_meat", 0)) == 0,
			"use the near outpost and its storage for hunting"):
		return false
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	return true

func test_exact_gather_quota(game: RefCounted, worker: String, terrain: ResourceOrderWorld, stock: Dictionary) -> bool:
	var resident: Dictionary = game.data.npcs[worker]
	var fiber := Vector2i(5, 7)
	terrain.sources[fiber] = "fiber"
	terrain.quantities[fiber] = 4
	if not _check(game.command(2, "resident_task", [worker, {"kind": "gather", "item": "fiber", "amount": 1}]) == "task_assigned",
			"order one fiber from a four-unit deposit"):
		return false
	if not advance_orders(game, func() -> bool: return not resident.cargo.is_empty(), 25, "pick up the requested fiber"):
		return false
	if not _check(resident.cargo == {"fiber": 1} and game.resource_left(fiber, "fiber") == 3,
			"carry one fiber and leave three available at the deposit"):
		return false
	if not advance_orders(game, func() -> bool: return resident.get("job_status") == "completed", 25, "deliver the one fiber"):
		return false
	if not _check(int(stock.get("fiber", 0)) == 1 and int(resident.last_task.done) == 1,
			"count exactly one fiber in storage and the completed quota"):
		return false
	var tree := Vector2i(6, 9)
	terrain.sources[tree] = "wood"
	terrain.quantities[tree] = 4
	game.data.deposits[Sim.cell_key(tree)] = {"x": tree.x, "y": tree.y, "kind": "wood",
		"left": 4, "chop_hits_left": 1, "cycle": 0}
	var axe_uses := int(resident.get("tool_durability", Items.weapon_max_uses("axe")))
	var previous_logs := int(stock.get("log", 0))
	if not _check(game.command(2, "resident_task", [worker, {"kind": "gather", "item": "log", "amount": 1}]) == "task_assigned",
			"order one log from a four-log tree"):
		return false
	if not advance_orders(game, func() -> bool: return not resident.cargo.is_empty(), 25, "fell the tree for the one-log order"):
		return false
	var surplus := 0
	for drop: Dictionary in game.data.drops.values():
		if drop.item == "log" and Sim.position(drop) == Vector2(tree):
			surplus += int(drop.qty)
	if not _check(resident.cargo == {"log": 1} and game.resource_left(tree, "wood") == 0 and surplus == 3,
			"carry one log from the felled tree and leave the other three on the ground"):
		return false
	if not _check(resident.tool == "axe" and resident.tool_durability == axe_uses - 1,
			"the last felling strike spends exactly one axe use"):
		return false
	if not advance_orders(game, func() -> bool: return resident.get("job_status") == "completed", 25, "deliver the one log"):
		return false
	return _check(int(stock.log) == previous_logs + 1 and int(resident.last_task.done) == 1,
		"count exactly one additional log in storage and the completed quota")

func test_bounded_hunt(game: RefCounted, actor: String, outpost: String, hunter: String, stock: Dictionary) -> bool:
	var entrance: Vector2i = game.entrance_of(game.data.buildings[outpost])
	var anchor := Vector2i(Sim.position(game.data.buildings[outpost]))
	var start := anchor + Vector2i(17, 12)
	var resident: Dictionary = game.data.npcs[hunter]
	resident.merge({"x": start.x, "y": start.y}, true)
	# Register real animals but control their movement so the boundary crossing is repeatable.
	game.data.animals = {"fleeing": test_pig(anchor + Vector2i(20, 12)), "local": test_pig(anchor + Vector2i(7, 12))}
	game.wildlife = StationaryWildlife.new(game)
	var peer := 2
	var payer: Dictionary = game.data.players[actor]
	payer.merge({"x": entrance.x, "y": entrance.y}, true)
	if not _check(game.command(peer, "resident_task", [hunter, {"kind": "hunt", "item": "raw_meat", "amount": 2}]) == "task_assigned",
			"accept a hunt without a species, area, weapon or destination"):
		return false
	# The worker must pick up the weapon near the center before being placed near the edge.
	if not advance_orders(game, func() -> bool: return resident.tool == "stone_sword", 30, "take a weapon from settlement storage"):
		return false
	var jobs: RefCounted = game.worker_system.jobs
	resident.merge({"x": start.x, "y": start.y}, true)
	jobs.reset(hunter)
	if not advance_orders(game, func() -> bool: return jobs.routes.get(hunter, {}).get("animal") == "fleeing", 6,
			"select the nearer pig while it is inside the working area"):
		return false
	var fleeing: Dictionary = game.data.animals.fleeing
	fleeing.x = anchor.x + 24.0
	game.advance(0.25)
	if not _check(jobs.routes.get(hunter, {}).get("animal") != "fleeing",
			"abandon an active pursuit as soon as the animal leaves the working area"):
		return false
	if not advance_orders(game, func() -> bool: return resident.get("job_status") == "completed", 45,
			"hunt a replacement animal and finish the meat delivery"):
		return false
	return _check(int(stock.get("raw_meat", 0)) == 2 and int(stock.get("pig_hide", 0)) == 1
		and float(fleeing.hp) == 1.0 and float(game.data.animals.local.hp) == 0.0,
		"deliver the requested meat and one hide while leaving the escaped pig unharmed")

func test_pig(cell: Vector2i) -> Dictionary:
	return {"species": "pig", "x": cell.x, "y": cell.y, "home_x": cell.x, "home_y": cell.y,
		"hp": 1.0, "max_hp": Animals.SPECIES.pig.health, "state": "idle", "cycle": 0, "respawn_at": 0.0}

func finish_fixture(game: RefCounted, village: String, kind: String, cell: Vector2i) -> String:
	var id: String = game.place_building(game.settlement_owner(village), kind, cell, {})
	var building: Dictionary = game.data.buildings[id]
	building.progress = 100.0
	game.building_finished(building)
	return id

func advance_orders(game: RefCounted, predicate: Callable, seconds: int, label: String) -> bool:
	for step in seconds * 4:
		if predicate.call():
			return true
		game.advance(0.25)
	return _check(predicate.call(), label)

func test_automatic_construction() -> bool:
	var build_sim := Sim.new()
	var path := "user://automatic-construction-%s.json" % Time.get_ticks_usec()
	if not _check(build_sim.open(1848, path).is_empty(), "open an isolated construction world"):
		return false
	build_sim.world = ConstructionWorld.new(1848)
	build_sim.last_save = INF
	var builder := build_sim.login(1, OWNER_KEY, "Builder")
	var helper := build_sim.login(2, HOST_KEY, "Helper")
	var village := build_sim.settlement_owner(builder)
	var payer: Dictionary = build_sim.data.players[builder]
	var companion: Dictionary = build_sim.data.players[helper]
	payer.merge({"x": 0, "y": 8}, true)
	companion.merge({"x": 2, "y": 8}, true)
	var center := build_sim.place_building(village, "settlement_center", Vector2i.ZERO, {})
	build_sim.data.buildings[center].progress = 100.0
	build_sim.building_finished(build_sim.data.buildings[center])
	var first_cell := Vector2i(0, 6)
	var second_cell := Vector2i(5, 0)
	if not _check(build_sim.command(1, "build", ["house", first_cell]) == "cost"
			and not build_sim.footprint.has(first_cell) and build_sim.worker_system.construction_sites.is_empty(),
			"reject unpaid construction without offering it to residents"):
		return false
	for item: String in Sim.BUILDINGS.house.cost():
		Pack.add(payer.bag, item, int(Sim.BUILDINGS.house.cost()[item]) * 2)
	for cell: Vector2i in [first_cell, second_cell]:
		build_sim.clock += 0.5
		if not _check(build_sim.command(1, "build", ["house", cell]) == "placed", "place a paid house through the server command"):
			return false
	var first: String = build_sim.footprint[first_cell]
	var second: String = build_sim.footprint[second_cell]
	var first_site: Dictionary = build_sim.data.buildings[first]
	var second_site: Dictionary = build_sim.data.buildings[second]
	if not _check(float(first_site.progress) == 0.0 and float(second_site.progress) == 0.0
			and first_site.paid == Sim.BUILDINGS.house.cost() and second_site.paid == first_site.paid
			and Pack.material_count(payer.bag) == 0 and first_site.owner == village
			and build_sim.command(2, "work", [first]) == "working" and build_sim.command(2, "work_stop", []) == "work_stopped",
			"record two zero-percent sites, pay each once and let another player help"):
		return false
	var cut_off := Vector2i(0, 3)
	var ordered := Vector2i(-1, 7)
	var near := Vector2i(0, 9)
	var far := Vector2i(5, 4)
	build_sim.send_rescued_resident(village, {"name": "Cut off"}, "", cut_off, cut_off)
	build_sim.send_rescued_resident(village, {"name": "Ordered"}, "", ordered, ordered)
	build_sim.send_rescued_resident(village, {"name": "Near"}, "", near, near)
	build_sim.send_rescued_resident(village, {"name": "Far"}, "", far, far)
	var residents: Array = build_sim.data.npcs.keys()
	var routes: Dictionary = build_sim.worker_system.routes
	if not _check(build_sim.command(1, "order", [residents[1], ordered]) == "ordered", "give the nearer resident an explicit order"):
		return false
	build_sim.advance(0.25)
	if not _check(routes.get(residents[0], {}).get("task") != "auto_build" and routes.get(residents[1], {}).get("task") == "order"
			and routes.get(residents[2], {}).get("target") == first and routes.get(residents[3], {}).get("target") == second
			and not build_sim.intents[builder].has("work_on") and not build_sim.has_completed_building(village, "builder_hut"),
			"choose the nearest reachable foreign resident, keep the explicit order and give the other site to a different resident"):
		return false
	payer.merge({"x": 5, "y": 2}, true)
	if not _check(build_sim.command(1, "work", [second]) == "working", "join the resident on the second site"):
		return false
	for step in 8:
		build_sim.advance(0.25)
		if build_sim.data.npcs[residents[3]].get("working", false):
			break
	var before: float = second_site.progress
	build_sim.advance(0.25)
	if not _check(0.0 < float(first_site.progress) and float(second_site.progress) - before > 25.0 / Sim.BUILDINGS.house.build_seconds
			and build_sim.spatial_npc(build_sim.data.npcs[residents[2]]).get("building_work", false),
			"advance the first site without the player and add the resident's work to the manual work on the second site"):
		return false
	for step in 32:
		build_sim.advance(0.25)
	if not _check(float(first_site.progress) == 100.0 and float(second_site.progress) == 100.0
			and Pack.material_count(payer.bag) == 0 and Pack.material_count(companion.bag) == 0
			and build_sim.worker_system.construction_sites.is_empty()
			and not routes.values().any(func(route: Dictionary) -> bool: return route.task == "auto_build")
			and str(build_sim.data.npcs[residents[2]].get("job_detail", "")).is_empty(),
			"finish both houses without paying again and release the residents"):
		return false
	if not test_automatic_fence(build_sim, payer, path):
		return false
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	return true

func test_automatic_fence(build_sim: RefCounted, payer: Dictionary, path: String) -> bool:
	var first_cell := Vector2i(-4, 2)
	var last_cell := Vector2i(-2, 2)
	for item: String in Sim.BUILDINGS.wood_fence.cost():
		Pack.add(payer.bag, item, int(Sim.BUILDINGS.wood_fence.cost()[item]) * 3)
	payer.merge({"x": -3, "y": 3}, true)
	if not _check(build_sim.command(1, "fence_line", ["wood_fence", [first_cell, last_cell], true]) == "fence_placed:3",
			"pay for and place a complete fence line"):
		return false
	var fence: Array[String] = []
	for x in range(first_cell.x, last_cell.x + 1):
		fence.append(build_sim.footprint[Vector2i(x, first_cell.y)])
	build_sim.advance(0.25)
	var routes: Dictionary = build_sim.worker_system.routes
	var active := routes.values().filter(func(route: Dictionary) -> bool: return route.task == "auto_build")
	if not _check(active.size() == 1 and active[0].target == fence[0] and build_sim.save() == OK,
			"give a fence line one helper on its first unfinished section and save the work"):
		return false
	var reopened := Sim.new()
	if not _check(reopened.open(1848, path).is_empty(), "reopen the paid fence line"):
		return false
	reopened.world = ConstructionWorld.new(1848)
	reopened.last_save = INF
	reopened.advance(0.25)
	var removed: String = fence.pop_front()
	var reopened_routes: Dictionary = reopened.worker_system.routes
	if not _check(reopened_routes.values().any(func(route: Dictionary) -> bool: return route.get("target") == removed),
			"reassign a reachable paid section after loading"):
		return false
	reopened.data.buildings.erase(removed)
	reopened.footprint.erase(first_cell)
	var village: String = reopened.data.buildings[fence[0]].owner
	reopened.by_owner[village].erase(removed)
	for step in 96:
		reopened.advance(0.25)
	return _check(fence.all(func(id: String) -> bool: return float(reopened.data.buildings[id].progress) == 100.0)
		and reopened.worker_system.construction_sites.is_empty()
		and not reopened_routes.values().any(func(route: Dictionary) -> bool: return route.task == "auto_build"),
		"skip a missing section and resume ordered automatic work from the save")

func test_construction(helper: String) -> bool:
	var site := placed("player_house", false)
	if not _check(not site.is_empty() and task(helper, {"kind": "build_assist", "target": site}) == "task_assigned", "assign a construction helper"):
		return false
	var building: Dictionary = sim.data.buildings[site]
	stand(site)
	if not _check(action("work", [site]) == "working", "start the paid construction at its entrance"):
		return false
	if not until(func() -> bool: return sim.data.npcs[helper].get("working", false), 20, "the resident reaches an active construction point"):
		return false
	var before_help: float = building.progress
	sim.advance(0.25)
	if not _check(float(building.progress) - before_help > 25.0 / sim.BUILDINGS[building.type].build_seconds,
			"an arrived helper adds more work than the player's solo rate"):
		return false
	if not _check(action("work_stop") == "work_stopped", "stop manual construction"):
		return false
	var paused: float = building.progress
	for step in 8:
		sim.advance(0.25)
	if not _check(float(building.progress) == paused, "the helper cannot advance the paused construction"):
		return false
	if not _check(action("work", [site]) == "working", "resume the same construction"):
		return false
	return until(func() -> bool: return float(building.progress) == 100.0, 10, "finish the same site with the shared construction operation")

func test_production_save(id: String) -> bool:
	if not until(func() -> bool: return not sim.data.npcs[id].get("production", {}).is_empty(), 30, "the resident reserves supplies and starts work at the tailor"):
		return false
	if not _check(sim.save() == OK, "save the ongoing production"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(0, save_path).is_empty() and restored.data.npcs[id].production.item == "leather"
			and float(restored.data.npcs[id].production.ready_at) > restored.clock, "restore the ongoing production and its remaining time"):
		return false
	restored.last_save = INF
	for step in 80:
		restored.advance(0.25)
	return _check(int(restored.data.buildings[chest].stock.get("leather", 0)) == 2,
		"resume the reserved batch and deliver exactly one new leather after reloading")

func test_reload() -> bool:
	var dead := ""
	for id: String in sim.data.animals:
		if sim.data.animals[id].state == "dead":
			dead = id
			break
	if not _check(not dead.is_empty() and sim.save() == OK, "persist the hunted animal and world state"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(0, save_path).is_empty(), "reload the saved simulation"):
		return false
	var drops: Dictionary = restored.data.drops.duplicate(true)
	var animal: Dictionary = restored.data.animals[dead]
	var position := Vector2(animal.x, animal.y)
	if not _check(restored.wildlife.hit(dead, 100.0, position) == "miss" and drops == restored.data.drops,
			"never issue a second set of loot for an already dead animal"):
		return false
	return _check(float(animal.respawn_at) > restored.clock and restored.data.npcs.size() == 2, "save the replenishment timer and residents")

func test_network_job(host: Node, resident: String) -> bool:
	var socket := PacketPeerUDP.new()
	if not _check(socket.bind(0, "127.0.0.1") == OK, "reserve a local ENet test port"):
		return false
	var port := socket.get_local_port()
	socket.close()
	var reason: String = host.host_named("Поселение", "127.0.0.1", port, "Хост", HOST_KEY, {}, save_path)
	if not _check(reason.is_empty() and host.confirm_host_start(), "reopen the saved settlement through ENet"):
		return false
	var branch := Node.new()
	branch.name = "RemoteSettlement"
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	host.name = "Session"
	var guest := Network.new()
	guest.name = "Session"
	branch.add_child(guest)
	var feedback: Array[String] = []
	var snapshots: Array[Dictionary] = []
	guest.feedback.connect(func(result: String) -> void: feedback.append(result))
	guest.snapshot_received.connect(func(frame: Dictionary) -> void: snapshots.assign([frame]))
	guest.lobby_updated.connect(func(_state: Dictionary) -> void: guest.enter_running_world(), CONNECT_ONE_SHOT)
	if not _check(guest.connect_to("127.0.0.1", port, "Лада", OWNER_KEY) == OK, "connect remotely as the saved village owner"):
		return false
	host.set_physics_process(true)
	if not await wait_frames(func() -> bool: return not snapshots.is_empty() and snapshots[0].get("resident_book", {}).get("available", false), "remote owner receives the book at the altar"):
		return false
	var order := {"kind": "gather", "item": "log", "amount": 1}
	guest.send_action("resident_task", [resident, order])
	if not await wait_frames(func() -> bool: return "task_assigned" in feedback, "host validates a remote resident order"):
		return false
	if not _check(host.simulation.data.npcs[resident].task.kind == "gather", "the host received the three-field resource order"):
		return false
	guest.close()
	host.close(false)
	return true

func nearby_pig() -> Vector2i:
	var center := Sim.position(sim.data.buildings[altar])
	for animal_id in sim.wildlife.nearby(center, 24.0):
		var animal: Dictionary = sim.data.animals[animal_id]
		var cell := Vector2i(Vector2(animal.x, animal.y).round())
		if animal.species == "pig" and not sim.world.find_path(sim.entrance_of(sim.data.buildings[altar]), cell, sim.footprint, 3200).is_empty():
			return cell
	return NONE

func placed(kind: String, complete := true) -> String:
	var design: Resource = sim.BUILDINGS[kind]
	for radius in range(1, 9):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := origin + Vector2i(x, y)
				if not fixture_fits(anchor, design):
					continue
				var id: String = sim.place_building(sim.settlement_owner(owner), kind, anchor, design.cost())
				if complete:
					sim.data.buildings[id].progress = 100.0
					sim.building_finished(sim.data.buildings[id])
				return id
	return ""

func fixture_fits(anchor: Vector2i, design: Resource) -> bool:
	var entrance: Vector2i = anchor + design.entrance
	if not sim.can_move(Vector2(entrance)) or sim.footprint.has(entrance):
		return false
	var blocked: Dictionary = sim.footprint.duplicate()
	for cell in Placement.cells(anchor, design.footprint):
		if cell == origin or not sim.can_build_at(cell):
			return false
		for building in sim.data.buildings.values():
			if sim.entrance_of(building) == cell:
				return false
		blocked[cell] = true
	for building in sim.data.buildings.values():
		var old_entrance: Vector2i = sim.entrance_of(building)
		if old_entrance != origin and sim.world.find_path(origin, old_entrance, blocked, 650).is_empty():
			return false
	return entrance == origin or not sim.world.find_path(origin, entrance, blocked, 650).is_empty()

func stand(building_id: String) -> void:
	# A wild animal may have killed the hero, who stands alone for minutes.
	if sim.fallen.is_dead(owner):
		sim.respawn(owner, player)
	var entry: Vector2i = sim.entrance_of(sim.data.buildings[building_id])
	player.x = entry.x
	player.y = entry.y

func action(verb: String, args: Array = []) -> String:
	sim.advance(0.40)
	return sim.command(1, verb, args)

func task(id: String, data: Dictionary) -> String:
	return action("resident_task", [id, data])

func report_frame() -> void:
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(owner).duplicate(true))

func until(predicate: Callable, seconds: int, label: String) -> bool:
	for step in seconds * 4:
		if predicate.call():
			return true
		sim.advance(0.25)
	for npc in sim.data.npcs.values():
		printerr("resident ", npc.name, " ", npc.get("job_status"), " ", npc.get("job_detail"), " ", npc.get("task"), " ", npc.get("cargo"))
	return _check(predicate.call(), label)

func wait_frames(predicate: Callable, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(predicate.call(), label)
