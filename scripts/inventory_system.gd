extends RefCounted

const TYPES := [
	"wood", "stone", "branch", "log", "firewood", "fiber", "reed", "clay",
	"iron_ore", "cotton", "animal_fat", "seeds", "herbs", "rope", "plank",
	"iron_ingot", "nails", "remedy",
	"water", "eggs", "camp_meal", "meal", "cloth", "clothing", "metal_parts",
	"raw_meat", "pig_hide", "chicken_skin", "feather", "roast_meat", "leather", "leather_clothing", "padded_clothing",
]
const TOOLS := ["axe", "pickaxe", "iron_pickaxe", "shovel", "stone_knife", "stone_sword"]
const STORABLE := TYPES + TOOLS

static func empty_stock() -> Dictionary:
	var items := {}
	for kind in STORABLE:
		items[kind] = 0
	return items

static func count(items: Dictionary) -> int:
	var total := 0
	for kind in STORABLE:
		total += int(items.get(kind, 0))
	return total

static func charge(items: Dictionary, wood: int, stone: int) -> bool:
	if int(items.get("wood", 0)) < wood or int(items.get("stone", 0)) < stone:
		return false
	items["wood"] = int(items.get("wood", 0)) - wood
	items["stone"] = int(items.get("stone", 0)) - stone
	return true

static func transfer(source: Dictionary, destination: Dictionary, kind: String, requested: int, capacity: int) -> int:
	if kind not in STORABLE or requested <= 0:
		return 0
	var moved := mini(requested, mini(int(source.get(kind, 0)), capacity - count(destination)))
	if moved <= 0:
		return 0
	source[kind] = int(source.get(kind, 0)) - moved
	destination[kind] = int(destination.get(kind, 0)) + moved
	return moved
