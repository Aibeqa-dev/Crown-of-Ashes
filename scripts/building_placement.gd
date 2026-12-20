extends RefCounted

const Economy = preload("res://scripts/economy_catalog.gd")
const World = preload("res://scripts/world_system.gd")
const TERRITORY := 8.0
const MAX_DISTANCE := 12.0
const MAX_BUILDINGS := 64
const FENCE_KINDS := ["wood_fence", "stone_fence"]
const GATE_COSTS := {"wood_fence": {"wood": 4, "rope": 1}, "stone_fence": {"stone": 4, "wood": 2}}

static func preview(world: RefCounted, frame: Dictionary, owner: String, kind: String,
		anchor: Vector2i, live_resource: Callable = Callable(), turns: int = 0) -> String:
	var design: Resource = Economy.BUILDINGS.get(kind)
	var player: Dictionary = frame.get("players", {}).get(owner, {})
	if design == null or player.is_empty() or design.function_id == "fence_upgrade":
		return "denied"
	var locked := progression_code(frame, design)
	if not locked.is_empty():
		return locked
	var settlement: Dictionary = frame.get("own_settlement", {})
	var counts: Dictionary = frame.get("build_counts", {})
	var total := 0
	for count in counts.values():
		total += int(count)
	if total >= MAX_BUILDINGS or (int(design.limit) > 0 and int(counts.get(kind, 0)) >= int(design.limit)):
		return "limit"
	var player_position := point(player)
	if player_position.distance_to(Vector2(anchor)) > MAX_DISTANCE:
		return "too_far"
	var original_size: Vector2i = design.footprint
	var proposed := cells(anchor, rotated_size(original_size, turns))
	var entrance := anchor + rotated_offset(design.entrance, original_size, turns)
	var fence := is_fence(kind)
	if not fence and (not safe_cell(entrance) or not world.is_walkable(entrance) or entrance in proposed):
		return "blocked_entrance"
	var known: Dictionary = frame.get("known_settlements", {})
	var buildings: Dictionary = frame.get("buildings", {})
	if kind == "settlement_center":
		for other in known.values():
			if Vector2(anchor).distance_to(point(other)) < TERRITORY * 2.0:
				return "overlap"
		for other in buildings.values():
			if other.type == kind and Vector2(anchor).distance_to(point(other)) < TERRITORY * 2.0:
				return "overlap"
	var blocked := {}
	var doors := {}
	for other in buildings.values():
		for cell in cells(Vector2i(point(other)), size_of(other)):
			blocked[cell] = true
		if not is_fence(other.type):
			doors[entrance_of(other)] = true
	if not fence and blocked.has(entrance):
		return "blocked_entrance"
	var before_construction := blocked.duplicate()
	var center := point(settlement) if not settlement.is_empty() else Vector2(player.get("spawn_x", 0), player.get("spawn_y", 0))
	var deposits: Dictionary = frame.get("deposits", {})
	for cell in proposed:
		if not safe_cell(cell):
			return "out_of_bounds"
		if kind != "settlement_center" and center.distance_to(Vector2(cell)) > TERRITORY:
			return "territory"
		for other_id in known:
			if other_id != owner and point(known[other_id]).distance_to(Vector2(cell)) <= TERRITORY:
				return "territory"
		if not world.is_buildable(cell):
			return "terrain"
		if blocked.has(cell):
			return "overlap_building"
		if doors.has(cell):
			return "blocked_entrance"
		var source: String = world.resource_at(cell)
		if not source.is_empty():
			var left := int(live_resource.call(cell, source)) if live_resource.is_valid() else int(deposits.get(cell_key(cell), {}).get("left", 1))
			if left > 0:
				return "resource_occupied"
		for group in ["players", "npcs", "bandits", "captives"]:
			for actor in frame.get(group, {}).values():
				if Vector2i(point(actor).round()) == cell:
					return "occupied"
		blocked[cell] = true
	var origin := Vector2i(player_position.round())
	for door: Vector2i in doors:
		if door.distance_squared_to(anchor) <= 36 and open_neighbor(world, door, before_construction):
			if not open_neighbor(world, door, blocked):
				return "blocked_entrance"
			if fence and path_to(world, origin, door, before_construction) and not path_to(world, origin, door, blocked):
				return "blocked_entrance"
	if fence:
		var reachable := fence_neighbors(world, anchor, blocked).any(func(side: Vector2i) -> bool:
			return open_neighbor(world, side, blocked) and path_to(world, origin, side, blocked))
		if not reachable:
			return "blocked_entrance"
	elif not open_neighbor(world, entrance, blocked) or not path_to(world, origin, entrance, blocked):
		return "blocked_entrance"
	var materials: Dictionary = frame.get("available_materials", frame.get("inventory", {}))
	var cost: Dictionary = design.cost()
	for item in cost:
		if int(materials.get(item, 0)) < int(cost[item]):
			return "cost"
	return ""

static func progression_code(frame: Dictionary, design: Resource) -> String:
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

static func is_gate(building: Dictionary) -> bool:
	return is_fence(str(building.get("type", ""))) and building.get("gate_axis") in ["x", "z"]

static func gate_open(building: Dictionary) -> bool:
	return is_gate(building) and bool(building.get("gate_open", false))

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
	var cell := Vector2i(point(building))
	var neighbors := fence_connections(cell, buildings, occupied)
	if neighbors.size() != 2 or neighbors[0] + neighbors[1] != Vector2i.ZERO:
		return ""
	for direction in neighbors:
		var adjacent: Dictionary = buildings[occupied[cell + direction]]
		if adjacent.get("owner") != building.get("owner") or float(adjacent.get("progress", 0.0)) < 100.0:
			return ""
	return "x" if neighbors[0].x != 0 else "z"

static func fence_neighbors(world: RefCounted, anchor: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in World.DIRECTIONS:
		var side := anchor + offset
		if safe_cell(side) and not blocked.has(side) and world.is_walkable(side):
			result.append(side)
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
	return Vector2i(int(record.get("width", 1)), int(record.get("height", 1)))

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

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.get("x", 0.0)), float(record.get("y", 0.0)))

static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]

static func safe_cell(cell: Vector2i) -> bool:
	return absi(cell.x) <= 20000 and absi(cell.y) <= 20000
