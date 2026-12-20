extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Saves = preload("res://scripts/save_system.gd")
const OWNER_KEY := "chest-qa-owner"
const GUEST_KEY := "chest-qa-guest"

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
	chest_id = sim.place_building(owner, "chest", Vector2i(4, 0), {})
	var chest: Dictionary = sim.data.buildings[chest_id]
	chest.progress = 100.0
	chest.stock = {"stone": 58, "reed": 2}
	var player: Dictionary = sim.data.players[owner]
	var entrance: Vector2i = sim.entrance_of(chest)
	player.x = entrance.x
	player.y = entrance.y
	Pack.add(player.bag, "stone", 60)
	sim.data.version = Saves.CALENDAR_VERSION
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
	if not check(int(player.bag[0].qty) == 99 and int(player.bag[1].qty) == 99 and int(player.bag[2].qty) == 22
			and int(player.bag[3].qty) == 99 and int(player.bag[4].qty) == 1 and Pack.valid(player.bag), "materials and tools each cap at 99 per stack"):
		return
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
	if not expect(2, ["stone", -1], 1, "denied") or not check(not sim.snapshot(guest).storages.has(chest_id),
			"foreign players cannot inspect or alter private storage"):
		return
	player.x += 50
	if not expect(1, ["stone", -1], 1, "near_warehouse"):
		return
	player.x = entrance.x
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
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("CHEST_TRANSFER_OK old save, 99 per stack, exact drag targets, no total limit, access checks and reload")
	quit(0)

func expect(peer: int, entry: Array, quantity: int, wanted: String) -> bool:
	sim.clock += 0.2
	var result: String = sim.command(peer, "stock_move", [chest_id, entry, quantity])
	return check(result == wanted, "transfer expected %s but got %s" % [wanted, result])

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("CHEST_TRANSFER_FAILED ", label)
		quit(1)
	return condition
