extends RefCounted
## Elshibek, the man from the picture of the main menu. He is an enemy with a camp of his own, apart from the village and
## from the Greycloaks. He cannot be killed: without health he sits down, and an hour later he gets up and fights again.
## He is a record of `bandits` and his camp is a record of `rescue_camps`, so blows, arrows and traps work as in any camp.
## Whoever sits has no health, therefore nobody attacks him. All his lines are recordings art/sounds/voice/elshibek-*.

const Calendar = preload("res://scripts/game_calendar.gd")
const VARIANT := "elshibek"
const CAMP := "camp_elshibek"
const ID := "elshibek"
const TITLE := ["Елшибек", "Elshibek"]
const CAMP_TITLE := ["Лагерь Елшибека", "Elshibek’s camp"]
const LETTER := ["Е", "E"]
const SIZE := 1.08
const KIND := {"health": 260.0, "damage": 14.0, "weapon": "iron_sword"}
const HOUR := Calendar.DAY_SECONDS / 24.0
## The camp is a walk of about this many steps from the start. Where the land has no room, other distances do too.
const WALK := 42
const NEAREST := 26
const SHORT_WALK := 14
const SPACING := 18.0
## He speaks to a hero before the fight, and once more only when all heroes have been this far away.
const GREETING := 9.0
const FORGETS := 16.0
const FIRST_SHOUT := 2.2
const SHOUT_EVERY := Vector2(6.0, 9.0)
## Getting up takes a moment, so nobody is struck by a man who has just been sitting.
const RISING := 1.8
const TALK_REACH := 2.6
const TALK_GAP := 1.6
## His lines stand out from the noise of a fight.
const VOICE_DB := 8.0
## Once a day he has something to lose, and his chest is full again.
const LOOT := {"iron_ingot": 2, "leather": 2, "camp_meal": 2}

static func text(title: Array, language: String) -> String:
	return title[0 if language == "ru" else 1]

## Finds a place for the camp, also in older worlds.
static func settle(rescue: RefCounted, sim: RefCounted, origin: Vector2i) -> void:
	if sim.data.rescue_camps.has(CAMP):
		return
	var depths: Dictionary = rescue._survey(sim, origin, rescue.FAR_WALK)
	var score := func(cell: Vector2i, depth: int, seed_value: int) -> int:
		return absi(depth - WALK) * 12 + posmod(hash([seed_value, cell, ID]), 97)
	for wish: Array in [[NEAREST, SPACING], [NEAREST, rescue.CAMP_SPACING], [SHORT_WALK, rescue.CAMP_SPACING]]:
		for cell: Vector2i in rescue._sorted_sites(sim, origin, depths, wish[0], rescue.FAR_WALK, score):
			if not rescue._is_watched(sim, cell) and rescue._place_camp(sim, cell, [VARIANT], "far", wish[1], CAMP):
				sim.data.rescue_camps[CAMP].loner = true
				return

static func rests(enemy: Dictionary) -> bool:
	return enemy.get("state", "") in ["sit", "rise"]

## The last blow. He sits down where he stands, and the way to his chest is free.
static func beaten(sim: RefCounted, id: String, enemy: Dictionary, camp: Dictionary) -> void:
	if sim.in_water(_point(enemy)):
		enemy.x = enemy.base_x
		enemy.y = enemy.base_y
	for field: String in ["held_until", "held_x", "held_y", "held_by", "ablaze_until", "ablaze_trap"]:
		enemy.erase(field)
	enemy.merge({"health": 0.0, "state": "sit", "swing_until": 0.0, "rise_at": sim.calendar_time() + HOUR}, true)
	camp.guards.erase(id)
	sim.snowbound.erase(id)
	sim.sunk.erase(id)
	sim.raid.forget_actor_route(id)
	_say(sim, enemy, "beaten")
	var today: float = sim.calendar_time()
	if today >= float(camp.get("loot_again", 0.0)):
		camp.loot_again = today + Calendar.DAY_SECONDS
		if not sim.drop_materials(_point(enemy), LOOT.duplicate(), id):
			camp.loot_pending[id] = {"x": enemy.x, "y": enemy.y, "items": LOOT.duplicate()}

## A hero talks to him while he sits.
static func talk(sim: RefCounted, player: Dictionary, id: String) -> String:
	var enemy: Dictionary = sim.data.bandits.get(id, {})
	if enemy.get("variant", "") != VARIANT or enemy.get("state", "") != "sit":
		return "elshibek_up"
	if _point(player).distance_to(_point(enemy)) > TALK_REACH:
		return "too_far"
	if sim.clock >= float(enemy.get("talk_at", 0.0)):
		enemy.talk_at = sim.clock + TALK_GAP
		_say(sim, enemy, "sitting")
	return "elshibek_talks"

static func advance(sim: RefCounted, players: Array[Dictionary]) -> void:
	var camp: Dictionary = sim.data.rescue_camps.get(CAMP, {})
	if camp.is_empty():
		return
	for id: String in camp.guards if not camp.guards.is_empty() else [CAMP + "_bandit_1"]:
		var enemy: Dictionary = sim.data.bandits.get(id, {})
		if not enemy.is_empty():
			_advance(sim, id, enemy, camp, players)

static func _advance(sim: RefCounted, id: String, enemy: Dictionary, camp: Dictionary, players: Array[Dictionary]) -> void:
	match str(enemy.state):
		"sit":
			if sim.calendar_time() >= float(enemy.rise_at):
				_get_up(sim, enemy, camp)
			return
		"rise":
			if sim.clock >= float(enemy.ready_at):
				enemy.state = "waiting"
				camp.guards.append(id)
			return
	var here := _point(enemy)
	var nearest := INF
	var noticed := false
	for player in players:
		var distance: float = here.distance_to(player.point)
		nearest = minf(nearest, distance)
		noticed = noticed or sim.notices(player.id, distance, GREETING)
	if nearest > FORGETS:
		enemy.greeted = false
		enemy.health = enemy.max_health
	var fighting: bool = enemy.state in ["chase", "attack"]
	if (noticed or fighting) and not enemy.get("greeted", false):
		enemy.greeted = true
		enemy.shout_at = sim.clock + FIRST_SHOUT
		_say(sim, enemy, "greet")
	elif fighting and sim.clock >= float(enemy.get("shout_at", 0.0)):
		enemy.shout_at = sim.clock + randf_range(SHOUT_EVERY.x, SHOUT_EVERY.y)
		_say(sim, enemy, "fight")

static func _get_up(sim: RefCounted, enemy: Dictionary, camp: Dictionary) -> void:
	enemy.merge({"health": enemy.max_health, "state": "rise", "ready_at": sim.clock + RISING, "attack_at": sim.clock + RISING,
		"greeted": true, "shout_at": sim.clock + RISING + FIRST_SHOUT}, true)
	enemy.erase("rise_at")
	_say(sim, enemy, "again")
	if camp.chest.opened and sim.clock - float(camp.chest.opened_at) >= Calendar.DAY_SECONDS:
		camp.chest.opened = false

static func _say(sim: RefCounted, enemy: Dictionary, line: String) -> void:
	sim.emit_world_sound("voice/%s-%s" % [VARIANT, line], _point(enemy))

static func _point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))
