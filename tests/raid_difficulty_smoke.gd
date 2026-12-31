extends "res://tests/checks.gd"

const Difficulty = preload("res://scripts/raid_difficulty.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Calendar = preload("res://scripts/game_calendar.gd")


func _initialize() -> void:
	for checkpoint: Vector2i in Difficulty.SOLO_HEADCOUNT:
		_check(Difficulty.headcount(checkpoint.x, 1) == checkpoint.y, "Headcount on wave %d" % checkpoint.x)
	for heroes in [1, 2, 4]:
		var last_total := 0
		var last_health := 0.0
		var last_damage := 0.0
		for wave in range(1, 1001):
			var total := Difficulty.headcount(wave, heroes)
			var health := Difficulty.health_multiplier(wave)
			var damage := Difficulty.damage_multiplier(wave)
			_check(total > last_total and total == Difficulty.headcount(wave, 1) * heroes,
				"Headcount increases for wave %d with %d heroes" % [wave, heroes])
			_check(is_finite(health) and is_finite(damage) and health > last_health and damage > last_damage,
				"Combat difficulty increases at wave %d" % wave)
			last_total = total
			last_health = health
			last_damage = damage
	_check(Difficulty.health_multiplier(100) < 2.0 and Difficulty.damage_multiplier(100) < 1.6,
		"Ordinary enemies do not become damage sponges")
	_check(Difficulty.headcount(0, 0) == 4 and Difficulty.headcount(0x7fffffffffffffff, 4) > 0, "Extreme inputs")
	var raid := Rules.schedule(1848)
	_check(raid.day == 2 and raid.wave == 1, "First raid is on day 2")
	for wave in range(2, 1001):
		var next := Rules.schedule_next(raid, int(raid.due_minute))
		var final: bool = next.day == Rules.FINAL_DAY
		_check(Rules.is_final(next) == final and next.has("won") == (next.day > Rules.FINAL_DAY), "Only day 30 brings the great assault")
		_check(next.wave == wave and next.day == wave * 2 and next.minute == (int(raid.slot_minute) if final else Rules.Scenarios.minute(wave, int(raid.slot_minute))),
			"Two-day schedule on wave %d" % wave)
		raid = next
		raid.merge({"state": "completed", "repelled": true}, true)
	raid.repelled = false
	var retry := Rules.schedule_next(raid, int(raid.due_minute))
	_check(retry.wave == raid.wave and retry.due_minute == raid.due_minute + 2 * Calendar.MINUTES_PER_DAY,
		"A defeat repeats the difficulty on the next raid slot")
	if _passed:
		print("RAID_DIFFICULTY_SMOKE_OK waves 1 through 1000 for one, two and four heroes")
	quit(0 if _passed else 1)
