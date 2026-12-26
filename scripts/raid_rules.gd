extends RefCounted

const Calendar = preload("res://scripts/game_calendar.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const ID := "first_raid"
const FIRST_DAY := 4
const LAST_DAY := 5
const MIN_BANDITS := 7
const MAX_BANDITS := 8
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
const SPAWN_RADIUS := 34
const SPAWN_CANDIDATES := 96
const SPAWN_RETRY := 2.0
const SIM_STEP := 0.125
const REST_DAYS := Vector2i(2, 3)
const AFTERMATH := 6.0
const WAVE_GROWTH := 2
const LARGEST_GROUP := 20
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
		"day": day, "minute": minute, "size": rng.randi_range(MIN_BANDITS, MAX_BANDITS),
		"due_minute": due_minute, "due_at": (due_minute - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
		"state": "scheduled", "owner": "", "target": "", "loot_pending": {}, "serial": 1, "wave": 1,
	}

## Plans the raid after `previous`. Only a repelled raid makes the next group larger.
static func schedule_next(seed_value: int, previous: Dictionary, now_minute: int, world_id := "") -> Dictionary:
	var serial := int(previous.get("serial", 1)) + 1
	var wave := int(previous.get("wave", 1)) + int(previous.get("repelled", true))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, serial])
	var rest := rng.randi_range(REST_DAYS.x * Calendar.MINUTES_PER_DAY, REST_DAYS.y * Calendar.MINUTES_PER_DAY)
	var due_minute := now_minute + rest
	return {
		"id": "raid-%d-%s" % [serial, world_id], "day": floori(float(due_minute) / Calendar.MINUTES_PER_DAY) + 1,
		"minute": due_minute % Calendar.MINUTES_PER_DAY,
		"size": mini(LARGEST_GROUP, rng.randi_range(MIN_BANDITS, MAX_BANDITS) + (wave - 1) * WAVE_GROWTH),
		"due_minute": due_minute, "due_at": (due_minute - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
		"state": "scheduled", "owner": "", "target": "", "loot_pending": previous.get("loot_pending", {}),
		"serial": serial, "wave": wave,
	}

## The first places belong to the leaders, the next ones to raiders with a trade of their own. Every fourth warrior behind them is a brute from the second raid on.
static func warrior(wave: int, index: int) -> Dictionary:
	var leaders := Bosses.leaders(wave)
	var variant := ""
	var party := Warriors.party(wave)
	if index < leaders.size():
		variant = leaders[index]
	elif index < leaders.size() + party.size():
		variant = party[index - leaders.size()]
	elif wave >= BRUTE_WAVE and index % 4 == 1:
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
