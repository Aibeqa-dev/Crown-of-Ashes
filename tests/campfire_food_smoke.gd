extends SceneTree
## Eggs, chicken and pork over a campfire, a bonfire and at the kitchen: hunting, cooking, eating, winter stores and the recipe window.

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Food = preload("res://scripts/station_work.gd")
const Winter = preload("res://scripts/winter.gd")
const Wildlife = preload("res://scripts/wildlife_catalog.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const DISHES := {
	"fried_eggs": {"eggs": 2},
	"roast_chicken": {"raw_chicken": 1, "herbs": 1},
	"roast_meat": {"raw_meat": 2, "herbs": 1},
	"roast_venison": {"raw_venison": 1},
}
const HEARTHS := ["campfire", "bonfire", "kitchen"]

var failed := false
var sim := Sim.new()
var player: Dictionary
var stations := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "user://campfire-food-%d.json" % Time.get_ticks_usec()
	check(sim.open(1848, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Мира")
	player = sim.data.players[id]
	var center := Vector2i(Sim.position(player).round())
	Worlds.clear_glade(sim, center)
	for kind: String in ["settlement_center"] + HEARTHS + ["tailor", "warehouse"]:
		stations[kind] = Worlds.build(sim, sim.settlement_owner(id), kind, center)
	sim.refresh_spatial()
	check_loot()
	check_cooking()
	check_eating()
	check_residents(sim.settlement_owner(id))
	check_stores(sim.settlement_owner(id))
	check_look()
	for language: String in ["ru", "en"]:
		check_window(id, language)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("CAMPFIRE_FOOD_SMOKE_OK loot, four dishes at three hearths, meals, residents, winter stores, models and the recipe window")
	quit(1 if failed else 0)

func check_loot() -> void:
	check(Wildlife.SPECIES.pig.loot.has("raw_meat") and not Wildlife.SPECIES.pig.loot.has("raw_chicken"), "pigs give pork")
	check(Wildlife.SPECIES.chicken.loot.has("raw_chicken") and not Wildlife.SPECIES.chicken.loot.has("raw_meat"), "chickens give chicken")

func check_cooking() -> void:
	for hearth: String in HEARTHS:
		for dish: String in DISHES:
			empty_bag()
			stand(hearth)
			check(craft(dish, hearth) == "cost", "%s at the %s needs food" % [dish, hearth])
			give(DISHES[dish])
			check(craft(dish, hearth) == "crafted:" + dish, "cook %s at the %s" % [dish, hearth])
			var bag := Pack.summary(player.bag)
			check(int(bag[dish]) == 1 and DISHES[dish].keys().all(func(item: String) -> bool: return int(bag[item]) == 0), "%s uses its ingredients" % dish)
	empty_bag()
	give({"raw_venison": 3, "herbs": 2})
	stand("campfire")
	for cooked in [1, 2, 3]:
		check(craft("roast_venison", "campfire") == "crafted:roast_venison", "roast venison number %d" % cooked)
		var bag := Pack.summary(player.bag)
		check(int(bag.raw_venison) == 3 - cooked and int(bag.roast_venison) == cooked and int(bag.herbs) == 2,
			"one raw venison makes one roast and no herbs are spent")
	check(craft("roast_venison", "campfire") == "cost", "no roast without venison")
	for dish: String in DISHES:
		empty_bag()
		give(DISHES[dish])
		stand("tailor")
		check(craft(dish, "tailor") == "station_required", dish + " is not cooked at the tailor")
		check(craft(dish, "") == "station_required", dish + " is not cooked by hand")
	for order: Array in [["leather", {"deer_hide": 1, "water": 1}], ["padded_clothing", {"wolf_hide": 2, "rope": 1}]]:
		empty_bag()
		give(order[1])
		stand("tailor")
		check(craft(order[0], "tailor") == "crafted:" + order[0], order[0] + " from the new hides")
	empty_bag()
	give({"eggs": 2, "water": 1, "herbs": 1})
	stand("campfire")
	check(craft("meal", "campfire") == "station_required", "the full meal still needs a kitchen")

func check_eating() -> void:
	for dish: String in DISHES:
		empty_bag()
		give({dish: 1})
		player.satiety = 10.0
		player.health = 50.0
		player.stamina = 20.0
		sim.clock += 1.0
		check(sim.command(1, "use_item", [dish]) == "meal_eaten", "eat " + dish)
		check(is_equal_approx(player.satiety, 10.0 + Food.FOOD_RECOVERY[dish].satiety) and int(Pack.summary(player.bag)[dish]) == 0, dish + " feeds once")

## A resident hunts either animal by its meat and cooks at the campfire alone.
func check_residents(owner: String) -> void:
	check(Jobs.hunt_exists("raw_chicken", "") and Jobs.hunt_exists("raw_chicken", "chicken") and not Jobs.hunt_exists("raw_chicken", "pig"), "order chicken from a hunter")
	var spot: Vector2i = sim.entrance_of(sim.data.buildings[stations.campfire])
	sim.data.npcs.cook = {"owner": owner, "name": "Лада", "x": spot.x, "y": spot.y, "health": 100.0, "role": "idle",
		"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
	var stock: Dictionary = sim.data.buildings[stations.warehouse].stock
	stock.merge({"raw_chicken": 1, "herbs": 1}, true)
	stand("settlement_center")
	sim.refresh_spatial()
	sim.clock += 1.0
	var answer: String = sim.command(1, "resident_task", ["cook", {"kind": "craft", "item": "roast_chicken", "source": stations.campfire,
		"destination": stations.warehouse, "amount": 1}])
	check(answer == "task_assigned", "ask a resident to roast a chicken: " + answer)
	for _step in 400:
		sim.advance(0.25)
		if int(stock.get("roast_chicken", 0)) > 0:
			break
	check(int(stock.get("roast_chicken", 0)) == 1 and int(stock.get("raw_chicken", 0)) == 0, "the resident roasts it at the campfire and stores it")
	sim.data.npcs.erase("cook")
	stock.erase("roast_chicken")

func check_stores(owner: String) -> void:
	var stock: Dictionary = sim.data.buildings[stations.warehouse].stock
	var before := int(Winter.summary(sim, owner).food)
	stock.merge({"fried_eggs": 2, "roast_chicken": 2}, true)
	check(int(Winter.summary(sim, owner).food) == before + 6, "winter stores count the new dishes")

func check_look() -> void:
	var models := Models.new()
	for item: String in ["raw_chicken", "roast_chicken", "fried_eggs", "raw_venison", "roast_venison", "deer_hide", "wolf_hide"]:
		check(models.item_model(item) == "loot_" + item, item + " has its own model")
		check(Inventory.item_icon(item) != null, item + " has an icon")

func check_window(id: String, language: String) -> void:
	empty_bag()
	give({"eggs": 2, "raw_chicken": 1, "herbs": 1, "raw_venison": 1})
	stand("campfire")
	sim.refresh_spatial()
	var window := Inventory.new()
	root.add_child(window)
	window.setup(language)
	var frame := sim.snapshot(id).duplicate(true)
	window.open_station(stations.campfire, frame, id)
	for item: String in Pack.RECIPES:
		check(window.recipe_cards[item].visible == (item == "camp_meal" or DISHES.has(item)), "%s in the campfire window" % item)
	check(not window.recipe_buttons.fried_eggs.disabled and not window.recipe_buttons.roast_chicken.disabled
			and not window.recipe_buttons.roast_venison.disabled, "ready dishes can be cooked")
	check(window.recipe_buttons.roast_meat.disabled, "pork is missing")
	# Supplies in storage may change even when the bag and selected slot do not.
	frame.available_materials = frame.inventory.duplicate()
	frame.available_materials.eggs = 0
	window.refresh(frame, id)
	check(window.recipe_buttons.fried_eggs.disabled, "stored ingredients were spent")
	frame.available_materials.eggs = 2
	window.refresh(frame, id)
	check(not window.recipe_buttons.fried_eggs.disabled, "restocked without a bag change")
	frame.craft_stations.clear()
	window.refresh(frame, id)
	check(window.station_id.is_empty() and not window.recipe_cards.fried_eggs.visible, "left the station")
	window.free()

func craft(dish: String, kind: String) -> String:
	sim.clock += 1.0
	return sim.command(1, "craft", [dish, stations[kind]] if not kind.is_empty() else [dish])

func stand(kind: String) -> void:
	var cell: Vector2i = sim.entrance_of(sim.data.buildings[stations[kind]])
	player.x = cell.x
	player.y = cell.y

func empty_bag() -> void:
	player.bag.assign(Pack.new_bag())

func give(items: Dictionary) -> void:
	for item: String in items:
		Pack.add(player.bag, item, items[item])

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("CAMPFIRE_FOOD_SMOKE_FAILED ", message)
