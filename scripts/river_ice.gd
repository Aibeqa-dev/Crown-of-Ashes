extends RefCounted
## Ice on rivers and lakes. It bears people in winter, cracks under a crowd, breaks and freezes over again.
## Whether the water is frozen follows from the calendar. Only the cracks and holes are sent, and nothing is saved.

const World = preload("res://scripts/world_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")

## Ice this thick, from 0 to 1, bears people.
const BEARS := 0.6
## Weight within this distance of a person that starts to crack the ice, and the time it then takes to break.
const CROWD := 4.0
const CROWD_RADIUS := 1.5
const BREAK_SECONDS := 2.6
const LEADER_WEIGHT := 2.0
## Damage of a cell from 0 to 1. A broken one takes its badly cracked neighbors along.
const BROKEN := 1.0
const FRAGILE := 0.7
const WARNING := 0.25
const COLLAPSE_RADIUS := 2.5
const HEAL_SECONDS := 45.0
const REFREEZE_SECONDS := 40.0
const TICK := 0.125
const CREAK_PAUSE := 0.7

const PLUNGE_DAMAGE := 10.0
const PLUNGE_STAMINA := 35.0
const PLUNGE_WARMTH := 20.0
## A hero needs this long to come up, and moves this slowly until then.
const PLUNGE_SECONDS := 1.2
const PLUNGE_PACE := 0.3
## Raiders in armor flounder, then paddle to the nearest edge while the water drains them.
const FLOUNDER_SECONDS := 2.5
const PADDLE_SPEED := 0.9
const DROWNING := 2.0
const SHORE_SEARCH := 1200

var firm := false
## Damage of the cells that are not whole.
var cells: Dictionary[Vector2i, float] = {}

var _world: World
var _refreeze: Dictionary[Vector2i, float] = {}
var _elapsed := 0.0
var _creak_at := -INF

func setup(world: World) -> void:
	_world = world
	firm = false
	_clear()

func _clear() -> void:
	cells.clear()
	_refreeze.clear()
	_elapsed = 0.0
	_creak_at = -INF

## Returns true at the moment when the ice stops bearing people.
func select(calendar: float) -> bool:
	var before := firm
	firm = Calendar.ice(calendar) >= BEARS
	if not firm and not cells.is_empty():
		_clear()
	return before and not firm

## The client takes the damage from the server. Returns the cells that have just broken.
func adopt(calendar: float, damage: Dictionary) -> Array[Vector2i]:
	select(calendar)
	var broken: Array[Vector2i] = []
	for cell: Vector2i in damage:
		if float(damage[cell]) >= BROKEN and float(cells.get(cell, 0.0)) < BROKEN:
			broken.append(cell)
	cells.assign(damage)
	return broken

## Water under ice, whole or not.
func is_frozen(cell: Vector2i) -> bool:
	return firm and _world.is_swimmable(cell)

func is_solid(cell: Vector2i) -> bool:
	return is_frozen(cell) and float(cells.get(cell, 0.0)) < BROKEN

## Raiders choose their way over ice without deep cracks.
func is_trusted(cell: Vector2i) -> bool:
	return is_frozen(cell) and float(cells.get(cell, 0.0)) < WARNING

## Water without ice, deep or shallow.
func is_wet(cell: Vector2i) -> bool:
	return _world.is_swimmable(cell) and not is_solid(cell)

## Water deep enough to swim in.
func is_open_water(cell: Vector2i) -> bool:
	return is_wet(cell) and not _world.is_puddle(cell)

## Water that people walk through: a puddle or a ford.
func is_open_puddle(cell: Vector2i) -> bool:
	return (is_wet(cell) and _world.is_puddle(cell)) or (not firm and _world.is_ford(cell))

## The same for a hero, who may be under a bridge. There the ice stays whole.
func is_open_water_at(cell: Vector2i, below: bool) -> bool:
	return (not firm and not _world.is_puddle(cell)) if below else is_open_water(cell)

func is_open_puddle_at(cell: Vector2i, below: bool) -> bool:
	return (not firm and _world.is_puddle(cell)) if below else is_open_puddle(cell)

## A flood breaks the ice from below. Returns the cells that were whole until now.
func burst(flooded: Array[Vector2i], now: float) -> Array[Vector2i]:
	var broken: Array[Vector2i] = []
	for cell in flooded:
		if is_solid(cell):
			cells[cell] = BROKEN
			_refreeze[cell] = now + REFREEZE_SECONDS
			broken.append(cell)
	return broken

## Cracks the ice under the crowd. `people` holds a place and a weight for everyone who may stand on it.
## Returns the cells that broke and the place of the loudest crack.
func advance(people: Array[Vector3], now: float, delta: float) -> Dictionary:
	_elapsed += delta
	if not firm or _elapsed < TICK:
		return {}
	var step := _elapsed
	_elapsed = 0.0
	var crowd: Array[Vector3] = people.filter(func(person: Vector3) -> bool: return is_solid(_cell(person)))
	var loads: Dictionary[Vector2i, float] = {}
	for person in crowd:
		var weight := 0.0
		for other in crowd:
			if Vector2(person.x, person.y).distance_to(Vector2(other.x, other.y)) <= CROWD_RADIUS:
				weight += other.z
		if weight < CROWD:
			continue
		for cell in _around(Vector2(person.x, person.y), CROWD_RADIUS):
			loads[cell] = maxf(weight, loads.get(cell, 0.0))
	var result := {}
	var worst := WARNING
	for cell in loads:
		cells[cell] = minf(BROKEN - 0.001, float(cells.get(cell, 0.0))) + step * loads[cell] / CROWD / BREAK_SECONDS
		if cells[cell] >= worst and now >= _creak_at:
			worst = cells[cell]
			result.creak = Vector2(cell)
	if result.has("creak"):
		_creak_at = now + CREAK_PAUSE
	var broken: Array[Vector2i] = []
	for cell in loads:
		if cells[cell] < BROKEN:
			continue
		for near in _around(Vector2(cell), COLLAPSE_RADIUS):
			if near not in broken and float(cells.get(near, 0.0)) >= FRAGILE:
				broken.append(near)
	for cell in broken:
		cells[cell] = BROKEN
		_refreeze[cell] = now + REFREEZE_SECONDS
	if not broken.is_empty():
		result.broken = broken
	_heal(people, loads, now, step)
	return result

func _heal(people: Array[Vector3], loads: Dictionary[Vector2i, float], now: float, step: float) -> void:
	for cell: Vector2i in cells.keys():
		if cells[cell] >= BROKEN:
			# A hole does not close over a person.
			if now >= _refreeze[cell] and not people.any(func(person: Vector3) -> bool: return _cell(person) == cell):
				cells[cell] = FRAGILE - 0.05
				_refreeze.erase(cell)
		elif not loads.has(cell):
			cells[cell] -= step / HEAL_SECONDS
			if cells[cell] <= 0.0:
				cells.erase(cell)

## Frozen cells near a point, without the holes. A puddle freezes to the bottom, so its ice does not break.
func _around(center: Vector2, radius: float) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var middle := Vector2i(center.round())
	var reach := ceili(radius)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var cell := middle + Vector2i(x, y)
			if Vector2(cell).distance_to(center) <= radius and is_frozen(cell) and not _refreeze.has(cell) and not _world.is_puddle(cell):
				found.append(cell)
	return found

## Shortest way through the water to a place where a person can stand. Empty if there is none near.
func way_out(from: Vector2i, stands: Callable) -> Array[Vector2i]:
	var previous := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size() and head < SHORE_SEARCH:
		var cell := queue[head]
		head += 1
		if cell != from and stands.call(cell):
			var path: Array[Vector2i] = []
			while cell != from:
				path.append(cell)
				cell = previous[cell]
			path.reverse()
			return path
		for side in World.DIRECTIONS:
			var next := cell + side
			if not previous.has(next) and (is_wet(next) or stands.call(next)):
				previous[next] = cell
				queue.append(next)
	return []

## The damage near a player, in coarse steps so that snapshots stay small.
func visible(center: Vector2, reach: float) -> Dictionary:
	var shown := {}
	for cell in cells:
		if Vector2(cell).distance_squared_to(center) <= reach * reach:
			shown[cell] = BROKEN if cells[cell] >= BROKEN else minf(0.95, snappedf(cells[cell], 0.05))
	return shown

static func _cell(person: Vector3) -> Vector2i:
	return Vector2i(roundi(person.x), roundi(person.y))
