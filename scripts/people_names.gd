extends RefCounted
## Names of everybody who can live in the village. They are Kazakh, written the way the game writes Асылбек and Гульжан.
## The leaders of the raids are strangers with northern names, see raid_bosses.gd.
## A name also tells a man from a woman: the clothes, the voice and the words of the farewell depend on it.

## Captives of the camps, one after another.
const CAPTIVES := ["Айгерим", "Темирлан", "Акмарал", "Кайрат", "Ботагоз", "Ерлан", "Айсулу", "Нурлан"]
## Refugees who come to the gate.
const REFUGEES := ["Айгуль", "Данияр", "Куралай", "Алмас", "Сауле", "Арман", "Махаббат", "Серик", "Жибек", "Санжар", "Динара", "Берик"]
## People who come back to the freed village.
const SETTLERS := ["Канат", "Маржан", "Толеген", "Шолпан"]
const TRADERS := ["Жомарт", "Бауржан", "Ермек", "Сакен", "Марат"]
const FIGHTERS := ["Батырхан", "Алпамыс", "Кобланды", "Арыстан", "Жолбарыс", "Ерасыл"]

const WOMEN := ["Айгерим", "Акмарал", "Ботагоз", "Айсулу", "Айгуль", "Куралай", "Сауле", "Махаббат", "Жибек", "Динара",
	"Маржан", "Шолпан", "Гульжан", "Меруерт", "Гульнар", "Дана", "Ляззат"]
## Other names are read by their ending, except these names of men.
const MEN := ["Савва", "Никита", "Илья", "Лука", "Фома", "Кузьма", "Данила", "Добрыня", "Гаврила", "Фока",
	"Savva", "Nikita", "Ilya", "Foma", "Luka"]

## Names that earlier versions gave to the same people. A man stays a man and a woman stays a woman.
const FORMER := {
	"Ивена": "Айгерим", "Твердис": "Темирлан", "Снежа": "Акмарал", "Рудан": "Кайрат",
	"Береслава": "Ботагоз", "Градомир": "Ерлан", "Ясена": "Айсулу", "Лавр": "Нурлан",
	"Мирослава": "Айгуль", "Ждан": "Данияр", "Веселина": "Куралай", "Богдан": "Алмас", "Забава": "Сауле", "Радим": "Арман",
	"Любава": "Махаббат", "Тихон": "Серик", "Услада": "Жибек", "Горазд": "Санжар", "Дарёна": "Динара", "Прохор": "Берик",
	"Боривой": "Канат", "Лесана": "Маржан", "Белогор": "Толеген", "Огнея": "Шолпан",
	"Лукьян": "Жомарт", "Пахом": "Бауржан", "Ермил": "Ермек", "Савва": "Сакен", "Фрол": "Марат",
	"Ветран": "Батырхан", "Острен": "Алпамыс", "Витослав": "Кобланды", "Лютобор": "Арыстан", "Бурей": "Жолбарыс", "Северин": "Ерасыл",
	"Яромир": "Батырхан", "Веслав": "Алпамыс", "Горд": "Кобланды", "Стоян": "Арыстан", "Ратмир": "Жолбарыс", "Богуслав": "Ерасыл",
	"Mira": "Меруерт", "Radek": "Кайрат", "Vera": "Гульнар", "Tarin": "Темирлан",
	"Darya": "Дана", "Ivar": "Ерлан", "Lada": "Ляззат", "Edwin": "Нурлан",
}

static func is_woman(person: String) -> bool:
	var name := person.get_slice(" ", 0)
	return name in WOMEN or name.right(1) in ["а", "я", "a"] and name not in MEN

## People of a saved world get their new names, the living and the dead. Heroes keep the names that their players chose.
static func restore(data: Dictionary) -> void:
	for group: String in ["npcs", "captives", "refugees"]:
		for person: Dictionary in data.get(group, {}).values():
			_rename(person)
	for grave: Dictionary in data.get("graves", []) + _lost(data, "first_raid"):
		_rename(grave)
	var lost := _lost(data, "chronicle")
	for index in lost.size():
		lost[index] = FORMER.get(lost[index], lost[index])

## Whom the record of a raid or of the whole game calls dead. Very old worlds have no such record.
static func _lost(data: Dictionary, key: String) -> Array:
	var record: Variant = data.get(key)
	return record.get("lost", []) if record is Dictionary else []

static func _rename(person: Dictionary) -> void:
	if FORMER.has(person.get("name")):
		person.name = FORMER[person.name]
