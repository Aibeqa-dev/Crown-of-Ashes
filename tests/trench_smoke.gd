extends SceneTree
## Trenches: half a minute of work beside water, two heroes at one cell, refusals, chains, interruptions, the save, filling in, and raiders at a full moat.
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
		_check_moat()
	for suffix in ["", ".bak", "-pair", "-pair.bak", "-moat", "-moat.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	if not _failed:
		print("TRENCH_SMOKE_OK dig beside water, two at one cell, refusals, chain, interruption, save, filling in, moat raid")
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
