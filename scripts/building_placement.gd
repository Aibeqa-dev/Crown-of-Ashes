extends RefCounted

const WallLadder = preload("res://scripts/fort_ladder_path.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const World = preload("res://scripts/world_system.gd")
const Places = preload("res://scripts/rare_places.gd")
const TERRITORY := 8.0
const MAX_DISTANCE := 12.0
## A new building simply covers these. Trees, rocks, ore and clay have to be harvested first.
const COVERED_SOURCES := ["branch", "loose_stone", "fiber", "reed", "cotton", "seeds", "herbs"]
const MAX_FENCE_SECTIONS := 16
const FENCE_KINDS := ["wood_fence", "stone_fence"]
const CORNERS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]
const TRAP_KINDS := ["spike_pit", "jaw_trap", "tar_patch", "log_trap", "stake_trench"]
const GATE_COSTS := {"wood_fence": {"wood": 4, "rope": 1}, "stone_fence": {"stone": 4, "wood": 2}}
const WIDE_GATE_SPAN := 3
const PIER_X := 1.405
const PIER_WIDTH := 0.208
const PIER_DEPTH := 0.76
## Clearance for a hero's shoulders inside an open gate. All three tile centres stay traversable.
const GATE_CLEARANCE := PIER_X - PIER_WIDTH * 0.5 - 0.19
const LEDGER_OFFSET := Vector2(0.23, 0.23)
const LEDGER_REACH := 0.75

static func preview(world: RefCounted, frame: Dictionary, owner: String, kind: String,
		anchor: Vector2i, live_resource: Callable = Callable(), turns: int = 0) -> String:
	var design: Resource = Economy.BUILDINGS.get(kind)
	var player: Dictionary = frame.get("players", {}).get(owner, {})
	if design == null or player.is_empty() or design.function_id == "fence_upgrade":
		return "denied"
	var locked := progression_code(frame, design)
	if not locked.is_empty():
		return locked
	var replacing_center := kind == "settlement_center" and bool(frame.get("center_rebuild_required", false))
	var player_position := point(player)
	var original_size: Vector2i = design.footprint
	# A large plot is as near as its middle, whichever side the player stands on.
	if player_position.distance_to(Vector2(anchor) + Vector2(rotated_size(original_size, turns) - Vector2i.ONE) * 0.5) > MAX_DISTANCE:
		return "too_far"
	var proposed := cells(anchor, rotated_size(original_size, turns))
	var entrance := anchor + rotated_offset(design.entrance, original_size, turns)
	var fence := is_fence(kind)
	var trap := is_trap(kind)
	if not fence and not trap and (not safe_cell(entrance) or not world.is_walkable(entrance) or entrance in proposed):
		return "blocked_entrance"
	var known: Dictionary = frame.get("known_settlements", {})
	var buildings: Dictionary = frame.get("buildings", {})
	var settlement_owner: String = frame.get("settlement_owner", owner)
	var other_centers: Array[Vector2] = []
	for id: String in known:
		if id != settlement_owner:
			other_centers.append_array(territory_centers(known[id]))
	if kind == "settlement_center":
		for other: Vector2 in other_centers:
			if Vector2(anchor).distance_to(other) < TERRITORY * 2.0:
				return "overlap"
		for other in buildings.values():
			if replacing_center and other.get("owner") == settlement_owner:
				continue
			if other.type == kind and Vector2(anchor).distance_to(point(other)) < TERRITORY * 2.0:
				return "overlap"
	var blocked := {}
	var doors := {}
	var trapped := {}
	for other in buildings.values():
		if is_trap(other.type):
			trapped[Vector2i(point(other))] = true
			continue
		for cell in building_cells(other):
			blocked[cell] = true
		if not is_fence(other.type):
			doors[entrance_of(other)] = "fence_in_doorway" if fence else "blocked_entrance"
		elif other.has("fort_ladder"):
			doors[Vector2i(point(other)) + WallLadder.direction(other)] = "fort_ladder_blocked"
	if not fence and not trap and (blocked.has(entrance) or trapped.has(entrance)):
		return "blocked_entrance"
	var before_construction := blocked.duplicate()
	var settlement: Dictionary = frame.get("own_settlement", {})
	var spawn := Vector2(player.get("spawn_x", 0), player.get("spawn_y", 0))
	var deposits: Dictionary = frame.get("deposits", {})
	for cell in proposed:
		if not safe_cell(cell):
			return "out_of_bounds"
		if settlement.is_empty() and kind != "settlement_center" and spawn.distance_squared_to(Vector2(cell)) > TERRITORY * TERRITORY:
			return "territory"
		if within_territory(other_centers, Vector2(cell), TERRITORY):
			return "territory"
		if not world.is_buildable(cell):
			return "terrain"
		if blocked.has(cell) or trapped.has(cell):
			return "overlap_building"
		if doors.has(cell):
			return doors[cell]
		var source: String = world.resource_at(cell)
		if not source.is_empty() and (source not in COVERED_SOURCES or fence or trap):
			var left := int(live_resource.call(cell, source)) if live_resource.is_valid() else int(deposits.get(cell_key(cell), {}).get("left", 1))
			if left > 0:
				return "resource_occupied"
		for group in ["players", "npcs", "bandits", "captives", "refugees"]:
			for actor in frame.get(group, {}).values():
				if Vector2i(point(actor).round()) == cell:
					return "occupied"
		for camp: Dictionary in frame.get("camps", {}).values():
			if camp.has("chest") and Vector2i(camp.chest.round()) == cell:
				return "occupied"
			if camp.has("place") and cell in Places.cells(camp):
				return "place_stands"
		if not trap:
			blocked[cell] = true
	var origin := Vector2i(player_position.round())
	# Whether to leave a passage is up to the player, who can always pull a fence down again.
	if not fence:
		for door: Vector2i in doors:
			if door.distance_squared_to(anchor) <= 36 and open_neighbor(world, door, before_construction) \
					and not open_neighbor(world, door, blocked):
				return "blocked_entrance"
	if fence:
		if fence_neighbors(world, anchor, blocked).is_empty() and fence_corners(world, anchor, blocked).is_empty():
			return "fence_no_side"
	elif trap:
		var reachable := fence_neighbors(world, anchor, blocked).any(func(side: Vector2i) -> bool:
			return open_neighbor(world, side, blocked) and path_to(world, origin, side, blocked))
		if not reachable:
			return "blocked_entrance"
	elif not open_neighbor(world, entrance, blocked) or not path_to(world, origin, entrance, blocked):
		return "blocked_entrance"
	var materials: Dictionary = frame.get("available_materials", frame.get("inventory", {}))
	var cost := discounted(design.cost(), float(frame.get("construction_discount", 0.0)))
	for item in cost:
		if int(materials.get(item, 0)) < int(cost[item]):
			return "cost"
	return ""

static func territory_centers(settlement: Dictionary) -> Array[Vector2]:
	var centers: Array[Vector2] = []
	if not settlement.is_empty():
		centers.append(point(settlement))
		for outpost: Dictionary in settlement.get("outposts", []):
			centers.append(point(outpost))
	return centers

static func within_territory(centers: Array[Vector2], where: Vector2, radius: float) -> bool:
	for center in centers:
		if center.distance_squared_to(where) <= radius * radius:
			return true
	return false

static func fence_path(first: Vector2i, last: Vector2i, horizontal_first: bool) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not safe_cell(first) or not safe_cell(last):
		return path
	var offset := last - first
	if absi(offset.x) + absi(offset.y) >= MAX_FENCE_SECTIONS:
		return path
	var corner := Vector2i(last.x, first.y) if horizontal_first else Vector2i(first.x, last.y)
	var cell := first
	path.append(cell)
	for destination: Vector2i in [corner, last]:
		var step := (destination - cell).sign()
		while cell != destination:
			cell += step
			path.append(cell)
	return path

## A fence drawn over the water keeps only its sections on land. A line that is all water stays whole and is refused.
static func land_path(world: RefCounted, path: Array[Vector2i]) -> Array[Vector2i]:
	var land := path.filter(func(cell: Vector2i) -> bool: return not world.is_water(cell))
	return path if land.is_empty() else land

static func discounted(materials: Dictionary, fraction: float) -> Dictionary:
	if fraction <= 0.0:
		return materials
	var cost := {}
	for item: String in materials:
		if int(materials[item]) > 0:
			cost[item] = maxi(1, int(materials[item]) - floori(float(materials[item]) * fraction))
	return cost

static func fence_cost(kind: String, sections: int, discount := 0.0) -> Dictionary:
	var price := discounted(Economy.BUILDINGS[kind].cost(), discount)
	for item: String in price:
		price[item] *= sections
	return price

static func preview_fence_line(world: RefCounted, frame: Dictionary, actor: String, kind: String,
		path: Array[Vector2i], live_resource: Callable = Callable()) -> String:
	if not is_fence(kind):
		return "denied"
	if path.is_empty():
		return "fence_line_too_long"
	var staged := frame.duplicate(false)
	staged.buildings = frame.get("buildings", {}).duplicate()
	for cell in path:
		var problem := preview(world, staged, actor, kind, cell, live_resource)
		if not problem.is_empty():
			return problem
		staged.buildings[cell] = {"type": kind, "x": cell.x, "y": cell.y}
	var materials: Dictionary = frame.get("available_materials", frame.get("inventory", {}))
	var price := fence_cost(kind, path.size(), float(frame.get("construction_discount", 0.0)))
	for item: String in price:
		if int(materials.get(item, 0)) < int(price[item]):
			return "cost"
	return ""

static func progression_code(frame: Dictionary, design: Resource) -> String:
	if frame.get("center_rebuild_required", false):
		if design.kind != "settlement_center":
			return "rebuild_center_first"
		return "settled" if frame.get("center_rebuild_placed", false) else ""
	var settlement: Dictionary = frame.get("own_settlement", {})
	var settled := not settlement.is_empty()
	if design.kind == "settlement_center" and (settled or int(frame.get("build_counts", {}).get(design.kind, 0)) > 0):
		return "settled"
	if not settled and not design.before_settlement:
		return "found_first"
	var completed: Dictionary = frame.get("completed", {})
	for requirement: String in design.requires:
		if not bool(completed.get(requirement, false)):
			return "prerequisite"
	return ""

static func is_fence(kind: String) -> bool:
	return kind in FENCE_KINDS

## Traps lie on the ground: everybody walks over them.
static func is_trap(kind: String) -> bool:
	return kind in TRAP_KINDS

## Fences and traps have no door, so people work on them from any side.
static func is_open_sided(kind: String) -> bool:
	return is_fence(kind) or is_trap(kind)

static func is_gate(building: Dictionary) -> bool:
	return is_fence(str(building.get("type", ""))) and building.get("gate_axis") in ["x", "z"]

static func gate_open(building: Dictionary) -> bool:
	return is_gate(building) and bool(building.get("gate_open", false))

static func gate_span(building: Dictionary) -> int:
	return WIDE_GATE_SPAN if is_gate(building) and int(building.get("gate_span", 1)) == WIDE_GATE_SPAN else 1

## Only for points inside this building's footprint. Include the piers even when the doors are open.
static func inside_gate_pier(building: Dictionary, at: Vector2) -> bool:
	if gate_span(building) != WIDE_GATE_SPAN:
		return false
	var offset := at - point(building)
	return absf(offset.x if building.gate_axis == "x" else offset.y) > GATE_CLEARANCE

static func gate_along(axis: String) -> Vector2i:
	return Vector2i.RIGHT if axis == "x" else Vector2i.DOWN

static func gate_across(axis: String) -> Vector2i:
	return Vector2i.DOWN if axis == "x" else Vector2i.RIGHT

static func fence_connections(cell: Vector2i, buildings: Dictionary, occupied: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction: Vector2i in World.DIRECTIONS:
		var adjacent: Dictionary = buildings.get(occupied.get(cell + direction, ""), {})
		if not is_fence(str(adjacent.get("type", ""))):
			continue
		if is_gate(adjacent) and str(adjacent.gate_axis) != ("x" if direction.x != 0 else "z"):
			continue
		result.append(direction)
	return result

static func gate_axis(building: Dictionary, buildings: Dictionary, occupied: Dictionary) -> String:
	if gate_span(building) > 1 or building.has("fort_ladder"):
		return ""
	var cell := Vector2i(point(building))
	var neighbors := fence_connections(cell, buildings, occupied)
	if neighbors.size() != 2 or neighbors[0] + neighbors[1] != Vector2i.ZERO:
		return ""
	var axis := "x" if neighbors[0].x != 0 else "z"
	if is_gate(building) and building.gate_axis != axis:
		return ""
	var across := gate_across(axis)
	for direction in neighbors:
		var adjacent_cell := cell + direction
		var adjacent: Dictionary = buildings[occupied[adjacent_cell]]
		if adjacent.get("owner") != building.get("owner") or float(adjacent.get("progress", 0.0)) < 100.0 \
				or is_gate(adjacent) or adjacent.has("upgrade_to") or adjacent.has("fort_ladder"):
			return ""
		var connections := fence_connections(adjacent_cell, buildings, occupied)
		if across in connections or -across in connections:
			return ""
	return axis

static func fence_approaches(world: RefCounted, building: Dictionary, blocked: Dictionary) -> Array[Vector2i]:
	if not is_gate(building):
		return fence_neighbors(world, Vector2i(point(building)), blocked)
	var result: Array[Vector2i] = []
	var across := gate_across(building.gate_axis)
	for tile in building_cells(building):
		for side: Vector2i in [tile - across, tile + across]:
			if safe_cell(side) and not blocked.has(side) and world.is_walkable(side):
				result.append(side)
	return result

static func fence_neighbors(world: RefCounted, anchor: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in World.DIRECTIONS:
		var side := anchor + offset
		if safe_cell(side) and not blocked.has(side) and world.is_walkable(side):
			result.append(side)
	return result

## The outer sides of a corner may be water or lie beyond the wall. Then people work on it from the inner corner.
static func fence_corners(world: RefCounted, anchor: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in CORNERS:
		var spot := anchor + offset
		if safe_cell(spot) and not blocked.has(spot) and world.is_walkable(spot):
			result.append(spot)
	return result

static func path_to(world: RefCounted, origin: Vector2i, goal: Vector2i, blocked: Dictionary) -> bool:
	return origin == goal or not world.find_path(origin, goal, blocked, 500).is_empty()

static func open_neighbor(world: RefCounted, entrance: Vector2i, blocked: Dictionary) -> bool:
	for offset in World.DIRECTIONS:
		var neighbor: Vector2i = entrance + offset
		if safe_cell(neighbor) and world.is_walkable(neighbor) and not blocked.has(neighbor):
			return true
	return false

static func cells(anchor: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(size.y):
		for x in range(size.x):
			result.append(anchor + Vector2i(x, y))
	return result

static func size_of(record: Dictionary) -> Vector2i:
	if gate_span(record) == WIDE_GATE_SPAN:
		return Vector2i(WIDE_GATE_SPAN, 1) if record.gate_axis == "x" else Vector2i(1, WIDE_GATE_SPAN)
	return Vector2i(int(record.get("width", 1)), int(record.get("height", 1)))

static func building_cells(record: Dictionary) -> Array[Vector2i]:
	var anchor := Vector2i(point(record))
	if gate_span(record) == WIDE_GATE_SPAN:
		# The saved gate coordinate is the middle of the opening.
		anchor -= gate_along(record.gate_axis)
	return cells(anchor, size_of(record))

static func turns_of(record: Dictionary) -> int:
	return posmod(int(record.get("turns", 0)), 4)

static func rotated_size(size: Vector2i, turns: int) -> Vector2i:
	return Vector2i(size.y, size.x) if turns % 2 != 0 else size

static func rotated_offset(offset: Vector2i, size: Vector2i, turns: int) -> Vector2i:
	match turns:
		1: return Vector2i(size.y - 1 - offset.y, offset.x)
		2: return size - Vector2i.ONE - offset
		3: return Vector2i(offset.y, size.x - 1 - offset.x)
	return offset

static func building_yaw(turns: int) -> float:
	return -float(turns) * PI * 0.5

static func entrance_of(record: Dictionary) -> Vector2i:
	return Vector2i(point(record)) + Vector2i(int(record.get("entry_dx", 0)), int(record.get("entry_dy", 1)))

static func ledger_position(entrance: Vector2i) -> Vector2:
	return Vector2(entrance) + LEDGER_OFFSET

static func ledger_in_reach(origin: Vector2, entrance: Vector2i) -> bool:
	return origin.distance_squared_to(ledger_position(entrance)) <= LEDGER_REACH * LEDGER_REACH

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.get("x", 0.0)), float(record.get("y", 0.0)))

static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]

static func safe_cell(cell: Vector2i) -> bool:
	return absi(cell.x) <= 20000 and absi(cell.y) <= 20000
