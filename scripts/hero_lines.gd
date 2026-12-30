extends Node3D
## A hero says aloud what troubles him: he is tired, wounded, cold, hungry or dirty. The words also hang over his head.
## Only snapshots are read here, so friends hear and see it too, and the server and the network know nothing about it.

const Voices = preload("res://scripts/world_voices.gd")
const Looks = preload("res://art/character_sprites.gd")
const Sim = preload("res://scripts/simulation.gd")

## The more urgent trouble stands first. A trouble begins below `low` and is over above `high`. The bounds are shares
## of the full health for wounds and points for the rest. While it lasts, the hero repeats himself after `again` seconds.
const TROUBLES := {
	"wounded": {"field": "health", "low": 0.35, "high": 0.5, "again": 60.0},
	"tired": {"field": "stamina", "low": 12.0, "high": 50.0, "again": 40.0},
	"cold": {"field": "warmth", "low": Sim.LOW_WARMTH, "high": Sim.LOW_WARMTH + 8.0, "again": 100.0},
	"hungry": {"field": "satiety", "low": Sim.LOW_SATIETY, "high": Sim.LOW_SATIETY + 8.0, "again": 150.0},
	"dirty": {"field": "hygiene", "low": Sim.LOW_HYGIENE, "high": Sim.LOW_HYGIENE + 8.0, "again": 240.0},
}
## In a raid nobody complains about hunger or dirt.
const IN_BATTLE := ["wounded", "tired"]
## Russian for a man's voice, Russian for a woman's voice, English.
const WORDS := {
	"wounded": ["Я ранен…", "Я ранена…", "I'm wounded…"],
	"tired": ["Я устал…", "Я устала…", "I'm tired…"],
	"cold": ["Мне холодно…", "Мне холодно…", "I'm cold…"],
	"hungry": ["Я хочу есть…", "Я хочу есть…", "I'm hungry…"],
	"dirty": ["Помыться бы…", "Помыться бы…", "I need a wash…"],
}
## One hero does not say two things in a row, and the cry of pain ends before the words.
const PAUSE := 7.0
const FIRST_WORD := 1.2
const SHOWN_SECONDS := 3.2
const FADE_SECONDS := 0.5
const LIFT := 0.86
const PIXEL := 0.00078
const PRIORITY := 21
const TINT := Color("fff2d1")

var _entities: Dictionary
var _voices: RefCounted
var _language := "ru"
var _raid := false
var _clock := 0.0
## What is known about every hero in sight.
var _heroes: Dictionary[String, Dictionary] = {}

func setup(entities: Dictionary, voices: RefCounted) -> void:
	_entities = entities
	_voices = voices

func observe(frame: Dictionary, language: String) -> void:
	_language = language
	_raid = frame.get("raid", {}).get("state") == "active"
	var players: Dictionary = frame.get("players", {})
	for id: String in _heroes.keys():
		if not players.has(id):
			_hush(_heroes[id])
			_heroes.erase(id)
	for id: String in players:
		if not _heroes.has(id):
			_heroes[id] = {"troubles": {}, "said": {}, "next": _clock + FIRST_WORD, "left": 0.0}
		_examine(_heroes[id], players[id])

## The trouble that the hero speaks about right now, or nothing.
func spoken(id: String) -> String:
	return _heroes[id].kind if _heroes.has(id) and _heroes[id].left > 0.0 else ""

func advance(delta: float, zoom: float) -> void:
	_clock += delta
	for id: String in _heroes:
		var hero := _heroes[id]
		var entity: Dictionary = _entities.get("players:" + id, {})
		if entity.is_empty():
			_hush(hero)
			continue
		if hero.left > 0.0:
			hero.left -= delta
			_show(hero, entity, zoom)
		elif visible and _clock >= float(hero.next):
			_speak(hero, entity)

func _examine(hero: Dictionary, data: Dictionary) -> void:
	var health := float(data.get("health", 100.0))
	if health <= 0.0 or data.has("fallen"):
		hero.troubles.clear()
		_hush(hero)
		hero.next = _clock + PAUSE
		return
	# Low warmth matters only while it keeps falling: by day or at a fire the hero is getting warm.
	var warmth := float(data.get("warmth", Sim.Services.DEFAULT_WARMTH))
	var before := float(hero.get("warmth", warmth))
	if not is_equal_approx(warmth, before):
		hero.chilling = warmth < before
	hero.warmth = warmth
	for kind: String in TROUBLES:
		var trouble: Dictionary = TROUBLES[kind]
		var value := float(data.get(trouble.field, 100.0))
		if kind == "wounded":
			value = health / maxf(1.0, float(data.get("max_health", 100.0)))
		var known: bool = hero.troubles.has(kind)
		if value > float(trouble.high) or (kind == "cold" and not hero.get("chilling", false)):
			hero.troubles.erase(kind)
		elif value <= float(trouble.low) and not known:
			hero.troubles[kind] = true
			hero.next = maxf(float(hero.next), _clock + FIRST_WORD)

func _speak(hero: Dictionary, entity: Dictionary) -> void:
	for kind: String in TROUBLES:
		if not hero.troubles.has(kind) or (_raid and kind not in IN_BATTLE):
			continue
		if _clock - float(hero.said.get(kind, -INF)) < float(TROUBLES[kind].again):
			continue
		if _language == "ru" and not _voices.complain(entity, kind):
			return
		hero.said[kind] = _clock
		hero.next = _clock + PAUSE
		hero.kind = kind
		hero.left = SHOWN_SECONDS
		_write(hero, entity)
		return

func _write(hero: Dictionary, entity: Dictionary) -> void:
	if not is_instance_valid(hero.get("label")):
		hero.label = new_label()
		add_child(hero.label)
	var column := 2
	if _language == "ru":
		column = int(Voices.is_woman(_voices.voice_for(entity)))
	hero.label.text = WORDS[hero.kind][column]
	hero.label.show()

static func new_label() -> Label3D:
	var label := Label3D.new()
	label.name = "HeroLine"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 30
	label.outline_size = 9
	label.modulate = TINT
	# Smoke, branches and roofs must not hide the words.
	label.no_depth_test = true
	label.render_priority = PRIORITY
	label.outline_render_priority = PRIORITY - 1
	return label

func _show(hero: Dictionary, entity: Dictionary, zoom: float) -> void:
	var label: Label3D = hero.label
	if hero.left <= 0.0:
		label.hide()
		return
	# A name, a level and a health bar may stand over the head already.
	label.position = entity.node.position + Vector3.UP * (float(entity.get("name_height", entity.stand_name_height)) + LIFT)
	label.pixel_size = zoom * PIXEL
	var alpha := clampf(minf(hero.left, SHOWN_SECONDS - hero.left + 0.1) / FADE_SECONDS, 0.0, 1.0)
	label.modulate.a = alpha
	label.outline_modulate.a = alpha

func _hush(hero: Dictionary) -> void:
	hero.left = 0.0
	if is_instance_valid(hero.get("label")):
		hero.label.queue_free()
	hero.erase("label")
