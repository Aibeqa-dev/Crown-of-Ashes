extends Node3D
## Residents at the evening fire eat, listen and talk, see resident_routine.gd. Their words hang over their heads.
## Only snapshots are read here, so the server and the network know nothing about it.

const Motion = preload("res://scripts/snow_motion_3d.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Lines = preload("res://scripts/hero_lines.gd")
const Tempers = preload("res://scripts/tempers.gd")

## What a person does changes every few seconds, for everybody at another moment and in all games at the same one.
const TURN_SECONDS := 6.0
const FIRST_WORD := 2.5
const PAUSE := Vector2(3.5, 8.0)
const ANSWER := 0.6
const SHOWN_SECONDS := 3.4
const LIFT := 0.3
## Now and then somebody hums a tune, and the others laugh at a word. After a hard raid they sit in silence.
const TUNE_PAUSE := Vector2(28.0, 55.0)
const TUNE_SECONDS := 19.0
const LAUGH_CHANCE := 0.4
## People of one fire hear each other.
const COMPANY := 7.0
## A remark and the answer: Russian, then English. Everybody can say them, man or woman.
const TALKS := [
	[["Тихий вечер.", "Лишь бы и ночь прошла тихо."], ["A quiet evening.", "May the night be quiet too."]],
	[["Что в котелке?", "Что собрали, то и в котелке."], ["What's in the pot?", "Whatever we gathered."]],
	[["Спина гудит после работы.", "У огня пройдёт."], ["My back aches after work.", "The fire will help."]],
	[["Завтра опять ни свет ни заря.", "Зато дело спорится."], ["Up before dawn again tomorrow.", "But the work goes well."]],
	[["Слышно волков за рекой.", "Пусть там и остаются."], ["Wolves are howling over the river.", "Let them stay there."]],
	[["Стены бы ещё повыше.", "Повыше и покрепче."], ["The walls should be higher.", "Higher and stronger."]],
	[["Дома-то как хорошо.", "Да, теперь это дом."], ["It's good to be home.", "Yes, this is home now."]],
	[["Хорошо сидим.", "Подкинь-ка дров."], ["This is nice.", "Put some wood on."]],
]
## What a person of this temper begins with. Anybody can answer.
const TEMPER_TALKS := {
	Tempers.MERRY: [
		[["Знаете, почему варвары злые? Каша без соли!", "Ха! Послать им соли, что ли?"], ["Know why raiders are angry? No salt in the porridge!", "Ha! Shall we send them some?"]],
		[["Свинья вчера на меня смотрела. С жалостью.", "Она в людях разбирается!"], ["The pig looked at me yesterday. With pity.", "She knows people!"]],
		[["Кто громче храпит, тот ночью и сторожит!", "Тогда варвары к нам и не сунутся."], ["The loudest snorer keeps the watch!", "Then no raider will come near."]],
	],
	Tempers.COWARD: [
		[["А вдруг они ночью придут?", "Спи. Стража не спит."], ["What if they come at night?", "Sleep. The guards are awake."]],
		[["Вы слышали? Ветка хрустнула!", "Это я дрова ломаю."], ["Did you hear? A branch snapped!", "It's me, breaking firewood."]],
	],
	Tempers.BRAVE: [
		[["В следующий раз сам вожак от нас побежит!", "Ты только голову береги."], ["Next time their chief will run from us!", "Just mind your head."]],
		[["Шрам украшает.", "Два шрама тоже хватит."], ["A scar looks good.", "Two are enough, though."]],
	],
	Tempers.GRUMPY: [
		[["Дым, как всегда, в мою сторону.", "Так пересядь к нам поближе!"], ["The smoke always comes my way.", "Then come and sit closer!"]],
		[["Шумите тут. Завтра вставать.", "И тебе доброго вечера."], ["So much noise. We rise early.", "Good evening to you too."]],
	],
	Tempers.KIND: [
		[["Кому добавки? Не стесняйтесь.", "Мне! И погуще."], ["Who wants more? Don't be shy.", "Me! The thick part."]],
		[["Замёрзли? Возьмите моё одеяло.", "Золотая ты душа."], ["Are you cold? Take my blanket.", "You have a heart of gold."]],
	],
	Tempers.HENPECKED: [
		[["Жена сегодня только раз ударила. Любит!", "Счастливый ты человек."], ["My wife hit me only once today. That's love!", "You are a lucky man."]],
		[["Суп у моей Гульжан лучший на свете!", "И рука самая тяжёлая."], ["My Gulzhan makes the best soup in the world!", "And has the heaviest hand."]],
	],
	Tempers.BOSSY: [
		[["Мой-то сегодня сам дров принёс!", "Чудеса! Не заболел?"], ["Mine brought firewood by himself today!", "A miracle! Is he ill?"]],
		[["Ворчу на него, а без него тоскливо.", "Все мы так."], ["I grumble at him, yet I miss him when he's gone.", "So do we all."]],
	],
}
const TEMPER_CHANCE := 0.55
const MERRY_LAUGH := 0.85
const WINTER_TALKS := [
	[["Ну и мороз.", "Двигайся ближе к огню."], ["What a frost.", "Come closer to the fire."]],
	[["Дров до весны хватит?", "Если беречь, хватит."], ["Will the firewood last till spring?", "If we are careful."]],
]

var _entities: Dictionary
var _voices: RefCounted
var _column := 0
var _winter := false
var _mourning := false
## Everybody falls silent and looks on while a married couple quarrels, see resident_lines.gd.
var hushed := false
var _tempers: Dictionary[String, String] = {}
var _by_merry := false
var _tune_in := 9.0
var _tune_left := 0.0
var _clock := 0.0
var _next := FIRST_WORD
var _speaker := ""
var _answer := {}
var _left := 0.0
var _seated: Dictionary[String, bool] = {}
var _label: Label3D
var _last := -1
var _rng := RandomNumberGenerator.new()

func setup(entities: Dictionary, voices: RefCounted) -> void:
	_entities = entities
	_voices = voices
	_rng.randomize()

static func clip_of(id: String, time: float, mourning := false, temper := "") -> StringName:
	if mourning:
		return Motion.SIT
	var turn := floori(time / TURN_SECONDS + float(posmod(id.hash(), 100)) / 100.0)
	var turns := posmod(hash([id, turn]), 5)
	if temper == Tempers.MERRY and turns == 4:
		return Motion.TALK
	if temper == Tempers.GRUMPY and turns == 3:
		return Motion.SIT
	match turns:
		0, 1:
			return Motion.EAT
		2, 3:
			return Motion.TALK
	return Motion.SIT

func observe(frame: Dictionary, language: String) -> void:
	_column = 0 if language == "ru" else 1
	_winter = Calendar.is_winter(float(frame.get("calendar_time", 0.0)))
	_mourning = frame.get("mourning", false)
	_tempers.clear()
	for id: String in frame.get("npcs", {}):
		_tempers["npcs:" + id] = frame.npcs[id].get("temper", "")

## The words over somebody's head right now, or nothing.
func spoken() -> String:
	return _label.text if _left > 0.0 else ""

func advance(delta: float, zoom: float) -> void:
	_clock += delta
	_tune_in -= delta
	_tune_left -= delta
	if _left > 0.0:
		_left -= delta
		_show(zoom)
	if _clock < _next:
		return
	_next = _clock + 0.5
	var before := _seated
	_seated = {}
	for key: String in _entities:
		if key.begins_with("npcs:") and _entities[key].labor in Motion.SEATED:
			_seated[key] = true
	if _mourning or hushed:
		_answer = {}
		return
	if not _answer.is_empty():
		if _seated.has(_answer.by):
			_say(_answer.by, _answer.text)
			if _rng.randf() < (MERRY_LAUGH if _by_merry else LAUGH_CHANCE) and _tune_left <= 0.0:
				_voices.laugh(_entities[_answer.by].target, SHOWN_SECONDS * 0.7)
		_answer = {}
		_next = _clock + SHOWN_SECONDS + _rng.randf_range(PAUSE.x, PAUSE.y)
		return
	if _seated.size() < 2:
		return
	if not before.is_empty():
		for key: String in _seated:
			if not before.has(key):
				_voices.hail(_entities[key])
				_next = _clock + FIRST_WORD
				return
	var people := _seated.keys()
	if _tune_in <= 0.0:
		_tune_in = TUNE_SECONDS + _rng.randf_range(TUNE_PAUSE.x, TUNE_PAUSE.y)
		_tune_left = TUNE_SECONDS
		_voices.hum(_entities[people[_rng.randi() % people.size()]])
	var first: String = people[_rng.randi() % people.size()]
	# Somebody merry talks more than the others, and somebody grumpy less.
	if _tempers.get(first, "") not in [Tempers.MERRY, Tempers.HENPECKED]:
		var second: String = people[_rng.randi() % people.size()]
		if _tempers.get(first, "") == Tempers.GRUMPY or _tempers.get(second, "") == Tempers.MERRY:
			first = second
	var others := people.filter(func(key: String) -> bool:
		return key != first and _entities[key].target.distance_to(_entities[first].target) <= COMPANY)
	if others.is_empty():
		return
	var temper: String = _tempers.get(first, "")
	_by_merry = temper == Tempers.MERRY
	var talks: Array = TALKS + WINTER_TALKS if _winter else TALKS
	if TEMPER_TALKS.has(temper) and _rng.randf() < TEMPER_CHANCE:
		talks = TEMPER_TALKS[temper]
	var pick := _rng.randi() % talks.size()
	if pick == _last:
		pick = (pick + 1) % talks.size()
	_last = pick
	var words: Array = talks[pick][_column]
	_say(first, words[0])
	_answer = {"by": others[_rng.randi() % others.size()], "text": words[1]}
	_next = _clock + SHOWN_SECONDS + ANSWER

func _say(key: String, words: String) -> void:
	if not is_instance_valid(_label):
		_label = Lines.new_label()
		_label.name = "FiresideLine"
		add_child(_label)
	_speaker = key
	_label.text = words
	_left = SHOWN_SECONDS

func _show(zoom: float) -> void:
	var entity: Dictionary = _entities.get(_speaker, {})
	if entity.is_empty() or entity.labor not in Motion.SEATED:
		_left = 0.0
	_label.visible = _left > 0.0
	if _left <= 0.0:
		return
	_label.position = entity.node.position + Vector3.UP * (float(entity.stand_name_height) + LIFT)
	_label.pixel_size = zoom * Lines.PIXEL
	_label.modulate.a = clampf(minf(_left, SHOWN_SECONDS - _left + 0.1) / Lines.FADE_SECONDS, 0.0, 1.0)
