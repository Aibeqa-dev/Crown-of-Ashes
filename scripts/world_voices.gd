extends RefCounted
## Who speaks in the world, with whose voice and when. Everybody keeps one voice for life.
## Words are Russian, so in English the raiders only roar and the residents stay silent.

const Library = preload("res://scripts/sound_library.gd")
const Looks = preload("res://art/character_sprites.gd")

const RAIDERS := ["harry", "callum", "ivan"]
## Elshibek has five lines of his own, see elshibek.gd. The server says when they sound, so here he is silent.
const SILENT := ["elshibek"]
const BOSSES := {"boss_ulf": "ulf", "boss_ragna": "ragna", "boss_gundar": "gundar", "boss_morana": "morana"}
## The voices that a player picks from: three men and three women, in the order of the hero editor.
const HEROES := ["dmitry", "eugene", "gogi", "ann", "lumi", "elen"]
const HEROINES := ["ann", "lumi", "elen"]
## The lowest and the highest setting of a hero change the pitch by this factor.
const HERO_PITCH := 1.12
const MAN := "artyom"
const WOMAN := "elizaveta"
## Keep names from older worlds so rescued residents retain their voices.
const WOMEN := ["Ивена", "Снежа", "Береслава", "Ясена", "Лесана", "Огнея", "Mira", "Vera", "Darya", "Lada", "Мира", "Вера", "Дарья", "Лада", "Алёна", "Гульжан"]
const DB := {"death": 0.0, "hurt": -2.0, "roar": 0.0, "arrive": 3.0, "move": 2.0, "cheer": 1.0, "wounded": 1.0, "tired": 1.0, "hungry": 1.0, "dirty": 1.0}
## Two people never start to speak within this time. Cries of pain do not wait.
const SPEECH_GAP := 1.6
const RAID_CALLS := Vector2(3.5, 8.0)
const CALL_REACH := 15.0
## The heroes answer the alarm one after another.
const HUM_DB := -4.0
const LAUGH_DB := -6.0
const CHEER_DELAY := 3.4
const CHEER_GAP := 1.3
const FIGHT_REACH := 4.0
const GREETING_REACH := 2.3
const GREETING_AGAIN := 90.0
const SMALL_TALK := Vector2(35.0, 80.0)
const HURT_AGAIN := 1.5
const BOSS_HURT_AGAIN := 3.5

var _sounds: Node3D
var _entities: Dictionary
var _language := "ru"
var _own_id := ""
var _raid := false
var _winter := false
var _stormy := false
var _quiet := 0.0
var _raid_call := 1.0
var _talk := 20.0
var _greeting := 4.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()

func setup(sounds: Node3D, entities: Dictionary) -> void:
	_sounds = sounds
	_entities = entities
	_rng.randomize()

## The voice of an actor, or nothing for animals and engines.
static func voice_of(group: String, id: String, variant: String, data := {}) -> String:
	match group:
		"players":
			return HEROES[Looks.normalized(data.get("appearance", {})).voice]
		"npcs":
			return WOMAN if str(data.get("name", "")).get_slice(" ", 0) in WOMEN else MAN
		"bandits":
			return variant if variant in SILENT else BOSSES.get(variant, RAIDERS[posmod(id.hash(), RAIDERS.size())])
	return ""

static func pitch_of(appearance: Dictionary) -> float:
	return pow(HERO_PITCH, float(Looks.normalized(appearance).pitch) / 50.0 - 1.0)

## A cry of pain or death. It cuts into any speech.
func cry(entity: Dictionary, kind: String, delay := 0.0) -> void:
	if entity.spec in SILENT:
		return
	if kind == "hurt":
		if _clock - float(entity.get("cried_at", -INF)) < (BOSS_HURT_AGAIN if BOSSES.has(entity.spec) else HURT_AGAIN):
			return
		entity.cried_at = _clock
	_say(entity, kind, delay)

## A hero tells what troubles him. Returns false when somebody is speaking and he has to wait.
func complain(entity: Dictionary, kind: String) -> bool:
	if _quiet > 0.0:
		return false
	_say(entity, kind)
	return true

## A resident sits down at the fire and says hello to the others. Everybody does it once in an evening.
func hail(entity: Dictionary) -> void:
	if _language != "ru" or _raid or _quiet > 0.0 or _clock - float(entity.get("greeted_at", -INF)) < GREETING_AGAIN:
		return
	entity.greeted_at = _clock
	_say(entity, "greet")

## A wordless tune at the fire. It is quiet and does not keep the others from talking.
func hum(entity: Dictionary) -> void:
	if not _raid:
		_sounds.play_at(_line(_voice(entity), "hum"), entity.target, HUM_DB, _sounds.VOICE)

func laugh(place: Vector2, delay: float) -> void:
	if not _raid:
		_sounds.play_at("fireside-laugh", place, LAUGH_DB, _sounds.VOICE, delay)

## The same as in the world, for those who write the words over the head.
func voice_for(entity: Dictionary) -> String:
	return _voice(entity)

static func is_woman(voice: String) -> bool:
	return voice in HEROINES

func last_words(id: String, variant: String, place: Vector2, delay := 0.0) -> void:
	_sounds.play_at(_line(voice_of("bandits", id, variant), "death"), place, DB.death, _sounds.VOICE, delay)

func observe(previous: Dictionary, frame: Dictionary, own_id: String, language: String) -> void:
	_own_id = own_id
	_language = language
	var initial := previous.is_empty()
	var raid: bool = frame.get("raid", {}).get("state") == "active"
	if raid and not _raid and not initial:
		_speak_up("alarm", 1.2)
		_cheer(frame.get("players", {}))
	_raid = raid
	if not initial and _burning(frame) > _burning(previous):
		_speak_up("fire", 0.8)
	for entity: Dictionary in _entities.values():
		if entity.group == "bandits" and BOSSES.has(entity.spec):
			_observe_boss(entity, frame.get("bandits", {}).get(entity.id, {}), initial)

func advance(delta: float, focus: Vector2) -> void:
	_clock += delta
	_quiet -= delta
	_raid_call -= delta
	_talk -= delta
	_greeting -= delta
	if _raid_call <= 0.0:
		_raid_call = _rng.randf_range(RAID_CALLS.x, RAID_CALLS.y)
		_rally(focus)
	if _language != "ru" or _raid:
		return
	if _greeting <= 0.0:
		_greeting = 0.5
		_greet()
	if _talk <= 0.0:
		_talk = _rng.randf_range(SMALL_TALK.x, SMALL_TALK.y)
		_small_talk(focus)

## The weather gives the residents something to talk about.
func weather(winter: bool, storm: bool) -> void:
	_winter = winter
	if storm and not _stormy:
		_speak_up("storm", 2.0)
	_stormy = storm

func _observe_boss(entity: Dictionary, data: Dictionary, initial: bool) -> void:
	var words := _language == "ru"
	if not entity.has("introduced"):
		entity.introduced = true
		entity.spoke_cast = float(data.get("cast", {}).get("at", -1.0))
		if not initial:
			_say(entity, "arrive" if words else "roar", 0.6)
			_quiet = 4.0
		return
	var cast := float(data.get("cast", {}).get("at", -1.0))
	if cast > float(entity.get("spoke_cast", -1.0)):
		entity.spoke_cast = cast
		_say(entity, "move" if words and _rng.randf() < 0.6 else "roar")
		_quiet = 2.0

# One of the raiders in sight shouts: a battle cry from afar, a threat up close.
func _rally(focus: Vector2) -> void:
	if _quiet > 0.0:
		return
	var near: Array[Dictionary] = []
	for entity: Dictionary in _entities.values():
		if entity.group == "bandits" and not entity.has("engine") and not BOSSES.has(entity.spec) and entity.spec not in SILENT \
				and entity.target.distance_to(focus) < CALL_REACH and (entity.swing or entity.running or _raid):
			near.append(entity)
	if near.is_empty():
		return
	var speaker: Dictionary = near[_rng.randi() % near.size()]
	var kind := "roar"
	if _language == "ru" and _rng.randf() < 0.65:
		kind = "fight" if speaker.target.distance_to(focus) < FIGHT_REACH else "charge"
	_say(speaker, kind)

func _greet() -> void:
	var hero: Dictionary = _entities.get("players:" + _own_id, {})
	if hero.is_empty() or _quiet > 0.0:
		return
	for entity: Dictionary in _entities.values():
		if entity.group != "npcs" or entity.owner.is_empty() or entity.target.distance_to(hero.target) > GREETING_REACH:
			continue
		if _clock - float(entity.get("greeted_at", -INF)) < GREETING_AGAIN:
			continue
		entity.greeted_at = _clock
		_greeting = 12.0
		_say(entity, "greet")
		return

func _small_talk(focus: Vector2) -> void:
	if _winter and _rng.randf() < 0.5:
		if _speak_up("cold"):
			return
	for entity: Dictionary in _entities.values():
		if entity.group == "npcs" and entity.labor != &"" and entity.target.distance_to(focus) < CALL_REACH * 0.6 and _quiet <= 0.0:
			_say(entity, "work")
			return

# The heroes nearby shout their battle cry when a raid begins.
func _cheer(players: Dictionary) -> void:
	var hero: Dictionary = _entities.get("players:" + _own_id, {})
	if _language != "ru" or hero.is_empty():
		return
	var delay := CHEER_DELAY
	for entity: Dictionary in _entities.values():
		if entity.group != "players" or float(players.get(entity.id, {}).get("health", 0.0)) <= 0.0 \
				or entity.target.distance_to(hero.target) > CALL_REACH:
			continue
		_say(entity, "charge", delay, float(DB.cheer))
		delay += CHEER_GAP

# The nearest resident who has such a line says it.
func _speak_up(kind: String, delay := 0.0) -> bool:
	if _language != "ru":
		return false
	var hero: Dictionary = _entities.get("players:" + _own_id, {})
	var best := CALL_REACH
	var speaker: Dictionary = {}
	for entity: Dictionary in _entities.values():
		if entity.group != "npcs" or hero.is_empty() or entity.get("heard", {}).get("health", 1.0) <= 0.0:
			continue
		var distance: float = entity.target.distance_to(hero.target)
		if distance < best and Library.has_cue(_line(_voice(entity), kind)):
			best = distance
			speaker = entity
	if speaker.is_empty():
		return false
	_say(speaker, kind, delay)
	return true

func _say(entity: Dictionary, kind: String, delay := 0.0, gain_db := float(DB.get(kind, 0.0))) -> void:
	_quiet = maxf(_quiet, SPEECH_GAP + delay if kind != "hurt" else 0.4)
	_sounds.play_at(_line(_voice(entity), kind), entity.target, gain_db, _sounds.VOICE, delay, entity.get("voice_pitch", 1.0))

func _voice(entity: Dictionary) -> String:
	if not entity.has("voice"):
		var data: Dictionary = _sounds.record_of(entity)
		entity.voice = voice_of(entity.group, entity.id, entity.spec, data)
		if entity.group == "players":
			entity.voice_pitch = pitch_of(data.get("appearance", {}))
	return entity.voice

static func _line(voice: String, kind: String) -> String:
	return "voice/%s-%s" % [voice, kind]

static func _burning(frame: Dictionary) -> int:
	var count := 0
	for building: Dictionary in frame.get("buildings", {}).values():
		if building.has("burning"):
			count += 1
	return count
