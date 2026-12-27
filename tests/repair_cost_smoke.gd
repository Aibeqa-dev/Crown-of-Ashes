extends "res://tests/demolish_smoke.gd"
## Mending buildings takes materials: how much, from where, and what happens when they run out.

const RepairCost = preload("res://scripts/repair_cost.gd")

func _run() -> void:
	sim = Sim.new()
	check(sim.open(1848, save_path).is_empty(), "start a fresh world")
	hero = sim.login(1, "repair-owner", "Hero")
	village = sim.settlement_owner(hero)
	player = sim.data.players[hero]
	var spawn := Vector2i(player.spawn_x, player.spawn_y)
	sim.building_finished(sim.data.buildings[raise("settlement_center", spawn)])
	var cell := spawn + Vector2i(5, 0)

	_mirrors_demolition()
	_small_repairs_add_up()
	_hero_pays(cell)
	_runs_out(cell)
	_shared_storage(cell, spawn + Vector2i(-5, 0))
	_builder(cell, spawn + Vector2i(-5, 0))
	_trap(cell)
	_survives_saving(cell)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("REPAIR_COST_SMOKE_OK" if _passed else "REPAIR_COST_SMOKE_FAILED")
	quit(0 if _passed else 1)

func _mirrors_demolition() -> void:
	for kind: String in Sim.BUILDINGS:
		var strength := float(Sim.BUILDINGS[kind].hit_points)
		var building := {"type": kind, "hp": strength, "progress": 100.0}
		check(RepairCost.full_price(building).is_empty(), "a sound %s needs nothing" % kind)
		var whole: Dictionary = Demolition.refund(building)
		building.hp = 0.0
		check(RepairCost.full_price(building) == whole, "a ruined %s takes what a sound one returns" % kind)

func _small_repairs_add_up() -> void:
	for kind: String in Sim.BUILDINGS:
		var strength := float(Sim.BUILDINGS[kind].hit_points)
		var building := {"type": kind, "hp": strength, "progress": 100.0}
		var taken := {}
		# Twenty full repairs by two points: exactly ten times the price of the building.
		for turn in int(strength * 10.0):
			building.hp = strength - 2.0
			Demolition._add(taken, RepairCost.price(building, 2.0))
			RepairCost.mend(building, 2.0)
		var expected: Dictionary = Sim.BUILDINGS[kind].cost()
		for item: String in expected:
			check(absi(int(taken.get(item, 0)) - 10 * int(expected[item])) <= 1, "%s: small repairs cost as much %s as big ones, %s" % [kind, item, taken])

func _hero_pays(cell: Vector2i) -> void:
	var id := raise("house", cell)
	var house: Dictionary = sim.data.buildings[id]
	house.hp = 60.0
	var price: Dictionary = RepairCost.full_price(house)
	check(price == {"log": 3, "wood": 2, "reed": 2, "rope": 1}, "half of a house takes a quarter of its price, got %s" % price)
	player.bag = Pack.new_bag()
	stand_at(house)
	check(work(id) == "repair_cost" and not sim.intents[hero].has("work_on"), "no repair with empty hands")
	give(price)
	give({"stone": 3})
	check(work(id) == "working", "the repair starts")
	pass_time(3.0)
	check(house.hp > 60.0 and house.hp < 120.0, "it takes time")
	sim.intents[hero].erase("work_on")
	pass_time(1.0)
	check(work(id) == "working", "and goes on after a break")
	pass_time(5.0)
	check(house.hp == 120.0 and carried() == {"stone": 3}, "in the end the hero paid exactly the price, left %s" % carried())
	check(work(id) == "healthy_building", "then there is nothing to mend")
	take_down(1, id)

func _runs_out(cell: Vector2i) -> void:
	var id := raise("stone_fence", cell)
	var fence: Dictionary = sim.data.buildings[id]
	fence.hp = 10.0
	player.bag = Pack.new_bag()
	give({"stone": 2, "clay": 1})
	stand_at(fence)
	check(work(id) == "working", "a few stones are enough to begin")
	pass_time(30.0)
	check(fence.hp > 100.0 and fence.hp < 260.0 and carried().is_empty(), "the fence is mended as far as the stones go: %.1f" % fence.hp)
	check(not sim.intents[hero].has("work_on") and work(id) == "repair_cost", "and the work stops")
	give({"stone": 1})
	check(work(id) == "working", "one more stone moves it on")
	take_down(1, id)

func _shared_storage(cell: Vector2i, yard: Vector2i) -> void:
	var store: Dictionary = sim.data.buildings[raise("warehouse", yard)]
	store.stock = {"stone": 10, "clay": 2}
	var id := raise("stone_fence", cell)
	var fence: Dictionary = sim.data.buildings[id]
	fence.hp = 130.0
	var price: Dictionary = RepairCost.full_price(fence)
	player.bag = Pack.new_bag()
	stand_at(fence)
	check(work(id) == "working", "the shared storage pays for a hero with an empty bag")
	pass_time(15.0)
	check(fence.hp == 260.0 and int(store.stock.stone) == 10 - int(price.stone), "with the same price")
	take_down(1, id)
	store.stock = {}

func _builder(cell: Vector2i, yard: Vector2i) -> void:
	var store: Dictionary = sim.data.buildings[sim.footprint[yard]]
	var id := raise("stone_fence", cell)
	var fence: Dictionary = sim.data.buildings[id]
	fence.hp = 130.0
	var worker := {"owner": village, "x": float(player.x), "y": float(player.y)}
	check(not sim.worker_system.choose_building_task(sim, "builder", worker, Vector2i(sim.entrance_of(fence))), "a builder does not go where there is nothing to work with")
	store.stock = {"stone": 10, "clay": 2}
	check(sim.worker_system.choose_building_task(sim, "builder", worker, Vector2i(sim.entrance_of(fence))), "and goes when there is")
	sim.worker_system.routes.erase("builder")
	for turn in 60:
		if sim.worker_system.work(sim, fence, 0.35):
			break
	check(fence.hp == 260.0 and int(store.stock.stone) < 10, "the materials come from the storage")
	store.stock = {}
	fence.hp = 130.0
	fence.erase("mended")
	check(sim.worker_system.work(sim, fence, 0.35) and fence.hp == 130.0, "without them the builder leaves")
	take_down(1, id)

func _trap(cell: Vector2i) -> void:
	var id := raise("jaw_trap", cell)
	var trap: Dictionary = sim.data.buildings[id]
	trap.sprung = true
	trap.hp = 1.0
	player.bag = Pack.new_bag()
	stand_at(trap)
	check(work(id) == "working", "a sprung trap is set again for free")
	pass_time(5.0)
	check(not trap.has("sprung") and not trap.has("mended"), "and works again")
	take_down(1, id)

func _survives_saving(cell: Vector2i) -> void:
	var id := raise("stone_fence", cell)
	sim.data.buildings[id].hp = 200.0
	RepairCost.mend(sim.data.buildings[id], 7.0)
	sim.save()
	var again := Sim.new()
	check(again.open(1848, save_path).is_empty() and float(again.data.buildings[id].mended) == 7.0, "what is paid for is kept in the save")

func work(id: String) -> String:
	sim.clock += 1.0
	return sim.command(1, "work", [id])

func pass_time(seconds: float) -> void:
	for step in int(seconds / 0.25):
		sim.worker_system.advance(0.25)
		sim.traps.advance(0.25)

func stand_at(building: Dictionary) -> void:
	var entrance := Vector2(sim.entrance_of(building))
	player.x = entrance.x
	player.y = entrance.y

func give(items: Dictionary) -> void:
	for item: String in items:
		Pack.add(player.bag, item, items[item])
