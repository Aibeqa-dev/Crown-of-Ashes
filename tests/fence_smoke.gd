extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const KEY := "fence-smoke-owner"
const NONE := Vector2i(1000000, 1000000)

var sim: RefCounted
var owner: String
var player: Dictionary
var save_path := "user://fence-smoke-%d.json" % Time.get_ticks_usec()
var center: Vector2i

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	sim = Sim.new()
	if not check(sim.open(1848, save_path).is_empty(), "start a fresh world"):
		return
	owner = sim.login(1, KEY, "Строитель")
	player = sim.data.players[owner]
	center = Vector2i(player.spawn_x, player.spawn_y)
	var altar: String = sim.place_building(sim.settlement_owner(owner), "settlement_center", center, {})
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	var corner := fence_corner()
	if not check(corner != NONE, "find an L-shaped row on clear connected land"):
		return
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.DOWN, Vector2i.RIGHT]:
		var cell := corner + offset
		Pack.add(player.bag, "wood", 2)
		Pack.add(player.bag, "log", 1)
		if not check(stand_beside(cell), "reach the next fence tile"):
			return
		if not check(action("build", ["wood_fence", cell]) == "placed", "place a neighboring wood fence at " + str(cell)):
			return
		var id: String = sim.footprint[cell]
		if not check(action("work", [id]) == "working", "manual work starts beside a fence"):
			return
		until_finished(id, "wood_fence")
		if not check(float(sim.data.buildings[id].progress) == 100.0 and not sim.can_move(Vector2(cell)),
				"finished wood fence blocks the tile"):
			return
	var fence: String = sim.footprint[corner]
	if not check(stand_beside(corner), "stand at a free side of the joined fence"):
		return
	if not check(action("build", ["stone_fence", corner + Vector2i.LEFT]) == "denied", "stone fence can only be obtained by upgrade"):
		return
	if not check(action("upgrade_fence", [fence]) == "cost", "reject an upgrade without materials"):
		return
	var price: Dictionary = sim.BUILDINGS.stone_fence.cost()
	for item: String in price:
		Pack.add(player.bag, item, int(price[item]))
	if not check(action("upgrade_fence", [fence]) == "fence_upgrade_started", "pay and start an in-place stone upgrade"):
		return
	for item: String in price:
		if not check(int(Pack.summary(player.bag)[item]) == 0, "charge " + item + " once"):
			return
	if not check(action("work", [fence]) == "working", "work on the paid upgrade"):
		return
	sim.advance(0.65)
	if not check(action("work_stop") == "work_stopped", "pause the in-place improvement"):
		return
	var progress := float(sim.data.buildings[fence].upgrade_progress)
	if not check(progress > 0.0 and progress < 100.0 and not sim.can_move(Vector2(corner)), "the wood fence remains solid while partially upgraded"):
		return
	if not check(sim.save() == OK, "save the paid and paused work"):
		return
	sim = Sim.new()
	if not check(sim.open(0, save_path).is_empty(), "reload fence layout and partial upgrade"):
		return
	owner = sim.login(1, KEY, "Строитель")
	player = sim.data.players[owner]
	if not check(sim.footprint[corner] == fence and is_equal_approx(float(sim.data.buildings[fence].upgrade_progress), progress),
			"reload the same fence ID and progress"):
		return
	if not check(action("work", [fence]) == "working", "resume without paying again"):
		return
	until_finished(fence, "stone_fence")
	var building: Dictionary = sim.data.buildings[fence]
	if not check(building.type == "stone_fence" and building.hp == sim.BUILDINGS.stone_fence.hit_points
			and sim.footprint[corner] == fence and not sim.can_move(Vector2(corner)), "finish stone with upgraded toughness on the same tile"):
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("FENCE_SMOKE_OK two axes, blocked tile, upgrade cost once, pause and reload, stone durability")
	quit(0)

func fence_corner() -> Vector2i:
	for x in range(-5, 6):
		for y in range(-5, 6):
			var candidate := center + Vector2i(x, y)
			var cells := [candidate, candidate + Vector2i.DOWN, candidate + Vector2i.RIGHT]
			if Placement.entrance_of(sim.data.buildings[sim.footprint[center]]) in cells:
				continue
			if cells.all(func(cell: Vector2i) -> bool: return sim.can_build_at(cell, false)) \
					and sim.can_move(Vector2(candidate + Vector2i.LEFT)) and sim.can_move(Vector2(candidate + Vector2i.UP)):
				return candidate
	return NONE

func stand_beside(cell: Vector2i) -> bool:
	for dir: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		var point := Vector2(cell + dir)
		if sim.can_move(point):
			player.x = point.x
			player.y = point.y
			return true
	return false

func until_finished(id: String, kind: String) -> void:
	for step in 32:
		var building: Dictionary = sim.data.buildings[id]
		if building.type == kind and float(building.progress) == 100.0:
			return
		sim.advance(0.25)

func action(verb: String, args: Array = []) -> String:
	sim.advance(0.4)
	return sim.command(1, verb, args)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("FENCE_SMOKE_FAILED ", label)
		quit(1)
	return condition
