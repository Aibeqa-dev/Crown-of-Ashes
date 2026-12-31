extends "res://tests/checks_strict.gd"

const Main = preload("res://Game3D.tscn")
const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Village = preload("res://scripts/lost_village.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Rules = preload("res://scripts/resource_rules.gd")
const ResidentFixture = preload("res://tests/resident_fixture.gd")
const NONE := Vector2i(1000000, 1000000)
const IRON_GEAR := ["iron_shovel", "iron_sword", "iron_knife", "iron_shield"]

var client: Node
var sim: RefCounted
var player: Dictionary
var owner: String
var spawn: Vector2i
var last_feedback := ""

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--local"):
		_check(false, "run with -- --local and an unused --port")
		return
	var main := Main.instantiate()
	root.add_child(main)
	client = main.get_node("Client")
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client.links._enter_lobby_world(), CONNECT_ONE_SHOT)
	if not await wait_for(func() -> bool: return not client.frame.is_empty(), "fresh local game"):
		return
	if not _check(client.panel == "clan" and client.clan_view.visible and client.clan_view.join_buttons.size() == 4,
			"a new settlement is offered four clans"):
		return
	client.clan_view.close_requested.emit()
	if not _check(client.panel.is_empty() and not client.clan_view.visible, "the clan choice can wait"):
		return
	sim = client.session.simulation
	client.session.feedback.connect(func(code: String) -> void: last_feedback = code)
	owner = client.own_id
	player = sim.data.players[owner]
	spawn = Vector2i(player.spawn_x, player.spawn_y)
	if not _check(Pack.material_count(player.bag) == 0 and sim.data.settlements.is_empty() and only_old_village(),
			"start without materials or a settlement of our own"):
		return
	if not await check_3d_camera():
		return
	if not await place_first_center():
		return
	if not await advance_village():
		return
	print("SETTLEMENT_UI_OK world controls, GUI payment and overlap, hand work, carpenter, smith, builder route and repair")
	player = {}
	sim = null
	client._quit_client()

## A new world can already contain the unclaimed buildings of the lost village.
func only_old_village() -> bool:
	var old: Dictionary = Village.record(sim).get("buildings", {})
	if old.size() != sim.data.buildings.size():
		return false
	for id: String in old.values():
		var building: Dictionary = sim.data.buildings.get(id, {})
		if not building.get("old", false) or building.owner != "":
			return false
	return true

func check_3d_camera() -> bool:
	var camera: Camera3D = client.view.camera
	if not _check(client.view is Node3D and camera.is_current() and camera.projection == Camera3D.PROJECTION_ORTHOGONAL,
			"the main world opens with an orthographic 3D camera"):
		return false
	var initial_zoom := camera.size
	var wheel := InputEventMouseButton.new()
	wheel.position = root.get_visible_rect().get_center()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel, true)
	if not await wait_for(func() -> bool: return camera.size < initial_zoom - 0.1, "the wheel zooms the 3D camera"):
		return false
	key(KEY_R)
	if not _check(is_equal_approx(camera.size, initial_zoom), "R resets the 3D camera zoom"):
		return false
	var initial_position := Sim.position(player)
	var arrow := InputEventKey.new()
	arrow.physical_keycode = KEY_RIGHT
	arrow.keycode = KEY_RIGHT
	arrow.pressed = true
	Input.parse_input_event(arrow)
	Input.flush_buffered_events()
	await create_timer(0.45).timeout
	var release := arrow.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	var moved := Sim.position(player) - initial_position
	var direction: Vector2 = client.view.screen_direction_to_map(Vector2.RIGHT)
	await create_timer(0.12).timeout
	await stand(spawn)
	return _check(moved.dot(direction) > 0.35, "right arrow moves across the 3D screen (%s)" % moved)

func place_first_center() -> bool:
	var kind := "settlement_center"
	# A rock lies by the start.
	var center := spawn + Vector2i(5, 1)
	var rows: Dictionary = client.hud.build_rows
	if not _check(rows[kind].visible and rows.campfire.visible and rows.shelter.visible
			and not rows.house.visible and not rows.player_house.visible and not rows.carpenter.visible,
			"the initial catalogue shows the center and starter structures"):
		return false
	if not _check(action("build", ["player_house", center]) == "found_first", "the server locks the player house until the center is complete"):
		return false
	await stand(center + Economy.BUILDINGS[kind].entrance)
	key(KEY_O)
	if not await wait_for(func() -> bool: return client.panel == "settlement" and client.hud.founding_cost.is_visible_in_tree(),
			"the settlement panel shows the center's price before placement"):
		return false
	for quantity in [10, 8, 4, 6]:
		if not _check(client.hud.founding_cost.text.contains("0 / %d" % quantity), "the settlement price shows the required count %d" % quantity):
			return false
	Pack.add(player.bag, "log", 2)
	if not await wait_for(func() -> bool: return client.hud.founding_cost.text.contains("2 / 10"), "the visible center price updates from inventory"):
		return false
	Pack.remove(player.bag, "log", 2)
	if not await wait_for(func() -> bool: return client.hud.founding_cost.text.contains("0 / 10"), "the center price reflects the spent logs"):
		return false
	if not await blueprint(kind):
		return false
	await pointer(middle(kind, center))
	if not await wait_for(func() -> bool:
		return (client.build_cell() == center and client.placement_code(center) == "cost"
			and client.hud.preview_cost.text.contains("0 / 10")),
			"placement displays missing material as have / need"):
		return false
	await click(world_pixel(middle(kind, center)))
	if not _check(only_old_village() and not sim.footprint.has(center), "unaffordable world click does not place a site"):
		return false
	key(KEY_ESCAPE)
	if not collect("branch", 3) or not collect("loose_stone", 7) or action("craft", ["axe"]) != "crafted:axe" or not equip("axe"):
		return _check(false, "craft starter axe from world sources")
	if not await fund(kind):
		return false
	await stand(center + Economy.BUILDINGS[kind].entrance)
	if not await blueprint(kind) or not await confirm_site(kind, center):
		return false
	var id: String = sim.footprint[center]
	await frame_sync()
	if not _check(not rows[kind].visible and not rows.house.visible and not rows.player_house.visible,
			"a placed center keeps both houses locked until completion"):
		return false
	var marker: Label3D = client.view._entities["buildings:" + id].state_label
	if not _check(client.hud.interaction_hint.contains("0%") and marker.text == "0%", "the 3D site and HUD show starting progress"):
		return false
	if not await work_gui(id):
		return false
	if not _check(float(sim.data.buildings[id].progress) < 100.0 and not sim.data.settlements.has(sim.settlement_owner(owner)), "unfinished center stays locked"):
		return false
	if not _check(sim.save() == OK, "save partly completed center"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(0, sim.save_path).is_empty(), "reload saved site"):
		return false
	var partial: Dictionary = restored.data.buildings[id]
	var price: Dictionary = Economy.BUILDINGS[kind].cost()
	for item in price:
		if not _check(int(partial.paid.get(item, -1)) == int(price[item]), "paid amount for " + str(item) + " survives reload"):
			return false
	if not _check(float(partial.progress) > 0 and float(partial.progress) < 100.0
			and restored.footprint.has(center + Vector2i.ONE), "progress and full footprint survive reload"):
		return false
	if not await finish(id):
		return false
	await frame_sync()
	return _check(rows.house.visible and rows.player_house.visible and rows.warehouse.visible and rows.wood_fence.visible
		and rows.campfire.visible and rows.shelter.visible and not rows.carpenter.visible,
		"the completed center opens both houses, the warehouse and the fence while leaving later workshops locked")

func advance_village() -> bool:
	if not await fund("house") or not await construct("house", spawn + Vector2i(0, -3)):
		return false
	await stand(spawn + Vector2i(0, -1))
	if not await blueprint("warehouse"):
		return false
	await pointer(middle("warehouse", spawn + Vector2i(0, -3)))
	if not _check(client.placement_code(spawn + Vector2i(0, -3)) == "overlap_building", "overlap reason at the resident house"):
		return false
	var count: int = sim.data.buildings.size()
	await click(world_pixel(middle("warehouse", spawn + Vector2i(0, -3))))
	if not _check(sim.data.buildings.size() == count, "overlap click does not create a second building"):
		return false
	key(KEY_ESCAPE)
	if not equip("axe") or not collect("wood", 4) or not await craft_until("wood", 11) or not await craft_gui("pickaxe"):
		return false
	if not equip("pickaxe") or not await mine_with_interact():
		return false
	if not await fund("builder_hut") or not await construct("builder_hut"):
		return false
	await frame_sync()
	if not _check(client.hud.build_rows.carpenter.visible and not client.hud.build_rows.smith.visible,
			"housing and the builder unlock the carpenter before the smith"):
		return false
	if not await fund("carpenter") or not await construct("carpenter"):
		return false
	await frame_sync()
	if not _check(client.hud.build_rows.smith.visible, "the completed carpenter opens the smith"):
		return false
	var carpenter := owned_building("carpenter")
	await stand(Placement.entrance_of(carpenter))
	if not equip("axe") or not collect("wood", 2):
		return false
	await stand(Placement.entrance_of(carpenter))
	if not await craft_until("plank", 8):
		return false
	if not equip("pickaxe") or not collect("stone", 2) or not equip("axe") or not collect("wood", 2) or not await craft_until("wood", 5):
		return false
	if not await craft_gui("shovel") or not equip("shovel") or not collect("clay", 8, 45):
		return false
	if not equip("axe") or not collect("wood", 2) or not await craft_until("wood", 8):
		return false
	await stand(spawn + Vector2i(0, 2))
	if not _check(ResidentFixture.arriving(sim, sim.settlement_owner(owner), "Вера") == "rescued", "accept a rescued resident before the smith"):
		return false
	var resident_id: String = sim.data.npcs.keys()[0]
	if not _check(action("job", [resident_id, "builder"]) == "job_assigned", "assign a builder after its hut"):
		return false
	if not await fund("smith"):
		return false
	var forge_site := find_site("smith")
	if not _check(forge_site != NONE, "forge has a free footprint and reachable entrance"):
		return false
	await stand(forge_site + Economy.BUILDINGS.smith.entrance)
	if not await blueprint("smith") or not await confirm_site("smith", forge_site):
		return false
	var forge_id: String = sim.footprint[forge_site]
	if not await wait_for(func() -> bool: return float(sim.data.buildings[forge_id].progress) > 0,
			"builder starts work at smith entrance", 20.0):
		return false
	if not _check(Sim.position(sim.data.npcs[resident_id]).distance_to(Vector2(Placement.entrance_of(sim.data.buildings[forge_id]))) < 0.25,
			"resident navigated to the exact entrance"):
		return false
	if not await finish(forge_id):
		return false
	if not equip("pickaxe") or not collect("iron_ore", 2, 58):
		return false
	await stand(Placement.entrance_of(sim.data.buildings[forge_id]))
	if not await craft_gui("iron_ingot") or not await craft_gui("nails") or not _check(amount("nails") == 2, "forge recipes from the crafting interface"):
		return false
	for item in IRON_GEAR:
		var recipe: Dictionary = Pack.RECIPES[item]
		for ingredient in recipe:
			Pack.add(player.bag, ingredient, maxi(0, int(recipe[ingredient]) - amount(ingredient)))
		var before := Pack.summary(player.bag)
		if not _check(action("craft", [item]) == "station_required", "the forge is required for " + item):
			return false
		if not await craft_gui(item):
			return false
		for ingredient in recipe:
			if not _check(before[ingredient] - amount(ingredient) == recipe[ingredient], "charge the exact recipe for " + item):
				return false
	if not equip("iron_shovel") or not _check(client.interaction._resource_tool_ready("clay", "iron_shovel"), "the client accepts an iron shovel for clay"):
		return false
	if not collect("clay", amount("clay") + 1, 40):
		return false
	print("SMITH_UI_OK crafted all four recipes and gathered clay with an iron shovel")
	var house := owned_building("house")
	var durability := float(Economy.BUILDINGS.house.hit_points)
	# The builder pays from the common storehouse, never the hero's backpack.
	var cost: Dictionary = Economy.BUILDINGS.warehouse.cost()
	for item in cost:
		Pack.add(player.bag, item, maxi(0, int(cost[item]) - amount(item)))
	var site := find_site("warehouse")
	if not _check(site != NONE, "room for the repair supplies"):
		return false
	var warehouse_id: String = sim.place_building(house.owner, "warehouse", site, cost)
	var warehouse: Dictionary = sim.data.buildings[warehouse_id]
	warehouse.progress = 100.0
	house.hp = durability - 18.0
	warehouse.stock = Sim.RepairCost.full_price(house)
	if not _check(not warehouse.stock.is_empty(), "a damaged house needs repair materials"):
		return false
	if not await wait_for(func() -> bool: return float(house.hp) >= durability, "builder repairs the house", 20.0):
		return false
	return _check(warehouse.stock.values().all(func(n: int) -> bool: return n == 0), "builder used the exact repair price")

func fund(kind: String) -> bool:
	var price: Dictionary = Economy.BUILDINGS[kind].cost()
	var logs := int(price.get("log", 0))
	var timber := maxi(0, int(price.get("wood", 0)) - amount("wood"))
	var ropes := maxi(0, int(price.get("rope", 0)) - amount("rope"))
	if not equip("axe") or not collect("wood", logs + ceili(timber / 4.0), 24):
		return false
	if not await craft_until("wood", int(price.get("wood", 0))):
		return false
	if not collect("fiber", ropes * 2, 24) or not await craft_until("rope", int(price.get("rope", 0))):
		return false
	if not collect("reed", int(price.get("reed", 0)), 24):
		return false
	if int(price.get("stone", 0)) > amount("stone"):
		if not equip("pickaxe") or not collect("stone", price.stone, 30):
			return false
	return true

func collect(kind: String, target: int, radius := 15) -> bool:
	var rule: Dictionary = Rules.RULES[kind]
	# Move the QA author directly to a reachable working tile. Resource receipts still go through the server.
	for distance in range(1, radius + 1):
		for y in range(-distance, distance + 1):
			var x := distance - absi(y)
			for side in [-1, 1]:
				if amount(rule.item) >= target:
					return true
				var cell := spawn + Vector2i(x * side, y)
				if sim.world.resource_at(cell) != kind or sim.resource_left(cell, kind) <= 0:
					continue
				var working := reachable_side(cell)
				if working == NONE:
					continue
				move_to(working)
				if kind == "wood":
					if not cut(cell):
						return false
				elif rule.tool == "pickaxe":
					if not mine(cell, rule.item):
						return false
				else:
					var result := action("gather", [cell])
					if not _check(result.begins_with("harvested:"), "harvest %s (%s)" % [kind, result]):
						return false
	return _check(amount(rule.item) >= target, "enough accessible " + kind)

## Long building runs can exhaust either starter tool. Keep the stone budgeted for construction.
func replace_tool(item: String) -> bool:
	if not _check(player.bag[player.equipped].is_empty(), "the worn %s breaks after its last strike" % item):
		return false
	var here := Vector2i(Sim.position(player))
	if item == "axe" and not collect("branch", Pack.RECIPES.axe.branch, 35):
		return false
	if not collect("loose_stone", amount("stone") + Pack.RECIPES[item].stone, 35):
		return false
	if not _check(action("craft", [item]) == "crafted:" + item, "craft a replacement " + item) or not equip(item):
		return false
	move_to(here)
	return true

func cut(cell: Vector2i) -> bool:
	for _hit in range(5):
		var last_use := Pack.remaining_durability(player.bag[player.equipped]) == 1
		var result := action("gather", [cell])
		if last_use and not replace_tool("axe"):
			return false
		if result.begins_with("tree_felled:"):
			for id in sim.data.drops:
				var drop: Dictionary = sim.data.drops[id]
				if drop.item == "log" and Sim.position(drop) == Vector2(cell):
					return _check(action("pickup", [id]).begins_with("picked_up:"), "pick up actual logs")
		if not result.begins_with("chopped:"):
			return _check(false, "chop at reachable tree (%s)" % result)
	return _check(false, "tree falls within five hits")

func mine(cell: Vector2i, item: String) -> bool:
	for hit in range(5):
		var last_use := Pack.remaining_durability(player.bag[player.equipped]) == 1
		var result := action("mine", [cell])
		if last_use and not replace_tool("pickaxe"):
			return false
		if result.begins_with("rock_broken:"):
			for id: String in sim.data.drops:
				var drop: Dictionary = sim.data.drops[id]
				if drop.item == item and Sim.position(drop) == Vector2(cell):
					return _check(hit >= 3 and action("pickup", [id]).begins_with("picked_up:"), "pick up stone after four or five hits")
			return _check(false, "find the stones from the broken vein")
		if not _check(result.begins_with("rock_hit:"), "hit a reachable deposit (%s)" % result):
			return false
	return _check(false, "deposit breaks within five hits")

func mine_with_interact() -> bool:
	for y in range(-10, 11):
		for x in range(-10, 11):
			var cell := spawn + Vector2i(x, y)
			if sim.world.resource_at(cell) != "stone" or sim.resource_left(cell, "stone") <= 0:
				continue
			var working := reachable_side(cell)
			if working == NONE:
				continue
			await stand(working)
			if not await wait_for(func() -> bool:
					var actor: Node3D = client.view._entities["players:" + owner].node
					return Vector2(actor.position.x, actor.position.z).distance_to(Vector2(working)) < 0.001 \
						and client.view._camera_center.distance_to(Vector2(working)) < 0.001,
					"camera reaches the mining position"):
				return false
			await pointer(cell, Vector2(0, -12))
			var target: Dictionary = client.interaction._interaction_target()
			if target.get("cell") != cell:
				continue
			rest_if_needed()
			last_feedback = ""
			key(KEY_E)
			if not await wait_for(func() -> bool: return last_feedback.begins_with("rock_hit:"), "E strikes the pointed stone deposit"):
				return false
			await frame_sync()
			var hits: int = last_feedback.get_slice(":", 1).to_int()
			if not _check(client.hud.interaction_hint.contains(str(hits)), "the resource prompt updates the remaining hits"):
				return false
			for _hit in hits:
				rest_if_needed()
				sim.clock += 0.55
				key(KEY_E)
				await frame_sync()
			if not _check(last_feedback.begins_with("rock_broken:stone:"), "the last strike breaks the stone (%s)" % last_feedback):
				return false
			var before := amount("stone")
			sim.clock += 0.21
			key(KEY_E)
			await frame_sync()
			return _check(amount("stone") > before and client.hud.stone.text.ends_with(str(amount("stone"))),
				"E picks up the mined stone and updates the HUD")
	return _check(false, "find a reachable stone deposit for keyboard mining")

func reachable_side(cell: Vector2i) -> Vector2i:
	for offset in World.DIRECTIONS:
		var working: Vector2i = cell + offset
		if not sim.can_move(Vector2(working)) or sim.footprint.has(working):
			continue
		var entry := spawn + Vector2i(0, 2)
		if working == entry or not sim.world.find_path(entry, working, sim.footprint, 1800).is_empty():
			return working
	return NONE

func equip(item: String) -> bool:
	for index in range(player.bag.size()):
		if player.bag[index].get("item") != item:
			continue
		var slot := index
		if index >= Pack.HOTBAR_COUNT:
			slot = Pack.HOTBAR_COUNT - 1
			action("slot_move", [index, slot])
		action("equip", [slot])
		return _check(sim.equipped_item(player) == item, "equip " + item)
	return _check(false, "find " + item)

func craft_until(item: String, target: int) -> bool:
	while amount(item) < target:
		if not await craft_gui(item):
			return false
	return true

func craft_gui(item: String) -> bool:
	await frame_sync()
	var choices := Pack.recipe_stations(item)
	if choices.is_empty():
		key(KEY_I)
		await process_frame
		var forge_card: Control = client.inventory_view.recipe_cards.iron_ingot
		if not _check(not forge_card.visible, "workshop recipes stay hidden in the general inventory"):
			return false
		await press_button(client.inventory_view.crafting_tab)
	else:
		var station := ""
		for id: String in client.frame.get("craft_stations", {}):
			if client.frame.craft_stations[id].type in choices:
				station = id
				break
		if not _check(not station.is_empty(), "the completed workshop is in reach"):
			return false
		client._open_building_use(station)
		for index in client.hud.interaction_keys.size():
			if client.hud.interaction_keys[index][1] == "recipes":
				await press_button(client.hud.interaction_actions.get_child(index))
				break
		if not _check(client.inventory_view.station_id == station and not client.inventory_view.recipe_cards.wood.visible,
				"opening a workshop shows its recipes without hand crafting"):
			return false
	var button: Button = client.inventory_view.recipe_buttons[item]
	if not _check(client.panel == "inventory" and button.is_visible_in_tree() and not button.disabled, "available recipe " + item):
		return false
	var prior := amount(item)
	sim.clock += 0.26
	last_feedback = ""
	await press_button(button)
	if not _check(amount(item) > prior, "GUI crafts %s (%s)" % [item, last_feedback]):
		return false
	key(KEY_I)
	return true

func construct(kind: String, given := NONE) -> bool:
	var anchor := given if given != NONE else find_site(kind)
	if not _check(anchor != NONE, "free site for " + kind):
		return false
	await stand(anchor + Economy.BUILDINGS[kind].entrance)
	if not await blueprint(kind) or not await confirm_site(kind, anchor):
		return false
	var id: String = sim.footprint[anchor]
	if not await work_gui(id):
		return false
	return await finish(id)

func work_gui(id: String) -> bool:
	# The view may still be settling after the hero has walked up, so the pointer has to take hold of the site again.
	var site: Dictionary = sim.data.buildings[id]
	await pointer(middle(site.type, Vector2i(int(site.x), int(site.y))))
	last_feedback = ""
	key(KEY_E)
	return await wait_for(func() -> bool: return float(sim.data.buildings[id].progress) > 0,
		"manual work starts at %s entrance (%s)" % [sim.data.buildings[id].type, last_feedback])

func finish(id: String) -> bool:
	return await wait_for(func() -> bool: return float(sim.data.buildings[id].progress) >= 100.0,
		"complete " + str(sim.data.buildings[id].type), 25.0)

func find_site(kind: String) -> Vector2i:
	var possible: Array[Vector2i] = []
	for y in range(-7, 8):
		for x in range(-7, 8):
			possible.append(spawn + Vector2i(x, y))
	possible.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(spawn) < b.distance_squared_to(spawn))
	var old := Sim.position(player)
	for cell in possible:
		var entry := cell + Vector2i(Economy.BUILDINGS[kind].entrance)
		if not sim.can_move(Vector2(entry)) or sim.footprint.has(entry):
			continue
		move_to(entry)
		sim.refresh_spatial()
		if Placement.preview(sim.world, sim.snapshot(owner), owner, kind, cell).is_empty():
			move_to(Vector2i(old))
			return cell
	move_to(Vector2i(old))
	return NONE

func blueprint(kind: String) -> bool:
	if client.panel != "build":
		key(KEY_B)
		await process_frame
	if not _check(client.panel == "build", "B opens construction catalog"):
		return false
	if client.hud.build_control(kind) != client.hud.build_buttons[kind]:
		await press_button(client.hud.build_control(kind))
	await press_button(client.hud.build_buttons[kind])
	return _check(client.selected_build == kind, "pick catalog blueprint " + kind)

func confirm_site(kind: String, anchor: Vector2i) -> bool:
	await pointer(middle(kind, anchor))
	var reason: String = client.placement_code(anchor)
	if not _check(reason.is_empty() and client.hud.preview_info.visible and client.build_cell() == anchor,
			"valid visible ghost for %s (%s at %s)" % [kind, reason, client.build_cell()]):
		return false
	var before := Pack.summary(player.bag)
	await click(world_pixel(middle(kind, anchor)))
	if not _check(sim.footprint.has(anchor), "normal LMB creates " + kind):
		return false
	var after := Pack.summary(player.bag)
	var price: Dictionary = Economy.BUILDINGS[kind].cost()
	for item in price:
		if not _check(int(before[item]) - int(after[item]) == int(price[item]), "one debit for " + item):
			return false
	var id: String = sim.footprint[anchor]
	return await wait_for(func() -> bool: return client.frame.buildings.has(id), "new site replicated to the UI")

## Consecutive test strikes skip real frames. Give the hero a normal rest when needed.
func rest_if_needed() -> void:
	if float(player.stamina) < Sim.HARVEST_STRIKE_STAMINA:
		sim.advance(1.2)

func action(name: String, args: Array) -> String:
	if name in ["gather", "mine"]:
		rest_if_needed()
	sim.clock += 0.7
	return sim.command(1, name, args)

func amount(item: String) -> int:
	var total := 0
	for slot in player.bag:
		if slot.get("item") == item:
			total += int(slot.qty)
	return total

func owned_building(kind: String) -> Dictionary:
	for id in sim.by_owner.get(sim.settlement_owner(owner), []):
		var record: Dictionary = sim.data.buildings[id]
		if record.type == kind:
			return record
	return {}

func move_to(position: Vector2i) -> void:
	player.x = position.x
	player.y = position.y

func stand(position: Vector2i) -> void:
	move_to(position)
	await frame_sync()
	client.view.snap_focus(Vector2(position))
	await process_frame

func frame_sync() -> void:
	# The host queues its snapshot for the next physics tick. Deliver it before the newer test frame.
	if not client.session._host_frame.is_empty():
		client.session._show_host_frame()
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(owner).duplicate(true))
	await process_frame

func world_pixel(cell: Vector2i) -> Vector2:
	return client.view.camera.unproject_position(client.view._ground(Vector2(cell)))

## The pointer holds a building by its middle.
func middle(kind: String, anchor: Vector2i) -> Vector2i:
	return anchor + (Economy.BUILDINGS[kind].footprint - Vector2i.ONE) / 2

func pointer(cell: Vector2i, offset := Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = world_pixel(cell) + offset
	event.global_position = event.position
	root.push_input(event, true)
	await physics_frame
	await process_frame

func press_button(button: BaseButton) -> void:
	var parent := button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			break
		parent = parent.get_parent()
	await process_frame
	await click(button.get_global_rect().get_center())

func click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	for state in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = state
		root.push_input(event, true)
	await process_frame

func key(code: Key) -> void:
	for state in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = state
		root.push_input(event, true)

func wait_for(condition: Callable, description: String, limit := 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + roundi(limit * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)
