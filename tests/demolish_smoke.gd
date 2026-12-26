extends SceneTree
## Taking buildings down: what comes back, who may do it, and what is left of the village afterwards.

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Demolition = preload("res://scripts/demolition.gd")
const Settings = preload("res://scripts/settings_system.gd")

var sim: RefCounted
var hero: String
var friend: String
var village: String
var player: Dictionary
var save_path := "user://demolish-smoke-%d.json" % Time.get_ticks_usec()
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	sim = Sim.new()
	check(sim.open(1848, save_path).is_empty(), "start a fresh world")
	hero = sim.login(1, "demolish-owner", "Hero")
	friend = sim.login(2, "demolish-friend", "Friend")
	village = sim.settlement_owner(hero)
	player = sim.data.players[hero]
	var spawn := Vector2i(player.spawn_x, player.spawn_y)
	var center := raise("settlement_center", spawn)
	sim.building_finished(sim.data.buildings[center])

	_site_returns_everything(spawn + Vector2i(5, 0))
	_finished_returns_half(spawn + Vector2i(5, 0))
	_every_kind(spawn + Vector2i(5, 0))
	_gate(spawn + Vector2i(5, 0))
	_stock_and_full_bag(spawn + Vector2i(5, 0))
	_houses(spawn + Vector2i(5, 0))
	_refusals(spawn + Vector2i(5, 0))
	_center(center, spawn)
	var settings := Settings.new()
	var old := Settings.DEFAULT_KEYS.duplicate()
	old.erase("demolish")
	old.map = KEY_X
	var keys: Dictionary = settings._normalize_keys(old)
	check(keys.map == KEY_X and keys.demolish != KEY_X, "a key that the player already uses stays with its action")
	settings.free()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("DEMOLISH_SMOKE_OK" if _passed else "DEMOLISH_SMOKE_FAILED")
	quit(0 if _passed else 1)

func _site_returns_everything(cell: Vector2i) -> void:
	player.bag = Pack.new_bag()
	var price: Dictionary = Sim.BUILDINGS.wood_fence.cost()
	var id: String = sim.place_building(village, "wood_fence", cell, price, 0, hero)
	sim.data.buildings[id].progress = 60.0
	sim.worker_system.queue_construction(id)
	sim.intents[hero].work_on = id
	check(take_down(1, id) == "demolished" and gone(id, cell), "an unfinished fence goes")
	check(carried() == price, "with all its materials")
	check(not sim.intents[hero].has("work_on"), "and nobody works on it any more")

func _finished_returns_half(cell: Vector2i) -> void:
	player.bag = Pack.new_bag()
	var id := raise("stone_fence", cell)
	var cost: Dictionary = Sim.BUILDINGS.stone_fence.cost()
	var refund: Dictionary = Demolition.refund(sim.data.buildings[id])
	for item: String in cost:
		check(refund[item] == ceili(int(cost[item]) * 0.5), "half of " + item)
	sim.data.buildings[id].hp = 1.0
	for item: String in cost:
		check(int(Demolition.refund(sim.data.buildings[id])[item]) <= int(refund[item]), "a ruin returns no more")
	sim.data.buildings[id].hp = float(Sim.BUILDINGS.stone_fence.hit_points)
	check(take_down(1, id) == "demolished" and carried() == refund, "the backpack gets what was promised")
	var upgraded := raise("wood_fence", cell)
	sim.data.buildings[upgraded].upgrade_to = "stone_fence"
	var promised: Dictionary = Demolition.refund(sim.data.buildings[upgraded])
	for item: String in cost:
		check(int(promised.get(item, 0)) >= int(cost[item]), "a started upgrade returns its " + item)
	take_down(1, upgraded)

func _every_kind(cell: Vector2i) -> void:
	for kind: String in Sim.BUILDINGS:
		if kind == "settlement_center" or Sim.BUILDINGS[kind].function_id == "fence_upgrade":
			continue
		player.bag = Pack.new_bag()
		var id := raise(kind, cell)
		var record: Dictionary = sim.data.buildings[id]
		var cells := Placement.building_cells(record)
		var answer := take_down(1, id)
		check(answer.begins_with("demolished"), "%s goes, got %s" % [kind, answer])
		check(cells.all(func(square: Vector2i) -> bool: return gone(id, square)), "nothing is left of " + kind)

func _gate(cell: Vector2i) -> void:
	player.bag = Pack.new_bag()
	var gate := raise("wood_fence", cell)
	raise("wood_fence", cell + Vector2i.LEFT)
	raise("wood_fence", cell + Vector2i.RIGHT)
	sim._widen_gate(gate, "x")
	sim.data.buildings[gate].gate_open = true
	sim._sync_gate_passage(sim.data.buildings[gate])
	var expected := {}
	for item: String in Sim.BUILDINGS.wood_fence.cost():
		expected[item] = 3 * int(Sim.BUILDINGS.wood_fence.cost()[item])
	for item: String in Placement.GATE_COSTS.wood_fence:
		expected[item] = int(expected.get(item, 0)) + int(Placement.GATE_COSTS.wood_fence[item])
	for item: String in expected:
		expected[item] = ceili(expected[item] * 0.5)
	check(take_down(1, gate) == "demolished" and carried() == expected, "a gate returns half of its three sections and of the gate")
	for step in range(-1, 2):
		check(gone(gate, cell + Vector2i(step, 0)), "the whole opening is free")

func _stock_and_full_bag(cell: Vector2i) -> void:
	player.bag = Pack.new_bag()
	var id := raise("warehouse", cell)
	sim.data.buildings[id].stock = {"stone": 30}
	var before: int = lying("stone")
	check(take_down(1, id) == "demolished_spilled" and lying("stone") - before == 30, "what a warehouse held stays on the ground")
	for index in player.bag.size():
		player.bag[index] = {"item": "stone", "qty": Pack.stack_limit("stone")}
	var fence := raise("wood_fence", cell)
	var logs: int = lying("log")
	check(take_down(1, fence) == "demolished_spilled" and lying("log") > logs, "materials that do not fit are not lost")
	player.bag = Pack.new_bag()

func _houses(cell: Vector2i) -> void:
	var home := raise("player_house", cell, friend)
	sim.data.buildings[home].stock = {"stone": 5}
	check(take_down(1, home) == "demolish_not_yours" and sim.data.buildings.has(home), "nobody takes down the house of a friend")
	check(sim.command(2, "demolish", [home]).begins_with("demolished"), "its keeper does")

func _refusals(cell: Vector2i) -> void:
	var fence := raise("wood_fence", cell)
	var place: Vector2 = Vector2(player.x, player.y)
	player.x = cell.x + Placement.MAX_DISTANCE + 1.0
	player.y = float(cell.y)
	check(take_down(1, fence) == "too_far", "not from far away")
	player.x = place.x
	player.y = place.y
	sim.data.buildings[fence].owner = "strangers"
	check(take_down(1, fence) == "denied", "not a building of others")
	sim.data.buildings[fence].owner = village
	check(take_down(1, "b999999").is_empty() and take_down(1, 7) == "denied", "a missing building and a wrong message are harmless")
	check(take_down(1, fence) == "demolished", "and then it goes")

func _center(center: String, spawn: Vector2i) -> void:
	check(take_down(1, center).begins_with("demolished") and sim.center_rebuild_required(village), "without its center the village has to build a new one")
	check(sim.command(1, "build", ["house", spawn + Vector2i(5, 0), 0]) == "rebuild_center_first", "before anything else")
	for item: String in Sim.BUILDINGS.settlement_center.cost():
		Pack.add(player.bag, item, Sim.BUILDINGS.settlement_center.cost()[item])
	sim.clock += 1.0
	var answer := "nowhere"
	for ring in range(2, 11):
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if answer != "placed":
				sim.clock += 1.0
				answer = sim.command(1, "build", ["settlement_center", spawn + direction * ring, 0])
	check(answer == "placed", "a new center can be placed, got " + answer)
	var site: String = sim.data.settlements[village].center_rebuild_site
	check(take_down(1, site) == "demolished" and sim.center_rebuild_required(village) and not sim.center_rebuild_placed(village), "and moved while it is a site")

func raise(kind: String, cell: Vector2i, builder := "") -> String:
	var id: String = sim.place_building(village, kind, cell, {}, 0, hero if builder.is_empty() else builder)
	sim.data.buildings[id].progress = 100.0
	return id

func take_down(peer: int, id: Variant) -> String:
	sim.clock += 1.0
	return sim.command(peer, "demolish", [id])

func carried() -> Dictionary:
	var totals: Dictionary = Pack.summary(player.bag)
	for item: String in totals.keys():
		if int(totals[item]) == 0:
			totals.erase(item)
	return totals

func gone(id: String, cell: Vector2i) -> bool:
	return not sim.data.buildings.has(id) and not sim.footprint.has(cell) and not sim.open_gate_cells.has(cell) \
		and id not in sim.by_owner.get(village, [])

func lying(item: String) -> int:
	var total := 0
	for drop: Dictionary in sim.data.drops.values():
		if drop.item == item:
			total += int(drop.qty)
	return total

func check(condition: bool, label: String) -> void:
	if not condition:
		_passed = false
		printerr("FAIL: " + label)
