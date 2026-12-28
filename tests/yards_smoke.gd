extends SceneTree
## Carts, haystacks and firewood stop heroes, residents and raiders, close no way and are the same for the guest.

const Sim = preload("res://scripts/simulation.gd")
const Yards = preload("res://scripts/yards.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const World = preload("res://scripts/world_system.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const STEP := 1.0 / 60.0

var sim: Sim
var hero: String
var player: Dictionary
var serial := 0
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	sim = Sim.new()
	var path := "user://yards-%d.json" % Time.get_ticks_usec()
	sim.open(Worlds.SEED, path)
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	player = sim.data.players[hero]
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero).duplicate(true)
	var kinds := {}
	for id: String in sim.yards.plan:
		for thing: Array in sim.yards.plan[id]:
			if Yards.SOLID.has(thing[0]):
				kinds[thing[0]] = true
	_check(kinds.size() == Yards.SOLID.size(), "The village has every kind of solid thing: %s" % [kinds.keys()])
	# The abandoned village is out of sight.
	var own: Array = sim.data.buildings.keys().filter(func(id: String) -> bool: return not sim.data.buildings[id].owner.is_empty())
	var near := Yards.solid_of(own.map(func(id: String) -> Dictionary: return {"yard": sim.yards.plan.get(id, [])}))
	_check(not near.is_empty() and Yards.solid_of(frame.buildings.values()) == near, "The guest hears of the same %d things" % near.size())
	_check_ways()
	_check_hero()
	_check_walkers()
	_check_building(path)
	print("YARDS_OK" if _passed else "YARDS_FAILED")
	quit(0 if _passed else 1)

## Every free cell of the village can still be reached from the others as before the things were there.
func _check_ways() -> void:
	var middle := Vector2i(Sim.position(sim.data.settlements.values()[0]).round())
	var before := _groups(middle, false)
	var after := _groups(middle, true)
	var pairs := {}
	for cell: Vector2i in after:
		pairs[[before[cell], after[cell]]] = true
	_check(pairs.size() == _count(before, after), "No thing closes a way")
	for id: String in sim.data.buildings:
		var building: Dictionary = sim.data.buildings[id]
		if not Placement.is_fence(building.type):
			_check_quietly(not sim.yards.solid.has(Placement.entrance_of(building)), "A thing stands in a door")

static func _count(before: Dictionary, after: Dictionary) -> int:
	var kept := {}
	for cell: Vector2i in after:
		kept[before[cell]] = true
	return kept.size()

func _groups(middle: Vector2i, with_things: bool) -> Dictionary:
	var open := {}
	for x in range(-22, 23):
		for y in range(-22, 23):
			var cell := middle + Vector2i(x, y)
			if sim.world.is_walkable(cell) and not sim.footprint.has(cell) and not Obstacles.RESOURCES.has(sim.world.resource_at(cell)) \
					and not (with_things and sim.yards.solid.has(cell)):
				open[cell] = true
	var groups := {}
	for start: Vector2i in open:
		if groups.has(start):
			continue
		groups[start] = start
		var queue: Array[Vector2i] = [start]
		while not queue.is_empty():
			var at: Vector2i = queue.pop_back()
			for side in World.DIRECTIONS:
				if open.has(at + side) and not groups.has(at + side):
					groups[at + side] = start
					queue.append(at + side)
	return groups

func _check_hero() -> void:
	sim.data.bandits.clear()
	for camp: Dictionary in sim.data.rescue_camps.values():
		camp.guards.clear()
	for cell: Vector2i in sim.yards.solid:
		var radius: float = sim.yards.solid[cell]
		var nearest := INF
		var apart := 0.0
		var walks := 0
		for turn in 8:
			var direction := Vector2.from_angle(TAU * turn / 8.0)
			var start := Vector2(cell) - direction * 1.1
			if not sim.can_move(start) or sim._obstacle_radius(Vector2i(start.round())) > 0.0:
				continue
			walks += 1
			for dash: bool in [false, true]:
				var way := _walk(start, direction, Vector2(cell), dash)
				nearest = minf(nearest, way.x)
				if not dash:
					apart = maxf(apart, way.y)
		_check_quietly(walks > 0 and nearest > radius - 0.02, "The hero walks through a thing: %.2f of %.2f" % [nearest, radius])
		_check_quietly(apart < 0.03, "The guest goes another way around a thing: %.3f" % apart)
	_check(true, "The hero walked and dashed against %d things" % sim.yards.solid.size())

func _walk(start: Vector2, direction: Vector2, target: Vector2, dash: bool) -> Vector2:
	# Calm air, so that nobody walks slower against a storm.
	sim.calendar_offset = 20.0 - sim.clock
	player.merge({"x": start.x, "y": start.y, "stamina": 100.0, "health": 100.0}, true)
	sim.intents[hero].erase("dash")
	sim.intents[hero].erase("snow")
	if dash:
		sim.intents[hero].dash = {"direction": direction, "until": sim.clock + 0.28}
	var guest := Prediction.new()
	guest.setup(sim.world)
	var nearest := INF
	var apart := 0.0
	for tick in 40:
		serial += 1
		sim.input_for(1, direction, false, false, serial)
		if tick == 0:
			sim.refresh_spatial()
			var frame: Dictionary = sim.snapshot(hero).duplicate(true)
			guest.observe(frame, frame.players[hero])
		guest.sent(serial, direction, false, false)
		guest._heard_at = guest._clock
		sim.advance(STEP)
		guest.advance(STEP)
		nearest = minf(nearest, Sim.position(player).distance_to(target))
		apart = maxf(apart, Sim.position(player).distance_to(guest.position))
	return Vector2(nearest, apart)

## Ways of residents, raiders and animals lead around the things.
func _check_walkers() -> void:
	var middle := Vector2i(Sim.position(sim.data.settlements.values()[0]).round())
	var ways := 0
	var through := 0
	for from: Vector2i in [Vector2i(-14, 0), Vector2i(14, 3), Vector2i(0, 14), Vector2i(-3, -14)]:
		var start: Vector2i = sim.standing_cell(Vector2(middle + from))
		if not sim.can_move(Vector2(start)):
			continue
		for building: Dictionary in sim.data.buildings.values():
			var way: Array[Vector2i] = sim.find_way(start, Placement.entrance_of(building), sim.navigation_blockers(), 3000)
			ways += int(not way.is_empty())
			through += way.filter(func(cell: Vector2i) -> bool: return sim.yards.solid.has(cell)).size()
	_check(ways > 20 and through == 0, "%d ways to the doors, %d cells of them through things" % [ways, through])
	# A minute of work in the village.
	var stood := 0
	for tick in 1200:
		sim.advance(0.05)
		for npc: Dictionary in sim.data.npcs.values():
			stood += int(sim.yards.solid.has(Vector2i(Sim.position(npc).round())))
	_check(stood == 0, "Residents at work crossed a thing %d times" % stood)

func _check_building(path: String) -> void:
	var cell: Vector2i = sim.yards.solid.keys()[0]
	_check(sim.can_build_at(cell), "People can build where a thing stands")
	var id: String = sim.place_building(sim.data.settlements.keys()[0], "warehouse", cell, {})
	sim.advance(STEP)
	_check(not sim.yards.solid.has(cell), "The thing gives way to the building")
	sim._destroy_building(id, sim.data.buildings[id])
	sim.advance(STEP)
	_check(sim.yards.solid.has(cell), "The thing comes back when the building is gone")
	var plan := sim.yards.plan.duplicate(true)
	sim.save()
	var again := Sim.new()
	again.open(Worlds.SEED, path)
	again.yards.refresh(again.data.buildings, again._landmark_cells)
	_check(again.yards.plan == plan, "The yards are the same after loading")
	_check(not again.data.buildings.values().any(func(building: Dictionary) -> bool: return building.has("yard")), "Yards are not saved")
	var started := Time.get_ticks_usec()
	again.yards._known = []
	again.yards.touch()
	again.yards.refresh(again.data.buildings, again._landmark_cells)
	print("  planning took %.1f ms for %d buildings" % [(Time.get_ticks_usec() - started) / 1000.0, again.data.buildings.size()])

func _check(condition: bool, message: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition

func _check_quietly(condition: bool, message: String) -> void:
	if not condition:
		_check(false, message)
