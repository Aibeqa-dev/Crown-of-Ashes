extends SceneTree
## Hills must carry everything that stands on them, keep houses level and shores low, and leave the old land behind.
## godot --path . -s GraphicsOverhaul/DemoScenes/relief_overhaul_smoke.gd   (needs a window and Forward+)

const Sim = preload("res://scripts/simulation.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Terrain = preload("res://scripts/world_terrain_3d.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const ReliefOverhaul = preload("res://GraphicsOverhaul/Terrain/relief_overhaul.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const ORIGINAL := "res://art/nature/water.gdshader"
## The original from which overhaul_water.gdshader was copied. Carry its changes over before updating this.
const ORIGINAL_MD5 := "cdb7357fda5dae160876c212c11b68ee"

var _view: Node3D
var _frame: Dictionary
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(FileAccess.get_file_as_string(ORIGINAL).replace("\r", "").md5_text() == ORIGINAL_MD5,
		"art/nature/water.gdshader has changed, bring the change into overhaul_water.gdshader")
	var sim := Sim.new()
	DirAccess.make_dir_recursive_absolute("user://graphics_overhaul")
	sim.open(Worlds.SEED, "user://graphics_overhaul/smoke_village.json")
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_frame = sim.snapshot(hero)
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(sim.world)
	_view.set_display_preferences("high", false, "E")
	var terrain: Terrain = _view._terrain
	var house: Dictionary
	for building: Dictionary in _frame.buildings.values():
		if building.type == "house":
			house = building
	_view.snap_focus(Placement.point(house))
	await _show()
	var own_water := terrain._water_material.shader
	var flat := _heights()
	var relief := ReliefOverhaul.attach(_view)
	if relief == null:
		printerr("RELIEF_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	await _show()
	var raised := _heights()
	var most := 0.0
	for cell: Vector2i in raised:
		most = maxf(most, raised[cell] - flat[cell])
		if sim.world.is_swimmable(cell):
			_check(is_equal_approx(raised[cell], flat[cell]), "the water moves")
	_check(most > 0.8, "the hills are only %.2f high" % most)
	_check(raised.values().max() < Terrain.MAX_RELIEF_HEIGHT, "a hill is higher than the terrain allows")
	_check_ground()
	# The mouse must find the cell it points at, also on a slope.
	for cell: Vector2i in raised:
		var at := Vector3(cell.x, terrain.height_at(cell), cell.y)
		var heading: Vector3 = -_view.camera.global_basis.z
		var hit: Variant = terrain.intersect_ray(at - heading * 30.0, heading)
		_check(hit != null and (hit.distance_to(at) < 0.05 or (hit - at).dot(heading) < 0.0), "a ray misses the ground at %s" % cell)
	_check_seams(terrain)
	# A new building cuts its terrace, and the slope closes again when it is gone.
	var site := Vector2i.MAX
	for cell: Vector2i in raised:
		if raised[cell] > 0.7 and sim.world.is_buildable(cell) and not _view._occupied.has(cell) and sim.world.resource_at(cell).is_empty():
			site = cell
	_frame.buildings["new"] = {"type": "chest", "x": site.x, "y": site.y, "progress": 100.0, "owner": "", "stock": {}}
	await _show()
	_check_ground()
	_frame.buildings.erase("new")
	await _show()
	_check(_heights() == raised, "a lost building leaves its terrace behind")
	relief.enabled = false
	await _show()
	_check(_heights() == flat and terrain._water_material.shader == own_water, "switched off, the old land does not come back")
	_check_ground()
	relief.enabled = true
	await _show()
	_check(_heights() == raised and terrain._water_material.shader != own_water, "switched on again, the land differs")
	relief.queue_free()
	await _show()
	_check(_heights() == flat and terrain._water_material.shader == own_water, "removed, the old land does not come back")
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("RELIEF_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("RELIEF_OVERHAUL_OK hills up to %.2f: water, houses, seams, picking, building, switched off, on, removed" % most)
	quit(0 if _problems.is_empty() else 1)

func _heights() -> Dictionary:
	var found := {}
	var middle := Vector2i(_view._camera_center.round())
	for x in range(-12, 13):
		for y in range(-12, 13):
			var cell := middle + Vector2i(x, y)
			if _view._terrain.has_ground(Vector2(cell)):
				found[cell] = _view._terrain.height_at(Vector2(cell))
	return found

func _check_ground() -> void:
	for key: String in _view._entities:
		var entity: Dictionary = _view._entities[key]
		if entity.group not in ["buildings", "camps", "captives"]:
			continue
		var at: Vector3 = entity.node.position
		_check(absf(at.y - _view._terrain.height_at(Vector2(at.x, at.z))) < 0.01, "%s hangs over the ground" % key)
	for id: String in _frame.buildings:
		var level := INF
		for cell in Placement.building_cells(_frame.buildings[id]):
			for corner: Vector2 in [Vector2(-0.45, -0.45), Vector2(0.45, -0.45), Vector2(-0.45, 0.45), Vector2(0.45, 0.45), Vector2.ZERO]:
				var height: float = _view._terrain.height_at(Vector2(cell) + corner)
				if level == INF:
					level = height
				_check(absf(height - level) < 0.02, "%s stands on a slope" % _frame.buildings[id].type)
	for cell: Vector2i in _view._resources:
		_check(_view._resources[cell].node.position.is_equal_approx(_view._ground(Vector2(cell))), "a resource hangs over the ground")

## Two chunks must agree on the heights along their common edge.
func _check_seams(terrain: Terrain) -> void:
	for chunk: Vector2i in terrain._beds:
		var next := chunk + Vector2i.RIGHT
		if not terrain._beds.has(next):
			continue
		for i in range(1, Terrain.N + 1):
			var here: float = terrain._beds[chunk][i * Terrain.PAD + Terrain.N]
			var there: float = terrain._beds[next][i * Terrain.PAD + 1]
			_check(absf(here - there) < 0.001, "a gap between two chunks")

func _show() -> void:
	await create_timer(0.3).timeout
	_view.set_snapshot(_frame.duplicate(true), "")
	await create_timer(0.3).timeout

func _check(passed: bool, problem: String) -> void:
	if not passed and problem not in _problems:
		_problems.append(problem)
