extends RefCounted
## Trodden ground of a village: bare yards around the houses and footpaths from door to door, to the gates and to the road.
## Only the picture knows about it. Every player sees the same paths, because they depend on the buildings and the land alone.

const Placement = preload("res://scripts/building_placement.gd")
const World = preload("res://scripts/world_system.gd")

const TEXELS := 4
## The mask covers a square of cells around the camera and moves in steps, so it is rarely drawn again.
const WINDOW := 96
const MOVE := 16
## Doors farther apart than this get no path of their own.
const REACH := 14.0
const MARGIN := 5
const MAX_SIDE := 96
const ROAD_REACH := 9
## Walking over grass costs more than along a path, so the paths of neighbors run together.
const GRASS_COST := 1.7
const SOURCE_COST := 5.0
const PATH_CORE := 0.16
const PATH_EDGE := 0.62
const YARD_EDGE := 0.95
const YARD_WEAR := 0.64
const DOOR_EDGE := 0.95
## Nobody treads a field, and the ground along a fence stays green.
const GREEN := ["garden", "warning_sign", "floor_torch"]

var texture: ImageTexture
## Corner of the mask in cells.
var origin := Vector2i.MAX
var paths: Array[PackedVector2Array] = []
var _yards: Array[Rect2] = []
var _doors: Array[Vector2] = []
var _known := {}
var _wear := PackedByteArray()

# A second surveyor does the same work on a worker thread with its own copy of the land, because the land caches what it reads.
var _helper: RefCounted
var _scout: RefCounted
var _job := -1
# The land changed while the worker was looking at it, so it has to look once more.
var _outdated := false

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)

## Like survey, but the paths change a few frames later, see take_survey.
func survey_later(world: RefCounted, buildings: Dictionary) -> void:
	if _job >= 0 or _standing(buildings) == _known:
		return
	if _scout == null:
		_scout = world.get_script().new(world._world_seed, world.layout_revision)
		_helper = get_script().new()
	if not _scout.set_trenches(world.trench_cells(world.trench_list())).is_empty():
		_helper.forget()
	var copies := {}
	for id: String in buildings:
		copies[id] = buildings[id].duplicate()
	_job = WorkerThreadPool.add_task(_helper.survey.bind(_scout, copies), false, "Survey the village")

## Takes over what survey_later has found. Returns whether it was ready.
func take_survey() -> bool:
	if _job < 0 or not WorkerThreadPool.is_task_completed(_job):
		return false
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	# The helper starts every survey with new lists, so these stay as they are.
	_known = {} if _outdated else _helper._known
	_outdated = false
	_yards = _helper._yards.duplicate()
	_doors = _helper._doors.duplicate()
	paths = _helper.paths.duplicate()
	origin = Vector2i.MAX
	return true

static func _standing(buildings: Dictionary) -> Dictionary:
	var standing := {}
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if float(building.get("progress", 100.0)) >= 100.0:
			standing[id] = [building.type, Vector2i(Placement.point(building).round()), Placement.size_of(building),
				Placement.entrance_of(building), Placement.is_gate(building)]
	return standing

## Finds the yards and paths again after a building was finished or lost. Returns whether they changed.
func survey(world: RefCounted, buildings: Dictionary) -> bool:
	var standing := _standing(buildings)
	if standing == _known:
		return false
	_known = standing
	_yards.clear()
	_doors.clear()
	paths.clear()
	var blocked := {}
	var stops: Array[Vector2i] = []
	var hubs: Array[Vector2i] = []
	for building: Dictionary in buildings.values():
		if Placement.is_trap(building.type):
			continue
		for cell in Placement.building_cells(building):
			blocked[cell] = true
	var ids := standing.keys()
	ids.sort()
	for id: String in ids:
		var kind: String = standing[id][0]
		if standing[id][4]:
			stops.append(standing[id][1])
			for cell in Placement.building_cells(buildings[id]):
				blocked.erase(cell)
			continue
		if Placement.is_open_sided(kind) or kind in GREEN:
			continue
		var size: Vector2i = standing[id][2]
		_yards.append(Rect2(Vector2(standing[id][1]) - Vector2(0.5, 0.5), Vector2(size)))
		var door: Vector2i = standing[id][3]
		_doors.append(Vector2(door))
		if door not in stops:
			stops.append(door)
		if kind == "settlement_center":
			hubs.append(door)
	while not stops.is_empty():
		_connect(world, _take_village(stops, hubs), blocked)
	origin = Vector2i.MAX
	return true

## The next survey looks for the paths again, because the land changed.
func forget() -> void:
	_known = {}
	_outdated = _job >= 0

## Moves the mask after the camera. Returns whether it was drawn again.
func follow(center: Vector2) -> bool:
	var corner := Vector2i((center / MOVE).round()) * MOVE - Vector2i.ONE * (WINDOW / 2)
	if corner == origin:
		return false
	var empty := _yards.is_empty() and paths.is_empty()
	if empty and texture == null:
		return false
	origin = corner
	_draw()
	return true

## How bare the ground is, from 0 to 1. Points outside the mask are green.
func wear_at(point: Vector2) -> float:
	var pixel := Vector2i(((point - Vector2(origin) + Vector2(0.5, 0.5)) * TEXELS).floor())
	var side := WINDOW * TEXELS
	if _wear.is_empty() or pixel.x < 0 or pixel.y < 0 or pixel.x >= side or pixel.y >= side:
		return 0.0
	return _wear[pixel.y * side + pixel.x] / 255.0

## Takes the doors that belong together out of the list. The first one is the town hall if there is one.
static func _take_village(stops: Array[Vector2i], hubs: Array[Vector2i]) -> Array[Vector2i]:
	var first := stops[0]
	for hub in hubs:
		if hub in stops:
			first = hub
			break
	stops.erase(first)
	var village: Array[Vector2i] = [first]
	var next := 0
	while next < village.size():
		var at := village[next]
		next += 1
		for stop: Vector2i in stops.duplicate():
			if Vector2(at).distance_to(Vector2(stop)) <= REACH:
				village.append(stop)
				stops.erase(stop)
	return village

func _connect(world: RefCounted, village: Array[Vector2i], blocked: Dictionary) -> void:
	if village.size() < 2:
		return
	var area := Rect2i(village[0], Vector2i.ONE)
	for stop in village:
		area = area.expand(stop)
	area = area.grow(MARGIN)
	# A very long village would take too long to search. Its middle still gets paths.
	area = area.intersection(Rect2i(village[0] - Vector2i.ONE * (MAX_SIDE / 2), Vector2i.ONE * MAX_SIDE))
	var grid := AStarGrid2D.new()
	grid.region = area
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var road := Vector2i.MAX
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			var cell := Vector2i(x, y)
			if blocked.has(cell) or not world.is_walkable(cell):
				grid.set_point_solid(cell)
			elif world.terrain(cell) == "plain" and world._is_road(cell):
				if road == Vector2i.MAX or cell.distance_squared_to(village[0]) < road.distance_squared_to(village[0]):
					road = cell
			else:
				grid.set_point_weight_scale(cell, GRASS_COST if world.resource_at(cell).is_empty() else SOURCE_COST)
	var waiting := village.slice(1)
	if road != Vector2i.MAX and road.distance_to(village[0]) <= ROAD_REACH:
		_tread(grid, village[0], road)
	# For every waiting door, the linked one nearest to it.
	var partners: Dictionary[Vector2i, Vector2i] = {}
	for stop: Vector2i in waiting:
		partners[stop] = village[0]
	while not waiting.is_empty():
		var chosen: Vector2i = waiting[0]
		for stop: Vector2i in waiting:
			if stop.distance_squared_to(partners[stop]) < chosen.distance_squared_to(partners[chosen]):
				chosen = stop
		waiting.erase(chosen)
		_tread(grid, partners[chosen], chosen)
		for stop: Vector2i in waiting:
			if stop.distance_squared_to(chosen) < stop.distance_squared_to(partners[stop]):
				partners[stop] = chosen

func _tread(grid: AStarGrid2D, from: Vector2i, to: Vector2i) -> void:
	if not grid.is_in_boundsv(from) or not grid.is_in_boundsv(to) or grid.is_point_solid(from) or grid.is_point_solid(to):
		return
	var cells := grid.get_id_path(from, to)
	if cells.size() < 2:
		return
	var line := PackedVector2Array()
	for cell in cells:
		grid.set_point_weight_scale(cell, 1.0)
		line.append(Vector2(cell))
	paths.append(_rounded(line))

## Cuts the corners, because people do not walk along a grid.
static func _rounded(line: PackedVector2Array) -> PackedVector2Array:
	for _pass in 2:
		var smooth := PackedVector2Array([line[0]])
		for i in line.size() - 1:
			smooth.append(line[i].lerp(line[i + 1], 0.25))
			smooth.append(line[i].lerp(line[i + 1], 0.75))
		smooth.append(line[-1])
		line = smooth
	return line

func _draw() -> void:
	var side := WINDOW * TEXELS
	_wear.clear()
	_wear.resize(side * side)
	var seen := Rect2(Vector2(origin), Vector2.ONE * WINDOW).grow(1.0)
	for yard in _yards:
		if seen.intersects(yard):
			_stamp(yard.grow(YARD_EDGE), func(at: Vector2) -> float:
				return YARD_WEAR * (1.0 - smoothstep(0.1, YARD_EDGE, at.distance_to(at.clamp(yard.position, yard.end)))))
	for door in _doors:
		if seen.has_point(door):
			_stamp(Rect2(door, Vector2.ZERO).grow(DOOR_EDGE), func(at: Vector2) -> float:
				return 1.0 - smoothstep(0.3, DOOR_EDGE, at.distance_to(door)))
	for path in paths:
		for i in path.size() - 1:
			var from := path[i]
			var to := path[i + 1]
			if seen.has_point(from):
				_stamp(Rect2(from, Vector2.ZERO).expand(to).grow(PATH_EDGE), func(at: Vector2) -> float:
					return 1.0 - smoothstep(PATH_CORE, PATH_EDGE, at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))))
	var image := Image.create_from_data(side, side, false, Image.FORMAT_R8, _wear)
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)

func _stamp(area: Rect2, wear: Callable) -> void:
	var side := WINDOW * TEXELS
	var shift := Vector2(origin) - Vector2(0.5, 0.5)
	var first := Vector2i(((area.position - shift) * TEXELS).floor()).clampi(0, side)
	var last := Vector2i(((area.end - shift) * TEXELS).ceil()).clampi(0, side)
	for y in range(first.y, last.y):
		for x in range(first.x, last.x):
			var value := int(255.0 * wear.call((Vector2(x, y) + Vector2(0.5, 0.5)) / TEXELS + shift))
			if value > _wear[y * side + x]:
				_wear[y * side + x] = value
