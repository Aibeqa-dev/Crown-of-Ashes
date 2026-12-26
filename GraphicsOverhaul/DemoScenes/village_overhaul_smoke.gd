extends SceneTree
## Yards must stay off paths, doors and buildings, give way to a new building and leave the look of the game behind.
## godot --path . -s GraphicsOverhaul/DemoScenes/village_overhaul_smoke.gd   (needs a window and Forward+)

const Sim = preload("res://scripts/simulation.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const MaterialOverhaul = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")
const Yards = preload("res://scripts/yards.gd")
const VillageOverhaul = preload("res://GraphicsOverhaul/Village/village_overhaul.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const DAY := preload("res://scripts/game_calendar.gd").DAY_SECONDS

var _view: Node3D
var _frame: Dictionary
var _landmarks := {}
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	DirAccess.make_dir_recursive_absolute("user://graphics_overhaul")
	sim.open(Worlds.SEED, "user://graphics_overhaul/smoke_village.json")
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_frame = sim.snapshot(hero)
	_landmarks = sim._landmark_cells()
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(sim.world)
	_view.set_display_preferences("high", false, "E")
	_frame.calendar_time = DAY * 2.0 + 12.0
	await _show()
	var own := _bodies()
	var yards: Array = _view._village._yards.duplicate()
	if VillageOverhaul.attach(_view) == null:
		printerr("VILLAGE_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	MaterialOverhaul.attach(_view)
	var village: Node = _view.get_node(^"VillageOverhaul")
	await _show()
	var houses := {}
	var count := 0
	for id: String in _frame.buildings:
		if _frame.buildings[id].type == "house":
			count += 1
			houses[_bodies()["buildings:" + id]] = true
	_check(count >= 3 and houses.size() == mini(count, 5), "%d houses share %d models" % [count, houses.size()])
	var things := _check_yards(village)
	_check(things >= 12, "only %d things in the yards" % things)
	for yard: Node3D in village._yards.values():
		_check(yard.find_children("*", "CollisionObject3D", true, false).is_empty(), "a thing blocks the way")
	# A second player with the same world sees the same yards.
	_check(_furnish() == village._plan, "the yards are not the same every time")
	# Someone builds where a thing stands.
	var spot := Vector2i.MAX
	for id: String in village._plan:
		for thing: Array in village._plan[id]:
			if thing[0] == "garden":
				spot = Vector2i(thing[1].round())
	_check(spot != Vector2i.MAX, "no garden in the village")
	_frame.buildings["new"] = {"type": "chest", "x": spot.x, "y": spot.y, "progress": 100.0, "owner": "", "stock": {}}
	_furnish()
	await _show()
	_check_yards(village)
	_frame.buildings.erase("new")
	_furnish()
	await _show()
	_check_yards(village)
	# A yard that disappeared with its building comes back with the next one.
	for yard: Node3D in village._yards.values():
		yard.free()
	village._refresh()
	_check_yards(village)
	# Rain and snow.
	_check(_cloths(village) == [true], "no laundry on a dry day")
	_frame.calendar_time = DAY * 2.0 + 118.0
	await _show()
	_check(_cloths(village) == [false], "laundry hangs in the rain")
	_frame.calendar_time = DAY * 2.0 + 12.0
	await _show()
	var new := _bodies()
	village.enabled = false
	await _show()
	_check(_bodies() == own, "switched off, the houses of the game do not come back")
	_check(_view.find_children("Yard*", "Node3D", true, false).is_empty(), "switched off, things stay in the yards")
	_check(not _view.find_children("SolidThings", "Node3D", true, false).is_empty(), "switched off, the things that stop people cannot be seen")
	_check(_view._village._yards == yards, "switched off, bare ground stays without the things")
	village.enabled = true
	await _show()
	_check(_bodies() == new, "switched on again, the houses differ")
	village.queue_free()
	await _show()
	_check(_bodies() == own and _view.find_children("Yard*", "Node3D", true, false).is_empty(), "removed, the village of the game does not come back")
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("VILLAGE_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("VILLAGE_OVERHAUL_OK %d houses, %d things: placed, gave way to a building, rain, switched off, on, removed" % [count, things])
	quit(0 if _problems.is_empty() else 1)

## Chooses the places again as the host does.
func _furnish() -> Dictionary:
	var yards := Yards.new()
	yards.setup(_view._world)
	yards.refresh(_frame.buildings, func() -> Dictionary: return _landmarks)
	for id: String in _frame.buildings:
		_frame.buildings[id].yard = yards.plan.get(id, [])
	return yards.plan

func _check_yards(village: Node) -> int:
	var taken := {}
	for building: Dictionary in _frame.buildings.values():
		for cell in Placement.building_cells(building):
			taken[cell] = true
		if not Placement.is_fence(building.type):
			taken[Placement.entrance_of(building)] = true
	var things := 0
	for id: String in village._plan:
		_check(is_instance_valid(village._yards.get(id)), "a yard is missing")
		for thing: Array in village._plan[id]:
			if thing[0] == "fence":
				continue
			things += 1
			var cell := Vector2i(thing[1].round())
			_check(not taken.has(cell), "%s stands on a building, a door or another thing" % thing[0])
			taken[cell] = true
			_check(_view._world.is_walkable(cell) and _view._world.resource_at(cell).is_empty(), "%s stands in water or on a resource" % thing[0])
			for path: PackedVector2Array in _view._village.paths:
				for point in path:
					_check(point.distance_to(cell) > 0.6, "%s stands on a path" % thing[0])
	return things

func _cloths(village: Node) -> Array:
	var seen := {}
	for yard: Node3D in village._yards.values():
		for cloth: Node3D in yard.find_children("Cloth", "", true, false):
			seen[cloth.visible] = true
	return seen.keys()

func _show() -> void:
	await create_timer(0.4).timeout
	_view.set_snapshot(_frame.duplicate(true), "")
	await create_timer(0.4).timeout

func _bodies() -> Dictionary:
	var found := {}
	for key: String in _view._entities:
		var entity: Dictionary = _view._entities[key]
		if entity.group == "buildings" and entity.spec == "house":
			found[key] = VillageOverhaul._body(entity.visual).mesh
	return found

func _check(passed: bool, problem: String) -> void:
	if not passed and problem not in _problems:
		_problems.append(problem)
