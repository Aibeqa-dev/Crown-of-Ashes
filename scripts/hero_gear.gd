extends RefCounted
## Armour, amulets and rings of a hero. The server applies the numbers, the client shows them and dresses the model.
## A hero record keeps what is worn in `gear`, slot by slot. The warm garment stays apart in `clothing`.

const SLOTS := ["head", "shoulders", "chest", "hands", "legs", "feet", "amulet", "ring_left", "ring_right"]
const SLOT_NAMES := {
	"head": ["Голова", "Head"], "shoulders": ["Плечи", "Shoulders"], "chest": ["Грудь", "Chest"],
	"hands": ["Руки", "Hands"], "legs": ["Ноги", "Legs"], "feet": ["Обувь", "Feet"],
	"amulet": ["Амулет", "Amulet"], "ring_left": ["Кольцо", "Ring"], "ring_right": ["Кольцо", "Ring"],
}
const RING_SLOTS := ["ring_left", "ring_right"]
## `armor` is the percentage of enemy damage that the piece takes away, `health` is in points.
## The rest are shares: a stronger blow, a faster step, stamina and warmth that are not spent.
const ITEMS := {
	"leather_helmet": {"slot": "head", "armor": 3, "warmth": 0.06},
	"leather_armor": {"slot": "chest", "armor": 7, "breath": 0.05},
	"leather_gloves": {"slot": "hands", "armor": 2, "damage": 0.03},
	"leather_greaves": {"slot": "legs", "armor": 4, "breath": 0.03},
	"leather_boots": {"slot": "feet", "armor": 2, "speed": 0.05},
	"iron_helmet": {"slot": "head", "armor": 6, "health": 5},
	"iron_pauldrons": {"slot": "shoulders", "armor": 5, "health": 5},
	"iron_armor": {"slot": "chest", "armor": 13, "health": 15},
	"iron_gloves": {"slot": "hands", "armor": 4, "damage": 0.05},
	"iron_greaves": {"slot": "legs", "armor": 8, "health": 5},
	"iron_boots": {"slot": "feet", "armor": 4, "health": 5},
	"wolf_mantle": {"slot": "shoulders", "armor": 2, "warmth": 0.30},
	"bear_cloak": {"slot": "shoulders", "armor": 4, "warmth": 0.55},
	"fang_amulet": {"slot": "amulet", "damage": 0.08},
	"herb_amulet": {"slot": "amulet", "health": 20},
	"might_ring": {"slot": "ring", "damage": 0.05},
	"swift_ring": {"slot": "ring", "speed": 0.05},
}
const STATS := ["armor", "health", "damage", "speed", "breath", "warmth"]
const STAT_TEXT := {
	"armor": ["защита %+d%%", "protection %+d%%"], "health": ["здоровье %+d", "health %+d"],
	"damage": ["урон %+d%%", "damage %+d%%"], "speed": ["скорость %+d%%", "speed %+d%%"],
	"breath": ["расход сил %+d%%", "stamina use %+d%%"], "warmth": ["потеря тепла %+d%%", "warmth loss %+d%%"],
}
## Whatever is worn, a blow keeps at least this share.
const MAX_ARMOR := 60.0

static func fits(item: String, slot: String) -> bool:
	if not ITEMS.has(item):
		return false
	var kind: String = ITEMS[item].slot
	return slot in RING_SLOTS if kind == "ring" else slot == kind

## Where the item goes. A ring takes a free hand first and then replaces the left one.
static func slot_for(item: String, worn: Dictionary) -> String:
	if not ITEMS.has(item):
		return ""
	var kind: String = ITEMS[item].slot
	if kind != "ring":
		return kind
	for slot: String in RING_SLOTS:
		if str(worn.get(slot, "")).is_empty():
			return slot
	return RING_SLOTS[0]

static func total(hero: Dictionary, stat: String) -> float:
	var sum := 0.0
	var worn: Dictionary = hero.get("gear", {})
	for item: String in worn.values():
		sum += float(ITEMS.get(item, {}).get(stat, 0.0))
	return sum

## The share of an enemy blow that gets through.
static func exposure(hero: Dictionary) -> float:
	return 1.0 - minf(total(hero, "armor"), MAX_ARMOR) / 100.0

## Keeps only known things in the slots where they belong, for example after a load.
static func cleaned(saved: Variant) -> Dictionary:
	var worn := {}
	if saved is Dictionary:
		for slot: String in SLOTS:
			var item: Variant = saved.get(slot)
			if item is String and fits(item, slot) and item not in worn.values():
				worn[slot] = item
	return worn

## A saved value that `cleaned` would not change.
static func valid(saved: Variant) -> bool:
	return saved is Dictionary and cleaned(saved) == saved

static func slot_name(slot: String, language: String) -> String:
	return SLOT_NAMES[slot][0 if language == "ru" else 1]

## What the piece gives, one line for each number.
static func lines(item: String, language: String) -> PackedStringArray:
	var result := PackedStringArray()
	var record: Dictionary = ITEMS.get(item, {})
	for stat: String in STATS:
		if record.has(stat):
			result.append(STAT_TEXT[stat][0 if language == "ru" else 1] % shown(stat, float(record[stat])))
	return result

## Shares turn into percent. What is spent more slowly is shown as a decrease.
static func shown(stat: String, amount: float) -> int:
	if stat in ["armor", "health"]:
		return roundi(amount)
	return roundi(amount * 100.0) * (-1 if stat in ["breath", "warmth"] else 1)
