extends RefCounted

const Calendar = preload("res://scripts/game_calendar.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const ID := "first_raid"
const FIRST_DAY := 4
const LAST_DAY := 5
## Raiders for every hero in the world: the first raid, and one more after each repelled one.
const FIRST_GROUP := 4
const WAVE_GROWTH := 1
## Whoever has held out for so many days meets armies.
const ARMY_AFTER_DAY := 20
const ARMY_GROUP := 15
const BANDIT_HEALTH := 42.0
const BANDIT_WEAPON := "stone_knife"
const BANDIT_DAMAGE := 9.0
const BANDIT_SPEED := 2.15
const BANDIT_SWING_INTERVAL := 1.4
const GUARD_DAMAGE := 10.0
const GUARD_SPEED := 3.2
const GUARD_SWING_INTERVAL := 0.9
const GUARD_RECOVERY := 14.0
const PURSUIT_RADIUS := 8.5
const PURSUIT_FROM_ALTAR := 23.0
const SPAWN_RETRY := 2.0
const SIM_STEP := 0.125
const REST_DAYS := 2
## So many seconds before the raid the lookouts see where the raiders gather.
const WARNING := 125.0
const AFTERMATH := 6.0
const BRUTE_WAVE := 2
# Every repelled raid makes the next one stronger, up to a limit.
const HEALTH_GROWTH := 0.06
const DAMAGE_GROWTH := 0.04
const LAST_GROWING_WAVE := 10
const WARRIORS := {
	"": {"health": BANDIT_HEALTH, "damage": BANDIT_DAMAGE, "weapon": BANDIT_WEAPON, "structure": 1.0},
	"brute": {"health": 68.0, "damage": 12.0, "weapon": "axe", "structure": 1.75},
}
const LOOT := ["stone", "wood", "rope", "camp_meal"]

static func schedule(seed_value: int, world_id := "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var day := rng.randi_range(FIRST_DAY, LAST_DAY)
	var minute := rng.randi_range(0, Calendar.MINUTES_PER_DAY - 1)
	var due_minute := (day - 1) * Calendar.MINUTES_PER_DAY + minute
	return {
		"id": "first-" + world_id if not world_id.is_empty() else ID,
		"day": day, "minute": minute, "size": group_size(1, day, 1),
		"due_minute": due_minute, "due_at": (due_minute - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
		"state": "scheduled", "owner": "", "target": "", "loot_pending": {}, "serial": 1, "wave": 1,
	}

## Plans the raid after `previous`. Only a repelled raid makes the next group larger.
static func schedule_next(previous: Dictionary, now_minute: int, world_id := "") -> Dictionary:
	var serial := int(previous.get("serial", 1)) + 1
	var wave := int(previous.get("wave", 1)) + int(previous.get("repelled", true))
	var due_minute := now_minute + REST_DAYS * Calendar.MINUTES_PER_DAY
	var day := floori(float(due_minute) / Calendar.MINUTES_PER_DAY) + 1
	return {
		"id": "raid-%d-%s" % [serial, world_id], "day": day,
		"minute": due_minute % Calendar.MINUTES_PER_DAY,
		"size": group_size(wave, day, 1),
		"due_minute": due_minute, "due_at": (due_minute - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
		"state": "scheduled", "owner": "", "target": "", "loot_pending": previous.get("loot_pending", {}),
		"serial": serial, "wave": wave,
	}

## Raiders against so many heroes. The plan holds the number for one hero, the raid counts everybody when it starts.
static func group_size(wave: int, day: int, heroes: int) -> int:
	var each := ARMY_GROUP if is_army(day) else mini(ARMY_GROUP, FIRST_GROUP + (wave - 1) * WAVE_GROWTH)
	return each * maxi(1, heroes)

static func is_army(day: int) -> bool:
	return day > ARMY_AFTER_DAY

## The first places belong to the leaders, the next ones to raiders with a trade of their own. The first and then every fourth warrior behind them is a brute from the second raid on.
## A small group leaves at least one raider for every engine.
static func warrior(wave: int, index: int, size := 1 << 30) -> Dictionary:
	var leaders := Bosses.leaders(wave)
	var variant := ""
	var party := Warriors.party(wave, size - leaders.size() - Engines.train(wave).size())
	if index < leaders.size():
		variant = leaders[index]
	elif index < leaders.size() + party.size():
		variant = party[index - leaders.size()]
	elif wave >= BRUTE_WAVE and (index - leaders.size() - party.size()) % 4 == 0:
		variant = "brute"
	var growth := mini(wave, LAST_GROWING_WAVE) - 1
	var kind: Dictionary
	if Bosses.is_boss(variant):
		kind = Bosses.BOSSES[variant]
	else:
		kind = Warriors.KINDS[variant] if Warriors.is_special(variant) else WARRIORS[variant]
	var health := roundf(float(kind.health) * (1.0 + HEALTH_GROWTH * growth))
	return {"variant": variant, "health": health, "max_health": health, "held_item": kind.weapon,
		"damage": float(kind.damage) * (1.0 + DAMAGE_GROWTH * growth), "structure": kind.structure}

static func loot(seed_value: int, bandit_id: String, variant := "") -> Dictionary:
	if Engines.is_engine(variant):
		return Engines.KINDS[variant].loot.duplicate()
	if Bosses.is_boss(variant):
		return Bosses.BOSSES[variant].loot.duplicate()
	if Warriors.is_special(variant):
		return Warriors.KINDS[variant].loot.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ bandit_id.hash()
	var item: String = LOOT[rng.randi_range(0, LOOT.size() - 1)]
	return {item: rng.randi_range(1, 3) if item in ["stone", "wood"] else 1}
