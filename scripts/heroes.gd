extends RefCounted
## Levels and skills of a hero. The server applies the numbers, the client reads names and progress.
## A hero record keeps the experience in `xp` and the learned ranks in `skills`. Levels follow from the experience.

const Clans = preload("res://scripts/clans.gd")
const Gear = preload("res://scripts/hero_gear.gd")

const MAX_LEVEL := 10
## Experience for the second level. Every next level costs this much more than the one before.
const LEVEL_STEP := 60
const BASE_HEALTH := 100.0
## Ranks in a branch that open its active skill.
const MASTERY := 2

const XP := {
	"tree": 5, "rock": 5, "crop": 6, "building": 15, "fence": 2, "site": 20, "chest": 20, "place": 60, "rescue": 30,
	"animal": 6, "bear": 60, "warrior": 15, "brute": 25, "leader": 120, "engine": 60, "raid": 50, "raid_wave": 10, "event": 40,
}
## Heroes of one settlement who stand this close share the experience for a fallen foe.
const SHARE_RADIUS := 12.0
const SHARE := 0.5

const BRANCHES := {
	"warrior": {"ru": "Страж очага", "en": "Hearthguard", "color": Color("c8553b")},
	"ranger": {"ru": "Разведчик", "en": "Pathfinder", "color": Color("6f9e57")},
	"master": {"ru": "Староста", "en": "Village elder", "color": Color("cf9d43")},
}
## `gain` is what one rank adds. The descriptions show the sum of the learned ranks.
const SKILLS := {
	"might": {"branch": "warrior", "ranks": 3, "gain": 0.1, "ru": "Сила молота", "en": "Hammer arm",
		"about_ru": "Оружие бьёт сильнее на %d%%", "about_en": "Weapons hit %d%% harder"},
	"vigor": {"branch": "warrior", "ranks": 3, "gain": 15.0, "ru": "Дубовая стать", "en": "Heart of oak",
		"about_ru": "Здоровья больше на %d", "about_en": "%d more health"},
	"whirl": {"branch": "warrior", "ranks": 1, "ru": "Круг стали", "en": "Steel arc",
		"about_ru": "Круговой удар по всем врагам рядом, в полтора раза сильнее обычного", "about_en": "A sweeping blow at every foe nearby, half again as strong",
		"cooldown": 10.0, "stamina": 25.0, "radius": 2.4, "power": 1.5},
	"stride": {"branch": "ranger", "ranks": 3, "gain": 0.06, "ru": "Лисья поступь", "en": "Fox tread",
		"about_ru": "Шаг и бег быстрее на %d%%", "about_en": "Walk and run %d%% faster"},
	"breath": {"branch": "ranger", "ranks": 3, "gain": 0.12, "ru": "Второе дыхание", "en": "Second wind",
		"about_ru": "Бег, удары и добыча тратят на %d%% меньше сил", "about_en": "Running, blows and gathering take %d%% less stamina"},
	"dash": {"branch": "ranger", "ranks": 1, "ru": "Шаг сквозь дым", "en": "Smoke step",
		"about_ru": "Бросок в сторону движения. Во время него герой неуязвим", "about_en": "A burst in the direction of movement. Nothing can hurt the hero during it",
		"cooldown": 5.0, "stamina": 18.0, "speed": 12.0, "seconds": 0.28},
	"bounty": {"branch": "master", "ranks": 3, "gain": 0.2, "ru": "Глаз рудознатца", "en": "Prospector’s eye",
		"about_ru": "Деревья и залежи дают больше на %d%%", "about_en": "Trees and deposits give %d%% more"},
	"builder": {"branch": "master", "ranks": 3, "gain": 0.25, "ru": "Сноровка зодчего", "en": "Mason’s touch",
		"about_ru": "Герой строит и чинит быстрее на %d%%", "about_en": "The hero builds and repairs %d%% faster"},
	"rally": {"branch": "master", "ranks": 1, "ru": "Зов очага", "en": "Hearth call",
		"about_ru": "Лечит героя, союзников и охрану рядом на 35 и поднимает мораль", "about_en": "Heals the hero, allies and guards nearby by 35 and lifts morale",
		"cooldown": 40.0, "stamina": 20.0, "radius": 7.0, "healing": 35.0, "morale": 10.0},
}
## Active skills with the key binding that uses them.
const ACTIVE := {"dash": "skill_dash", "whirl": "skill_whirl", "rally": "skill_rally"}

static func xp_for(level: int) -> int:
	return LEVEL_STEP * level * (level - 1) / 2

static func level(hero: Dictionary) -> int:
	var experience := int(hero.get("xp", 0))
	var reached := 1
	while reached < MAX_LEVEL and experience >= xp_for(reached + 1):
		reached += 1
	return reached

## Experience gathered since the current level and the amount that the next one needs. The last level needs nothing.
static func progress(hero: Dictionary) -> Vector2i:
	var reached := level(hero)
	if reached >= MAX_LEVEL:
		return Vector2i.ZERO
	return Vector2i(int(hero.get("xp", 0)) - xp_for(reached), LEVEL_STEP * reached)

static func rank(hero: Dictionary, skill: String) -> int:
	return int(hero.get("skills", {}).get(skill, 0))

static func points(hero: Dictionary) -> int:
	var spent := 0
	for skill: String in SKILLS:
		spent += rank(hero, skill)
	return maxi(0, level(hero) - 1 - spent)

## Ranks of the passive skills in a branch.
static func mastery(hero: Dictionary, branch: String) -> int:
	var total := 0
	for skill: String in SKILLS:
		if SKILLS[skill].branch == branch and not ACTIVE.has(skill):
			total += rank(hero, skill)
	return total

## Empty if the hero can learn the next rank now, otherwise the reason.
static func learn_problem(hero: Dictionary, skill: String) -> String:
	if not SKILLS.has(skill):
		return "denied"
	if rank(hero, skill) >= int(SKILLS[skill].ranks):
		return "skill_learned"
	if ACTIVE.has(skill) and mastery(hero, SKILLS[skill].branch) < MASTERY:
		return "skill_locked"
	return "" if points(hero) > 0 else "skill_points"

## Sum of the learned ranks. Residents and guards have no skills, so they get zero.
static func gain(actor: Dictionary, skill: String) -> float:
	return rank(actor, skill) * float(SKILLS[skill].gain)

static func max_health(hero: Dictionary) -> float:
	return BASE_HEALTH + gain(hero, "vigor") + Gear.total(hero, "health")

## Repairs values of a loaded world, for example skills that no longer exist.
static func restore(hero: Dictionary) -> void:
	hero.xp = maxi(0, int(hero.get("xp", 0)))
	var saved: Variant = hero.get("skills")
	var skills := {}
	if saved is Dictionary:
		for skill: String in SKILLS:
			var learned: Variant = saved.get(skill, 0)
			if (learned is int or learned is float) and learned >= 1:
				skills[skill] = mini(int(learned), int(SKILLS[skill].ranks))
	hero.skills = skills
	if skills.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0) > level(hero) - 1:
		hero.skills = {}
	hero.gear = Gear.cleaned(hero.get("gear"))
	hero.max_health = max_health(hero)
	hero.health = minf(float(hero.health), hero.max_health)

static func title(skill: String, language: String) -> String:
	return str(Clans.text(SKILLS.get(skill, {}), "", language))

## Describes the skill at a rank. An unlearned skill shows what the first rank gives.
static func about(skill: String, learned: int, language: String) -> String:
	var record: Dictionary = SKILLS[skill]
	var text := str(Clans.text(record, "about", language))
	if not record.has("gain"):
		return text
	var amount := float(record.gain) * maxi(1, learned)
	return text % roundi(amount if amount >= 1.0 else amount * 100.0)
