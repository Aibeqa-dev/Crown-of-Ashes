extends SceneTree
## Every player builds as many buildings of any kind as the land and the materials allow. Only the village center stays single.

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

## More than any kind allowed before, and together far more than the 64 buildings a village could have.
const EACH := 17

var sim: RefCounted
var path := "user://no-build-limit-%s.json" % Time.get_ticks_usec()
var ids: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var passed := _check_builds()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if passed:
		print("NO_BUILD_LIMIT_OK")
	quit(0 if passed else 1)

func _check_builds() -> bool:
	sim = Sim.new()
	if not check(sim.open(1848, path).is_empty(), "open the world"):
		return false
	for peer in 2:
		ids.append(sim.login(peer + 1, "limit-qa-%d" % peer, "Игрок %d" % (peer + 1)))
	var owner: String = sim.settlement_owner(ids[0])
	var center: String = sim.place_building(owner, "settlement_center", Vector2i.ZERO, {})
	sim.Places.grant(sim, "ballista")
	sim.data.buildings[center].progress = 100.0
	sim.building_finished(sim.data.buildings[center])
	var spots := _open_ground()
	var kinds: Array = Economy.BUILDINGS.keys().filter(func(kind: String) -> bool:
		return kind != "settlement_center" and Economy.BUILDINGS[kind].function_id != "fence_upgrade")
	var waiting := kinds.duplicate()
	while not waiting.is_empty():
		# A kind waits until the buildings that it requires stand.
		var next: int = waiting.find_custom(func(kind: String) -> bool:
			return not Array(Economy.BUILDINGS[kind].requires).any(func(needed: String) -> bool: return needed in waiting))
		if not check(next >= 0, "an order to build in"):
			return false
		var kind: String = waiting.pop_at(next)
		for index in EACH:
			# Both players take turns, so neither uses up the chances of the other.
			var reply := _build(index % 2, kind, spots)
			if not check(reply == "placed", "%s number %d: %s" % [kind, index + 1, reply]):
				return false
	var counts: Dictionary = sim.building_counts(owner).counts
	for kind: String in kinds:
		if not check(int(counts[kind]) == EACH, "%d of %s stand, not %s" % [EACH, kind, counts[kind]]):
			return false
	if not check(_build(1, "settlement_center", spots) == "settled", "the village center stays single"):
		return false
	var total: int = sim.data.buildings.size()
	print("  %d buildings in one village" % total)
	if not check(sim.save() == OK, "save the large village"):
		return false
	var reopened: RefCounted = Sim.new()
	return check(reopened.open(1848, path).is_empty() and reopened.data.buildings.size() == total, "the large village loads whole")

## Free squares at a distance from each other, so that no building closes the way to another.
func _open_ground() -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for ring in range(2, 40):
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) == ring:
					spots.append(Vector2i(x, y) * 7)
	return spots

func _build(index: int, kind: String, spots: Array[Vector2i]) -> String:
	var player: Dictionary = sim.data.players[ids[index]]
	var reply := "no ground left"
	while not spots.is_empty():
		var cell: Vector2i = spots.pop_front()
		for square: Vector2i in Sim.Placement.cells(cell, Vector2i(4, 4)):
			var deposit: String = sim.world.resource_at(square)
			sim.take_resource(square, deposit, sim.resource_left(square, deposit))
		var stand: Vector2i = cell + Vector2i(-1, -1)
		if not sim.can_move(Vector2(stand)):
			continue
		player.x = stand.x
		player.y = stand.y
		player.bag = Pack.new_bag()
		var cost: Dictionary = Economy.BUILDINGS[kind].cost()
		for item: String in cost:
			Pack.add(player.bag, item, int(cost[item]))
		for requirement: String in Economy.BUILDINGS[kind].requires:
			_finish(requirement)
		sim.clock += 0.5
		reply = sim.command(index + 1, "build", [kind, cell])
		if reply in ["placed", "settled", "cost", "denied", "prerequisite"]:
			return reply
	return reply

func _finish(kind: String) -> void:
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == kind:
			sim.data.buildings[id].progress = 100.0

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("NO_BUILD_LIMIT_FAILED ", label)
	return condition
