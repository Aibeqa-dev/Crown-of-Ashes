extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const KEY := "abababababababababababababababababababababababab"

class FlatWorld extends World:
	var sources: Dictionary = {}

	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(cell: Vector2i) -> String:
		return str(sources.get(cell, {}).get("kind", ""))

	func resource_amount(cell: Vector2i, kind: String) -> int:
		return int(sources[cell].amount) if resource_at(cell) == kind else 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not (_logs_in_one_trip() and _limited_space() and _withdraw_and_reload() and _transfer()):
		quit(1)
		return
	print("RESIDENT_BATCH_SMOKE_OK one delivery, available pack space, withdrawal and reload, large transfer")
	quit(0)

func _logs_in_one_trip() -> bool:
	var fixture := _village()
	if fixture.is_empty() or not _gather(fixture, "log", 50, 13, 4):
		return false
	var deliveries := _deliveries(fixture, "log")
	var spill := 0
	for drop: Dictionary in fixture.game.data.drops.values():
		if drop.item == "log":
			spill += int(drop.qty)
	return _check(deliveries == [50] and fixture.npc.last_task.done == 50 and spill == 2,
		"deliver 50 logs from thirteen trees in one trip, with two extra logs left on the ground (%s, %d)" % [deliveries, spill])

func _limited_space() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var stone := (Pack.SLOT_COUNT - 1) * Pack.STACK_LIMIT
	Pack.add(fixture.npc.bag, "stone", stone)
	Pack.add(fixture.npc.bag, "log", Pack.STACK_LIMIT - 2)
	if not _gather(fixture, "log", 4, 2, 3):
		return false
	var deliveries := _deliveries(fixture, "log")
	var personal := Pack.summary(fixture.npc.bag)
	return _check(deliveries == [2, 2] and personal.log == Pack.STACK_LIMIT - 2 and personal.stone == stone,
		"use only the two available places in the log stack and retain all personal items (%s)" % [deliveries])

func _withdraw_and_reload() -> bool:
	var fixture := _village()
	if fixture.is_empty() or not _gather(fixture, "branch", 120, 13, 10):
		return false
	var game: RefCounted = fixture.game
	var npc: Dictionary = fixture.npc
	var slot := -1
	var slot_amount := 0
	for frame in 600:
		game.advance(0.25)
		var bag: Array = game.resident_inventory(npc).bag
		for index in bag.size():
			if bag[index].get("item") == "branch" and int(bag[index].qty) >= 10:
				slot = index
				slot_amount = int(bag[index].qty)
				break
		if slot >= 0 or not _stock(fixture).is_empty():
			break
	if not _check(slot >= 0 and _stock(fixture).is_empty() and npc.task.done == 0,
			"show pending branches in the ordinary resident inventory before delivery"):
		return false
	var player: Dictionary = game.data.players[fixture.owner]
	player.merge({"x": npc.x, "y": npc.y}, true)
	if not _check(game.command(1, "resident_item_move", [fixture.id, false, slot, "branch", 3]) == "withdrawn:3"
			and Pack.summary(player.bag).branch == 3 and npc.task.done == 0,
			"take three pending branches through the inventory without crediting the quota"):
		return false
	var saved_path: String = game.save_path
	if not _check(game.save() == OK, "save a partly withdrawn resident load"):
		return false
	var restored := Sim.new()
	var opened := restored.open(1848, saved_path)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path + suffix))
	if not _check(opened.is_empty(), "load the resident and its pending delivery"):
		return false
	restored.world = fixture.world
	restored.last_save = INF
	fixture.game = restored
	fixture.npc = restored.data.npcs[fixture.id]
	if not _check(Pack.summary(restored.resident_inventory(fixture.npc).bag).branch == slot_amount - 3,
			"reload exactly the pending branches left in the bag"):
		return false
	var deliveries := _deliveries(fixture, "branch")
	return _check(deliveries == [120] and fixture.npc.last_task.done == 120
			and Pack.summary(restored.data.players[fixture.owner].bag).branch == 3,
			"replace the withdrawn cargo and deliver 120 branches across two stacks in one trip (%s)" % [deliveries])

func _transfer() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var source := _building(game, fixture.owner, "warehouse", Vector2i(9, 5))
	var stock: Dictionary = game.data.buildings[source].stock
	stock.stone = 135
	if not _check(game.command(1, "resident_task", [fixture.id, {
		"kind": "transfer", "item": "stone", "amount": 120, "source": source, "destination": fixture.chest,
	}]) == "task_assigned", "assign transfer between two chests"):
		return false
	var deliveries := _deliveries(fixture, "stone")
	return _check(deliveries == [120] and stock.stone == 15,
		"transfer 120 stones across two stacks while leaving 15 at the source (%s)" % [deliveries])

func _village() -> Dictionary:
	var game := Sim.new()
	if not _check(game.open(1848, "user://resident-batch-%d.json" % Time.get_ticks_usec()).is_empty(), "open isolated worksite"):
		return {}
	var world := FlatWorld.new(1848)
	game.world = world
	game.last_save = INF
	var owner := game.login(1, KEY, "Batch owner")
	var center := _building(game, owner, "settlement_center", Vector2i.ZERO)
	var chest := _building(game, owner, "warehouse", Vector2i(-2, 5))
	var entrance := game.entrance_of(game.data.buildings[center])
	game.data.players[owner].merge({"x": entrance.x, "y": entrance.y}, true)
	var start := Vector2i(4, 5)
	game.send_rescued_resident(game.settlement_owner(owner), {"name": "Batch resident"}, "", start, start)
	game.advance(0.25)
	var id: String = game.data.npcs.keys()[0]
	var npc: Dictionary = game.data.npcs[id]
	npc.tool = "axe"
	npc.auto_gear = false
	return {"game": game, "world": world, "owner": owner, "chest": chest, "id": id, "npc": npc}

func _building(game: RefCounted, owner: String, kind: String, cell: Vector2i) -> String:
	var id: String = game.place_building(game.settlement_owner(owner), kind, cell, {})
	var building: Dictionary = game.data.buildings[id]
	building.progress = 100.0
	game.building_finished(building)
	return id

func _gather(fixture: Dictionary, item: String, quota: int, deposits: int, quantity: int) -> bool:
	var world: FlatWorld = fixture.world
	var kind := "wood" if item == "log" else item
	for index in deposits:
		world.sources[Vector2i(6 + 2 * (index % 4), 6 + 2 * (index >> 2))] = {"kind": kind, "amount": quantity}
	return _check(fixture.game.command(1, "resident_task", [fixture.id, {"kind": "gather", "item": item, "amount": quota}])
		== "task_assigned", "assign gathering quota for %s" % item)

func _stock(fixture: Dictionary) -> Dictionary:
	return fixture.game.data.buildings[fixture.chest].stock

func _deliveries(fixture: Dictionary, item: String) -> Array[int]:
	var stock := _stock(fixture)
	var batches: Array[int] = []
	var previous := 0
	for frame in 1500:
		fixture.game.advance(0.25)
		var current := int(stock.get(item, 0))
		if current != previous:
			batches.append(current - previous)
			previous = current
		if fixture.npc.job_status == "completed":
			break
	return batches

func _check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("RESIDENT_BATCH_SMOKE_FAILED ", label)
	return ok
