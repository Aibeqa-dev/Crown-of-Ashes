extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Catalog = preload("res://data/buildings.tres")
const BUILDINGS := Catalog.buildings
const STARTER_BUILDINGS := ["campfire", "shelter", "settlement_center", "house", "builder_hut"]
const STARTER_TOOLS := ["axe", "pickaxe"]
const STARTER_REFINING := ["rope", "wood", "firewood"]

static func starter_requirements() -> Dictionary:
	var totals := {}
	for kind in STARTER_TOOLS:
		_add_cost(totals, Pack.RECIPES[kind])
	var loose_stone := int(totals.get("stone", 0))
	for kind in STARTER_BUILDINGS:
		_add_cost(totals, BUILDINGS[kind].cost())

	for item in STARTER_REFINING:
		var amount := int(totals.get(item, 0))
		totals.erase(item)
		if amount > 0:
			var repetitions := ceili(float(amount) / Pack.output_amount(item))
			_add_cost(totals, Pack.RECIPES[item], repetitions)

	# Resource generation uses source IDs where the world item is named differently.
	totals.wood = int(totals.get("log", 0))
	totals.erase("log")
	totals.loose_stone = loose_stone
	totals.stone = int(totals.get("stone", 0)) - loose_stone
	return totals

static func _add_cost(totals: Dictionary, cost: Dictionary, copies := 1) -> void:
	for ingredient in cost:
		totals[ingredient] = int(totals.get(ingredient, 0)) + int(cost[ingredient]) * copies
