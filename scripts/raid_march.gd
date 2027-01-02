extends RefCounted
## Where a raid comes from and how it gets to the village.
## The raiders gather where nobody of the village can see them and run in from there.
## One search from the village serves the whole group: every cell knows how many steps are left,
## so nobody needs a long search of his own.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
## The least distance from the center of the village and the size of the searched square.
const NEAREST := 26.0
const REACH := 56
## A view reaches a little farther than its border, because people walk while the raiders gather.
const SIGHT_MARGIN := 3
## The search goes on for so many steps after the first hidden cell, so that raids come from different sides.
const VARIETY := 14
## Raiders run up to here. Closer to the center each one looks for a way of his own.
const RUN_END := 10.0
const SPEED := 3.2
const RETRY := 5.0
## Raiders like to come over a river. Its bridge or ford lies this near to the village,
## and behind it there is room for so many of them.
const CROSSING_REACH := 34.0
const BEHIND_ROOM := 50
const CROSSING_CHANCE := 0.8
## The group that comes over a river gathers so far behind it at most.
const GATHER_REACH := 36.0
const FAR_REACH := 74
const LEAD := 1 << 20

var _raid_id := ""
var _steps := {}
var _root := Vector2i.ZERO
var _strides := {}
var _search_at := 0.0
# What the searches of one group have found, for the next groups of the same raid. Nothing moves between them.
var _floods := {}
var _keeps_floods := false
# Half the side of the searched square. A group behind a river may gather farther out.
var _reach := REACH

## Places for a group, side by side, or nothing. When the whole neighborhood is in view,
## the group appears as far from everybody as it can.
func gather(raids: RefCounted, sim: RefCounted, raid_id: String, center: Dictionary, entrance: Vector2i, count: int,
		breaches: Dictionary, way := {}, direction := Vector2i.ZERO, reserved := {}) -> Array[Vector2i]:
	_reach = REACH
	if direction == Vector2i.ZERO and not way.is_empty():
		var beyond := _gather_beyond(raids, sim, raid_id, center, entrance, count, breaches, way)
		if not beyond.is_empty():
			return beyond
		# Nobody can hide there any more, so this raid has no crossing.
		way.clear()
		_reach = REACH
	var anchor := Vector2i(raids.point(center).round())
	var viewers := watchers(sim)
	var taken := _occupied(raids, sim)
	var villages := _villages(sim, anchor)
	var spare: Array[Vector2i] = []
	var spare_steps := {}
	for attempt: Array in _attempts(sim, breaches):
		if attempt[1].is_empty() and not raids.open_cell(sim, entrance):
			continue
		var hidden: Array[Vector2i] = []
		var outside: Array[Vector2i] = []
		var steps := _spread(raids, sim, anchor, entrance, attempt[1], attempt[0], func(cell: Vector2i) -> bool:
			if not in_sector(cell - anchor, direction) or taken.has(cell) or reserved.has(cell) or sim.is_obstacle(cell) or not raids.dry_cell(sim, cell) \
					or Placement.within_territory(villages, Vector2(cell), sim.TERRITORY):
				return false
			outside.append(cell)
			if Vector2(cell).distance_to(Vector2(anchor)) < NEAREST or Fog.is_in_sight(cell, viewers):
				return false
			hidden.append(cell)
			return hidden.size() >= count)
		if hidden.size() >= count:
			_remember(raid_id, entrance, steps)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([sim.data.seed, raid_id])
			return _around(hidden, hidden[rng.randi_range(0, hidden.size() - 1)], count)
		if spare.is_empty() and outside.size() >= count:
			spare = outside
			spare_steps = steps
	if spare.is_empty():
		return []
	_remember(raid_id, entrance, spare_steps)
	var best := spare[0]
	var room := -INF
	for cell in spare:
		var nearest := INF
		for disc in viewers:
			nearest = minf(nearest, Vector2(cell).distance_to(Vector2(disc.x, disc.y)) - disc.z)
		if viewers.is_empty():
			nearest = Vector2(cell).distance_to(Vector2(anchor))
		if nearest > room:
			room = nearest
			best = cell
	return _around(spare, best, count)

static func in_sector(offset: Vector2i, direction: Vector2i) -> bool:
	if direction == Vector2i.ZERO:
		return true
	var across := absi(offset.y * direction.x - offset.x * direction.y)
	return offset.x * direction.x + offset.y * direction.y > across

static func direction_of(offset: Vector2i) -> Vector2i:
	if absi(offset.x) >= absi(offset.y):
		return Vector2i(signi(offset.x), 0)
	return Vector2i(0, signi(offset.y))

## The bridge or the ford that the next raid takes, with the place on its far bank, or nothing.
## The host tells it to everybody some time before the raid, so that the heroes can get ready there.
func foresee(raids: RefCounted, sim: RefCounted, raid_id: String, center: Dictionary, altar: String) -> Dictionary:
	var anchor: Vector2 = raids.point(center)
	var near: Array[String] = []
	for id: String in sim.river.plan:
		var site: Dictionary = sim.river.plan[id]
		if site.kind != RiverSites.DAM and Vector2(site.near + site.far).distance_to(anchor * 2.0) <= CROSSING_REACH * 2.0 and raids.dry_cell(sim, site.cells[0]):
			near.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([sim.data.seed, raid_id, "way"])
	if near.is_empty() or rng.randf() > CROSSING_CHANCE:
		return {}
	near.sort()
	_reach = REACH
	var missing := {}
	for id in near:
		missing[sim.river.plan[id].near] = true
		missing[sim.river.plan[id].far] = true
	var steps := _spread(raids, sim, Vector2i(anchor.round()), sim.entrance_of(center), raids.siege_blockers(sim, center.owner, anchor, altar), true, func(cell: Vector2i) -> bool:
		missing.erase(cell)
		return missing.is_empty())
	while not near.is_empty():
		var site: Dictionary = sim.river.plan[near.pop_at(rng.randi_range(0, near.size() - 1))]
		var ways := Vector2i(int(steps.get(site.near, -1)), int(steps.get(site.far, -1)))
		if ways.x < 0 and ways.y < 0:
			continue
		var outer: Vector2i = site.near if ways.y >= 0 and (ways.x < 0 or ways.x > ways.y) else site.far
		var way := {"id": RiverSites.id_of(site.kind, Vector2i(site.x, site.y)), "kind": site.kind, "x": outer.x, "y": outer.y}
		var room := 0
		for cell: Vector2i in _land_behind(raids, sim, way):
			room += int(Vector2(cell).distance_to(anchor) >= NEAREST)
		if room >= BEHIND_ROOM:
			return way
	return {}

## The land on the far side of a crossing: every cell with its steps to the bank.
static func _land_behind(raids: RefCounted, sim: RefCounted, way: Dictionary) -> Dictionary:
	var site: Dictionary = sim.river.plan[way.id]
	var bank := Vector2i(int(way.x), int(way.y))
	var out: Vector2i = bank - (site.near if bank == site.far else site.far)
	var steps := {bank: 0}
	var queue: Array[Vector2i] = [bank]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for side: Vector2i in World.DIRECTIONS:
			var next := cell + side
			var off := next - bank
			if steps.has(next) or off.x * out.x + off.y * out.y < 0 or Vector2(off).length() > GATHER_REACH \
					or not raids.dry_cell(sim, next) or sim.world.is_water(next) or sim.is_obstacle(next):
				continue
			steps[next] = steps[cell] + 1
			queue.append(next)
	return steps

## Whoever is behind the crossing of this raid goes to it first, although there may be a shorter way to the village.
## Such cells count their steps from LEAD on. Without the crossing everybody goes the common way.
func _lead_over(raids: RefCounted, sim: RefCounted, way: Dictionary, steps: Dictionary) -> void:
	var site: Dictionary = sim.river.plan.get(way.get("id", ""), {})
	if site.is_empty() or not raids.dry_cell(sim, site.cells[0]):
		return
	var bank := Vector2i(int(way.x), int(way.y))
	var inner: Vector2i = site.near if bank == site.far else site.far
	if not steps.has(inner):
		return
	var land := _land_behind(raids, sim, way)
	var across := Vector2i(absi(site.along.y), absi(site.along.x))
	var queue: Array[Vector2i] = []
	for lane: Vector2i in [inner, inner + across, inner - across]:
		if steps.has(lane) and int(steps[lane]) < LEAD:
			queue.append(lane)
	var lead := {}
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for side: Vector2i in World.DIRECTIONS:
			var next := cell + side
			if not lead.has(next) and (next in site.cells or land.has(next)) and raids.dry_cell(sim, next) and not sim.world.is_deck_edge(cell, next):
				lead[next] = int(lead.get(cell, LEAD)) + 1
				queue.append(next)
	steps.merge(lead, true)

## Places behind the crossing that the lookouts have named. The group keeps them even when somebody has broken the bridge
## since then: it comes from the same side and has to go around.
func _gather_beyond(raids: RefCounted, sim: RefCounted, raid_id: String, center: Dictionary, entrance: Vector2i, count: int, breaches: Dictionary, way: Dictionary) -> Array[Vector2i]:
	var site: Dictionary = sim.river.plan.get(way.id, {})
	if site.is_empty():
		return []
	var anchor := Vector2i(raids.point(center).round())
	var viewers := watchers(sim)
	var taken := _occupied(raids, sim)
	var villages := _villages(sim, anchor)
	var land := _land_behind(raids, sim, way)
	var fits := func(cell: Vector2i) -> bool:
		return not taken.has(cell) and Vector2(cell).distance_to(Vector2(anchor)) >= NEAREST and not Fog.is_in_sight(cell, viewers) \
			and not Placement.within_territory(villages, Vector2(cell), sim.TERRITORY)
	_reach = FAR_REACH
	var bank := Vector2i(int(way.x), int(way.y))
	var open: bool = raids.dry_cell(sim, site.cells[0])
	var inner: Vector2i = site.near if bank == site.far else site.far
	for attempt in _attempts(sim, breaches).slice(1):
		if attempt[1].is_empty() and not raids.open_cell(sim, entrance):
			continue
		var hidden: Array[Vector2i] = []
		var steps := _spread(raids, sim, anchor, entrance, attempt[1], attempt[0], func(cell: Vector2i) -> bool:
			if open:
				return cell == inner
			if land.has(cell) and fits.call(cell):
				hidden.append(cell)
			return hidden.size() >= count * 2)
		if open and steps.has(inner):
			_lead_over(raids, sim, way, steps)
			hidden.assign(land.keys().filter(fits))
		if hidden.size() < count:
			continue
		_remember(raid_id, entrance, steps)
		# As near to the crossing as nobody sees them.
		var rally := hidden[0]
		for cell in hidden:
			if land[cell] < land[rally]:
				rally = cell
		return _around(hidden, rally, count)
	return []

## Everything the players and the residents can see, with a margin.
static func watchers(sim: RefCounted) -> Array[Vector3i]:
	var discs: Array[Vector3i] = []
	for id: String in sim.sessions.values():
		var hero: Dictionary = sim.data.players[id]
		discs.append(Vector3i(roundi(hero.x), roundi(hero.y), Fog.PLAYER_RADIUS + SIGHT_MARGIN))
	for npc: Dictionary in sim.data.npcs.values():
		discs.append(Vector3i(roundi(npc.x), roundi(npc.y), Fog.RESIDENT_RADIUS + SIGHT_MARGIN))
	return discs

## Whether the raider still has to run to the village. Whoever follows a way of his own goes on with it,
## because such a way may lead around a corner farther out, and the common way would call him back for ever.
func is_running(raids: RefCounted, anchor: Vector2, id: String, bandit: Dictionary, near := RUN_END) -> bool:
	return is_far(raids, anchor, bandit, near) and raids.siege_plan(id).get("path", []).is_empty()

func is_far(raids: RefCounted, anchor: Vector2, bandit: Dictionary, near := RUN_END) -> bool:
	return raids.point(bandit).distance_squared_to(anchor) > near * near

## Moves a raider along the common way. Returns false when there is none from his place.
func advance(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, bandit: Dictionary, speed: float) -> bool:
	var cell := Vector2i(raids.point(bandit).round())
	if not _covers(raids, sim, raid, anchor, cell):
		return false
	# Engines are too heavy for a trench and stop in front of it.
	var wades: bool = not raids.Engines.is_engine(bandit.get("variant", ""))
	var stride: Vector2i = _strides.get(id, cell)
	if stride == cell and raids.point(bandit).is_equal_approx(Vector2(cell)) or not _steps.has(stride) \
			or _steps[stride] > _steps[cell] or raids.point(bandit).distance_squared_to(Vector2(stride)) > 2.5 or not _passable(raids, sim, stride, wades):
		stride = _next(raids, sim, cell, wades, id)
		if stride == cell:
			if wades or _next(raids, sim, cell) == cell:
				# Something new stands in the way.
				_steps = {}
			return false
		_strides[id] = stride
	raids.formation.reserve(stride, id)
	return raids.follow_path(sim, bandit, [stride], speed, raids.Rules.SIM_STEP)

## The cell where the run of a raider ends, to plan the rest of the way from there.
func arrival(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, position: Vector2) -> Vector2:
	var cell := Vector2i(position.round())
	if position.distance_to(anchor) <= RUN_END or not _covers(raids, sim, raid, anchor, cell):
		return position
	while Vector2(cell).distance_to(anchor) > RUN_END:
		var next := _next(raids, sim, cell)
		if next == cell:
			return position
		cell = next
	return Vector2(cell)

## The water of the trenches ahead and the first cell behind it, for a raider who wades along the common way.
func crossing(raids: RefCounted, sim: RefCounted, cell: Vector2i) -> Array:
	var ahead := []
	while _steps.has(cell):
		var next := _next(raids, sim, cell)
		if next == cell:
			break
		cell = next
		ahead.append(cell)
		if raids.open_cell(sim, cell):
			return ahead
	return []

## A trench was dug or filled in, so the way may be another one now.
func renew() -> void:
	_steps = {}
	_strides.clear()
	_search_at = 0.0

func forget(id: String) -> void:
	_strides.erase(id)

func _remember(raid_id: String, root: Vector2i, steps: Dictionary) -> void:
	_raid_id = raid_id
	_root = root
	_steps = steps
	_strides.clear()

## A loaded raid, or one that found a new wall, needs a new search.
func _covers(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, cell: Vector2i) -> bool:
	if _raid_id == raid.id and _steps.has(cell):
		return true
	if _raid_id == raid.id and sim.clock < _search_at:
		return false
	_search_at = sim.clock + RETRY
	_reach = REACH if raid.get("way", {}).is_empty() else FAR_REACH
	var target: Dictionary = sim.data.buildings.get(raid.target, {})
	if target.is_empty():
		return false
	var wanted := {}
	for id: String in raids.living_ids(sim, raid.id):
		var bandit: Dictionary = sim.data.bandits[id]
		var place := Vector2i(raids.point(bandit).round())
		if is_far(raids, anchor, bandit) and raids.dry_cell(sim, place):
			wanted[place] = true
	var root: Vector2i = sim.entrance_of(target)
	var breaches: Dictionary = raids.siege_blockers(sim, raid.owner, anchor, raid.target)
	for attempt: Array in _attempts(sim, breaches):
		if attempt[1].is_empty() and not raids.open_cell(sim, root):
			continue
		var missing := wanted.duplicate()
		var steps := _spread(raids, sim, Vector2i(anchor.round()), root, attempt[1], attempt[0], func(place: Vector2i) -> bool:
			missing.erase(place)
			return missing.is_empty())
		_lead_over(raids, sim, raid.get("way", {}), steps)
		if steps.has(cell):
			_remember(raid.id, root, steps)
			return true
	_remember(raid.id, root, {})
	return false

## Around the trees first, then between them, then through the walls of a closed village.
## A moat all around does not keep raiders at home either: they wade through it when there is no dry way.
static func _attempts(sim: RefCounted, breaches: Dictionary) -> Array[Array]:
	var attempts: Array[Array] = [[false, {}], [true, {}], [true, breaches]]
	if sim.world.has_trenches():
		var wet := breaches.duplicate()
		for cell: Vector2i in World.trench_cells(sim.world.trench_list()):
			wet[cell] = ""
		attempts.append([true, wet])
	return attempts

static func _passable(raids: RefCounted, sim: RefCounted, cell: Vector2i, wades: bool) -> bool:
	return (raids.dry_cell(sim, cell) and not sim.is_obstacle(cell)) or (wades and sim.world.is_trench(cell))

## Between these two calls the searches for several groups of one raid share their work.
func begin_groups() -> void:
	_keeps_floods = true

func end_groups() -> void:
	_keeps_floods = false
	_floods.clear()

## Steps to `root` for the cells around it. The search ends some steps after `enough` has said yes.
func _spread(raids: RefCounted, sim: RefCounted, anchor: Vector2i, root: Vector2i, breaches: Dictionary, through_trees: bool, enough: Callable) -> Dictionary:
	# The breaches of one raid only differ in whether its trenches belong to them, so their number tells them apart.
	var key := [anchor, root, _reach, through_trees, breaches.size()]
	var flood: Dictionary = _floods.get(key, {})
	if flood.is_empty():
		var first: Array[Vector2i] = [root]
		flood = {"steps": {root: 0}, "queue": first, "spread": 0}
		if _keeps_floods:
			_floods[key] = flood
	var steps: Dictionary = flood.steps
	var queue: Array[Vector2i] = flood.queue
	var area := Rect2i(anchor - Vector2i.ONE * _reach, Vector2i.ONE * (_reach * 2 + 1))
	var blocked: Dictionary = sim.navigation_blockers()
	var world: RefCounted = sim.world
	var last := 1 << 30
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var step: int = steps[cell]
		if step > last:
			break
		if enough.call(cell) and last == 1 << 30:
			last = step + VARIETY
		if head <= int(flood.spread):
			continue
		flood.spread = head
		for side: Vector2i in World.DIRECTIONS:
			var next := cell + side
			if steps.has(next) or not area.has_point(next) or not ((not blocked.has(next) and sim.is_land_open(next)) or breaches.has(next)) \
					or (not through_trees and sim.is_obstacle(next)) or world.is_deck_edge(cell, next):
				continue
			steps[next] = step + 1
			queue.append(next)
	# Whoever gets the steps may add the way over a crossing to them.
	return steps.duplicate() if _keeps_floods else steps

## The neighbor that is nearer to the village and lies most directly on the way there.
func _next(raids: RefCounted, sim: RefCounted, cell: Vector2i, wades := true, id := "") -> Vector2i:
	var here: int = _steps[cell]
	var ahead := Vector2(_root - cell).normalized()
	var best := cell
	var score := -INF
	for x in range(-1, 2):
		for y in range(-1, 2):
			var next := cell + Vector2i(x, y)
			var there := int(_steps.get(next, here))
			# The way over the crossing of this raid leaves it only at its near end.
			if next == cell or there >= here or (here > LEAD + 1 and there < LEAD) or not _passable(raids, sim, next, wades):
				continue
			# Nobody cuts the corner of a tree, of the water or of a wall that has just risen.
			if x != 0 and y != 0 and not [cell + Vector2i(x, 0), cell + Vector2i(0, y)].all(func(side: Vector2i) -> bool:
					return _steps.has(side) and raids.dry_cell(sim, side) and not sim.is_obstacle(side)):
				continue
			if sim.world.is_deck_edge(cell, next):
				continue
			var fit := Vector2(x, y).normalized().dot(ahead)
			if not id.is_empty() and raids.formation.occupied(next, id):
				fit -= 2.0
			if fit > score:
				score = fit
				best = next
	return best

static func _around(cells: Array[Vector2i], rally: Vector2i, count: int) -> Array[Vector2i]:
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var first := a.distance_squared_to(rally)
		var second := b.distance_squared_to(rally)
		return first < second if first != second else a.x < b.x or (a.x == b.x and a.y < b.y))
	return cells.slice(0, count)

static func _occupied(raids: RefCounted, sim: RefCounted) -> Dictionary:
	var taken := {}
	for group in ["npcs", "bandits", "captives"]:
		for actor: Dictionary in sim.data.get(group, {}).values():
			taken[Vector2i(raids.point(actor).round())] = true
	for id: String in sim.sessions.values():
		taken[Vector2i(raids.point(sim.data.players[id]).round())] = true
	return taken

static func _villages(sim: RefCounted, anchor: Vector2i) -> Array[Vector2]:
	var centers: Array[Vector2] = []
	for site: Dictionary in sim.data.settlements.values():
		for where in Placement.territory_centers(site):
			if where.distance_to(Vector2(anchor)) <= REACH * 1.5 + sim.TERRITORY:
				centers.append(where)
	return centers
