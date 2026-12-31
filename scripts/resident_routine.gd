extends RefCounted
## The day of a resident: work, an evening at the fire, a night in bed. Raids, wounds and the watch come first, see
## worker_system.gd. An order that a player gives in the evening or at night is carried out at once, until the morning.
## The server applies the rules. Snapshots carry the status, and `rest` of the record says how a resident rests.

const Calendar = preload("res://scripts/game_calendar.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Village = preload("res://scripts/lost_village.gd")
const Priorities = preload("res://scripts/resident_priorities.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Tempers = preload("res://scripts/tempers.gd")

const TO_FIRE := "to_fire"
const AT_FIRE := "at_fire"
const TO_BED := "to_bed"
const SLEEPING := "sleeping"
const STATUSES := [TO_FIRE, AT_FIRE, TO_BED, SLEEPING]

## Minutes of the day. Whoever has nothing to do comes to the fire first. People do not get up or lie down all at once:
## each of them is late by their own share of the spread.
const LEISURE := 19 * 60
const WORK_ENDS := 20 * 60
const BEDTIME := 22 * 60 + 40
const MORNING := 5 * 60 + 20
const SPREAD := 40
const FIRES := ["bonfire", "campfire"]
## How far from the middle of the fire people sit.
const NEAREST_SEAT := 1.3
const FARTHEST_SEAT := 2.9
const BEDS := {"house": 0, "shelter": 4}
const WALK_SPEED := 3.2
const WAY_NODES := 1600
## Whoever found no place or no way looks again after this many seconds. Each search is a search for a way.
const RETRY := 5.0
const MOST_WAYS := 4
## An evening in company lifts the spirits, up to a limit. Good spirits speed up building and crafting.
const COMFORT := 0.35
const HIGH_SPIRITS := 75.0

## Where each resident goes or stays: goal, path and the id of the fire or the bed.
var plans: Dictionary[String, Dictionary] = {}

static func minute_of_day(elapsed: float) -> int:
	return posmod(Calendar.minutes(elapsed), Calendar.MINUTES_PER_DAY)

## The time for rest by which an order counts as given in the evening or at night.
static func is_rest_time(elapsed: float) -> bool:
	var minute := minute_of_day(elapsed)
	return minute >= LEISURE or minute < MORNING

## Seconds of the calendar at which the coming morning begins.
static func next_morning(elapsed: float) -> float:
	var wait := posmod(MORNING + SPREAD - minute_of_day(elapsed), Calendar.MINUTES_PER_DAY)
	return elapsed + wait * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY

## Nobody sees or hurts a person behind a door.
static func is_indoors(npc: Dictionary) -> bool:
	var status: String = npc.get("job_status", "")
	return status == "sheltered" or (status == SLEEPING and npc.get("rest", {}).get("indoors", false))

## What everybody sees of the rest: the face turned to the fire, or a body asleep on the ground.
static func show(npc: Dictionary, public: Dictionary) -> void:
	var rest: Dictionary = npc.get("rest", {})
	match str(npc.get("job_status", "")):
		AT_FIRE:
			public.facing_x = float(rest.get("x", npc.x)) - float(npc.x)
			public.facing_y = float(rest.get("y", npc.y)) - float(npc.y)
		SLEEPING:
			public.snow = Drifts.SLEEP

## A player has given an order. In the evening and at night it means: do it now.
func call_to_work(sim: RefCounted, id: String, npc: Dictionary) -> void:
	var now: float = sim.calendar_time()
	if is_rest_time(now):
		npc.works_until = next_morning(now)
	leave(id, npc)

func leave(id: String, npc: Dictionary) -> void:
	plans.erase(id)
	if not npc.has("rest"):
		return
	npc.erase("rest")
	Priorities.stand_down(npc, STATUSES)

## Returns whether the resident rests now. Otherwise the work goes on.
func tick(sim: RefCounted, workers: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	var now: float = sim.calendar_time()
	var wish := _wish(now, id, npc)
	if wish.is_empty() or workers.routes.get(id, {}).get("task") == "order":
		leave(id, npc)
		return false
	if wish == "fire" and not npc.has("rest") and _finishes_load(npc):
		return false
	var plan: Dictionary = plans.get(id, {})
	if plan.is_empty() or plan.wish != wish or not _is_valid(sim, npc, plan):
		if plan.is_empty() or plan.wish != wish or sim.clock >= float(plan.retry_at):
			plan = _plan(sim, id, npc, wish)
			plans[id] = plan
		else:
			plan.kind = ""
	if plan.kind.is_empty():
		# No fire to sit at, or it rains. Work goes on until it is time to sleep.
		var retry := plan
		leave(id, npc)
		plans[id] = retry
		return false
	_follow(sim, id, npc, plan, interval)
	return true

func _wish(now: float, id: String, npc: Dictionary) -> String:
	if npc.has("works_until"):
		if now >= float(npc.works_until):
			npc.erase("works_until")
		elif not npc.get("task", {}).is_empty() or not npc.get("pending_task", {}).is_empty() or npc.get("role", "idle") != "idle":
			return ""
	if npc.get("role") == "guard" or npc.get("task", {}).get("kind") == "guard":
		return ""
	var minute := minute_of_day(now) - posmod(id.hash(), SPREAD)
	if minute < MORNING or minute >= BEDTIME:
		return "bed"
	var free: bool = npc.get("task", {}).is_empty() and npc.get("role", "idle") == "idle"
	return "fire" if minute >= (LEISURE if free else WORK_ENDS + Tempers.overtime(npc)) else ""

## The last load of the day still goes to the store.
func _finishes_load(npc: Dictionary) -> bool:
	if npc.has("production"):
		return true
	if npc.get("cargo", {}).is_empty():
		return int(npc.get("carried", 0)) > 0
	npc.cargo_delivery = true
	return true

func _is_valid(sim: RefCounted, npc: Dictionary, plan: Dictionary) -> bool:
	if plan.kind.is_empty():
		return false
	if plan.id.is_empty():
		return true
	var building: Dictionary = sim.data.buildings.get(plan.id, {})
	if building.get("owner") != npc.owner or float(building.get("progress", 0.0)) < 100.0:
		return false
	return plan.kind != "bed" or sim.entrance_of(building) == plan.goal

func _plan(sim: RefCounted, id: String, npc: Dictionary, wish: String) -> Dictionary:
	# Two people never choose the same seat, and nobody keeps their own one while choosing.
	plans.erase(id)
	var plan := {}
	if wish == "fire":
		if not _is_foul(sim):
			plan = _seat(sim, npc)
	else:
		plan = _bed(sim, id, npc)
		if plan.is_empty():
			plan = _seat(sim, npc)
		if plan.is_empty():
			# Without a roof and a fire people lie down where they are.
			plan = {"kind": "ground", "id": "", "goal": sim.standing_cell(_point(npc)), "path": []}
	if plan.is_empty():
		plan = {"kind": "", "id": "", "goal": Vector2i.ZERO, "path": []}
	plan.wish = wish
	plan.retry_at = sim.clock + RETRY
	return plan

## In the rain nobody sits outside.
func _is_foul(sim: RefCounted) -> bool:
	return sim.gale or Calendar.weather(sim.calendar_time(), sim.weather_seed()) in ["rain", "storm", "blizzard"]

func _seat(sim: RefCounted, npc: Dictionary) -> Dictionary:
	var center := Village.center_for(sim, npc)
	if center.is_empty():
		return {}
	var middle := _point(center)
	var fires := {}
	for id: String in sim.by_owner.get(npc.owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if building.type in FIRES and float(building.progress) >= 100.0 and Village.is_own_side(sim, npc, building):
			fires[id] = _point(building).distance_squared_to(middle) - (0.5 if building.type == "bonfire" else 0.0)
	var order := fires.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return fires[a] < fires[b])
	var taken := {}
	for other: String in plans.keys():
		if not sim.data.npcs.has(other):
			plans.erase(other)
		elif plans[other].kind == "seat":
			taken[plans[other].goal] = true
	var doors := {}
	for id: String in sim.by_owner.get(npc.owner, []):
		doors[sim.entrance_of(sim.data.buildings[id])] = true
	var from := Vector2i(_point(npc).round())
	# A grumpy one sits apart from the others, and a married couple side by side.
	var apart: bool = npc.get("temper", "") == Tempers.GRUMPY
	var spouse: Dictionary = plans.get(npc.get("spouse", ""), {})
	var beside: bool = spouse.get("kind", "") == "seat"
	var tries := 0
	for id: String in order:
		var fire := Vector2i(_point(sim.data.buildings[id]))
		var seats: Array[Vector2i] = []
		var reach := ceili(FARTHEST_SEAT)
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var cell := fire + Vector2i(x, y)
				var distance := Vector2(x, y).length()
				if distance >= NEAREST_SEAT and distance <= FARTHEST_SEAT and not taken.has(cell) and _is_free(sim, cell) \
						and (not doors.has(cell) or cell == sim.entrance_of(sim.data.buildings[id])):
					seats.append(cell)
		seats.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if beside and a.distance_squared_to(spouse.goal) != b.distance_squared_to(spouse.goal):
				return a.distance_squared_to(spouse.goal) < b.distance_squared_to(spouse.goal)
			var first := a.distance_squared_to(fire)
			var second := b.distance_squared_to(fire)
			return (first < second) != apart if first != second else a.distance_squared_to(from) < b.distance_squared_to(from))
		for cell in seats:
			if tries >= MOST_WAYS:
				return {}
			tries += 1
			var way := _way(sim, from, cell)
			if way.found:
				return {"kind": "seat", "id": id, "goal": cell, "path": way.path}
	return {}

## The own house, then a free one, then a tent.
func _bed(sim: RefCounted, id: String, npc: Dictionary) -> Dictionary:
	var home: String = npc.get("home", "")
	var sleepers := {}
	for other: String in sim.data.npcs:
		var resident: Dictionary = sim.data.npcs[other]
		if other == id or resident.get("owner") != npc.owner:
			continue
		var bed: String = plans[other].id if plans.get(other, {}).get("kind") == "bed" else str(resident.get("home", ""))
		sleepers[bed] = int(sleepers.get(bed, 0)) + 1
	var from := Vector2i(_point(npc).round())
	var ranks := {}
	for bid: String in sim.by_owner.get(npc.owner, []):
		var building: Dictionary = sim.data.buildings[bid]
		if not BEDS.has(building.type) or float(building.progress) < 100.0 or not Village.is_own_side(sim, npc, building):
			continue
		var room := maxi(int(sim.BUILDINGS[building.type].beds), int(BEDS[building.type]))
		if bid == home:
			ranks[bid] = -1
		elif int(sleepers.get(bid, 0)) < room:
			ranks[bid] = from.distance_squared_to(sim.entrance_of(building)) + (1000000 if building.type != "house" else 0)
	var order := ranks.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return ranks[a] < ranks[b])
	for bid: String in order.slice(0, MOST_WAYS):
		var door: Vector2i = sim.entrance_of(sim.data.buildings[bid])
		if sim.navigation_blockers().has(door) or not sim.can_move(Vector2(door)):
			continue
		var way := _way(sim, from, door)
		if way.found:
			return {"kind": "bed", "id": bid, "goal": door, "path": way.path}
	return {}

func _way(sim: RefCounted, from: Vector2i, goal: Vector2i) -> Dictionary:
	if from == goal:
		return {"found": true, "path": []}
	var path: Array[Vector2i] = sim.find_way(from, goal, sim.navigation_blockers(), WAY_NODES)
	return {"found": not path.is_empty(), "path": path}

func _is_free(sim: RefCounted, cell: Vector2i) -> bool:
	return not sim.footprint.has(cell) and sim.can_move(Vector2(cell)) and not sim.is_obstacle(cell) \
		and sim.drifts.depth_at(Vector2(cell), sim.calendar_time(), sim.footprint) <= Drifts.SHALLOW

func _follow(sim: RefCounted, id: String, npc: Dictionary, plan: Dictionary, interval: float) -> void:
	var here := _point(npc)
	var goal := Vector2(plan.goal)
	var to_bed: bool = plan.wish == "bed"
	if here.distance_to(goal) > 0.05:
		var next: Vector2 = goal if plan.path.is_empty() else Vector2(plan.path[0])
		if not sim.can_move(next) or sim.navigation_blockers().has(Vector2i(next)):
			# A gate has closed or a wall has risen on the way.
			plan.kind = ""
			Priorities.status(npc, TO_BED if to_bed else TO_FIRE)
			return
		var step := here.move_toward(next, interval * sim.snow_speed(id, WALK_SPEED) * sim.Wind.pace(next - here, sim.wind))
		npc.x = step.x
		npc.y = step.y
		if not plan.path.is_empty() and step.is_equal_approx(next):
			plan.path.pop_front()
		npc.rest = {}
		Priorities.status(npc, TO_BED if to_bed else TO_FIRE)
		return
	if to_bed:
		npc.rest = {"indoors": plan.kind == "bed"}
		Priorities.status(npc, SLEEPING)
		return
	var fire := _point(sim.data.buildings[plan.id])
	npc.rest = {"x": fire.x, "y": fire.y}
	Priorities.status(npc, AT_FIRE)
	var morale := float(npc.get("morale", 50.0))
	var merry := _hears_jokes(sim, plan.id)
	npc.morale = maxf(morale, minf(Tempers.MERRY_SPIRITS if merry else HIGH_SPIRITS,
		morale + COMFORT * (Tempers.MERRY_COMFORT if merry else 1.0) * interval))

## Whether somebody merry sits at this fire.
func _hears_jokes(sim: RefCounted, fire: String) -> bool:
	for id: String in plans:
		if plans[id].id == fire and plans[id].kind == "seat":
			var other: Dictionary = sim.data.npcs.get(id, {})
			if other.get("temper", "") == Tempers.MERRY and other.get("job_status", "") == AT_FIRE:
				return true
	return false

static func _point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))
