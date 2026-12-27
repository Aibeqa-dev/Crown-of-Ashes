extends SceneTree
## Work that used to stop the host now runs aside or in turns, and gives the same results as before.

const Sim = preload("res://scripts/simulation.gd")
const Saves = preload("res://scripts/save_system.gd")
const World = preload("res://scripts/world_system.gd")
const Yards = preload("res://scripts/yards.gd")
const VillageGround = preload("res://scripts/village_ground.gd")
const Terrain = preload("res://scripts/world_terrain_3d.gd")
const SEED := 1848
const PATIENCE_MS := 20000

var sim: RefCounted
var path := "user://host-load-%s.json" % Time.get_ticks_usec()
var ids: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var passed: bool = _new_world() and await _land_stays() and _shared_snapshots() and await _yards_aside() \
		and await _paths_aside() and await _ground_aside() and await _saves_aside()
	if sim != null:
		sim.save()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if passed:
		print("HOST_LOAD_OK land kept in memory, shared snapshots, yards, paths, ground and saves on a worker thread")
	quit(0 if passed else 1)

func _new_world() -> bool:
	sim = Sim.new()
	if not check(sim.open(SEED, path).is_empty(), "open the world"):
		return false
	for peer in 3:
		ids.append(sim.login(peer + 1, "load-qa-%d" % peer, "Игрок %d" % (peer + 1)))
	var kinds := ["settlement_center", "player_house", "warehouse", "wood_fence", "smith", "garden", "player_house"]
	for index in kinds.size():
		var cell := Vector2i(index % 3, index / 3) * 7 - Vector2i(7, 7)
		var id: String = sim.place_building(sim.settlement_owner(ids[0]), kinds[index], cell, {}, 0, ids[index % 3])
		if not check(not id.is_empty(), "place %s" % kinds[index]):
			return false
		sim.data.buildings[id].progress = 100.0
		sim.building_finished(sim.data.buildings[id])
	return true

func _land_stays() -> bool:
	var land: RefCounted = sim.world
	var bounds: Rect2i = land.map_bounds()
	var first: Vector2i = land.chunk_coord(bounds.position)
	var last: Vector2i = land.chunk_coord(bounds.end - Vector2i.ONE)
	var count := (last.x - first.x + 1) * (last.y - first.y + 1)
	if not check(count <= World.CHUNK_CACHE_LIMIT, "all %d chunks fit in memory" % count):
		return false
	if not await until(func() -> bool: return WorkerThreadPool.is_task_completed(land._survey.job), "survey the land"):
		return false
	var plain := World.new(land._world_seed, land.layout_revision)
	for chunk: Vector2i in [first, last, Vector2i.ZERO]:
		if not check(land.get_chunk(chunk) == plain.get_chunk(chunk), "chunk %s is the same as without the worker" % chunk):
			return false
	return true

func _shared_snapshots() -> bool:
	sim.refresh_spatial()
	var shared := {}
	for id in ids:
		var alone: Dictionary = sim.snapshot(id)
		if not check(sim.snapshot(id, shared) == alone, "a shared snapshot equals one made alone"):
			return false
	return true

func _yards_aside() -> bool:
	var plain := Yards.new()
	plain.setup(sim.world)
	plain.touch()
	plain.refresh(sim.data.buildings, sim._landmark_cells)
	var aside := Yards.new()
	aside.setup(sim.world)
	aside.in_background = true
	aside.touch()
	aside.refresh(sim.data.buildings, sim._landmark_cells)
	if not check(aside._job >= 0, "the yards go to the worker"):
		return false
	return await until(func() -> bool:
		aside.refresh(sim.data.buildings, sim._landmark_cells)
		return aside._job < 0, "furnish the yards") \
		and check(aside.plan == plain.plan and aside.solid == plain.solid, "the worker furnishes the yards the same way")

func _paths_aside() -> bool:
	var plain := VillageGround.new()
	plain.survey(sim.world, sim.data.buildings)
	var aside := VillageGround.new()
	aside.survey_later(sim.world, sim.data.buildings)
	return await until(aside.take_survey, "find the paths") \
		and check(not plain.paths.is_empty() and aside.paths == plain.paths and aside._yards == plain._yards, "the worker finds the same paths")

func _ground_aside() -> bool:
	var grounds: Array[Node3D] = []
	for index in 2:
		var ground: Node3D = Terrain.new()
		root.add_child(ground)
		ground.setup(sim.world)
		ground.recenter(Vector2(-12, -12), Vector2(12, 12))
		grounds.append(ground)
	var occupied := {}
	for cell: Vector2i in sim.footprint:
		occupied[cell] = true
	grounds[0].set_footprints(occupied)
	var told := [0]
	grounds[1].renewed.connect(func() -> void: told[0] += 1)
	if not check(not grounds[1].set_footprints(occupied, true), "the ground is not ready at once"):
		return false
	if not await until(func() -> bool:
			return grounds[1]._stale.is_empty() and grounds[1]._job_id < 0, "shape the ground"):
		return false
	if not check(told[0] > 0, "the ground tells that it has changed"):
		return false
	for x in range(-24, 25):
		for y in range(-24, 25):
			var point := Vector2(x, y) * 0.5
			if not check(is_equal_approx(grounds[0].height_at(point), grounds[1].height_at(point)), "the same height at %s" % point):
				return false
	for ground in grounds:
		ground.queue_free()
	return true

func _saves_aside() -> bool:
	var player: Dictionary = sim.data.players[ids[1]]
	player.health = 61.0
	sim.save_soon()
	# What happens after the call waits for the next save.
	player.health = 47.0
	if not await until(func() -> bool:
			sim._watch_writing()
			return sim._writing == null, "write the world"):
		return false
	if not check(float(Saves.load_world(path).data.players[ids[1]].health) == 61.0, "the file holds the moment of the save"):
		return false
	# A save on the way out waits for the one that is running, and the last state wins.
	sim.save_soon()
	player.health = 33.0
	return check(sim.save() == OK and sim._writing == null, "save at once") \
		and check(float(Saves.load_world(path).data.players[ids[1]].health) == 33.0, "the last state stays in the file")

func until(ready: Callable, goal: String) -> bool:
	var limit := Time.get_ticks_msec() + PATIENCE_MS
	while not ready.call():
		if Time.get_ticks_msec() > limit:
			return check(false, goal)
		await process_frame
	return true

func check(condition: bool, message: String) -> bool:
	if not condition:
		printerr("HOST_LOAD_FAILED ", message)
		quit(1)
	return condition
