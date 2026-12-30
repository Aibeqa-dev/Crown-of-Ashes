extends SceneTree
## Drawbridges: a gate at a moat gets one, it follows the gate, carries people, survives a save, and raiders use it when it is down.
## godot --headless --path . --script res://tests/drawbridge_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const Drawbridge = preload("res://scripts/drawbridge.gd")
const Placement = preload("res://scripts/building_placement.gd")
const World = preload("res://scripts/world_system.gd")
const Village = preload("res://tests/winter_worlds.gd")
const STEP := 0.1

var sim: Sim
var hero: String
var owner: String
var player: Dictionary
var gate: String
var middle: Vector2i
var out: Vector2i
var low: Vector2i
var high: Vector2i
var _failed := false
var _path := "user://drawbridge-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_bridge()
	if not _failed:
		_check_raid(true)
	if not _failed:
		_check_raid(false)
	for suffix in ["", ".bak", "-true", "-true.bak", "-false", "-false.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	if not _failed:
		print("DRAWBRIDGE_SMOKE_OK lay, walk, refusals, far bank, save, width, collapse, raids")
	quit(int(_failed))

func _check_bridge() -> void:
	_moat(_path, 2)
	if _failed:
		return
	var inside := middle - out
	var outside := middle + out * 3
	_check(sim.bridges.has(gate) and sim.bridges[gate].size() == 1 and sim.bridges[gate][0].length == 2, "a gate at a moat of two cells has a bridge: %s" % [sim.bridges])
	_check(sim.afloat(Vector2(middle + out)) and _way(inside, outside).is_empty(), "it is up while the gate is closed")
	_stand(inside)
	_check(_toggle(true) == "bridge_lowered", "opening the gate lowers it")
	_check(not sim.in_water(Vector2(middle + out)) and sim.can_move(Vector2(middle + out * 2)), "people walk over the water")
	_check(_way(inside, outside).size() == 4, "a resident finds the way out over the bridge: %s" % [_way(inside, outside)])
	_check(not sim.world.is_buildable(middle + out), "nobody builds on a bridge")
	_stand(middle)
	_check(Trenches.problem(sim.world, Trenches._frame(sim), hero, middle + out, {}).is_empty(), "a trench under a bridge can still be filled in")
	_stand(inside)
	var swam := false
	for step in 60:
		sim.input_for(1, Vector2(out), false, false)
		sim.advance(STEP)
		var place := Sim.position(player)
		swam = swam or sim.afloat(place)
		if Vector2i(place.round()) == middle + out:
			_check(_toggle(false) == "gate_occupied", "it does not go up under a hero")
		if place.distance_to(Vector2(outside)) < 0.4:
			break
	sim.input_for(1, Vector2.ZERO, false, false)
	_check(not swam and Sim.position(player).distance_to(Vector2(outside)) < 0.6, "the hero crosses with dry feet: %s" % Sim.position(player))
	_check(_toggle(false) == "bridge_raised" and sim.afloat(Vector2(middle + out)), "and closes the gate from the far bank")
	_stand(outside + out * 4)
	_check(_toggle(true) == "near_entrance", "but not from farther away")
	_stand(outside)
	_check(_toggle(true) == "bridge_lowered", "and opens it again")

	var row := Vector2i(absi(out.y), absi(out.x))
	_stand(middle + out + row * 3)
	var below := false
	for step in 60:
		sim.input_for(1, Vector2(-row), false, false)
		sim.advance(STEP)
		if Vector2i(Sim.position(player).round()) == middle + out:
			below = sim.is_swimming(player)
			break
	sim.input_for(1, Vector2.ZERO, false, false)
	_check(below, "a hero in the moat stays below the bridge")
	_check(sim.set_gate(owner, {"x": float(inside.x), "y": float(inside.y)}, gate, false) == "bridge_raised", "it goes up over a swimmer")
	_check(sim.is_swimming(player), "who stays in the water")
	_check(sim.set_gate(owner, {"x": float(inside.x), "y": float(inside.y)}, gate, true) == "bridge_lowered" and sim.is_swimming(player), "and comes down over him")
	_stand(outside)
	player.erase("below_deck")

	_check(sim.save() == OK, "save an open bridge")
	var again := Sim.new()
	_check(again.open(1848, _path).is_empty() and again.can_move(Vector2(middle + out)) and again.bridges.has(gate), "the loaded world has the bridge down")

	for step: int in [3, 4]:
		_dig(middle + out * step, 1)
	_check(sim.bridges[gate][0].length == 4 and sim.can_move(Vector2(middle + out * 4)), "it grows with the moat")
	_dig(middle + out * 5, 1)
	_check(not sim.bridges.has(gate) and Drawbridge.is_out_of_reach(sim.world, sim.data.buildings[gate]), "and is gone when the water is too wide")
	for step: int in [3, 4, 5]:
		_fill(middle + out * step, 1)
	_check(sim.bridges.has(gate) and sim.can_move(Vector2(middle + out)), "filling in brings it back")

	var helper := "npc_on_bridge"
	sim.data.npcs[helper] = {"x": float((middle + out).x), "y": float((middle + out).y), "owner": owner, "name": "Тихон", "role": "worker", "health": 100.0}
	sim._destroy_building(gate, sim.data.buildings[gate])
	sim._lay_bridges()
	_check(sim.afloat(Vector2(middle + out)) and sim.can_move(Sim.position(sim.data.npcs[helper])), "a resident gets ashore when the gate breaks down")

func _check_raid(open: bool) -> void:
	_moat(_path + "-" + str(open), 2)
	if _failed:
		return
	if open:
		_stand(middle - out)
		_check(_toggle(true) == "bridge_lowered", "open the gate for the raiders")
	sim.data.npcs.clear()
	sim.data.animals.clear()
	var raid: Dictionary = sim.data.first_raid
	sim.clock = float(raid.due_at) - 0.5
	var center: Dictionary = sim.data.buildings[sim.altar_id(owner)]
	_stand(Vector2i(int(center.x), int(center.y) + 2))
	var inner := Rect2(Vector2(low) + Vector2.ONE * 0.6, Vector2(high - low) - Vector2.ONE * 1.2)
	var waded := {}
	var crossed := {}
	var inside := {}
	for step in 3000:
		sim.advance(STEP)
		player.health = 100.0
		for id: String in sim.data.bandits:
			var bandit: Dictionary = sim.data.bandits[id]
			if bandit.get("raid_id", "") != raid.id:
				continue
			var place := Sim.position(bandit)
			if sim.sunk.has(id):
				waded[id] = true
			if sim.world.is_bridged(Vector2i(place.round())):
				crossed[id] = true
			if inner.has_point(place):
				inside[id] = true
		if inside.size() >= 3:
			break
	print("bridge %s: waded %d, crossed %d, inside %d" % ["down" if open else "up", waded.size(), crossed.size(), inside.size()])
	if open:
		_check(crossed.size() >= 3 and inside.size() >= 3 and waded.is_empty(), "raiders run in over a lowered bridge")
	else:
		_check(crossed.is_empty() and waded.size() >= 3, "raiders have to wade when it is up")

## A village behind a moat all around, with a gate on its inner bank.
func _moat(path: String, width: int) -> void:
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "open the world")
	# The raiders shall find no other way over the water.
	sim.river.plan.clear()
	sim.river._lay(sim)
	hero = sim.login(1, "bridge-hero-bridge-hero-bridge-hero", "Мирон")
	player = sim.data.players[hero]
	Village.settle(sim, hero, 200.0, {"log": 20})
	owner = sim.settlement_owner(hero)
	low = Vector2i(100000, 100000)
	high = -low
	for building: Dictionary in sim.data.buildings.values():
		# The abandoned village stands far away and belongs to nobody.
		if building.owner != owner:
			continue
		for cell: Vector2i in Placement.building_cells(building):
			low = low.min(cell)
			high = high.max(cell)
	low -= Vector2i.ONE * 4
	high += Vector2i.ONE * 4
	_check(_place_gate(width), "find a place for the gate")
	if _failed:
		return
	for y in range(low.y - width + 1, high.y + width):
		for x in range(low.x - width + 1, high.x + width):
			var cell := Vector2i(x, y)
			if (x <= low.x or x >= high.x or y <= low.y or y >= high.y) and sim.world.is_walkable(cell):
				sim.data.excavations[Sim.cell_key(cell)] = {"x": x, "y": y, "water": true}
	_flood()

func _place_gate(width: int) -> bool:
	var sides := {Vector2i.DOWN: [low.x, high.x, high.y - 1], Vector2i.UP: [low.x, high.x, low.y + 1],
		Vector2i.RIGHT: [low.y, high.y, high.x - 1], Vector2i.LEFT: [low.y, high.y, low.x + 1]}
	for side: Vector2i in sides:
		for along in range(sides[side][0] + 3, sides[side][1] - 2):
			var cell := Vector2i(along, sides[side][2]) if side.x == 0 else Vector2i(sides[side][2], along)
			var row := Vector2i(absi(side.y), absi(side.x))
			var free := true
			for lane in range(-1, 2):
				for step in range(-1, width + 7):
					var there := cell + row * lane + side * step
					free = free and sim.world.is_walkable(there) and not sim.footprint.has(there) and not sim.is_obstacle(there)
			if not free:
				continue
			middle = cell
			out = side
			for lane: int in [-1, 0, 1]:
				var id: String = sim.place_building(owner, "wood_fence", cell + row * lane, {})
				sim.data.buildings[id].progress = 100.0
				if lane == 0:
					gate = id
			sim._widen_gate(gate, "x" if side.x == 0 else "z")
			return true
	return false

func _dig(cell: Vector2i, wide := 0) -> void:
	for lane in range(-wide, wide + 1):
		var there := cell + Vector2i(absi(out.y), absi(out.x)) * lane
		sim.data.excavations[Sim.cell_key(there)] = {"x": there.x, "y": there.y, "water": true}
	_flood()

func _fill(cell: Vector2i, wide := 0) -> void:
	for lane in range(-wide, wide + 1):
		sim.data.excavations.erase(Sim.cell_key(cell + Vector2i(absi(out.y), absi(out.x)) * lane))
	_flood()

func _flood() -> void:
	sim.world.set_trenches(Trenches.saved(sim.data))
	sim.land_changed()
	sim._lay_bridges()

func _way(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	return sim.find_way(from, to, sim.navigation_blockers())

func _toggle(open: bool) -> String:
	return sim.set_gate(owner, player, gate, open)

func _stand(cell: Vector2i) -> void:
	player.x = float(cell.x)
	player.y = float(cell.y)

func _check(value: bool, what: String) -> void:
	if not value:
		_failed = true
		printerr("DRAWBRIDGE_SMOKE_FAILED ", what)
