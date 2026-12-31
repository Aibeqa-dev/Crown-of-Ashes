extends RefCounted
## What is left of a building that falls: its people and its orders are let go, and its stores lie on the ground.

const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const GameOver = preload("res://scripts/game_over.gd")
const Places = preload("res://scripts/rare_places.gd")
const Fortifications = preload("res://scripts/fortifications.gd")
const RaidStats = preload("res://scripts/raid_statistics.gd")
const Traces = preload("res://scripts/battle_traces.gd")

var _simulation: WeakRef

func _init(simulation: RefCounted) -> void:
	_simulation = weakref(simulation)

func _damage_building(id: String, damage: float) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var building: Dictionary = sim.data.buildings[id]
	if building.type in Places.BLESSED and Places.has_boon(sim, "walls"):
		damage /= Places.BLESSED_STRENGTH
	building.hp = maxf(0.0, float(building.hp) - damage)
	if float(building.hp) > 0.0:
		RaidStats.building_hit(sim.data.first_raid, id, building, false)
		return "building_hit"
	_destroy_building(id, building)
	return "building_destroyed"

func _destroy_building(id: String, building: Dictionary, count_loss := true) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if count_loss:
		RaidStats.building_hit(sim.data.first_raid, id, building, true)
	for cell: Vector2i in Placement.building_cells(building):
		if sim.footprint.get(cell) == id:
			sim.footprint.erase(cell)
			sim.open_gate_cells.erase(cell)
	sim.yards.touch()
	sim._route_footprint_dirty = true
	sim._bridges_changed = true
	for group in [sim.data.players, sim.data.npcs]:
		for record: Dictionary in group.values():
			if record.get("fort_climb", {}).get("wall") == id:
				Fortifications.cancel_climb(sim, record)
				record.health = maxf(1.0, float(record.health) - 12.0)
			elif record.get("fort_stand") == id:
				Fortifications.descend(sim, record)
				record.health = maxf(1.0, float(record.health) - 12.0)
			if record.get("fort_order") == id:
				record.erase("fort_order")
	var owner: String = building.owner
	var owned: Array = sim.by_owner.get(owner, [])
	owned.erase(id)
	if owned.is_empty():
		sim.by_owner.erase(owner)
	sim.data.buildings.erase(id)
	if Fortifications.is_wall_deck(building) or Fortifications.has_gallery(building):
		_rescue_cut_off_heroes()
	if building.type == "settlement_center":
		if count_loss and _is_main_center(building):
			GameOver.declare(sim, owner)
			# The end of this step writes the finished world down.
			sim.last_save = -INF
		_update_settlement_after_destruction(owner, id, building)
	forget_building(id, owner, building.get("fence_line", ""))
	if count_loss:
		Traces.building_fell(sim, building)
	leave_goods(id, sim.position(building), building.stock)

## Losing one section can strand heroes on other intact sections. Keep them on decks
## with an alternate stair, otherwise let them down safely on the settlement side.
func _rescue_cut_off_heroes() -> void:
	var sim: RefCounted = _simulation.get_ref()
	for hero: Dictionary in sim.data.players.values():
		if not hero.has("fort_stand"):
			continue
		var deck: Dictionary = sim.data.buildings.get(hero.fort_stand, {})
		if not Fortifications.is_wall_deck(deck) and not Fortifications.has_gallery(deck):
			continue
		if Fortifications.has_exit(sim, hero.fort_stand):
			continue
		var home := Vector2i(int(hero.spawn_x), int(hero.spawn_y))
		var preferred: Vector2 = sim.position(sim.data.settlements[deck.owner]) if sim.data.settlements.has(deck.owner) else Vector2(home)
		if not Fortifications.descend(sim, hero, preferred):
			var landing: Vector2i = sim._clear_standing_cell(Vector2i(sim.position(hero).round()), home)
			hero.x = landing.x
			hero.y = landing.y
			hero.erase("fort_stand")
			hero.erase("fort_height")

## Nobody raids, serves or works at a building that is gone.
func forget_building(id: String, owner: String, fence_line := "") -> void:
	var sim: RefCounted = _simulation.get_ref()
	if sim.data.first_raid.get("target") == id:
		sim.data.first_raid.target = sim.altar_id(owner)
	_clear_building_assignments(id, owner, fence_line)

## The finished council yard that the settlement was founded on, neither an outpost hall nor a building site.
func _is_main_center(building: Dictionary) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var settlement: Dictionary = sim.data.settlements.get(building.owner, {})
	return building.type == "settlement_center" and not settlement.is_empty() and float(building.progress) >= 100.0 \
		and not sim.center_rebuild_required(building.owner) and sim.position(settlement) == sim.position(building)

func _update_settlement_after_destruction(owner: String, id: String, building: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var settlement: Dictionary = sim.data.settlements.get(owner, {})
	if settlement.is_empty():
		return
	if settlement.get("center_rebuild_site") == id:
		settlement.center_rebuild_site = ""
		return
	var lost: Vector2 = sim.position(building)
	if _is_main_center(building):
		settlement.center_rebuild_site = ""
		sim.worker_system.pause_construction(sim, owner)
	var outposts: Array = settlement.get("outposts", [])
	var surviving := outposts.filter(func(outpost: Dictionary) -> bool: return sim.position(outpost) != lost)
	if surviving.is_empty():
		settlement.erase("outposts")
	else:
		settlement.outposts = surviving

func _clear_building_assignments(id: String, owner: String, fence_line: String) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var line_finished: bool = not fence_line.is_empty() and sim.next_fence_segment(owner, fence_line).is_empty()
	for action: Dictionary in sim.intents.values():
		if action.get("work_on") == id or (line_finished and action.get("work_line") == fence_line):
			action.erase("work_on")
			action.erase("work_line")
	for player: Dictionary in sim.data.players.values():
		if player.get("home_building") == id:
			player.erase("home_building")
	sim.worker_system.construction_sites.erase(id)
	for resident_id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[resident_id]
		var route: Dictionary = sim.worker_system.routes.get(resident_id, {})
		var route_target: Variant = route.get("target")
		if route_target is String and route_target == id:
			if route.task == "auto_build":
				sim.worker_system.release_construction_helper(resident_id, npc)
			else:
				sim.worker_system.routes.erase(resident_id)
				if npc.get("state") == route.task:
					sim.worker_system.jobs.status(npc, "idle")
		if npc.get("home") == id:
			npc.erase("home")
			if not npc.get("arrived", true):
				_relocate_arriving_resident(resident_id, npc)
		if npc.get("priority_target") == id:
			sim.worker_system.priorities.clear(resident_id, npc)
		if npc.get("production", {}).get("station") == id:
			npc.erase("production")
			sim.worker_system.jobs.reset(resident_id)
		if npc.get("assist_target") == id:
			npc.erase("assist_target")
			sim.worker_system.jobs.reset(resident_id)
		_release_task(id, resident_id, npc)
		if npc.get("job_detail") == id:
			npc.job_detail = ""

## Residents stop carrying things to and from a store that is closed to them.
func release_store_tasks(id: String) -> void:
	var sim: RefCounted = _simulation.get_ref()
	for resident_id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[resident_id]
		for order: Dictionary in [npc.get("task", {}), npc.get("pending_task", {})]:
			# A craft order names its workshop as the source, and that is no store.
			if order.get("destination") == id or (order.get("source") == id and order.get("kind") != "craft"):
				_release_task(id, resident_id, npc)
				break

func _release_task(id: String, resident_id: String, npc: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var pending: Dictionary = npc.get("pending_task", {})
	if _task_targets_building(pending, id):
		npc.pending_task = {}
	var task: Dictionary = npc.get("task", {})
	if task.get("destination") == id:
		if task.get("auto_destination", false) or task.has("work_anchor"):
			task.destination = ""
			task.auto_destination = true
			sim.worker_system.jobs.reset(resident_id)
		else:
			_return_siege_cargo(id, resident_id, npc)
	if _task_targets_building(task, id):
		# A pending order can take over after the resident unloads any existing cargo.
		if npc.get("pending_task", {}).is_empty():
			sim.worker_system.clear_task(npc.owner, resident_id)
		else:
			sim.worker_system.jobs.reset(resident_id)
		for field: String in ["source", "target", "destination"]:
			if task.get(field) == id:
				task[field] = ""

func _task_targets_building(task: Dictionary, id: String) -> bool:
	return task.get("target") == id or task.get("source") == id or task.get("destination") == id

func _return_siege_cargo(building_id: String, resident_id: String, npc: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var jobs: RefCounted = sim.worker_system.jobs
	jobs.prepare(npc)
	jobs.clear_legacy_cargo(npc)
	jobs.unload_bag(npc, npc.bag, "", 0)
	var remainder: Dictionary = jobs.cargo_categories(npc).duplicate()
	npc.cargo.clear()
	npc.erase("cargo_durabilities")
	leave_goods("%s:%s" % [building_id, resident_id], sim.position(npc), remainder)

func _relocate_arriving_resident(id: String, npc: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var altar: String = sim.altar_id(npc.owner, sim.position(npc))
	if not altar.is_empty() and sim.worker_system.send_to(id, sim.entrance_of(sim.data.buildings[altar])):
		return
	sim.worker_system.routes.erase(id)
	npc.arrived = true
	npc.erase("arrival_x")
	npc.erase("arrival_y")
	sim.worker_system.jobs.status(npc, "idle")

func leave_goods(id: String, point: Vector2, stock: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	_scatter_siege_stock(point, stock)
	if Items.count(stock) > 0:
		sim.data.get_or_add("siege_loot", {})[id] = {"x": point.x, "y": point.y, "stock": stock}

func _scatter_siege_stock(point: Vector2, stock: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	for key: String in stock.keys():
		if sim.data.drops.size() >= sim.MAX_GROUND_PILES:
			return
		var item := key.get_slice("@", 0)
		var quantity := int(stock[key])
		if quantity <= 0 or item not in Items.STORABLE:
			stock.erase(key)
			continue
		var durability := Items.stock_durability(key)
		while quantity > 0 and sim.data.drops.size() < sim.MAX_GROUND_PILES:
			var moved := mini(quantity, Pack.STACK_LIMIT) if durability > 0 else quantity
			var drop := {"x": point.x, "y": point.y, "item": item, "qty": moved}
			if durability > 0:
				var wear := []
				wear.resize(moved)
				wear.fill(durability)
				drop.durabilities = wear
			sim.data.drops[sim.next_id("d")] = drop
			quantity -= moved
		if quantity == 0:
			stock.erase(key)
		else:
			stock[key] = quantity

func _retry_siege_loot() -> void:
	var sim: RefCounted = _simulation.get_ref()
	var pending: Dictionary = sim.data.get("siege_loot", {})
	for id: String in pending.keys():
		if sim.data.drops.size() >= sim.MAX_GROUND_PILES:
			return
		var parcel: Dictionary = pending[id]
		_scatter_siege_stock(sim.position(parcel), parcel.stock)
		if parcel.stock.is_empty():
			pending.erase(id)
