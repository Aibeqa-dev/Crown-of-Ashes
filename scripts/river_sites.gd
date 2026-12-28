extends RefCounted
## Where the bridges, the fords and the old dams of a world are. The places follow from the seed alone, so the host
## and the guests find the same ones. What happens to them is in river_works.gd.
##
## Every place is a straight crossing between two banks:
## {"kind", "x", "y", "from", "along", "length", "cells", "near", "far"}. `from` is the bank cell in the middle lane,
## `along` leads from it over the water, `length` counts the cells of water, `near` and `far` are the two banks of the middle lane.
## A dam also has "ford", the id of the shallow crossing below it, and "flood": the cells the water runs over and when.

const World = preload("res://scripts/world_system.gd")

const BRIDGE := "bridge"
const FORD := "ford"
const DAM := "dam"
const SHORTEST := 2
const LONGEST_BRIDGE := 9
const LONGEST_FORD := 8
const LONGEST_DAM := 7
## Without the crossing people have to walk so many cells more. Otherwise nobody would care about it.
const BRIDGE_DETOUR := 10
const FORD_DETOUR := 8
const SEARCH := 40
const BRIDGE_SPACING := 9.0
const BRIDGE_NEAREST := 7
const BRIDGE_FARTHEST := 24
const DAM_SPACING := 34.0
## The ford lies so many cells of water below the dam: near enough to see it from the lever, and far enough to be safe there.
const FORD_NEAREST := 6
const FORD_FARTHEST := 14
## The flood runs down the bed for so many cells and spills over the banks for so many.
const FLOOD_REACH := 26
const FLOOD_BANK := 2
const POND := 8
const LANES: Array[int] = [-1, 0, 1]

var _area: Rect2i
var _tiles := PackedByteArray()
var _roads := PackedByteArray()
var _shores: Array[Array] = []

## The host and its own game share the plan of the last world.
static var _last: Dictionary[String, Dictionary] = {}
static var _last_world := []

static func plan(world: World) -> Dictionary[String, Dictionary]:
	var key := [world._world_seed, world.layout_revision]
	if key != _last_world:
		_last = new()._plan(world)
		_last_world = key
	return _last

static func id_of(kind: String, cell: Vector2i) -> String:
	return "%s_%d_%d" % [kind, cell.x, cell.y]

func _plan(world: World) -> Dictionary[String, Dictionary]:
	var sites: Dictionary[String, Dictionary] = {}
	_area = world.map_bounds()
	if world.layout_revision != World.LARGE_LAYOUT:
		return sites
	_tiles.resize(_area.size.x * _area.size.y)
	_roads.resize(_tiles.size())
	for y in _area.size.y:
		for x in _area.size.x:
			var cell := _area.position + Vector2i(x, y)
			var index := y * _area.size.x + x
			_tiles[index] = world._base_tile(cell)
			if world.is_causeway(cell):
				_roads[index] = 1
	# Every place where a crossing can begin. The ones near the start of the game get their pick first.
	for index in _tiles.size():
		var from := _cell(index)
		if _is_land(from):
			for along: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if _is_wet(from + along):
					_shores.append([from, along])
	_shores.sort_custom(func(a: Array, b: Array) -> bool:
		var first: int = a[0].length_squared()
		var second: int = b[0].length_squared()
		return first < second if first != second else [a[0], a[1]] < [b[0], b[1]])
	var bridges := _road_bridges()
	for trio in _dams(bridges):
		var ford: Dictionary = trio[1]
		var ford_id := id_of(FORD, ford.from)
		sites[ford_id] = ford
		trio[0].ford = ford_id
		sites[id_of(DAM, trio[0].from)] = trio[0]
		if not trio[2].is_empty():
			bridges.append(trio[2])
	for bridge in bridges:
		sites[id_of(BRIDGE, bridge.from)] = bridge
	return sites

## Roads that lead through the water on a causeway get a bridge instead.
func _road_bridges() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var closed := {}
	for shore in _shores:
		if _roads[_index(shore[0] + shore[1])] == 0:
			continue
		var site := _section(BRIDGE, shore[0], shore[1], LONGEST_BRIDGE)
		if site.is_empty() or _is_crowded(found, site, BRIDGE_SPACING):
			continue
		site.channel = site.cells.filter(func(cell: Vector2i) -> bool: return _roads[_index(cell)] == 1)
		var gap := closed.duplicate()
		for cell: Vector2i in site.channel:
			gap[cell] = true
		if _detour(site, gap) < site.length + BRIDGE_DETOUR:
			continue
		found.append(site)
		closed = gap
	# There is a way around each of them even when all bridges are broken, so nobody is ever cut off.
	while true:
		var stuck := found.filter(func(site: Dictionary) -> bool: return _detour(site, closed) >= SEARCH)
		if stuck.is_empty():
			return found
		found.erase(stuck.back())
		for cell: Vector2i in stuck.back().channel:
			closed.erase(cell)
	return found

## A bridge over the same water, so that people choose between it and the ford.
func _bridge_beside(ford: Dictionary, dam: Dictionary, others: Array[Dictionary], taken: Dictionary) -> Dictionary:
	var reach := _down_the_bed(ford.cells, {}, BRIDGE_FARTHEST)
	var best := {}
	var best_score := INF
	for bed: Vector2i in reach:
		if int(reach[bed]) < BRIDGE_NEAREST:
			continue
		for along: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var from := bed - along
			if not _is_land(from) or Vector2(from).distance_to(Vector2(dam.from)) < BRIDGE_NEAREST:
				continue
			var site := _section(BRIDGE, from, along, LONGEST_BRIDGE)
			if site.is_empty() or _is_crowded(others, site, BRIDGE_SPACING) \
					or not site.cells.all(func(cell: Vector2i) -> bool: return not dam.cells.has(cell) and not taken.has(cell) and _roads[_index(cell)] == 0):
				continue
			var score: float = site.length + absf(int(reach[bed]) - 12.0) * 0.5 + (hash(from) & 1023) / 2048.0
			if score < best_score and _detour(site, {}) >= site.length + FORD_DETOUR:
				best_score = score
				best = site
				best.channel = []
	return best

## A dam, the ford below it and a bridge near by, or an empty dictionary when there is no room for the bridge.
func _dams(bridges: Array[Dictionary]) -> Array[Array]:
	var pairs: Array[Array] = []
	var chosen: Array[Dictionary] = []
	var taken := {}
	for bridge in bridges:
		for cell: Vector2i in bridge.cells:
			taken[cell] = true
	var others := bridges.duplicate()
	for shore in _shores:
		if _is_crowded(chosen, {"from": shore[0]}, DAM_SPACING):
			continue
		var ford := _section(FORD, shore[0], shore[1], LONGEST_FORD)
		if ford.is_empty() or not ford.cells.all(func(cell: Vector2i) -> bool: return _is_open_bed(cell) and not taken.has(cell)):
			continue
		if _detour(ford, {}) < ford.length + FORD_DETOUR:
			continue
		var dam := _dam_above(ford, taken)
		if dam.is_empty():
			continue
		var bridge := _bridge_beside(ford, dam, others, taken)
		if not bridge.is_empty():
			others.append(bridge)
		for site: Dictionary in [dam, ford, bridge]:
			for cell: Vector2i in site.get("cells", []):
				taken[cell] = true
		pairs.append([dam, ford, bridge])
		chosen.append(ford)
	return pairs

## The narrowest place of the same water at the right distance from the ford.
func _dam_above(ford: Dictionary, taken: Dictionary) -> Dictionary:
	var reach := _down_the_bed(ford.cells, {}, FORD_FARTHEST)
	var best := {}
	var best_score := INF
	for bed: Vector2i in reach:
		if int(reach[bed]) < FORD_NEAREST:
			continue
		for along: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var from := bed - along
			if not _is_land(from):
				continue
			var dam := _section(DAM, from, along, LONGEST_DAM)
			if dam.is_empty() or not dam.cells.all(func(cell: Vector2i) -> bool: return reach.has(cell) and int(reach[cell]) >= FORD_NEAREST and _is_open_bed(cell) and not taken.has(cell)):
				continue
			var score: float = dam.length * 2.0 + absf(int(reach[bed]) - 9.0) + (hash(from) & 1023) / 2048.0
			if score < best_score:
				var flood := _flood(dam, ford)
				if not flood.is_empty():
					best_score = score
					best = dam
					best.flood = flood
	return best

## The way of the water: down the bed on the side of the ford and a little over the banks.
## Every cell has the length of the way to it.
func _flood(dam: Dictionary, ford: Dictionary) -> Dictionary:
	var wall := {}
	for cell: Vector2i in dam.cells:
		wall[cell] = true
	var out := Vector2i(dam.along.y, dam.along.x)
	for side: int in [1, -1]:
		var mouth: Array = dam.cells.map(func(cell: Vector2i) -> Vector2i: return cell + out * side).filter(_is_open_bed)
		var bed := _down_the_bed(mouth, wall, FLOOD_REACH)
		# There has to be some water behind the dam too, and no way around for it.
		var behind: Array = dam.cells.map(func(cell: Vector2i) -> Vector2i: return cell - out * side).filter(_is_open_bed)
		if behind.any(func(cell: Vector2i) -> bool: return bed.has(cell)) or _down_the_bed(behind, wall, POND).size() < POND:
			continue
		if not ford.cells.any(func(cell: Vector2i) -> bool: return bed.has(cell) and int(bed[cell]) <= FORD_FARTHEST + 4):
			continue
		var banks := {}
		for cell: Vector2i in bed:
			for y in range(-FLOOD_BANK, FLOOD_BANK + 1):
				for x in range(-FLOOD_BANK, FLOOD_BANK + 1):
					var bank := cell + Vector2i(x, y)
					if x * x + y * y <= FLOOD_BANK * FLOOD_BANK and not bed.has(bank) and _is_land(bank) \
							and _is_below(bank, dam, out * side):
						banks[bank] = mini(int(banks.get(bank, 1 << 20)), int(bed[cell]) + 1)
		return {"bed": bed, "banks": banks, "side": side}
	return {}

## Nobody at the lever gets wet feet.
static func _is_below(cell: Vector2i, dam: Dictionary, out: Vector2i) -> bool:
	return (cell - dam.from).x * out.x + (cell - dam.from).y * out.y >= 2

func _down_the_bed(from: Array, wall: Dictionary, reach: int) -> Dictionary:
	var depths := {}
	var queue: Array[Vector2i] = []
	for cell: Vector2i in from:
		depths[cell] = 0
		queue.append(cell)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		if int(depths[cell]) >= reach:
			break
		for side in World.DIRECTIONS:
			var next := cell + side
			if not depths.has(next) and not wall.has(next) and _is_wet(next):
				depths[next] = int(depths[cell]) + 1
				queue.append(next)
	return depths

## A crossing three lanes wide. The longest lane gives its length, and every lane has to end on land.
func _section(kind: String, from: Vector2i, along: Vector2i, longest: int) -> Dictionary:
	var across := Vector2i(along.y, along.x)
	var length := 0
	var lanes: Array[int] = LANES.slice(1, 2) if kind == DAM else LANES
	for lane: int in lanes if kind == FORD else [0]:
		var wet := 0
		for step in range(1, longest + 2):
			if _is_wet(from + across * lane + along * step):
				wet = step
			elif wet > 0:
				break
		length = maxi(length, wet)
	if length < SHORTEST or length > longest:
		return {}
	var cells: Array[Vector2i] = []
	for lane in lanes:
		# The planks of a bridge may lie on a crooked bank, but the middle of the way has to begin and end on land.
		if kind == BRIDGE and lane != 0:
			for step in range(1, length + 1):
				if _area.has_point(from + across * lane + along * step):
					cells.append(from + across * lane + along * step)
			continue
		if not _is_land(from + across * lane) or not _is_land(from + across * lane + along * (length + 1)):
			return {}
		for step in range(1, length + 1):
			cells.append(from + across * lane + along * step)
	# In the middle there is water from bank to bank.
	for step in range(1, length + 1):
		if not _is_wet(from + along * step):
			return {}
	return {"kind": kind, "x": from.x, "y": from.y, "from": from, "along": along, "length": length, "cells": cells,
		"near": from, "far": from + along * (length + 1)}

static func _is_crowded(others: Array[Dictionary], site: Dictionary, spacing: float) -> bool:
	return others.any(func(other: Dictionary) -> bool: return Vector2(other.from).distance_to(Vector2(site.from)) < spacing)

## How far it is from bank to bank without the crossing.
func _detour(site: Dictionary, closed: Dictionary) -> int:
	var depths := {site.near: 0}
	var queue: Array[Vector2i] = [site.near]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		if cell == site.far:
			return depths[cell]
		if int(depths[cell]) >= SEARCH:
			break
		for side in World.DIRECTIONS:
			var next := cell + side
			if not depths.has(next) and not closed.has(next) and _is_land(next, true):
				depths[next] = int(depths[cell]) + 1
				queue.append(next)
	return SEARCH

func _cell(index: int) -> Vector2i:
	return _area.position + Vector2i(index % _area.size.x, index / _area.size.x)

func _index(cell: Vector2i) -> int:
	return (cell.y - _area.position.y) * _area.size.x + cell.x - _area.position.x if _area.has_point(cell) else -1

## Water, or a road through it that a bridge may replace.
func _is_wet(cell: Vector2i) -> bool:
	var index := _index(cell)
	return index >= 0 and (_roads[index] == 1 or _tiles[index] in [World.Tile.WATER, World.Tile.RIVER])

func _is_open_bed(cell: Vector2i) -> bool:
	var index := _index(cell)
	return index >= 0 and _roads[index] == 0 and _tiles[index] in [World.Tile.WATER, World.Tile.RIVER]

func _is_land(cell: Vector2i, roads := false) -> bool:
	var index := _index(cell)
	return index >= 0 and (roads or _roads[index] == 0) and _tiles[index] not in [World.Tile.WATER, World.Tile.RIVER, World.Tile.MOUNTAIN]
