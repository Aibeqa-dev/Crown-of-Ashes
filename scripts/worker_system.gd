extends RefCounted

const Items = preload("res://scripts/inventory_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const RepairCost = preload("res://scripts/repair_cost.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Clans = preload("res://scripts/clans.gd")
const Winter = preload("res://scripts/winter.gd")
const ResidentJobs = preload("res://scripts/resident_jobs.gd")
const ResidentPriorities = preload("res://scripts/resident_priorities.gd")
const Village = preload("res://scripts/lost_village.gd")
const TrenchHelpers = preload("res://scripts/trench_helpers.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Rescuers = preload("res://scripts/resident_rescuers.gd")
const Couple = preload("res://scripts/married_couple.gd")
const UPDATE_STEP := 0.25
## Whoever is on the way from one village to the other looks for a new way no more often than this.
const TREK_RETRY := 4.0
const DECISION_PHASES := 8
const MIN_DECISIONS_PER_FRAME := 2
const MAX_RESIDENT_STEP := 0.5
const CONSTRUCTION_SOUND_INTERVAL := 0.72
const CONSTRUCTION_HELP_RADIUS := 16.0
const CONSTRUCTION_DISPATCH_INTERVAL := 0.75
const CONSTRUCTION_WAIT_STATES := [
	"no_resource", "no_path", "resource_busy", "waiting_source", "waiting_storage", "destination_full",
	"missing_tool", "missing_materials", "inventory_full", "station_required", "waiting_specialist",
	"waiting_player", "stock_satisfied", "crop_growing", "crop_occupied", "ground_full", "invalid_target",
]
## How far from a finished building its people step out.
const STEP_OUT_CELLS := 3
const ADJACENT := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const DEFENSE_OFFSETS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]

var simulation: WeakRef
var routes := {}
var manual_elapsed := 0.0
var resident_cursor := 0
var resident_updates := {}
var overrides := {}
var trek_retry_at := {}
var jobs := ResidentJobs.new()
var priorities := ResidentPriorities.new()
var construction_sites: Dictionary[String, bool] = {}
var next_construction_dispatch := 0.0
var trench_helpers := TrenchHelpers.new()
var routine := Routine.new()
var rescuers := Rescuers.new()
var couple := Couple.new()

func _init(owner: RefCounted) -> void:
	simulation = weakref(owner)

func advance(delta: float) -> void:
	var sim: RefCounted = simulation.get_ref()
	if not construction_sites.is_empty() and sim.clock >= next_construction_dispatch:
		next_construction_dispatch = sim.clock + CONSTRUCTION_DISPATCH_INTERVAL
		dispatch_construction_helpers(sim)
	trench_helpers.advance(sim, self)
	advance_residents(sim, delta)
	manual_elapsed += delta
	if manual_elapsed < UPDATE_STEP:
		return
	var interval := manual_elapsed
	manual_elapsed = 0.0
	var assisted := {}
	for player_id: String in sim.intents:
		var player: Dictionary = sim.data.players[player_id]
		var action: Dictionary = sim.intents[player_id]
		var target_id: String = action.get("work_on", "")
		if target_id.is_empty():
			continue
		var target: Dictionary = sim.data.buildings.get(target_id, {})
		var owner: String = sim.settlement_owner(player_id)
		if target.get("owner") != owner or not sim.near_entrance(player, target):
			action.erase("work_on")
			action.erase("work_line")
			continue
		var line: String = action.get("work_line", "")
		var work_id := target_id
		if not line.is_empty():
			work_id = sim.next_fence_segment(owner, line)
			if work_id.is_empty():
				action.erase("work_on")
				action.erase("work_line")
				continue
			target = sim.data.buildings[work_id]
		if not sim.construction_allowed(target) and not sim.building_needs_repair(target):
			action.erase("work_on")
			action.erase("work_line")
			continue
		var unfinished := float(target.progress) < 100.0
		var speed: float = 1.0 + sim.Heroes.gain(player, "builder")
		if not assisted.has(work_id) and not settlement_under_attack(sim, owner):
			speed += jobs.assistant_bonus(sim, work_id)
			assisted[work_id] = true
		var finished := work(sim, target, interval * speed, player)
		if unfinished and float(target.progress) >= 100.0:
			sim.grant_xp(player_id, sim.Heroes.XP.fence if Placement.is_open_sided(target.type) else sim.Heroes.XP.building)
		if finished and (line.is_empty() or sim.next_fence_segment(owner, line).is_empty()):
			action.erase("work_on")
			action.erase("work_line")

func pause_construction(sim: RefCounted, owner: String) -> void:
	for action: Dictionary in sim.intents.values():
		var target: Dictionary = sim.data.buildings.get(action.get("work_on", ""), {})
		if target.get("owner") == owner and (not action.get("work_line", "").is_empty() or not sim.building_needs_repair(target)):
			action.erase("work_on")
			action.erase("work_line")
	for id: String in routes.keys():
		var route: Dictionary = routes[id]
		if route.task not in ["auto_build", "build"]:
			continue
		var target: Dictionary = sim.data.buildings.get(route.target, {})
		if target.get("owner") == owner and sim.data.npcs.has(id):
			release_construction_helper(id, sim.data.npcs[id])

func queue_construction(site: String) -> void:
	construction_sites[site] = true
	next_construction_dispatch = 0.0

func resume_construction(sim: RefCounted) -> void:
	for site: String in sim.data.buildings:
		if float(sim.data.buildings[site].progress) < 100.0:
			queue_construction(site)
	for npc: Dictionary in sim.data.npcs.values():
		if npc.get("state") in ["auto_build", TrenchHelpers.TASK]:
			jobs.status(npc, "idle")

func dispatch_construction_helpers(sim: RefCounted) -> void:
	var assigned := {}
	for id: String in routes.keys():
		var route: Dictionary = routes[id]
		if route.task == "auto_build":
			if sim.data.npcs.has(id):
				assigned[route.target] = true
			else:
				routes.erase(id)
	var available: Array[String] = []
	for id: String in sim.data.npcs:
		if available_for_construction(sim, id, sim.data.npcs[id]):
			available.append(id)
	var next_sections := {}
	for site: String in construction_sites.keys():
		var building: Dictionary = sim.data.buildings.get(site, {})
		if float(building.get("progress", 100.0)) >= 100.0:
			construction_sites.erase(site)
			continue
		if not sim.construction_allowed(building) or assigned.has(site) or available.is_empty():
			continue
		var line: String = building.get("fence_line", "")
		if not line.is_empty():
			if not next_sections.has(line):
				next_sections[line] = sim.next_fence_segment(building.owner, line)
			if next_sections[line] != site:
				continue
		var distances: Dictionary[String, float] = {}
		for id: String in available:
			var distance := point(building).distance_squared_to(point(sim.data.npcs[id]))
			if distance <= CONSTRUCTION_HELP_RADIUS * CONSTRUCTION_HELP_RADIUS:
				distances[id] = distance
		for id: String in nearest_first(distances):
			var npc: Dictionary = sim.data.npcs[id]
			if route_to_building(sim, id, npc, Vector2i(point(npc).round()), "auto_build", site, 0.0):
				jobs.reset(id)
				jobs.status(npc, "moving", site)
				npc.state = "auto_build"
				available.erase(id)
				break

## The same people in the same order on every run, also when two stand equally far.
static func nearest_first(distances: Dictionary[String, float]) -> Array:
	var nearby := distances.keys()
	nearby.sort_custom(func(a: String, b: String) -> bool:
		return a < b if distances[a] == distances[b] else distances[a] < distances[b])
	return nearby

func available_for_construction(sim: RefCounted, id: String, npc: Dictionary) -> bool:
	var routine: Dictionary = routes.get(id, {})
	# A blocked order remains assigned while its resident helps with an available project.
	var task_available: bool = (npc.get("task", {}).is_empty()
		or npc.get("job_status", "") in CONSTRUCTION_WAIT_STATES)
	return (task_available and not npc.get("working", false)
		and routine.get("task", "") in ["", "idle", "wandering", Traces.TASK] and not jobs.routes.has(id)
		and not overrides.has(id) and not npc.has("priority") and not npc.has("raid_recover_at")
		and not npc.get("needs_care", false) and float(npc.get("health", 100.0)) > ResidentPriorities.CRITICAL_HEALTH
		and npc.get("arrived", true) and not is_guard(npc) and not settlement_under_attack(sim, npc.owner)
		and npc.get("pending_task", {}).is_empty()
		and int(npc.get("carried", 0)) == 0 and npc.get("cargo", {}).is_empty() and not npc.has("production"))

func release_construction_helper(id: String, npc: Dictionary) -> void:
	routes.erase(id)
	jobs.status(npc, "idle")

func advance_residents(sim: RefCounted, delta: float) -> void:
	var residents: Array = sim.data.npcs.keys()
	if residents.is_empty() or delta <= 0.0:
		return
	var frame_share := minf(delta / UPDATE_STEP, 1.0)
	var budget := maxi(MIN_DECISIONS_PER_FRAME, ceili(frame_share * residents.size()))
	for _index in residents.size():
		resident_cursor %= residents.size()
		var id: String = residents[resident_cursor]
		if not resident_updates.has(id):
			# Offset the first updates across the interval. A coarse test step can service the whole batch.
			var phase := UPDATE_STEP * float(resident_cursor % DECISION_PHASES) / DECISION_PHASES
			resident_updates[id] = sim.clock - UPDATE_STEP + maxf(0.0, phase - delta)
		resident_cursor += 1
		var interval := float(sim.clock) - float(resident_updates[id])
		if interval + 0.000001 < UPDATE_STEP:
			continue
		resident_updates[id] = sim.clock
		tick_resident(sim, id, sim.data.npcs[id], minf(interval, MAX_RESIDENT_STEP))
		budget -= 1
		if budget == 0:
			break

func tick_resident(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> void:
	if sim.is_pinned(id):
		return
	if not npc.get("arrived", true):
		arrive(sim, id, npc, interval)
		return
	Tempers.tick(sim, id, npc)
	if sim.raid.tick_guard(id, npc, minf(interval, UPDATE_STEP)):
		if not sim.data.npcs.has(id):
			# The defender has just died of the wounds.
			return
		var swinging: bool = npc.get("swing", false)
		var swing_until := float(npc.get("swing_until", 0.0))
		priorities.clear(id, npc)
		routine.leave(id, npc)
		enter_override(sim, id, npc, "guard_combat")
		npc.job_status = "recovering_guard" if npc.has("raid_recover_at") else "defending"
		npc.swing = swinging
		if swinging:
			npc.swing_until = swing_until
		return
	if is_guard(npc) and settlement_under_attack(sim, npc.owner):
		priorities.clear(id, npc)
		routine.leave(id, npc)
		enter_override(sim, id, npc, "guard_post")
		tick_worker(sim, id, npc, interval)
		return
	if npc.has("fighter"):
		if overrides.erase(id):
			routes.erase(id)
			npc.job_status = "idle"
		npc.health = minf(float(npc.max_health), float(npc.health) + Clans.FIGHTER_REST_HEALING * interval)
		tick_worker(sim, id, npc, interval)
		return
	if rescuers.tick(sim, id, npc, interval):
		priorities.clear(id, npc)
		routine.leave(id, npc)
		enter_override(sim, id, npc, Rescuers.HELPING)
		return
	if priorities.tick(sim, id, npc, interval):
		routine.leave(id, npc)
		enter_override(sim, id, npc, "needs_or_shelter")
		return
	if couple.tick(sim, self, id, npc, interval):
		enter_override(sim, id, npc, Couple.SPAT)
		return
	# Cold and hungry residents walk and work slower.
	interval *= Winter.pace(npc)
	if routine.tick(sim, self, id, npc, interval):
		enter_override(sim, id, npc, "rest")
		return
	if overrides.erase(id):
		routes.erase(id)
		if npc.get("job_status") in ["defending", "recovering_guard", Rescuers.HELPING, Couple.SPAT]:
			npc.job_status = "idle"
	if routes.get(id, {}).get("task") in ["auto_build", TrenchHelpers.TASK] or not jobs.tick(sim, id, npc, interval):
		tick_worker(sim, id, npc, interval)

func enter_override(sim: RefCounted, id: String, npc: Dictionary, mode: String) -> void:
	if overrides.get(id) == mode:
		return
	if not overrides.has(id):
		jobs.interrupt(id, npc, sim.clock)
	overrides[id] = mode
	routes.erase(id)

func settlement_under_attack(sim: RefCounted, owner: String) -> bool:
	var raid: Dictionary = sim.data.first_raid
	return raid.get("state") == "active" and raid.get("owner") == owner

func assign_task(owner: String, id: String, payload: Dictionary) -> String:
	var result := jobs.assign(simulation.get_ref(), owner, id, payload)
	if result in ["task_assigned", "task_pending"]:
		_call_to_work(id)
	if result in ["task_assigned", "task_pending"] and int(simulation.get_ref().data.npcs[id].carried) == 0:
		routes.erase(id)
	return result

## Whoever gets an order leaves the fire or the bed.
func _call_to_work(id: String) -> void:
	var sim: RefCounted = simulation.get_ref()
	if overrides.get(id) == "rest":
		overrides.erase(id)
		routes.erase(id)
	routine.call_to_work(sim, id, sim.data.npcs[id])

func clear_task(owner: String, id: String) -> String:
	var result := jobs.cancel(simulation.get_ref(), owner, id)
	if result == "task_cancelled":
		routes.erase(id)
	return result

func set_auto_gear(owner: String, id: String, enabled: bool) -> String:
	return jobs.set_auto_gear(simulation.get_ref(), owner, id, enabled)

func send_to(id: String, goal: Vector2i, state := "arriving") -> bool:
	var sim: RefCounted = simulation.get_ref()
	var npc: Dictionary = sim.data.npcs.get(id, {})
	if npc.is_empty() or not set_route(sim, id, npc, Vector2i(point(npc).round()), goal, state, goal, 0.0, Village.LONG_WAY):
		return false
	jobs.prepare(npc)
	npc.arrived = false
	npc.arrival_x = goal.x
	npc.arrival_y = goal.y
	npc.job_status = "arriving"
	return true

func arrive(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> void:
	var goal := Vector2i(int(npc.get("arrival_x", npc.x)), int(npc.get("arrival_y", npc.y)))
	if point(npc).distance_squared_to(Vector2(goal)) < 0.04:
		npc.arrived = true
		npc.state = "idle"
		npc.job_status = "idle"
		npc.erase("arrival_x")
		npc.erase("arrival_y")
		routes.erase(id)
		trek_retry_at.erase(id)
		return
	if not routes.has(id) and sim.clock >= float(trek_retry_at.get(id, 0.0)):
		trek_retry_at[id] = sim.clock + TREK_RETRY
		set_route(sim, id, npc, Vector2i(point(npc).round()), goal, "arriving", goal, 0.0, Village.LONG_WAY)
	if routes.has(id):
		tick_worker(sim, id, npc, interval)

func tick_worker(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> void:
	var routine: Dictionary = routes.get(id, {})
	if routine.is_empty():
		choose_work(sim, id, npc)
		return
	var automatic: bool = routine.task == "auto_build"
	var site: Dictionary = {}
	if automatic:
		site = sim.data.buildings.get(routine.target, {})
		if float(site.get("progress", 100.0)) >= 100.0 or not sim.construction_allowed(site):
			release_construction_helper(id, npc)
			return
	var digging: bool = routine.task == TrenchHelpers.TASK
	if digging and not trench_helpers.is_wanted(sim, self, npc, routine):
		trench_helpers.release(self, id, npc)
		return
	if routine.task == "chop" and sim.resource_left(routine.target, "wood") <= 0:
		routes.erase(id)
		choose_work(sim, id, npc)
		return
	var path: Array = routine.path
	if not path.is_empty():
		var waypoint := Vector2(path[0])
		if not sim.can_move(waypoint) or sim.navigation_blockers().has(Vector2i(waypoint)):
			if automatic or digging:
				release_construction_helper(id, npc)
			else:
				routes.erase(id)
			return
		var moved := point(npc).move_toward(waypoint, interval * sim.snow_speed(id, 3.2) * sim.Wind.pace(waypoint - point(npc), sim.wind))
		npc.x = moved.x
		npc.y = moved.y
		if moved.is_equal_approx(waypoint):
			path.pop_front()
		return
	if automatic:
		if sim.near_entrance(npc, site):
			jobs.status(npc, "working", routine.target)
			npc.state = "auto_build"
			construct(sim, site, interval * Services.work_factor(npc))
			if float(site.progress) < 100.0:
				return
		release_construction_helper(id, npc)
		return
	if digging:
		trench_helpers.dig(sim, self, npc, routine, interval)
		return
	routine.remaining -= interval
	if routine.remaining > 0.0:
		return
	if routine.task in ["build", "repair"]:
		var target: Dictionary = sim.data.buildings.get(routine.target, {})
		if (not target.is_empty() and sim.near_entrance(npc, target)
				and (not target.has("upgrade_to") or not sim.construction_allowed(target))):
			if not work(sim, target, interval * 1.4 * Services.work_factor(npc)):
				return
	match routine.task:
		"chop":
			var left: int = sim.resource_left(routine.target, "wood")
			if left > 0:
				sim.take_resource(routine.target, "wood", left)
				var taken := mini(left, sim.world.resource_amount(routine.target, "wood"))
				taken = ceili(taken * Clans.bonus(sim.clan_of(npc.owner), "logs"))
				npc.carried_item = "log"
				npc.carried += taken
				npc.worked += taken
		"deliver":
			var building: Dictionary = sim.data.buildings.get(routine.target, {})
			if building.is_empty():
				routes.erase(id)
				return
			var item: String = npc.get("carried_item", "wood")
			var cargo := {item: npc.carried}
			var delivered := Items.transfer(cargo, building.stock, item, int(npc.carried), sim.storage_capacity(building))
			npc.carried -= delivered
			npc.delivered += delivered
		Traces.TASK:
			Traces.clear(sim, routine.target)
	routes.erase(id)

func choose_work(sim: RefCounted, id: String, npc: Dictionary) -> void:
	var from := Vector2i(point(npc).round())
	if is_guard(npc) and settlement_under_attack(sim, npc.owner):
		choose_guard_post(sim, id, npc, from, "defending")
		return
	if npc.carried > 0:
		var storage: String = sim.storage_for(npc.owner, point(npc), true)
		if not storage.is_empty() and route_to_building(sim, id, npc, from, "deliver", storage, 0.35):
			return
		idle(id, npc, "waiting")
		return
	if npc.role == "builder":
		if sim.has_completed_building(npc.owner, "builder_hut") and choose_building_task(sim, id, npc, from):
			return
		choose_idle_activity(sim, id, npc, from)
		return
	if is_guard(npc):
		choose_guard_post(sim, id, npc, from, "guard")
		return
	if npc.role != "lumberjack" or not sim.data.settlements.has(npc.owner):
		choose_idle_activity(sim, id, npc, from)
		return
	if sim.storage_for(npc.owner, point(npc), true).is_empty():
		idle(id, npc, "waiting")
		return
	var center := Vector2i(point(Village.center_for(sim, npc)))
	var trees: Array[Vector2i] = []
	for y in range(-10, 11):
		for x in range(-10, 11):
			var cell := center + Vector2i(x, y)
			if sim.world.resource_at(cell) == "wood" and sim.resource_left(cell, "wood") > 0 and not sim.storms.is_burning(cell):
				trees.append(cell)
	trees.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	var reachable := ResidentJobs.roomy_first(sim, trees)
	for index in range(mini(reachable.size(), 12)):
		var cell: Vector2i = reachable[index]
		var reserved := routes.values().any(func(route: Dictionary) -> bool: return route.task == "chop" and route.target == cell)
		if not reserved and not jobs.claimed(id, ResidentJobs.resource_claim(cell)) and route_to_resource(sim, id, npc, from, cell):
			return
	idle(id, npc, "idle")

func choose_guard_post(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i, status: String) -> void:
	var towers := {}
	for bid: String in sim.by_owner.get(npc.owner, []):
		var building: Dictionary = sim.data.buildings[bid]
		if building.type == "watchtower" and float(building.progress) >= 100.0:
			towers[bid] = Vector2(sim.entrance_of(building))
	var occupied := {}
	for route: Dictionary in routes.values():
		if route.has("defense_cell"):
			occupied[route.defense_cell] = true
	for bid: String in ResidentJobs.nearest(towers, point(npc)):
		var entry := Vector2i(towers[bid])
		var choices: Array[Vector2i] = []
		for offset: Vector2i in DEFENSE_OFFSETS:
			var cell := entry + offset
			if not occupied.has(cell) and not sim.is_obstacle(cell):
				choices.append(cell)
		if occupied.has(entry):
			choices.append(entry)
		if route_to_any(sim, id, npc, from, choices, "guard", bid, 3.0):
			routes[id].defense_cell = from if routes[id].path.is_empty() else routes[id].path.back()
			npc.job_status = status
			npc.job_detail = bid
			return
	if npc.has("fighter") or npc.has("volunteer"):
		choose_idle_activity(sim, id, npc, from)
		return
	npc.job_status = "station_required" if towers.is_empty() else "no_path"
	npc.job_detail = "watchtower"
	idle(id, npc, "waiting")

func choose_idle_activity(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i) -> void:
	var settlement := Village.center_for(sim, npc)
	if settlement.is_empty():
		idle(id, npc, "idle")
		return
	var center := Vector2i(point(settlement).round())
	if Traces.send_to_clear(sim, self, id, npc, from, center):
		return
	var radius: int = floori(sim.TERRITORY)
	var radius_squared := radius * radius
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, int(sim.clock), sim.data.seed])
	var returning := from.distance_squared_to(center) > radius_squared
	if returning or rng.randi_range(0, 2) != 0:
		for attempt in 6:
			var goal := center + Vector2i(rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))
			if attempt < 2 and not returning:
				# People have somewhere to go: the well, the store, a neighbor.
				goal = _place_to_visit(sim, npc, rng, goal)
			if goal == from or goal.distance_squared_to(center) > radius_squared or sim.is_obstacle(goal):
				continue
			if set_route(sim, id, npc, from, goal, "wandering", goal, rng.randf_range(1.5, 3.5)):
				var path: Array[Vector2i] = routes[id].path
				if returning or path.all(func(cell: Vector2i) -> bool: return cell.distance_squared_to(center) <= radius_squared) \
						and (sim.is_clear(path) or not sim.has_room_beside(from)):
					if npc.get("job_status") not in ["completed", "cancelled"]:
						npc.job_status = "wandering"
					return
	if npc.get("job_status") in ["wandering", Traces.TASK]:
		npc.job_status = "idle"
	idle(id, npc, "idle")

func _place_to_visit(sim: RefCounted, npc: Dictionary, rng: RandomNumberGenerator, otherwise: Vector2i) -> Vector2i:
	var owned: Array = sim.by_owner.get(npc.owner, [])
	for _attempt in 4:
		if owned.is_empty():
			break
		var building: Dictionary = sim.data.buildings[owned[rng.randi() % owned.size()]]
		if float(building.progress) >= 100.0 and not Placement.is_open_sided(building.type) and not Placement.is_trap(building.type):
			return sim.entrance_of(building)
	return otherwise

## A resident is no more. Nobody else waits for them or for what they had reserved.
func forget(id: String) -> void:
	jobs.reset(id)
	rescuers.forget(id)
	for memory: Dictionary in [routes, resident_updates, overrides, trek_retry_at, priorities.routes, priorities.care_retry_at, routine.plans]:
		memory.erase(id)

static func is_guard(npc: Dictionary) -> bool:
	return Tempers.defends(npc)

func idle(id: String, npc: Dictionary, state: String) -> void:
	npc.state = state
	routes[id] = {"task": "idle", "path": [], "remaining": 3.0}

func choose_building_task(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i) -> bool:
	var buildings: Array = sim.by_owner.get(npc.owner, [])
	for bid in buildings:
		var building: Dictionary = sim.data.buildings[bid]
		if (building.has("fort_project") or float(building.progress) < 100.0) and sim.construction_allowed(building) and Village.is_own_side(sim, npc, building) \
				and route_to_building(sim, id, npc, from, "build", bid, 0.0):
			return true
	for bid in buildings:
		var building: Dictionary = sim.data.buildings[bid]
		if sim.building_needs_repair(building) and (not building.has("upgrade_to") or not sim.construction_allowed(building)) \
				and Village.is_own_side(sim, npc, building) and sim.can_pay_repair(building):
			if route_to_building(sim, id, npc, from, "repair", bid, 0.0):
				return true
	return false

func route_to_resource(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i, cell: Vector2i) -> bool:
	var candidates: Array[Vector2i] = []
	for offset: Vector2i in ADJACENT:
		var adjacent: Vector2i = cell + offset
		if sim.can_move(Vector2(adjacent)) and not sim.navigation_blockers().has(adjacent):
			candidates.append(adjacent)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var crowded: bool = sim.is_obstacle(a)
		return a.distance_squared_to(from) < b.distance_squared_to(from) if crowded == sim.is_obstacle(b) else not crowded)
	return route_to_any(sim, id, npc, from, candidates, "chop", cell, 2.2)

func route_to_building(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i, task: String, target: String, duration: float) -> bool:
	var building: Dictionary = sim.data.buildings[target]
	if Placement.is_open_sided(building.type):
		var nearest_first := func(a: Vector2i, b: Vector2i) -> bool:
			var crowded: bool = sim.is_obstacle(a)
			return a.distance_squared_to(from) < b.distance_squared_to(from) if crowded == sim.is_obstacle(b) else not crowded
		var approaches := Placement.fence_approaches(sim.world, building, sim.navigation_blockers())
		approaches.sort_custom(nearest_first)
		if route_to_any(sim, id, npc, from, approaches, task, target, duration):
			return true
		if Placement.is_gate(building):
			return false
		var corners := Placement.fence_corners(sim.world, Vector2i(point(building)), sim.navigation_blockers())
		corners.sort_custom(nearest_first)
		return route_to_any(sim, id, npc, from, corners, task, target, duration)
	var goal: Vector2i = sim.entrance_of(building)
	return set_route(sim, id, npc, from, goal, task, target, duration)

## Takes the first goal with a clear way, or else the first one that can be reached at all.
func route_to_any(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i, goals: Array[Vector2i],
		task: String, target: Variant, duration: float, max_nodes := 400) -> bool:
	var squeeze := {}
	for goal in goals:
		if set_route(sim, id, npc, from, goal, task, target, duration, max_nodes):
			if sim.is_clear(routes[id].path):
				return true
			if squeeze.is_empty():
				squeeze = routes[id]
	if squeeze.is_empty():
		return false
	routes[id] = squeeze
	return true

func set_route(sim: RefCounted, id: String, npc: Dictionary, from: Vector2i, goal: Vector2i,
		task: String, target: Variant, duration: float, max_nodes := 400) -> bool:
	if not sim.can_move(Vector2(goal)) or sim.navigation_blockers().has(goal):
		return false
	var path: Array[Vector2i] = sim.find_way(from, goal, sim.navigation_blockers(), max_nodes)
	if from != goal and path.is_empty():
		return false
	npc.state = task
	routes[id] = {"task": task, "target": target, "path": path, "remaining": duration}
	return true

func assign_job(owner: String, id: String, role: String) -> String:
	var sim: RefCounted = simulation.get_ref()
	var npc: Dictionary = sim.data.npcs.get(id, {})
	if npc.is_empty() or npc.owner != owner or npc.has("fighter") or role not in ["builder", "lumberjack", "guard", "idle"]:
		return "denied"
	if role == "builder" and not sim.has_completed_building(owner, "builder_hut"):
		return "prerequisite"
	if role == "guard" and not sim.has_completed_building(owner, "watchtower"):
		return "prerequisite"
	jobs.prepare(npc)
	if not npc.task.is_empty() or not npc.pending_task.is_empty() or not npc.cargo.is_empty():
		return "task_active"
	npc.role = role
	if not npc.get("arrived", true):
		return "job_assigned"
	if routes.get(id, {}).get("task") in ["auto_build", TrenchHelpers.TASK]:
		release_construction_helper(id, npc)
	npc.state = "idle"
	routes.erase(id)
	_call_to_work(id)
	return "job_assigned"

func order(owner: String, id: String, target: Vector2i) -> String:
	var sim: RefCounted = simulation.get_ref()
	var npc: Dictionary = sim.data.npcs.get(id, {})
	if npc.is_empty() or npc.owner != owner:
		return "denied"
	if not npc.get("arrived", true) or not npc.get("task", {}).is_empty() or not npc.get("pending_task", {}).is_empty():
		return "task_active"
	var centers := Placement.territory_centers(sim.data.settlements.get(owner, {}))
	if not Placement.within_territory(centers, Vector2(target), 12.0) or not sim.can_move(Vector2(target)):
		return "territory"
	target = sim.standing_cell(Vector2(target))
	var from := Vector2i(point(npc).round())
	var path: Array[Vector2i] = sim.find_way(from, target, sim.navigation_blockers())
	if from != target and path.is_empty():
		return "no_path"
	if routes.get(id, {}).get("task") in ["auto_build", TrenchHelpers.TASK]:
		release_construction_helper(id, npc)
	_call_to_work(id)
	npc.state = "ordered"
	routes[id] = {"task": "order", "path": path, "remaining": 2.0}
	return "ordered"

func construct(sim: RefCounted, building: Dictionary, work: float) -> void:
	var previous := float(building.progress)
	if previous >= 100.0 or not sim.construction_allowed(building):
		return
	work *= Clans.bonus(sim.clan_of(building.owner), "building")
	var progress := minf(100.0, previous + 100.0 * work * sim.RaidRewards.factor(sim.data, building.owner, "build_speed") / sim.BUILDINGS[building.type].build_seconds)
	# The first stroke closes the site for heroes, the last one closes it for everybody.
	if sim.BUILDINGS[building.type].blocking and (previous <= 0.0 or progress >= 100.0):
		if not make_way(sim, building):
			progress = minf(progress, 99.0)
	building.progress = progress
	if progress >= 100.0:
		sim.building_finished(building)
		sim.Chronicle.raised(sim, building)
	if progress > previous:
		construction_sound(sim, building, progress >= 100.0)

## Everybody on the site of a building steps out of it. Returns whether nobody is left there:
## whoever is on a ladder or in the middle of a leap ends that first, and there may be no free ground around.
func make_way(sim: RefCounted, building: Dictionary) -> bool:
	var cells := Placement.building_cells(building)
	var is_inside := func(actor: Dictionary) -> bool: return Vector2i(point(actor).round()) in cells
	var people: Array[Dictionary] = []
	for id: String in sim.sessions.values():
		people.append(sim.data.players[id])
	people.assign((people + sim.data.npcs.values()).filter(is_inside))
	var raiders: Array = sim.data.bandits.values().filter(is_inside)
	if people.is_empty() and raiders.is_empty():
		return true
	if (people + raiders).any(func(actor: Dictionary) -> bool: return actor.has("fort_climb") or actor.has("climb_wall") or actor.has("leap")):
		return false
	var ground := _ground_around(sim, building, cells)
	if ground.is_empty():
		return false
	var home := point(sim.data.settlements.get(building.owner, building))
	var by_entrance := ground.filter(func(cell: Vector2i) -> bool: return sim.near_entrance({"x": cell.x, "y": cell.y}, building))
	for actor in people:
		# Whoever builds stays within reach of the work.
		var is_near: bool = not by_entrance.is_empty() and sim.near_entrance(actor, building)
		_step_to_nearest(actor, by_entrance if is_near else ground, home, 1.0)
	for raider: Dictionary in raiders:
		_step_to_nearest(raider, ground, home, -1.0)
	return true

## Of two cells equally near, the one toward the village, or away from it if the side is negative.
func _step_to_nearest(actor: Dictionary, ground: Array[Vector2i], home: Vector2, side: float) -> void:
	var from := point(actor)
	var nearest := ground[0]
	var least := INF
	for cell in ground:
		var distance := from.distance_to(cell) + home.distance_to(cell) * 0.001 * side
		if distance < least:
			nearest = cell
			least = distance
	actor.x = float(nearest.x)
	actor.y = float(nearest.y)

## The free cells around a building. Those with a way to its entrance come alone if there are any,
## so that nobody ends up behind a fence or in a gap between two houses.
func _ground_around(sim: RefCounted, building: Dictionary, cells: Array[Vector2i]) -> Array[Vector2i]:
	var blocked: Dictionary = sim.navigation_blockers()
	var area := Rect2i(cells[0], Vector2i.ONE)
	for cell in cells:
		area = area.expand(cell)
	area = area.grow_individual(STEP_OUT_CELLS, STEP_OUT_CELLS, STEP_OUT_CELLS + 1, STEP_OUT_CELLS + 1)
	var is_open := func(cell: Vector2i) -> bool: return not blocked.has(cell) and sim.can_move(Vector2(cell))
	var free: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if is_open.call(cell) and not sim.is_obstacle(cell):
				free.append(cell)
	var entrance: Vector2i = sim.entrance_of(building)
	# Both sides of a fence are as good.
	if Placement.is_open_sided(building.type) or not is_open.call(entrance):
		return free
	var reached := {entrance: true}
	var queue: Array[Vector2i] = [entrance]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for side: Vector2i in ADJACENT:
			var next := cell + side
			if area.has_point(next) and not reached.has(next) and is_open.call(next):
				reached[next] = true
				queue.append(next)
	var joined := free.filter(func(cell: Vector2i) -> bool: return reached.has(cell))
	return free if joined.is_empty() else joined

## Returns whether the work is over: everything is done, or there is nothing to mend the building with.
## Without a player the materials come from the shared storage alone.
func work(sim: RefCounted, building: Dictionary, interval: float, player := {}) -> bool:
	if building.has("upgrade_to") and sim.construction_allowed(building):
		var design: Resource = sim.BUILDINGS[building.upgrade_to]
		var previous := float(building.upgrade_progress)
		var duration := float(building.get("fort_project", {}).get("seconds", design.build_seconds))
		var progress := minf(100.0, previous + interval * 100.0 * Clans.bonus(sim.clan_of(building.owner), "building") * sim.RaidRewards.factor(sim.data, building.owner, "build_speed") / duration)
		building.upgrade_progress = progress
		if progress > previous:
			construction_sound(sim, building, progress >= 100.0)
		if progress < 100.0:
			return false
		if building.has("fort_project"):
			sim.Fortifications.complete(building)
			return true
		building.type = design.kind
		building.hp = design.hit_points * (1.0 + float(building.get("raid_fort_bonus", 0.0)))
		if building.has("max_hp"):
			building.max_hp = building.hp
		building.erase("upgrade_to")
		building.erase("upgrade_progress")
		building.erase("mended")
		return true
	if float(building.progress) < 100.0:
		if not sim.construction_allowed(building):
			return true
		construct(sim, building, interval)
		return float(building.progress) >= 100.0
	var target := RepairCost.strength(building)
	var points := minf(interval * 10.0 * sim.RaidRewards.factor(sim.data, building.owner, "repair_speed"), RepairCost.missing(building))
	if not sim.pay_repair(building, points, player):
		# The last pieces may still do for a single point.
		points = minf(1.0, points)
		if not sim.pay_repair(building, points, player):
			return true
	RepairCost.mend(building, points)
	return float(building.hp) >= target

func construction_sound(sim: RefCounted, building: Dictionary, completed: bool) -> void:
	if completed:
		sim.emit_world_sound("construction-complete", point(building))
	else:
		sim.emit_world_sound("construction-work", point(building), CONSTRUCTION_SOUND_INTERVAL)

static func point(record: Dictionary) -> Vector2:
	return Vector2(record.x, record.y)
