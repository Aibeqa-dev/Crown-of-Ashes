extends RefCounted

const Calendar = preload("res://scripts/game_calendar.gd")
const Difficulty = preload("res://scripts/raid_difficulty.gd")
const Scenarios = preload("res://scripts/raid_scenarios.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const ID := "first_raid"
const FIRST_DAY := 2
const INTERVAL_DAYS := 2
## The first raid from this day on is the great assault. It comes again until the village repels it once.
const FINAL_DAY := 30
const FINAL_FORCE := 1.25
## After this day the UI describes a raid as an army.
const ARMY_AFTER_DAY := 20
const BANDIT_HEALTH := 42.0
const BANDIT_WEAPON := "stone_knife"
const BANDIT_DAMAGE := 9.0
const BANDIT_SPEED := 1.72
const BANDIT_SWING_INTERVAL := 1.4
const GUARD_DAMAGE := 10.0
const GUARD_SPEED := 3.2
const GUARD_SWING_INTERVAL := 0.9
const GUARD_RECOVERY := 14.0
const PURSUIT_RADIUS := 8.5
const PURSUIT_FROM_ALTAR := 23.0
const SPAWN_RETRY := 2.0
const SIM_STEP := 0.125
## So many seconds before the raid the lookouts see where the raiders gather.
const WARNING := 125.0
const AFTERMATH := 6.0
const BRUTE_WAVE := 2
const WARRIORS := {
	"": {"health": BANDIT_HEALTH, "damage": BANDIT_DAMAGE, "weapon": BANDIT_WEAPON, "structure": 1.0},
	"brute": {"health": 68.0, "damage": 12.0, "weapon": "axe", "structure": 1.75},
}
const LOOT := ["stone", "wood", "rope", "camp_meal"]

static func schedule(seed_value: int, world_id := "", now_minute := Calendar.START_MINUTE) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var minute := rng.randi_range(0, Calendar.MINUTES_PER_DAY - 1)
	var raid := {
		"id": "first-" + world_id if not world_id.is_empty() else ID,
		"state": "scheduled", "owner": "", "target": "", "loot_pending": {}, "serial": 1, "wave": 1,
	}
	return _schedule_at(raid, minute, now_minute)

## Keep a fixed hour on days 2, 4, 6, ... even if a fight ends on the following day.
## Skip slots missed during a long siege instead of sending several waves at once.
static func _schedule_at(raid: Dictionary, minute: int, earliest: int) -> Dictionary:
	var wave := int(raid.get("wave", 1))
	var scenario := Scenarios.kind(wave)
	var due_hour := minute
	var due := _next_slot(due_hour, earliest)
	if due >= (FINAL_DAY - 1) * Calendar.MINUTES_PER_DAY and not raid.get("won", false):
		scenario = Scenarios.FINAL
	else:
		due_hour = Scenarios.minute(wave, minute)
		due = _next_slot(due_hour, earliest)
	var day := floori(float(due) / Calendar.MINUTES_PER_DAY) + 1
	raid.merge({
		"fixed_days": true, "day": day, "minute": due_hour, "slot_minute": minute, "scenario": scenario,
		"size": force(wave, day, 1, scenario),
		"due_minute": due, "due_at": (due - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
	}, true)
	return raid

static func _next_slot(due_hour: int, earliest: int) -> int:
	var first := (FIRST_DAY - 1) * Calendar.MINUTES_PER_DAY + due_hour
	var interval := INTERVAL_DAYS * Calendar.MINUTES_PER_DAY
	return first + maxi(0, ceili(float(earliest - first) / interval)) * interval

## Old worlds keep their wave, loot and any attack already announced or waiting for a settlement.
static func restore_schedule(raid: Dictionary, now: float) -> void:
	if raid.state != "scheduled" or now >= float(raid.due_at) - WARNING:
		return
	if raid.get("fixed_days", false):
		# A world from before the great assault may already be past its day.
		if int(raid.day) >= FINAL_DAY and not raid.get("won", false):
			raid.scenario = Scenarios.FINAL
		return
	_schedule_at(raid, int(raid.minute), Calendar.minutes(now + WARNING) + 1)

## Plans the raid after `previous`. Only a repelled raid makes the next group larger.
static func schedule_next(previous: Dictionary, now_minute: int, world_id := "") -> Dictionary:
	var serial := int(previous.get("serial", 1)) + 1
	var wave := int(previous.get("wave", 1)) + int(previous.get("repelled", true))
	var raid := {
		"id": "raid-%d-%s" % [serial, world_id],
		"state": "scheduled", "owner": "", "target": "", "loot_pending": previous.get("loot_pending", {}),
		"serial": serial, "wave": wave,
	}
	if previous.get("won", false) or is_won(previous):
		raid.won = true
	var day_index := floori(float(previous.get("due_minute", 0)) / Calendar.MINUTES_PER_DAY)
	var next_day := (day_index + INTERVAL_DAYS) * Calendar.MINUTES_PER_DAY
	var earliest := maxi(now_minute + 1, next_day)
	return _schedule_at(raid, int(previous.get("slot_minute", previous.get("minute", 0))), earliest)

## The number of raiders planned across every group. The date separately controls the army label.
static func group_size(wave: int, _day: int, heroes: int) -> int:
	return Difficulty.headcount(wave, heroes)

## The same for the raid with its scenario: the great assault is larger than its wave.
static func force(wave: int, day: int, heroes: int, scenario: String) -> int:
	var size := group_size(wave, day, heroes)
	return ceili(size * FINAL_FORCE) if scenario == Scenarios.FINAL else size

static func is_final(raid: Dictionary) -> bool:
	return raid.get("scenario", "") == Scenarios.FINAL

## Whether this raid was the great assault and the village has stood.
static func is_won(raid: Dictionary) -> bool:
	return is_final(raid) and raid.get("state") == "completed" and raid.get("repelled", false)

static func is_army(day: int) -> bool:
	return day > ARMY_AFTER_DAY

static func front_count(wave: int, scenario := "") -> int:
	if wave >= 31 or Scenarios.of(wave, scenario) in ["army", Scenarios.FINAL]:
		return 4
	if wave >= 16:
		return 3
	return 2 if wave >= 6 else 1

## The first places belong to the leaders, the next ones to raiders with a trade of their own. The first and then every fourth warrior behind them is a brute from the second raid on.
## A small group leaves at least one raider for every engine.
static func warrior(wave: int, index: int, size := 1 << 30, first_batch := 0, scenario := "") -> Dictionary:
	var leaders := Bosses.leaders(wave, scenario)
	var variant := ""
	var engines := Engines.train(wave, scenario).size()
	var party := Warriors.party(wave, size - leaders.size() - engines)
	var batch := first_batch if first_batch > 0 else size
	var needed := engines * Engines.CREW if batch < size else engines
	var crew := mini(needed, maxi(0, batch - leaders.size()))
	var order := index - leaders.size() - (crew if index >= batch else 0)
	if index < leaders.size():
		variant = leaders[index]
	elif crew > 0 and index >= batch - crew and index < batch:
		variant = ""
	elif order < party.size():
		variant = party[order]
	else:
		var reserve_index := order - party.size()
		var featured := str(Scenarios.SPECIALISTS.get(Scenarios.of(wave, scenario), ""))
		if not featured.is_empty() and reserve_index % 3 != 2:
			variant = featured
		elif wave >= BRUTE_WAVE and reserve_index % 4 == 0:
			variant = "brute"
	var kind: Dictionary
	if Bosses.is_boss(variant):
		kind = Bosses.BOSSES[variant]
	else:
		kind = Warriors.KINDS[variant] if Warriors.is_special(variant) else WARRIORS[variant]
	var health := roundf(float(kind.health) * Difficulty.health_multiplier(wave))
	return {"variant": variant, "health": health, "max_health": health, "held_item": kind.weapon,
		"damage": float(kind.damage) * Difficulty.damage_multiplier(wave), "structure": kind.structure}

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
