extends RefCounted

const NIGHTFALL := 22 * 60
## The great assault of the thirtieth day. It belongs to a day and not to a wave, so the raid itself says that it is one.
const FINAL := "final"
const SCRIPTED := {
	5: "berserkers", 10: "rams", 15: "mist", 20: "army",
	25: "fire", 30: "marshal", 35: "ladders", 40: "catapults", 45: "armored", 50: "bosses",
}
const LATE_EVENTS := ["fire", "mist", "ladders", "armored", "berserkers"]
const LATE_SIEGES := ["rams", "army", "catapults", "marshal", "bosses"]
const SPECIALISTS := {"berserkers": "berserker", "mist": "bowman", "fire": "arsonist", "ladders": "ladderman", "armored": "armored"}
const TEXT := {
	"final": ["Большой штурм", "The great assault", "Идут все вожди сразу, со всех сторон. Выстоите, и деревня победит.", "All the leaders come at once, from every side. Stand your ground, and the village wins."],
	"berserkers": ["Натиск берсерков", "Berserker onslaught", "Раненые берсерки ускоряют атаки.", "Wounded berserkers attack faster."],
	"rams": ["Великая осада", "Great siege", "Варвары ведут дополнительные тараны к воротам.", "Extra rams are headed for the gates."],
	"mist": ["Ночной туман", "Night mist", "Разожгите огни. В тумане будет труднее заметить лучников.", "Light the fires. Fog makes the archers harder to see."],
	"army": ["Кольцо осады", "Siege ring", "Серые Плащи окружают поселение с четырёх сторон.", "Greycloaks are closing in from four sides."],
	"fire": ["Факельный набег", "Torch raid", "Будет больше поджигателей. Прикройте деревянные здания.", "More arsonists are coming. Protect wooden buildings."],
	"marshal": ["Войско маршала", "Marshal’s army", "Армию поведёт ещё один вожак.", "An extra commander leads the army."],
	"ladders": ["Штурм со стен", "Ladder assault", "Варвары несут осадные лестницы. Проверяйте подходы к стенам.", "Raiders carry siege ladders. Watch the approaches to the walls."],
	"catapults": ["Каменный град", "Hail of stone", "Готовьтесь к обстрелу дополнительными катапультами.", "Prepare for fire from extra catapults."],
	"armored": ["Железный строй", "Iron ranks", "В первых рядах будет тяжёлая пехота.", "Heavy infantry will lead the attack."],
	"bosses": ["Сбор вожаков", "War council", "К осаде присоединится ещё один вожак.", "Another warlord will join the siege."],
}

static func kind(wave: int) -> String:
	if wave <= 50:
		return str(SCRIPTED.get(wave, ""))
	if wave % 10 == 0:
		return LATE_SIEGES[posmod(floori(float(wave - 60) / 10.0), LATE_SIEGES.size())]
	if wave % 5 == 0:
		return LATE_EVENTS[posmod(floori(float(wave - 55) / 10.0), LATE_EVENTS.size())]
	return ""

## What the raid of this wave is like. A great assault stays one whatever its wave.
static func of(wave: int, scenario := "") -> String:
	return FINAL if scenario == FINAL else kind(wave)

static func title(scenario: String, language: String) -> String:
	return TEXT.get(scenario, ["", "", "", ""])[0 if language == "ru" else 1]

static func warning(scenario: String, language: String) -> String:
	return TEXT.get(scenario, ["", "", "", ""])[2 if language == "ru" else 3]

static func minute(wave: int, ordinary: int) -> int:
	return NIGHTFALL if kind(wave) == "mist" else ordinary

static func extra_engines(wave: int, scenario := "") -> Array[String]:
	match of(wave, scenario):
		"rams", FINAL: return ["ram"]
		"catapults": return ["catapult", "catapult"]
		"army", "marshal", "bosses": return ["catapult"]
	return []
