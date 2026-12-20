extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Farm = preload("res://scripts/station_work.gd")
const Wildlife = preload("res://scripts/wildlife_catalog.gd")
const Items = preload("res://scripts/inventory_system.gd")
const KINDS := ["pickup", "gather", "transfer", "farm", "hunt", "craft", "build_assist", "guard"]
const QUOTA_KINDS := ["pickup", "gather", "transfer", "hunt"]
const DEFAULT_STORAGE_KINDS := ["pickup", "gather", "hunt"]
const HUNT_TOOLS := ["stone_knife", "stone_sword", "axe"]
const HAND_CAPACITY := 12
const CRAFT_SECONDS := 1.25
const NEIGHBORS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const TOOL_SWINGS := {"axe": 36, "pickaxe": 40, "iron_pickaxe": 80}

var routes := {}
var claims := {}
var retry_at := {}
var gather_targets := {}

func prepare(npc: Dictionary) -> void:
	if npc.has("job_status") and npc.has("cargo") and npc.has("task"):
		return
	npc.merge({"bag": Pack.new_bag(), "task": {}, "pending_task": {}, "cargo": {}, "tool": "",
		"clothing": "", "auto_gear": false, "job_status": "idle", "working": false})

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
	npc.erase("gear_request")
	npc.erase("gear_status")
	reset(id)
	return "gear_enabled" if enabled else "gear_disabled"

func own_resident(sim: RefCounted, owner: String, id: String) -> Dictionary:
	var npc: Dictionary = sim.data.npcs.get(id, {})
	if npc.is_empty() or npc.owner != owner or not npc.get("arrived", true):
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
	var radius: Variant = payload.get("radius", 20)
	if not integer(radius, 1, 48):
		return {}
	var center := cell_of(sim.data.settlements.get(owner, sim.data.npcs[id]))
	var cell: Variant = payload.get("cell", [center.x, center.y])
	if cell is Vector2i:
		cell = [cell.x, cell.y]
	if not cell is Array or cell.size() != 2 or not integer(cell[0], -1000000, 1000000) or not integer(cell[1], -1000000, 1000000):
		return {}
	if center.distance_to(Vector2i(int(cell[0]), int(cell[1]))) > 128.0:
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
	return {"kind": kind, "item": item, "mode": mode, "source": source, "destination": destination,
		"target": target, "cell": [int(cell[0]), int(cell[1])], "radius": int(radius),
		"auto_destination": kind in DEFAULT_STORAGE_KINDS and destination.is_empty(),
		"amount": int(payload.get("amount", 1)), "done": 0}

func tick(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	prepare(npc)
	npc.swing = sim.clock < float(npc.get("swing_until", 0.0))
	if int(npc.carried) > 0:
		return false
	var task: Dictionary = npc.task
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
	if task.get("auto_destination", false) and storage(sim, npc.owner, task.destination).is_empty():
		var default_store := default_store_for(sim, npc)
		if default_store.is_empty() and (npc.pending_task.is_empty() or amount(npc.cargo) == 0):
			wait(sim, id, npc, "waiting_storage")
			return true
		if not default_store.is_empty():
			task.destination = default_store
	if not npc.pending_task.is_empty() and amount(npc.cargo) == 0:
		var pending: Dictionary = npc.pending_task
		var cancelled: bool = pending.kind == "cancel"
		activate(id, npc, {} if cancelled else pending, "cancelled" if cancelled else "idle")
		return true
	if amount(npc.cargo) > 0:
		if not task.is_empty() and task.kind == "hunt" and task.has("hunt_group") and amount(npc.cargo) < HAND_CAPACITY:
			if plan_drop(sim, id, npc, task, str(task.hunt_group)):
				return true
			task.erase("hunt_group")
		deliver(sim, id, npc, task)
		return true
	if task.is_empty():
		var order := specialist_order(sim, id, npc, npc.get("workshops", []))
		if not order.is_empty():
			start_production(sim, id, npc, order.item, "", order.id, true)
			return true
		if npc.auto_gear and maintain_clothing(sim, id, npc):
			return true
		return false
	if npc.auto_gear and not npc.has("replacement_tool") and str(npc.clothing).is_empty() and maintain_clothing(sim, id, npc, true):
		return true
	if task.kind == "guard":
		return false
	var limit := remaining(sim, npc, task)
	if limit <= 0:
		if task.mode == "maintain":
			wait(sim, id, npc, "stock_satisfied")
		else:
			finish(sim, id, npc)
		return true
	if task.kind in QUOTA_KINDS and not can_receive(sim, npc, task):
		wait(sim, id, npc, "destination_full", task.destination)
		return true
	match task.kind:
		"pickup":
			if not plan_drop(sim, id, npc, task):
				wait(sim, id, npc, "waiting_source", task.item)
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

func default_store_for(sim: RefCounted, npc: Dictionary) -> String:
	var origin := cell_of(npc)
	for kind: String in ["warehouse", "chest"]:
		var candidates := {}
		for key: String in sim.by_owner.get(npc.owner, []):
			var building := building_of(sim, npc.owner, key, [kind])
			if not building.is_empty():
				candidates[key] = Vector2(sim.entrance_of(building))
		for key: String in nearest(candidates, point(npc)):
			var entrance := Vector2i(candidates[key])
			if origin == entrance or not sim.world.find_path(origin, entrance, sim.navigation_blockers()).is_empty():
				return key
	return ""

func can_receive(sim: RefCounted, npc: Dictionary, task: Dictionary) -> bool:
	var destination: String = task.destination
	if destination.is_empty():
		return Pack.capacity(npc.bag, task.item) > 0
	var building := storage(sim, npc.owner, destination)
	if not building.is_empty():
		return storage_space(sim, building) > 0
	var recipient: Dictionary = sim.data.npcs.get(destination, {})
	if recipient.get("owner") == npc.owner:
		prepare(recipient)
		return Pack.capacity(recipient.bag, task.item) > 0
	return false

func remaining(sim: RefCounted, npc: Dictionary, task: Dictionary) -> int:
	if task.kind == "build_assist":
		return 1
	if task.mode != "maintain":
		return int(task.amount) - int(task.done)
	var destination := storage(sim, npc.owner, task.destination)
	if destination.is_empty():
		return int(task.amount) - bag_count(npc.bag, task.item)
	return int(task.amount) - int(destination.stock.get(task.item, 0))

func plan_drop(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary, group := "") -> bool:
	var candidates := {}
	for key in sim.data.drops:
		var drop: Dictionary = sim.data.drops[key]
		if group.is_empty():
			if drop.item != task.item or (not task.source.is_empty() and task.source != key) or not in_zone(task, point(drop)):
				continue
		elif drop.get("group") != group:
			continue
		if not claimed(id, "drop:" + key):
			candidates[key] = point(drop)
	for key: String in nearest(candidates, point(npc)):
		var drop: Dictionary = sim.data.drops[key]
		var capacity := HAND_CAPACITY - amount(npc.cargo)
		if group.is_empty() or drop.item == task.item:
			capacity = mini(capacity, remaining(sim, npc, task) - int(npc.cargo.get(task.item, 0)))
		if capacity <= 0:
			continue
		if at(sim, id, npc, cell_of(drop), "working", "drop:" + key, true):
			var actor := empty_actor(npc)
			sim.pickup_item(actor, key, capacity)
			take_actor_cargo(npc, actor.bag)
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
		if gather_target_available(sim, id, chosen, kind):
			if work_resource(sim, id, npc, task, chosen, kind):
				return
		reset(id)
	var candidates := {}
	var occupied := false
	var center := Vector2i(int(task.cell[0]), int(task.cell[1]))
	var radius: int = task.radius
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var cell := Vector2i(x, y)
			if center.distance_squared_to(cell) > radius * radius:
				continue
			var kind: String = sim.world.resource_at(cell)
			if not Resources.RULES.has(kind) or Resources.RULES[kind].item != task.item:
				continue
			if not task.source.is_empty() and task.source != kind:
				continue
			if sim.resource_left(cell, kind) <= 0 or sim.footprint.has(cell):
				continue
			if claimed(id, resource_claim(cell)):
				occupied = true
			else:
				candidates[cell] = Vector2(cell)
	var missing_tool := ""
	for key: Vector2i in nearest(candidates, point(npc), candidates.size()):
		var kind: String = sim.world.resource_at(key)
		var required: String = Resources.RULES[kind].tool
		if not required.is_empty() and not tool_fits(npc.tool, required):
			if missing_tool.is_empty():
				missing_tool = required
			continue
		if work_resource(sim, id, npc, task, key, kind):
			return
	if not missing_tool.is_empty():
		equip(sim, id, npc, tool_options(missing_tool), "tool")
		return
	var failure := "no_path"
	if candidates.is_empty():
		failure = "resource_busy" if occupied else "no_resource"
	wait(sim, id, npc, failure, task.item)

func gather_target_available(sim: RefCounted, id: String, cell: Vector2i, kind: String) -> bool:
	return not sim.footprint.has(cell) and Resources.RULES.has(kind) \
		and sim.resource_left(cell, kind) > 0 and not claimed(id, resource_claim(cell))

func work_resource(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary, cell: Vector2i, kind: String) -> bool:
	if at(sim, id, npc, cell, "working", resource_claim(cell), true):
		var actor := empty_actor(npc)
		var result: String = sim.harvest_at(actor, cell, kind, npc.tool, false)
		var chipped := result.begins_with("chopped:") or result.begins_with("rock_hit:")
		var felled := result.begins_with("tree_felled:") or result.begins_with("rock_broken:")
		take_actor_cargo(npc, actor.bag)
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
	var count := mini(HAND_CAPACITY, mini(limit, mini(space, int(source.stock.get(task.item, 0)))))
	if count <= 0:
		wait(sim, id, npc, "waiting_source", task.item)
		return
	if at_building(sim, id, npc, source, "moving"):
		source.stock[task.item] = int(source.stock.get(task.item, 0)) - count
		npc.cargo[task.item] = count
		reset(id)

func hunt(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	if task.has("hunt_group"):
		if plan_drop(sim, id, npc, task, str(task.hunt_group)):
			return
		if sim.data.animals.get(task.hunt_group, {}).has("pending_loot"):
			wait(sim, id, npc, "waiting_source", task.item)
			return
		task.erase("hunt_group")
	if not equip(sim, id, npc, HUNT_TOOLS, "tool"):
		return
	var candidates := {}
	var center := Vector2(task.cell[0], task.cell[1])
	for animal_id: String in sim.wildlife.nearby(center, float(task.radius)):
		var animal: Dictionary = sim.data.animals[animal_id]
		if hunt_exists(task.item, animal.species) and (task.source.is_empty() or task.source == animal.species):
			if not claimed(id, "animal:" + animal_id):
				candidates[animal_id] = point(animal)
	for animal_id: String in nearest(candidates, point(npc)):
		var animal_pos: Vector2 = candidates[animal_id]
		var direction := animal_pos - point(npc)
		if sim.in_melee_range(point(npc), animal_pos, direction):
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
			wait(sim, id, npc, "working", animal_id, 0.25)
			return
		at(sim, id, npc, Vector2i(animal_pos.round()), "moving", "animal:" + animal_id, true)
		if routes.has(id):
			routes[id].animal = animal_id
			return
	wait(sim, id, npc, "waiting_source" if candidates.is_empty() else "no_path", task.item)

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

func start_production(sim: RefCounted, id: String, npc: Dictionary, recipe: String, source: String, recipient: String, gear: bool) -> void:
	var ingredients := recipe_ingredients(sim, npc, recipe)
	if ingredients.is_empty():
		wait(sim, id, npc, "missing_materials", recipe)
		return
	if not procure(sim, id, npc, ingredients):
		return
	var station := choose_station(sim, id, npc, recipe, source)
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
		if recipient_id == id or recipient.owner != npc.owner or wanted.is_empty():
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

func recipe_ingredients(sim: RefCounted, npc: Dictionary, item: String) -> Dictionary:
	var totals := {}
	for ingredients in [Pack.RECIPES.get(item, {}), Pack.ALTERNATE_RECIPES.get(item, {})]:
		for ingredient: String in ingredients:
			totals[ingredient] = bag_count(npc.bag, ingredient)
			for building_id in sim.by_owner.get(npc.owner, []):
				var building := storage(sim, npc.owner, building_id)
				if not building.is_empty() and float(building.progress) >= 100.0:
					totals[ingredient] += int(building.stock.get(ingredient, 0))
	return Pack.ingredients_for(item, totals)

func procure(sim: RefCounted, id: String, npc: Dictionary, ingredients: Dictionary) -> bool:
	for item: String in ingredients:
		var need := int(ingredients[item]) - bag_count(npc.bag, item)
		if need <= 0:
			continue
		var fetch := try_fetch(sim, id, npc, item, need)
		if fetch != "moving":
			wait(sim, id, npc, fetch, item)
		return false
	return true

func try_fetch(sim: RefCounted, id: String, npc: Dictionary, item: String, number: int) -> String:
	var candidates := stock_candidates(sim, npc, item)
	for key: String in nearest(candidates, point(npc)):
		var building := storage(sim, npc.owner, key)
		if at(sim, id, npc, sim.entrance_of(building), "moving"):
			var taken := Pack.add(npc.bag, item, mini(number, int(building.stock.get(item, 0))))
			building.stock[item] = int(building.stock.get(item, 0)) - taken
			return "moving" if taken > 0 else "inventory_full"
		if routes.has(id):
			return "moving"
	return "missing_materials" if candidates.is_empty() else "no_path"

func choose_station(sim: RefCounted, id: String, npc: Dictionary, recipe: String, source: String) -> Dictionary:
	var types := Pack.recipe_stations(recipe)
	if types.is_empty():
		return {}
	var candidates := {}
	for key: String in sim.by_owner.get(npc.owner, []):
		if not source.is_empty() and key != source:
			continue
		var building := building_of(sim, npc.owner, key, types)
		if not building.is_empty():
			candidates[key] = Vector2(sim.entrance_of(building))
	for key: String in nearest(candidates, point(npc)):
		var station: Dictionary = sim.data.buildings[key]
		if at(sim, id, npc, sim.entrance_of(station), "working"):
			return {"id": key}
		if routes.has(id):
			return {}
	wait(sim, id, npc, "station_required" if candidates.is_empty() else "no_path", recipe)
	return {}

func equip(sim: RefCounted, id: String, npc: Dictionary, options: Array, field: String, optional := false) -> bool:
	if npc[field] in options:
		return true
	var replacing: bool = field == "tool" and npc.get("replacement_tool", "") in options
	for item: String in options:
		if bag_count(npc.bag, item) > 0:
			var old: String = npc[field]
			var updated: Array = npc.bag.duplicate(true)
			Pack.remove(updated, item, 1)
			if not old.is_empty() and Pack.add(updated, old, 1) != 1:
				if not optional:
					wait(sim, id, npc, "destination_full", old)
				return false
			npc.bag.assign(updated)
			npc[field] = item
			if replacing:
				npc.erase("replacement_tool")
			if replacing or npc.get("gear_request", "") in options:
				npc.erase("gear_request")
				npc.erase("gear_status")
			return true
	var stock_issue := ""
	for item: String in options:
		var fetch := try_fetch(sim, id, npc, item, 1)
		if fetch == "moving":
			npc.gear_status = "moving"
			return false
		if fetch != "missing_materials":
			stock_issue = fetch
	if replacing:
		npc.gear_request = npc.replacement_tool
	if not npc.auto_gear and not replacing:
		wait(sim, id, npc, "missing_tool" if stock_issue.is_empty() else stock_issue, options[0])
		return false
	for item: String in options:
		if not Pack.recipe_stations(item).is_empty():
			continue
		var ingredients := recipe_ingredients(sim, npc, item)
		if not ingredients.is_empty():
			if replacing:
				npc.gear_request = item
				npc.gear_status = "crafting"
				start_production(sim, id, npc, item, "", id, true)
				return false
			if procure(sim, id, npc, ingredients):
				if Pack.craft(npc.bag, item).begins_with("crafted:"):
					return equip(sim, id, npc, options, field, optional)
				wait(sim, id, npc, "destination_full", item)
			return false
	for item: String in options:
		if not Pack.recipe_stations(item).is_empty():
			if not optional and available_workshop(sim, npc, item) and not recipe_ingredients(sim, npc, item).is_empty():
				start_production(sim, id, npc, item, "", id, true)
				return false
			if optional and not str(npc.get("gear_request", "")).is_empty():
				return false
			npc.gear_request = item
			npc.gear_status = "waiting_specialist"
			if not optional:
				wait(sim, id, npc, "waiting_specialist", item)
			return false
	var failure := "missing_materials" if stock_issue.is_empty() else stock_issue
	npc.gear_status = failure
	wait(sim, id, npc, failure, options[0])
	return false

func available_workshop(sim: RefCounted, npc: Dictionary, item: String) -> bool:
	var learned: Array = npc.get("workshops", [])
	return Pack.recipe_stations(item).any(func(kind: String) -> bool: return kind in learned and sim.has_completed_building(npc.owner, kind))

func maintain_clothing(sim: RefCounted, id: String, npc: Dictionary, optional := false) -> bool:
	if not str(npc.clothing).is_empty():
		return false
	var equipped := equip(sim, id, npc, Pack.GARMENTS, "clothing", optional)
	return not equipped and (not optional or routes.has(id))

func deliver(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var destination: String = npc.get("gear_delivery", task.get("destination", ""))
	var recipient: Dictionary = sim.data.npcs.get(destination, {})
	var building := storage(sim, npc.owner, destination)
	var pending: bool = not npc.pending_task.is_empty()
	var job_state := "unloading" if pending else "delivering"
	var delivered := 0
	var item: String = task.get("item", "")
	var requested := remaining(sim, npc, task) if not pending and task.get("mode") == "maintain" else HAND_CAPACITY * 20
	if not building.is_empty():
		if storage_space(sim, building) > 0:
			if not at_building(sim, id, npc, building, job_state):
				return
			for material: String in npc.cargo.keys():
				var limit := requested if material == item else int(npc.cargo[material])
				var moved := mini(limit, mini(int(npc.cargo[material]), storage_space(sim, building)))
				if moved > 0:
					building.stock[material] = int(building.stock.get(material, 0)) + moved
					remove_cargo(npc, material, moved)
					npc.delivered = int(npc.delivered) + moved
					if material == item:
						delivered = moved
	elif recipient.get("owner") == npc.owner:
		prepare(recipient)
		if at(sim, id, npc, cell_of(recipient), job_state, "", true):
			if task.get("kind") == "craft" or npc.has("gear_delivery"):
				for material: String in npc.cargo.keys():
					equip_delivered(npc, recipient, material)
			delivered = unload_bag(npc, recipient.bag, item, requested)
		else:
			if not routes.has(id):
				wait(sim, id, npc, "no_path", destination)
			return
	elif destination.is_empty():
		delivered = unload_bag(npc, npc.bag, item, requested)
	if task.get("kind") in QUOTA_KINDS:
		task.done = int(task.done) + delivered
	if amount(npc.cargo) > 0:
		if pending and not destination.is_empty() and building.is_empty() and recipient.is_empty():
			# Recover the old parcel when its destination has been removed.
			unload_bag(npc, npc.bag, "", 0)
			if amount(npc.cargo) > 0 and sim.drop_materials(point(npc), npc.cargo):
				npc.cargo.clear()
		elif task.get("mode") == "maintain" and remaining(sim, npc, task) <= 0 and storage_space(sim, building) > 0:
			wait(sim, id, npc, "stock_satisfied", destination)
			return
		if amount(npc.cargo) > 0:
			wait(sim, id, npc, "destination_full" if destination.is_empty() or not building.is_empty() or not recipient.is_empty() else "invalid_target", destination)
			return
	npc.erase("gear_delivery")
	reset(id)
	status(npc, job_state)

func take_actor_cargo(npc: Dictionary, bag: Array) -> void:
	for slot: Dictionary in bag:
		if not slot.is_empty():
			npc.cargo[slot.item] = int(npc.cargo.get(slot.item, 0)) + int(slot.qty)
			npc.worked = int(npc.get("worked", 0)) + int(slot.qty)

func equip_delivered(carrier: Dictionary, recipient: Dictionary, item: String) -> void:
	var field := ""
	if item in Pack.GARMENTS:
		field = "clothing"
	elif item in Items.TOOLS and (str(recipient.tool).is_empty() or needs_tool(recipient, item)):
		field = "tool"
	if field.is_empty() or recipient[field] == item:
		return
	var previous: String = recipient[field]
	if not previous.is_empty() and Pack.add(recipient.bag, previous, 1) != 1:
		return
	recipient[field] = item
	var broken: String = recipient.get("replacement_tool", "")
	var replacing := field == "tool" and (item == broken or (broken in tool_options("pickaxe") and item in tool_options("pickaxe")))
	if replacing:
		recipient.erase("replacement_tool")
	if replacing or recipient.get("gear_request") == item:
		recipient.erase("gear_request")
		recipient.erase("gear_status")
	remove_cargo(carrier, item, 1)

func needs_tool(npc: Dictionary, item: String) -> bool:
	var task: Dictionary = npc.task
	if task.get("kind") == "hunt":
		return item in HUNT_TOOLS and npc.tool not in HUNT_TOOLS
	if task.get("kind") == "gather":
		for kind: String in Resources.RULES:
			var rule: Dictionary = Resources.RULES[kind]
			if rule.item == task.item and (task.source.is_empty() or task.source == kind):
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
	return maxi(0, int(TOOL_SWINGS[tool]) - int(npc.get("tool_wear", {}).get(tool, 0)))

func wear_tool(sim: RefCounted, id: String, npc: Dictionary) -> bool:
	var tool: String = npc.get("tool", "")
	if not TOOL_SWINGS.has(tool):
		return false
	var wear: Dictionary = npc.get("tool_wear", {})
	wear[tool] = int(wear.get(tool, 0)) + 1
	npc.tool_wear = wear
	if tool_remaining(npc) > 0:
		return false
	wear.erase(tool)
	npc.tool = ""
	npc.replacement_tool = tool
	reset(id)
	wait(sim, id, npc, "tool_broken", tool, 0.38)
	return true

func unload_bag(npc: Dictionary, bag: Array, primary: String, requested: int) -> int:
	var delivered := 0
	for item: String in npc.cargo.keys():
		var limit := requested if item == primary else int(npc.cargo[item])
		var moved := Pack.add(bag, item, mini(limit, int(npc.cargo[item])))
		remove_cargo(npc, item, moved)
		if item == primary:
			delivered = moved
	return delivered

func remove_cargo(npc: Dictionary, item: String, count: int) -> void:
	var left := int(npc.cargo[item]) - count
	if left <= 0:
		npc.cargo.erase(item)
	else:
		npc.cargo[item] = left

func update_assist_target(sim: RefCounted, id: String, npc: Dictionary, task: Dictionary) -> void:
	var manual: String = sim.intents.get(npc.owner, {}).get("work_on", "")
	var player: Dictionary = sim.data.players.get(npc.owner, {})
	var site: Dictionary = sim.data.buildings.get(manual, {})
	var target := ""
	if (task.target.is_empty() or task.target == manual) and not player.is_empty() and not site.is_empty():
		if site.owner == npc.owner and float(site.progress) < 100.0 and sim.near_entrance(player, site):
			target = manual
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
		if task.get("kind") == "build_assist" and npc.get("job_detail") == target and npc.get("working", false):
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
	var candidates: Array[Vector2i] = [goal]
	if adjacent:
		for offset: Vector2i in NEIGHBORS.slice(1):
			candidates.append(goal + offset)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return from.distance_squared_to(a) < from.distance_squared_to(b))
	for cell in candidates:
		if sim.navigation_blockers().has(cell) or not sim.can_move(Vector2(cell)):
			continue
		var path: Array[Vector2i] = sim.world.find_path(from, cell, sim.navigation_blockers())
		if from != cell and path.is_empty():
			continue
		if not claim.is_empty():
			release(id)
			claims[claim] = id
		if from == cell and point(npc).distance_to(Vector2(cell)) < 0.08:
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
	if gather_targets.has(id):
		var target: Vector2i = gather_targets[id]
		if not gather_target_available(sim, id, target, sim.world.resource_at(target)):
			reset(id)
			return false
	if route.has("drop") and not sim.data.drops.has(route.drop):
		reset(id)
		return false
	if route.has("animal"):
		var animal: Dictionary = sim.data.animals.get(route.animal, {})
		if animal.is_empty() or not sim.wildlife.visible(animal) or Vector2(path.back()).distance_squared_to(point(animal)) > 4.0:
			reset(id)
			return false
	var cell: Vector2i = path[0]
	if sim.navigation_blockers().has(cell) or not sim.can_move(Vector2(cell)):
		reset(id)
		return false
	var moved := point(npc).move_toward(Vector2(cell), interval * 3.2)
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
	release(id)

func release(id: String) -> void:
	for claim in claims.keys():
		if claims[claim] == id:
			claims.erase(claim)

func claimed(id: String, claim: String) -> bool:
	return claims.has(claim) and claims[claim] != id

static func stock_candidates(sim: RefCounted, npc: Dictionary, item: String) -> Dictionary:
	var candidates := {}
	for key: String in sim.by_owner.get(npc.owner, []):
		var building := storage(sim, npc.owner, key)
		if not building.is_empty() and float(building.progress) >= 100.0 and int(building.stock.get(item, 0)) > 0:
			candidates[key] = Vector2(sim.entrance_of(building))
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

static func tool_fits(actual: String, required: String) -> bool:
	return actual in tool_options(required)

static func tool_options(required: String) -> Array:
	return ["pickaxe", "iron_pickaxe"] if required == "pickaxe" else [required]

static func resource_claim(cell: Vector2i) -> String:
	return "resource:%d:%d" % [cell.x, cell.y]

static func resource_exists(item: String, source: String) -> bool:
	for kind: String in Resources.RULES:
		if Resources.RULES[kind].item == item and (source.is_empty() or source == kind):
			return true
	return false

static func hunt_exists(item: String, source: String) -> bool:
	for kind: String in Wildlife.SPECIES:
		if Wildlife.SPECIES[kind].loot.has(item) and (source.is_empty() or source == kind):
			return true
	return false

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
