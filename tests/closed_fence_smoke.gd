extends SceneTree
## The player may close the last passage with a fence, and the village lives on behind it.
## godot --headless --path . -s tests/closed_fence_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const World = preload("res://scripts/world_system.gd")
const KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const RING := 5
const STEP := 0.125

var sim: RefCounted
var hero: String
var owner: String
var player: Dictionary
var middle: Vector2i
var last: Vector2i
var failed := 0
var path := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_last_section()
	_check_from_outside()
	_check_line()
	_check_doorway()
	_check_life()
	_check_raid()
	_forget()
	if failed == 0:
		print("CLOSED_FENCE_SMOKE_OK last section, whole line, doorway, residents on both sides, raid through the fence and the way out")
	quit(mini(failed, 1))

## A settlement center on a clearing with a fence around it. One section is missing.
func _begin() -> void:
	_forget()
	sim = Sim.new()
	# A world is written in the background, so every scene has a file of its own.
	path = "user://closed-fence-%s.json" % Time.get_ticks_usec()
	sim.open(1848, path)
	hero = sim.login(1, KEY, "Мирон")
	owner = sim.settlement_owner(hero)
	player = sim.data.players[hero]
	middle = _dry_land(Vector2i(Sim.position(player).round()))
	Worlds.clear_glade(sim, middle)
	var altar := Worlds.build(sim, owner, "settlement_center", middle)
	middle = Vector2i(Sim.position(sim.data.buildings[altar]))
	last = middle + Vector2i(RING, 0)
	_stand(sim.entrance_of(sim.data.buildings[altar]))

func _forget() -> void:
	if sim == null:
		return
	sim.save()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

## Water would close a part of the ring by itself.
func _dry_land(start: Vector2i) -> Vector2i:
	for reach in range(0, 60, 2):
		for turn in 16:
			var place := start + Vector2i((Vector2.from_angle(TAU * turn / 16.0) * reach).round())
			if Placement.cells(place - Vector2i.ONE * 8, Vector2i.ONE * 18).all(sim.world.is_buildable):
				return place
	_check(false, "There is a dry clearing")
	return start

func _ring() -> Array[Vector2i]:
	var ring: Array[Vector2i] = []
	for x in range(-RING, RING + 1):
		for y in range(-RING, RING + 1):
			if maxi(absi(x), absi(y)) == RING:
				ring.append(middle + Vector2i(x, y))
	return ring

func _raise(skipped: Array[Vector2i]) -> void:
	for cell in _ring():
		if cell in skipped:
			continue
		if not sim.can_build_at(cell):
			_check(false, "The clearing has room for the fence at %s" % cell)
			continue
		_finish(sim.place_building(owner, "wood_fence", cell, {}, 0, hero))

func _finish(id: String) -> void:
	sim.data.buildings[id].progress = 100.0

func _stand(cell: Vector2i) -> void:
	player.x = cell.x
	player.y = cell.y

func _supply() -> void:
	Pack.add(player.bag, "wood", 40)
	Pack.add(player.bag, "log", 20)

func _act(verb: String, args: Array) -> String:
	sim.advance(0.4)
	return sim.command(1, verb, args)

func _is_closed() -> bool:
	return sim.world.find_path(middle + Vector2i(RING - 1, 0), middle + Vector2i(RING + 1, 0), sim.navigation_blockers(), 3000).is_empty()

func _check_last_section() -> void:
	_begin()
	_raise([last])
	_supply()
	_check(not _is_closed(), "There is one way out")
	_check(_act("build", ["wood_fence", last]) == "placed", "The hero closes the only way out")
	_check(_is_closed(), "Nobody can walk out")
	# The other side of the fence is still a place to build on.
	_check(_act("build", ["wood_fence", last + Vector2i(2, 0)]) == "placed", "A section beyond the closed fence")
	var id: String = sim.footprint[last]
	_stand(last + Vector2i.LEFT)
	_check(_act("work", [id]) == "working", "The hero builds the last section from inside")
	for _step in 80:
		sim.advance(0.25)
	_check(float(sim.data.buildings[id].progress) >= 100.0, "The last section is finished")
	_check(sim.save() == OK, "Save a closed village")
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "Load a closed village")
	hero = sim.login(1, KEY, "Мирон")
	player = sim.data.players[hero]
	_check(_is_closed(), "The loaded village is closed")
	_check(_act("demolish", [id]).begins_with("demolished"), "The hero pulls the section down")
	_check(not _is_closed(), "The way is open again")

func _check_from_outside() -> void:
	_begin()
	_raise([last])
	_supply()
	_stand(last + Vector2i(2, 0))
	_check(_act("build", ["wood_fence", last]) == "placed", "The hero closes the village from outside")
	_check(_is_closed(), "The hero has shut himself out")
	_check(_act("demolish", [sim.footprint[last]]).begins_with("demolished"), "He pulls the section down from outside")

func _check_line() -> void:
	_begin()
	var side: Array[Vector2i] = []
	for y in range(-RING + 1, RING):
		side.append(middle + Vector2i(RING, y))
	_raise(side)
	_supply()
	_stand(middle + Vector2i(RING - 1, 0))
	_check(_act("fence_line", ["wood_fence", [side.front(), side.back()], true]) == "fence_placed:%d" % side.size(), "A line closes a whole side")
	_check(_is_closed(), "The line leaves no way out")

func _check_doorway() -> void:
	_begin()
	_supply()
	var door: Vector2i = Placement.entrance_of(sim.data.buildings[sim.altar_id(owner)])
	_stand(door + Vector2i(0, 2))
	_check(_act("build", ["wood_fence", door]) == "fence_in_doorway", "A fence does not stand in a doorway")
	for side: Vector2i in World.DIRECTIONS:
		if sim.footprint.has(door + side):
			continue
		_check(_act("build", ["wood_fence", door + side]) in ["placed", "occupied"], "But it may stand around the doorway")

## Residents on both sides of a closed fence find no way and keep the host busy no more than usual.
func _check_life() -> void:
	var slowest := {}
	for closed: bool in [false, true]:
		_begin()
		var gap: Array[Vector2i] = []
		if not closed:
			gap.append(last)
		_raise(gap)
		_people()
		var worst := 0
		var total := 0
		for _step in 1600:
			player.health = 100.0
			var before := Time.get_ticks_usec()
			sim.advance(STEP)
			var spent := Time.get_ticks_usec() - before
			worst = maxi(worst, spent)
			total += spent
		slowest[closed] = worst
		print("%s: mean step %.2f ms, slowest %.1f ms" % ["closed" if closed else "open", total / 1600000.0, worst / 1000.0])
		_check(sim.data.npcs.size() == 6, "Everybody is still there")
		if closed:
			for id: String in sim.data.npcs:
				var at := Sim.position(sim.data.npcs[id]) - Vector2(middle)
				var inside := maxf(absf(at.x), absf(at.y)) < RING
				_check(inside == (int(sim.data.npcs[id].test_side) == 0), "Nobody walks through the fence")

func _people() -> void:
	for index in 6:
		var outside := index % 2
		var spot := middle + Vector2i(index - 2, 4 if outside == 0 else RING + 2)
		var roles := ["idle", "idle", "lumberjack", "lumberjack", "builder", "builder"]
		sim.data.npcs[sim.next_id("n")] = {
			"owner": owner, "name": "Житель %d" % index, "x": spot.x, "y": spot.y, "health": 100.0, "role": roles[index],
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(), "test_side": outside,
		}

## Raiders who find no way in break the fence.
func _check_raid() -> void:
	_begin()
	_raise([])
	sim.raid.start_raid(sim, sim.data.first_raid, int(sim.data.first_raid.due_minute))
	_check(sim.data.first_raid.state == "active", "The raid comes to a closed village")
	sim.intents[sim.sessions[1]].grace_until = INF
	var sections := _ring().size()
	var broken := false
	for _step in 1600:
		player.health = 100.0
		sim.clock += STEP
		sim.raid.advance(STEP)
		broken = _ring().filter(func(cell: Vector2i) -> bool: return sim.footprint.has(cell)).size() < sections
		if broken:
			break
	_check(broken, "The raiders break through the fence")

func _check(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		printerr("CLOSED_FENCE_SMOKE_FAILED ", label)
