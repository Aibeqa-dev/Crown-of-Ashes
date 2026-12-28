extends RefCounted

const Materials = preload("res://scripts/inventory_system.gd")

const HOTBAR_COUNT := 8
const BACKPACK_COUNT := 24
const SLOT_COUNT := HOTBAR_COUNT + BACKPACK_COUNT
const LEGACY_SLOT_COUNT := 24
const STACK_LIMIT := 99
const MATERIAL_ITEMS := Materials.TYPES
# Shorts come last, so whoever dresses takes something warmer first.
const GARMENTS := ["clothing", "leather_clothing", "padded_clothing", "shorts"]
const RECIPES := {
	"axe": {"branch": 3, "stone": 2},
	"wood": {"log": 1},
	"firewood": {"log": 1},
	"pickaxe": {"wood": 3, "stone": 5},
	"shovel": {"wood": 5, "stone": 2},
	"stone_knife": {"wood": 1, "stone": 2},
	"stone_sword": {"wood": 2, "stone": 5},
	"bow": {"wood": 3, "rope": 1},
	"arrow": {"branch": 1, "stone": 1},
	"rope": {"fiber": 2},
	"plank": {"log": 1},
	"iron_ingot": {"iron_ore": 2},
	"nails": {"iron_ingot": 1},
	"remedy": {"herbs": 2},
	"bandage": {"fiber": 2, "herbs": 1},
	"animal_fat": {"rope": 2},
	"camp_meal": {"seeds": 2, "herbs": 1},
	"fried_eggs": {"eggs": 2},
	"roast_chicken": {"raw_chicken": 1, "herbs": 1},
	"roast_meat": {"raw_meat": 2, "herbs": 1},
	"roast_venison": {"raw_venison": 1},
	"meal": {"eggs": 2, "water": 1, "herbs": 1},
	"cloth": {"cotton": 2},
	"clothing": {"cloth": 3, "rope": 1},
	"metal_parts": {"iron_ingot": 1},
	"iron_pickaxe": {"iron_ingot": 2, "wood": 2, "rope": 1},
	"iron_shovel": {"iron_ingot": 2, "wood": 2, "rope": 1},
	"iron_sword": {"iron_ingot": 3, "wood": 1, "rope": 1},
	"iron_knife": {"iron_ingot": 1, "wood": 1},
	"iron_shield": {"iron_ingot": 3, "plank": 2, "rope": 1},
	"leather": {"pig_hide": 1, "water": 1},
	"leather_clothing": {"leather": 2, "rope": 1},
	"padded_clothing": {"chicken_skin": 2, "feather": 4, "cloth": 1},
	"leather_helmet": {"leather": 1, "rope": 1},
	"leather_armor": {"leather": 3, "rope": 2},
	"leather_gloves": {"leather": 1, "rope": 1},
	"leather_greaves": {"leather": 2, "rope": 1},
	"leather_boots": {"leather": 2, "rope": 1},
	"wolf_mantle": {"wolf_hide": 2, "rope": 1, "metal_parts": 1},
	"bear_cloak": {"bear_hide": 2, "rope": 2},
	"iron_helmet": {"iron_ingot": 3, "leather": 1},
	"iron_pauldrons": {"iron_ingot": 3, "leather": 1},
	"iron_armor": {"iron_ingot": 6, "leather": 2},
	"iron_gloves": {"iron_ingot": 2, "leather": 1},
	"iron_greaves": {"iron_ingot": 4, "leather": 1},
	"iron_boots": {"iron_ingot": 3, "leather": 1},
	"fang_amulet": {"wolf_hide": 1, "rope": 1, "metal_parts": 1},
	"herb_amulet": {"herbs": 4, "rope": 1, "metal_parts": 1},
	"might_ring": {"iron_ingot": 2, "animal_fat": 1},
	"swift_ring": {"iron_ingot": 2, "feather": 3},
}
const ALTERNATE_RECIPES := {"axe": {"wood": 3, "stone": 2}, "leather": {"deer_hide": 1, "water": 1}, "padded_clothing": {"wolf_hide": 2, "rope": 1}}
const RECIPE_YIELDS := {"wood": 4, "firewood": 3, "plank": 4, "nails": 2, "metal_parts": 2, "arrow": 5}
const RECIPE_STATIONS := {
	"plank": "carpenter", "iron_ingot": "smith", "nails": "smith",
	"remedy": "herbalist", "animal_fat": "trader",
	"camp_meal": "campfire", "fried_eggs": "campfire", "roast_chicken": "campfire", "roast_venison": "campfire", "meal": "kitchen", "cloth": "tailor", "clothing": "tailor",
	"metal_parts": "smith", "iron_pickaxe": "smith",
	"iron_shovel": "smith", "iron_sword": "smith", "iron_knife": "smith", "iron_shield": "smith",
	"roast_meat": "kitchen", "leather": "tailor", "leather_clothing": "tailor", "padded_clothing": "tailor",
	"leather_helmet": "tailor",
	"leather_armor": "tailor",
	"leather_gloves": "tailor",
	"leather_greaves": "tailor",
	"leather_boots": "tailor",
	"wolf_mantle": "tailor",
	"bear_cloak": "tailor",
	"iron_helmet": "smith",
	"iron_pauldrons": "smith",
	"iron_armor": "smith",
	"iron_gloves": "smith",
	"iron_greaves": "smith",
	"iron_boots": "smith",
	"fang_amulet": "tailor",
	"herb_amulet": "herbalist",
	"might_ring": "smith",
	"swift_ring": "smith",
}
const ALTERNATE_STATIONS := {
	"camp_meal": ["bonfire"], "fried_eggs": ["bonfire", "kitchen"],
	"roast_chicken": ["bonfire", "kitchen"], "roast_meat": ["campfire", "bonfire"], "roast_venison": ["bonfire", "kitchen"],
}

static func new_bag() -> Array:
	var bag := []
	extend_bag(bag)
	return bag

static func extend_bag(bag: Array) -> void:
	while bag.size() < SLOT_COUNT:
		bag.append({})

static func from_legacy(inventory: Dictionary) -> Array:
	var bag := new_bag()
	for item in Materials.STORABLE:
		add(bag, item, int(inventory.get(item, 0)))
	return bag

static func valid(bag: Variant, slot_count := SLOT_COUNT) -> bool:
	if not bag is Array or bag.size() != slot_count:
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
		var wear: Variant = slot.get("durabilities", [])
		if not wear is Array or wear.size() > int(qty):
			return false
		var maximum := Materials.weapon_max_uses(item)
		for uses: Variant in wear:
			if not (uses is int or uses is float) or not is_finite(float(uses)) or int(uses) != uses or uses <= 0 or uses >= maximum:
				return false
	return true

static func valid_slot(index: Variant) -> bool:
	return index is int and index >= 0 and index < SLOT_COUNT

static func stack_limit(item: String) -> int:
	return STACK_LIMIT if item in Materials.STORABLE else 0

# Worn copies are at the front of the stack. The remaining copies are at full durability.
static func remaining_durability(slot: Dictionary) -> int:
	var maximum := Materials.weapon_max_uses(slot.get("item", ""))
	if maximum <= 0:
		return 0
	var uses: Array = slot.get("durabilities", [])
	return maximum if uses.is_empty() else int(uses[0])

static func add_with_durability(bag: Array, item: String, durability: int) -> int:
	var maximum := Materials.weapon_max_uses(item)
	if maximum > 0 and durability <= 0:
		return 0
	var slot := {"item": item, "qty": 1}
	if durability > 0 and durability < maximum:
		slot.durabilities = [durability]
	return add_stack(bag, slot, 1)

static func wear_weapon(bag: Array, index: int) -> void:
	var slot: Dictionary = bag[index]
	if Materials.weapon_max_uses(slot.get("item", "")) <= 0:
		return
	var remaining := remaining_durability(slot) - 1
	if remaining <= 0:
		take_from_slot(bag, index, 1)
		return
	var uses: Array = slot.get("durabilities", [])
	if uses.is_empty():
		uses.append(remaining)
	else:
		uses[0] = remaining
	slot.durabilities = uses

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
	if not valid_slot(index):
		return 0
	return add_stack(bag, {"item": item, "qty": requested}, requested, index)

static func add(bag: Array, item: String, requested: int) -> int:
	return add_stack(bag, {"item": item, "qty": requested}, requested)

static func add_stack(bag: Array, source: Dictionary, requested: int, target_slot := -1) -> int:
	var item: String = source.get("item", "")
	var count := mini(requested, int(source.get("qty", 0)))
	var limit := stack_limit(item)
	if count <= 0 or limit == 0:
		return 0
	var wear: Array = source.get("durabilities", [])
	if target_slot != -1:
		if not valid_slot(target_slot) or target_slot >= bag.size():
			return 0
		return _append_stack(bag[target_slot], item, limit, count, wear, 0)
	var moved := 0
	var quick := range(mini(HOTBAR_COUNT, bag.size()))
	var pack := range(HOTBAR_COUNT, bag.size())
	# Things held in hand go to the hotbar. Everything else goes there only when the backpack has no room.
	for part: Array in ([quick, pack] if belongs_in_hand(item) else [pack, quick]):
		for index: int in part:
			if bag[index].get("item") == item:
				moved += _append_stack(bag[index], item, limit, count - moved, wear, moved)
				if moved == count:
					return moved
		for index: int in part:
			if bag[index].is_empty():
				moved += _append_stack(bag[index], item, limit, count - moved, wear, moved)
				if moved == count:
					return moved
	return moved

static func belongs_in_hand(item: String) -> bool:
	return Materials.base_item(item) in Materials.TOOLS

static func _append_stack(slot: Dictionary, item: String, limit: int, requested: int, wear: Array, offset: int) -> int:
	if slot.get("item", item) != item:
		return 0
	var previous := int(slot.get("qty", 0))
	var added := mini(requested, limit - previous)
	if added <= 0:
		return 0
	slot.item = item
	slot.qty = previous + added
	if offset < wear.size():
		var saved: Array = slot.get("durabilities", [])
		saved.append_array(wear.slice(offset, offset + added))
		slot.durabilities = saved
	return added

static func stack_portion(source: Dictionary, count: int) -> Dictionary:
	var portion := {"item": source.item, "qty": count}
	var wear: Array = source.get("durabilities", [])
	if not wear.is_empty():
		portion.durabilities = wear.slice(0, count)
	return portion

static func remove_stack_portion(stack: Dictionary, count: int) -> void:
	stack.qty = int(stack.qty) - count
	var wear: Array = stack.get("durabilities", [])
	if count >= wear.size():
		stack.erase("durabilities")
	else:
		stack.durabilities = wear.slice(count)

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
	if qty <= 0:
		return
	var slot: Dictionary = bag[index]
	remove_stack_portion(slot, qty)
	if int(slot.qty) <= 0:
		bag[index] = {}

static func move_slot(bag: Array, from: int, to: int) -> String:
	if not valid_slot(from) or not valid_slot(to) or from == to or bag[from].is_empty():
		return "invalid_slot"
	var source: Dictionary = bag[from]
	var target: Dictionary = bag[to]
	if target.get("item") == source.item and stack_limit(source.item) > 1:
		var moved := add_stack(bag, source, int(source.qty), to)
		if moved <= 0:
			return "bag_full"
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
	bag[empty] = stack_portion(bag[from], qty)
	take_from_slot(bag, from, qty)
	return "split"
