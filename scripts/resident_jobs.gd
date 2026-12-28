extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Farm = preload("res://scripts/station_work.gd")
const Wildlife = preload("res://scripts/wildlife_catalog.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const KINDS := ["pickup", "gather", "transfer", "farm", "hunt", "craft", "build_assist", "guard"]
const QUOTA_KINDS := ["pickup", "gather", "transfer", "hunt"]
const DEFAULT_STORAGE_KINDS := ["pickup", "gather", "hunt"]
const HUNT_TOOLS := ["stone_knife", "stone_sword", "axe", "iron_knife", "iron_sword"]
const WORK_RADIUS := 24
const WORK_ROUTE_NODES := (2 * WORK_RADIUS + 1) * (2 * WORK_RADIUS + 1)
const COLLECT_IN_BATCHES := ["pickup", "gather", "hunt"]
const CRAFT_SECONDS := 1.25
const GEAR_RETRY := 3.0
const NEIGHBORS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const TOOL_SWINGS := {"axe": 36, "pickaxe": 40, "iron_pickaxe": 80}

var routes := {}
var claims := {}
var retry_at := {}
var gear_retry_at := {}
var gather_targets := {}
var gear_targets := {}

func prepare(npc: Dictionary) -> void:
	if not npc.has("auto_gear"):
		npc.auto_gear = true
	if npc.has("job_status") and npc.has("cargo") and npc.has("task"):
		return
	npc.merge({"bag": Pack.new_bag(), "task": {}, "pending_task": {}, "cargo": {}, "tool": "",
		"clothing": "", "job_status": "idle", "working": false})

func clear_legacy_cargo(npc: Dictionary) -> void:
	var carried := int(npc.get("carried", 0))
	if carried > 0:
		var item: String = npc.get("carried_item", "wood")
		npc.cargo[item] = int(npc.cargo.get(item, 0)) + carried
		npc.carried = 0

func assign(sim: RefCounted, owner: String, id: String, payload: Dictionary) -> String:
	var npc := own_resident(sim, owner, id)
	if npc.is_empty():
		return "denied"
	if payload.get("kind") == "guard" and not sim.has_completed_building(owner, "watchtower"):
		return "prerequisite"
	var task := validate(sim, owner, id, payload)
	if task.is_empty():
		return "invalid_task"
	clear_legacy_cargo(npc)
	if amount(npc.cargo) > 0 or npc.has("production"):
		npc.pending_task = task
		if not npc.has("production"):
			status(npc, "unloading")
		reset(id)
		return "task_pending"
	activate(id, npc, task, "idle")
	return "task_assigned"

func cancel(sim: RefCounted, owner: String, id: String) -> String:
	var npc := own_resident(sim, owner, id)
	if npc.is_empty():
		return "denied"
	clear_legacy_cargo(npc)
	if amount(npc.cargo) > 0 or npc.has("production"):
		npc.pending_task = {"kind": "cancel"}
		if not npc.has("production"):
			status(npc, "unloading")
		reset(id)
		return "task_pending"
	activate(id, npc, {}, "cancelled")
	return "task_cancelled"

func set_auto_gear(sim: RefCounted, owner: String, id: String, enabled: bool) -> String:
	var npc := own_resident(sim, owner, id)
	if npc.is_empty():
		return "denied"
	npc.auto_gear = enabled
	var batch: Dictionary = npc.get("production", {})
	if not enabled and batch.get("gear", false) and batch.get("recipient") == id:
		npc.erase("production")
	npc.erase("gear_request")
	npc.erase("gear_status")
	reset(id)
	return "gear_enabled" if enabled else "gear_disabled"

func own_resident(sim: RefCounted, owner: String, id: String) -> Dictionary:
	var npc: Dictionary = sim.data.npcs.get(id, {})
	if npc.is_empty() or npc.owner != owner or npc.has("fighter") or not npc.get("arrived", true):
		return {}
	prepare(npc)
	return npc

func validate(sim: RefCounted, owner: String, id: String, payload: Dictionary) -> Dictionary:
	for key in ["kind", "item", "mode", "source", "destination", "target"]:
		var value: Variant = payload.get(key, "")
		if not value is String or value.length() > 80:
			return {}
	var kind: String = payload.get("kind", "")
	var item: String = payload.get("item", "")
	var source: String = payload.get("source", "")
	var destination: String = payload.get("destination", "")
	var target: String = payload.get("target", "")
	var mode: String = payload.get("mode", "")
	if kind not in KINDS or not integer(payload.get("amount", 1), 1, 10000):
		return {}
	var resource_order := kind in ["gather", "hunt"]
	var radius: Variant = payload.get("radius", WORK_RADIUS if resource_order else 20)
	if not integer(radius, 1, 48):
		return {}
	var center := nearest_work_anchor(sim, sim.data.npcs[id]) if resource_order \
		else cell_of(sim.data.settlements.get(owner, sim.data.npcs[id]))
	var cell: Variant = payload.get("cell", [center.x, center.y])
	if cell is Vector2i:
		cell = [cell.x, cell.y]
	if not cell is Array or cell.size() != 2 or not integer(cell[0], -1000000, 1000000) or not integer(cell[1], -1000000, 1000000):
		return {}
	if not resource_order and center.distance_to(Vector2i(int(cell[0]), int(cell[1]))) > 128.0:
		return {}
	if not destination.is_empty() and storage(sim, owner, destination).is_empty():
		var recipient: Dictionary = sim.data.npcs.get(destination, {})
		if kind != "craft" or recipient.get("owner") != owner or not recipient.get("arrived", true):
			return {}
	if kind in QUOTA_KINDS:
		mode = "quota" if mode.is_empty() else mode
		if mode not in ["quota", "maintain"] or Pack.stack_limit(item) <= 0:
			return {}
	match kind:
		"pickup":
			if not source.is_empty() and sim.data.drops.get(source, {}).get("item") != item:
				return {}
		"gather":
			if not resource_exists(item, source):
				return {}
		"transfer":
			if storage(sim, owner, source).is_empty() or destination.is_empty() or destination == source:
				return {}
		"hunt":
			if not hunt_exists(item, source):
				return {}
		"farm":
			mode = "cycle" if mode.is_empty() else mode
			if mode not in ["cycle", "plant", "harvest"] or not Farm.CROPS.has(item) or building_of(sim, owner, target, ["garden"]).is_empty():
				return {}
		"craft":
			if not Pack.RECIPES.has(item):
				return {}
			var stations := Pack.recipe_stations(item)
			if not source.is_empty() and (stations.is_empty() or building_of(sim, owner, source, stations).is_empty()):
				return {}
		"build_assist":
			var site: Dictionary = sim.data.buildings.get(target, {})
			if not target.is_empty() and (site.get("owner") != owner or float(site.get("progress", 100.0)) >= 100.0):
				return {}
	var task := {"kind": kind, "item": item, "mode": mode, "source": source, "destination": destination,
		"target": target, "cell": [int(cell[0]), int(cell[1])], "radius": int(radius),
		"auto_destination": kind in DEFAULT_STORAGE_KINDS and destination.is_empty(),
		"amount": int(payload.get("amount", 1)), "done": 0}
	if resource_order:
		set_work_anchor(task, center)
	return task

func tick(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	prepare(npc)
	reconcile_bag_cargo(npc)
	if npc.cargo.is_empty() and npc.has("cargo_delivery"):
		npc.erase("cargo_delivery")
		reset(id)
	npc.swing = sim.clock < float(npc.get("swing_until", 0.0))
	if int(npc.carried) > 0:
		return false
	var task: Dictionary = npc.task
	if task.get("kind") in ["gather", "hunt"] and not task.has("work_anchor"):
		set_work_anchor(task, nearest_work_anchor(sim, npc))
	if task.get("kind") == "build_assist":
		update_assist_target(sim, id, npc, task)
	if advance_route(sim, id, npc, interval):
		return true
	if sim.clock < float(retry_at.get(id, 0.0)):
		return true
	if npc.has("production"):
		var batch: Dictionary = npc.production
		if batch.has("paused_at"):
			var paused := maxf(0.0, sim.clock - float(batch.paused_at))
			batch.started_at = float(batch.started_at) + paused
			batch.ready_at = float(batch.ready_at) + paused
			batch.erase("paused_at")
		finish_production(sim, id, npc, task)
		return true
	if not npc.pending_task.is_empty() and amount(npc.cargo) == 0:
		var pending: Dictionary = npc.pending_task
		var cancelled: bool = pending.kind == "cancel"
		activate(id, npc, {} if cancelled else pending, "cancelled" if cancelled else "idle")
		return true
	if task.has("work_anchor") and not task.destination.is_empty():
		var store := storage(sim, npc.owner, task.destination)
		if store.is_empty() or not inside_work_area(task, Vector2(sim.entrance_of(store))):
			task.destination = ""
			task.auto_destination = true
	if task.get("auto_destination", false) and storage(sim, npc.owner, task.destination).is_empty():
		task.destination = default_store_for(sim, npc, task)
		if task.destination.is_empty() and npc.pending_task.is_empty() and not npc.has("gear_delivery"):
			wait(sim, id, npc, "waiting_storage")
			return true
	if not npc.cargo.is_empty():
		if not npc.pending_task.is_empty() or task.get("kind") not in COLLECT_IN_BATCHES or npc.has("cargo_delivery"):
			deliver_batch(sim, id, npc, task)
			return true
		if task.kind == "hunt" and task.has("hunt_group"):
			if plan_drop(sim, id, npc, task, str(task.hunt_group)):
				return true
			task.erase("hunt_group")
		if collection_capacity(sim, npc, task, task.item) <= 0:
			deliver_batch(sim, id, npc, task)
			return true
	if task.get("kind") == "guard" or npc.get("role") == "guard":
		seek_gear(sim, id, npc, HUNT_TOOLS, "tool")
		if routes.has(id) or npc.has("production"):
			return true
		return npc.auto_gear and maintain_clothing(sim, id, npc)
	if task.is_empty():
		var order := specialist_order(sim, id, npc, npc.get("workshops", []))
		if not order.is_empty():
			start_production(sim, id, npc, order.item, "", order.id, true)
			return true
		if npc.auto_gear and maintain_clothing(sim, id, npc):
			return true
		return false
	if npc.cargo.is_empty() and npc.auto_gear and not npc.has("replacement_tool") and maintain_clothing(sim, id, npc):
		return true
	var limit := remaining(sim, npc, task)
	if limit <= 0:
		if task.mode == "maintain":
			wait(sim, id, npc, "stock_satisfied")
		else:
			finish(sim, id, npc)
		return true
	if task.kind in QUOTA_KINDS:
		if not can_receive(sim, npc, task):
			wait(sim, id, npc, "destination_full", task.destination)
			return true
		if carrying_capacity(npc, task.item) <= 0:
			wait(sim, id, npc, "inventory_full", task.item)
			return true
	match task.kind:
		"pickup":
			if not plan_drop(sim, id, npc, task):
				wait_or_deliver(sim, id, npc, task, "waiting_source", task.item)
		"gather":
			gather(sim, id, npc, task)
		"transfer":
			transfer(sim, id, npc, task, limit)
		"hunt":
			hunt(sim, id, npc, task)
		"farm":
			farm(sim, id, npc, task)
		"craft":
			craft(sim, id, npc, task)
		"build_assist":
			build_assist(sim, id, npc, task)
	return true

func default_store_for(sim: RefCounted, npc: Dictionary, task: Dictionary) -> String:
	var origin := cell_of(npc)
	var candidates := {}
	for key: String in sim.by_owner.get(npc.owner, []):
		var building := building_of(sim, npc.owner, key, ["warehouse"])
		if not building.is_empty():
			var entrance := Vector2(sim.entrance_of(building))
			if inside_work_area(task, entrance):
				candidates[key] = entrance
	for key: String in nearest(candidates, point(npc)):
		var entrance := Vector2i(candidates[key])
		if origin == entrance or not work_path(sim, task, origin, entrance).is_empty():
			return key
	return ""

func can_receive(sim: RefCounted, npc: Dictionary, task: Dictionary) -> bool:
	var destination: String = task.destination
	if destination.is_empty():
		return carrying_capacity(npc, task.item) > 0
	var building := storage(sim, npc.owner, destination)
	if not building.is_empty():
		return storage_space(sim, building) > 0
	var recipient: Dictionary = sim.data.npcs.get(destination, {})
	if recipient.get("owner") == npc.owner:
		prepare(recipient)
		return carrying_capacity(recipient, task.item) > 0
	return false

func remaining(sim: RefCounted, npc: Dictionary, task: Dictionary) -> int:
	if task.kind == "build_assist":
		return 1
	if task.mode != "maintain":
		return int(task.amount) - int(task.done)
	var destination := storage(sim, npc.owner, task.destination)
	if destination.is_empty():
		return int(task.amount) - bag_count(npc.bag, task.item)
	return int(task.amount) - Items.stock_quantity(destination.stock, task.item)

func collection_capacity(sim: RefCounted, npc: Dictionary, task: Dictionary, item: String) -> int:
	var space := carrying_capacity(npc, item)
	if item == task.item:
		space = mini(space, remaining(sim, npc, task) - int(npc.cargo.get(item, 0)))
	var building := storage(sim, npc.owner, task.destination)
	if not building.is_empty():
		space = mini(space, storage_space(sim, building) - amount(npc.cargo))
	return maxi(0, space)

func wait_or_deliver(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary, state: String, detail: String) -> void:
	if npc.cargo.is_empty():
		wait(sim, id, npc, state, detail)
	else:
		deliver_batch(sim, id, npc, task)

func plan_drop(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary, group := "") -> bool:
	var candidates := {}
	for key in sim.data.drops:
		var drop: Dictionary = sim.data.drops[key]
		if group.is_empty():
			if drop.item != task.item or (not task.source.is_empty() and task.source != key) or not in_zone(task, point(drop)):
				continue
		elif drop.get("group") != group or not inside_work_area(task, point(drop)):
			continue
		if not claimed(id, "drop:" + key):
			candidates[key] = point(drop)
	for key: String in nearest(candidates, point(npc)):
		var drop: Dictionary = sim.data.drops[key]
		var capacity := collection_capacity(sim, npc, task, drop.item)
		if capacity <= 0:
			continue
		if at(sim, id, npc, cell_of(drop), "working", "drop:" + key, true):
			var actor := empty_actor(npc)
			var result: String = sim.pickup_item(actor, key, capacity)
			if not result.begins_with("picked_up:"):
				reset(id)
				continue
			take_actor_cargo(npc, actor.bag, true, true)
			reset(id)
			return true
		if routes.has(id):
			routes[id].drop = key
			return true
	return false

func gather(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	if gather_targets.has(id):
		var chosen: Vector2i = gather_targets[id]
		var kind: String = sim.world.resource_at(chosen)
		if gather_target_available(sim, id, task, chosen, kind):
			if work_resource(sim, id, npc, task, chosen, kind):
				return
		reset(id)
	var candidates := {}
	var occupied := false
	var center := Vector2i(int(task.cell[0]), int(task.cell[1]))
	var radius: int = task.radius
	var anchor := work_center(task)
	var first := (center - Vector2i.ONE * radius).max(anchor - Vector2i.ONE * WORK_RADIUS)
	var last := (center + Vector2i.ONE * radius).min(anchor + Vector2i.ONE * WORK_RADIUS)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if not resource_target_in_zone(task, Vector2(cell)):
				continue
			var kind: String = sim.world.resource_at(cell)
			if not gather_source_matches(task.item, task.source, kind):
				continue
			if sim.resource_left(cell, kind) <= 0 or sim.footprint.has(cell) or sim.storms.is_burning(cell):
				continue
			if claimed(id, resource_claim(cell)):
				occupied = true
			else:
				candidates[cell] = Vector2(cell)
	var missing_tool := ""
	for key: Vector2i in roomy_first(sim, nearest(candidates, point(npc), candidates.size())):
		var kind: String = sim.world.resource_at(key)
		var required: String = Resources.RULES[kind].tool
		if not required.is_empty() and not tool_fits(npc.tool, required):
			if missing_tool.is_empty():
				missing_tool = required
			continue
		if work_resource(sim, id, npc, task, key, kind):
			return
	if not missing_tool.is_empty():
		if npc.cargo.is_empty():
			equip(sim, id, npc, tool_options(missing_tool), "tool")
		else:
			deliver_batch(sim, id, npc, task)
		return
	var failure := "no_path"
	if candidates.is_empty():
		failure = "resource_busy" if occupied else "no_resource"
	wait_or_deliver(sim, id, npc, task, failure, task.item)

func gather_target_available(sim: RefCounted, id: String, task: Dictionary, cell: Vector2i, kind: String) -> bool:
	return gather_source_matches(task.item, task.source, kind) and in_zone(task, Vector2(cell)) \
		and local_resource_available(sim, id, task, cell, kind)

func local_resource_available(sim: RefCounted, id: String, task: Dictionary, cell: Vector2i, kind: String) -> bool:
	return inside_work_area(task, Vector2(cell)) and not sim.footprint.has(cell) and Resources.RULES.has(kind) \
		and sim.resource_left(cell, kind) > 0 and not sim.storms.is_burning(cell) and not claimed(id, resource_claim(cell))

func work_resource(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary, cell: Vector2i, kind: String) -> bool:
	if at(sim, id, npc, cell, "working", resource_claim(cell), true):
		var actor := empty_actor(npc)
		var result: String = sim.harvest_at(actor, cell, kind, Items.base_item(npc.tool), false, collection_capacity(sim, npc, task, task.item))
		if result == "ground_full":
			reset(id)
			wait_or_deliver(sim, id, npc, task, "ground_full", task.item)
			return true
		var chipped := result.begins_with("chopped:") or result.begins_with("rock_hit:")
		var felled := result.begins_with("tree_felled:") or result.begins_with("rock_broken:")
		take_actor_cargo(npc, actor.bag, true, true)
		if chipped or felled:
			begin_swing(sim, npc)
			if wear_tool(sim, id, npc):
				return true
		if chipped:
			gather_targets[id] = cell
			retry_at[id] = sim.clock + 0.55
		else:
			reset(id)
			wait(sim, id, npc, "working", task.item, 0.45)
		return true
	if routes.has(id):
		gather_targets[id] = cell
		return true
	return false

func transfer(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary, limit: int) -> void:
	var source := storage(sim, npc.owner, task.source)
	if source.is_empty():
		wait(sim, id, npc, "invalid_target", task.source)
		return
	var destination := storage(sim, npc.owner, task.destination)
	var space := storage_space(sim, destination)
	if space <= 0:
		wait(sim, id, npc, "destination_full", task.destination)
		return
	var count := mini(carrying_capacity(npc, task.item), mini(limit, mini(space, Items.stock_quantity(source.stock, task.item))))
	if count <= 0:
		wait(sim, id, npc, "waiting_source", task.item)
		return
	if at_building(sim, id, npc, source, "moving"):
		var parcel := Pack.new_bag()
		if str(sim.withdraw_stock(parcel, source.stock, task.item, count)).begins_with("withdrawn:"):
			take_actor_cargo(npc, parcel, false, true)
			reset(id)

func hunt(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	if task.has("hunt_group"):
		if plan_drop(sim, id, npc, task, str(task.hunt_group)):
			return
		var animal: Dictionary = sim.data.animals.get(task.hunt_group, {})
		if animal.has("pending_loot") and inside_work_area(task, point(animal)):
			wait(sim, id, npc, "waiting_source", task.item)
			return
		task.erase("hunt_group")
	var candidates := {}
	for animal_id: String in sim.wildlife.nearby(Vector2(work_center(task)), WORK_RADIUS):
		var animal: Dictionary = sim.data.animals[animal_id]
		var animal_pos := point(animal)
		if resource_target_in_zone(task, animal_pos) and hunt_exists(task.item, animal.species) \
				and (task.source.is_empty() or task.source == animal.species) and not claimed(id, "animal:" + animal_id):
			candidates[animal_id] = animal_pos
	if not candidates.is_empty():
		if not npc.cargo.is_empty() and (not equipment_fits(npc.tool, HUNT_TOOLS) or weapon_remaining(npc) == 0):
			deliver_batch(sim, id, npc, task)
			return
		if not equip(sim, id, npc, HUNT_TOOLS, "tool"):
			return
	for animal_id: String in nearest(candidates, point(npc), candidates.size()):
		var animal_pos: Vector2 = candidates[animal_id]
		var direction := animal_pos - point(npc)
		if inside_work_area(task, point(npc)) and sim.in_melee_range(point(npc), animal_pos, direction):
			if sim.clock < float(task.get("swing_at", 0.0)):
				return
			release(id)
			claims["animal:" + animal_id] = id
			var result: String = sim.attack_wildlife(npc, animal_id, direction, npc.tool)
			begin_swing(sim, npc)
			if result == "animal_killed":
				task.hunt_group = animal_id
				reset(id)
			task.swing_at = sim.clock + 0.6
			if result in ["animal_hit", "animal_killed"] and wear_tool(sim, id, npc):
				return
			wait(sim, id, npc, "working", animal_id, 0.25)
			return
		at(sim, id, npc, Vector2i(animal_pos.round()), "moving", "animal:" + animal_id, true)
		if routes.has(id):
			routes[id].animal = animal_id
			return
	wait_or_deliver(sim, id, npc, task, "waiting_source" if candidates.is_empty() else "no_path", task.item)

func farm(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var garden := building_of(sim, npc.owner, task.target, ["garden"])
	if garden.is_empty():
		wait(sim, id, npc, "invalid_target", task.target)
		return
	var crop: Dictionary = garden.get("crop", {})
	if not crop.is_empty() and crop.item != task.item:
		wait(sim, id, npc, "crop_occupied", crop.item)
		return
	if crop.is_empty():
		if task.mode == "harvest":
			wait(sim, id, npc, "waiting_source", task.item)
			return
		if not procure(sim, id, npc, Farm.CROPS[task.item].inputs):
			return
		if at_building(sim, id, npc, garden, "working"):
			if Farm.plant_in(sim, npc, garden, task.item).begins_with("planted:") and task.mode == "plant":
				task.done = int(task.done) + 1
			reset(id)
		return
	if task.mode == "plant" or sim.clock < float(crop.ready_at):
		wait(sim, id, npc, "crop_growing", task.item, 2.0)
		return
	if at_building(sim, id, npc, garden, "working"):
		var actor := empty_actor(npc)
		if Farm.harvest_from(sim, actor, garden).begins_with("harvested_crop:"):
			take_actor_cargo(npc, actor.bag)
			task.done = int(task.done) + 1
		reset(id)

func craft(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var order := specialist_order(sim, id, npc, Pack.recipe_stations(task.item))
	start_production(sim, id, npc, order.get("item", task.item), task.source,
		order.get("id", task.destination), not order.is_empty())

func start_production(sim: RefCounted, id: String, npc: Dictionary, recipe: String, source: String, recipient: String, gear: bool, optional := false) -> void:
	var ingredients := recipe_ingredients(sim, npc, recipe, gear)
	if ingredients.is_empty():
		if not optional:
			wait(sim, id, npc, "missing_materials", recipe)
		return
	if not procure(sim, id, npc, ingredients, optional):
		return
	var station := choose_station(sim, id, npc, recipe, source, optional)
	if station.is_empty() and not Pack.recipe_stations(recipe).is_empty():
		return
	npc.production = {"item": recipe, "ingredients": ingredients.duplicate(true),
		"station": station.get("id", ""), "executor": id, "recipient": id if recipient.is_empty() else recipient,
		"started_at": sim.clock, "ready_at": sim.clock + CRAFT_SECONDS, "gear": gear}
	reset(id)
	status(npc, "working", recipe)

func finish_production(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var batch: Dictionary = npc.production
	var station_id: String = batch.station
	var station := {}
	if not station_id.is_empty():
		station = building_of(sim, npc.owner, station_id, Pack.recipe_stations(batch.item))
		if station.is_empty():
			npc.erase("production")
			wait(sim, id, npc, "station_required", batch.item)
			return
		if not at_building(sim, id, npc, station, "working"):
			if (batch.gear or task.has("work_anchor")) and not routes.has(id):
				# Inputs are still in the bag. A saved batch can be replanned locally.
				npc.erase("production")
			return
	status(npc, "working", batch.item)
	if sim.clock < float(batch.ready_at):
		return
	if not Pack.charge_materials(npc.bag, batch.ingredients):
		npc.erase("production")
		wait(sim, id, npc, "missing_materials", batch.item)
		return
	var recipe: String = batch.item
	var produced := Pack.output_amount(recipe)
	npc.cargo = {recipe: produced}
	if not station.is_empty():
		var workshops: Array = npc.get("workshops", [])
		if station.type not in workshops:
			workshops.append(station.type)
			npc.workshops = workshops
	npc.erase("production")
	if batch.gear:
		npc.gear_delivery = batch.recipient
	else:
		task.done = int(task.done) + 1
	reset(id)
	status(npc, "working", recipe)

func specialist_order(sim: RefCounted, id: String, npc: Dictionary, stations: Array) -> Dictionary:
	if stations.is_empty():
		return {}
	for recipient_id: String in sim.data.npcs:
		var recipient: Dictionary = sim.data.npcs[recipient_id]
		var wanted: String = recipient.get("gear_request", "")
		if recipient_id == id or recipient.owner != npc.owner or wanted.is_empty() or not recipient.get("auto_gear", true):
			continue
		if bag_count(recipient.bag, wanted) > 0 or not stations.any(func(kind: String) -> bool: return kind in Pack.recipe_stations(wanted)):
			continue
		if not Pack.recipe_stations(wanted).any(func(kind: String) -> bool: return sim.has_completed_building(npc.owner, kind)):
			continue
		if sim.data.npcs.values().any(func(resident: Dictionary) -> bool: return resident.get("gear_delivery") == recipient_id):
			continue
		if sim.data.npcs.values().any(func(resident: Dictionary) -> bool: return resident.get("production", {}).get("gear", false) and resident.production.recipient == recipient_id):
			continue
		if not recipe_ingredients(sim, npc, wanted).is_empty():
			return {"id": recipient_id, "item": wanted}
	return {}

func recipe_ingredients(sim: RefCounted, npc: Dictionary, item: String, reachable_only := false) -> Dictionary:
	var totals := {}
	var task: Dictionary = npc.get("task", {})
	for ingredients in [Pack.RECIPES.get(item, {}), Pack.ALTERNATE_RECIPES.get(item, {})]:
		for ingredient: String in ingredients:
			totals[ingredient] = bag_count(npc.bag, ingredient)
	var from := cell_of(npc)
	for building_id: String in sim.by_owner.get(npc.owner, []):
		var building := storage(sim, npc.owner, building_id)
		if building.is_empty() or float(building.progress) < 100.0:
			continue
		var entrance: Vector2i = sim.entrance_of(building)
		if not inside_work_area(task, Vector2(entrance)):
			continue
		var stock: Dictionary = building.stock
		if reachable_only:
			if not totals.keys().any(func(ingredient: String) -> bool: return int(stock.get(ingredient, 0)) > 0):
				continue
			if sim.navigation_blockers().has(entrance) or not sim.can_move(Vector2(entrance)) \
					or (from != entrance and work_path(sim, task, from, entrance).is_empty()):
				continue
		for ingredient: String in totals:
			totals[ingredient] += int(stock.get(ingredient, 0))
	return Pack.ingredients_for(item, totals)

func procure(sim: RefCounted, id: String, npc: Dictionary, ingredients: Dictionary, optional := false) -> bool:
	for item: String in ingredients:
		var need := int(ingredients[item]) - bag_count(npc.bag, item)
		if need <= 0:
			continue
		if Pack.capacity(npc.bag, item) < need:
			if not optional:
				wait(sim, id, npc, "inventory_full", item)
			return false
		var fetch := try_fetch(sim, id, npc, item, need)
		if fetch == "moving" and bag_count(npc.bag, item) >= int(ingredients[item]):
			continue
		if fetch != "moving" and not optional:
			wait(sim, id, npc, fetch, item)
		return false
	return true

func try_fetch(sim: RefCounted, id: String, npc: Dictionary, item: String, number: int) -> String:
	var candidates := stock_candidates(sim, npc, item)
	for key: String in nearest(candidates, point(npc)):
		var building := storage(sim, npc.owner, key)
		if at(sim, id, npc, sim.entrance_of(building), "moving"):
			var result: String = sim.withdraw_stock(npc.bag, building.stock, item, number)
			return "moving" if result.begins_with("withdrawn:") else "inventory_full"
		if routes.has(id):
			return "moving"
	return "missing_materials" if candidates.is_empty() else "no_path"

func station_candidates(sim: RefCounted, npc: Dictionary, types: Array, source: String) -> Dictionary:
	var candidates := {}
	var task: Dictionary = npc.get("task", {})
	for key: String in sim.by_owner.get(npc.owner, []):
		if not source.is_empty() and key != source:
			continue
		var building := building_of(sim, npc.owner, key, types)
		if not building.is_empty():
			var entrance := Vector2(sim.entrance_of(building))
			if inside_work_area(task, entrance):
				candidates[key] = entrance
	return candidates

func choose_station(sim: RefCounted, id: String, npc: Dictionary, recipe: String, source: String, optional := false) -> Dictionary:
	var types := Pack.recipe_stations(recipe)
	if types.is_empty():
		return {}
	var candidates := station_candidates(sim, npc, types, source)
	for key: String in nearest(candidates, point(npc)):
		var station: Dictionary = sim.data.buildings[key]
		if at(sim, id, npc, sim.entrance_of(station), "working"):
			return {"id": key}
		if routes.has(id):
			return {}
	if not optional:
		wait(sim, id, npc, "station_required" if candidates.is_empty() else "no_path", recipe)
	return {}

func equip(sim: RefCounted, id: String, npc: Dictionary, options: Array, field: String, optional := false) -> bool:
	if equip_from_bag(npc, options, field):
		return true
	if equipment_slot(npc.bag, options) >= 0:
		if not optional:
			wait(sim, id, npc, "destination_full", npc[field])
		return false
	var stock_issue := ""
	var stock_options := options + Items.WEAPON_VARIANTS if field == "tool" else options
	for item: String in stock_options:
		if not equipment_fits(item, options):
			continue
		var fetch := try_fetch(sim, id, npc, item, 1)
		if fetch == "moving":
			npc.gear_status = "moving"
			return equip_from_bag(npc, options, field)
		if fetch != "missing_materials":
			stock_issue = fetch
	if not npc.auto_gear:
		if not optional:
			wait(sim, id, npc, "missing_tool" if stock_issue.is_empty() else stock_issue, options[0])
		return false
	var broken: String = npc.get("replacement_tool", "") if field == "tool" else ""
	var specialist := ""
	for item: String in options:
		var stations := Pack.recipe_stations(item)
		var station := reachable_workshop(sim, npc, stations) if not stations.is_empty() else ""
		if not stations.is_empty() and station.is_empty():
			if specialist.is_empty() and stations.any(func(kind: String) -> bool: return sim.has_completed_building(npc.owner, kind)):
				specialist = item
			continue
		if not recipe_ingredients(sim, npc, item, true).is_empty():
			if equipment_fits(broken, options):
				npc.gear_request = item
			npc.gear_status = "crafting"
			start_production(sim, id, npc, item, station, id, true, optional)
			return false
	if field == "tool" and npc.task.has("work_anchor") and Pack.recipe_stations(options[0]).is_empty():
		if gather_tool_inputs(sim, id, npc, options[0]):
			return false
	if not optional or field == "tool":
		var wanted := specialist
		if wanted.is_empty() and equipment_fits(broken, options):
			wanted = Items.base_item(broken)
		if not wanted.is_empty():
			npc.gear_request = wanted
		var failure := "waiting_specialist" if not specialist.is_empty() else stock_issue
		if failure.is_empty():
			failure = "missing_materials"
		npc.gear_status = failure
		if not optional:
			wait(sim, id, npc, failure, wanted if not wanted.is_empty() else options[0])
	return false

func gather_tool_inputs(sim: RefCounted, id: String, npc: Dictionary, recipe: String) -> bool:
	# Materials stay in the resident's bag. Only the original order uses cargo and delivery quotas.
	for ingredients: Dictionary in [Pack.RECIPES.get(recipe, {}), Pack.ALTERNATE_RECIPES.get(recipe, {})]:
		for item: String in ingredients:
			var needed := int(ingredients[item]) - bag_count(npc.bag, item)
			if needed <= 0 or Pack.capacity(npc.bag, item) < needed:
				continue
			if (try_fetch(sim, id, npc, item, needed) == "moving"
					or pickup_tool_material(sim, id, npc, item, needed)
					or gather_tool_material(sim, id, npc, item, "", needed)):
				npc.gear_request = recipe
				npc.gear_status = "gathering_materials"
				return true
			if item == "wood" and prepare_tool_wood(sim, id, npc, recipe != "axe"):
				return true
	return false

func prepare_tool_wood(sim: RefCounted, id: String, npc: Dictionary, can_chop: bool) -> bool:
	if bag_count(npc.bag, "log") > 0:
		if Pack.craft(npc.bag, "wood") == "crafted:wood":
			reset(id)
			wait(sim, id, npc, "working", "wood", 0.45)
		else:
			wait(sim, id, npc, "inventory_full", "wood")
		return true
	if Pack.capacity(npc.bag, "log") <= 0:
		wait(sim, id, npc, "inventory_full", "log")
		return true
	if try_fetch(sim, id, npc, "log", 1) == "moving" or pickup_tool_material(sim, id, npc, "log", 1):
		return true
	if not can_chop:
		return false
	if not tool_fits(npc.tool, "axe") or weapon_remaining(npc) == 0:
		# An axe can be made from hand-gathered branches and loose stone.
		equip(sim, id, npc, ["axe"], "tool")
		return true
	return gather_tool_material(sim, id, npc, "log", "axe", 1)

func pickup_tool_material(sim: RefCounted, id: String, npc: Dictionary, item: String, needed: int) -> bool:
	var candidates := {}
	for key: String in sim.data.drops:
		var drop: Dictionary = sim.data.drops[key]
		if drop.item == item and inside_work_area(npc.task, point(drop)) and not claimed(id, "drop:" + key):
			candidates[key] = point(drop)
	for key: String in nearest(candidates, point(npc), candidates.size()):
		var drop: Dictionary = sim.data.drops[key]
		if at(sim, id, npc, cell_of(drop), "working", "drop:" + key, true):
			var picked: String = sim.pickup_item(npc, key, needed)
			reset(id)
			if picked.begins_with("picked_up:"):
				wait(sim, id, npc, "working", item, 0.35)
				return true
		if routes.has(id):
			routes[id].drop = key
			return true
	return false

func gather_tool_material(sim: RefCounted, id: String, npc: Dictionary, item: String, tool: String, needed: int) -> bool:
	if gear_targets.has(id):
		var target: Vector2i = gear_targets[id]
		if suitable_tool_source(sim, id, npc.task, target, item, tool):
			if work_tool_source(sim, id, npc, target, tool, needed):
				return true
		reset(id)
	if not resource_exists_with_tool(item, tool):
		return false
	var candidates := {}
	var center := work_center(npc.task)
	for y in range(center.y - WORK_RADIUS, center.y + WORK_RADIUS + 1):
		for x in range(center.x - WORK_RADIUS, center.x + WORK_RADIUS + 1):
			var cell := Vector2i(x, y)
			if center.distance_squared_to(cell) <= WORK_RADIUS * WORK_RADIUS \
					and suitable_tool_source(sim, id, npc.task, cell, item, tool):
				candidates[cell] = Vector2(cell)
	for cell: Vector2i in roomy_first(sim, nearest(candidates, point(npc), candidates.size())):
		if work_tool_source(sim, id, npc, cell, tool, needed):
			return true
	return false

func suitable_tool_source(sim: RefCounted, id: String, task: Dictionary, cell: Vector2i, item: String, tool: String) -> bool:
	var kind: String = sim.world.resource_at(cell)
	var rule: Dictionary = Resources.RULES.get(kind, {})
	return rule.get("item") == item and rule.get("tool") == tool and local_resource_available(sim, id, task, cell, kind)

func work_tool_source(sim: RefCounted, id: String, npc: Dictionary, cell: Vector2i, tool: String, needed: int) -> bool:
	if not at(sim, id, npc, cell, "working", resource_claim(cell), true):
		if not routes.has(id):
			return false
		gear_targets[id] = cell
		return true
	var kind: String = sim.world.resource_at(cell)
	var result: String = sim.harvest_at(npc, cell, kind, Items.base_item(npc.tool) if not tool.is_empty() else "", false, needed)
	var item: String = Resources.RULES[kind].item
	if result.begins_with("chopped:") or result.begins_with("tree_felled:"):
		begin_swing(sim, npc)
		if wear_tool(sim, id, npc):
			return true
	if result.begins_with("chopped:"):
		gear_targets[id] = cell
		wait(sim, id, npc, "working", item, 0.55)
		return true
	reset(id)
	if result == "ground_full":
		wait(sim, id, npc, "ground_full", item)
		return true
	if result.begins_with("harvested:") or result.begins_with("tree_felled:"):
		wait(sim, id, npc, "working", item, 0.45)
		return true
	return false

static func resource_exists_with_tool(item: String, tool: String) -> bool:
	for rule: Dictionary in Resources.RULES.values():
		if rule.item == item and rule.tool == tool:
			return true
	return false

func reachable_workshop(sim: RefCounted, npc: Dictionary, types: Array) -> String:
	var from := cell_of(npc)
	var task: Dictionary = npc.get("task", {})
	var candidates := station_candidates(sim, npc, types, "")
	for id: String in nearest(candidates, point(npc)):
		var entrance := Vector2i(candidates[id])
		if sim.can_move(Vector2(entrance)) and not sim.navigation_blockers().has(entrance) \
				and (from == entrance or not work_path(sim, task, from, entrance).is_empty()):
			return id
	return ""

func maintain_clothing(sim: RefCounted, id: String, npc: Dictionary) -> bool:
	if not str(npc.clothing).is_empty():
		return false
	seek_gear(sim, id, npc, Pack.GARMENTS.filter(func(garment: String) -> bool: return garment != "shorts"), "clothing")
	return routes.has(id) or npc.has("production")

## Equipment a resident can do without. The search looks for a way to every store, also to those of the other
## village, so after a failure it rests for a while.
func seek_gear(sim: RefCounted, id: String, npc: Dictionary, options: Array, field: String) -> void:
	var key := id + field
	if sim.clock < float(gear_retry_at.get(key, 0.0)):
		return
	gear_retry_at.erase(key)
	if not equip(sim, id, npc, options, field, true) and not routes.has(id) and not npc.has("production"):
		gear_retry_at[key] = sim.clock + GEAR_RETRY

static func equipment_fits(item: String, options: Array) -> bool:
	return item in options or Items.base_item(item) in options

static func equipment_slot(bag: Array, options: Array) -> int:
	for option: String in options:
		for index in bag.size():
			var item: String = bag[index].get("item", "")
			if item == option or Items.base_item(item) == option:
				return index
	return -1

func equip_from_bag(npc: Dictionary, options: Array, field: String) -> bool:
	prepare(npc)
	if equipment_fits(npc[field], options) and (field != "tool" or weapon_remaining(npc) != 0):
		return true
	var index := equipment_slot(npc.bag, options)
	if index < 0:
		return false
	var slot: Dictionary = npc.bag[index]
	var item: String = slot.item
	var durability := Pack.remaining_durability(slot)
	if field == "tool" and durability == Items.weapon_max_uses(item) and durability > 0:
		durability = legacy_weapon_remaining(npc, item, durability)
	var updated: Array = npc.bag.duplicate(true)
	Pack.take_from_slot(updated, index, 1)
	if not stow_equipment(npc, updated, field):
		return false
	npc.bag.assign(updated)
	set_equipment(npc, field, item, durability)
	return true

static func stow_equipment(npc: Dictionary, bag: Array, field: String) -> bool:
	var item: String = npc[field]
	if item.is_empty():
		return true
	if field == "tool" and Items.weapon_max_uses(item) > 0:
		var durability := weapon_remaining(npc)
		return durability <= 0 or Pack.add_with_durability(bag, item, durability) == 1
	return Pack.add(bag, item, 1) == 1

static func set_equipment(npc: Dictionary, field: String, item: String, durability: int) -> void:
	var previous: String = npc[field]
	var replacing := field == "tool" and npc.has("replacement_tool")
	npc[field] = item
	if field == "tool":
		var wear: Dictionary = npc.get("tool_wear", {})
		if Items.weapon_max_uses(previous) > 0:
			wear.erase(previous)
		var maximum := Items.weapon_max_uses(item)
		if maximum > 0:
			wear.erase(item)
		npc.erase("tool_durability")
		if maximum > 0 and durability < maximum:
			npc.tool_durability = durability
		npc.erase("replacement_tool")
	var wanted: String = npc.get("gear_request", "")
	if item == wanted or Items.base_item(item) == wanted or (replacing and wanted not in Pack.GARMENTS):
		npc.erase("gear_request")
	npc.erase("gear_status")

func deliver_batch(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	# Keep travelling to the store after reaching each waypoint or reloading a save.
	npc.cargo_delivery = true
	deliver(sim, id, npc, task)

func deliver(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var destination: String = npc.get("gear_delivery", task.get("destination", ""))
	var recipient: Dictionary = sim.data.npcs.get(destination, {})
	var building := storage(sim, npc.owner, destination)
	var pending: bool = not npc.pending_task.is_empty()
	var job_state := "unloading" if pending else "delivering"
	var delivered := 0
	var item: String = task.get("item", "")
	var requested := amount(npc.cargo)
	if task.get("kind") in QUOTA_KINDS and not pending:
		requested = maxi(0, remaining(sim, npc, task))
	if not building.is_empty():
		if storage_space(sim, building) > 0:
			if not at_building(sim, id, npc, building, job_state):
				if task.has("work_anchor") and not routes.has(id):
					task.destination = ""
					task.auto_destination = true
				return
			var parcel := cargo_categories(npc)
			for category: String in parcel.keys():
				var primary := category.get_slice("@", 0) == item
				var limit := requested - delivered if primary else int(parcel[category])
				var moved := mini(limit, mini(int(parcel[category]), storage_space(sim, building)))
				if moved > 0:
					building.stock[category] = int(building.stock.get(category, 0)) + moved
					remove_cargo(npc, category, moved)
					npc.delivered = int(npc.delivered) + moved
					if primary:
						delivered += moved
	elif recipient.get("owner") == npc.owner:
		prepare(recipient)
		reconcile_bag_cargo(recipient)
		if destination == id or at(sim, id, npc, cell_of(recipient), job_state, "", true):
			if task.get("kind") == "craft" or npc.has("gear_delivery"):
				for material: String in npc.cargo.keys():
					equip_delivered(npc, recipient, material)
			delivered = unload_bag(npc, recipient.bag, item, requested, recipient)
		else:
			if not routes.has(id):
				wait(sim, id, npc, "no_path", destination)
			return
	elif destination.is_empty():
		delivered = unload_bag(npc, npc.bag, item, requested)
	if task.get("kind") in QUOTA_KINDS:
		task.done = int(task.done) + delivered
	if task.has("work_anchor") and remaining(sim, npc, task) <= 0:
		var packed: int = npc.get("bag_cargo", {}).get(item, 0)
		if packed > 0:
			remove_cargo(npc, item, packed, true)
		var surplus := int(npc.cargo.get(item, 0))
		if surplus > 0:
			# Older orders can still carry a whole deposit from before exact quotas.
			var saved := surplus if sim.drop_deposit_yield(cell_of(npc), item, surplus) else Pack.add(npc.bag, item, surplus)
			if saved > 0:
				remove_cargo(npc, item, saved)
	if amount(npc.cargo) > 0:
		if pending and building.is_empty() and recipient.is_empty() and (not destination.is_empty() or task.has("work_anchor")):
			# Recover the old parcel when its destination has been removed.
			unload_bag(npc, npc.bag, "", 0)
			drop_cargo(sim, npc)
		elif task.get("mode") == "maintain" and remaining(sim, npc, task) <= 0 and storage_space(sim, building) > 0:
			wait(sim, id, npc, "stock_satisfied", destination)
			return
		if amount(npc.cargo) > 0:
			wait(sim, id, npc, "destination_full" if destination.is_empty() or not building.is_empty() or not recipient.is_empty() else "invalid_target", destination)
			return
	npc.erase("gear_delivery")
	npc.erase("cargo_delivery")
	reset(id)
	status(npc, job_state)

func take_actor_cargo(npc: Dictionary, bag: Array, count_work := true, pack_materials := false) -> void:
	var wear: Dictionary = npc.get("cargo_durabilities", {})
	for slot: Dictionary in bag:
		if not slot.is_empty():
			npc.cargo[slot.item] = int(npc.cargo.get(slot.item, 0)) + int(slot.qty)
			if pack_materials and slot.item in Items.TYPES and slot.item not in Pack.GARMENTS:
				var packed := Pack.add(npc.bag, slot.item, int(slot.qty))
				if packed > 0:
					var reserved: Dictionary = npc.get_or_add("bag_cargo", {})
					reserved[slot.item] = int(reserved.get(slot.item, 0)) + packed
			if count_work:
				npc.worked = int(npc.get("worked", 0)) + int(slot.qty)
			for durability: int in slot.get("durabilities", []):
				var key := Items.stock_key(slot.item, durability)
				wear[key] = int(wear.get(key, 0)) + 1
	if not wear.is_empty():
		npc.cargo_durabilities = wear

func equip_delivered(carrier: Dictionary, recipient: Dictionary, item: String) -> void:
	var field := ""
	if item in Pack.GARMENTS:
		field = "clothing"
	elif Items.base_item(item) in Items.TOOLS and (str(recipient.tool).is_empty() or needs_tool(recipient, item)):
		field = "tool"
	if field.is_empty() or recipient[field] == item:
		return
	if not stow_equipment(recipient, recipient.bag, field):
		return
	set_equipment(recipient, field, item, Items.weapon_max_uses(item))
	remove_cargo(carrier, item, 1)

func needs_tool(npc: Dictionary, item: String) -> bool:
	var task: Dictionary = npc.task
	if task.get("kind") in ["hunt", "guard"]:
		return equipment_fits(item, HUNT_TOOLS) and not equipment_fits(npc.tool, HUNT_TOOLS)
	if task.get("kind") == "gather":
		for kind: String in Resources.RULES:
			var rule: Dictionary = Resources.RULES[kind]
			if gather_source_matches(task.item, task.source, kind):
				if tool_fits(item, rule.tool) and not tool_fits(npc.tool, rule.tool):
					return true
	return false

static func begin_swing(sim: RefCounted, npc: Dictionary) -> void:
	npc.swing = true
	npc.swing_until = sim.clock + 0.38

static func tool_remaining(npc: Dictionary) -> int:
	var tool: String = npc.get("tool", "")
	if not TOOL_SWINGS.has(tool):
		return -1
	if Items.weapon_max_uses(tool) > 0:
		return weapon_remaining(npc)
	return maxi(0, int(TOOL_SWINGS[tool]) - int(npc.get("tool_wear", {}).get(tool, 0)))

static func weapon_remaining(npc: Dictionary) -> int:
	var item: String = npc.get("tool", "")
	var maximum := Items.weapon_max_uses(item)
	if maximum <= 0:
		return -1
	return clampi(int(npc.get("tool_durability", legacy_weapon_remaining(npc, item, maximum))), 0, maximum)

static func legacy_weapon_remaining(npc: Dictionary, item: String, maximum: int) -> int:
	var wear: Dictionary = npc.get("tool_wear", {})
	if TOOL_SWINGS.has(item) and wear.has(item):
		return clampi(int(TOOL_SWINGS[item]) - int(wear[item]), 0, maximum)
	return maximum

func wear_tool(sim: RefCounted, id: String, npc: Dictionary) -> bool:
	var tool: String = npc.get("tool", "")
	var wear: Dictionary = npc.get("tool_wear", {})
	if Items.weapon_max_uses(tool) > 0:
		npc.tool_durability = weapon_remaining(npc) - 1
		wear.erase(tool)
		if int(npc.tool_durability) > 0:
			return false
	elif TOOL_SWINGS.has(tool):
		wear[tool] = int(wear.get(tool, 0)) + 1
		npc.tool_wear = wear
		if tool_remaining(npc) > 0:
			return false
	else:
		return false
	wear.erase(tool)
	npc.erase("tool_durability")
	npc.tool = ""
	npc.replacement_tool = tool
	reset(id)
	wait(sim, id, npc, "tool_broken", tool, 0.38)
	return true

func unload_bag(npc: Dictionary, bag: Array, primary: String, requested: int, recipient := {}) -> int:
	var delivered := 0
	var keeping := is_same(bag, npc.bag)
	var parcel := cargo_categories(npc)
	for category: String in parcel.keys():
		var item := category.get_slice("@", 0)
		var is_primary := item == primary
		var count := int(parcel[category])
		var limit := clampi(requested - delivered, 0, count) if is_primary else count
		if not keeping and not recipient.is_empty():
			limit = mini(limit, carrying_capacity(recipient, item))
		var already_packed := mini(limit, int(npc.get("bag_cargo", {}).get(item, 0))) if keeping and category == item else 0
		var moved := already_packed + Pack.add_stack(bag, cargo_stack(category, count), limit - already_packed)
		if moved > 0:
			remove_cargo(npc, category, moved, keeping)
			if is_primary:
				delivered += moved
	return delivered

static func cargo_categories(npc: Dictionary) -> Dictionary:
	if not npc.has("cargo_durabilities"):
		return npc.cargo
	# Keep item totals in the job record and split by wear only when moving the parcel.
	var parcel: Dictionary = npc.cargo.duplicate()
	for category: String in npc.cargo_durabilities:
		var item := category.get_slice("@", 0)
		var count := mini(int(parcel.get(item, 0)), int(npc.cargo_durabilities[category]))
		if count > 0:
			parcel[item] = int(parcel[item]) - count
			if int(parcel[item]) == 0:
				parcel.erase(item)
			parcel[category] = count
	return parcel

static func cargo_stack(category: String, quantity: int) -> Dictionary:
	var stack := {"item": category.get_slice("@", 0), "qty": quantity}
	var durability := Items.stock_durability(category)
	if durability > 0:
		var wear: Array = []
		wear.resize(quantity)
		wear.fill(durability)
		stack.durabilities = wear
	return stack

func drop_cargo(sim: RefCounted, npc: Dictionary) -> void:
	var actor := empty_actor(npc)
	var parcel := cargo_categories(npc)
	for category: String in parcel.keys():
		var quantity := int(parcel[category])
		actor.bag[0] = cargo_stack(category, quantity)
		if str(sim.drop_item(actor, 0, quantity)).begins_with("dropped:"):
			remove_cargo(npc, category, quantity)

static func carrying_capacity(npc: Dictionary, item: String) -> int:
	var bag: Array = npc.get("bag", [])
	var cargo: Dictionary = npc.get("cargo", {})
	var packed: Dictionary = npc.get("bag_cargo", {})
	if cargo == packed:
		return Pack.capacity(bag, item)
	# A saved parcel or worn equipment can still be carried outside the physical stacks.
	var combined := bag.duplicate(true)
	for material: String in cargo:
		var detached: int = int(cargo[material]) - int(packed.get(material, 0))
		if detached > 0 and Pack.add(combined, material, detached) < detached:
			return 0
	return Pack.capacity(combined, item)

func reconcile_bag_cargo(npc: Dictionary) -> void:
	var packed: Dictionary = npc.get("bag_cargo", {})
	for item: String in packed.keys():
		var missing := int(packed[item]) - bag_count(npc.bag, item)
		if missing > 0:
			remove_cargo(npc, item, missing, true)

func remove_cargo(npc: Dictionary, category: String, count: int, keep_in_bag := false) -> void:
	var item := category.get_slice("@", 0)
	if category == item:
		var packed: Dictionary = npc.get("bag_cargo", {})
		var from_bag := mini(count, int(packed.get(item, 0)))
		if from_bag > 0:
			if not keep_in_bag:
				Pack.remove(npc.bag, item, from_bag)
			packed[item] = int(packed[item]) - from_bag
			if packed[item] == 0:
				packed.erase(item)
			if packed.is_empty():
				npc.erase("bag_cargo")
	else:
		var wear: Dictionary = npc.cargo_durabilities
		var worn_left := int(wear[category]) - count
		if worn_left > 0:
			wear[category] = worn_left
		else:
			wear.erase(category)
		if wear.is_empty():
			npc.erase("cargo_durabilities")
	var left := int(npc.cargo[item]) - count
	if left <= 0:
		npc.cargo.erase(item)
	else:
		npc.cargo[item] = left

func update_assist_target(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var target := ""
	for actor: String in sim.intents:
		var manual: String = sim.intents[actor].get("work_on", "")
		if manual.is_empty() or (not task.target.is_empty() and task.target != manual):
			continue
		if sim.settlement_owner(actor) != npc.owner:
			continue
		var site: Dictionary = sim.data.buildings.get(manual, {})
		if site.get("owner") == npc.owner and float(site.progress) < 100.0 and sim.near_entrance(sim.data.players[actor], site):
			target = manual
			break
	if npc.get("assist_target", "") != target:
		reset(id)
		npc.assist_target = target

func build_assist(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var target: String = task.target if not str(task.target).is_empty() else npc.get("assist_target", "")
	var building: Dictionary = sim.data.buildings.get(target, {})
	if target.is_empty():
		status(npc, "waiting_player")
		return
	if building.get("owner") != npc.owner:
		wait(sim, id, npc, "invalid_target", target)
		return
	if float(building.progress) >= 100.0:
		if not str(task.target).is_empty():
			finish(sim, id, npc)
		return
	if npc.get("assist_target", "") != target:
		status(npc, "waiting_player", target)
		return
	if not sim.has_completed_building(npc.owner, "builder_hut"):
		wait(sim, id, npc, "station_required", "builder_hut")
		return
	var entrance: Vector2i = sim.entrance_of(building)
	for offset: Vector2i in NEIGHBORS:
		var goal := entrance + offset
		var claim := "assist:%s:%s" % [target, goal]
		if claimed(id, claim):
			continue
		if at(sim, id, npc, goal, "moving", claim):
			status(npc, "working", target)
			return
		if routes.has(id):
			return
	wait(sim, id, npc, "no_path", target)

func assistant_bonus(sim: RefCounted, target: String) -> float:
	var amount := 0.0
	for npc: Dictionary in sim.data.npcs.values():
		var task: Dictionary = npc.get("task", {})
		if task.get("kind") == "build_assist" and npc.get("state") == "working" and npc.get("job_detail") == target:
			amount += 0.35
	return amount

func at_building(sim: RefCounted, id: String, npc: Dictionary, building: Dictionary, action: String) -> bool:
	if at(sim, id, npc, sim.entrance_of(building), action):
		return true
	if not routes.has(id):
		wait(sim, id, npc, "no_path")
	return false

func at(sim: RefCounted, id: String, npc: Dictionary, goal: Vector2i, action: String, claim := "", adjacent := false) -> bool:
	if not claim.is_empty() and claimed(id, claim):
		return false
	var from := cell_of(npc)
	var task: Dictionary = npc.get("task", {})
	var candidates: Array[Vector2i] = [goal]
	if adjacent:
		for offset: Vector2i in NEIGHBORS.slice(1):
			candidates.append(goal + offset)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var crowded: bool = sim.is_obstacle(a)
		return from.distance_squared_to(a) < from.distance_squared_to(b) if crowded == sim.is_obstacle(b) else not crowded)
	var ways := {}
	for cell in candidates:
		if not inside_work_area(task, Vector2(cell)) or sim.navigation_blockers().has(cell) or not sim.can_move(Vector2(cell)):
			continue
		var way := work_path(sim, task, from, cell)
		if from != cell and way.is_empty():
			continue
		ways[cell] = way
		if sim.is_clear(way):
			break
	# Without a clear way the nearest cell is still better than none.
	var chosen: Array = ways.keys()
	if not chosen.is_empty():
		var cell: Vector2i = chosen.back() if sim.is_clear(ways[chosen.back()]) else chosen.front()
		var path: Array[Vector2i] = ways[cell]
		if not claim.is_empty():
			release(id)
			claims[claim] = id
		if from == cell and point(npc).distance_to(Vector2(cell)) < 0.08 and inside_work_area(task, point(npc)):
			status(npc, action)
			return true
		if path.is_empty():
			path.append(cell)
		routes[id] = {"path": path, "action": action}
		status(npc, "delivering" if action == "delivering" else "moving")
		return false
	return false

func advance_route(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	var route: Dictionary = routes.get(id, {})
	if route.is_empty():
		return false
	var path: Array = route.path
	var task: Dictionary = npc.get("task", {})
	if gather_targets.has(id):
		var target: Vector2i = gather_targets[id]
		if not gather_target_available(sim, id, task, target, sim.world.resource_at(target)):
			reset(id)
			return false
	if gear_targets.has(id):
		var target: Vector2i = gear_targets[id]
		if not local_resource_available(sim, id, task, target, sim.world.resource_at(target)):
			reset(id)
			return false
	if route.has("drop") and not sim.data.drops.has(route.drop):
		reset(id)
		return false
	if route.has("animal"):
		var animal: Dictionary = sim.data.animals.get(route.animal, {})
		if animal.is_empty() or not sim.wildlife.visible(animal) or not resource_target_in_zone(task, point(animal)) \
				or Vector2(path.back()).distance_squared_to(point(animal)) > 4.0:
			reset(id)
			return false
	var cell: Vector2i = path[0]
	if sim.navigation_blockers().has(cell) or not sim.can_move(Vector2(cell)):
		reset(id)
		return false
	var moved := point(npc).move_toward(Vector2(cell), interval * sim.snow_speed(id, 3.2) * sim.Wind.pace(Vector2(cell) - point(npc), sim.wind))
	npc.x = moved.x
	npc.y = moved.y
	if moved.is_equal_approx(Vector2(cell)):
		path.pop_front()
	if path.is_empty():
		routes.erase(id)
		return false
	return true

func activate(id: String, npc: Dictionary, task: Dictionary, state: String) -> void:
	npc.role = "idle"
	npc.task = task
	npc.pending_task = {}
	npc.erase("assist_target")
	npc.erase("gear_request")
	npc.erase("gear_status")
	npc.erase("replacement_tool")
	npc.erase("cargo_delivery")
	reset(id)
	status(npc, state)

func finish(sim: RefCounted, id: String, npc: Dictionary) -> void:
	npc.last_task = npc.task.duplicate(true)
	activate(id, npc, {}, "completed")
	retry_at[id] = sim.clock + 0.75

func wait(sim: RefCounted, id: String, npc: Dictionary, state: String, detail := "", delay := 0.85) -> void:
	if state != "working" and not routes.has(id):
		release(id)
	status(npc, state, detail)
	retry_at[id] = sim.clock + delay

func status(npc: Dictionary, state: String, detail := "") -> void:
	npc.job_status = state
	npc.job_detail = detail
	npc.state = state
	npc.working = state == "working"

func interrupt(id: String, npc: Dictionary, clock: float) -> void:
	var batch: Dictionary = npc.get("production", {})
	if not batch.is_empty() and not batch.has("paused_at"):
		batch.paused_at = clock
	npc.working = false
	npc.swing = false
	npc.erase("swing_until")
	reset(id)

func reset(id: String) -> void:
	routes.erase(id)
	retry_at.erase(id)
	gather_targets.erase(id)
	gear_targets.erase(id)
	release(id)

func release(id: String) -> void:
	for claim in claims.keys():
		if claims[claim] == id:
			claims.erase(claim)

func claimed(id: String, claim: String) -> bool:
	return claims.has(claim) and claims[claim] != id

static func stock_candidates(sim: RefCounted, npc: Dictionary, item: String) -> Dictionary:
	var candidates := {}
	var task: Dictionary = npc.get("task", {})
	for key: String in sim.by_owner.get(npc.owner, []):
		var building := storage(sim, npc.owner, key)
		if not building.is_empty() and float(building.progress) >= 100.0 and Items.stock_quantity(building.stock, item) > 0:
			var entrance := Vector2(sim.entrance_of(building))
			if inside_work_area(task, entrance):
				candidates[key] = entrance
	return candidates

static func storage(sim: RefCounted, owner: String, id: String) -> Dictionary:
	var building: Dictionary = sim.data.buildings.get(id, {})
	return building if building.get("owner") == owner and sim.resident_storage_capacity(building) > 0 else {}

static func storage_space(sim: RefCounted, building: Dictionary) -> int:
	return sim.resident_storage_capacity(building) - amount(building.get("stock", {})) if not building.is_empty() else 0

static func building_of(sim: RefCounted, owner: String, id: String, types: Array) -> Dictionary:
	var building: Dictionary = sim.data.buildings.get(id, {})
	return building if building.get("owner") == owner and building.get("type") in types and float(building.progress) >= 100.0 else {}

static func nearest(candidates: Dictionary, from: Vector2, limit := 18) -> Array:
	var keys := candidates.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return from.distance_squared_to(candidates[a]) < from.distance_squared_to(candidates[b]))
	return keys.slice(0, limit)

## Trees and rocks in the middle of a thicket come last: nobody can stand by them yet.
static func roomy_first(sim: RefCounted, cells: Array) -> Array:
	var roomy := []
	var enclosed := []
	for cell: Vector2i in cells:
		(roomy if sim.has_room_beside(cell) else enclosed).append(cell)
	return roomy + enclosed

static func tool_fits(actual: String, required: String) -> bool:
	return equipment_fits(actual, tool_options(required))

static func tool_options(required: String) -> Array:
	match required:
		"pickaxe": return ["pickaxe", "iron_pickaxe"]
		"shovel": return ["shovel", "iron_shovel"]
	return [required]

static func resource_claim(cell: Vector2i) -> String:
	return "resource:%d:%d" % [cell.x, cell.y]

static func resource_exists(item: String, source: String) -> bool:
	for kind: String in Resources.RULES:
		if gather_source_matches(item, source, kind):
			return true
	return false

static func gather_source_matches(item: String, source: String, kind: String) -> bool:
	# Only explicit legacy orders use loose stones as the source of their quota.
	var expected := "stone" if source.is_empty() and item == "stone" else source
	return (expected.is_empty() or expected == kind) and Resources.RULES.get(kind, {}).get("item") == item

static func hunt_exists(item: String, source: String) -> bool:
	for kind: String in Wildlife.SPECIES:
		if not Wildlife.SPECIES[kind].has("lone") and Wildlife.SPECIES[kind].loot.has(item) and (source.is_empty() or source == kind):
			return true
	return false

static func nearest_work_anchor(sim: RefCounted, npc: Dictionary) -> Vector2i:
	var position := point(npc)
	var anchor := cell_of(npc)
	var closest := INF
	for center: Vector2 in Placement.territory_centers(sim.data.settlements.get(npc.owner, {})):
		var distance := position.distance_squared_to(center)
		if distance < closest:
			anchor = Vector2i(center.round())
			closest = distance
	return anchor

static func set_work_anchor(task: Dictionary, center: Vector2i) -> void:
	task.work_anchor = [center.x, center.y]
	var selected := Vector2i(int(task.cell[0]), int(task.cell[1]))
	var combined_radius := int(task.radius) + WORK_RADIUS
	if selected.distance_squared_to(center) > combined_radius * combined_radius:
		# An old zone entirely outside the work area can resume with a local search.
		task.cell = task.work_anchor.duplicate()
		task.radius = WORK_RADIUS

static func work_center(task: Dictionary) -> Vector2i:
	return Vector2i(int(task.work_anchor[0]), int(task.work_anchor[1]))

static func inside_work_area(task: Dictionary, position: Vector2) -> bool:
	return not task.has("work_anchor") or position.distance_squared_to(Vector2(work_center(task))) <= WORK_RADIUS * WORK_RADIUS

static func resource_target_in_zone(task: Dictionary, position: Vector2) -> bool:
	return inside_work_area(task, position) and in_zone(task, position)

static func work_path(sim: RefCounted, task: Dictionary, from: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var blocked: Dictionary = sim.navigation_blockers()
	if task.has("work_anchor"):
		return sim.find_way(from, goal, blocked, WORK_ROUTE_NODES, work_center(task), WORK_RADIUS)
	return sim.find_way(from, goal, blocked)

static func in_zone(task: Dictionary, position: Vector2) -> bool:
	return position.distance_squared_to(Vector2(task.cell[0], task.cell[1])) <= float(task.radius) * float(task.radius)

static func bag_count(bag: Array, item: String) -> int:
	var total := 0
	for slot: Dictionary in bag:
		if slot.get("item") == item:
			total += int(slot.qty)
	return total

static func amount(stock: Dictionary) -> int:
	var total := 0
	for value in stock.values():
		total += int(value)
	return total

static func integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and int(value) == value

static func cell_of(record: Dictionary) -> Vector2i:
	return Vector2i(point(record).round())

static func point(record: Dictionary) -> Vector2:
	return Vector2(record.x, record.y)

static func empty_actor(npc: Dictionary) -> Dictionary:
	return {"x": npc.x, "y": npc.y, "bag": Pack.new_bag()}
