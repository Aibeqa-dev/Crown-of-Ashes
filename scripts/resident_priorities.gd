extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Station = preload("res://scripts/station_work.gd")
const World = preload("res://scripts/world_system.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Village = preload("res://scripts/lost_village.gd")
const Tempers = preload("res://scripts/tempers.gd")

const COVER_TYPES := ["shelter", "house", "player_house"]
const STATUSES := ["seeking_shelter", "sheltered", "shelter_unreachable",
	"seeking_care", "recovering_care", "care_unreachable"]
const CRITICAL_HEALTH := 35.0
const RECOVERED_HEALTH := 70.0
const COVER_DANGER_DISTANCE := 4.0
const WALK_SPEED := 3.2
const REPLAN_SECONDS := 1.0
const ARRIVAL_TOLERANCE := 0.06
const FALLBACK_SEARCH_NODES := 1600
## A way past a trunk is only taken when every other one is this much longer.
const SQUEEZE_STEPS := 100

var routes := {}
var care_retry_at := {}

func tick(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	var maximum := float(npc.get("max_health", Station.MAX_HEALTH))
	var health := float(npc.get("health", maximum))
	if health >= minf(RECOVERED_HEALTH, maximum):
		npc.erase("needs_care")
	elif health <= CRITICAL_HEALTH:
		npc.needs_care = true
	var raid: Dictionary = sim.data.first_raid
	var guard := Tempers.defends(npc)
	var attacked: bool = raid.state == "active" and raid.owner == npc.owner and (guard or npc.has("hides") or Village.concerns(raid, npc))
	if attacked and guard:
		clear(id, npc)
		return false
	if attacked or (not guard and sim.raid.is_dreaded_by(npc)):
		enter(id, npc, "shelter")
		seek_shelter(sim, id, npc, interval)
		return true
	if npc.get("priority") == "shelter":
		clear(id, npc)
	if health < maximum and seek_care(sim, id, npc, interval):
		npc.priority = "care"
		return true
	if health >= maximum:
		care_retry_at.erase(id)
	clear(id, npc)
	return false

func clear(id: String, npc: Dictionary) -> void:
	if not npc.has("priority"):
		return
	routes.erase(id)
	npc.erase("priority")
	npc.erase("priority_target")
	stand_down(npc, STATUSES)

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
	var reached := move(sim, id, npc, route, sim.snow_speed(id, Tempers.flee_speed(npc)) * interval)
	if reached:
		status(npc, "sheltered" if route.kind == "shelter" else "shelter_unreachable")
	else:
		status(npc, "seeking_shelter")

func seek_care(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	if not npc.has("bag"):
		npc.bag = Pack.new_bag()
	if treat_with_bandage(npc) or (npc.get("needs_care", false) and str(Station.use_item(npc, "remedy")).begins_with("healed:")):
		routes.erase(id)
		npc.erase("priority_target")
		status(npc, "recovering_care")
		return true
	var route: Dictionary = routes.get(id, {})
	if route.has("goal") and not care_target_usable(sim, npc, route):
		routes.erase(id)
		route = {}
	if route.is_empty():
		if sim.clock < float(care_retry_at.get(id, 0.0)):
			return false
		route = bandage_supply_route(sim, npc)
		if route.is_empty() and npc.get("needs_care", false):
			if Pack.capacity(npc.bag, "remedy") > 0:
				route = nearest_route(sim, npc, building_targets(sim, npc, true), "medicine")
			if route.is_empty():
				route = nearest_route(sim, npc, building_targets(sim, npc, false), "rest")
		if route.is_empty():
			care_retry_at[id] = sim.clock + REPLAN_SECONDS
			return false
		care_retry_at.erase(id)
		cache_route(sim, id, npc, route)
	elif route.kind != "supply" and sim.clock >= float(route.retry_at):
		var supply := bandage_supply_route(sim, npc)
		if not supply.is_empty():
			route = supply
		cache_route(sim, id, npc, route)
	if not move(sim, id, npc, route, sim.snow_speed(id, WALK_SPEED) * interval):
		status(npc, "seeking_care")
		return true
	status(npc, "recovering_care")
	match route.kind:
		"supply":
			var stock: Dictionary = sim.data.buildings[route.id].stock
			var amount := mini(int(route.amount), int(stock.get(route.item, 0)))
			var taken := Pack.add(npc.bag, route.item, amount)
			stock[route.item] = int(stock.get(route.item, 0)) - taken
			routes.erase(id)
			npc.erase("priority_target")
			treat_with_bandage(npc)
		"medicine":
			var stock: Dictionary = sim.data.buildings[route.id].stock
			if Pack.add(npc.bag, "remedy", 1) == 1:
				stock.remedy = int(stock.remedy) - 1
				Station.use_item(npc, "remedy")
		"rest":
			Services.use(sim, npc.owner, npc, route.id, "rest")
	return true

static func treat_with_bandage(npc: Dictionary) -> bool:
	if str(Station.use_item(npc, "bandage")).begins_with("healed:"):
		return true
	return Pack.craft(npc.bag, "bandage") == "crafted:bandage" \
		and str(Station.use_item(npc, "bandage")).begins_with("healed:")

func bandage_supply_route(sim: RefCounted, npc: Dictionary) -> Dictionary:
	if Pack.capacity(npc.bag, "bandage") > 0:
		var ready := nearest_route(sim, npc, Jobs.stock_candidates(sim, npc, "bandage"), "supply", true)
		if not ready.is_empty():
			ready.merge({"item": "bandage", "amount": 1})
			return ready
	var recipe: Dictionary = Pack.RECIPES.get("bandage", {})
	var bag: Array = npc.bag.duplicate(true)
	var totals := Pack.summary(bag)
	var next_supply := {}
	for item: String in recipe:
		var missing := int(recipe[item]) - int(totals.get(item, 0))
		if missing <= 0:
			continue
		if Pack.add(bag, item, missing) != missing:
			return {}
		var candidates := Jobs.stock_candidates(sim, npc, item)
		while missing > 0:
			var supply := nearest_route(sim, npc, candidates, "supply", true)
			if supply.is_empty():
				return {}
			var stock: Dictionary = sim.data.buildings[supply.id].stock
			var amount := mini(missing, int(stock.get(item, 0)))
			if next_supply.is_empty():
				supply.merge({"item": item, "amount": amount})
				next_supply = supply
			missing -= amount
			candidates.erase(supply.id)
	if next_supply.is_empty() or Pack.craft(bag, "bandage") != "crafted:bandage":
		return {}
	return next_supply

func shelter_target_usable(sim: RefCounted, npc: Dictionary, route: Dictionary) -> bool:
	if not open_cell(sim, route.goal):
		return false
	if route.kind == "fallback":
		return fallback_safe(sim, route.goal)
	return target_usable(sim, npc, route.id, false)

func care_target_usable(sim: RefCounted, npc: Dictionary, route: Dictionary) -> bool:
	if not open_cell(sim, route.goal):
		return false
	if route.kind == "supply":
		var task: Dictionary = npc.get("task", {})
		var store := Jobs.storage(sim, npc.owner, route.id)
		return not store.is_empty() and float(store.progress) >= 100.0 and int(store.stock.get(route.item, 0)) > 0 \
			and Pack.capacity(npc.bag, route.item) > 0 and route.work_anchor == task.get("work_anchor", [])
	if not npc.get("needs_care", false):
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
	var settlement := Village.center_for(sim, npc)
	if settlement.is_empty():
		return {}
	var center := Vector2i(point(settlement).round())
	var territory := float(sim.TERRITORY) * float(sim.TERRITORY)
	var from := Vector2i(point(npc).round())
	var route := _search_fallback(sim, from, center, territory, true)
	return _search_fallback(sim, from, center, territory, false) if route.is_empty() else route

func _search_fallback(sim: RefCounted, from: Vector2i, center: Vector2i, territory: float, around: bool) -> Dictionary:
	var previous := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size() and head < FALLBACK_SEARCH_NODES:
		var tile := queue[head]
		head += 1
		if tile.distance_squared_to(center) <= territory and open_cell(sim, tile) and fallback_safe(sim, tile) \
				and not (around and sim.is_obstacle(tile)):
			var path: Array[Vector2i] = []
			var step := tile
			while step != from:
				path.append(step)
				step = previous[step]
			path.reverse()
			return {"goal": tile, "path": path, "id": "", "kind": "fallback"}
		for direction: Vector2i in World.DIRECTIONS:
			var next := tile + direction
			if not previous.has(next) and open_cell(sim, next) and not (around and sim.is_obstacle(next)):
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

func nearest_route(sim: RefCounted, npc: Dictionary, candidates: Dictionary, kind: String, local := false) -> Dictionary:
	var from := Vector2i(point(npc).round())
	var task: Dictionary = npc.get("task", {})
	var ordered := candidates.keys()
	ordered.sort_custom(func(a: Variant, b: Variant) -> bool:
		return grid_distance(from, candidates[a]) < grid_distance(from, candidates[b]))
	var best := {}
	var best_steps := 1000000
	for key: Variant in ordered:
		var goal: Vector2i = candidates[key]
		if grid_distance(from, goal) >= best_steps:
			break
		if not open_cell(sim, goal):
			continue
		var path: Array[Vector2i] = Jobs.work_path(sim, task, from, goal) if local and task.has("work_anchor") \
			else sim.find_way(from, goal, sim.navigation_blockers(), 850)
		var steps := path.size() if sim.is_clear(path) else path.size() + SQUEEZE_STEPS
		if (from == goal or not path.is_empty()) and steps < best_steps:
			best_steps = steps
			best = {"goal": goal, "path": path, "id": str(key) if key is String else "", "kind": kind}
	if local and not best.is_empty():
		best.work_anchor = task.get("work_anchor", [])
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

## Forgets one of these occupations, so that the resident is free for the next one.
static func stand_down(npc: Dictionary, occupations: Array) -> void:
	if npc.get("job_status", "") in occupations:
		npc.job_status = "idle"
		npc.job_detail = ""
	if npc.get("state", "") in occupations:
		npc.state = "idle"

static func open_cell(sim: RefCounted, cell: Vector2i) -> bool:
	return not sim.navigation_blockers().has(cell) and sim.can_move(Vector2(cell))

static func grid_distance(from: Vector2i, to: Vector2i) -> int:
	return absi(from.x - to.x) + absi(from.y - to.y)

static func point(actor: Dictionary) -> Vector2:
	return Vector2(float(actor.x), float(actor.y))
