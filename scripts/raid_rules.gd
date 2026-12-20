extends RefCounted

const Calendar = preload("res://scripts/game_calendar.gd")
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
		"state": "scheduled", "owner": "", "target": "", "loot_pending": {},
	}

static func loot(seed_value: int, bandit_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ bandit_id.hash()
	var item: String = LOOT[rng.randi_range(0, LOOT.size() - 1)]
	return {item: rng.randi_range(1, 3) if item in ["stone", "wood"] else 1}
