extends RefCounted
## The temper of a resident: what they do in a raid, how they sit at the fire and what is written on their grave.
## The server gives a temper to everybody who has none, so that a village has people of every kind. Worlds made before
## that get theirs with the first step. Fighters of a clan have none.
## `volunteer` marks a brave resident who fights in this raid, `hides` one who has had enough. Both end with the raid.

const Clans = preload("res://scripts/clans.gd")
const Village = preload("res://scripts/lost_village.gd")

const COWARD := "coward"
const BRAVE := "brave"
const MERRY := "merry"
const GRUMPY := "grumpy"
const KIND := "kind"
const HENPECKED := "henpecked"
const BOSSY := "bossy"
## Those that anybody can get. The other two belong to one couple, see married_couple.gd.
const COMMON := [MERRY, COWARD, BRAVE, KIND, GRUMPY]
const KINDS := {
	COWARD: {"ru": "Трус", "en": "Coward",
		"about_ru": "Прячется раньше всех. Раненый дозорный с таким характером бросает пост.",
		"about_en": "Hides before everybody else. A wounded watchman of this temper leaves the post.",
		"epitaph_ru": "Страшно было, а остался человек с нами", "epitaph_en": "Afraid, yet stood with us"},
	BRAVE: {"ru": "Храбрец", "en": "Brave",
		"about_ru": "В набег не прячется, а дерётся рядом со стражей. Тяжело раненный отступает.",
		"about_en": "Fights beside the guards in a raid instead of hiding. Retreats when badly wounded.",
		"epitaph_ru": "Назад ни шагу", "epitaph_en": "Not one step back"},
	MERRY: {"ru": "Весельчак", "en": "Merry",
		"about_ru": "Шутит у костра, и дух у всей компании поднимается быстрее и выше.",
		"about_en": "Jokes at the fire, so everybody there cheers up faster and higher.",
		"epitaph_ru": "Без этих шуток у костра тихо", "epitaph_en": "The fire is quiet without those jokes"},
	GRUMPY: {"ru": "Ворчун", "en": "Grumpy",
		"about_ru": "Работает вечером дольше других, у костра сидит в стороне. В укрытие идёт шагом.",
		"about_en": "Works longer in the evening and sits apart at the fire. Walks to the shelter, never runs.",
		"epitaph_ru": "Ворчливый нрав, золотые руки", "epitaph_en": "Grumbled, but got the work done"},
	KIND: {"ru": "Добрая душа", "en": "Kind soul",
		"about_ru": "В набег бежит к раненому защитнику и поднимает его, если рядом нет врагов.",
		"about_en": "Runs to a wounded defender in a raid and lifts them when no enemy is near.",
		"epitaph_ru": "Помогала всем добрая душа", "epitaph_en": "A kind soul who helped everybody"},
	HENPECKED: {"ru": "Подкаблучник", "en": "Henpecked",
		"about_ru": "Жалуется на жену всем подряд, а сам от неё ни на шаг.",
		"about_en": "Complains about his wife to everybody and never leaves her side.",
		"epitaph_ru": "Любил жену и боялся её больше варваров", "epitaph_en": "Loved his wife and feared her more than raiders"},
	BOSSY: {"ru": "Гроза мужа", "en": "Terror of her husband",
		"about_ru": "На отдыхе устраивает мужу скандал. Бьёт половником, но не больно, и сама же мирится.",
		"about_en": "Makes a scene when they rest. The ladle does no harm, and she is the first to make up.",
		"epitaph_ru": "Строгая жена, большое сердце", "epitaph_en": "A strict wife with a big heart"},
}
## Calendar seconds before the raid at which people without weapons hide.
const HIDE_BEFORE := 35.0
const COWARD_HIDES_BEFORE := 80.0
const FLEE_SPEED := 4.0
const COWARD_SPEED := 4.7
const GRUMPY_SPEED := 2.6
## Shares of the full health at which a coward leaves the post and a volunteer the fight.
const COWARD_LEAVES := 0.45
const BRAVE_LEAVES := 0.5
const GRUMPY_OVERTIME := 45
const MERRY_COMFORT := 1.5
const MERRY_SPIRITS := 85.0

static func title(temper: String, language: String) -> String:
	return str(Clans.text(KINDS.get(temper, {}), "", language))

static func about(temper: String, language: String) -> String:
	return str(Clans.text(KINDS.get(temper, {}), "about", language))

static func epitaph(temper: String, language: String) -> String:
	return str(Clans.text(KINDS.get(temper, {}), "epitaph", language))

## Gives a temper to a newcomer and keeps the marks of the raid up to date.
static func tick(sim: RefCounted, id: String, npc: Dictionary) -> void:
	if npc.has("fighter"):
		return
	if not npc.has("temper"):
		npc.temper = _rarest(sim, id)
	var raid: Dictionary = sim.data.first_raid
	if raid.state != "active" or raid.owner != npc.owner:
		npc.erase("volunteer")
		npc.erase("hides")
		return
	if npc.has("hides") or npc.has("fort_stand"):
		return
	var share := float(npc.get("health", 100.0)) / float(npc.get("max_health", 100.0))
	match str(npc.temper):
		COWARD:
			if on_watch(npc) and share <= COWARD_LEAVES:
				npc.hides = true
		BRAVE:
			if on_watch(npc):
				npc.erase("volunteer")
			elif share <= BRAVE_LEAVES:
				npc.hides = true
				npc.erase("volunteer")
			elif not npc.has("volunteer") and Village.concerns(raid, npc):
				npc.volunteer = true

static func _rarest(sim: RefCounted, id: String) -> String:
	var have := {}
	for other: Dictionary in sim.data.npcs.values():
		var temper := str(other.get("temper", ""))
		have[temper] = int(have.get(temper, 0)) + 1
	var best := ""
	for index in COMMON.size():
		var temper: String = COMMON[posmod(id.hash() + index, COMMON.size())]
		if best.is_empty() or int(have.get(temper, 0)) < int(have.get(best, 0)):
			best = temper
	return best

## The duty of a watchman, given by a player.
static func on_watch(npc: Dictionary) -> bool:
	return npc.get("role") == "guard" or npc.get("task", {}).get("kind") == "guard"

## Whether the resident fights now: a watchman who has not lost heart, or a volunteer.
static func defends(npc: Dictionary) -> bool:
	return (npc.has("volunteer") or on_watch(npc)) and not npc.has("hides")

static func hides_before(npc: Dictionary) -> float:
	match str(npc.get("temper", "")):
		COWARD, HENPECKED:
			return COWARD_HIDES_BEFORE
		BRAVE:
			return 0.0
	return HIDE_BEFORE

static func flee_speed(npc: Dictionary) -> float:
	match str(npc.get("temper", "")):
		COWARD, HENPECKED:
			return COWARD_SPEED
		GRUMPY:
			return GRUMPY_SPEED
	return FLEE_SPEED

## Minutes that the resident works longer in the evening.
static func overtime(npc: Dictionary) -> int:
	return GRUMPY_OVERTIME if npc.get("temper", "") == GRUMPY else 0
