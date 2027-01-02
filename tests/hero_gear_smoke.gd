extends "res://tests/checks.gd"
## Armour, amulets and rings: rules on the server, recipes, death, saves, the model and the equipment page.

const Sim = preload("res://scripts/simulation.gd")
const Saves = preload("res://scripts/save_system.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Icons = preload("res://art/item_icons.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const KEY := "acacacacacacacacacacacacacacacacacacacacacacacac"
const FRIEND := "bdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbd"
const WINTER_NIGHT := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS + 420.0
const IRON := {"head": "iron_helmet", "shoulders": "iron_pauldrons", "chest": "iron_armor", "hands": "iron_gloves", "legs": "iron_greaves", "feet": "iron_boots"}

var paths: Array[String] = []

func _run() -> void:
	check_catalog()
	check_wearing()
	check_numbers()
	check_crafting()
	check_death_and_saves()
	check_model()
	for language: String in ["ru", "en"]:
		await check_page(language)
	for path in paths:
		for suffix in ["", ".bak", ".tmp"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("HERO_GEAR_OK slots, rings, numbers, recipes, death, saves, models and the equipment page")
	quit(0)

func check_catalog() -> void:
	for item: String in Gear.ITEMS:
		_check(item in Items.TYPES and Pack.RECIPES.has(item) and not Pack.recipe_stations(item).is_empty(), item + " is made in a workshop")
		_check(Inventory.ITEM_NAMES.has(item) and Icons.texture(item) != null, item + " has a name and an icon")
		_check(not Gear.lines(item, "ru").is_empty() and not Gear.lines(item, "en").is_empty(), item + " tells what it gives")
		_check(ResourceLoader.exists("res://art/ash/loot/%s.glb" % item), item + " can lie on the ground")
	_check(Gear.valid(IRON) and not Gear.valid({"head": "iron_boots"}) and not Gear.valid({"tail": "iron_boots"}) and not Gear.valid([]), "only fitting things are valid")
	_check(Gear.cleaned({"ring_left": "might_ring", "ring_right": "might_ring", "feet": 4}) == {"ring_left": "might_ring"}, "a repaired hero has no second copy")

func check_wearing() -> void:
	var world := found()
	var sim: Sim = world.sim
	var player: Dictionary = world.player
	give(player, ["iron_helmet", "leather_helmet", "might_ring", "swift_ring", "might_ring"])
	_check(order(sim, "wear", [8]) == "gear_on" and player.gear == {"head": "iron_helmet"} and player.bag[8].is_empty(), "a helmet leaves the bag for the head")
	_check(order(sim, "wear", [9]) == "gear_on" and player.gear.head == "leather_helmet" and count(player, "iron_helmet") == 1, "another helmet takes its place")
	_check(order(sim, "wear", [10, "feet"]) == "wrong_gear_slot" and count(player, "might_ring") == 2, "a ring does not go on a foot")
	_check(order(sim, "wear", [10]) == "gear_on" and player.gear.ring_left == "might_ring", "the first ring")
	_check(order(sim, "wear", [11]) == "gear_on" and player.gear.ring_right == "swift_ring", "the second ring takes the free hand")
	_check(order(sim, "wear", [12]) == "already_worn" and count(player, "might_ring") == 1, "two equal rings do not add up")
	for bad: Array in [[8, "tail"], [-1, "head"], [8, 3], ["x", "head"], [8, "head", 1]]:
		_check(order(sim, "wear", bad) in ["denied", "invalid_slot"], "reject %s" % [bad])
	_check(order(sim, "unwear", ["tail"]) == "denied" and order(sim, "unwear", ["feet"]) == "nothing_worn", "reject empty and unknown slots")
	_check(player.gear.size() == 3, "bad commands change nothing")
	for slot in Pack.SLOT_COUNT:
		if player.bag[slot].is_empty():
			player.bag[slot] = {"item": "stone", "qty": Pack.STACK_LIMIT}
	_check(order(sim, "unwear", ["head"]) == "bag_full" and player.gear.head == "leather_helmet", "nothing is lost with a full bag")
	player.bag[20] = {}
	_check(order(sim, "unwear", ["head"]) == "gear_off" and not player.gear.has("head") and count(player, "leather_helmet") == 1, "take the helmet off")
	var friend: String = sim.login(2, FRIEND, "Ярослав")
	sim.data.players[friend].merge({"x": player.x, "y": player.y}, true)
	sim.refresh_spatial()
	_check(sim.snapshot(friend).players[world.id].gear == player.gear, "a friend nearby gets the outfit")

func check_numbers() -> void:
	var world := found()
	var sim: Sim = world.sim
	var player: Dictionary = world.player
	var bare_damage := sim.strike_damage(player, 100.0)
	var bare_pace := sim._pace_share(player)
	dress(sim, player, IRON)
	_check(is_equal_approx(Gear.exposure(player), 0.60), "the iron set stops 40 percent")
	_check(player.max_health == 135.0 and player.health == 100.0, "armour raises the limit and does not heal")
	player.health = 135.0
	order(sim, "unwear", ["chest"])
	_check(player.max_health == 120.0 and player.health == 120.0, "without the armour the extra health is gone")
	order(sim, "wear", [slot_of(player, "iron_armor")])
	_check(player.health == 120.0, "changing clothes is not a cure")
	sim.clock += 60.0
	player.health = 100.0
	sim.damage_player(world.id, 20.0)
	_check(is_equal_approx(player.health, 88.0), "a blow of 20 takes 12 (left %s)" % player.health)
	sim.damage_player(world.id, 1.0)
	_check(is_equal_approx(player.health, 87.0), "the weakest blow still hurts (left %s)" % player.health)
	_check(is_equal_approx(sim.strike_damage(player, 100.0), bare_damage * 1.05), "gauntlets add 5 percent")
	dress(sim, player, {"hands": "leather_gloves", "amulet": "fang_amulet", "ring_left": "might_ring", "ring_right": "swift_ring", "feet": "leather_boots", "chest": "leather_armor"})
	_check(is_equal_approx(sim.strike_damage(player, 100.0), bare_damage * 1.16), "gloves, fangs and a ring add up")
	_check(is_equal_approx(sim._pace_share(player), bare_pace * 1.10), "boots and a ring quicken the step")
	_check(is_equal_approx(sim.stamina_factor(player), 0.95), "leather armour spares the breath")
	var loss := []
	for mantle: String in ["", "wolf_mantle"]:
		sim._change_gear(player, {} if mantle.is_empty() else {"shoulders": mantle})
		player.warmth = 60.0
		player.merge({"x": 40.0, "y": 40.0}, true)
		sim.calendar_offset = WINTER_NIGHT - sim.clock
		Services.advance(sim, 1.0)
		loss.append(60.0 - float(player.warmth))
	_check(loss[0] > 0.0 and is_equal_approx(loss[1], loss[0] * 0.7), "a pelt keeps the warmth %s" % [loss])
	var strongest := {}
	for slot: String in Gear.SLOTS:
		strongest[slot] = "iron_armor"
	_check(Gear.exposure({"gear": strongest}) >= 0.40, "no outfit makes the hero immortal")

func check_crafting() -> void:
	var world := found()
	var sim: Sim = world.sim
	var player: Dictionary = world.player
	give(player, ["iron_ingot", "leather"], 6)
	_check(order(sim, "craft", ["iron_armor"]) == "station_required", "armour needs a workshop")
	var smith: String = sim.place_building(world.owner, "smith", Vector2i(6, 0), {})
	if _check(not smith.is_empty() and sim.data.buildings.has(smith), "place a smithy"):
		sim.data.buildings[smith].progress = 100.0
		sim.building_finished(sim.data.buildings[smith])
		sim.clock += 5.0
		var door := Vector2(sim.entrance_of(sim.data.buildings[smith]))
		player.merge({"x": door.x, "y": door.y}, true)
		sim.refresh_spatial()
		var answer := order(sim, "craft", ["iron_armor", smith])
		_check(answer == "crafted:iron_armor" and count(player, "iron_ingot") == 0 and count(player, "leather") == 4, "forge the armour (%s)" % answer)

func check_death_and_saves() -> void:
	var world := found()
	var sim: Sim = world.sim
	var player: Dictionary = world.player
	dress(sim, player, IRON)
	player.bag = Pack.new_bag()
	_check(sim.save() == OK, "save an armoured hero")
	var again := Sim.new()
	_check(again.open(0, world.path).is_empty() and again.data.players[world.id].gear == IRON and again.data.players[world.id].max_health == 135.0, "the armour survives a reload")
	var old: Dictionary = again.data.players[world.id]
	old.erase("gear")
	Heroes.restore(old)
	_check(old.gear.is_empty() and old.max_health == 100.0, "a hero of an older world wears nothing")
	var fall := Sim.position(player)
	sim.clock += 60.0
	sim._apply_player_damage(world.id, player, 500.0)
	_check(player.gear == IRON, "the body keeps the armour on")
	sim.respawn(world.id, player)
	_check(player.gear.is_empty() and player.max_health == 100.0 and sim.data.death_packs.size() == 1, "the armour stays where the hero died")
	var lost: String = sim.data.death_packs.keys()[0]
	_check(sim.data.death_packs[lost].gear == IRON and sim.save() == OK and again.open(0, world.path).is_empty() and again.data.death_packs[lost].gear == IRON, "the lost armour is saved")
	var spoiled := sim.data.duplicate(true)
	spoiled.death_packs[lost].gear = {"head": "iron_boots"}
	Saves.write_world(world.path + "x", spoiled)
	paths.append(world.path + "x")
	_check(not Sim.new().open(0, world.path + "x").is_empty(), "a spoiled backpack is not loaded")
	player.merge({"x": fall.x, "y": fall.y}, true)
	player.bag = Pack.new_bag()
	for slot in range(4, Pack.SLOT_COUNT):
		player.bag[slot] = {"item": "stone", "qty": Pack.STACK_LIMIT}
	sim.clock += 5.0
	sim.refresh_spatial()
	_check(order(sim, "pickup", [lost]) == "picked_up:4" and sim.data.death_packs[lost].gear.size() == 2, "take what fits")
	player.bag = Pack.new_bag()
	sim.clock += 5.0
	_check(order(sim, "pickup", [lost]) == "picked_up:2" and not sim.data.death_packs.has(lost), "and the rest later")

func check_model() -> void:
	var models := Models.new()
	var visual := models.instantiate_model("player", true)
	root.add_child(visual)
	for gender in 2:
		for item: String in Gear.ITEMS:
			for clothing: String in ["", "shorts", "clothing"]:
				var worn := {Gear.slot_for(item, {}): item}
				Avatar.apply(visual, {"gender": gender}, clothing, "", false, false, "", worn)
				var found_piece := not visual.find_children("AvatarPart_Gear_%s*" % item, "MeshInstance3D", true, false).is_empty()
				_check(found_piece, "%s is seen on a hero in %s, %d" % [item, clothing, gender])
		# The bare body brings its own arms, so the head must not add the wider ones from under the sleeves.
		Avatar.apply(visual, {"gender": gender}, "", "", false, true, "", {"chest": "leather_armor"})
		var face: Mesh = visual.find_child("AvatarPart_Body", true, false).mesh
		var widest := 0.0
		for surface in face.get_surface_count():
			var arrays := face.surface_get_arrays(surface)
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				widest = maxf(widest, absf(arrays[Mesh.ARRAY_VERTEX][index].x))
		_check(widest < 0.2, "no second pair of arms in armour on a bare hero (%.2f, %d)" % [widest, gender])
	Avatar.apply(visual, {}, "", "", false, false, "", IRON)
	_check(visual.find_child("AvatarPart_Gear_vest", true, false) == null and visual.find_child("AvatarPart_Gear_cape_plate", true, false) != null, "the breastplate replaces the jerkin and keeps the cape")
	Avatar.apply(visual, {}, "")
	_check(visual.find_children("AvatarPart_Gear_*", "", true, false).is_empty(), "without armour the hero is as before")
	visual.free()

func check_page(language: String) -> void:
	var stage := Control.new()
	stage.size = Vector2(1152, 720)
	root.add_child(stage)
	var page := Inventory.new()
	stage.add_child(page)
	page.setup(language)
	var sent: Array = []
	page.action_requested.connect(func(action: String, args: Array) -> void: sent.append([action, args]))
	var bag := Pack.new_bag()
	bag[8] = {"item": "iron_armor", "qty": 1}
	bag[9] = {"item": "swift_ring", "qty": 1}
	var hero := {"name": "Алёна", "health": 90.0, "stamina": 100.0, "gear": {"chest": "leather_armor", "head": "iron_helmet"}}
	page.show_inventory(true)
	page.refresh({"players": {"a": hero}, "bag": bag}, "a")
	await process_frame
	await process_frame
	_check(page.gear_slots.size() == Gear.SLOTS.size() and page.gear_slots.chest.kind == "leather_armor", "every slot is on the page")
	var bounds: Rect2 = page.pane.get_global_rect()
	for slot: Control in page.gear_slots.values() + [page.garment_slot, page.held_slot, page.clothing_button]:
		_check(not slot.visible or bounds.encloses(slot.get_global_rect()), "%s fits in the window" % slot.name)
	_check(page.stat_values.armor.text == "13%" and page.stat_values.health.text == "90 / 105", "the panel counts what is worn (%s, %s)" % [page.stat_values.armor.text, page.stat_values.health.text])
	page.select_slot(8)
	_check(page.stat_changes.armor.visible and page.stat_changes.armor.text == "+6" and page.stat_changes.health.text == "+15", "the selected armour shows the difference")
	page.clothing_button.pressed.emit()
	page.gear_slots.chest.pressed.emit()
	_check(page.selected == -1 and page.selected_gear == "chest" and not page.stat_changes.armor.visible, "a click selects the worn piece")
	page.clothing_button.pressed.emit()
	var ring := {"crown_bag_slot": 9, "crown_bag_item": "swift_ring"}
	_check(page.gear_slots.ring_right._can_drop_data(Vector2.ZERO, ring) and not page.gear_slots.chest._can_drop_data(Vector2.ZERO, ring), "a ring goes only to a ring slot")
	page.gear_slots.ring_right._drop_data(Vector2.ZERO, ring)
	var worn := {"crown_gear_slot": "head"}
	_check(page.bag_slots[5]._can_drop_data(Vector2.ZERO, worn) and not page.garment_slot._can_drop_data(Vector2.ZERO, worn), "a worn piece can be dragged to the bag")
	page.bag_slots[5]._drop_data(Vector2.ZERO, worn)
	page.bag_slots[0].used.emit(8)
	_check(sent == [["wear", [8]], ["unwear", ["chest"]], ["wear", [9, "ring_right"]], ["unwear", ["head"]], ["wear", [8]]], "the page sends %s" % [sent])
	stage.free()

## The server ignores commands that come too often.
func order(sim: Sim, action: String, args: Array) -> String:
	sim.clock += 1.0
	return sim.command(1, action, args)

func dress(sim: Sim, player: Dictionary, gear: Dictionary) -> void:
	for slot: String in gear:
		Pack.add(player.bag, gear[slot], 1)
		var answer := order(sim, "wear", [slot_of(player, gear[slot]), slot])
		_check(answer == "gear_on", "wear %s: %s" % [gear[slot], answer])

func give(player: Dictionary, items: Array, amount := 1) -> void:
	for index in items.size():
		player.bag[8 + index] = {"item": items[index], "qty": amount}

func count(player: Dictionary, item: String) -> int:
	return int(Pack.summary(player.bag).get(item, 0))

func slot_of(player: Dictionary, item: String) -> int:
	for index in player.bag.size():
		if player.bag[index].get("item") == item:
			return index
	return -1

func found() -> Dictionary:
	var path := "user://gear-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	var sim := Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Алёна")
	var owner: String = sim.settlement_owner(id)
	var altar: String = sim.place_building(owner, "settlement_center", Vector2i.ZERO, {})
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	var player: Dictionary = sim.data.players[id]
	var door := Vector2(sim.entrance_of(sim.data.buildings[altar]))
	player.merge({"x": door.x, "y": door.y}, true)
	return {"sim": sim, "id": id, "owner": owner, "player": player, "path": path}
