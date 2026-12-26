extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const KEY := "abababababababababababababababababababababababab"
const CHEST_CELL := Vector2i(5, 4)
const TREE := Vector2i(-9, 9)

class FlatWorld extends World:
	var trees := {}

	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(cell: Vector2i) -> String:
		return "wood" if trees.has(cell) else ""

	func resource_amount(cell: Vector2i, kind: String) -> int:
		return 3 if kind == "wood" and trees.has(cell) else 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for blocker: String in ["no_resource", "missing_materials", "missing_tool", "destination_full", "waiting_storage"]:
		if not _check_waiting_helper(blocker, blocker == "missing_tool"):
			quit(1)
			return
	if not _check_active_order():
		quit(1)
		return
	print("AUTO_BUILD_WAIT_OK zero/partial chest, five waiting statuses, old quota resumed, active order preserved")
	quit(0)

func _fixture(has_storage: bool) -> Dictionary:
	var game := Sim.new()
	if not _expect(game.open(1848, "user://waiting-auto-build-%d.json" % Time.get_ticks_usec()).is_empty(), "open isolated village"):
		return {}
	var world := FlatWorld.new(1848)
	game.world = world
	game.last_save = INF
	var owner := game.login(1, KEY, "Owner")
	var player: Dictionary = game.data.players[owner]
	var center := _built(game, owner, "settlement_center", Vector2i.ZERO)
	var center_entry := game.entrance_of(game.data.buildings[center])
	player.merge({"x": center_entry.x, "y": center_entry.y}, true)
	var storage := _built(game, owner, "warehouse", Vector2i(-2, 5)) if has_storage else ""
	var point := Vector2i(2, 8)
	game.send_rescued_resident(game.settlement_owner(owner), {"name": "Waiting helper"}, "", point, point)
	game.advance(0.25)
	var id: String = game.data.npcs.keys()[0]
	return {"game": game, "world": world, "id": id, "npc": game.data.npcs[id], "player": player, "storage": storage}

func _built(game: RefCounted, owner: String, kind: String, cell: Vector2i) -> String:
	var id: String = game.place_building(game.settlement_owner(owner), kind, cell, {})
	game.data.buildings[id].progress = 100.0
	game.building_finished(game.data.buildings[id])
	return id

func _site(game: RefCounted, fixture: Dictionary) -> String:
	for item: String in Sim.BUILDINGS.warehouse.cost():
		Pack.add(fixture.player.bag, item, int(Sim.BUILDINGS.warehouse.cost()[item]))
	var result: String = game.command(1, "build", ["warehouse", CHEST_CELL])
	if not _expect(result == "placed", "player issues paid chest placement (%s)" % result):
		return ""
	return str(game.footprint[CHEST_CELL])

func _quota(game: RefCounted, npc_id: String) -> bool:
	return _expect(game.command(1, "resident_task", [npc_id, {"kind": "gather", "item": "log", "amount": 2}]) == "task_assigned",
		"assign two-log quota through normal command")

func _check_waiting_helper(blocker: String, player_starts: bool) -> bool:
	var fixture := _fixture(blocker != "waiting_storage")
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var npc: Dictionary = fixture.npc
	var world: FlatWorld = fixture.world
	if blocker in ["missing_tool", "missing_materials"]:
		world.trees[TREE] = true
	else:
		npc.tool = "axe"
	if blocker == "missing_tool":
		if not _expect(game.command(1, "resident_gear", [fixture.id, false]) == "gear_disabled", "force missing tool without extra production"):
			return false
	if blocker == "destination_full":
		var storage: Dictionary = game.data.buildings[fixture.storage]
		storage.stock.stone = game.resident_storage_capacity(storage)
	if not _quota(game, fixture.id):
		return false
	if not _until(game, func() -> bool: return npc.job_status == blocker, 12, "reach blocked status %s (actual %s)" % [blocker, npc.job_status]):
		return false
	var prior_task: Dictionary = npc.task.duplicate(true)
	var site := _site(game, fixture)
	if site.is_empty():
		return false
	var chest: Dictionary = game.data.buildings[site]
	if not _expect(float(chest.progress) == 0.0, "%s initially places a zero-percent chest" % blocker):
		return false
	if player_starts:
		var entrance: Vector2i = game.entrance_of(chest)
		fixture.player.merge({"x": entrance.x, "y": entrance.y}, true)
		if not _expect(game.command(1, "work", [site]) == "working", "player starts chest while resident still lacks tool"):
			return false
		game.advance(0.25)
		if not _expect(float(chest.progress) > 0.0 and float(chest.progress) < 50.0, "player completes only a fraction"):
			return false
		if not _expect(game.command(1, "work_stop", []) == "work_stopped", "player releases manual construction"):
			return false
	if not _until(game, func() -> bool: return float(chest.progress) == 100.0, 40, "%s resident completes chest without intervention (progress %.1f)" % [blocker, chest.progress]):
		return false
	if not _expect(npc.task.item == prior_task.item and npc.task.amount == prior_task.amount and npc.task.done == prior_task.done and npc.task.work_anchor == prior_task.work_anchor, "%s preserves the resource assignment across construction" % blocker):
		return false
	if blocker in ["missing_tool", "missing_materials"]:
		npc.tool = "axe"
	if blocker == "destination_full":
		game.data.buildings[fixture.storage].stock.clear()
	world.trees[TREE] = true
	if not _until(game, func() -> bool: return npc.job_status == "completed" and int(npc.get("last_task", {}).get("done", 0)) == 2, 50, "%s resumes and finishes exactly two logs" % blocker):
		return false
	return true

func _check_active_order() -> bool:
	var fixture := _fixture(true)
	if fixture.is_empty():
		return false
	var game: RefCounted = fixture.game
	var npc: Dictionary = fixture.npc
	var world: FlatWorld = fixture.world
	npc.tool = "axe"
	world.trees[TREE] = true
	if not _quota(game, fixture.id):
		return false
	if not _until(game, func() -> bool: return game.worker_system.jobs.routes.has(fixture.id), 12, "resident begins an actual timber route"):
		return false
	var site := _site(game, fixture)
	if site.is_empty():
		return false
	var chest: Dictionary = game.data.buildings[site]
	for step in 200:
		if int(npc.get("last_task", {}).get("done", 0)) == 2:
			break
		if not _expect(game.worker_system.routes.get(fixture.id, {}).get("task") != "auto_build" and float(chest.progress) == 0.0,
			"active resource task does not get reassigned to construction"):
			return false
		game.advance(0.25)
	return _until(game, func() -> bool: return float(chest.progress) == 100.0 and int(npc.get("last_task", {}).get("done", 0)) == 2, 60,
		"after delivering exact quota, free resident takes queued site")

func _until(game: RefCounted, predicate: Callable, seconds: int, detail: String) -> bool:
	for step in seconds * 4:
		if predicate.call():
			return true
		game.advance(0.25)
	return _expect(predicate.call(), detail)

func _expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("AUTO_BUILD_WAIT_FAILED ", detail)
	return ok
