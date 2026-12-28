extends RefCounted
## Residents without work who dig trenches and fill them in: marked lines on their own, any other cell together with a hero. They need no shovel of their own, just as
## those who help at a construction site need no hammer. The way there and the work itself are the route "auto_dig".

const World = preload("res://scripts/world_system.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Village = preload("res://scripts/lost_village.gd")

const TASK := "auto_dig"
## Helpers at one cell. There is little room beside it, and the first hero stands there as well.
const MOST := 2
const RADIUS := 16.0
## Water is often far from the village, so a marked line calls people from farther away.
const MARKED_RADIUS := 36.0
const MARKED_NODES := 1600
## Cells beside the pit that a resident tries to reach.
const MOST_PLACES := 3
const DISPATCH_INTERVAL := 0.75
## Whoever found no way to the trench does not look for one again at once.
const RETRY := 4.0
## Failed searches for a way in one go, so that a trench out of reach costs the host little.
const MOST_FAILURES := 4
## Helpers wait a little for the next cell before they go their own way.
const LINGER := 4.0

var _next_dispatch := 0.0
var _retry_at: Dictionary[String, float] = {}
var _failures := 0

func advance(sim: RefCounted, workers: RefCounted) -> void:
	if sim.clock < _next_dispatch:
		return
	_next_dispatch = sim.clock + DISPATCH_INTERVAL
	var sites: Array[Vector2i] = sim.trenches.sites(sim)
	_failures = 0
	if sites.is_empty():
		_retry_at.clear()
		return
	# Where helpers stand or go, and how many each cell has.
	var stands := {}
	var crews := {}
	for id: String in workers.routes.keys():
		var route: Dictionary = workers.routes[id]
		if route.task != TASK:
			continue
		if not sim.data.npcs.has(id):
			workers.routes.erase(id)
		else:
			stands[route.stand] = true
			crews[route.target] = int(crews.get(route.target, 0)) + 1
	for hero: String in sim.sessions.values():
		stands[Vector2i(sim.position(sim.data.players[hero]).round())] = true
	for cell in sites:
		if int(crews.get(cell, 0)) < MOST and _failures < MOST_FAILURES:
			_call_to(sim, workers, cell, MOST - int(crews.get(cell, 0)), stands)

func _call_to(sim: RefCounted, workers: RefCounted, cell: Vector2i, wanted: int, stands: Dictionary) -> void:
	var marked: bool = sim.trenches.is_marked(cell)
	var radius := MARKED_RADIUS if marked else RADIUS
	var distances: Dictionary[String, float] = {}
	for id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[id]
		var distance: float = sim.position(npc).distance_to(Vector2(cell))
		if distance <= radius and npc.owner == sim.SHARED_OWNER and sim.clock >= float(_retry_at.get(id, 0.0)) \
				and workers.available_for_construction(sim, id, npc):
			distances[id] = distance
	var nearby := distances.keys()
	nearby.sort_custom(func(a: String, b: String) -> bool:
		return a < b if distances[a] == distances[b] else distances[a] < distances[b])
	for id: String in nearby:
		if wanted == 0 or _failures == MOST_FAILURES:
			return
		var npc: Dictionary = sim.data.npcs[id]
		var from := Vector2i(sim.position(npc).round())
		if workers.route_to_any(sim, id, npc, from, _places(sim, npc, cell, from, stands).slice(0, MOST_PLACES), TASK, cell, 0.0,
				MARKED_NODES if marked else 400):
			var route: Dictionary = workers.routes[id]
			route.stand = from if route.path.is_empty() else route.path.back()
			stands[route.stand] = true
			workers.jobs.reset(id)
			workers.jobs.status(npc, "moving")
			npc.state = TASK
			wanted -= 1
		else:
			_retry_at[id] = sim.clock + RETRY
			_failures += 1

## Free cells around the pit, the best ones first. A resident digs only from the side of the village,
## so that nobody is left behind the finished moat.
func _places(sim: RefCounted, npc: Dictionary, cell: Vector2i, from: Vector2i, stands: Dictionary) -> Array[Vector2i]:
	var home := Vector2(cell)
	var center: Dictionary = Village.center_for(sim, npc)
	if not center.is_empty():
		home = sim.position(center)
	var limit := INF if center.is_empty() or sim.world.is_trench(cell) else home.distance_squared_to(Vector2(cell))
	var costs: Dictionary[Vector2i, float] = {}
	for y in range(-1, 2):
		for x in range(-1, 2):
			var place := cell + Vector2i(x, y)
			if place == cell or stands.has(place) or home.distance_squared_to(Vector2(place)) >= limit \
					or not sim.can_move(Vector2(place)) or sim.navigation_blockers().has(place):
				continue
			costs[place] = Vector2(from).distance_to(Vector2(place))
			# The hero will want to dig on along the water.
			if World.DIRECTIONS.any(func(side: Vector2i) -> bool: return sim.world.is_water(place + side)):
				costs[place] += 100.0
			if sim.is_obstacle(place):
				costs[place] += 1000.0
	var places: Array[Vector2i] = []
	places.assign(costs.keys())
	places.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a < b if costs[a] == costs[b] else costs[a] < costs[b])
	return places

## Whether this helper is still wanted. Without a mark the work ends with the hero who digs. A raid ends all of it.
func is_wanted(sim: RefCounted, workers: RefCounted, npc: Dictionary, route: Dictionary) -> bool:
	return sim.trenches.is_open(sim, route.target) and not workers.settlement_under_attack(sim, npc.owner)

func dig(sim: RefCounted, workers: RefCounted, npc: Dictionary, route: Dictionary, interval: float) -> void:
	workers.jobs.status(npc, "working")
	npc.state = TASK
	sim.trenches.add_work(sim, route.target, interval * Services.work_factor(npc))

func release(workers: RefCounted, id: String, npc: Dictionary) -> void:
	workers.routes.erase(id)
	workers.jobs.status(npc, "idle")
	if npc.get("task", {}).is_empty():
		workers.idle(id, npc, "idle")
		workers.routes[id].remaining = LINGER

## What everyone sees of a resident who digs right now.
func public(sim: RefCounted, workers: RefCounted, id: String) -> Dictionary:
	var route: Dictionary = workers.routes.get(id, {})
	if route.get("task") != TASK or not route.path.is_empty() or not sim.data.npcs[id].get("working", false):
		return {}
	return sim.trenches.progress(sim, route.target)
