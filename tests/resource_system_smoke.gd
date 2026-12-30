extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Rules = preload("res://scripts/resource_rules.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Saves = preload("res://scripts/save_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const PEER := 1
const NONE := Vector2i(1000000, 1000000)

var sim: RefCounted
var player: Dictionary
var owner: String
var spawn: Vector2i
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var file := "user://resource-smoke-%d.json" % Time.get_ticks_usec()
	if not chunk_order() or not legacy_save(file + "-legacy"):
		return
	sim = Sim.new()
	if not check(sim.open(1848, file).is_empty(), "open the test world"):
		return
	owner = sim.login(PEER, "resource-smoke-profile", "Resource Test")
	player = sim.data.players[owner]
	spawn = Vector2i(player.spawn_x, player.spawn_y)
	var stump := spawn + World.START_WOOD[0]
	if not starter_progression(stump):
		return
	print("RESOURCE_SMOKE gathered from an empty bag and built all five starter structures")
	if not stations():
		return
	print("RESOURCE_SMOKE processed timber and iron, planted cotton and bartered for fat")
	if not save_and_regrow(file, stump):
		return
	print("RESOURCE_SMOKE persisted crop/depletion, restored an open node and kept the built-over node depleted")
	if not ranged_recipes_and_wear(file):
		return
	print("RESOURCE_SMOKE crafted ranged gear by hand and reloaded worn equipment")
	print("RESOURCE_SMOKE_OK")
	quit(0)

func chunk_order() -> bool:
	var first := World.new(1848)
	var second := World.new(1848)
	var regions := [Vector2i.ZERO, Vector2i(2, 3), Vector2i(-3, 0), Vector2i(7, -4)]
	var expected := {}
	for region in regions:
		expected[region] = first.get_chunk(region)
	regions.reverse()
	for region in regions:
		if not check(second.get_chunk(region) == expected[region], "chunk order leaves terrain and sources unchanged"):
			return false
	return true

func legacy_save(file: String) -> bool:
	var cell := World.START_STONE[0]
	var key := Sim.cell_key(cell)
	var layout := World.new(1848, World.LEGACY_LAYOUT)
	var house_cell := NONE
	for y in range(-12, 13):
		for x in range(-12, 13):
			var candidate := Vector2i(x, y)
			if layout.is_buildable(candidate) and layout.resource_at(candidate) not in ["", "wood", "stone"]:
				house_cell = candidate
				break
		if house_cell != NONE:
			break
	if not check(house_cell != NONE, "an old building can overlap a new kind of resource"):
		return false
	var old := {"version": Saves.SLOT_VERSION, "seed": 1848, "clock": 120.0, "next_id": 1,
		"players": {}, "settlements": {}, "buildings": {}, "npcs": {}, "drops": {}, "excavations": {},
		"deposits": {key: {"x": cell.x, "y": cell.y, "left": 0}}}
	old.buildings.b0 = {"type": "house", "owner": "p0", "x": house_cell.x, "y": house_cell.y,
		"progress": 100.0, "hp": 100, "stock": {"wood": 0, "stone": 0}}
	if not check(Saves.write_world(file, old) == OK, "write older slot-based save"):
		return false
	var older := Sim.new()
	if not check(older.open(0, file).is_empty(), "load older slot-based save"):
		return false
	var record: Dictionary = older.data.deposits[key]
	if not check(int(older.data.deposits[Sim.cell_key(house_cell)].left) == 0, "new source stays hidden under an old house"):
		return false
	return check(int(older.data.layout) == World.LEGACY_LAYOUT and record.kind == "stone"
			and float(record.regrow_at) > older.clock, "old layout and depletion migrate with a recovery timestamp")

func starter_progression(stump: Vector2i) -> bool:
	var budget := Economy.starter_requirements()
	if not check(Pack.material_count(player.bag) == 0, "empty initial inventory"):
		return false
	var before: int = sim.data.buildings.size()
	var empty_site := find_site("campfire", "cost")
	if not check(empty_site != NONE, "find a suitable but unaffordable campfire site") or not expect("build", ["campfire", empty_site], "cost"):
		return false
	if not check(sim.data.buildings.size() == before and Pack.material_count(player.bag) == 0, "refused placement spends nothing"):
		return false
	if not collect("branch", budget.branch) or not collect("loose_stone", budget.loose_stone):
		return false
	if not expect("craft", ["axe"], "crafted:axe") or not equip("axe"):
		return false
	if not cut(stump) or not collect("wood", budget.wood):
		return false
	var costs: Dictionary = Pack.RECIPES.pickaxe.duplicate()
	for kind in Economy.STARTER_BUILDINGS:
		var cost: Dictionary = Economy.BUILDINGS[kind].cost()
		for item in cost:
			costs[item] = int(costs.get(item, 0)) + int(cost[item])
	if not craft_until("wood", costs.wood) or not craft_until("firewood", costs.firewood):
		return false
	if not check(amount("log") >= int(costs.log), "retain raw logs for the five building costs"):
		return false
	if not expect("craft", ["pickaxe"], "crafted:pickaxe") or not equip("pickaxe"):
		return false
	if not collect("stone", budget.stone) or not collect("fiber", budget.fiber):
		return false
	if not craft_until("rope", costs.rope) or not collect("reed", budget.reed):
		return false
	if not build("campfire", stump):
		return false
	var materials := Pack.summary(player.bag)
	if not expect("build", ["shelter", stump], "overlap_building") or not check(Pack.summary(player.bag) == materials,
			"an overlapping footprint cannot consume materials"):
		return false
	if not build("shelter"):
		return false
	return build("settlement_center") and build("house") and build("builder_hut")

func stations() -> bool:
	if not expect("craft", ["plank"], "station_required") or not supply_and_build("carpenter"):
		return false
	var smith_cost: Dictionary = Economy.BUILDINGS.smith.cost()
	Pack.add(player.bag, "log", ceili(float(smith_cost.plank) / Pack.output_amount("plank")))
	if not craft_until("plank", smith_cost.plank) or not check(amount("plank") == smith_cost.plank, "four planks per log"):
		return false
	if not expect("craft", ["iron_ingot"], "station_required"):
		return false
	supply(Pack.RECIPES.shovel)
	if not expect("craft", ["shovel"], "crafted:shovel") or not equip("shovel"):
		return false
	if not collect("clay", smith_cost.clay, 40) or not equip("pickaxe"):
		return false
	if not collect("iron_ore", Pack.RECIPES.iron_ingot.iron_ore, 50) or not supply_and_build("smith"):
		return false
	var smith := find_owned("smith")
	if not expect("craft", ["iron_ingot"], "station_required") or not expect("craft", ["iron_ingot", find_owned("carpenter")], "station_required"):
		return false
	if not expect("craft", ["iron_ingot", smith], "crafted:iron_ingot") or not expect("craft", ["nails", smith], "crafted:nails"):
		return false
	if not check(amount("nails") == 2, "two nail bundles per ingot") or not supply_and_build("trader"):
		return false
	Pack.add(player.bag, "rope", 2)
	if not expect("craft", ["animal_fat", find_owned("trader")], "crafted:animal_fat"):
		return false
	if not collect("seeds", 1, 30) or not collect("cotton", 1, 50) or not supply_and_build("garden"):
		return false
	return expect("plant", ["cotton"], "planted:cotton") and expect("harvest_crop", [], "crop_growing") and start_partial_chest()

func start_partial_chest() -> bool:
	supply(Economy.BUILDINGS.warehouse.cost())
	var cell := find_site("warehouse")
	if not check(cell != NONE, "find a location for the future chest"):
		return false
	if not expect("build", ["warehouse", cell], "placed"):
		return false
	var id: String = sim.footprint[cell]
	var building: Dictionary = sim.data.buildings[id]
	move_to(sim.entrance_of(building))
	if not expect("work", [id], "working"):
		return false
	sim.advance(1.0)
	return check(float(building.progress) > 0.0 and float(building.progress) < 100.0, "leave a paid chest under construction")

func ranged_recipes_and_wear(file: String) -> bool:
	if not check("bow" in Items.TOOLS and not Items.WEAPON_DAMAGE.has("bow")
			and Items.BOW_DAMAGE == 16.0 and Items.BOW_REACH == 12.0, "bow is a ranged tool with the expected damage and reach"):
		return false
	player.bag.assign(Pack.new_bag())
	supply({"wood": 7, "rope": 3, "branch": 3, "stone": 3})
	if not expect("craft", ["bow"], "crafted:bow") or not equip("bow"):
		return false
	var bow_slot := int(player.equipped)
	if not check(amount("bow") == 1 and amount("wood") == 4 and amount("rope") == 2
			and Pack.remaining_durability(player.bag[bow_slot]) == 75, "three wood and one rope make a bow with 75 uses"):
		return false
	Pack.wear_weapon(player.bag, bow_slot)
	if not expect("craft", ["bow"], "crafted:bow") or not expect("craft", ["arrow"], "crafted:arrow"):
		return false
	if not check(amount("arrow") == 5 and amount("branch") == 2 and amount("stone") == 2, "one branch and one stone make five arrows"):
		return false
	if not expect("craft", ["arrow"], "crafted:arrow"):
		return false
	var arrow_stacks: Array = player.bag.filter(func(slot: Dictionary) -> bool: return slot.get("item") == "arrow")
	if not check(arrow_stacks.size() == 1 and int(arrow_stacks[0].qty) == 10
			and int(player.bag[bow_slot].qty) == 2 and Pack.remaining_durability(player.bag[bow_slot]) == 74,
			"arrows stack and the second bow preserves the first bow's wear"):
		return false
	var chest := find_owned("warehouse")
	var axe_slot := Pack.SLOT_COUNT - 1
	Pack.add_stack(player.bag, {"item": "axe_2", "qty": 1, "durabilities": [12]}, 1, axe_slot)
	move_to(sim.entrance_of(sim.data.buildings[chest]))
	if not expect("stock_move", [chest, [bow_slot, "bow"], 1], "stored:1"):
		return false
	if not check(sim.save() == OK, "save the chest with a worn bow and the bag with an older worn weapon"):
		return false
	sim = Sim.new()
	if not check(sim.open(0, file).is_empty(), "reload the saved ranged gear"):
		return false
	owner = sim.login(PEER, "resource-smoke-profile", "Resource Test")
	player = sim.data.players[owner]
	var stock: Dictionary = sim.data.buildings[chest].stock
	if not check(int(stock.get("bow@74", 0)) == 1 and player.bag[axe_slot].get("item") == "axe_2"
			and Pack.remaining_durability(player.bag[axe_slot]) == 12
			and Pack.remaining_durability(player.bag[bow_slot]) == 75 and amount("arrow") == 10,
			"reload the worn bow stock key, full bow, arrows and worn upgraded axe"):
		return false
	move_to(sim.entrance_of(sim.data.buildings[chest]))
	return expect("stock_move", [chest, ["bow", bow_slot], 1], "withdrawn:1") and check(
		int(player.bag[bow_slot].qty) == 2 and Pack.remaining_durability(player.bag[bow_slot]) == 74,
		"withdraw the worn bow into the stack with its durability intact")

func save_and_regrow(file: String, stump: Vector2i) -> bool:
	var open_cell := NONE
	for record in sim.data.deposits.values():
		if record.kind == "stone" and int(record.left) == 0 and not sim.footprint.has(Vector2i(Sim.position(record))) \
				and float(record.regrow_at) > sim.clock and float(record.regrow_at) < Sim.Places.NEVER:
			open_cell = Vector2i(Sim.position(record))
			break
	if not check(open_cell != NONE, "an exhausted stone deposit"):
		return false
	var key := Sim.cell_key(open_cell)
	var blocked := Sim.cell_key(stump)
	var ready_at := float(sim.data.deposits[key].regrow_at)
	var blocked_at := float(sim.data.deposits[blocked].regrow_at)
	if not check(ready_at - sim.clock <= 5 * Sim.GAME_DAY_SECONDS and ready_at > sim.clock,
			"restoration timestamp uses game days"):
		return false
	move_to(open_cell + Vector2i.RIGHT)
	sim.refresh_spatial()
	if not check(sim.snapshot(owner).deposits.has(key), "nearby depletion is visible"):
		return false
	move_to(open_cell + Vector2i(65, 65))
	sim.refresh_spatial()
	if not check(not sim.snapshot(owner).deposits.has(key), "depletion outside the current region is culled"):
		return false
	move_to(open_cell + Vector2i.RIGHT)
	sim.refresh_spatial()
	if not check(sim.snapshot(owner).deposits.has(key), "returning to the region exposes the same depleted node"):
		return false
	if not check(sim.save() == OK, "save exhausted sources"):
		return false
	var site_id := find_owned("warehouse")
	var site_before: Dictionary = sim.data.buildings[site_id].duplicate(true)
	sim = Sim.new()
	if not check(sim.open(0, file).is_empty(), "reload the world and seed"):
		return false
	owner = sim.login(PEER, "resource-smoke-profile", "Resource Test")
	player = sim.data.players[owner]
	var site: Dictionary = sim.data.buildings[site_id]
	if not check(is_equal_approx(float(site.progress), float(site_before.progress)) and site.paid.size() == site_before.paid.size(),
			"progress and contribution remain on the same site after restart"):
		return false
	for item in site_before.paid:
		if not check(int(site.paid.get(item, 0)) == int(site_before.paid[item]), "persisted contribution of " + item):
			return false
	var materials := Pack.summary(player.bag)
	if not finish(site_id) or not check(Pack.summary(player.bag) == materials, "resuming a paid site spends no more materials"):
		return false
	if not check(float(sim.data.deposits[key].regrow_at) == ready_at and sim.resource_left(open_cell, "stone") == 0,
			"stable deposit key and depletion survive restart"):
		return false
	sim.clock = maxf(ready_at, blocked_at) + 1.0
	if not check(sim.resource_left(open_cell, "stone") == sim.world.resource_amount(open_cell, "stone")
			and sim.resource_left(stump, "wood") == 0, "free resource restored, building prevents restoration"):
		return false
	if not check(not sim.can_build_at(open_cell) and not sim.can_build_at(stump), "live deposit and existing building reject placement"):
		return false
	var bag: Array = player.bag.duplicate(true)
	var equipped := int(player.equipped)
	player.bag.assign(Pack.new_bag())
	Pack.add(player.bag, "pickaxe", 1)
	Pack.add(player.bag, "firewood", (Pack.SLOT_COUNT - 1) * Pack.STACK_LIMIT)
	if not check(stand_near(open_cell), "reach the restored deposit") or not equip("pickaxe"):
		return false
	if not check(Pack.capacity(player.bag, "stone") == 0 and Pack.material_count(player.bag) > 120,
			"use the available slots without a shared materials limit"):
		return false
	var rock_qty: int = sim.resource_left(open_cell, "stone")
	var rock_drop := break_rock(open_cell, "stone", file)
	if rock_drop.is_empty() or not expect("pickup", [rock_drop], "bag_full"):
		return false
	if not check(int(sim.data.drops[rock_drop].qty) == rock_qty, "full bag leaves every stone on the ground"):
		return false
	var last_slot := Pack.SLOT_COUNT - 1
	Pack.take_from_slot(player.bag, last_slot, Pack.STACK_LIMIT)
	Pack.add(player.bag, "stone", Pack.STACK_LIMIT - 1)
	if not expect("pickup", [rock_drop], "picked_up:1") or not check(int(sim.data.drops[rock_drop].qty) == rock_qty - 1,
			"take only the stone that fits in the partial stack"):
		return false
	Pack.take_from_slot(player.bag, last_slot - 1, Pack.STACK_LIMIT)
	if not expect("pickup", [rock_drop], "picked_up:%d" % (rock_qty - 1)):
		return false
	player.bag.assign(bag)
	player.equipped = equipped
	for id in sim.by_owner.get(sim.settlement_owner(owner), []):
		var building: Dictionary = sim.data.buildings[id]
		if building.type == "garden":
			move_to(sim.entrance_of(building))
			return expect("harvest_crop", [], "harvested_crop:cotton:3")
	return check(false, "find persisted garden")

func collect(kind: String, target: int, radius := World.STARTER_REACH) -> bool:
	var rule: Dictionary = Rules.RULES[kind]
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if amount(rule.item) >= target:
				return true
			var cell := spawn + Vector2i(x, y)
			if absi(x) + absi(y) > radius or sim.world.resource_at(cell) != kind:
				continue
			var available: int = sim.resource_left(cell, kind)
			if available <= 0 or sim.world.find_path(spawn, cell, {}, 1000).is_empty() or not stand_near(cell):
				continue
			if kind == "wood":
				if not cut(cell):
					return false
			elif rule.tool == "pickaxe":
				var drop := break_rock(cell, kind)
				if drop.is_empty() or not expect("pickup", [drop], "picked_up:%d" % available):
					return false
			else:
				var uses := Pack.remaining_durability(player.bag[player.equipped])
				if not expect("gather", [cell], "harvested:%s:%d" % [rule.item, available]):
					return false
				if not check(Pack.remaining_durability(player.bag[player.equipped]) == uses - int(rule.tool == "shovel"),
						"clay wears the shovel once, hand gathering leaves held tools intact"):
					return false
	return check(amount(rule.item) >= target, "collect starter %s" % kind)

func break_rock(cell: Vector2i, kind: String, reload_path := "") -> String:
	var key := Sim.cell_key(cell)
	var item: String = Rules.RULES[kind].item
	var deposit_amount: int = sim.resource_left(cell, kind)
	var pocket_amount := amount(item)
	var uses := Pack.remaining_durability(player.bag[player.equipped])
	rest_if_needed()
	sim.clock += 0.6
	var first: String = sim.command(PEER, "mine", [cell])
	if not check(first in ["rock_hit:3", "rock_hit:4"], "the deposit takes four or five pickaxe strikes, got " + first):
		return ""
	var remaining := first.get_slice(":", 1).to_int()
	if not check(sim.resource_left(cell, kind) == deposit_amount and amount(item) == pocket_amount,
			"a hit damages the deposit without yielding items"):
		return ""
	if not reload_path.is_empty():
		if not check(sim.save() == OK, "save a partially cracked deposit"):
			return ""
		sim = Sim.new()
		if not check(sim.open(0, reload_path).is_empty(), "reload the partially cracked deposit"):
			return ""
		owner = sim.login(PEER, "resource-smoke-profile", "Resource Test")
		player = sim.data.players[owner]
		if not check(int(sim.data.deposits[key].mine_hits_left) == remaining
				and Pack.remaining_durability(player.bag[player.equipped]) == uses - 1,
				"the saved stone and pickaxe retain their remaining blows after login"):
			return ""
	for left in range(remaining - 1, 0, -1):
		if not expect("mine", [cell], "rock_hit:%d" % left):
			return ""
	if not expect("mine", [cell], "rock_broken:%s:%d" % [item, deposit_amount]):
		return ""
	if not check(sim.resource_left(cell, kind) == 0 and amount(item) == pocket_amount,
			"a broken vein is depleted and its yield stays outside the bag") or not expect("mine", [cell], "depleted"):
		return ""
	for id: String in sim.data.drops:
		var drop: Dictionary = sim.data.drops[id]
		if drop.item == item and Sim.position(drop) == Vector2(cell):
			return id
	check(false, "the broken deposit drops a pickable pile")
	return ""

func cut(cell: Vector2i) -> bool:
	if not check(stand_near(cell), "reach the tree"):
		return false
	var strikes := 4 + posmod(hash(cell), 2)
	var logs: int = sim.resource_left(cell, "wood")
	for left in range(strikes - 1, 0, -1):
		if not expect("gather", [cell], "chopped:%d" % left):
			return false
	if not expect("gather", [cell], "tree_felled:%d" % logs):
		return false
	for id in sim.data.drops:
		var drop: Dictionary = sim.data.drops[id]
		if drop.item == "log" and Sim.position(drop) == Vector2(cell):
			return expect("pickup", [id], "picked_up:%d" % logs)
	return check(false, "the tree dropped logs")

func supply_and_build(kind: String) -> bool:
	supply(Economy.BUILDINGS[kind].cost())
	return build(kind)

func supply(cost: Dictionary) -> void:
	for item in cost:
		var missing := int(cost[item]) - amount(item)
		if missing > 0:
			Pack.add(player.bag, item, missing)

func build(kind: String, cell := NONE) -> bool:
	if cell == NONE:
		cell = find_site(kind)
	else:
		move_to(cell + Economy.BUILDINGS[kind].entrance)
	if not check(cell != NONE, "find an accessible building tile for " + kind):
		return false
	var materials := Pack.summary(player.bag)
	var cost: Dictionary = Economy.BUILDINGS[kind].cost()
	if not expect("build", [kind, cell], "placed"):
		return false
	var id: String = sim.footprint[cell]
	var building: Dictionary = sim.data.buildings[id]
	var paid: Dictionary = building.paid
	for item in cost:
		if not check(amount(item) == int(materials[item]) - int(cost[item]) and int(paid.get(item, 0)) == int(cost[item]),
				"record the one-time contribution of " + item + " for " + kind):
			return false
	if kind == "settlement_center" and not check(not sim.data.settlements.has(sim.settlement_owner(owner)), "center unlocks the settlement on completion"):
		return false
	return finish(id)

func find_site(kind: String, expected := "") -> Vector2i:
	var definition: Resource = Economy.BUILDINGS[kind]
	var center := Vector2i(Sim.position(sim.data.settlements[sim.settlement_owner(owner)])) if sim.data.settlements.has(sim.settlement_owner(owner)) else spawn
	var status: Dictionary = sim.building_counts(sim.settlement_owner(owner))
	var frame := {"players": {owner: player}, "settlement_owner": sim.settlement_owner(owner), "npcs": sim.data.npcs, "buildings": sim.data.buildings,
		"own_settlement": sim.data.settlements.get(sim.settlement_owner(owner), {}), "known_settlements": sim.data.settlements,
		"completed": status.completed, "build_counts": status.counts, "available_materials": Pack.summary(player.bag)}
	for distance in range(1, 9):
		for x in range(-distance, distance + 1):
			for y in range(-distance, distance + 1):
				if absi(x) + absi(y) != distance:
					continue
				var cell := center + Vector2i(x, y)
				var entrance: Vector2i = cell + definition.entrance
				if not sim.can_move(Vector2(entrance)) or sim.world.find_path(spawn, entrance, sim.footprint, 550).is_empty():
					continue
				move_to(entrance)
				if Placement.preview(sim.world, frame, owner, kind, cell, Callable(sim, "resource_left")) == expected:
					return cell
	return NONE

func finish(id: String) -> bool:
	var building: Dictionary = sim.data.buildings[id]
	move_to(sim.entrance_of(building))
	if not expect("work", [id], "working"):
		return false
	var work_limit := ceili(float(Economy.BUILDINGS[building.type].build_seconds) / 0.5) + 4
	for _step in range(work_limit):
		if float(building.progress) >= 100.0:
			return true
		sim.advance(0.5)
	return check(false, "complete " + str(building.type))

func find_owned(kind: String) -> String:
	for id in sim.by_owner.get(sim.settlement_owner(owner), []):
		if sim.data.buildings[id].type == kind:
			return id
	return ""

func craft_until(item: String, target: int) -> bool:
	var recipe := [item]
	var kind := Pack.recipe_station(item)
	if not kind.is_empty():
		recipe.append(find_owned(kind))
	while amount(item) < target:
		if not expect("craft", recipe, "crafted:" + item):
			return false
	return true

func equip(item: String) -> bool:
	for index in range(Pack.HOTBAR_COUNT):
		if player.bag[index].get("item") == item:
			return expect("equip", [index], "") and check(sim.equipped_item(player) == item, "equip " + item)
	return check(false, "tool in hotbar " + item)

func stand_near(cell: Vector2i) -> bool:
	for direction in World.DIRECTIONS:
		if sim.can_move(Vector2(cell + direction)):
			move_to(cell + direction)
			return true
	return false

func move_to(cell: Vector2i) -> void:
	player.x = cell.x
	player.y = cell.y

func amount(item: String) -> int:
	return int(Pack.summary(player.bag).get(item, 0))

func expect(action: String, arguments: Array, expected: String) -> bool:
	if expected.get_slice(":", 0) in ["chopped", "tree_felled", "rock_hit", "rock_broken"]:
		rest_if_needed()
	sim.clock += 0.6
	var actual: String = sim.command(PEER, action, arguments)
	return check(actual == expected, "%s expected %s, got %s" % [action, expected, actual])

func rest_if_needed() -> void:
	if float(player.stamina) < Sim.HARVEST_STRIKE_STAMINA:
		sim.advance(1.2)

func check(condition: bool, description: String) -> bool:
	if not condition and not failed:
		failed = true
		printerr("RESOURCE_SMOKE_FAILED " + description)
		quit(1)
	return condition
