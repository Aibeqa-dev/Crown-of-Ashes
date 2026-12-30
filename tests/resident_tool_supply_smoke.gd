extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const WorldView = preload("res://World3D.tscn")
const OWNER_KEY := "abababababababababababababababababababababababab"
const BRANCH := Vector2i(3, 6)
const LOOSE_STONE := Vector2i(4, 6)
const TREE := Vector2i(7, 7)
const ROCK := Vector2i(8, 8)
const OUTSIDE_BRANCH := Vector2i(25, 0)

class SupplyWorld extends World:
	var sources := {}

	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(cell: Vector2i) -> String:
		return str(sources.get(cell, {}).get("kind", ""))

	func resource_amount(cell: Vector2i, kind: String) -> int:
		return int(sources[cell].quantity) if resource_at(cell) == kind else 0

	func add(cell: Vector2i, kind: String, quantity: int) -> void:
		sources[cell] = {"kind": kind, "quantity": quantity}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not _test_axe() or not _test_axe_from_log() or not _test_pickaxe() or not _test_legacy_stone() or not _test_clay():
		quit(1)
		return
	print("RESIDENT_TOOL_SUPPLY_OK starter tools, quarry orders, ground pickup, legacy source, clay, Chop and Mine")
	quit(0)

func _test_axe() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var world: SupplyWorld = fixture.world
	var npc: Dictionary = fixture.npc
	world.add(LOOSE_STONE, "loose_stone", 2)
	world.add(BRANCH, "branch", 4)
	world.add(TREE, "wood", 3)
	if not _check(game.command(1, "resident_gear", [fixture.id, false]) == "gear_disabled"
			and game.command(1, "resident_task", [fixture.id, {"kind": "gather", "item": "log", "amount": 2}]) == "task_assigned",
			"assign the two-log order with automatic equipment disabled"):
		return false
	_advance(game, 10)
	if not _check(npc.tool.is_empty() and npc.task.done == 0
			and game.resource_left(LOOSE_STONE, "loose_stone") == 2 and game.resource_left(BRANCH, "branch") == 4,
			"disabled automatic equipment leaves reachable ingredients alone"):
		return false

	world.sources.erase(BRANCH)
	world.add(OUTSIDE_BRANCH, "branch", 3)
	if not _check(game.command(1, "resident_gear", [fixture.id, true]) == "gear_enabled",
			"enable automatic equipment for the existing order"):
		return false
	_advance(game, 15)
	if not _check(npc.tool.is_empty() and npc.task.done == 0 and game.resource_left(OUTSIDE_BRANCH, "branch") == 3,
			"ingredients outside the 24-cell work area are untouched"):
		return false

	world.add(BRANCH, "branch", 4)
	if not _until(game, func() -> bool: return npc.get("swing", false), 80, "make the axe and swing at the tree") \
			or not _check_work_clip(fixture, &"Chop") or not _check_work_clip(fixture, &"Chop", "axe_2"):
		return false
	if not _until(game, func() -> bool: return npc.job_status == "completed", 80,
			"finish the existing order after local branches become available"):
		return false
	return _check(npc.tool == "axe" and npc.last_task.done == 2 and fixture.stock.get("log") == 2
			and game.resource_left(BRANCH, "branch") == 1 and game.resource_left(OUTSIDE_BRANCH, "branch") == 3,
			"make an axe using only three local branches and deliver exactly two logs")

func _test_axe_from_log() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var world: SupplyWorld = fixture.world
	var npc: Dictionary = fixture.npc
	fixture.stock.log = 1
	world.add(LOOSE_STONE, "loose_stone", 2)
	world.add(TREE, "wood", 3)
	if not _check(game.command(1, "resident_task", [fixture.id, {"kind": "gather", "item": "log", "amount": 2}]) == "task_assigned",
			"assign logging where wood must come from an existing log"):
		return false
	if not _until(game, func() -> bool: return npc.job_status == "completed", 80, "make an axe from processed wood and loose stone"):
		return false
	return _check(npc.tool == "axe" and npc.last_task.done == 2 and fixture.stock.get("log") == 2,
			"use the spare log for the axe and deliver exactly two newly felled logs")

func _test_pickaxe() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var world: SupplyWorld = fixture.world
	var npc: Dictionary = fixture.npc
	world.add(BRANCH, "branch", 4)
	world.add(LOOSE_STONE, "loose_stone", 9)
	world.add(TREE, "wood", 3)
	var task := {"kind": "gather", "item": "stone", "amount": 2}
	if not _check(game.command(1, "resident_task", [fixture.id, task]) == "task_assigned",
			"assign the ordinary stone order with no tools or stock"):
		return false
	var jobs: RefCounted = game.worker_system.jobs
	jobs.gather_targets[fixture.id] = LOOSE_STONE
	_advance(game, 3)
	if not _check(npc.task.get("done", -1) == 0 and game.resource_left(LOOSE_STONE, "loose_stone") == 9,
			"reject loose stone as a cached target or a fallback when no quarry exists"):
		return false
	world.add(ROCK, "stone", 5)
	if not _until(game, func() -> bool: return npc.tool == "axe", 70, "make a starter axe"):
		return false
	if not _check(npc.task.done == 0 and fixture.stock.is_empty(), "tool ingredients do not count toward the order"):
		return false
	if not _until(game, func() -> bool: return npc.tool == "pickaxe", 80, "fell a tree, process wood and make a pickaxe"):
		return false
	if not _check(game.drop_materials(Vector2(4, 5), {"stone": 6}), "place a competing ground stack"):
		return false
	var pile: String = game.data.drops.keys().back()
	var key := Sim.cell_key(ROCK)
	if not _until(game, func() -> bool: return int(game.data.deposits.get(key, {}).get("mine_hits_left", 0)) > 0,
			30, "strike the quarry with the pickaxe") or not _check_work_clip(fixture, &"Mine"):
		return false
	if not _until(game, func() -> bool: return npc.job_status == "completed", 30, "deliver exactly two quarried stones"):
		return false
	if not _check(npc.last_task.done == 2 and fixture.stock.get("stone") == 2 and Jobs.bag_count(npc.bag, "wood") == 1
			and game.resource_left(ROCK, "stone") == 0 and game.resource_left(LOOSE_STONE, "loose_stone") == 2
			and int(game.data.drops[pile].qty) == 6, "consume loose stone only for tools and leave the ground stack untouched"):
		return false
	game.advance(0.5)
	if not _check(game.command(1, "resident_task", [fixture.id, {"kind": "pickup", "item": "stone", "source": pile, "amount": 1}]) == "task_assigned",
			"assign the explicit ground pickup order"):
		return false
	return _until(game, func() -> bool: return npc.job_status == "completed", 30, "deliver the stone from ground pickup") \
		and _check(fixture.stock.stone == 3 and int(game.data.drops[pile].qty) == 5, "pickup uses the selected stack and its own quota")

func _test_legacy_stone() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var world: SupplyWorld = fixture.world
	world.add(LOOSE_STONE, "loose_stone", 2)
	world.add(ROCK, "stone", 5)
	var legacy := {"kind": "gather", "item": "stone", "source": "loose_stone", "destination": fixture.chest, "amount": 1}
	if not _check(game.command(1, "resident_task", [fixture.id, legacy]) == "task_assigned" and game.save() == OK,
			"save an explicit legacy loose-stone order"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(1848, game.save_path).is_empty(), "reload the legacy order"):
		return false
	restored.world = world
	restored.last_save = INF
	var npc: Dictionary = restored.data.npcs[fixture.id]
	if not _until(restored, func() -> bool: return npc.job_status == "completed", 30, "complete the old order from its explicit source"):
		return false
	return _check(npc.last_task.source == "loose_stone" and npc.last_task.destination == fixture.chest
		and restored.data.buildings[fixture.chest].stock.stone == 1 and restored.resource_left(ROCK, "stone") == 5,
		"preserve the explicit source and destination through reload")

func _test_clay() -> bool:
	var fixture := _village()
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var world: SupplyWorld = fixture.world
	var npc: Dictionary = fixture.npc
	world.add(ROCK, "clay", 4)
	if not _check(game.command(1, "resident_task", [fixture.id, {"kind": "gather", "item": "clay", "amount": 1}]) == "task_assigned",
			"assign clay extraction"):
		return false
	_advance(game, 3)
	if not _check(npc.task.done == 0 and game.resource_left(ROCK, "clay") == 4, "clay requires a shovel"):
		return false
	Pack.add_with_durability(npc.bag, "iron_shovel", 3)
	return _until(game, func() -> bool: return npc.job_status == "completed", 30, "equip the iron shovel and deliver clay") \
		and _check(npc.tool == "iron_shovel" and Jobs.weapon_remaining(npc) == 2
			and fixture.stock.clay == 1 and game.resource_left(ROCK, "clay") == 3,
			"clay extraction takes only the requested amount and wears the shovel once")

func _check_work_clip(fixture: Dictionary, clip: StringName, tool_variant := "") -> bool:
	var game: RefCounted = fixture.game
	var view := WorldView.instantiate()
	root.add_child(view)
	view.setup(fixture.world)
	view.set_process(false)
	view.snap_focus(Sim.position(fixture.npc))
	game.refresh_spatial()
	var frame: Dictionary = game.snapshot(fixture.owner)
	if not tool_variant.is_empty() and frame.npcs.has(fixture.id):
		frame.npcs[fixture.id].tool = tool_variant
	view.set_snapshot(frame, fixture.owner)
	var entity: Dictionary = view._entities.get("npcs:" + fixture.id, {})
	var animation: AnimationPlayer = entity.get("animation")
	var actual: StringName = animation.current_animation if animation != null else &""
	var played := actual == clip and animation.is_playing()
	view.free()
	return _check(played, "the resident's actual swing plays %s, got %s (visible snapshot: %s, model: %s)" % [
		clip, actual, frame.npcs.has(fixture.id), entity.get("spec", "")])

func _village() -> Dictionary:
	var game := Sim.new()
	if not _check(game.open(1848, "user://resident-tool-supply-%d.json" % Time.get_ticks_usec()).is_empty(),
			"open an isolated supply world"):
		return {}
	var world := SupplyWorld.new(1848)
	game.world = world
	game.last_save = INF
	var owner := game.login(1, OWNER_KEY, "Supply owner")
	var center := _building(game, owner, "settlement_center", Vector2i.ZERO)
	var chest := _building(game, owner, "warehouse", Vector2i(-2, 5))
	var entrance := game.entrance_of(game.data.buildings[center])
	game.data.players[owner].merge({"x": entrance.x, "y": entrance.y}, true)
	var start := Vector2i(4, 5)
	game.send_rescued_resident(game.settlement_owner(owner), {"name": "Supply resident"}, "", start, start)
	game.advance(0.25)
	var id: String = game.data.npcs.keys()[0]
	return {"game": game, "world": world, "owner": owner, "chest": chest, "id": id, "npc": game.data.npcs[id],
		"stock": game.data.buildings[chest].stock}

func _building(game: RefCounted, owner: String, kind: String, cell: Vector2i) -> String:
	var id: String = game.place_building(game.settlement_owner(owner), kind, cell, {})
	var building: Dictionary = game.data.buildings[id]
	building.progress = 100.0
	game.building_finished(building)
	return id

func _advance(game: RefCounted, seconds: int) -> void:
	for frame in seconds * 4:
		game.advance(0.25)

func _until(game: RefCounted, predicate: Callable, seconds: int, label: String) -> bool:
	for frame in seconds * 4:
		if predicate.call():
			return true
		game.advance(0.25)
	return _check(predicate.call(), label)

func _check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("RESIDENT_TOOL_SUPPLY_FAILED ", label)
	return condition
