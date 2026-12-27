extends RefCounted
## Things that people keep in their yards: firewood, carts, haystacks, laundry, beds and barrels.
## The host chooses the places, because some of the things have to be walked around, see SOLID. A snapshot brings them
## with the buildings, so that everyone sees and meets the same yards. They depend on the buildings and the land alone
## and are not saved.

const Placement = preload("res://scripts/building_placement.gd")
const VillageGround = preload("res://scripts/village_ground.gd")
const World = preload("res://scripts/world_system.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const SEARCH_SECONDS := 1.0
## What people keep beside each kind of building, the most typical first.
const WISHES := {
	"house": ["woodpile", "laundry", "garden", "bench", "stores", "haystack"],
	"player_house": ["woodpile", "garden", "laundry", "bench"],
	"builder_hut": ["cart", "woodpile"], "carpenter": ["woodpile", "cart"], "smith": ["stores", "woodpile"],
	"warehouse": ["cart", "stores", "stores"], "trader": ["cart", "stores"], "kitchen": ["woodpile", "stores"],
	"tavern": ["stores", "bench", "woodpile"], "washhouse": ["laundry", "laundry"], "tailor": ["laundry", "stores"],
	"herbalist": ["garden", "bench"], "settlement_center": ["bench", "stores"], "pen": ["haystack"], "church": ["bench"],
}
const THINGS_OF_A_HOUSE := 4
## These lean on the wall. The others need air around them and stand a little away from it.
const AT_WALL := ["woodpile", "stores", "bench"]
## Distance from the middle of a path that stays free.
const PATH_AT_WALL := 0.62
const PATH_FREE := 0.95
## The others stand up to this many cells from the walls.
const YARD := 2
## How near the middle of a hero comes to the middle of these. Residents, raiders and animals go around the whole cell.
const SOLID := {"woodpile": 0.42, "cart": 0.5, "haystack": 0.48}
## A piece of fence closes the yard behind these.
const FENCED := ["laundry", "haystack"]
const OPEN_FIRES := ["campfire", "bonfire"]

## Things by building: name, place on the map and turn.
var plan: Dictionary[String, Array] = {}
## How near a hero comes to the thing in a cell. Only for the things in the way.
var solid: Dictionary[Vector2i, float] = {}

var _world: RefCounted
## Cells of buildings and landmarks.
var _closed := {}
var _known: Array = []
var _paths := VillageGround.new()
## Distance from a cell to the nearest path. Only for the cells closer than PATH_FREE.
var _path_distance: Dictionary[Vector2i, float] = {}
var _changed := true
var _until_search := 0.0
## In a network game a worker thread finds the places, because in a large village the search stops the host for a moment.
## The things then appear a little later than the building.
var in_background := false
# Does the same work on the worker with its own copy of the land, because the land caches what it reads.
var _helper: RefCounted
var _job := -1
# The land changed while the worker was looking at it, so its answer is good only until the next search.
var _outdated := false

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)

func setup(world: RefCounted) -> void:
	_world = world

## A building was placed, finished or lost.
func touch() -> void:
	_changed = true

## The land itself changed, so the same buildings need new places and paths.
func resurvey() -> void:
	_known = []
	_paths.forget()
	_changed = true
	_outdated = _job >= 0

func advance(delta: float, buildings: Dictionary, landmarks: Callable) -> void:
	_until_search -= delta
	if _until_search <= 0.0:
		_changed = true
	refresh(buildings, landmarks)

## `landmarks` tells which cells hold a cage, a camp fire or a place.
func refresh(buildings: Dictionary, landmarks: Callable) -> void:
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		_take_over()
	if not _changed:
		return
	_changed = false
	_until_search = SEARCH_SECONDS
	var known := survey(buildings)
	if known == _known:
		return
	if in_background:
		_send_helper(buildings, landmarks.call())
		return
	_known = known
	_paths.survey(_world, buildings)
	_measure_paths()
	plan = _furnish(buildings, landmarks.call())

func _send_helper(buildings: Dictionary, landmarks: Dictionary) -> void:
	if _helper == null:
		_helper = get_script().new()
		_helper.setup(_world.get_script().new(_world._world_seed, _world.layout_revision))
	if not _helper._world.set_trenches(World.trench_cells(_world.trench_list())).is_empty():
		_helper.resurvey()
	var copies := {}
	for id: String in buildings:
		copies[id] = buildings[id].duplicate()
	_helper.touch()
	_job = WorkerThreadPool.add_task(_helper._work.bind(copies, landmarks), false, "Furnish the yards")

# Runs on the worker.
func _work(buildings: Dictionary, landmarks: Dictionary) -> void:
	refresh(buildings, func() -> Dictionary: return landmarks)

func _take_over() -> void:
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	_known = _helper._known
	plan = _helper.plan
	# The helper clears this one before it starts again, while the plan is new every time.
	solid = _helper.solid.duplicate()
	if _outdated:
		_outdated = false
		_known = []
		_changed = true

## The solid things around some buildings of a snapshot.
static func solid_of(buildings: Array) -> Dictionary[Vector2i, float]:
	var found: Dictionary[Vector2i, float] = {}
	for building: Dictionary in buildings:
		for thing: Array in building.get("yard", []):
			if SOLID.has(thing[0]):
				found[Vector2i(thing[1].round())] = SOLID[thing[0]]
	return found

## Everything the yards depend on, in one order.
static func survey(buildings: Dictionary) -> Array:
	var ids := buildings.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return ids.map(func(id: String) -> Array:
		var building: Dictionary = buildings[id]
		return [id, building.type, Vector2i(Placement.point(building).round()), Placement.turns_of(building),
			Placement.size_of(building), float(building.get("progress", 100.0)) >= 100.0])

func _furnish(buildings: Dictionary, landmarks: Dictionary) -> Dictionary[String, Array]:
	var plan: Dictionary[String, Array] = {}
	var taken := landmarks.duplicate()
	solid.clear()
	_closed = landmarks.duplicate()
	for row: Array in _known:
		var building: Dictionary = buildings[row[0]]
		for cell in Placement.building_cells(building):
			taken[cell] = true
			_closed[cell] = true
		if not Placement.is_open_sided(row[1]):
			taken[Placement.entrance_of(building)] = true
		if Placement.is_gate(building) or row[1] in OPEN_FIRES or row[1] == "well":
			# People gather around a fire and a well and walk through gates.
			for x in range(-1, 2):
				for y in range(-1, 2):
					taken[row[2] + Vector2i(x, y)] = true
	for row: Array in _known:
		if not row[5]:
			continue
		var id: String = row[0]
		var things := []
		plan[id] = things
		var wishes: Array = WISHES.get(row[1], []).duplicate()
		if row[1] == "house":
			# Everyone needs firewood. The rest differs from yard to yard.
			var rest := wishes.slice(1)
			wishes = [wishes[0]]
			var roll := seed_of(id) / 7
			while not rest.is_empty():
				wishes.append(rest.pop_at(roll % rest.size()))
				roll /= 5
		var kept := 0
		for wish: String in wishes:
			if row[1] == "house" and kept == THINGS_OF_A_HOUSE:
				break
			var spot := _spot(row, wish, taken, seed_of(id + wish))
			if not spot.is_empty():
				taken[spot[0]] = true
				if SOLID.has(wish):
					solid[spot[0]] = SOLID[wish]
				kept += 1
				things.append([wish, Vector2(spot[0]) + spot[1], spot[2]])
				if wish in FENCED:
					things.append(["fence", Vector2(spot[0]) + spot[1].normalized() * 0.47, spot[2]])
	return plan

## A free cell beside the walls: the cell, a shift inside it and the turn that puts the back of the thing to the wall.
func _spot(row: Array, thing: String, taken: Dictionary, roll: int) -> Array:
	var building := Rect2i(row[2], row[4])
	var at_wall := thing in AT_WALL
	var reach := 1 if at_wall else YARD
	var spots := []
	for x in range(building.position.x - reach, building.end.x + reach):
		for y in range(building.position.y - reach, building.end.y + reach):
			var cell := Vector2i(x, y)
			var away := cell - cell.clamp(building.position, building.end - Vector2i.ONE)
			# A corner has no wall to lean on.
			if away == Vector2i.ZERO or (at_wall and away.x != 0 and away.y != 0) or not _is_free(cell, taken, PATH_AT_WALL if at_wall else PATH_FREE):
				continue
			if SOLID.has(thing) and _closes_way(cell):
				continue
			var side := Vector2(away.x, 0) if absi(away.x) >= absi(away.y) else Vector2(0, away.y)
			spots.append([cell, side.sign() * (0.0 if at_wall else 0.06), atan2(side.x, side.y)])
	if spots.is_empty():
		return []
	if thing == "cart":
		# A cart waits close to the walls when there is room.
		var near := spots.filter(func(spot: Array) -> bool: return building.grow(1).has_point(spot[0]))
		if not near.is_empty():
			spots = near
	return spots[roll % spots.size()]

## Leaning things keep to the wall, so a path may pass closer to them.
func _is_free(cell: Vector2i, taken: Dictionary, path_distance: float) -> bool:
	if taken.has(cell) or not _world.is_walkable(cell) or not _world.is_buildable(cell) or not _world.resource_at(cell).is_empty() or _world._is_road(cell):
		return false
	if path_distance == PATH_FREE:
		# The shore stays open.
		for x in range(-1, 2):
			for y in range(-1, 2):
				if _world.terrain(cell + Vector2i(x, y)) != "plain":
					return false
	return _path_distance.get(cell, INF) >= path_distance

## A village of any size asks about many cells, so the paths mark the cells beside them once.
func _measure_paths() -> void:
	_path_distance.clear()
	for path: PackedVector2Array in _paths.paths:
		for i in path.size() - 1:
			var area := Rect2(path[i], Vector2.ZERO).expand(path[i + 1]).grow(PATH_FREE)
			for x in range(floori(area.position.x), ceili(area.end.x) + 1):
				for y in range(floori(area.position.y), ceili(area.end.y) + 1):
					var at := Vector2(x, y)
					var distance := at.distance_to(Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1]))
					if distance < PATH_FREE:
						var cell := Vector2i(x, y)
						_path_distance[cell] = minf(distance, _path_distance.get(cell, INF))

## Whether a solid thing would part the free cells around it. People then could no longer get from one side to the other.
func _closes_way(cell: Vector2i) -> bool:
	var open := {}
	for x in range(-1, 2):
		for y in range(-1, 2):
			var beside := cell + Vector2i(x, y)
			if beside != cell and not _is_closed(beside):
				open[beside] = true
	var sides: Array[Vector2i] = []
	for side in World.DIRECTIONS:
		if open.has(cell + side):
			sides.append(cell + side)
	if sides.is_empty():
		return false
	var reached: Array[Vector2i] = [sides[0]]
	var next := 0
	while next < reached.size():
		for side in World.DIRECTIONS:
			var beside := reached[next] + side
			if open.has(beside) and beside not in reached:
				reached.append(beside)
		next += 1
	return sides.any(func(side: Vector2i) -> bool: return side not in reached)

func _is_closed(cell: Vector2i) -> bool:
	return _closed.has(cell) or solid.has(cell) or not _world.is_walkable(cell) or Obstacles.RESOURCES.has(_world.resource_at(cell))

static func seed_of(text: String) -> int:
	return absi(hash([text, "yard"]))
