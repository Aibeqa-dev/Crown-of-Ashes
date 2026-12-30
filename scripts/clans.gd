extends RefCounted
## The clans a settlement can join. The server applies the numbers, the client reads the names and colors.

const BASE_RESIDENTS := 8
const FIGHTER_COST := {"wood": 8, "stone": 6, "rope": 2}
## Raids the settlement has to repel before it may keep the first, second and third fighter.
const FIGHTER_RENOWN := [0, 2, 4]
const FIGHTER_REST_HEALING := 3.0

const CLANS := {
	"oakwood": {
		"ru": "Дети Кроны", "en": "Kin of the Bough", "color": Color("5f8f45"), "crest": "oak",
		"motto_ru": "Наш кров там, где сплелись ветви.", "motto_en": "Our roof is where the branches meet.",
		"perks_ru": ["Срубленное дерево даёт в полтора раза больше брёвен", "Стройка идёт на четверть быстрее"],
		"perks_en": ["Felled trees give half again as many logs", "Construction is a quarter faster"],
		"logs": 1.5, "building": 1.25,
	},
	"emberforge": {
		"ru": "Братство Искры", "en": "Ember Brethren", "color": Color("b9482c"), "crest": "hammer",
		"motto_ru": "От угля к клинку, от клинка к победе.", "motto_en": "From coal to blade, from blade to victory.",
		"perks_ru": ["Оружие героя и охраны бьёт на пятую часть сильнее", "Улучшение оружия требует вдвое меньше камня"],
		"perks_en": ["Weapons of heroes and guards hit a fifth harder", "Weapon upgrades need half the stone"],
		"damage": 1.2, "upgrade_stone": 0.5,
	},
	"stillford": {
		"ru": "Речной Союз", "en": "River Pact", "color": Color("3f87a0"), "crest": "river",
		"motto_ru": "Два берега, одна дорога.", "motto_en": "Two banks, one road.",
		"perks_ru": ["Герой голодает на треть медленнее", "Грядка даёт на одно растение больше", "В поселении могут жить 10 человек вместо 8"],
		"perks_en": ["Heroes get hungry a third slower", "Gardens yield one more plant", "The settlement can house 10 people instead of 8"],
		"hunger": 0.67, "crop": 1, "residents": 10,
	},
	"greycliff": {
		"ru": "Стражи Кряжа", "en": "Ridge Wardens", "color": Color("c79a3c"), "crest": "cliff",
		"motto_ru": "Здесь кончается путь врага.", "motto_en": "Here our enemy’s road ends.",
		"perks_ru": ["Серые Плащи ломают постройки на треть медленнее", "Герой и охрана получают от Серых Плащей на пятую часть меньше урона"],
		"perks_en": ["Greycloaks wreck buildings a third slower", "Heroes and guards take a fifth less damage from Greycloaks"],
		"structure_damage": 0.67, "raid_damage": 0.8,
	},
}
## `body` names a model in art/ash/people, `weapon` is what the fighter carries.
const FIGHTERS := {
	"oakwood": {
		"ru": "Дозорный кроны", "en": "Bough Sentinel", "body": "archer", "weapon": "bow",
		"about_ru": "Бьёт из лука издалека.", "about_en": "Shoots from a distance.",
		"health": 110.0, "damage": 15.0, "interval": 1.5, "reach": 8.0, "speed": 3.4,
	},
	"emberforge": {
		"ru": "Кузнец искры", "en": "Ember Smith", "body": "smith", "weapon": "hammer",
		"about_ru": "Тяжёлый удар задевает и тех, кто стоит рядом с целью.", "about_en": "Heavy blows also catch foes beside the target.",
		"health": 150.0, "damage": 30.0, "interval": 1.7, "speed": 2.9, "splash": 0.5,
	},
	"stillford": {
		"ru": "Лекарь переправы", "en": "Ford Healer", "body": "medic", "weapon": "spear",
		"about_ru": "Сражается копьём и лечит своих вокруг себя.", "about_en": "Fights with a spear and heals allies nearby.",
		"health": 130.0, "damage": 14.0, "interval": 1.0, "speed": 3.2, "healing": 4.0,
	},
	"greycliff": {
		"ru": "Клятвенный щит", "en": "Oathshield", "body": "swordsman", "weapon": "iron_sword",
		"about_ru": "Отвлекает Серых Плащей на себя и держит удар дольше всех.", "about_en": "Draws Greycloaks away from others and outlasts everyone.",
		"health": 220.0, "damage": 18.0, "interval": 1.1, "speed": 3.0, "armor": 0.6, "taunt": true,
	},
}
const FIGHTER_NAMES := ["Ветран", "Острен", "Витослав", "Лютобор", "Бурей", "Северин"]
const HEALING_RADIUS := 5.0
const SPLASH_RADIUS := 1.7
## How far a fighter leaves their place to meet a raid. Ordinary guards stay closer.
const FIGHTER_PURSUIT := 18.0

static func valid(id: Variant) -> bool:
	return id is String and CLANS.has(id)

static func bonus(id: String, perk: String, fallback := 1.0) -> float:
	return float(CLANS.get(id, {}).get(perk, fallback))

static func color(id: String) -> Color:
	return CLANS[id].color if CLANS.has(id) else Color.WHITE

static func text(record: Dictionary, field: String, language: String) -> Variant:
	var suffix := "ru" if language == "ru" else "en"
	return record.get(suffix if field.is_empty() else field + "_" + suffix, "")

static func title(id: String, language: String) -> String:
	return str(text(CLANS.get(id, {}), "", language))

static func fighter_title(id: String, language: String) -> String:
	return str(text(FIGHTERS.get(id, {}), "", language))

## How many repelled raids bring the next fighter, or 0 when the whole clan has come.
static func next_renown(repelled: int) -> int:
	for needed: int in FIGHTER_RENOWN:
		if needed > repelled:
			return needed
	return 0

static func fighter_limit(repelled: int) -> int:
	return FIGHTER_RENOWN.filter(func(needed: int) -> bool: return repelled >= needed).size()
