extends SceneTree
## A village of an older world grows into the larger buildings when its world is opened, and only once.
## godot --headless --path . -s tests/village_growth_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Growth = preload("res://scripts/village_growth.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const View = preload("res://scripts/world_view_3d.gd")
const World = preload("res://scripts/world_system.gd")
const OLD_SIZES := {"shelter": Vector2i(1, 1), "house": Vector2i(1, 1), "builder_hut": Vector2i(1, 1), "watchtower": Vector2i(1, 1),
	"tailor": Vector2i(1, 1), "washhouse": Vector2i(1, 2), "carpenter": Vector2i(2, 1), "smith": Vector2i(2, 1),
	"settlement_center": Vector2i(2, 2), "warehouse": Vector2i(2, 2), "tavern": Vector2i(2, 2)}
const TOKEN := "dddddddddddddddddddddddddddddddddddddddddddddddd"

var failed := false
var path := "user://village-growth-%d.json" % Time.get_ticks_usec()
var sim: Sim
var hero: String
var owner: String
var center: Vector2i

func _initialize() -> void:
	_check_sizes()
	_check_roomy()
	_check_dense()
	for suffix in ["", ".bak", Growth.BACKUP]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("VILLAGE_GROWTH_SMOKE_OK old villages grow once, nothing overlaps, every door stays open")
	quit(int(failed))

func check(good: bool, what: String) -> void:
	if not good:
		failed = true
		printerr("VILLAGE_GROWTH_SMOKE_FAILED ", what)

func _check_sizes() -> void:
	for kind: String in OLD_SIZES:
		var design: Resource = Sim.BUILDINGS[kind]
		check(design.footprint == OLD_SIZES[kind] * 2, kind + " is twice as wide")
		for turns in 4:
			check(Growth.entrance_offset(kind, Placement.rotated_size(design.footprint, turns), turns)
				== Placement.rotated_offset(design.entrance, design.footprint, turns), kind + " has its door at the catalogue place")
	# The deck is at 0.54 of the height of the tower.
	for size: Vector2i in [Vector2i.ONE, Vector2i(2, 2)]:
		check(View._building_height("watchtower", size) * 0.54 > View.FENCE_HEIGHT, "the deck of a tower of %s is above the fence" % size)

func _begin() -> void:
	for suffix in ["", ".bak", Growth.BACKUP]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	sim = Sim.new()
	check(sim.open(Worlds.SEED, path).is_empty(), "open a new world")
	check(sim.data.get(Growth.MARK, false), "a new world needs no growth")
	hero = sim.login(1, TOKEN, "Мирон")
	owner = sim.settlement_owner(hero)
	center = _meadow(Vector2i(Sim.position(sim.data.players[hero]).round()))
	Worlds.clear_glade(sim, center)

## The nearest place where the whole village stands on dry land.
func _meadow(from: Vector2i) -> Vector2i:
	for reach in range(0, 80, 4):
		for turn in 16:
			var spot := from + Vector2i((Vector2.from_angle(TAU * turn / 16.0) * reach).round())
			if Placement.cells(spot - Vector2i.ONE * 9, Vector2i.ONE * 19).all(sim.world.is_buildable):
				return spot
	check(false, "find a meadow")
	return from

## Puts up a finished building as it was before.
func _old(kind: String, cell: Vector2i, turns := 0) -> String:
	var id := sim.place_building(owner, kind, cell, {}, turns)
	var building: Dictionary = sim.data.buildings[id]
	building.progress = 100.0
	if OLD_SIZES.has(kind):
		for tile in Placement.building_cells(building):
			sim.footprint.erase(tile)
		var size := Placement.rotated_size(OLD_SIZES[kind], turns)
		var door := Growth.entrance_offset(kind, size, turns)
		building.width = size.x
		building.height = size.y
		building.entry_dx = door.x
		building.entry_dy = door.y
		for tile in Placement.building_cells(building):
			check(sim.world.is_buildable(tile) and not sim.footprint.has(tile), "%s stands on free land" % kind)
			sim.footprint[tile] = id
	sim.building_finished(building)
	return id

## Saves the village as an older game would have done and opens it again.
func _reopen() -> Dictionary:
	var before: Dictionary = sim.data.buildings.duplicate(true)
	sim.data.erase(Growth.MARK)
	check(sim.save() == OK, "save the old village")
	sim = Sim.new()
	check(sim.open(Worlds.SEED, path).is_empty(), "open the old village")
	check(sim.data.get(Growth.MARK, false) and FileAccess.file_exists(path + Growth.BACKUP), "mark the village and keep a copy of it")
	return before

func _check_village(before: Dictionary, reached: Dictionary) -> void:
	var taken := {}
	var doors := {}
	check(sim.data.buildings.size() == before.size(), "no building is lost")
	for id: String in sim.data.buildings:
		var building: Dictionary = sim.data.buildings[id]
		if building.owner != owner:
			continue
		for cell in Placement.building_cells(building):
			check(not taken.has(cell), "%s overlaps another building at %s" % [building.type, cell])
			check(sim.footprint.get(cell) == id, "%s fills its plot" % building.type)
			check(sim.world.is_walkable(cell), "%s stands on land" % building.type)
			taken[cell] = true
		check(Placement.size_of(building) >= Placement.size_of(before[id]), building.type + " does not shrink")
		check(building.hp == before[id].hp and building.stock.hash() == before[id].stock.hash(), building.type + " keeps its strength and goods")
		if not Placement.is_open_sided(building.type):
			doors[Placement.entrance_of(building)] = building.type
	var now := _reach()
	for door: Vector2i in doors:
		check(not taken.has(door) and now.has(door), "the door of %s is open" % doors[door])
	for cell: Vector2i in reached:
		check(now.has(cell) or taken.has(cell), "the way to %s is lost" % cell)
	var hall: Dictionary = sim.data.buildings[sim.altar_id(owner)]
	check(Placement.point(sim.data.settlements[owner]) == Placement.point(hall), "the settlement moves with its town hall")
	for group in ["players", "npcs", "drops"]:
		for thing: Dictionary in sim.data[group].values():
			check(not taken.has(Vector2i(Placement.point(thing).round())), "nothing of %s is left in the walls" % group)

## Where the people of the village can walk.
func _reach() -> Dictionary:
	var start := Placement.entrance_of(sim.data.buildings[sim.altar_id(owner)])
	var reached := {start: true}
	var queue: Array[Vector2i] = [start]
	var next := 0
	while next < queue.size():
		for side in World.DIRECTIONS:
			var cell := queue[next] + side
			if not reached.has(cell) and (cell - center).length() < 18.0 and sim.world.is_walkable(cell) and not sim.footprint.has(cell):
				reached[cell] = true
				queue.append(cell)
		next += 1
	return reached

func _check_roomy() -> void:
	_begin()
	var hall := _old("settlement_center", center)
	var house := _old("house", center + Vector2i(-6, 0))
	var smith := _old("smith", center + Vector2i(0, -7), 1)
	var tower := _old("watchtower", center + Vector2i(6, 0))
	sim.data.players[hero].merge({"x": center.x - 1, "y": center.y}, true)
	sim.data.drops["d1"] = {"x": center.x - 5.8, "y": center.y - 0.2, "item": "stone", "count": 1}
	var reached := _reach()
	var before := _reopen()
	_check_village(before, reached)
	for id: String in [hall, house, smith, tower]:
		var building: Dictionary = sim.data.buildings[id]
		check(Placement.size_of(building) == Growth.full_size(building), building.type + " grows to its full size")
		var plot := Rect2i(Vector2i(Placement.point(building)), Placement.size_of(building))
		check(plot.has_point(Vector2i(Placement.point(before[id]))), building.type + " stays where it stood")
	var grown: Dictionary = sim.data.buildings.duplicate(true)
	check(sim.save() == OK, "save the large village")
	sim = Sim.new()
	check(sim.open(Worlds.SEED, path).is_empty(), "open the large village")
	for id: String in grown:
		check(Placement.building_cells(grown[id]) == Placement.building_cells(sim.data.buildings[id]), "the village grows only once")

## A palisade around a full yard, with one opening in the south.
func _check_dense() -> void:
	_begin()
	_old("settlement_center", center)
	_old("warehouse", center + Vector2i(3, 0))
	_old("house", center + Vector2i(-2, -1))
	_old("house", center + Vector2i(-2, 1))
	_old("carpenter", center + Vector2i(0, -3))
	_old("watchtower", center + Vector2i(3, -3))
	for x in range(-4, 7):
		_old("wood_fence", center + Vector2i(x, -5))
		if x != 0:
			_old("wood_fence", center + Vector2i(x, 4))
	for y in range(-4, 4):
		_old("wood_fence", center + Vector2i(-4, y))
		_old("wood_fence", center + Vector2i(6, y))
	var reached := _reach()
	var before := _reopen()
	_check_village(before, reached)
	var yard := Rect2i(center + Vector2i(-3, -4), Vector2i(9, 8))
	for building: Dictionary in sim.data.buildings.values():
		if building.owner == owner and not Placement.is_fence(building.type):
			check(yard.encloses(Rect2i(Vector2i(Placement.point(building)), Placement.size_of(building))), building.type + " stays inside the palisade")
