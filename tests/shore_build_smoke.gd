extends SceneTree

## Building beside the water: any visible land will do, and a fence drawn into the water ends at its edge.

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const NONE := Vector2i(1000000, 1000000)
const LENGTH := 4

var sim: RefCounted
var owner: String
var player: Dictionary
var save_path := "user://shore-build-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	sim = Sim.new()
	if not check(sim.open(1848, save_path).is_empty(), "start a fresh world"):
		return
	owner = sim.login(1, "shore-build-owner", "Builder")
	player = sim.data.players[owner]
	var altar: String = sim.place_building(sim.settlement_owner(owner), "settlement_center", Vector2i(player.spawn_x, player.spawn_y), {})
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	if not check(Pack.add(player.bag, "wood", 40) == 40 and Pack.add(player.bag, "log", 20) == 20, "carry the materials"):
		return

	var marsh := NONE
	var bank := NONE
	var bounds: Rect2i = sim.world.map_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			# Bridges and fords carry people, but they stay water that nobody builds on.
			var crossing: bool = sim.world.is_bridged(cell) or sim.world.is_ford(cell)
			if not check(sim.world.is_buildable(cell) == (sim.world.is_walkable(cell) and not crossing), "ground that can be walked can be built on"):
				return
			if marsh == NONE and sim.world.terrain(cell) == "swamp" and free_line(cell, 1):
				marsh = cell
			if bank == NONE and free_line(cell, 2) and range(2, LENGTH).all(func(step: int) -> bool:
					return sim.world.is_swimmable(cell + Vector2i.RIGHT * step)):
				bank = cell
	if not check(marsh != NONE and bank != NONE, "find a marsh and a bank"):
		return

	stand(marsh + Vector2i.LEFT)
	if not check(act("build", ["wood_fence", marsh]) == "placed", "build in the marsh"):
		return

	stand(bank + Vector2i.LEFT)
	var before := int(Pack.summary(player.bag).wood)
	var end := bank + Vector2i.RIGHT * (LENGTH - 1)
	if not check(act("fence_line", ["wood_fence", [bank, end], true]) == "fence_placed:2", "the fence ends at the water"):
		return
	if not check(sim.footprint.has(bank) and sim.footprint.has(bank + Vector2i.RIGHT) and not sim.footprint.has(bank + Vector2i.RIGHT * 2),
			"nothing stands in the water"):
		return
	var price: Dictionary = Placement.fence_cost("wood_fence", 2)
	if not check(before - int(Pack.summary(player.bag).wood) == int(price.wood), "pay only for the sections on land"):
		return
	if not check(act("fence_line", ["wood_fence", [bank + Vector2i.RIGHT * 2, end], true]) == "terrain", "a line of water is refused"):
		return
	if not check(act("build", ["wood_fence", end]) == "terrain", "a single section in the water is refused"):
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("SHORE_BUILD_SMOKE_OK marsh, fence ends at the water, price on land, open water refused")
	quit(0)

func free_line(cell: Vector2i, length: int) -> bool:
	if not sim.can_move(Vector2(cell + Vector2i.LEFT)):
		return false
	return range(length).all(func(step: int) -> bool:
		return sim.can_build_at(cell + Vector2i.RIGHT * step, false) and sim.can_move(Vector2(cell + Vector2i.RIGHT * step)))

func stand(cell: Vector2i) -> void:
	player.x = float(cell.x)
	player.y = float(cell.y)

func act(verb: String, args: Array) -> String:
	sim.advance(0.4)
	var answer: String = sim.command(1, verb, args)
	if answer not in ["placed", "terrain"] and not answer.begins_with("fence_placed"):
		print(verb, " ", args, " -> ", answer)
	return answer

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("SHORE_BUILD_SMOKE_FAILED ", label)
		quit(1)
	return condition
