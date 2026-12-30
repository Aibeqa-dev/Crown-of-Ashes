extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Saves = preload("res://scripts/save_system.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Station = preload("res://scripts/station_work.gd")
const OWNER_KEY := "chest-qa-owner"
const GUEST_KEY := "chest-qa-guest"
const IRON_GEAR := ["iron_shovel", "iron_sword", "iron_knife", "iron_shield"]

var sim: RefCounted
var owner := ""
var chest_id := ""
var path := "user://chest-qa-%s.json" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	sim = Sim.new()
	if not check(sim.open(1848, path).is_empty(), "open the chest test world"):
		return
	owner = sim.login(1, OWNER_KEY, "Гончар")
	chest_id = sim.place_building(sim.settlement_owner(owner), "warehouse", Vector2i(4, 0), {})
	var chest: Dictionary = sim.data.buildings[chest_id]
	chest.progress = 100.0
	chest.stock = {"stone": 58, "reed": 2}
	var player: Dictionary = sim.data.players[owner]
	var entrance: Vector2i = sim.entrance_of(chest)
	player.x = entrance.x
	player.y = entrance.y
	Pack.add(player.bag, "stone", 60)
	sim.data.version = Saves.CALENDAR_VERSION
	player.bag = player.bag.slice(0, Pack.LEGACY_SLOT_COUNT)
	if not check(sim.save() == OK, "write the old save format"):
		return
	sim = Sim.new()
	if not check(sim.open(0, path).is_empty(), "load the previous version's stock and inventory"):
		return
	owner = sim.login(1, OWNER_KEY, "Гончар")
	player = sim.data.players[owner]
	chest = sim.data.buildings[chest_id]
	if not check(chest.stock.stone == 58 and Pack.summary(player.bag).stone == 60, "recover the old stock and old-size stack without loss"):
		return
	if not check(Pack.add(player.bag, "stone", 160) == 160 and Pack.add(player.bag, "pickaxe", 100) == 100,
			"add more than 120 items and let spare slots hold additional stacks"):
		return
	if not check(int(player.bag[8].qty) == 99 and int(player.bag[9].qty) == 99 and int(player.bag[10].qty) == 22
			and int(player.bag[0].qty) == 99 and int(player.bag[1].qty) == 1 and Pack.valid(player.bag), "materials and tools each cap at 99 per stack"):
		return
	# The steps below name slots, so the stacks move to known places on the hotbar.
	var backpack: Array = player.bag.slice(8, 11)
	player.bag = backpack + player.bag.slice(0, 2) + Pack.new_bag().slice(5)
	var starting_stone := int(Pack.summary(player.bag).stone) + int(chest.stock.stone)
	if not expect(1, [1, "stone"], 99, "stored:99") or not check(player.bag[1].is_empty() and int(player.bag[0].qty) == 99
			and int(chest.stock.stone) == 157, "move the chosen bag slot into the chest beyond the former chest cap"):
		return
	Pack.add_to_slot(player.bag, "wood", 1, 1)
	if not expect(1, [1, "stone"], 1, "invalid_slot") or not expect(1, ["stone", 1], 1, "invalid_slot"):
		return
	if not expect(1, ["stone", 0], 99, "bag_full") or not expect(1, ["stone", -1], 100, "invalid_amount"):
		return
	if not check(int(chest.stock.stone) == 157 and int(player.bag[1].qty) == 1, "invalid moves preserve the chest and bag"):
		return
	Pack.take_from_slot(player.bag, 0, 4)
	starting_stone -= 4
	if not expect(1, ["stone", 0], 99, "withdrawn:4") or not check(int(player.bag[0].qty) == 99 and int(chest.stock.stone) == 153,
			"withdraw only the portion that fits in the requested slot"):
		return
	if not expect(1, [3, "pickaxe"], 99, "stored:99") or not expect(1, ["stone", -1], 99, "withdrawn:99"):
		return
	if not check(int(Pack.summary(player.bag).stone) + int(chest.stock.stone) == starting_stone and int(chest.stock.pickaxe) == 99,
			"automatic withdrawal and tool transfer conserve the exact item amounts"):
		return
	var guest: String = sim.login(2, GUEST_KEY, "Гость")
	sim.data.players[guest].x = entrance.x
	sim.data.players[guest].y = entrance.y
	sim.refresh_spatial()
	if not expect(2, ["stone", -1], 1, "withdrawn:1") or not check(sim.snapshot(guest).storages.has(chest_id),
			"every player shares the chest"):
		return
	player.x += 50
	if not expect(1, ["stone", -1], 1, "near_warehouse"):
		return
	player.x = entrance.x
	for item in IRON_GEAR:
		if not check(Pack.add(player.bag, item, 1) == 1, "put the new item in the bag: " + item):
			return
		var index: int = player.bag.find({"item": item, "qty": 1})
		if not expect(1, [index, item], 1, "stored:1"):
			return
	if not check(Pack.add(player.bag, "iron_sword", 1) == 1, "keep an iron sword in the saved bag as well"):
		return
	if not check(sim.save() == OK, "persist direct transfers"):
		return
	var restored := Sim.new()
	if not check(restored.open(0, path).is_empty() and int(restored.data.version) == Saves.VERSION, "read the updated save format"):
		return
	var saved_bag: Array = restored.data.players[owner].bag
	for index in Pack.SLOT_COUNT:
		var received: Dictionary = saved_bag[index]
		var expected: Dictionary = player.bag[index]
		if not check(received.get("item", "") == expected.get("item", "") and int(received.get("qty", 0)) == int(expected.get("qty", 0)),
				"reload bag slot %d" % index):
			return
	var saved_stock: Dictionary = restored.data.buildings[chest_id].stock
	for item: String in chest.stock:
		if not check(int(saved_stock.get(item, 0)) == int(chest.stock[item]), "reload chest stock for " + item):
			return
	for version in [Saves.TEAM_VERSION, Saves.COMBAT_VERSION]:
		var old: Dictionary = sim.data.duplicate(true)
		old.version = version
		Pack.remove(old.players[owner].bag, "iron_sword", 1)
		for old_player: Dictionary in old.players.values():
			old_player.bag = old_player.bag.slice(0, Pack.LEGACY_SLOT_COUNT)
		for item in IRON_GEAR:
			old.buildings[chest_id].stock.erase(item)
		if not check(Saves.write_world(path + "-legacy", old) == OK and restored.open(0, path + "-legacy").is_empty()
				and int(restored.data.version) == Saves.VERSION
				and int(restored.data.buildings[chest_id].stock.stone) == int(chest.stock.stone)
				and int(Pack.summary(restored.data.players[owner].bag).stone) == int(Pack.summary(player.bag).stone),
				"migrate the bag and chest from JSON v%d" % version):
			return
	if not test_quick_access_migration() or not test_worn_weapons(player) or not test_tool_wear() or not test_bandage():
		return
	for suffix in ["", ".bak", "-legacy", "-legacy.bak", "-quick", "-quick.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("CHEST_TRANSFER_OK old stacks, exact transfers, weapon wear, bandages and v13 to v14 bag migration")
	quit(0)

func test_quick_access_migration() -> bool:
	var migration_path := path + "-quick"
	var legacy: Dictionary = sim.data.duplicate(true)
	legacy.version = Saves.TEAM_SETTLEMENT_VERSION
	for actor: Dictionary in legacy.players.values():
		actor.bag = actor.bag.slice(0, Pack.LEGACY_SLOT_COUNT)
	var old_player: Dictionary = legacy.players[owner]
	old_player.bag[7] = {"item": "stone_sword", "qty": 1, "durabilities": [13]}
	old_player.bag[23] = {"item": "clay", "qty": 5}
	old_player.equipped = 7
	var resident_bag := Pack.new_bag().slice(0, Pack.LEGACY_SLOT_COUNT)
	resident_bag[23] = {"item": "axe", "qty": 1, "durabilities": [9]}
	legacy.npcs["archer"] = {"owner": sim.settlement_owner(owner), "name": "Лучник", "x": old_player.x, "y": old_player.y,
		"bag": resident_bag, "tool": "bow", "tool_durability": 21}
	if not check(Saves.write_world(migration_path, legacy) == OK, "write a v13 world with both 24-slot bags"):
		return false
	var loaded := Saves.load_world(migration_path)
	var restored := Sim.new()
	if not check(loaded.has("data") and restored.open(0, migration_path).is_empty(), "load the v13 world"):
		return false
	var saved_player: Array = loaded.data.players[owner].bag
	var saved_resident: Array = loaded.data.npcs.archer.bag
	var player: Dictionary = restored.data.players[owner]
	var resident: Dictionary = restored.data.npcs.archer
	if not check(Pack.valid(player.bag) and Pack.valid(resident.bag)
			and player.bag.slice(0, Pack.LEGACY_SLOT_COUNT) == saved_player
			and resident.bag.slice(0, Pack.LEGACY_SLOT_COUNT) == saved_resident
			and player.bag.slice(Pack.LEGACY_SLOT_COUNT).count({}) == Pack.HOTBAR_COUNT
			and resident.bag.slice(Pack.LEGACY_SLOT_COUNT).count({}) == Pack.HOTBAR_COUNT,
			"preserve old indices, quantities and wear and append eight empty slots to each bag"):
		return false
	if not check(int(player.equipped) == 7 and Pack.remaining_durability(player.bag[7]) == 13
			and resident.tool == "bow" and int(resident.tool_durability) == 21,
			"preserve equipped items and their wear"):
		return false
	restored.login(1, OWNER_KEY, "Гончар")
	var last := Pack.SLOT_COUNT - 1
	if not check(restored.command(1, "slot_move", [7, last]) == "moved"
			and Pack.remaining_durability(player.bag[last]) == 13 and restored.save() == OK,
			"save a worn hotbar item moved to the last backpack slot"):
		return false
	var reopened := Sim.new()
	return check(reopened.open(0, migration_path).is_empty() and int(reopened.data.version) == Saves.VERSION
		and int(reopened.data.players[owner].equipped) == 7
		and Pack.remaining_durability(reopened.data.players[owner].bag[last]) == 13
		and Pack.remaining_durability(reopened.data.npcs.archer.bag[23]) == 9,
		"round-trip the expanded bags")

func test_worn_weapons(player: Dictionary) -> bool:
	var legacy: Dictionary = sim.data.duplicate(true)
	legacy.version = Saves.COMBAT_VERSION
	var full_bag := Pack.new_bag()
	for index in Pack.LEGACY_SLOT_COUNT:
		Pack.add_to_slot(full_bag, "axe", 99, index)
	for legacy_player: Dictionary in legacy.players.values():
		legacy_player.bag = legacy_player.bag.slice(0, Pack.LEGACY_SLOT_COUNT)
	legacy.players[owner].bag = full_bag.slice(0, Pack.LEGACY_SLOT_COUNT)
	var restored := Sim.new()
	if not check(Saves.write_world(path + "-legacy", legacy) == OK and restored.open(0, path + "-legacy").is_empty()
			and Pack.summary(restored.data.players[owner].bag).axe == Pack.LEGACY_SLOT_COUNT * Pack.STACK_LIMIT
			and Pack.remaining_durability(restored.data.players[owner].bag[0]) == Items.weapon_max_uses("axe"),
			"load a legacy bag packed with 99-item weapon stacks without requiring free slots"):
		return false
	player.bag = Pack.new_bag()
	if not check(Pack.add_with_durability(player.bag, "axe", 11) == 1 and Pack.add_with_durability(player.bag, "axe", 12) == 1
			and Pack.add(player.bag, "axe", 97) == 97 and Pack.move_slot(player.bag, 0, 4) == "moved"
			and Pack.split_slot(player.bag, 4, 2) == "split" and Pack.remaining_durability(player.bag[0]) == 11,
			"move and split a stack with differently worn copies"):
		return false
	if not check(sim.command(1, "slot_drop", [0, 1]) == "dropped:1" and Pack.remaining_durability(player.bag[0]) == 12,
			"drop the selected worn copy and expose the next copy's durability"):
		return false
	var pile: String = sim.data.drops.keys().back()
	if not expect(1, [0, "axe"], 1, "stored:1") or not expect(1, [4, "axe"], 1, "stored:1"):
		return false
	sim.refresh_spatial()
	var stock: Dictionary = sim.snapshot(owner).storages[chest_id].stock
	if not check(stock.axe == 2 and not stock.has(Items.stock_key("axe", 12))
			and sim.save() == OK and restored.open(0, path).is_empty(), "publish normal item totals and load the worn weapons from storage and the ground"):
		return false
	sim = restored
	owner = sim.login(1, OWNER_KEY, "Гончар")
	var bag: Array = sim.data.players[owner].bag
	if not expect(1, ["axe", 6], 2, "withdrawn:2"):
		return false
	if not check(Pack.remaining_durability(bag[6]) == 12 and int(bag[6].qty) == 2
			and sim.command(1, "pickup", [pile]) == "picked_up:1" and Pack.remaining_durability(bag[4]) == 11
			and Pack.summary(bag).axe == 99, "recover both worn axes with no losses after loading"):
		return false
	Pack.add(bag, "stone", 4)
	return check(sim.command(1, "upgrade_weapon", [4, "axe"]) == "weapon_upgraded:2"
		and bag.any(func(slot: Dictionary) -> bool: return slot.get("item") == "axe_2" and Pack.remaining_durability(slot) == 11)
		and Pack.remaining_durability(bag[4]) == Items.weapon_max_uses("axe"),
		"upgrade the worn copy without repairing it or wearing another copy")

func test_tool_wear() -> bool:
	for item: String in Items.TOOLS + Items.WEAPON_VARIANTS:
		var bag := Pack.new_bag()
		var stock := {}
		if not check(Items.weapon_max_uses(item) > 2 and Pack.add_with_durability(bag, item, 1) == 1
				and Pack.add_with_durability(bag, item, 2) == 1 and Pack.add(bag, item, 1) == 1
				and sim.store_stack(bag, stock, 0, 3) == 3 and Items.stock_quantity(stock, item) == 3
				and sim.withdraw_stock(bag, stock, item, 3, 7) == "withdrawn:3" and Pack.valid(bag)
				and Pack.remaining_durability(bag[7]) == 1, "preserve separate uses in storage for " + item):
			return false
		Pack.wear_weapon(bag, 7)
		if not check(bag[7].qty == 2 and Pack.remaining_durability(bag[7]) == 2,
				"break only the first copy of " + item):
			return false
	var receiver := {"tool": "pickaxe", "tool_wear": {"pickaxe": 38}, "bag": Pack.new_bag()}
	var pack := Pack.new_bag()
	if not check(sim.take_resident_equipment(pack, receiver, "tool", "pickaxe") == "withdrawn:1"
			and Pack.remaining_durability(pack[0]) == 2, "transfer a pickaxe from an older resident save"):
		return false
	var carrier := {"cargo": {"iron_shovel": 1}, "cargo_durabilities": {"iron_shovel@7": 1}}
	sim.worker_system.jobs.equip_delivered(carrier, receiver, "iron_shovel")
	return check(carrier.cargo.is_empty() and not carrier.has("cargo_durabilities")
		and receiver.tool == "iron_shovel" and sim.resident_tool_durability(receiver) == 7,
		"equipping a delivered tool keeps its exact wear")

func test_bandage() -> bool:
	var actor := {"bag": Pack.new_bag(), "health": 52.0, "max_health": 70.0}
	Pack.add(actor.bag, "fiber", 4)
	Pack.add(actor.bag, "herbs", 2)
	if not check(Pack.craft(actor.bag, "bandage") == "crafted:bandage"
			and Pack.craft(actor.bag, "bandage") == "crafted:bandage"
			and Pack.summary(actor.bag).fiber == 0 and Pack.summary(actor.bag).herbs == 0,
			"craft bandages by hand using two fiber and one herb each"):
		return false
	if not check(Station.use_item(actor, "bandage") == "healed:15" and Station.use_item(actor, "bandage") == "healed:3"
			and actor.health == 70.0 and Pack.summary(actor.bag).bandage == 0,
			"heal a resident record up to its own maximum"):
		return false
	Pack.add(actor.bag, "bandage", 1)
	return check(Station.use_item(actor, "bandage") == "healthy" and Pack.summary(actor.bag).bandage == 1,
		"keep the bandage when the resident is already at full health")

func expect(peer: int, entry: Array, quantity: int, wanted: String) -> bool:
	sim.clock += 0.2
	var result: String = sim.command(peer, "stock_move", [chest_id, entry, quantity])
	return check(result == wanted, "transfer expected %s but got %s" % [wanted, result])

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("CHEST_TRANSFER_FAILED ", label)
		quit(1)
	return condition
