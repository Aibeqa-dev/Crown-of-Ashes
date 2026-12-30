extends RefCounted
## The survey behind the detailed map: ground, resources and slopes of the whole world, and the buildings seen so far.
## A worker thread prepares the ground once, and both maps draw from the same textures.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
## The server describes buildings and used up deposits up to 50 tiles away. What is missing closer than this is gone.
const CERTAIN_RANGE := 40.0
# How high each kind of ground stands on the drawing, in the order of World.Tile.
const HEIGHTS: Array[float] = [0.0, 0.12, -0.35, -0.35, -0.12, 0.85, 1.9]

## The first map can open before the full survey is ready. Paint its exact
## temporary ground while the client loads the world and the HUD. The worker
## receives only a seed, a layout and an image owned by this request.
class Overview extends RefCounted:
	const LAND := {
		"plain": Color("93905f"), "forest": Color("435a3c"), "hill": Color("9c8359"),
		"mountain": Color("777970"), "river": Color("436c70"), "water": Color("355762"),
		"swamp": Color("5d7057"),
	}
	var _image: Image
	var _task := -1

	func _init(source: RefCounted) -> void:
		if source.layout_revision != World.LARGE_LAYOUT:
			return
		var bounds: Rect2i = source.map_bounds()
		_image = Image.create_empty(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGB8)
		_task = WorkerThreadPool.add_task(_prepare.bind(source._world_seed, source.layout_revision, _image), false, "Map overview")

	static func _prepare(seed: int, layout: int, image: Image) -> void:
		var surveyor := World.new(seed, layout)
		paint(image, surveyor, surveyor.map_bounds(), true)

	static func paint(image: Image, world: RefCounted, area: Rect2i, survey: bool) -> void:
		for y in range(area.size.y):
			for x in range(area.size.x):
				var cell := area.position + Vector2i(x, y)
				image.set_pixel(x, y, tint(world, cell, survey))

	static func tint(world: RefCounted, cell: Vector2i, survey: bool) -> Color:
		var terrain: String = World.TERRAIN_NAMES[world.map_tile(cell)] if survey else world.terrain(cell)
		var color: Color = LAND.get(terrain, Color("515747"))
		return color.darkened(0.10) if posmod(cell.x * 13 + cell.y * 7, 5) == 0 else color

	func finish() -> Image:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		return _image

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and _task >= 0:
			finish()

var area := Rect2i()
## Grows with every change that the maps must draw.
var revision := 0
## R is the kind of ground, G the resource and B a road.
var tiles: ImageTexture
var heights: ImageTexture
var buildings: Dictionary = {}
var _world: RefCounted
var _job := {}
var _job_id := -1
var _codes: Image
var _resources := PackedByteArray()
var _spent: Dictionary = {}
var _trenches := PackedInt32Array()
var _broken: Array[String] = []

## Old worlds without borders have no chart and keep the plain map.
func survey(world: RefCounted) -> void:
	if world == _world:
		_collect()
		return
	_drop_job()
	_world = world
	area = world.map_bounds()
	tiles = null
	heights = null
	buildings = {}
	_spent = {}
	_trenches = PackedInt32Array()
	_broken = []
	revision += 1
	if not area.has_area():
		return
	# Records depend only on the seed and the layout, so the thread works on a copy of the world.
	_job = {"world": World.new(world._world_seed, world.layout_revision), "area": area}
	_job_id = WorkerThreadPool.add_task(_draw_up.bind(_job), false, "Survey the map")

func is_ready() -> bool:
	return tiles != null

func observe(frame: Dictionary, place: Vector2) -> void:
	if not is_ready():
		return
	var seen: Dictionary = frame.get("buildings", {})
	var changed := false
	for id: String in seen:
		var record: Dictionary = seen[id]
		var known: Dictionary = buildings.get(id, {})
		if known.is_empty() or known.type != record.type or known.done != (float(record.get("progress", 100.0)) >= 100.0) \
				or known.gate != str(record.get("gate_axis", "")):
			buildings[id] = _entry(record)
			changed = true
	for id: String in buildings.keys():
		if not seen.has(id) and place.distance_to(buildings[id].at) < CERTAIN_RANGE:
			buildings.erase(id)
			changed = true
	var deposits: Dictionary = frame.get("deposits", {})
	var redraw := _dig(frame.get("trenches", PackedInt32Array()))
	redraw = _break(frame.get("river", {})) or redraw
	for key: String in deposits:
		var record: Dictionary = deposits[key]
		if int(record.get("left", 1)) == 0 and not _spent.has(key):
			var cell := Vector2i(int(record.x), int(record.y))
			_spent[key] = cell
			redraw = _set_resource(cell, 0) or redraw
	for key: String in _spent.keys():
		var cell: Vector2i = _spent[key]
		if int(deposits.get(key, {}).get("left", 1)) != 0 and place.distance_to(Vector2(cell)) < CERTAIN_RANGE:
			_spent.erase(key)
			if area.has_point(cell):
				redraw = _set_resource(cell, _resources[_index(cell)]) or redraw
	if redraw:
		tiles.update(_codes)
	if changed or redraw:
		revision += 1

# The survey knows the land as it was. Trenches are drawn over it and taken away again.
func _dig(trenches: PackedInt32Array) -> bool:
	if trenches == _trenches:
		return false
	var before := World.trench_cells(_trenches)
	var after := World.trench_cells(trenches)
	_trenches = trenches
	for cell in before:
		if cell not in after and area.has_point(cell):
			_set_tile(cell, _world.map_tile(cell))
			_set_resource(cell, 0 if _spent.has(Placement.cell_key(cell)) else _resources[_index(cell)])
	for cell in after:
		if area.has_point(cell):
			_set_tile(cell, World.Tile.WATER)
			_set_resource(cell, 0)
	return true

# The survey shows a road where a bridge stands. When it is broken, there is water.
func _break(river: Dictionary) -> bool:
	var broken: Array[String] = []
	for id: String in river:
		if river[id].get("broken", false):
			broken.append(id)
	if broken == _broken:
		return false
	var plan := RiverSites.plan(_world)
	for ids: Array in [_broken, broken]:
		for id: String in ids:
			for cell: Vector2i in plan.get(id, {}).get("channel", []):
				if area.has_point(cell):
					_set_tile(cell, World.Tile.WATER if id in broken else World.Tile.PLAIN)
	_broken = broken
	return true

func _set_tile(cell: Vector2i, code: int) -> void:
	var value := _codes.get_pixelv(cell - area.position)
	value.r8 = code
	_codes.set_pixelv(cell - area.position, value)

func _entry(record: Dictionary) -> Dictionary:
	var cells := Placement.building_cells(record)
	var plot := Rect2(Vector2(cells[0]) - Vector2.ONE * 0.5, Vector2(Placement.size_of(record)))
	return {"type": str(record.type), "at": Placement.point(record), "plot": plot, "cells": cells,
		"done": float(record.get("progress", 100.0)) >= 100.0, "gate": str(record.get("gate_axis", ""))}

func _set_resource(cell: Vector2i, code: int) -> bool:
	if not area.has_point(cell):
		return false
	var pixel := cell - area.position
	var value := _codes.get_pixelv(pixel)
	if value.g8 == code:
		return false
	value.g8 = code
	_codes.set_pixelv(pixel, value)
	return true

func _index(cell: Vector2i) -> int:
	return (cell.y - area.position.y) * area.size.x + cell.x - area.position.x

func _collect() -> void:
	if _job_id < 0 or not WorkerThreadPool.is_task_completed(_job_id):
		return
	WorkerThreadPool.wait_for_task_completion(_job_id)
	_job_id = -1
	_codes = _job.codes
	_resources = _job.resources
	tiles = ImageTexture.create_from_image(_codes)
	heights = ImageTexture.create_from_image(_job.heights)
	_job = {}
	revision += 1

func _drop_job() -> void:
	if _job_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_job_id)
	_job_id = -1
	_job = {}

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_job_id)

static func _draw_up(job: Dictionary) -> void:
	var world: RefCounted = job.world
	var land: Rect2i = job.area
	var count := land.get_area()
	var codes := PackedByteArray()
	var resources := PackedByteArray()
	var raw := PackedFloat32Array()
	codes.resize(count * 3)
	resources.resize(count)
	raw.resize(count)
	# Chunk by chunk, because the world remembers only some of them.
	var first: Vector2i = world.chunk_coord(land.position)
	var last: Vector2i = world.chunk_coord(land.end - Vector2i.ONE)
	for cy in range(first.y, last.y + 1):
		for cx in range(first.x, last.x + 1):
			var chunk: Dictionary = world.get_chunk(Vector2i(cx, cy))
			var origin := Vector2i(cx, cy) * World.CHUNK_SIZE
			var part := land.intersection(Rect2i(origin, Vector2i.ONE * World.CHUNK_SIZE))
			for y in range(part.position.y, part.end.y):
				for x in range(part.position.x, part.end.x):
					var local := (y - origin.y) * World.CHUNK_SIZE + x - origin.x
					var index := (y - land.position.y) * land.size.x + x - land.position.x
					var tile: int = chunk.terrain[local]
					resources[index] = chunk.resources[local]
					codes[index * 3] = tile
					codes[index * 3 + 1] = chunk.resources[local]
					codes[index * 3 + 2] = 255 if tile == World.Tile.PLAIN and world._is_road(Vector2i(x, y)) else 0
					raw[index] = HEIGHTS[tile] + 0.9 * world._elevation.get_noise_2d(x, y)
	var smooth := PackedFloat32Array()
	smooth.resize(count)
	for y in land.size.y:
		for x in land.size.x:
			var total := 0.0
			for dy in range(-1, 2):
				var row := clampi(y + dy, 0, land.size.y - 1) * land.size.x
				for dx in range(-1, 2):
					total += raw[row + clampi(x + dx, 0, land.size.x - 1)]
			smooth[y * land.size.x + x] = total / 9.0
	job.resources = resources
	job.codes = Image.create_from_data(land.size.x, land.size.y, false, Image.FORMAT_RGB8, codes)
	job.heights = Image.create_from_data(land.size.x, land.size.y, false, Image.FORMAT_RF, smooth.to_byte_array())
