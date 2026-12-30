extends SceneTree
## A player house keeps the belongings of one player, the warehouse serves everyone, chests are gone.

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Homes = preload("res://scripts/homes.gd")
const Saves = preload("res://scripts/save_system.gd")
const Winter = preload("res://scripts/winter.gd")

var sim: RefCounted
var path := "user://house-qa-%s.json" % Time.get_ticks_usec()
var ids: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if new_world() and private_house() and residents_keep_out() and early_warehouse() and hunters_deliver() \
			and home_deposits() and destroyed_house() and old_worlds() and workshops_hold_nothing():
		print("HOUSE_STORAGE_OK home deposits, private houses, early warehouse, deliveries, migration of old chests and empty workshops")
		quit(0)
	for suffix in ["", ".bak", "-old", "-old.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func new_world() -> bool:
	# The simulation saves by itself now and then, and every world here starts empty.
	if sim != null:
		# This waits for a save in the background, which would bring the old world back.
		sim.save()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	sim = Sim.new()
	if not check(sim.open(1848, path).is_empty(), "open the world"):
		return false
	ids.clear()
	for peer in 3:
		ids.append(sim.login(peer + 1, "house-qa-%d" % peer, "Игрок %d" % (peer + 1)))
	built("settlement_center", Vector2i.ZERO)
	return true

func private_house() -> bool:
	var first := house(1, 0)
	var second := house(2, 1)
	if first.is_empty() or second.is_empty():
		return false
	if not check(sim.data.buildings[first].keeper == ids[0] and sim.data.buildings[second].keeper == ids[1], "each builder keeps the house"):
		return false
	supply(0, Economy.BUILDINGS.player_house.cost())
	if not check(place(0, "player_house") == "placed", "a player may build one more house"):
		return false
	stand(0, first)
	stand(1, first)
	stand(2, first)
	give(0, "stone", 20)
	give(1, "stone", 5)
	var slot := slot_of(0, "stone")
	if not check(command(1, "stock_move", [first, [slot, "stone"], 20]) == "stored:20", "the keeper stores belongings"):
		return false
	for peer in [2, 3]:
		if not check(command(peer, "stock_move", [first, ["stone", -1], 5]) == "not_your_house", "player %d cannot take from the house" % peer) \
				or not check(command(peer, "transfer", ["stone", false, first]) == "denied", "the older transfer is closed too"):
			return false
	if not check(command(2, "stock_move", [first, [slot_of(1, "stone"), "stone"], 5]) == "not_your_house", "nor put anything in"):
		return false
	sim.refresh_spatial()
	var own: Dictionary = sim.snapshot(ids[0])
	var other: Dictionary = sim.snapshot(ids[1])
	if not check(int(own.storages[first].stock.stone) == 20 and own.storages[first].near and int(own.stock.stone) == 0,
			"the keeper sees the belongings, the common total leaves them out"):
		return false
	if not check(not other.storages.has(first) and not other.buildings[first].has("stock")
			and other.buildings[first].keeper_name == "Игрок 1", "others see whose house it is, but not what it holds"):
		return false
	if not check(command(2, "use_building", [first, "rest"]) == "rested" and not sim.data.players[ids[1]].has("home_building"),
			"a guest rests without claiming the bed"):
		return false
	sim.clock += 60.0
	if not check(command(1, "use_building", [first, "rest"]) == "home_rest" and sim.data.players[ids[0]].home_building == first,
			"the keeper claims the bed"):
		return false
	return check(command(1, "stock_move", [first, ["stone", -1], 20]) == "withdrawn:20", "the keeper takes the belongings back")

func residents_keep_out() -> bool:
	var owner: String = sim.settlement_owner(ids[0])
	var id: String = Homes.house_of(sim, ids[0])
	var building: Dictionary = sim.data.buildings[id]
	building.stock = {"firewood": 9, "meal": 4, "bandage": 2}
	var npc := {"owner": owner, "x": 0, "y": 0, "task": {}}
	return check(Jobs.storage(sim, owner, id).is_empty() and Jobs.stock_candidates(sim, npc, "bandage").is_empty()
		and Winter.stores(sim, owner).is_empty() and sim.storage_for(owner, Vector2.ZERO, false).is_empty()
		and int(sim.available_materials(owner, sim.data.players[ids[0]]).get("firewood", 0)) == 0,
		"residents, winter and shared payments leave a house alone")

func early_warehouse() -> bool:
	if not check(not Economy.BUILDINGS.has("chest"), "chests are gone from the catalog"):
		return false
	supply(2, {"wood": 6, "rope": 2})
	if not check(command(3, "build", ["chest", Vector2i(4, 4)]) == "denied", "nobody can build a chest"):
		return false
	supply(2, Economy.BUILDINGS.warehouse.cost())
	var result := place(2, "warehouse")
	return check(result == "placed", "a village center is enough for a warehouse, got " + result)

func hunters_deliver() -> bool:
	var owner: String = sim.settlement_owner(ids[0])
	var store := ""
	for id: String in sim.by_owner[owner]:
		if sim.data.buildings[id].type == "warehouse":
			store = id
	sim.data.buildings[store].progress = 100.0
	var entry := Vector2(sim.entrance_of(sim.data.buildings[store]))
	sim.data.npcs["n1"] = {"owner": owner, "name": "Охотник", "x": entry.x, "y": entry.y, "health": 100.0, "role": "hunter",
		"carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(), "tool": "", "clothing": "", "state": "idle", "auto_gear": false}
	stand(0, sim.altar_id(owner))
	var center: Vector2i = sim.entrance_of(sim.data.buildings[store])
	var drop := {"x": entry.x + 1.0, "y": entry.y, "item": "raw_venison", "qty": 3}
	sim.data.drops["dq"] = drop
	var order := {"kind": "pickup", "item": "raw_venison", "amount": 3, "cell": [center.x, center.y], "radius": 6}
	var result := command(1, "resident_task", ["n1", order])
	if not check(result == "task_assigned", "send a resident for the loot, got " + result):
		return false
	for step in 240:
		sim.advance(0.25)
		if int(sim.data.buildings[store].stock.get("raw_venison", 0)) == 3:
			break
	if not check(int(sim.data.buildings[store].stock.get("raw_venison", 0)) == 3, "the resident carries the loot to the warehouse by itself"):
		return false
	stand(1, store)
	stand(2, store)
	return check(command(2, "stock_move", [store, ["raw_venison", -1], 1]) == "withdrawn:1"
		and command(3, "stock_move", [store, ["raw_venison", -1], 1]) == "withdrawn:1", "everyone shares the warehouse")

func home_deposits() -> bool:
	var id := Homes.house_of(sim, ids[0])
	var home: Dictionary = sim.data.buildings[id]
	var player: Dictionary = sim.data.players[ids[0]]
	home.stock = {"stone": 188, "wood": 99, "axe@7": 98}
	player.gear = {"head": "leather_helmet"}
	player.bag = Pack.new_bag()
	player.bag[0] = {"item": "axe", "qty": 1, "durabilities": [9]}
	player.bag[7] = {"item": "stone", "qty": 6}
	player.bag[8] = {"item": "stone", "qty": 7}
	player.bag[9] = {"item": "stone", "qty": 5}
	player.bag[10] = {"item": "wood", "qty": 4}
	player.bag[11] = {"item": "axe", "qty": 3, "durabilities": [11, 12, 13]}
	player.bag[12] = {"item": "pickaxe", "qty": 3, "durabilities": [15, 20]}
	player.bag[-1] = {"item": "clay", "qty": 2}
	var before: Array = player.bag.duplicate(true)
	stand(0, id)
	stand(1, id)
	for args in [[], [id], [id, false], [id, "bad"], [id, "all", 1], [sim.altar_id(home.owner), "all"]]:
		if not check(command(1, "home_store", args) == "denied", "invalid home transfer rejected"):
			return false
	player.x += 50
	if not check(command(1, "home_store", [id, "all"]) == "near_warehouse"
			and command(2, "home_store", [id, "all"]) == "not_your_house" and player.bag == before,
			"only the keeper at the entrance can move a backpack"):
		return false
	stand(0, id)
	home.progress = 90.0
	if not check(command(1, "home_store", [id, "all"]) == "denied" and player.bag == before, "house must be complete"):
		return false
	home.progress = 100.0
	if not check(command(1, "home_store", [id, "top_up"]) == "stored:11" and home.stock.stone == 198
			and player.bag[8].is_empty() and player.bag[9].qty == 2 and home.stock.wood == 99 and not home.stock.has("clay")
			and home.stock.get("axe@11") == 1 and player.bag[11].durabilities == [12, 13],
			"only existing partial stacks fill, including worn copies"):
		return false
	if not check(sim.command(1, "home_store", [id, "all"]).is_empty()
			and command(1, "home_store", [id, "top_up"]) == "nothing_moved", "cooldown and repeated top-up"):
		return false
	if not check(command(1, "home_store", [id, "all"]) == "stored:13" and home.stock.stone == 200
			and home.stock.wood == 103 and home.stock.clay == 2 and home.stock.get("axe@12") == 1 and home.stock.get("axe@13") == 1
			and player.bag.slice(0, Pack.HOTBAR_COUNT) == before.slice(0, Pack.HOTBAR_COUNT)
			and player.gear == {"head": "leather_helmet"} and command(1, "home_store", [id, "all"]) == "nothing_moved",
			"store all keeps hotbar and gear, including on repeat"):
		return false
	sim.refresh_spatial()
	var storage: Dictionary = sim.snapshot(ids[0]).storages[id]
	if not check(storage.get("next_uses") == {"axe": 7, "pickaxe": 15} and storage.stock.pickaxe == 3
			and not sim.snapshot(ids[1]).storages.has(id), "only the keeper sees the next worn copies"):
		return false
	player.x += 50
	if not check(not sim.snapshot(ids[0]).storages[id].has("next_uses"), "no extra durability data far from storage"):
		return false
	stand(0, id)
	if not check(command(1, "stock_move", [id, ["pickaxe", 1], 1]) == "withdrawn:1"
			and Pack.remaining_durability(player.bag[1]) == 15 and sim.snapshot(ids[0]).storages[id].next_uses.pickaxe == 20
			and command(1, "stock_move", [id, ["pickaxe", 1], 2]) == "withdrawn:2"
			and player.bag[1].durabilities == [15, 20] and player.bag[1].qty == 3,
			"the preview follows withdrawal order, including a pristine copy"):
		return false
	home.stock = {"clay": Sim.UNLIMITED_STOCK_CAPACITY - 1}
	player.bag[8] = {"item": "clay", "qty": 3}
	var limited: bool = command(1, "home_store", [id, "all"]) == "stored:1" and home.stock.clay == Sim.UNLIMITED_STOCK_CAPACITY \
		and command(1, "home_store", [id, "all"]) == "nothing_moved" and player.bag[8].qty == 2
	home.stock = {}
	return check(limited, "no space leaves the remainder in the bag")

func destroyed_house() -> bool:
	var id: String = Homes.house_of(sim, ids[1])
	sim.data.buildings[id].stock = {"clay": 7}
	sim._damage_building(id, 100000.0)
	return check(sim.data.drops.values().any(func(drop: Dictionary) -> bool: return drop.item == "clay" and int(drop.qty) == 7)
		and Homes.house_of(sim, ids[1]).is_empty(), "a destroyed house leaves the belongings on the ground and may be rebuilt")

func old_worlds() -> bool:
	for with_store in [true, false]:
		if not new_world():
			return false
		var owner: String = sim.settlement_owner(ids[0])
		var home := built("player_house", Vector2i(6, 0))
		var spare := built("player_house", Vector2i(-7, 0))
		sim.data.buildings[home].stock = {"iron_ore": 4}
		sim.data.players[ids[1]].home_building = home
		var store := built("warehouse", Vector2i(0, 6)) if with_store else ""
		var chest := {"owner": owner, "type": "chest", "x": 4, "y": 5, "width": 1, "height": 1, "turns": 0, "entry_dx": 0, "entry_dy": 1,
			"hp": 80, "progress": 100.0, "paid": {"wood": 6, "rope": 2}, "stock": {"stone": 250, "axe@12": 2}}
		sim.data.buildings["b900"] = chest
		sim.data.first_raid.target = "b900"
		var tasks := {"n1": ["gather", "b900", true], "n2": ["transfer", "b900", false], "n3": ["craft", home, false]}
		for npc_id: String in tasks:
			var order: Array = tasks[npc_id]
			sim.data.npcs[npc_id] = {"owner": owner, "name": npc_id, "x": 1, "y": 4, "health": 100.0, "role": "idle", "carried": 0, "worked": 0,
				"delivered": 0, "bag": Pack.new_bag(), "tool": "", "clothing": "", "state": "idle", "pending_task": {}, "cargo": {},
				"task": {"kind": order[0], "item": "wood", "mode": "once", "source": "", "destination": order[1], "target": "",
					"cell": [0, 0], "radius": 6, "auto_destination": order[2], "amount": 5, "done": 0}}
		if not check(Saves.write_world(path + "-old", sim.data) == OK, "write a world with a chest"):
			return false
		sim = Sim.new()
		if not check(sim.open(0, path + "-old").is_empty(), "load the older world"):
			return false
		for npc: Dictionary in sim.data.npcs.values():
			if not check(npc.get("task", {}).get("destination", "") not in ["b900", home], "%s forgets the closed store" % npc.name):
				return false
		if not check(not sim.data.buildings.has("b900") and not sim.footprint.has(Vector2i(4, 5)) and sim.data.first_raid.target != "b900",
				"the chest leaves the map"):
			return false
		var found := {}
		if with_store:
			found = sim.data.buildings[store].stock
		else:
			for drop: Dictionary in sim.data.drops.values():
				var key: String = drop.item + ("@%d" % int(drop.durabilities[0]) if drop.has("durabilities") else "")
				found[key] = int(found.get(key, 0)) + int(drop.qty)
		if not check(int(found.get("stone", 0)) == 250 and int(found.get("axe@12", 0)) == 2 and int(found.get("wood", 0)) == 6
				and int(found.get("rope", 0)) == 2, "the chest gives everything back (%s)" % ("warehouse" if with_store else "ground")):
			return false
		for peer in 3:
			sim.login(peer + 1, "house-qa-%d" % peer, "Игрок %d" % (peer + 1))
		if not check(sim.data.buildings[home].keeper == ids[1] and int(sim.data.buildings[home].stock.iron_ore) == 4,
				"the player who slept in the house keeps it"):
			return false
		stand(1, spare)
		stand(2, spare)
		give(1, "clay", 1)
		give(2, "clay", 1)
		if not check(command(2, "stock_move", [spare, [slot_of(1, "clay"), "clay"], 1]) == "not_your_house", "a spare house is not for those who have one") \
				or not check(command(3, "stock_move", [spare, [slot_of(2, "clay"), "clay"], 1]) == "stored:1"
				and sim.data.buildings[spare].keeper == ids[2], "the first player without a house gets it"):
			return false
		if not check(sim.save() == OK and Sim.new().open(0, path + "-old").is_empty(), "the converted world loads again"):
			return false
	return true

## Workshops and building sites used to have a store of their own. An older world must not lose what lies there.
func workshops_hold_nothing() -> bool:
	for with_store in [true, false]:
		if not new_world():
			return false
		var owner: String = sim.settlement_owner(ids[0])
		var forge := built("smith", Vector2i(7, 0))
		var kitchen := built("kitchen", Vector2i(-7, 0))
		var site := built("tailor", Vector2i(0, -8))
		sim.data.buildings[site].progress = 40.0
		var store := built("warehouse", Vector2i(0, 7)) if with_store else ""
		sim.data.buildings[forge].stock = {"stone": 30, "axe@12": 2}
		sim.data.buildings[kitchen].stock = {"raw_meat": 3}
		sim.data.buildings[site].stock = {"stone": 5}
		# Kind, source, destination and what must be left of the order: with a warehouse, without one.
		var orders := {"n1": ["craft", forge, "", true, true], "n2": ["craft", kitchen, kitchen, true, false],
			"n3": ["transfer", forge, kitchen, false, false]}
		for npc_id: String in orders:
			var order: Array = orders[npc_id]
			sim.data.npcs[npc_id] = {"owner": owner, "name": npc_id, "x": 1, "y": 4, "health": 100.0, "role": "idle", "carried": 0, "worked": 0,
				"delivered": 0, "bag": Pack.new_bag(), "tool": "", "clothing": "", "state": "idle", "pending_task": {}, "cargo": {},
				"task": {"kind": order[0], "item": "nails", "mode": "quota", "source": order[1], "destination": order[2], "target": "",
					"cell": [0, 0], "radius": 6, "auto_destination": false, "amount": 5, "done": 0}}
		if not check(Saves.write_world(path + "-old", sim.data) == OK, "write a world with goods in workshops"):
			return false
		sim = Sim.new()
		if not check(sim.open(0, path + "-old").is_empty(), "load the world with goods in workshops"):
			return false
		var found := {}
		if with_store:
			found = sim.data.buildings[store].stock
		else:
			for drop: Dictionary in sim.data.drops.values():
				var key: String = drop.item + ("@%d" % int(drop.durabilities[0]) if drop.has("durabilities") else "")
				found[key] = int(found.get(key, 0)) + int(drop.qty)
		if not check(int(found.get("stone", 0)) == 35 and int(found.get("axe@12", 0)) == 2 and int(found.get("raw_meat", 0)) == 3,
				"everything from the workshops is kept (%s): %s" % ["warehouse" if with_store else "ground", found]):
			return false
		for id: String in [forge, kitchen, site]:
			if not check(sim.data.buildings[id].stock.is_empty() and Jobs.storage(sim, owner, id).is_empty(), "%s is no store" % sim.data.buildings[id].type):
				return false
		for npc_id: String in orders:
			var order: Array = orders[npc_id]
			var task: Dictionary = sim.data.npcs[npc_id].task
			var kept: bool = order[3] if with_store else order[4]
			if not check(task.is_empty() != kept and (not kept or (task.source == order[1] and task.destination == (store if order[2] == kitchen else ""))),
					"order %s after loading: %s" % [npc_id, task]):
				return false
		for peer in 3:
			sim.login(peer + 1, "house-qa-%d" % peer, "Игрок %d" % (peer + 1))
		stand(0, forge)
		give(0, "clay", 2)
		if not check(command(1, "transfer", ["clay", true, forge]) == "denied"
				and command(1, "stock_move", [forge, [slot_of(0, "clay"), "clay"], 1]) == "denied", "nobody can put things into a workshop"):
			return false
		sim.refresh_spatial()
		if not check(not sim.snapshot(ids[0]).storages.has(forge) and sim.snapshot(ids[0]).craft_stations.has(forge), "the forge offers only its recipes"):
			return false
		if not check(sim.save() == OK and Sim.new().open(0, path + "-old").is_empty(), "the world with empty workshops loads again"):
			return false
	return true

func house(peer: int, index: int) -> String:
	supply(index, Economy.BUILDINGS.player_house.cost())
	var before: Array = sim.data.buildings.keys()
	var result := place(index, "player_house")
	if not check(result == "placed", "player %d builds a house, got %s" % [peer, result]):
		return ""
	for id: String in sim.data.buildings:
		if id not in before:
			sim.data.buildings[id].progress = 100.0
			return id
	return ""

## Tries the cells around the village until the place fits. Any other refusal comes back at once.
func place(index: int, kind: String) -> String:
	stand(index, sim.altar_id(sim.settlement_owner(ids[index])))
	var result := ""
	for x in range(-14, 15):
		for y in range(-14, 15):
			result = command(index + 1, "build", [kind, Vector2i(x, y)])
			if result in ["placed", "cost", "denied"]:
				return result
	return result

func built(kind: String, cell: Vector2i) -> String:
	var id: String = sim.place_building(sim.settlement_owner(ids[0]), kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func stand(index: int, id: String) -> void:
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[id])
	sim.data.players[ids[index]].x = entrance.x
	sim.data.players[ids[index]].y = entrance.y

func supply(index: int, cost: Dictionary) -> void:
	for item: String in cost:
		give(index, item, int(cost[item]))

func give(index: int, item: String, quantity: int) -> void:
	Pack.add(sim.data.players[ids[index]].bag, item, quantity)

func slot_of(index: int, item: String) -> int:
	var bag: Array = sim.data.players[ids[index]].bag
	return bag.find_custom(func(slot: Dictionary) -> bool: return slot.get("item") == item)

func command(peer: int, action: String, args: Array) -> String:
	sim.clock += 0.5
	return sim.command(peer, action, args)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("HOUSE_STORAGE_FAILED ", label)
		quit(1)
	return condition
