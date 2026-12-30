extends RefCounted
## Trenches that heroes dig with a shovel. A dug cell joins the water beside it and is water for everybody from then on.
## The same work on a dug cell fills it in again. The rules are shared with the client, the work itself runs on the server.
## The cells lie in `excavations` of the save: {"x", "y", "seconds"} while work goes on, with "water" once the trench is open.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

# The work of one hero. Everybody who digs the same cell adds to it, so two need half the time.
const DIG_SECONDS := 30.0
# A cell beside the hero, also across a corner.
const REACH := 1.65
# The hero may still be sliding to a stop when the work starts.
const SETTLE_SECONDS := 0.35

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
	for building: Dictionary in frame.buildings.values():
		if cell in Placement.building_cells(building):
			return "overlap_building"
		if not Placement.is_open_sided(building.type) and Placement.entrance_of(building) == cell:
			return "blocked_entrance"
	if landmarks.has(cell):
		return "dig_ground"
	var source := world.resource_at(cell)
	if not source.is_empty():
		var left := int(live_resource.call(cell, source)) if live_resource.is_valid() \
			else int(frame.get("deposits", {}).get(Placement.cell_key(cell), {}).get("left", 1))
		if left > 0:
			return "resource_occupied"
	return "occupied" if _is_taken(frame, cell) else ""

static func _is_taken(frame: Dictionary, cell: Vector2i) -> bool:
	return ["players", "npcs", "animals", "captives"].any(func(group: String) -> bool:
		return frame.get(group, {}).values().any(func(actor: Dictionary) -> bool:
			return actor.get("state") != "dead" and Vector2i(Placement.point(actor).round()) == cell))

## Reads the open trenches of a saved world.
static func saved(data: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for entry: Variant in data.excavations.values():
		if entry is Dictionary and entry.get("water", false):
			cells.append(Vector2i(Placement.point(entry)))
	return cells

func start(sim: RefCounted, id: String, cell: Vector2i) -> String:
	if _digging.get(id, {}).get("cell") == cell:
		return ""
	stop(id)
	var player: Dictionary = sim.data.players[id]
	if sim.afloat(sim.position(player)):
		return "in_water"
	var refusal := problem(sim.world, _frame(sim), id, cell, sim._landmark_cells(), sim.resource_left)
	if not refusal.is_empty():
		return refusal
	if not sim.can_reach_resource(player, cell):
		return "too_far"
	for busy: String in ["work_on", "work_line", "bow_draw"]:
		sim.intents[id].erase(busy)
	_digging[id] = {"cell": cell, "since": sim.clock}
	return "trench_filling" if sim.world.is_trench(cell) else "trench_started"

func stop(id: String) -> void:
	_digging.erase(id)

## What everyone sees of a digging hero: the cell and the finished share of the work.
func public(sim: RefCounted, id: String) -> Dictionary:
	if not _digging.has(id):
		return {}
	var cell: Vector2i = _digging[id].cell
	var seconds := float(sim.data.excavations.get(sim.cell_key(cell), {}).get("seconds", 0.0))
	return {"cell": cell, "share": snappedf(clampf(seconds / DIG_SECONDS, 0.0, 1.0), 0.02)}

func advance(sim: RefCounted, delta: float) -> void:
	for id: String in _digging.keys():
		# A neighbor may have finished the cell a moment ago.
		if not _digging.has(id):
			continue
		if _is_interrupted(sim, id):
			stop(id)
			continue
		var cell: Vector2i = _digging[id].cell
		var entry: Dictionary = sim.data.excavations.get_or_add(sim.cell_key(cell), {"x": cell.x, "y": cell.y})
		if delta > 0.0 and float(entry.get("seconds", 0.0)) < DIG_SECONDS:
			_digging[id].worked = true
		entry.seconds = minf(DIG_SECONDS, float(entry.get("seconds", 0.0)) + delta)
		# Nobody is drowned or buried: the last spadeful waits until the cell is free.
		if entry.seconds >= DIG_SECONDS and not _is_taken(_frame(sim), cell):
			_finish(sim, id, cell)

func _finish(sim: RefCounted, id: String, cell: Vector2i) -> void:
	for other: String in _digging.keys():
		if _digging[other].cell == cell:
			# A completed dig or refill costs each active digger one use, even in co-op.
			if _digging[other].get("worked", false) and not _is_interrupted(sim, other):
				var player: Dictionary = sim.data.players[other]
				Pack.wear_weapon(player.bag, int(player.equipped))
			stop(other)
	var key: String = sim.cell_key(cell)
	if sim.world.is_trench(cell):
		sim.data.excavations.erase(key)
	else:
		sim.data.excavations[key] = {"x": cell.x, "y": cell.y, "water": true}
		sim.data.deposits.erase(key)
		sim.grant_xp(id, sim.Heroes.XP.fence)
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
	return sim.afloat(place) or not Resources.tool_matches("shovel", sim.equipped_item(player)) \
		or place.distance_to(Vector2(_digging[id].cell)) > REACH \
		or (sim.clock - float(_digging[id].since) > SETTLE_SECONDS and sim.clock < float(intent.get("input_until", 0.0))
			and Vector2(intent.get("direction", Vector2.ZERO)).length_squared() > 0.01)

static func _frame(sim: RefCounted) -> Dictionary:
	var online := {}
	for id: String in sim.sessions.values():
		online[id] = sim.data.players[id]
	return {"players": online, "npcs": sim.data.npcs, "animals": sim.data.animals, "captives": sim.data.captives, "buildings": sim.data.buildings}
