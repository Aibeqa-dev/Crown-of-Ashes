extends RefCounted

const TYPES := [
	"wood", "stone", "branch", "log", "firewood", "fiber", "reed", "clay",
	"iron_ore", "cotton", "animal_fat", "seeds", "herbs", "rope", "plank",
	"iron_ingot", "nails", "remedy", "bandage",
	"water", "eggs", "camp_meal", "meal", "cloth", "clothing", "metal_parts",
	"raw_meat", "pig_hide", "chicken_skin", "feather", "roast_meat", "leather", "leather_clothing", "padded_clothing",
	"raw_chicken", "roast_chicken", "fried_eggs", "raw_venison", "roast_venison", "deer_hide", "wolf_hide", "bear_hide",
	"arrow", "shorts",
	"leather_helmet", "leather_armor", "leather_gloves", "leather_greaves", "leather_boots",
	"iron_helmet", "iron_pauldrons", "iron_armor", "iron_gloves", "iron_greaves", "iron_boots",
	"wolf_mantle", "bear_cloak", "fang_amulet", "herb_amulet", "might_ring", "swift_ring",
]
const TOOLS := [
	"axe", "pickaxe", "iron_pickaxe", "shovel", "stone_knife", "stone_sword",
	"iron_shovel", "iron_sword", "iron_knife", "iron_shield", "bow",
	# Found in the lost mine only, see rare_places.gd.
	"dawn_blade",
	"hand_torch",
]
## It burns while a hero holds it. Its uses are seconds of light, so nothing else wears it out.
const TORCH := "hand_torch"
const TORCH_SECONDS := 180
## In its last seconds the flame gets small.
const TORCH_LOW := 20
const BOW_DAMAGE := 16.0
const BOW_REACH := 12.0
const WEAPON_DAMAGE := {"axe": 18.0, "stone_knife": 14.0, "stone_sword": 26.0, "iron_knife": 18.0, "iron_sword": 32.0, "dawn_blade": 52.0}
const WEAPON_USES := {
	"axe": 72, "stone_knife": 60, "stone_sword": 80, "iron_knife": 110, "iron_sword": 140, "dawn_blade": 600, "bow": 75,
	"pickaxe": 40, "iron_pickaxe": 80, "shovel": 40, "iron_shovel": 80, "iron_shield": 100,
	TORCH: TORCH_SECONDS,
}
const WEAPON_VARIANTS := ["axe_2", "axe_3", "stone_knife_2", "stone_knife_3", "stone_sword_2", "stone_sword_3"]
const WEAPON_UPGRADE_STONE := [4, 8]
const STORABLE := TYPES + TOOLS + WEAPON_VARIANTS

## Every kind with nothing in stock, to be copied.
static var _nothing := {}

static func base_item(item: String) -> String:
	return item.left(-2) if item in WEAPON_VARIANTS else item

static func weapon_level(item: String) -> int:
	if item in WEAPON_VARIANTS:
		return int(item.right(1))
	return 1 if WEAPON_DAMAGE.has(item) else 0

static func weapon_upgrade_cost(item: String) -> int:
	var level := weapon_level(item)
	if level == 0 or level > WEAPON_UPGRADE_STONE.size():
		return 0
	var next_item := "%s_%d" % [base_item(item), level + 1]
	return WEAPON_UPGRADE_STONE[level - 1] if next_item in WEAPON_VARIANTS else 0

static func melee_damage(item: String) -> float:
	return float(WEAPON_DAMAGE.get(base_item(item), 2.0)) * (1.0 + 0.25 * maxi(0, weapon_level(item) - 1))

static func is_weapon(item: String) -> bool:
	return item == "bow" or WEAPON_DAMAGE.has(base_item(item))

static func weapon_max_uses(item: String) -> int:
	return int(WEAPON_USES.get(base_item(item), 0))

static func stock_key(item: String, durability: int) -> String:
	return "%s@%d" % [item, durability] if durability > 0 and durability < weapon_max_uses(item) else item

static func stock_durability(key: String) -> int:
	return key.get_slice("@", 1).to_int()

static func stock_quantity(stock: Dictionary, item: String) -> int:
	var quantity := int(stock.get(item, 0))
	if weapon_max_uses(item) > 0:
		for key: String in stock:
			if key.begins_with(item + "@"):
				quantity += int(stock[key])
	return quantity

## Match withdraw_stock: take worn copies in key order, then pristine copies.
## Pristine tools need no extra data: the client knows their maximum uses.
static func next_stock_uses(stock: Dictionary) -> Dictionary:
	var next := {}
	for key: String in stock:
		if not key.contains("@") or int(stock[key]) <= 0:
			continue
		var item := key.get_slice("@", 0)
		if not next.has(item) and weapon_max_uses(item) > 0:
			next[item] = stock_durability(key)
	return next

static func stock_totals(stock: Dictionary) -> Dictionary:
	var totals := {}
	if stock.is_empty():
		return totals
	for key: String in stock:
		var item := key.get_slice("@", 0)
		if item in STORABLE:
			totals[item] = int(totals.get(item, 0)) + int(stock[key])
	return totals

static func empty_stock() -> Dictionary:
	if _nothing.is_empty():
		for kind in STORABLE:
			_nothing[kind] = 0
	return _nothing.duplicate()

static func count(items: Dictionary) -> int:
	var total := 0
	for key: String in items:
		if key.get_slice("@", 0) in STORABLE:
			total += int(items[key])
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
