extends RefCounted
## Buildings became twice as large. A saved village grows into the new sizes once, when its world is opened.
## A building spreads over the free land around it. Where neighbours are too close it moves a few cells aside, and
## when even that does not help it takes a middle size or stays as it was. Every way in the village stays open.

const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const World = preload("res://scripts/world_system.gd")
const MARK := "large_buildings"
const BACKUP := ".before-growth"
## How far the middle of a building may go, in cells.
const FARTHEST := 7.0
const MARGIN := 6
const ATTEMPTS := 60
const SEARCH_MSEC := 3000
## The heart of the village comes before a hut when both want the same land.
const IMPORTANCE := {"settlement_center": 8.0, "watchtower": 2.0, "warehouse": 1.5}
const MOVE_COST := 0.03
## A tree is cut down for a wall. These are worth more than the place.
const KEPT_SOURCES := ["stone", "iron_ore", "clay"]
## Standing against a neighbour costs as much as moving this far.
const TOUCHING := 1.5
const FIRST := ["settlement_center", "watchtower"]

var _sim: RefCounted
var _landmarks: Dictionary
var _area: Rect2i
var _walkable := {}

## Returns the buildings that changed.
static func grow(sim: RefCounted) -> Array[String]:
	var changed: Array[String] = []
	if sim.data.get(MARK, false):
		return changed
	sim.data[MARK] = true
	var small := small_ones(sim.data.buildings)
	if small.is_empty():
		return changed
	if FileAccess.file_exists(sim.save_path):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(sim.save_path), ProjectSettings.globalize_path(sim.save_path + BACKUP))
	var growth := new()
	growth._sim = sim
	growth._landmarks = sim._landmark_cells()
	growth._look_around()
	var before := growth._plots(small)
	growth._search(small, before)
	var after := growth._plots(small)
	for id in small:
		if after[id] != before[id]:
			changed.append(id)
	growth._clear_away(changed)
	return changed

## Who grows first decides who has room, so a dense village is laid out in several orders and the best one stays.
func _search(small: Array[String], before: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var best := {}
	var best_score := -INF
	var until := Time.get_ticks_msec() + SEARCH_MSEC
	for attempt in ATTEMPTS:
		if attempt > 0:
			_restore(before)
			if Time.get_ticks_msec() > until:
				break
		var order: Array[String] = small.duplicate()
		if attempt > 0:
			for index in range(order.size() - 1, 0, -1):
				var other := rng.randi_range(0, index)
				var id: String = order[index]
				order[index] = order[other]
				order[other] = id
			if attempt % 4 > 1:
				var shuffled := order.duplicate()
				order.sort_custom(func(a: String, b: String) -> bool: return _rank(a, shuffled) < _rank(b, shuffled))
		# In every other attempt all take the middle size before anyone takes the full one.
		var all_full := _lay_out(order, attempt % 2 == 1)
		var plots := _plots(small)
		var score := _score(before, plots)
		if score > best_score:
			best_score = score
			best = plots
		if all_full:
			break
	_restore(best)

## The most important buildings first, the others in the order of this attempt.
func _rank(id: String, order: Array[String]) -> float:
	return -100.0 * float(IMPORTANCE.get(_sim.data.buildings[id].type, 1.0)) + order.find(id)

func _lay_out(order: Array[String], middle_first: bool) -> bool:
	if middle_first:
		_enlarge(order, true)
	var left := _enlarge(order, false)
	if not left.is_empty() and not middle_first:
		_enlarge(left, true)
	return left.is_empty()

## First everything that has room where it stands, then small steps aside, then longer ones.
func _enlarge(order: Array[String], to_middle: bool) -> Array[String]:
	var waiting: Array[String] = order.duplicate()
	var farthest := 0.0
	while farthest <= FARTHEST and not waiting.is_empty():
		var grew := false
		for id: String in waiting.duplicate():
			var building: Dictionary = _sim.data.buildings[id]
			var now := Placement.size_of(building)
			var size := full_size(building)
			if to_middle:
				size = (now + size) / 2
				if size.x <= now.x or size.y <= now.y:
					waiting.erase(id)
					continue
			if _place(id, size, farthest):
				waiting.erase(id)
				grew = true
		if not grew:
			farthest += 1.0 if farthest < 2.0 else 2.0
	return waiting

func _plots(ids: Array[String]) -> Dictionary:
	var plots := {}
	for id in ids:
		var building: Dictionary = _sim.data.buildings[id]
		var plot := Rect2i(Vector2i(Placement.point(building)), Placement.size_of(building))
		plots[id] = [plot, Placement.entrance_of(building) - plot.position]
	return plots

func _restore(plots: Dictionary) -> void:
	for id: String in plots:
		_lift(id, _sim.data.buildings[id])
	for id: String in plots:
		_settle(id, _sim.data.buildings[id], plots[id][0], plots[id][1])

func _score(before: Dictionary, after: Dictionary) -> float:
	var score := 0.0
	for id: String in after:
		var plot: Rect2i = after[id][0]
		var old: Rect2i = before[id][0]
		var building: Dictionary = _sim.data.buildings[id]
		var full := full_size(building)
		var share := float(mini(plot.size.x, plot.size.y)) / mini(full.x, full.y)
		score += share * float(IMPORTANCE.get(building.type, 1.0))
		score -= MOVE_COST * (Vector2(plot.position) + plot.size * 0.5).distance_to(Vector2(old.position) + old.size * 0.5)
	return score

static func full_size(building: Dictionary) -> Vector2i:
	return Placement.rotated_size(Economy.BUILDINGS[building.type].footprint, Placement.turns_of(building))

static func small_ones(buildings: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if not Economy.BUILDINGS.has(building.type) or Placement.is_open_sided(building.type):
			continue
		var full := full_size(building)
		var now := Placement.size_of(building)
		if full.x > now.x or full.y > now.y:
			found.append(id)
	found.sort_custom(func(a: String, b: String) -> bool:
		var first: bool = buildings[a].type in FIRST
		if first != (buildings[b].type in FIRST):
			return first
		return a.naturalnocasecmp_to(b) < 0)
	return found

## The cell before the door of a building of any size. The door keeps its place in the front wall.
static func entrance_offset(kind: String, size: Vector2i, turns: int) -> Vector2i:
	var design: Resource = Economy.BUILDINGS[kind]
	var full: Vector2i = design.footprint
	var straight := Placement.rotated_size(size, turns)
	var door := Vector2i((design.entrance.x * 2 + 1) * straight.x / (full.x * 2), straight.y)
	return Placement.rotated_offset(door, straight, turns)

func _look_around() -> void:
	var first := true
	for building: Dictionary in _sim.data.buildings.values():
		var plot := Rect2i(Vector2i(Placement.point(building)), Placement.size_of(building))
		_area = plot if first else _area.merge(plot)
		first = false
	_area = _area.grow(MARGIN)
	for x in range(_area.position.x, _area.end.x):
		for y in range(_area.position.y, _area.end.y):
			var cell := Vector2i(x, y)
			if _sim.world.is_walkable(cell) and not _landmarks.has(cell):
				_walkable[cell] = true

## Everyone may walk here. An owner opens gates, so they do not part a village.
func _is_open(cell: Vector2i, closed_gates := false) -> bool:
	if not _walkable.has(cell):
		return false
	var building: Dictionary = _sim.data.buildings.get(_sim.footprint.get(cell, ""), {})
	return building.is_empty() or Placement.is_trap(building.type) or (Placement.is_gate(building) and not closed_gates)

func _flood(from: Vector2i, closed: Dictionary, closed_gates := false) -> Dictionary:
	var reached := {}
	if closed.has(from) or not _is_open(from, closed_gates):
		return reached
	reached[from] = true
	var queue: Array[Vector2i] = [from]
	var next := 0
	while next < queue.size():
		for side: Vector2i in World.DIRECTIONS:
			var cell := queue[next] + side
			if not reached.has(cell) and not closed.has(cell) and _is_open(cell, closed_gates):
				reached[cell] = true
				queue.append(cell)
		next += 1
	return reached

func _place(id: String, size: Vector2i, farthest: float) -> bool:
	var building: Dictionary = _sim.data.buildings[id]
	var old := Rect2i(Vector2i(Placement.point(building)), Placement.size_of(building))
	var turns := Placement.turns_of(building)
	var door_offset := entrance_offset(building.type, size, turns)
	var doors := {}
	for other: String in _sim.data.buildings:
		if other != id and not Placement.is_open_sided(_sim.data.buildings[other].type):
			doors[Placement.entrance_of(_sim.data.buildings[other])] = true
	var middle := Vector2(old.position) + Vector2(old.size) * 0.5
	var spots := []
	var reach := ceili(farthest) + maxi(size.x, size.y)
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var plot := Rect2i(old.position + Vector2i(x, y), size)
			var away := middle.distance_to(Vector2(plot.position) + Vector2(size) * 0.5)
			var stays := plot.encloses(old)
			if (not stays and away > farthest) or not _is_free(plot, plot.position + door_offset, id, doors) \
					or (not stays and _crosses_fence(middle, Vector2(plot.position) + Vector2(size) * 0.5)):
				continue
			spots.append([away + (0.0 if stays else 1.0) + (TOUCHING if _touches(plot, id) else 0.0), plot])
	if spots.is_empty():
		return false
	spots.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1].position < b[1].position)
	_lift(id, building)
	var door := Placement.entrance_of(building)
	var within := _flood(door, {}, true)
	var before := _flood(door, {})
	for spot: Array in spots:
		var plot: Rect2i = spot[1]
		if _keeps_ways(plot, plot.position + door_offset, before, within):
			_settle(id, building, plot, door_offset)
			return true
	_settle(id, building, old, door - old.position)
	return false

func _is_free(plot: Rect2i, door: Vector2i, id: String, doors: Dictionary) -> bool:
	if _sim.footprint.get(door, id) != id or doors.has(door) or not _walkable.has(door):
		return false
	for cell in Placement.cells(plot.position, plot.size):
		var holder: String = _sim.footprint.get(cell, "")
		if holder == id:
			continue
		if not holder.is_empty() or doors.has(cell) or _landmarks.has(cell) or not _sim.world.is_buildable(cell):
			return false
		var source: String = _sim.world.resource_at(cell)
		if source in KEPT_SOURCES and _sim.resource_left(cell, source) > 0:
			return false
	return true

## A building does not move over to the other side of a palisade, even one with a gap.
func _crosses_fence(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) * 4.0)
	for step in range(1, steps):
		# Plots are measured from their corners and cells from their middles.
		var cell := Vector2i(from.lerp(to, float(step) / steps).floor())
		if Placement.is_fence(_sim.data.buildings.get(_sim.footprint.get(cell, ""), {}).get("type", "")):
			return true
	return false

func _touches(plot: Rect2i, id: String) -> bool:
	for cell in Placement.cells(plot.position - Vector2i.ONE, plot.size + Vector2i.ONE * 2):
		var other: String = _sim.footprint.get(cell, id)
		if other != id and not Placement.is_trap(_sim.data.buildings[other].type):
			return true
	return false

## Whoever could walk to a place before can still do it, unless the walls stand there now. The old place is free by now.
func _keeps_ways(plot: Rect2i, door: Vector2i, before: Dictionary, within: Dictionary) -> bool:
	# Nobody finds the house on the other side of the palisade.
	if not within.is_empty() and not within.has(door):
		return false
	var closed := {}
	for cell in Placement.cells(plot.position, plot.size):
		closed[cell] = true
	var after := _flood(door, closed)
	if after.size() < 2:
		return false
	for cell: Vector2i in before:
		if not after.has(cell) and not closed.has(cell):
			return false
	return true

func _lift(id: String, building: Dictionary) -> void:
	for cell in Placement.building_cells(building):
		if _sim.footprint.get(cell) == id:
			_sim.footprint.erase(cell)

func _settle(id: String, building: Dictionary, plot: Rect2i, door: Vector2i) -> void:
	var old := Placement.point(building)
	building.x = plot.position.x
	building.y = plot.position.y
	building.width = plot.size.x
	building.height = plot.size.y
	building.entry_dx = door.x
	building.entry_dy = door.y
	for cell in Placement.building_cells(building):
		_sim.footprint[cell] = id
	if building.type != "settlement_center" or old == Vector2(plot.position):
		return
	# The settlement remembers its town halls by their places.
	for settlement: Dictionary in _sim.data.settlements.values():
		for anchor: Dictionary in [settlement] + settlement.get("outposts", []):
			if settlement.owner == building.owner and Placement.point(anchor) == old:
				anchor.x = plot.position.x
				anchor.y = plot.position.y

## Takes the trees off the new plots and leads everybody and everything out of the walls.
func _clear_away(changed: Array[String]) -> void:
	for id in changed:
		var building: Dictionary = _sim.data.buildings[id]
		var door := Placement.entrance_of(building)
		for cell in Placement.building_cells(building):
			var source: String = _sim.world.resource_at(cell)
			if not source.is_empty():
				_sim.data.deposits[Placement.cell_key(cell)] = {"x": cell.x, "y": cell.y, "kind": source, "left": 0, "regrow_at": _sim.clock}
		if float(building.progress) < 100.0:
			continue
		for group: String in ["players", "npcs", "bandits", "animals", "captives", "refugees", "drops", "death_packs"]:
			for thing: Dictionary in _sim.data.get(group, {}).values():
				if _sim.footprint.get(Vector2i(Placement.point(thing).round()), "") == id:
					thing.x = door.x
					thing.y = door.y
	_sim.yards.touch()
	_sim._route_footprint_dirty = true
