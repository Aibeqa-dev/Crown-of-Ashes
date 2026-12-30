extends RefCounted
## Trenches that heroes dig with a shovel. A dug cell joins the water beside it and is water for everybody from then on.
## The same work on a dug cell fills it in again. The rules are shared with the client, the work itself runs on the server.
## The cells lie in `excavations` of the save: {"x", "y", "seconds"} while work goes on, with "water" once the trench is open.
## Work that is still to be done has "plan" there: "dig" or "fill". Heroes mark it as a line, like a fence, and residents do it on their own.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

# The work of one hero. Everybody who digs the same cell adds to it, so two need half the time.
# Residents help as well, see trench_helpers.gd.
const DIG_SECONDS := 30.0
# A cell beside the hero, also across a corner.
const REACH := 1.65
# The hero may still be sliding to a stop when the work starts.
const SETTLE_SECONDS := 0.35
## A line may not be marked farther from the hero than this.
const PLAN_REACH := 20.0
## A hero with a shovel who stands still at marked cells begins to dig after this time.
const IDLE_SECONDS := 0.6

## The way over trenches for raiders who find no other. Ice still bears them.
class Ford extends RefCounted:
	var _world: World
	var _ice: RefCounted

	func _init(world: World, ice: RefCounted) -> void:
		_world = world
		_ice = ice

	func is_trusted(cell: Vector2i) -> bool:
		return _world.is_trench(cell) or _ice.is_trusted(cell)

# Hero id: the cell and the time when the work started.
var _digging: Dictionary[String, Dictionary] = {}
# Marked cells, true for those to be filled in.
var _plan: Dictionary[Vector2i, bool] = {}
var _plan_list := PackedInt32Array()
# Cells that got work a moment ago.
var _worked: Dictionary[Vector2i, bool] = {}
# Hero id: since when they stand still with a shovel.
var _idle_since: Dictionary[String, float] = {}

## Why this hero cannot dig here, or an empty string. `frame` is a snapshot or a placement frame of the server,
## `landmarks` holds the cells of cages, camp fires, chests and places.
static func problem(world: World, frame: Dictionary, id: String, cell: Vector2i, landmarks: Dictionary, live_resource := Callable()) -> String:
	var origin := Placement.point(frame.players[id])
	if not world.is_trench(cell):
		if not world.contains_cell(cell) or world.is_water(cell) or not world.is_walkable(cell):
			return "dig_ground"
		if not World.DIRECTIONS.any(func(side: Vector2i) -> bool: return world.is_water(cell + side)):
			return "dig_dry"
	if origin.distance_to(Vector2(cell)) > REACH:
		return "too_far"
	if Vector2i(origin.round()) == cell:
		return "dig_underfoot"
	if world.is_trench(cell):
		return ""
	var refusal := ground_problem(world, frame, cell, landmarks, live_resource)
	return refusal if not refusal.is_empty() else ("occupied" if _is_taken(frame, cell) else "")

## What stands in the way of a trench here, whoever digs it and wherever the water is.
static func ground_problem(world: World, frame: Dictionary, cell: Vector2i, landmarks: Dictionary, live_resource := Callable()) -> String:
	if not world.contains_cell(cell) or world.is_water(cell) or not world.is_walkable(cell):
		return "dig_ground"
	for building: Dictionary in frame.buildings.values():
		if cell in Placement.building_cells(building):
			return "overlap_building"
		if building.has("fort_ladder") and Vector2i(Placement.point(building)) + Placement.WallLadder.direction(building) == cell:
			return "fort_ladder_blocked"
		if not Placement.is_open_sided(building.type) and Placement.entrance_of(building) == cell:
			return "blocked_entrance"
	if landmarks.has(cell):
		return "dig_ground"
	var source := world.resource_at(cell)
	# Grass and twigs go with the first spadeful.
	if not source.is_empty() and source not in Placement.COVERED_SOURCES:
		var left := int(live_resource.call(cell, source)) if live_resource.is_valid() \
			else int(frame.get("deposits", {}).get(Placement.cell_key(cell), {}).get("left", 1))
		if left > 0:
			return "resource_occupied"
	return ""

## The cells of a line that need work. A line over nothing but trenches is filled in, any other line is dug where it is dry.
static func line_cells(world: World, first: Vector2i, last: Vector2i, horizontal_first: bool) -> Array[Vector2i]:
	var path := Placement.fence_path(first, last, horizontal_first)
	if is_filling(world, path):
		return path
	return path.filter(func(cell: Vector2i) -> bool: return not world.is_water(cell))

static func is_filling(world: World, cells: Array[Vector2i]) -> bool:
	return not cells.is_empty() and cells.all(world.is_trench)

## Why this hero cannot mark these cells, or an empty string. `planned` holds the cells that are marked already.
static func line_problem(world: World, frame: Dictionary, id: String, cells: Array[Vector2i], too_long: bool, planned: Dictionary,
		landmarks: Dictionary, live_resource := Callable()) -> String:
	if too_long:
		return "trench_line_too_long"
	if cells.is_empty():
		return "dig_ground"
	var origin := Placement.point(frame.players[id])
	if cells.any(func(cell: Vector2i) -> bool: return origin.distance_to(Vector2(cell)) > PLAN_REACH):
		return "too_far"
	if is_filling(world, cells):
		return ""
	for cell in cells:
		var refusal := ground_problem(world, frame, cell, landmarks, live_resource)
		if not refusal.is_empty():
			return refusal
	# Water must be able to come in from somewhere, also through a line that is marked but not dug yet.
	var wet := cells.any(func(cell: Vector2i) -> bool:
		return World.DIRECTIONS.any(func(side: Vector2i) -> bool: return world.is_water(cell + side) or planned.get(cell + side, true) == false))
	return "" if wet else "dig_dry"

static func is_too_long(first: Vector2i, last: Vector2i) -> bool:
	return absi(last.x - first.x) + absi(last.y - first.y) >= Placement.MAX_FENCE_SECTIONS

## The marked cells of a snapshot: x, y and 1 for a cell that is to be filled in.
static func plan_cells(list: PackedInt32Array) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for index in range(0, list.size() - 2, 3):
		cells[Vector2i(list[index], list[index + 1])] = list[index + 2] == 1
	return cells

static func _is_taken(frame: Dictionary, cell: Vector2i) -> bool:
	return ["players", "npcs", "animals", "captives", "refugees"].any(func(group: String) -> bool:
		return frame.get(group, {}).values().any(func(actor: Dictionary) -> bool:
			return actor.get("state") != "dead" and Vector2i(Placement.point(actor).round()) == cell))

## Reads the open trenches of a saved world.
static func saved(data: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for entry: Variant in data.excavations.values():
		if entry is Dictionary and entry.get("water", false):
			cells.append(Vector2i(Placement.point(entry)))
	return cells

func load_plan(sim: RefCounted) -> void:
	_plan.clear()
	for entry: Variant in sim.data.excavations.values():
		if entry is Dictionary and entry.get("plan", "") in ["dig", "fill"]:
			_plan[Vector2i(Placement.point(entry))] = entry.plan == "fill"
	_list_plan()

func is_marked(cell: Vector2i) -> bool:
	return _plan.has(cell)

## A job can already be in progress when the builder chooses the foot of the stairs.
func reserved_for_digging(cell: Vector2i) -> bool:
	return is_marked(cell) or _worked.has(cell) or _digging.values().any(func(job: Dictionary) -> bool: return job.cell == cell)

func plan_list() -> PackedInt32Array:
	return _plan_list

func mark_line(sim: RefCounted, id: String, first: Vector2i, last: Vector2i, horizontal_first: bool) -> String:
	var cells := line_cells(sim.world, first, last, horizontal_first)
	var refusal := line_problem(sim.world, _frame(sim), id, cells, is_too_long(first, last), _plan, sim._landmark_cells(), sim.resource_left)
	if not refusal.is_empty():
		return refusal
	var filling := is_filling(sim.world, cells)
	for cell in cells:
		var entry: Dictionary = sim.data.excavations.get_or_add(sim.cell_key(cell), {"x": cell.x, "y": cell.y})
		entry.plan = "fill" if filling else "dig"
		_plan[cell] = filling
	_list_plan()
	return "trench_fill_marked:%d" % cells.size() if filling else "trench_marked:%d" % cells.size()

## Takes back the marks of all cells that hang together with this one. What is dug stays.
func unmark(sim: RefCounted, cell: Vector2i) -> String:
	if not _plan.has(cell):
		return ""
	var queue: Array[Vector2i] = [cell]
	while not queue.is_empty():
		var next: Vector2i = queue.pop_back()
		if _plan.has(next):
			_drop_mark(sim, next)
			for side in World.DIRECTIONS:
				queue.append(next + side)
	for id: String in _digging.keys():
		if _digging[id].get("marked", false) and not _plan.has(_digging[id].cell):
			stop(id)
	_list_plan()
	return "trench_unmarked"

func _drop_mark(sim: RefCounted, cell: Vector2i) -> void:
	_plan.erase(cell)
	var key: String = sim.cell_key(cell)
	var entry: Dictionary = sim.data.excavations.get(key, {})
	entry.erase("plan")
	if not entry.has("water") and not entry.has("seconds"):
		sim.data.excavations.erase(key)

func _list_plan() -> void:
	_plan_list = PackedInt32Array()
	for cell in _plan:
		_plan_list.append_array([cell.x, cell.y, int(_plan[cell])])

func start(sim: RefCounted, id: String, cell: Vector2i) -> String:
	if _digging.get(id, {}).get("cell") == cell:
		return ""
	stop(id)
	var player: Dictionary = sim.data.players[id]
	if sim.is_swimming(player):
		return "in_water"
	var refusal := problem(sim.world, _frame(sim), id, cell, sim._landmark_cells(), sim.resource_left)
	if not refusal.is_empty():
		return refusal
	if not sim.can_reach_resource(player, cell):
		return "too_far"
	for busy: String in ["work_on", "work_line", "bow_draw"]:
		sim.intents[id].erase(busy)
	_digging[id] = {"cell": cell, "since": sim.clock, "marked": _plan.has(cell)}
	return "trench_filling" if sim.world.is_trench(cell) else "trench_started"

func stop(id: String) -> void:
	_digging.erase(id)

## What everyone sees of a digging hero: the cell and the finished share of the work.
func public(sim: RefCounted, id: String) -> Dictionary:
	if not _digging.has(id):
		return {}
	return progress(sim, _digging[id].cell)

func progress(sim: RefCounted, cell: Vector2i) -> Dictionary:
	var seconds := float(sim.data.excavations.get(sim.cell_key(cell), {}).get("seconds", 0.0))
	return {"cell": cell, "share": snappedf(clampf(seconds / DIG_SECONDS, 0.0, 1.0), 0.02)}

## The cells where a helper is welcome: those that heroes dig right now and the marked ones that water can reach.
func sites(sim: RefCounted) -> Array[Vector2i]:
	var cells: Dictionary[Vector2i, bool] = {}
	for id: String in _digging:
		cells[_digging[id].cell] = true
	if not _plan.is_empty():
		var frame := _frame(sim)
		var landmarks: Dictionary = sim._landmark_cells()
		for cell in _plan:
			if _is_ready(sim, cell) and (_plan[cell] or ground_problem(sim.world, frame, cell, landmarks, sim.resource_left).is_empty()):
				cells[cell] = true
	return cells.keys()

func is_open(sim: RefCounted, cell: Vector2i) -> bool:
	return (_plan.has(cell) and _is_ready(sim, cell)) or _digging.values().any(func(work: Dictionary) -> bool: return work.cell == cell)

func _is_ready(sim: RefCounted, cell: Vector2i) -> bool:
	if sim.world.is_trench(cell):
		return _plan[cell]
	return not _plan[cell] and World.DIRECTIONS.any(func(side: Vector2i) -> bool: return sim.world.is_water(cell + side))

func add_work(sim: RefCounted, cell: Vector2i, seconds: float) -> void:
	var entry: Dictionary = sim.data.excavations.get_or_add(sim.cell_key(cell), {"x": cell.x, "y": cell.y})
	entry.seconds = minf(DIG_SECONDS, float(entry.get("seconds", 0.0)) + seconds)
	_worked[cell] = true

func advance(sim: RefCounted, delta: float) -> void:
	for id: String in _digging.keys():
		# A neighbor may have finished the cell a moment ago.
		if not _digging.has(id):
			continue
		if _is_interrupted(sim, id):
			stop(id)
			continue
		var target: Vector2i = _digging[id].cell
		var entry: Dictionary = sim.data.excavations.get(sim.cell_key(target), {})
		if delta > 0.0 and float(entry.get("seconds", 0.0)) < DIG_SECONDS:
			_digging[id].worked = true
		add_work(sim, target, delta)
	for cell: Vector2i in _worked.keys():
		if float(sim.data.excavations.get(sim.cell_key(cell), {}).get("seconds", 0.0)) < DIG_SECONDS:
			_worked.erase(cell)
		# Nobody is drowned or buried: the last spadeful waits until the cell is free.
		elif not _is_taken(_frame(sim), cell):
			_worked.erase(cell)
			_finish(sim, cell)
	if not _plan.is_empty():
		_pick_up_marked_work(sim)

## A hero with a shovel who stands at a marked line digs on, cell after cell.
func _pick_up_marked_work(sim: RefCounted) -> void:
	for id: String in sim.sessions.values():
		var player: Dictionary = sim.data.players[id]
		var intent: Dictionary = sim.intents.get(id, {})
		if _digging.has(id) or not Resources.tool_matches("shovel", sim.equipped_item(player)) or _is_moving(sim, intent) \
				or intent.is_empty() or intent.has("work_on") or sim.clock < float(intent.get("swing_until", 0.0)) or sim.active_block(id) \
				or sim.fallen.has(id) or sim.is_prone(id) or sim.data.first_raid.get("state") == "active":
			_idle_since.erase(id)
			continue
		if sim.clock - float(_idle_since.get_or_add(id, sim.clock)) < IDLE_SECONDS:
			continue
		_idle_since[id] = sim.clock
		var here := Vector2i(sim.position(player).round())
		for y in range(-2, 3):
			for x in range(-2, 3):
				var cell := here + Vector2i(x, y)
				if not _digging.has(id) and _plan.has(cell) and _is_ready(sim, cell):
					start(sim, id, cell)

func _finish(sim: RefCounted, cell: Vector2i) -> void:
	var heroes := _digging.keys().filter(func(id: String) -> bool: return _digging[id].cell == cell)
	for id: String in heroes:
		# Only heroes who actually dug spend one use. Residents can finish a line alone.
		if _digging[id].get("worked", false) and not _is_interrupted(sim, id):
			var player: Dictionary = sim.data.players[id]
			Pack.wear_weapon(player.bag, int(player.equipped))
		stop(id)
	if _plan.erase(cell):
		_list_plan()
	var key: String = sim.cell_key(cell)
	if sim.world.is_trench(cell):
		sim.data.excavations.erase(key)
	else:
		sim.data.excavations[key] = {"x": cell.x, "y": cell.y, "water": true}
		sim.data.deposits.erase(key)
		if not heroes.is_empty():
			sim.grant_xp(heroes[0], sim.Heroes.XP.fence)
	sim.world.set_trenches(saved(sim.data))
	var source: String = sim.world.resource_at(cell)
	if not source.is_empty():
		# What grew here before needs time to come back.
		sim.data.deposits[key] = {"x": cell.x, "y": cell.y, "kind": source, "left": 0,
			"regrow_at": sim.clock + sim.GAME_DAY_SECONDS * sim.world.resource_respawn_days(cell, source)}
	sim.land_changed()

func _is_interrupted(sim: RefCounted, id: String) -> bool:
	var intent: Dictionary = sim.intents.get(id, {})
	if intent.is_empty() or sim.fallen.has(id) or sim.is_prone(id) or sim.active_block(id):
		return true
	var player: Dictionary = sim.data.players[id]
	var place: Vector2 = sim.position(player)
	return sim.is_swimming(player) or not Resources.tool_matches("shovel", sim.equipped_item(player)) \
		or place.distance_to(Vector2(_digging[id].cell)) > REACH \
		or (sim.clock - float(_digging[id].since) > SETTLE_SECONDS and _is_moving(sim, intent))

static func _is_moving(sim: RefCounted, intent: Dictionary) -> bool:
	return sim.clock < float(intent.get("input_until", 0.0)) and Vector2(intent.get("direction", Vector2.ZERO)).length_squared() > 0.01

static func _frame(sim: RefCounted) -> Dictionary:
	var online := {}
	for id: String in sim.sessions.values():
		online[id] = sim.data.players[id]
	return {"players": online, "npcs": sim.data.npcs, "animals": sim.data.animals, "captives": sim.data.captives, "refugees": sim.data.refugees, "buildings": sim.data.buildings}
