extends RefCounted
## What a raid leaves on the ground: craters of thrown stones, charred logs of lost buildings and broken spears.
## After a day the residents clear them away. After a hard raid the village mourns and nobody sings at the fire.
## Only the server runs it. The world keeps the traces under "traces" and the end of the mourning under "mourning_until".

const Calendar = preload("res://scripts/game_calendar.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Storms = preload("res://scripts/storm_system.gd")

enum { CRATER, LOGS, SPEAR }

const TASK := "clearing"
const MOST := 48
## Traces do not lie on top of each other.
const GAP := 0.9
const MOST_LOGS := 4
const SPEAR_CHANCE := 0.35
## Residents begin to clear after a day. Rain and grass take what nobody could reach.
const CLEARED_AFTER := Calendar.DAY_SECONDS
const GONE_AFTER := Calendar.DAY_SECONDS * 1.8
const CLEARING_SECONDS := 4.0
## How far from the middle of the village people go to clear up.
const REACH := 20.0
## The numbers of one trace in a snapshot: the kind and the place in tenths of a cell.
const FIELDS := 3
const PRECISION := 10.0
## A raid is hard when it takes so many buildings or brings down so many defenders.
const HARD_LOSSES := 3
const HARD_WOUNDED := 2

static func leave(sim: RefCounted, kind: int, at: Vector2) -> void:
	var cell := Vector2i(at.round())
	var traces: Array = sim.data.get_or_add("traces", [])
	if sim.footprint.has(cell) or sim.world.is_water(cell):
		return
	for trace: Dictionary in traces:
		if sim.position(trace).distance_squared_to(at) < GAP * GAP:
			return
	if traces.size() >= MOST:
		traces.pop_front()
	traces.append({"kind": kind, "x": snappedf(at.x, 0.1), "y": snappedf(at.y, 0.1), "at": sim.calendar_time()})

## A raider dropped dead. Not everybody had a spear.
static func raider_fell(sim: RefCounted, id: String, at: Vector2) -> void:
	if float(posmod(id.hash(), 100)) < SPEAR_CHANCE * 100.0:
		leave(sim, SPEAR, at)

static func building_fell(sim: RefCounted, building: Dictionary) -> void:
	if float(building.progress) < 100.0 or not Storms.is_flammable(building.type):
		return
	var cells := Placement.building_cells(building)
	var step := maxi(1, ceili(float(cells.size()) / MOST_LOGS))
	for index in range(0, cells.size(), step):
		leave(sim, LOGS, Vector2(cells[index]))

## Drops what is too old or what somebody has built over.
static func advance(sim: RefCounted) -> void:
	var traces: Array = sim.data.get("traces", [])
	for index in range(traces.size() - 1, -1, -1):
		if sim.calendar_time() - float(traces[index].at) > GONE_AFTER or sim.footprint.has(_cell(sim, traces[index])):
			traces.remove_at(index)

## A flat list for the snapshot, FIELDS numbers for each trace.
static func seen(sim: RefCounted, point: Vector2, is_explored: Callable) -> PackedInt32Array:
	var list := PackedInt32Array()
	for trace: Dictionary in sim.data.get("traces", []):
		var at: Vector2 = sim.position(trace)
		if at.distance_to(point) <= sim.SNAPSHOT_RANGE and is_explored.call(_cell(sim, trace)):
			list.append_array([int(trace.kind), roundi(at.x * PRECISION), roundi(at.y * PRECISION)])
	return list

## Sends an idle resident to the nearest old trace that nobody else clears.
static func send_to_clear(sim: RefCounted, workers: RefCounted, id: String, npc: Dictionary, from: Vector2i, center: Vector2i) -> bool:
	var nearest := Vector2i.MAX
	var chosen := {}
	for trace: Dictionary in sim.data.get("traces", []):
		var cell := _cell(sim, trace)
		if sim.calendar_time() - float(trace.at) < CLEARED_AFTER or Vector2(cell).distance_to(center) > REACH or trace.has("closed") \
				or (nearest != Vector2i.MAX and cell.distance_squared_to(from) >= nearest.distance_squared_to(from)) \
				or workers.routes.values().any(func(route: Dictionary) -> bool: return route.task == TASK and route.target == cell):
			continue
		nearest = cell
		chosen = trace
	if chosen.is_empty():
		return false
	if not workers.set_route(sim, id, npc, from, nearest, TASK, nearest, CLEARING_SECONDS):
		# There is no way to it, so it stays until it is gone by itself.
		chosen.closed = true
		return false
	npc.job_status = TASK
	return true

static func clear(sim: RefCounted, cell: Vector2i) -> void:
	sim.data.traces = sim.data.get("traces", []).filter(func(trace: Dictionary) -> bool: return _cell(sim, trace) != cell)

static func mourn(sim: RefCounted) -> void:
	sim.data.mourning_until = sim.calendar_time() + Calendar.DAY_SECONDS

static func mourns(sim: RefCounted) -> bool:
	return sim.calendar_time() < float(sim.data.get("mourning_until", 0.0))

## Called at the end of a raid, while its losses are still counted.
static func raid_over(sim: RefCounted, raid: Dictionary) -> void:
	var losses: Dictionary = raid.get("td_stats", {})
	if losses.get("destroyed", {}).size() >= HARD_LOSSES or losses.get("downed", {}).size() >= HARD_WOUNDED:
		mourn(sim)

static func _cell(sim: RefCounted, trace: Dictionary) -> Vector2i:
	return Vector2i(sim.position(trace).round())
