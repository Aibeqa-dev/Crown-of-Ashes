extends RefCounted

## Rebuilt for each combat step. A place at the front belongs to a single fighter.
## These are preferences, never terrain blockers: even a narrow bridge stays usable.
var _standing := {}
var _reserved := {}
var _pursuers := {}
var _approaches := {}
var _checked_at := -INF
var _buildings := 0

func begin(sim: RefCounted, ids: Array) -> void:
	_standing.clear()
	_reserved.clear()
	_pursuers.clear()
	_approaches.clear()
	for id: String in ids:
		# A ballista bolt may have landed since the turn list was collected.
		var actor: Dictionary = sim.data.bandits.get(id, {})
		if actor.is_empty():
			continue
		var cell := Vector2i(Vector2(float(actor.x), float(actor.y)).round())
		if not _standing.has(cell):
			_standing[cell] = id

func occupied(cell: Vector2i, id: String) -> bool:
	return _standing.get(cell, id) != id or _reserved.get(cell, id) != id

func reserve(cell: Vector2i, id: String) -> void:
	if not _reserved.has(cell):
		_reserved[cell] = id

func engage(target: String) -> void:
	_pursuers[target] = int(_pursuers.get(target, 0)) + 1

## Prefer an unopposed defender at a similar distance. A taunt still draws attention.
func priority(target: String, distance_squared: float) -> float:
	return distance_squared * (1.0 + 0.65 * int(_pursuers.get(target, 0)))

## Many attackers consider the same defender. Test terrain and melee reach once
## per position and simulation tick. A breach can open a cell during that tick.
func _approach_cells(sim: RefCounted, aim: Vector2) -> Array[Vector2i]:
	if _checked_at != sim.clock or _buildings != sim.data.buildings.size():
		_approaches.clear()
		_checked_at = sim.clock
		_buildings = sim.data.buildings.size()
	if _approaches.has(aim):
		return _approaches[aim]
	var around := Vector2i(aim.round())
	var cells: Array[Vector2i] = []
	var blocked: Dictionary = sim.navigation_blockers()
	for x in range(-1, 2):
		for y in range(-1, 2):
			var cell := around + Vector2i(x, y)
			if cell == around or blocked.has(cell) or not sim.can_cross(Vector2(cell)):
				continue
			if sim.in_melee_range(Vector2(cell), aim, aim - Vector2(cell)):
				cells.append(cell)
	_approaches[aim] = cells
	return cells

## A new reservation can change the best flank between two turns.
func flanks(sim: RefCounted, id: String, origin: Vector2i, aim: Vector2) -> Array[Vector2i]:
	var places: Array[Vector2i] = []
	for cell in _approach_cells(sim, aim):
		if cell != origin and not occupied(cell, id):
			places.append(cell)
	if places.size() < 2:
		return places
	var scores := {}
	for cell in places:
		var score := Vector2(cell).distance_to(Vector2(origin))
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if occupied(cell + offset, id):
				score += 1.5
		scores[cell] = score
	places.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return scores[a] < scores[b])
	return places

## A short open approach rarely needs a full graph search. Try both orders of
## cardinal steps, leaving obstacles, water and ice to the usual pathfinder.
static func clear_lane(sim: RefCounted, origin: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	if not sim.can_move(Vector2(origin)):
		return []
	var delta := goal - origin
	var across := Vector2i(signi(delta.x), 0)
	var along := Vector2i(0, signi(delta.y))
	var blocked: Dictionary = sim.navigation_blockers()
	var path: Array[Vector2i] = []
	for horizontal in [true, false]:
		var cell := origin
		path.clear()
		while cell != goal:
			var step_x: bool = cell.x != goal.x and (horizontal or cell.y == goal.y)
			var before := cell
			cell += across if step_x else along
			if sim.world.is_deck_edge(before, cell) or blocked.has(cell) or not sim.can_move(Vector2(cell)) or sim.is_obstacle(cell):
				break
			path.append(cell)
			if cell == goal:
				return path
		if delta.x == 0 or delta.y == 0:
			break
	return []

## The pathfinder often turns on the last tile. In a crowd, take the same
## turn at the start of the straight if the whole adjacent lane is clear.
func take_flank(sim: RefCounted, id: String, origin: Vector2i, path: Array) -> void:
	if path.size() < 2 or not (occupied(origin, id) or occupied(path[0], id)):
		return
	var ahead: Vector2i = path[0] - origin
	var corner := 1
	while corner < path.size() and path[corner] - path[corner - 1] == ahead:
		corner += 1
	if corner == path.size():
		return
	var side: Vector2i = path[corner] - path[corner - 1]
	for step in corner:
		var next := origin + side + ahead * step
		if occupied(next, id) or sim.navigation_blockers().has(next) or not sim.can_move(Vector2(next)) or sim.is_obstacle(next):
			return
	for step in corner:
		path[step] = origin + side + ahead * step
