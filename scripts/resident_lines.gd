extends Node3D
## Residents say what suits their temper: when they run for cover, take up arms, help the wounded or meet a hero.
## Asylbek and Gulzhan have words of their own, see couple_lines.gd. The words hang over their heads.
## Only snapshots are read here. The quarrel follows the server, so everybody sees it. Greetings are for the own hero.

const Couple = preload("res://scripts/married_couple.gd")
const Family = preload("res://scripts/couple_lines.gd")
const Lines = preload("res://scripts/hero_lines.gd")
const Rescuers = preload("res://scripts/resident_rescuers.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Tempers = preload("res://scripts/tempers.gd")

const SHOWN_SECONDS := 3.6
const FLIGHT_SECONDS := 2.2
const LIFT := 0.5
const MOST_LABELS := 4
## When everybody runs, only so many shout at once.
const MOST_SHOUTS := 2
const LINE_WIDTH := 560.0
const GREETING_REACH := 2.6
const GREETING_AGAIN := 75.0
const GREETING_PAUSE := 7.0
## Asylbek speaks freely when his wife is farther away than this.
const EARSHOT := 6.0
const OUTDOORS := ["seeking_shelter", "shelter_unreachable"]
## Russian, then English. A man and a woman can both say them.
const FLIGHT := {
	Tempers.COWARD: [["Мама! Они идут!", "Mother! They are coming!"], ["Меня здесь нет! Меня нет!", "I'm not here! I'm not here!"],
		["Закройте дверь! За мной!", "Shut the door! Behind me!"]],
	Tempers.MERRY: [["Гости к нам, а пирогов-то нет!", "Guests, and we have no pies!"], ["Кто последний, тот варвару кум!", "The last one is a raider's cousin!"]],
	Tempers.GRUMPY: [["Опять бегать. Нет уж, пешком дойду.", "Running again? No, I'll walk."], ["Поужинать не дадут спокойно.", "Can't even have supper in peace."]],
	Tempers.KIND: [["Скорее в дом! Никого не забыли?", "Quick, inside! Is everybody here?"], ["Держитесь там, родные!", "Hold on out there, dear ones!"]],
}
const DESERTS := [["Хватит с меня! Я жить хочу!", "Enough! I want to live!"], ["Держите строй… без меня!", "Hold the line… without me!"]]
const TO_ARMS := [["Прятаться? Ещё чего!", "Hide? No way!"], ["Я с вами! Где тут варвары?", "I'm with you! Where are the raiders?"], ["Это наш дом! Назад ни шагу!", "This is our home! Not one step back!"]]
const RETREATS := [["Ещё вернусь! Перевяжусь только…", "I'll be back! Just a bandage…"], ["Царапина… большая царапина.", "A scratch… a big scratch."]]
const HELPS := [["Держись, я уже бегу!", "Hold on, I'm coming!"], ["Дай руку. Вот так, вставай.", "Give me your hand. There, get up."]]
const RELIEF := {
	Tempers.COWARD: [["Ушли? Точно ушли?", "Are they gone? Really gone?"]],
	Tempers.BRAVE: [["И это всё? Приходите ещё!", "Is that all? Come again!"]],
	Tempers.MERRY: [["Живы! Значит, вечером шутим!", "Alive! So there will be jokes tonight!"]],
	Tempers.GRUMPY: [["Натоптали. А убирать кому?", "What a mess. And who cleans it up?"]],
	Tempers.KIND: [["Все целы? Давайте перевяжу.", "Is everybody whole? Let me see the wounds."]],
	Tempers.HENPECKED: [["Гульжан цела? Слава небу!", "Is Gulzhan safe? Thank heavens!"]],
	Tempers.BOSSY: [["Асылбек, живой? Иди сюда, обниму!", "Asylbek, alive? Come here, let me hug you!"]],
}
const GREETINGS := {
	Tempers.COWARD: [["Тихо сегодня. Слишком тихо…", "It's quiet today. Too quiet…"], ["Ты ведь рядом будешь, если что?", "You'll be near if something happens?"],
		["Там в кустах кто-то есть!", "There is somebody in the bushes!"]],
	Tempers.BRAVE: [["Пусть приходят. Встретим!", "Let them come. We'll meet them!"], ["Дай меч, и стена не нужна.", "Give me a sword and we need no wall."],
		["Скучно без драки.", "It's dull without a fight."]],
	Tempers.MERRY: [["Вид у тебя, будто варвар приснился!", "You look as if you dreamed of a raider!"], ["Работа не волк, а волки вон они.", "Work is no wolf. The wolves are over there."],
		["Улыбнись, корона не упадёт!", "Smile, your crown won't fall off!"]],
	Tempers.GRUMPY: [["Чего тебе? Дел полно.", "What do you want? I'm busy."], ["Раньше и дрова были суше.", "Even the firewood used to be drier."],
		["Ходят тут, землю топчут.", "Walking around, trampling the ground."]],
	Tempers.KIND: [["Поешь с дороги, исхудаешь ведь.", "Eat something, you'll waste away."], ["Береги себя там, за стеной.", "Take care of yourself beyond the wall."],
		["Хорошо, что ты с нами.", "I'm glad you are with us."]],
}

var _entities: Dictionary
## Called as strike.call(wife, husband) with their entities when the ladle falls.
var _strike: Callable
var _column := 0
var _raid := false
var _clock := 0.0
var _own := ""
var _greet_at := 5.0
var _people: Dictionary[String, Dictionary] = {}
var _said: Dictionary[String, Dictionary] = {}
var _spare: Array[Label3D] = []
var _rng := RandomNumberGenerator.new()

func setup(entities: Dictionary, strike: Callable) -> void:
	_entities = entities
	_strike = strike
	_rng.randomize()

func observe(frame: Dictionary, own_id: String, language: String) -> void:
	_own = "players:" + own_id
	_column = Family.column(language)
	var raid: bool = frame.get("raid", {}).get("state") == "active"
	var over := _raid and not raid
	_raid = raid
	var npcs: Dictionary = frame.get("npcs", {})
	for id: String in _people.keys():
		if not npcs.has(id):
			_people.erase(id)
	for id: String in npcs:
		_watch(id, npcs[id])
	if over:
		_say_one_of(RELIEF)

func _watch(id: String, data: Dictionary) -> void:
	var known: bool = _people.has(id)
	var person: Dictionary = _people.get_or_add(id, {"status": "", "spat": [], "volunteer": false, "next": 0.0, "last": -1})
	var status: String = data.get("job_status", "")
	var volunteer: bool = data.get("volunteer", false)
	person.temper = data.get("temper", "")
	person.persona = data.get("persona", "")
	person.data = data
	if data.has("spat"):
		_quarrel(id, person, data.spat)
	if known:
		if volunteer and not person.volunteer:
			_say(id, _pick(person, TO_ARMS))
		elif status != person.status and status in OUTDOORS and person.status not in OUTDOORS:
			if person.volunteer:
				_say(id, _pick(person, RETREATS))
			elif data.get("role", "") == "guard" or person.status == "defending":
				_say(id, _pick(person, DESERTS))
			elif not person.persona.is_empty():
				# She shouts first, and he answers.
				_say(id, _pick(person, Family.FLIGHT[person.persona]), FLIGHT_SECONDS, FLIGHT_SECONDS if person.persona == Couple.ASYLBEK else 0.0)
			elif FLIGHT.has(person.temper) and _said.size() < MOST_SHOUTS:
				_say(id, _pick(person, FLIGHT[person.temper]))
		elif status != person.status and status == Rescuers.HELPING:
			_say(id, HELPS[0])
		elif status == Rescuers.HELPING and data.get("working", false) and not person.get("lifting", false):
			_say(id, HELPS[1])
	person.lifting = data.get("working", false)
	person.status = status
	person.volunteer = volunteer

## The server tells which line of the quarrel it is. Whoever comes into sight in the middle hears the current one.
func _quarrel(id: String, person: Dictionary, spat: Array) -> void:
	if spat == person.spat:
		return
	person.spat = spat
	if int(spat[1]) < 0 or int(spat[0]) >= Family.QUARRELS.size() or int(spat[1]) >= Family.QUARRELS[spat[0]].size():
		return
	var line: Array = Family.QUARRELS[spat[0]][spat[1]]
	if person.persona != (Couple.GULZHAN if line[Family.SPEAKER] == Family.WIFE else Couple.ASYLBEK):
		return
	_say(id, [line[Family.RU], line[Family.EN]], Couple.LINE_SECONDS)
	if line[Family.BLOW]:
		var husband: Dictionary = _entities.get("npcs:" + _find(Couple.ASYLBEK), {})
		if _entities.has("npcs:" + id) and not husband.is_empty():
			_strike.call(_entities["npcs:" + id], husband)

func quarrels() -> bool:
	return _people.values().any(func(person: Dictionary) -> bool: return person.status == Couple.SPAT)

func advance(delta: float, zoom: float) -> void:
	_clock += delta
	for id: String in _said.keys():
		_show(id, delta, zoom)
	if _clock >= _greet_at:
		_greet_at = _clock + 0.5
		if not _raid:
			_greet()

func _greet() -> void:
	var hero: Dictionary = _entities.get(_own, {})
	if hero.is_empty():
		return
	for id: String in _people:
		var person: Dictionary = _people[id]
		var entity: Dictionary = _entities.get("npcs:" + id, {})
		if entity.is_empty() or _clock < float(person.next) or person.status in Routine.STATUSES or person.status == Couple.SPAT \
				or person.status in OUTDOORS or entity.target.distance_to(hero.target) > GREETING_REACH:
			continue
		var words := _greeting(id, person)
		if words.is_empty():
			continue
		person.next = _clock + GREETING_AGAIN
		_greet_at = _clock + GREETING_PAUSE
		_say(id, _pick(person, words))
		return

func _greeting(id: String, person: Dictionary) -> Array:
	var persona: String = person.persona
	if persona.is_empty():
		return GREETINGS.get(person.temper, [])
	if person.data.get("widowed", false):
		return Family.WIDOWED[persona]
	if person.data.get("refugee", false):
		return Family.AT_GATE[persona]
	if persona == Couple.GULZHAN:
		return Family.GULZHAN_GREETS
	var wife: Dictionary = _entities.get("npcs:" + _find(Couple.GULZHAN), {})
	var near: bool = not wife.is_empty() and wife.target.distance_to(_entities["npcs:" + id].target) <= EARSHOT
	return Family.PRAISE if near else Family.COMPLAINTS

func _find(persona: String) -> String:
	for id: String in _people:
		if _people[id].persona == persona:
			return id
	return ""

## The raid is over. One of those in sight says what everybody feels.
func _say_one_of(words: Dictionary) -> void:
	var ids := _people.keys().filter(func(id: String) -> bool: return words.has(_people[id].temper) and _entities.has("npcs:" + id))
	if not ids.is_empty():
		var id: String = ids[_rng.randi() % ids.size()]
		_say(id, _pick(_people[id], words[_people[id].temper]))

## Nobody says the same thing twice in a row.
func _pick(person: Dictionary, words: Array) -> Array:
	var pick := _rng.randi() % words.size()
	if words.size() > 1 and pick == int(person.last):
		pick = (pick + 1) % words.size()
	person.last = pick
	return words[pick]

func _say(id: String, words: Array, seconds := SHOWN_SECONDS, wait := 0.0) -> void:
	if not _said.has(id):
		if _said.size() >= MOST_LABELS:
			return
		_said[id] = {"label": _spare.pop_back() if not _spare.is_empty() else _new_label()}
	var speech: Dictionary = _said[id]
	speech.left = seconds
	speech.shown = seconds
	speech.wait = wait
	speech.label.text = words[_column]

## The words over somebody's head right now, or nothing.
func spoken(id: String) -> String:
	return _said[id].label.text if _said.has(id) and _said[id].wait <= 0.0 else ""

func _new_label() -> Label3D:
	var label := Lines.new_label()
	label.name = "ResidentLine"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.width = LINE_WIDTH
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.hide()
	add_child(label)
	return label

func _show(id: String, delta: float, zoom: float) -> void:
	var speech: Dictionary = _said[id]
	var label: Label3D = speech.label
	var entity: Dictionary = _entities.get("npcs:" + id, {})
	if speech.wait > 0.0 and not entity.is_empty():
		speech.wait -= delta
		label.hide()
		return
	speech.left -= delta
	if speech.left <= 0.0 or entity.is_empty():
		label.hide()
		_spare.append(label)
		_said.erase(id)
		return
	label.position = entity.node.position + Vector3.UP * (float(entity.stand_name_height) + LIFT)
	label.pixel_size = zoom * Lines.PIXEL
	label.modulate.a = clampf(minf(speech.left, speech.shown - speech.left + 0.1) / Lines.FADE_SECONDS, 0.0, 1.0)
	label.show()
