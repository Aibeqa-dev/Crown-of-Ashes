extends SceneTree
## Where the changes of 0.1.21 meet: trenches and the worker threads of the host, trenches and the run of a raid.
## godot --headless --path . --script res://tests/build_0_1_21_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Yards = preload("res://scripts/yards.gd")
const VillageGround = preload("res://scripts/village_ground.gd")
const Terrain = preload("res://scripts/world_terrain_3d.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const March = preload("res://scripts/raid_march.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const SEED := 1848
const STEP := 0.1
const PATIENCE_MS := 20000

var sim: Sim
var hero: String
var middle := Vector2.ZERO
var _failed := false
var _path := "user://build-0-1-21-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_begin(1)
	await _check_land()
	await _check_yards()
	await _check_paths()
	await _check_ground()
	_check_deposits()
	_check_moat_afar(1, false)
	_check_moat_afar(3, false)
	_check_moat_afar(1, true)
	sim.save()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	if not _failed:
		print("BUILD_0_1_21_SMOKE_OK land, yards, paths and ground on worker threads know the trenches, raids run through a far moat")
	quit(int(_failed))

func _begin(wave: int) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	sim = Sim.new()
	_check(sim.open(SEED, _path).is_empty(), "open the world")
	# As the host does.
	sim.yards.in_background = true
	hero = sim.login(1, "a".repeat(48), "Мирон")
	Worlds.settle(sim, hero, wave, "oakwood")
	middle = Sim.position(sim.data.buildings[sim.altar_id(sim.settlement_owner(hero))])

func _flood(cells: Array[Vector2i]) -> void:
	for cell in cells:
		sim.data.excavations[Sim.cell_key(cell)] = {"x": cell.x, "y": cell.y, "water": true}
	sim.world.set_trenches(Trenches.saved(sim.data))
	sim.land_changed()

func _drain() -> void:
	sim.data.excavations.clear()
	sim.world.set_trenches([] as Array[Vector2i])
	sim.land_changed()

## Free land around the village where a trench changes something.
func _yard_cells(yards: Yards) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for things: Array in yards.plan.values():
		for thing: Array in things:
			var cell := Vector2i(thing[1].round())
			if thing[0] != "fence" and cell not in cells and sim.world.is_walkable(cell) and not sim.footprint.has(cell):
				cells.append(cell)
	return cells

func _check_land() -> void:
	await _until(func() -> bool: return WorkerThreadPool.is_task_completed(sim.world._survey.job), "survey the land")
	var cell := Vector2i(middle) + Vector2i(40, 0)
	while not sim.world.is_walkable(cell):
		cell += Vector2i.RIGHT
	var chunk: Vector2i = sim.world.chunk_coord(cell)
	_flood([cell])
	sim.world._chunks.erase(chunk)
	_check(sim.world.is_swimmable(cell), "a chunk of the surveyor gets the trench")
	_drain()
	var plain := World.new(sim.world._world_seed, sim.world.layout_revision)
	_check(sim.world.get_chunk(chunk) == plain.get_chunk(chunk), "and the old land comes back without it")

func _check_yards() -> void:
	var dry := Yards.new()
	dry.setup(sim.world)
	dry.touch()
	dry.refresh(sim.data.buildings, sim._landmark_cells)
	var cells := _yard_cells(dry)
	_check(cells.size() >= 3, "there are things in the yards")
	var aside := Yards.new()
	aside.setup(sim.world)
	aside.in_background = true
	aside.touch()
	aside.refresh(sim.data.buildings, sim._landmark_cells)
	_check(aside._job >= 0, "the worker has started")
	# The water comes while the worker is still busy with the old land.
	_flood(cells)
	aside.resurvey()
	var plain := Yards.new()
	plain.setup(sim.world)
	plain.touch()
	plain.refresh(sim.data.buildings, sim._landmark_cells)
	await _until(func() -> bool:
		aside.refresh(sim.data.buildings, sim._landmark_cells)
		return aside._job < 0 and not aside._changed, "furnish the yards")
	_check(aside.plan == plain.plan and aside.solid == plain.solid, "the worker furnishes the flooded yards the same way")
	for things: Array in aside.plan.values():
		for thing: Array in things:
			_check(thing[0] == "fence" or Vector2i(thing[1].round()) not in cells, "%s stands in the water" % thing[0])
	_drain()
	aside.resurvey()
	await _until(func() -> bool:
		aside.refresh(sim.data.buildings, sim._landmark_cells)
		return aside._job < 0 and not aside._changed, "furnish the dry yards")
	_check(aside.plan == dry.plan, "and the dry yards after that")

func _check_paths() -> void:
	var dry := VillageGround.new()
	dry.survey(sim.world, sim.data.buildings)
	_check(not dry.paths.is_empty(), "the village has paths")
	if _failed:
		return
	var cells: Array[Vector2i] = []
	for path in dry.paths:
		var cell := Vector2i(path[path.size() / 2].round())
		if cell not in cells and sim.world.is_walkable(cell) and not sim.footprint.has(cell):
			cells.append(cell)
	var aside := VillageGround.new()
	aside.survey_later(sim.world, sim.data.buildings)
	_flood(cells)
	aside.forget()
	var plain := VillageGround.new()
	plain.survey(sim.world, sim.data.buildings)
	_check(plain.paths != dry.paths, "the trenches change the paths")
	await _until(aside.take_survey, "find the old paths")
	aside.survey_later(sim.world, sim.data.buildings)
	_check(aside._job >= 0, "the worker looks once more")
	await _until(aside.take_survey, "find the new paths")
	_check(aside.paths == plain.paths, "and finds the way around the water")
	_drain()

func _check_ground() -> void:
	var hills := Hills.new()
	hills.setup(SEED)
	var pads := {}
	var fences: Dictionary[Vector2i, bool] = {}
	for id: String in sim.data.buildings:
		for cell in Placement.building_cells(sim.data.buildings[id]):
			pads[cell] = id
			if Placement.is_fence(sim.data.buildings[id].type):
				fences[cell] = true
	var grounds: Array[Node3D] = []
	for index in 2:
		var ground: Node3D = Terrain.new()
		root.add_child(ground)
		ground.setup(World.new(sim.world._world_seed, sim.world.layout_revision))
		ground.set_hills(hills)
		ground.recenter(middle - Vector2.ONE * 14.0, middle + Vector2.ONE * 14.0)
		grounds.append(ground)
	var cells: Array[Vector2i] = []
	for step in 6:
		cells.append(Vector2i(middle) + Vector2i(step - 3, 6))
	# A building is new and its ground still on the way when the water comes.
	grounds[0].set_footprints(pads, false, fences)
	grounds[1].set_footprints(pads, true, fences)
	grounds[1]._shape_ahead()
	_check(grounds[1]._job_id >= 0, "the worker shapes the ground")
	grounds[0].flood(cells)
	grounds[1].flood(cells, true)
	_check(not grounds[1]._stale.is_empty(), "the banks wait for the worker")
	await _until(func() -> bool:
		grounds[1]._shape_ahead()
		return grounds[1]._stale.is_empty() and grounds[1]._job_id < 0, "shape the banks")
	var widest := 0.0
	for x in range(-52, 53):
		for y in range(-52, 53):
			var point := middle + Vector2(x, y) * 0.25
			widest = maxf(widest, absf(grounds[0].height_at(point) - grounds[1].height_at(point)))
	_check(widest < 0.001, "the worker shapes the same banks, off by %.3f" % widest)
	for ground in grounds:
		ground.queue_free()

func _check_deposits() -> void:
	var here := Vector2i(middle)
	var spots: Array[Vector2i] = []
	for x in range(-8, 9):
		for y in range(-8, 9):
			var cell := here + Vector2i(x, y)
			if sim.world.is_walkable(cell) and not sim.footprint.has(cell) and not sim.data.deposits.has(Sim.cell_key(cell)):
				spots.append(cell)
	var entry := func(cell: Vector2i) -> Dictionary:
		return {"x": cell.x, "y": cell.y, "kind": "wood", "left": 0, "regrow_at": sim.clock + 9999.0}
	sim.data.deposits[Sim.cell_key(spots[0])] = entry.call(spots[0])
	sim.refresh_spatial()
	_check(sim.snapshot(hero).deposits.has(Sim.cell_key(spots[0])), "the hero sees a stump")
	# A trench takes one stump away in the same moment as another tree falls.
	sim.data.deposits.erase(Sim.cell_key(spots[0]))
	sim.data.deposits[Sim.cell_key(spots[9])] = entry.call(spots[9])
	_flood([spots[0]])
	sim.refresh_spatial()
	var seen: Dictionary = sim.snapshot(hero).deposits
	_check(seen.has(Sim.cell_key(spots[9])) and not seen.has(Sim.cell_key(spots[0])), "the snapshot follows both")
	_drain()

## A ring of water between the place where raiders gather and the village. With `late` it closes in front of the runners.
func _check_moat_afar(wave: int, late: bool) -> void:
	_begin(wave)
	var label := "raid %d%s" % [wave, " and a late moat" if late else ""]
	var ring: Array[Vector2i] = []
	for y in range(-17, 18):
		for x in range(-17, 18):
			var cell := Vector2i(middle) + Vector2i(x, y)
			if maxi(absi(x), absi(y)) == 17 and sim.world.is_walkable(cell):
				ring.append(cell)
	if not late:
		_flood(ring)
	sim.data.npcs.clear()
	var player: Dictionary = sim.data.players[hero]
	sim.intents[hero].grace_until = INF
	sim.raid.start_raid(sim, sim.data.first_raid, int(sim.data.first_raid.due_minute))
	_check(sim.data.first_raid.state == "active", label + ": the raid starts")
	var walkers: Array = sim.raid.living_ids(sim, sim.data.first_raid.id).filter(func(id: String) -> bool:
		return not Engines.is_engine(sim.data.bandits[id].variant) and not sim.data.bandits[id].has("crew"))
	for id: String in walkers:
		_check(Sim.position(sim.data.bandits[id]).distance_to(middle) >= March.NEAREST, label + ": it gathers far away")
	var waded := {}
	var there := {}
	var slowest := 0
	var seconds := 0.0
	while seconds < 60.0 and there.size() < walkers.size():
		if late and seconds >= 1.0 and not sim.world.has_trenches():
			_flood(ring)
		var before := Time.get_ticks_usec()
		sim.advance(STEP)
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
		seconds += STEP
		player.health = 100.0
		for id: String in sim.data.bandits:
			var bandit: Dictionary = sim.data.bandits[id]
			if Engines.is_engine(bandit.get("variant", "")):
				_check(not sim.sunk.has(id), label + ": an engine stays out of the water")
			elif id in walkers:
				if sim.sunk.has(id):
					waded[id] = true
				if Sim.position(bandit).distance_to(middle) <= March.RUN_END + 0.5:
					there[id] = true
	print("%s: %d raiders, %d waded, %d there in %.0f s, slowest step %.0f ms" % [label, walkers.size(), waded.size(), there.size(), seconds, slowest / 1000.0])
	_check(waded.size() > 0 and there.size() == walkers.size(), label + ": everybody wades through and gets to the village")

func _until(ready: Callable, goal: String) -> void:
	var limit := Time.get_ticks_msec() + PATIENCE_MS
	while not ready.call():
		if Time.get_ticks_msec() > limit:
			_check(false, goal)
			return
		await process_frame

func _check(value: bool, what: String) -> void:
	if not value:
		_failed = true
		printerr("BUILD_0_1_21_SMOKE_FAILED ", what)
