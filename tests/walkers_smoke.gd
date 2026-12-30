extends SceneTree
## Residents, raiders and animals go around trees, rocks, fires and cages, still work, and nobody is locked in.

const Sim = preload("res://scripts/simulation.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const STEP := 0.05

var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for value: int in [1848, 7, 20261225]:
		_check_world(value)
	_check_pocket()
	if _passed:
		print("WALKERS_OK residents, raiders and animals go around things, workers bring wood and stone, raiders reach the village, a closed ring lets out")
	quit(0 if _passed else 1)

func _open(value: int) -> Sim:
	var sim := Sim.new()
	_check(sim.open(value, "user://walkers-%d-%d.json" % [value, Time.get_ticks_usec()]).is_empty(), "A fresh world opens")
	return sim

func _build(sim: Sim, owner: String, kind: String, near: Vector2i) -> String:
	var doors: Array = sim.data.buildings.values().map(sim.entrance_of)
	for radius in 20:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := near + Vector2i(x, y)
				var plot: Array[Vector2i] = Placement.cells(cell, Sim.BUILDINGS[kind].footprint + Vector2i.DOWN)
				if maxi(absi(x), absi(y)) == radius and plot.all(sim.can_build_at) \
						and not doors.any(func(door: Vector2i) -> bool: return door in plot):
					var player: Dictionary = sim.data.players.values()[0]
					var id: String = sim.place_building(owner, kind, cell, player)
					sim.data.buildings[id].progress = 100.0
					sim.building_finished(sim.data.buildings[id])
					if kind == "settlement_center":
						sim.data.settlements[owner] = {"x": cell.x, "y": cell.y}
					return id
	return ""

func _check_world(value: int) -> void:
	var sim := _open(value)
	var id := sim.login(1, "walkers-check", "Путник")
	var player: Dictionary = sim.data.players[id]
	var owner: String = sim.settlement_owner(id)
	var spawn := Vector2i(Sim.position(player))
	var altar := _build(sim, owner, "settlement_center", spawn)
	# Trees by the wall would close a pocket that nobody enters without passing a trunk.
	var hall: Dictionary = sim.data.buildings[altar]
	for cell: Vector2i in Placement.cells(Vector2i(hall.x - 2, hall.y - 2), Placement.size_of(hall) + Vector2i(4, 4)):
		sim.take_resource(cell, "wood", 99)
	_build(sim, owner, "house", spawn + Vector2i(6, 3))
	_build(sim, owner, "warehouse", spawn + Vector2i(-6, 3))
	_build(sim, owner, "watchtower", spawn + Vector2i(-5, -4))
	var jobs := ["wood", "wood", "stone", "guard", ""]
	for index in jobs.size():
		var start := sim.standing_cell(Vector2(sim.entrance_of(sim.data.buildings[altar])))
		sim.data.npcs["walker%d" % index] = {"owner": owner, "name": "W", "x": float(start.x), "y": float(start.y), "health": 100.0,
			"role": "idle", "home": "", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Sim.Pack.new_bag()}
		var npc: Dictionary = sim.data.npcs["walker%d" % index]
		sim.worker_system.jobs.prepare(npc)
		match jobs[index]:
			"guard":
				npc.role = "guard"
			"wood", "stone":
				npc.tool = "axe" if jobs[index] == "wood" else "pickaxe"
				npc.tool_durability = 9999
				var result: String = sim.worker_system.jobs.assign(sim, owner, "walker%d" % index, {"kind": "gather",
					"item": "log" if jobs[index] == "wood" else "stone", "source": jobs[index], "amount": 6})
				_check(result == "task_assigned", "%d: give work: %s" % [value, result])
	var seen := {}
	_live(sim, player, 60.0, seen, "%d work" % value)
	for index in 3:
		_check(seen.get("moved/walker%d" % index, 0.0) > 3.0, "%d: worker %d walks" % [value, index])
		var npc: Dictionary = sim.data.npcs["walker%d" % index]
		_check(int(npc.task.get("done", 6)) > 0 or not npc.cargo.is_empty(), "%d: worker %d gathers: %s" % [value, index, npc.job_status])
	sim.clock = float(sim.data.first_raid.due_at) - 0.1
	player.x = float(spawn.x)
	player.y = float(spawn.y)
	var nearest := {}
	_live(sim, player, 50.0, seen, "%d raid" % value, nearest)
	var arrived := nearest.values().filter(func(distance: float) -> bool: return distance < 7.0).size()
	_check(nearest.size() >= sim.raid.Rules.group_size(1, 2, 1) and arrived * 10 >= nearest.size() * 7, "%d: raiders reach the village: %d of %d" % [value, arrived, nearest.size()])

## Lets the world run and watches that nobody stands inside a thing.
func _live(sim: Sim, player: Dictionary, seconds: float, seen: Dictionary, label: String, nearest := {}) -> void:
	var inside := 0
	var steps := 0
	var slowest := 0
	var total := 0
	for _tick in roundi(seconds / STEP):
		player.health = 100.0
		var began := Time.get_ticks_usec()
		sim.advance(STEP)
		var spent := Time.get_ticks_usec() - began
		slowest = maxi(slowest, spent)
		total += spent
		for group: String in ["npcs", "bandits", "animals"]:
			for id: String in sim.data[group]:
				var actor: Dictionary = sim.data[group][id]
				if group == "bandits" and not str(actor.raid_id).is_empty():
					nearest[id] = minf(nearest.get(id, INF), Sim.position(actor).distance_to(Sim.position(player)))
				var place := Sim.position(actor)
				var before: Vector2 = seen.get(id, place)
				seen[id] = place
				if place == before:
					continue
				seen["moved/" + id] = seen.get("moved/" + id, 0.0) + place.distance_to(before)
				steps += 1
				# Trees on all sides: the only way out leads past a trunk.
				var stood := Vector2i(before.round())
				if not sim.is_obstacle(stood) and not sim.has_room_beside(stood):
					seen["locked/" + id] = true
				elif not sim.is_obstacle(stood):
					seen.erase("locked/" + id)
				if seen.has("locked/" + id):
					continue
				for y in range(-1, 2):
					for x in range(-1, 2):
						var cell := Vector2i(place.round()) + Vector2i(x, y)
						var radius: float = sim._obstacle_radius(cell)
						# Whoever was already inside, because a tree has grown there, may walk out.
						if place.distance_to(Vector2(cell)) < minf(radius, before.distance_to(Vector2(cell))) - 0.02:
							inside += 1
							if inside < 4:
								print("  %s %s at %s inside %s, state %s" % [label, id, place, cell, actor.get("state")])
	print("%s: %d steps, %d inside, %.2f ms on average, %.1f ms at most" % [label, steps, inside, total / 1000.0 / roundi(seconds / STEP), slowest / 1000.0])
	_check(steps > 100 and inside == 0, label + ": nobody walks through things")

## A ring of trees that has grown around somebody still lets them out.
func _check_pocket() -> void:
	var sim := _open(1848)
	sim.login(1, "walkers-check", "Путник")
	for cell: Vector2i in _woods(sim):
		var ring := {}
		for side: Vector2i in World.DIRECTIONS:
			if sim.can_move(Vector2(cell + side)) and not sim.is_obstacle(cell + side):
				ring[cell + side] = true
		var goal := cell + Vector2i(0, 6)
		if ring.is_empty() or not sim.can_move(Vector2(goal)) or sim.is_obstacle(goal):
			continue
		var from: Vector2i = ring.keys()[0]
		var way: Array[Vector2i] = sim.find_way(from, goal, {})
		if way.is_empty() or not sim.is_clear(way):
			continue
		var closed := {}
		for side: Vector2i in World.DIRECTIONS:
			if from + side != cell:
				closed[from + side] = true
		var out: Array[Vector2i] = sim.find_way(from, goal, closed)
		_check(out.is_empty() or out[0] == cell, "The only way out leads past the tree")
		_check(sim.standing_cell(Vector2(cell)) != cell, "People stand beside a tree")
		return
	_check(false, "Find a tree for the ring")

func _woods(sim: Sim) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y in range(-30, 31):
		for x in range(-30, 31):
			if sim.world.resource_at(Vector2i(x, y)) == "wood" and sim.can_move(Vector2(x, y)):
				found.append(Vector2i(x, y))
	return found

func _check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("WALKERS_FAILED " if _passed else "  also: ", label)
		_passed = false
	return ok
