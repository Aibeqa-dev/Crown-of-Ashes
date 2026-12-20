extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Station = preload("res://scripts/station_work.gd")
const World = preload("res://scripts/world_system.gd")

const COVER_TYPES := ["shelter", "house", "player_house"]
const STATUSES := ["seeking_shelter", "sheltered", "shelter_unreachable",
	"seeking_care", "recovering_care", "care_unreachable"]
const CRITICAL_HEALTH := 35.0
const RECOVERED_HEALTH := 70.0
const COVER_DANGER_DISTANCE := 4.0
const WALK_SPEED := 3.2
const FLEE_SPEED := 4.0
const REPLAN_SECONDS := 1.0
const ARRIVAL_TOLERANCE := 0.06
const FALLBACK_SEARCH_NODES := 1600

var routes := {}

func tick(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	var health := float(npc.get("health", 100.0))
	if health <= CRITICAL_HEALTH:
		npc.needs_care = true
	elif health >= RECOVERED_HEALTH:
		npc.erase("needs_care")
	var raid: Dictionary = sim.data.first_raid
	var guard: bool = npc.get("role") == "guard" or npc.get("task", {}).get("kind") == "guard"
	if raid.state == "active" and raid.owner == npc.owner:
		if guard:
			clear(id, npc)
			return false
		enter(id, npc, "shelter")
		seek_shelter(sim, id, npc, interval)
		return true
	if npc.get("needs_care", false):
		enter(id, npc, "care")
		seek_care(sim, id, npc, interval)
		return true
	clear(id, npc)
	return false

func clear(id: String, npc: Dictionary) -> void:
	if not npc.has("priority"):
		return
	routes.erase(id)
	npc.erase("priority")
	npc.erase("priority_target")
	if npc.get("job_status", "") in STATUSES:
		npc.job_status = "idle"
		npc.job_detail = ""
	if npc.get("state", "") in STATUSES:
		npc.state = "idle"

func enter(id: String, npc: Dictionary, priority: String) -> void:
	if npc.get("priority") == priority:
		return
	clear(id, npc)
	npc.priority = priority

func seek_shelter(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> void:
	var route: Dictionary = routes.get(id, {})
	if route.has("goal") and not shelter_target_usable(sim, npc, route):
		routes.erase(id)
		route = {}
	if route.is_empty() or (not route.has("goal") and sim.clock >= float(route.retry_at)) \
			or (route.get("kind") == "fallback" and sim.clock >= float(route.retry_at)):
		route = nearest_route(sim, npc, building_targets(sim, npc, false), "shelter")
		if route.is_empty():
			route = fallback_route(sim, npc)
		cache_route(sim, id, npc, route)
	if not route.has("goal"):
		status(npc, "shelter_unreachable")
		return
	var reached := move(sim, id, npc, route, FLEE_SPEED * interval)
	if reached:
		status(npc, "sheltered" if route.kind == "shelter" else "shelter_unreachable")
	else:
		status(npc, "seeking_shelter")

func seek_care(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> void:
	if not npc.has("bag"):
		npc.bag = Pack.new_bag()
	if str(Station.use_item(npc, "remedy")).begins_with("healed:"):
		status(npc, "recovering_care")
		return
	var route: Dictionary = routes.get(id, {})
	if route.has("goal") and not care_target_usable(sim, npc, route):
		routes.erase(id)
		route = {}
	if route.is_empty() or (not route.has("goal") and sim.clock >= float(route.retry_at)):
		if Pack.capacity(npc.bag, "remedy") > 0:
			route = nearest_route(sim, npc, building_targets(sim, npc, true), "medicine")
		if not route.has("goal"):
			route = nearest_route(sim, npc, building_targets(sim, npc, false), "rest")
		cache_route(sim, id, npc, route)
	if not route.has("goal"):
		status(npc, "care_unreachable")
		return
	if not move(sim, id, npc, route, WALK_SPEED * interval):
		status(npc, "seeking_care")
		return
	status(npc, "recovering_care")
	if route.kind == "medicine":
		var stock: Dictionary = sim.data.buildings[route.id].stock
		if Pack.add(npc.bag, "remedy", 1) == 1:
			stock.remedy = int(stock.remedy) - 1
			Station.use_item(npc, "remedy")
	else:
		Services.use(sim, npc.owner, npc, route.id, "rest")

func shelter_target_usable(sim: RefCounted, npc: Dictionary, route: Dictionary) -> bool:
	if not open_cell(sim, route.goal):
		return false
	if route.kind == "fallback":
		return fallback_safe(sim, route.goal)
	return target_usable(sim, npc, route.id, false)

func care_target_usable(sim: RefCounted, npc: Dictionary, route: Dictionary) -> bool:
	if not open_cell(sim, route.goal):
		return false
	if route.kind == "medicine" and Pack.capacity(npc.bag, "remedy") <= 0:
		return false
	return target_usable(sim, npc, route.id, route.kind == "medicine")

func building_targets(sim: RefCounted, npc: Dictionary, medicine: bool) -> Dictionary:
	var targets := {}
	for building_id: String in sim.by_owner.get(npc.owner, []):
		if target_usable(sim, npc, building_id, medicine):
			var entry: Vector2i = sim.entrance_of(sim.data.buildings[building_id])
			if open_cell(sim, entry):
				targets[building_id] = entry
	return targets

func target_usable(sim: RefCounted, npc: Dictionary, id: String, medicine: bool) -> bool:
	var building: Dictionary = sim.data.buildings.get(id, {})
	if building.get("owner") != npc.owner or float(building.get("progress", 0.0)) < 100.0:
		return false
	if medicine:
		return sim.resident_storage_capacity(building) > 0 and int(building.stock.get("remedy", 0)) > 0
	return building.type in COVER_TYPES

func fallback_route(sim: RefCounted, npc: Dictionary) -> Dictionary:
	var settlement: Dictionary = sim.data.settlements.get(npc.owner, {})
	if settlement.is_empty():
		return {}
	var center := Vector2i(point(settlement).round())
	var territory := float(sim.TERRITORY) * float(sim.TERRITORY)
	var from := Vector2i(point(npc).round())
	var previous := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size() and head < FALLBACK_SEARCH_NODES:
		var tile := queue[head]
		head += 1
		if tile.distance_squared_to(center) <= territory and open_cell(sim, tile) and fallback_safe(sim, tile):
			var path: Array[Vector2i] = []
			var step := tile
			while step != from:
				path.append(step)
				step = previous[step]
			path.reverse()
			return {"goal": tile, "path": path, "id": "", "kind": "fallback"}
		for direction: Vector2i in World.DIRECTIONS:
			var next := tile + direction
			if not previous.has(next) and open_cell(sim, next):
				previous[next] = tile
				queue.append(next)
	return {}

func fallback_safe(sim: RefCounted, tile: Vector2i) -> bool:
	var altar: Dictionary = sim.data.buildings.get(sim.data.first_raid.target, {})
	if not altar.is_empty() and Vector2(tile).distance_to(Vector2(sim.entrance_of(altar))) < COVER_DANGER_DISTANCE:
		return false
	for bandit: Dictionary in sim.data.bandits.values():
		if float(bandit.get("health", 0.0)) > 0.0 and point(bandit).distance_to(Vector2(tile)) < COVER_DANGER_DISTANCE:
			return false
	return true

func nearest_route(sim: RefCounted, npc: Dictionary, candidates: Dictionary, kind: String) -> Dictionary:
	var from := Vector2i(point(npc).round())
	var ordered := candidates.keys()
	ordered.sort_custom(func(a: Variant, b: Variant) -> bool:
		return grid_distance(from, candidates[a]) < grid_distance(from, candidates[b]))
	var best := {}
	var best_steps := 1000000
	for key: Variant in ordered:
		var goal: Vector2i = candidates[key]
		if grid_distance(from, goal) >= best_steps:
			break
		var path: Array[Vector2i] = sim.world.find_path(from, goal, sim.navigation_blockers(), 850)
		if (from == goal or not path.is_empty()) and path.size() < best_steps:
			best_steps = path.size()
			best = {"goal": goal, "path": path, "id": str(key) if key is String else "", "kind": kind}
	return best

func cache_route(sim: RefCounted, id: String, npc: Dictionary, route: Dictionary) -> void:
	route.retry_at = sim.clock + REPLAN_SECONDS + float(absi(hash(id)) % 4) * 0.10
	routes[id] = route
	npc.priority_target = route.get("id", "")

func move(sim: RefCounted, id: String, npc: Dictionary, route: Dictionary, distance: float) -> bool:
	var path: Array = route.path
	var cell: Vector2i = route.goal if path.is_empty() else path[0]
	if not open_cell(sim, cell):
		routes.erase(id)
		return false
	var step := point(npc).move_toward(Vector2(cell), distance)
	npc.x = step.x
	npc.y = step.y
	if not path.is_empty() and step.is_equal_approx(Vector2(cell)):
		path.pop_front()
	return path.is_empty() and step.distance_to(Vector2(route.goal)) <= ARRIVAL_TOLERANCE

static func status(npc: Dictionary, value: String) -> void:
	npc.state = value
	npc.job_status = value
	npc.job_detail = ""
	npc.working = false
	npc.swing = false

static func open_cell(sim: RefCounted, cell: Vector2i) -> bool:
	return not sim.navigation_blockers().has(cell) and sim.can_move(Vector2(cell))

static func grid_distance(from: Vector2i, to: Vector2i) -> int:
	return absi(from.x - to.x) + absi(from.y - to.y)

static func point(actor: Dictionary) -> Vector2:
	return Vector2(float(actor.x), float(actor.y))
