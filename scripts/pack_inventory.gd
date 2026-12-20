extends RefCounted

const Materials = preload("res://scripts/inventory_system.gd")

const SLOT_COUNT := 24
const HOTBAR_COUNT := 8
const STACK_LIMIT := 99
const MATERIAL_ITEMS := Materials.TYPES
const GARMENTS := ["clothing", "leather_clothing", "padded_clothing"]
const RECIPES := {
	"axe": {"branch": 3, "stone": 2},
	"wood": {"log": 1},
	"firewood": {"log": 1},
	"pickaxe": {"wood": 3, "stone": 5},
	"shovel": {"wood": 5, "stone": 2},
	"stone_knife": {"wood": 1, "stone": 2},
	"stone_sword": {"wood": 2, "stone": 5},
	"rope": {"fiber": 2},
	"plank": {"log": 1},
	"iron_ingot": {"iron_ore": 2},
	"nails": {"iron_ingot": 1},
	"remedy": {"herbs": 2},
	"animal_fat": {"rope": 2},
	"camp_meal": {"seeds": 2, "herbs": 1},
	"meal": {"eggs": 2, "water": 1, "herbs": 1},
	"cloth": {"cotton": 2},
	"clothing": {"cloth": 3, "rope": 1},
	"metal_parts": {"iron_ingot": 1},
	"iron_pickaxe": {"iron_ingot": 2, "wood": 2, "rope": 1},
	"roast_meat": {"raw_meat": 2, "herbs": 1},
	"leather": {"pig_hide": 1, "water": 1},
	"leather_clothing": {"leather": 2, "rope": 1},
	"padded_clothing": {"chicken_skin": 2, "feather": 4, "cloth": 1},
}
const ALTERNATE_RECIPES := {"axe": {"wood": 3, "stone": 2}}
const RECIPE_YIELDS := {"wood": 4, "firewood": 3, "plank": 4, "nails": 2, "metal_parts": 2}
const RECIPE_STATIONS := {
	"plank": "carpenter", "iron_ingot": "smith", "nails": "smith",
	"remedy": "herbalist", "animal_fat": "trader",
	"camp_meal": "campfire", "meal": "kitchen", "cloth": "tailor", "clothing": "tailor",
	"metal_parts": "smith", "iron_pickaxe": "smith",
	"roast_meat": "kitchen", "leather": "tailor", "leather_clothing": "tailor", "padded_clothing": "tailor",
}
const ALTERNATE_STATIONS := {"camp_meal": ["bonfire"]}

static func new_bag() -> Array:
	var bag := []
	for index in SLOT_COUNT:
		bag.append({})
	return bag

static func from_legacy(inventory: Dictionary) -> Array:
	var bag := new_bag()
	for item in Materials.STORABLE:
		add(bag, item, int(inventory.get(item, 0)))
	return bag

static func valid(bag: Variant) -> bool:
	if not bag is Array or bag.size() != SLOT_COUNT:
		return false
	for slot in bag:
		if not slot is Dictionary:
			return false
		if slot.is_empty():
			continue
		var item: Variant = slot.get("item")
		var qty: Variant = slot.get("qty")
		if not item is String or not (qty is int or qty is float):
			return false
		if int(qty) != qty or int(qty) < 1 or int(qty) > stack_limit(item):
			return false
	return true

static func valid_slot(index: Variant) -> bool:
	return index is int and index >= 0 and index < SLOT_COUNT

static func stack_limit(item: String) -> int:
	return STACK_LIMIT if item in Materials.STORABLE else 0

static func summary(bag: Array) -> Dictionary:
	var totals := Materials.empty_stock()
	for slot in bag:
		var item: String = slot.get("item", "")
		if totals.has(item):
			totals[item] += int(slot.qty)
	return totals

static func material_count(bag: Array) -> int:
	var total := 0
	for slot in bag:
		if slot.get("item", "") in MATERIAL_ITEMS:
			total += int(slot.qty)
	return total

static func capacity(bag: Array, item: String) -> int:
	var stack := stack_limit(item)
	if stack == 0:
		return 0
	var space := 0
	for slot in bag:
		if slot.is_empty():
			space += stack
		elif slot.item == item:
			space += stack - int(slot.qty)
	return space

static func add_to_slot(bag: Array, item: String, requested: int, index: int) -> int:
	if requested <= 0 or not valid_slot(index) or index >= bag.size():
		return 0
	var slot: Dictionary = bag[index]
	if not slot.is_empty() and slot.item != item:
		return 0
	var previous := int(slot.get("qty", 0))
	var added := mini(requested, stack_limit(item) - previous)
	if added <= 0:
		return 0
	bag[index] = {"item": item, "qty": previous + added}
	return added

static func add(bag: Array, item: String, requested: int) -> int:
	var inserted := clampi(requested, 0, capacity(bag, item))
	if inserted == 0:
		return 0
	var left := inserted
	var stack := stack_limit(item)
	if stack > 1:
		for slot in bag:
			if slot.get("item") != item:
				continue
			var added := mini(left, stack - int(slot.qty))
			slot.qty = int(slot.qty) + added
			left -= added
			if left == 0:
				return inserted
	for index in SLOT_COUNT:
		if bag[index].is_empty():
			var added := mini(left, stack)
			bag[index] = {"item": item, "qty": added}
			left -= added
			if left == 0:
				return inserted
	return inserted - left

static func charge(bag: Array, wood: int, stone: int) -> bool:
	return charge_materials(bag, {"wood": wood, "stone": stone})

static func has_materials(bag: Array, ingredients: Dictionary) -> bool:
	return _has_ingredients(summary(bag), ingredients)

static func charge_materials(bag: Array, ingredients: Dictionary) -> bool:
	if not has_materials(bag, ingredients):
		return false
	for ingredient in ingredients:
		remove(bag, ingredient, int(ingredients[ingredient]))
	return true

static func output_amount(item: String) -> int:
	return int(RECIPE_YIELDS.get(item, 1))

static func can_craft(bag: Array, item: String) -> bool:
	return can_craft_from_totals(item, summary(bag))

static func can_craft_from_totals(item: String, available_totals: Dictionary) -> bool:
	return not ingredients_for(item, available_totals).is_empty()

static func recipe_station(item: String) -> String:
	return RECIPE_STATIONS.get(item, "")

static func recipe_stations(item: String) -> Array[String]:
	var stations: Array[String] = []
	var primary := recipe_station(item)
	if not primary.is_empty():
		stations.append(primary)
		stations.append_array(ALTERNATE_STATIONS.get(item, []))
	return stations

static func is_workstation(kind: String) -> bool:
	return kind in ["garden", "bonfire"] or RECIPE_STATIONS.find_key(kind) != null

static func available_station(item: String, available_station_names) -> String:
	for station in recipe_stations(item):
		if available_station_names.has(station):
			return station
	return ""

static func craft(bag: Array, item: String, station := "") -> String:
	if not RECIPES.has(item):
		return "denied"
	var required := recipe_stations(item)
	if not required.is_empty() and station not in required:
		return "station_required"
	var ingredients := ingredients_for(item, summary(bag))
	if ingredients.is_empty():
		return "cost"
	var updated := bag.duplicate(true)
	for ingredient in ingredients:
		remove(updated, ingredient, int(ingredients[ingredient]))
	var output := output_amount(item)
	if add(updated, item, output) != output:
		return "bag_full"
	bag.assign(updated)
	return "crafted:" + item

static func ingredients_for(item: String, available_totals: Dictionary) -> Dictionary:
	var primary: Dictionary = RECIPES.get(item, {})
	if not primary.is_empty() and _has_ingredients(available_totals, primary):
		return primary
	var alternate: Dictionary = ALTERNATE_RECIPES.get(item, {})
	return alternate if _has_ingredients(available_totals, alternate) else {}

static func _has_ingredients(totals: Dictionary, ingredients: Dictionary) -> bool:
	for ingredient in ingredients:
		if int(totals.get(ingredient, 0)) < int(ingredients[ingredient]):
			return false
	return true

static func remove(bag: Array, item: String, amount: int) -> void:
	# Spend backpack stacks first to keep a player's hotbar arrangement when possible.
	for index in range(SLOT_COUNT - 1, -1, -1):
		if amount <= 0:
			return
		var slot: Dictionary = bag[index]
		if slot.get("item") == item:
			var taken := mini(int(slot.qty), amount)
			take_from_slot(bag, index, taken)
			amount -= taken

static func take_from_slot(bag: Array, index: int, qty: int) -> void:
	var left := int(bag[index].qty) - qty
	if left == 0:
		bag[index] = {}
	else:
		bag[index].qty = left

static func move_slot(bag: Array, from: int, to: int) -> String:
	if not valid_slot(from) or not valid_slot(to) or from == to or bag[from].is_empty():
		return "invalid_slot"
	var source: Dictionary = bag[from]
	var target: Dictionary = bag[to]
	if target.get("item") == source.item and stack_limit(source.item) > 1:
		var moved := mini(int(source.qty), stack_limit(source.item) - int(target.qty))
		if moved <= 0:
			return "bag_full"
		target.qty = int(target.qty) + moved
		take_from_slot(bag, from, moved)
	else:
		bag[from] = target
		bag[to] = source
	return "moved"

static func split_slot(bag: Array, from: int, qty: int) -> String:
	if not valid_slot(from) or bag[from].is_empty():
		return "invalid_slot"
	if qty <= 0 or qty >= int(bag[from].qty):
		return "invalid_amount"
	var empty := bag.find({})
	if empty < 0:
		return "bag_full"
	bag[empty] = {"item": bag[from].item, "qty": qty}
	take_from_slot(bag, from, qty)
	return "split"
