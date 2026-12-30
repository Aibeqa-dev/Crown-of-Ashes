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
	if not check_corner():
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("SHORE_BUILD_SMOKE_OK marsh, fence ends at the water, price on land, open water refused, a corner by the water built from inside by the hero and by a resident")
	quit(0)

## Water on two sides and finished walls on the other two leave only the inner corner to stand on.
func check_corner() -> bool:
	var corner := NONE
	var inward := Vector2i.ZERO
	var bounds: Rect2i = sim.world.map_bounds()
	for y in range(bounds.position.y + 4, bounds.end.y - 4):
		for x in range(bounds.position.x + 4, bounds.end.x - 4):
			for side: Vector2i in Placement.CORNERS:
				if corner == NONE and is_shore_corner(Vector2i(x, y), side):
					corner = Vector2i(x, y)
					inward = side
	if not check(corner != NONE, "find a corner by the water"):
		return false
	var beside: Array[Vector2i] = [corner + Vector2i(inward.x, 0), corner + Vector2i(0, inward.y)]
	Pack.add(player.bag, "wood", 40)
	Pack.add(player.bag, "log", 20)
	for by_resident: bool in [false, true]:
		stand(corner + inward)
		var sections: Array[String] = []
		# The corner goes last the second time: the walls beside it already stand.
		for cell: Vector2i in ([corner] + beside if not by_resident else beside + [corner]):
			if not check(act("build", ["wood_fence", cell]) == "placed", "place a section of the corner"):
				return false
			sections.append(sim.footprint[cell])
			if cell != corner:
				sim.data.buildings[sim.footprint[cell]].progress = 100.0
		var id: String = sim.footprint[corner]
		# Off the middle of the cell, so the straight line to the corner section clips a wall.
		player.x += inward.x * 0.45
		player.y -= inward.y * 0.3
		if by_resident:
			var npc := {"owner": sim.settlement_owner(owner), "name": "Житель", "x": corner.x + inward.x * 2, "y": corner.y + inward.y * 2,
				"health": 100.0, "role": "idle", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
			sim.data.npcs[sim.next_id("n")] = npc
		elif not check(act("work", [id]) == "working", "the hero works on the corner from inside"):
			return false
		for _step in 160:
			player.health = 100.0
			sim.advance(0.25)
		if not check(float(sim.data.buildings[id].progress) >= 100.0, "the corner is finished by the %s" % ("resident" if by_resident else "hero")):
			return false
		stand(corner + inward * 3)
		if not check(act("work", [id]) == "near_entrance", "the corner is out of reach from further away"):
			return false
		stand(corner + inward)
		for section in sections:
			if not check(act("demolish", [section]).begins_with("demolished"), "clear the corner again"):
				return false
	return true

func is_shore_corner(cell: Vector2i, inward: Vector2i) -> bool:
	if not sim.world.is_swimmable(cell - Vector2i(inward.x, 0)) or not sim.world.is_swimmable(cell - Vector2i(0, inward.y)):
		return false
	for x in 4:
		for y in 4:
			var spot := cell + Vector2i(inward.x * x, inward.y * y)
			if not sim.can_build_at(spot, false) or sim.is_obstacle(spot):
				return false
	return true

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
