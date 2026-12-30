extends SceneTree
## Trenches: half a minute of work beside water, two heroes at one cell, residents who help, marked lines, refusals, chains, interruptions, the save, filling in, and raiders at a full moat.
## godot --headless --path . --script res://tests/trench_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const World = preload("res://scripts/world_system.gd")
const Village = preload("res://tests/winter_worlds.gd")
const NONE := Vector2i(1000000, 1000000)
const STEP := 0.1

var sim: Sim
var hero: String
var player: Dictionary
var _failed := false
var _path := "user://trench-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_digging()
	if not _failed:
		_check_pair()
	if not _failed:
		_check_helpers()
	if not _failed:
		_check_line()
	if not _failed:
		_check_moat()
	for suffix in ["", ".bak", "-pair", "-pair.bak", "-helpers", "-helpers.bak", "-line", "-line.bak", "-moat", "-moat.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	if not _failed:
		print("TRENCH_SMOKE_OK dig beside water, two at one cell, residents help, marked lines, refusals, chain, interruption, save, filling in, moat raid")
	quit(int(_failed))

func _open(path: String) -> void:
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "open the world")
	hero = sim.login(1, "trench-hero-trench-hero-trench-hero", "Мирон")
	player = sim.data.players[hero]

func _check_digging() -> void:
	_open(_path)
	sim.clock = 100.0
	sim.data.bandits.clear()
	sim.data.captives.clear()
	sim.data.rescue_camps.clear()
	sim.data.animals.clear()
	var line := _shore()
	_check(line != NONE, "find a bank")
	if _failed:
		return
	var first := line
	var second := line + Vector2i.RIGHT
	_stand(second)
	_check(_dig(first) == "tool_required", "no trench without a shovel")
	Pack.add_with_durability(player.bag, "shovel", 4)
	for slot in player.bag.size():
		if player.bag[slot].get("item", "") == "shovel":
			player.equipped = slot
	_check(_dig(line + Vector2i.RIGHT * 2) == "dig_dry", "a dry cell cannot be dug")
	_check(_dig(line + Vector2i.LEFT) == "dig_ground", "water cannot be dug")
	_check(_dig(line + Vector2i.RIGHT * 6) in ["dig_dry", "too_far"], "nor a far cell")
	_stand(first)
	_check(_dig(first) == "dig_underfoot", "nor the cell underfoot")
	_stand(second)
	_check(_dig(first) == "trench_started", "start beside the water")
	_wait(15.0)
	var seen: Dictionary = _look().players[hero]
	_check(seen.get("digging", {}).get("cell") == first and absf(float(seen.digging.share) - 0.5) < 0.03, "everybody sees half of the work: %s" % [seen.get("digging")])
	_check(sim.world.is_walkable(first), "the cell is still dry")
	# A step aside interrupts the work and keeps what is done.
	sim.input_for(1, Vector2.RIGHT, false, false)
	_wait(0.5)
	sim.input_for(1, Vector2.ZERO, false, false)
	_check(not _look().players[hero].has("digging"), "walking away stops the work")
	_check(Pack.remaining_durability(player.bag[player.equipped]) == 4, "refused and interrupted digs do not wear the shovel")
	_wait(3.0)
	_stand(second)
	_dig(first)
	_wait(13.0)
	_check(not sim.world.is_trench(first), "a cell takes the full 30 seconds")
	_wait(3.0)
	_check(sim.world.is_trench(first) and sim.world.is_swimmable(first), "then water comes in")
	_check(Pack.remaining_durability(player.bag[player.equipped]) == 3, "one finished cell wears the shovel once")
	_check(_look().get("trenches") == PackedInt32Array([first.x, first.y]), "the snapshot carries the trench")
	_stand(line + Vector2i.RIGHT * 2)
	_check(_dig(second) == "trench_started", "the next cell starts at the trench")
	_wait(31.0)
	_check(sim.world.is_trench(second), "the trench grows")
	# Somebody in the cell holds the last spadeful.
	var third := line + Vector2i.RIGHT * 2
	_stand(line + Vector2i.RIGHT * 3)
	_dig(third)
	_wait(28.0)
	sim.data.npcs["n_test"] = {"owner": "", "name": "Лада", "x": third.x, "y": third.y, "health": 100.0, "role": "idle", "state": "idle", "bag": Pack.new_bag(), "tool": ""}
	for step in 50:
		sim.data.npcs["n_test"].x = third.x
		sim.data.npcs["n_test"].y = third.y
		sim.trenches.advance(sim, STEP)
	_check(not sim.world.is_trench(third), "nobody is drowned")
	sim.data.npcs.erase("n_test")
	sim.trenches.advance(sim, STEP)
	_check(sim.world.is_trench(third), "the cell opens once it is free")
	# The save keeps the water and the half-done work.
	_stand(line + Vector2i.RIGHT * 4)
	_dig(line + Vector2i.RIGHT * 3)
	_wait(20.0)
	_check(sim.save() == OK, "save")
	var again := Sim.new()
	_check(again.open(1848, _path).is_empty(), "load")
	_check(Pack.remaining_durability(again.data.players[hero].bag[player.equipped]) == 1, "the last use survives a reload")
	_check(again.world.is_trench(first) and again.world.is_trench(third) and again.world.trench_list().size() == 6, "the trenches are back")
	_check(absf(float(again.data.excavations[Sim.cell_key(line + Vector2i.RIGHT * 3)].seconds) - 20.0) < 0.5, "with the unfinished cell")
	# Filling in.
	_stand(line + Vector2i.RIGHT * 3)
	_check(_dig(third) == "trench_filling", "dig on a trench fills it in")
	_wait(31.0)
	_check(not sim.world.is_trench(third) and sim.world.is_walkable(third) and sim.world.is_trench(second), "land is back")
	_check(player.bag[player.equipped].is_empty(), "the last use fills in a trench, then the shovel breaks")
	_check(_look().trenches.size() == 4, "and the snapshot follows")
	# The map of a guest goes the same way through set_trenches.
	var guest: World = World.new(int(sim.data.seed), int(sim.data.layout))
	guest.get_chunk(guest.chunk_coord(first))
	guest.set_trenches(World.trench_cells(_look().trenches))
	_check(guest.is_swimmable(first) and guest.is_walkable(third), "a guest gets the same land")

## Two heroes at one cell need half the time, for digging and for filling in.
func _check_pair() -> void:
	_open(_path + "-pair")
	sim.clock = 100.0
	for list: String in ["bandits", "captives", "rescue_camps", "animals"]:
		sim.data[list].clear()
	var first := _shore()
	var friend := sim.login(2, "trench-mate-trench-mate-trench-mate", "Лада")
	var mate: Dictionary = sim.data.players[friend]
	for digger: Dictionary in [player, mate]:
		Pack.add_with_durability(digger.bag, "shovel", 2)
		for slot in digger.bag.size():
			if digger.bag[slot].get("item", "") == "shovel":
				digger.equipped = slot
	_stand(first + Vector2i.RIGHT)
	mate.x = first.x + 1
	mate.y = first.y + 1
	for answer: String in ["trench_started", "trench_filling"]:
		var before: bool = sim.world.is_trench(first)
		_check(_dig(first) == answer, "the first hero starts: " + answer)
		sim.intents[friend].erase("dig")
		_check(sim.command(2, "dig", [first]) == answer, "the second joins in: " + answer)
		_wait(14.5)
		_check(sim.world.is_trench(first) == before, "two do not finish before 15 seconds: " + answer)
		_wait(1.0)
		_check(sim.world.is_trench(first) != before, "two finish in 15 seconds: " + answer)
		for digger: Dictionary in [player, mate]:
			_check(Pack.remaining_durability(digger.bag[digger.equipped]) == (0 if before else 1), "each participant spends one use")

## Residents without work come to help the hero and leave with them.
func _check_helpers() -> void:
	_open(_path + "-helpers")
	Village.settle(sim, hero, 200.0, {"log": 20})
	for list: String in ["bandits", "captives", "rescue_camps", "animals"]:
		sim.data[list].clear()
	var first := _shore()
	_stand(first + Vector2i.RIGHT)
	Pack.add(player.bag, "shovel", 1)
	for slot in player.bag.size():
		if player.bag[slot].get("item", "") == "shovel":
			player.equipped = slot
	var people: Array = sim.data.npcs.keys()
	for index in people.size():
		if index < 4:
			var place := first + Vector2i(3 + index, 1 - index % 3)
			sim.data.npcs[people[index]].merge({"x": place.x, "y": place.y, "role": "idle"}, true)
		else:
			sim.data.npcs.erase(people[index])
	people = people.slice(0, 4)
	# The first one has an errand.
	sim.data.npcs[people[0]].role = "lumberjack"
	sim.worker_system.routes[people[0]] = {"task": "order", "path": [], "remaining": 1000.0}
	var center: Vector2 = sim.position(sim.data.settlements[sim.settlement_owner(hero)])
	_check(_dig(first) == "trench_started", "dig with residents around")
	_wait(5.0)
	var helpers := _helpers()
	_check(helpers.size() == 2 and not people[0] in helpers, "two residents without work come: %s" % [helpers])
	for id: String in helpers:
		var place: Vector2 = sim.position(sim.data.npcs[id])
		_check(place.distance_to(Vector2(first)) <= Trenches.REACH and place.distance_to(center) < Vector2(first).distance_to(center),
			"a helper stands at the pit on the side of the village")
		_check(_look().npcs[id].get("digging", {}).get("cell") == first, "everybody sees a helper dig")
	_wait(8.5)
	_check(sim.world.is_trench(first), "three finish a cell in less than 14 seconds")
	_wait(0.5)
	_check(_helpers().is_empty() and not _look().npcs[people[1]].has("digging"), "the helpers are free again")
	# They stay for the next cell and stop with the hero.
	var second := first + Vector2i.RIGHT
	_stand(first + Vector2i.RIGHT * 2)
	_check(_dig(second) in ["trench_started", "occupied"], "go on")
	if sim.trenches.sites(sim).is_empty():
		_check(false, "a helper is in the way of the next cell")
		return
	_wait(4.0)
	_check(_helpers().size() == 2, "they help with the next cell")
	sim.trenches.stop(hero)
	_wait(0.5)
	var done := float(sim.data.excavations[Sim.cell_key(second)].seconds)
	_wait(3.0)
	_check(_helpers().is_empty() and is_equal_approx(done, float(sim.data.excavations[Sim.cell_key(second)].seconds)), "nobody digs without the hero")
	# In the evening residents without work go to the fire instead, see resident_routine.gd.
	sim.calendar_offset -= Sim.Calendar.DAY_SECONDS / 4.0
	# A raid calls everybody away, and a save in the middle of the work leaves nobody stuck.
	_dig(second)
	_wait(2.0)
	_check(not _helpers().is_empty() and sim.save() == OK, "save while they dig")
	var again := Sim.new()
	_check(again.open(1848, _path + "-helpers").is_empty(), "load it")
	_check(again.data.npcs.values().all(func(npc: Dictionary) -> bool: return npc.state != "auto_dig"), "nobody digs after loading")
	var raid: Dictionary = sim.data.first_raid
	raid.state = "active"
	raid.owner = sim.settlement_owner(hero)
	for step in 5:
		sim.worker_system.advance(STEP)
		sim.clock += STEP
	_check(_helpers().is_empty(), "a raid ends the help")
	raid.state = "scheduled"
	# Filling in goes the same way.
	sim.trenches.stop(hero)
	_wait(1.0)
	_stand(second)
	_check(_dig(first) == "trench_filling", "fill in")
	_wait(20.0)
	_check(not sim.world.is_trench(first), "they help to fill in as well")

## A line is marked like a fence. Residents dig it without the hero, and a hero who stands beside it digs as well.
func _check_line() -> void:
	_open(_path + "-line")
	Village.settle(sim, hero, 200.0, {"log": 20})
	# Residents rest from the evening to the morning, so the line is dug by day.
	sim.calendar_offset -= Sim.Calendar.DAY_SECONDS * 0.4
	for list: String in ["bandits", "captives", "rescue_camps", "animals"]:
		sim.data[list].clear()
	var first := _shore()
	var last := first + Vector2i.RIGHT * 3
	_stand(first + Vector2i(1, 1))
	_check(_mark(first, last) == "tool_required", "no marks without a shovel")
	Pack.add(player.bag, "shovel", 1)
	for slot in player.bag.size():
		if player.bag[slot].get("item", "") == "shovel":
			player.equipped = slot
	var shovel_slot := int(player.equipped)
	var uses := Pack.remaining_durability(player.bag[shovel_slot])
	_check(_mark(first + Vector2i.RIGHT, last) == "dig_dry", "a line has to begin at water")
	_check(_mark(first, first + Vector2i.RIGHT * 16) == "trench_line_too_long", "nor may it be endless")
	_check(_mark(first, first + Vector2i.RIGHT) == "trench_marked:2" and _mark(first + Vector2i.RIGHT * 2, last) == "trench_marked:2",
		"mark a line and draw it on")
	_check(Pack.remaining_durability(player.bag[shovel_slot]) == uses, "marking a trench line costs no durability")
	_check(_look().get("trench_plan", PackedInt32Array()).size() == 12, "everybody sees the marks")
	_check(sim.trenches.sites(sim) == ([first] as Array[Vector2i]), "work begins at the water")
	# The hero stands beside the line and does nothing.
	for id: String in sim.data.npcs.keys():
		sim.data.npcs.erase(id)
	_wait(32.0)
	_check(Pack.remaining_durability(player.bag[shovel_slot]) == uses - 1, "the first completed cell costs one use")
	_check(sim.world.is_trench(first) and not sim.world.is_trench(first + Vector2i.RIGHT), "the hero digs the first cell alone")
	_check(_look().players[hero].get("digging", {}).get("cell") == first + Vector2i.RIGHT, "and goes on with the next one")
	_check(sim.save() == OK, "save the line")
	var again := Sim.new()
	_check(again.open(1848, _path + "-line").is_empty(), "load it")
	_check(Trenches.plan_cells(again.trenches.plan_list()).keys().all(func(cell: Vector2i) -> bool: return cell.y == first.y and cell.x > first.x and cell.x <= last.x)
		and again.trenches.plan_list().size() == 9, "three marks are left after loading: %s, %s" % [again.trenches.plan_list(), sim.trenches.plan_list()])
	# Now the hero leaves the work to others.
	player.equipped = (int(player.equipped) + 1) % 8
	for index in 3:
		var place := first + Vector2i(4 + index, 1)
		sim.data.npcs["n_line_%d" % index] = {"owner": sim.settlement_owner(hero), "name": "Лада", "x": place.x, "y": place.y, "health": 100.0, "role": "idle",
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(), "tool": ""}
	_wait(75.0)
	_check(sim.world.trench_list().size() == 8 and sim.trenches.plan_list().is_empty(), "residents finish the line on their own: %s" % [sim.world.trench_list()])
	_check(Pack.remaining_durability(player.bag[shovel_slot]) == uses - 1, "residents do not wear the hero's shovel")
	_check(_helpers().is_empty(), "and are free again")
	# A line over a trench fills it in. The marks can be taken back.
	for slot in player.bag.size():
		if player.bag[slot].get("item", "") == "shovel":
			player.equipped = slot
	_check(_mark(first, last) == "trench_fill_marked:4", "mark the line to be filled in")
	_check(sim.command(1, "dig_cancel", [last]) == "trench_unmarked" and sim.trenches.plan_list().is_empty(), "take the marks back")
	_wait(3.0)
	_check(_helpers().is_empty() and sim.world.trench_list().size() == 8 and not _look().players[hero].has("digging"), "nobody works any more")
	_mark(last, last)
	_wait(35.0)
	_check(not sim.world.is_trench(last) and sim.world.trench_list().size() == 6, "people come from the village to fill a marked trench in")
	_check(sim.save() == OK and again.open(1848, _path + "-line").is_empty() and again.world.trench_list().size() == 6, "the save agrees")

func _mark(from: Vector2i, to: Vector2i) -> String:
	sim.intents[hero].erase("dig_line")
	return sim.command(1, "dig_line", [[from, to], true])

func _helpers() -> Array:
	return sim.worker_system.routes.keys().filter(func(id: String) -> bool: return sim.worker_system.routes[id].task == "auto_dig")

func _check_moat() -> void:
	_open(_path + "-moat")
	# The raiders shall find no other way over the water.
	sim.river.plan.clear()
	sim.river._lay(sim)
	Village.settle(sim, hero, 200.0, {"log": 20})
	var low := Vector2i(100000, 100000)
	var high := -low
	for building: Dictionary in sim.data.buildings.values():
		if building.owner.is_empty():
			continue
		for cell: Vector2i in sim.Placement.building_cells(building):
			low = low.min(cell)
			high = high.max(cell)
	low -= Vector2i.ONE * 3
	high += Vector2i.ONE * 3
	var ring: Array[Vector2i] = []
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			if (x in [low.x, high.x] or y in [low.y, high.y]) and sim.world.is_walkable(cell):
				ring.append(cell)
				sim.data.excavations[Sim.cell_key(cell)] = {"x": x, "y": y, "water": true}
	sim.world.set_trenches(Trenches.saved(sim.data))
	sim.land_changed()
	for id: String in sim.data.npcs.keys():
		sim.data.npcs.erase(id)
	sim.data.animals.clear()
	print("moat of %d cells" % ring.size())
	var raid: Dictionary = sim.data.first_raid
	sim.clock = float(raid.due_at) - 0.5
	var worst := 0
	var waded := {}
	var inside := {}
	var hurt := {}
	var center: Dictionary = sim.data.buildings[sim.altar_id(sim.settlement_owner(hero))]
	var inner := Rect2(Vector2(low) + Vector2.ONE * 0.6, Vector2(high - low) - Vector2.ONE * 1.2)
	player.x = center.x
	player.y = center.y + 2
	var started := false
	for step in 3000:
		var before := Time.get_ticks_usec()
		sim.advance(STEP)
		worst = maxi(worst, Time.get_ticks_usec() - before)
		player.health = 100.0
		for id: String in sim.data.bandits:
			var bandit: Dictionary = sim.data.bandits[id]
			if bandit.get("raid_id", "") != raid.id:
				continue
			started = true
			if sim.sunk.has(id):
				waded[id] = true
			if inner.has_point(Sim.position(bandit)):
				inside[id] = true
				hurt[id] = float(bandit.health)
		if inside.size() >= 3:
			break
	print("raid %s, waded %d, inside %d, health %s, slowest step %.0f ms" % [raid.state, waded.size(), inside.size(), hurt.values(), worst / 1000.0])
	_check(started, "a moat all around does not cancel the raid")
	_check(waded.size() >= 3 and inside.size() >= 3, "raiders wade through and reach the village")
	_check(worst < 400000, "without freezing the server")

## The first cell of dry open land that starts right of water and goes on for seven cells.
func _shore() -> Vector2i:
	var world: World = sim.world
	var bounds := world.map_bounds()
	for y in range(bounds.position.y + 4, bounds.end.y - 4):
		for x in range(bounds.position.x + 4, bounds.end.x - 12):
			var cell := Vector2i(x, y)
			if not world.is_swimmable(cell + Vector2i.LEFT) or not world.is_walkable(cell):
				continue
			if range(7).all(func(step: int) -> bool:
					return range(-1, 2).all(func(row: int) -> bool:
						var there := cell + Vector2i(step, row)
						return world.is_walkable(there) and (row != 0 or world.resource_at(there).is_empty()))):
				return cell
	return NONE

func _stand(cell: Vector2i) -> void:
	player.x = cell.x
	player.y = cell.y

func _dig(cell: Vector2i) -> String:
	# Commands may not follow each other too fast.
	sim.intents[hero].erase("dig")
	return sim.command(1, "dig", [cell])

func _look() -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(hero)

func _wait(seconds: float) -> void:
	for step in roundi(seconds / STEP):
		player.health = 100.0
		sim.advance(STEP)

func _check(value: bool, what: String) -> void:
	if not value:
		_failed = true
		printerr("TRENCH_SMOKE_FAILED ", what)
