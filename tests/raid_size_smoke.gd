extends SceneTree
## Raid size follows the wave and number of heroes, while the calendar controls the army label.
## godot --headless --path . -s tests/raid_size_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const ClanUi = preload("res://scripts/clan_ui.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failed := 0
var path := "user://raid-size-%s.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_numbers()
	_check_schedule()
	_check_waves()
	_check_reload()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed == 0:
		print("RAID_SIZE_SMOKE_OK expanding headcounts, two days between raids, reinforcements, a friend who joins, reload")
	quit(mini(failed, 1))

func _check_numbers() -> void:
	for heroes in range(1, 6):
		_check(Rules.group_size(1, 4, heroes) == 4 * heroes, "The first raid brings 4 for each of %d" % heroes)
		_check(Rules.group_size(2, 6, heroes) == 5 * heroes and Rules.group_size(10, 20, heroes) == 20 * heroes, "Early waves scale for %d" % heroes)
		_check(Rules.group_size(1, 21, heroes) == 4 * heroes and Rules.group_size(30, 80, heroes) == 65 * heroes, "Size follows successes for %d" % heroes)
	_check(Rules.group_size(1, 4, 0) == 4, "An empty world still plans a raid")

func _check_schedule() -> void:
	var first := Rules.schedule(1848)
	var late := Rules.schedule_next(first, int(first.due_minute) + Calendar.MINUTES_PER_DAY)
	_check(first.day == 2 and late.day == 4 and late.minute == first.minute, "Fighting into the next day does not delay the next raid")
	var missed := Rules.schedule_next(first, int(late.due_minute) + 1)
	_check(missed.day == 6 and missed.wave == 2 and missed.serial == 2, "A siege spanning two slots skips the missed slot once")
	var warned := first.duplicate()
	warned.erase("fixed_days")
	warned.way = {"side": "east"}
	var due := float(warned.due_at)
	Rules.restore_schedule(warned, due - 20.0)
	_check(warned.due_at == due and warned.way.side == "east", "Loading during a warning preserves the attack")

## The whole run of raids for two heroes, and a third one who joins before the last raid.
func _check_waves() -> void:
	var sim := _begin(2)
	sim.data.first_raid = Rules.schedule(int(sim.data.seed))
	var raid: Dictionary = sim.data.first_raid
	var armies := 0
	for turn in 12:
		raid = sim.data.first_raid
		var heroes := 2
		if turn == 11:
			_login(sim, 3)
			heroes = 3
		var planned := int(sim.raid.summary().size)
		var line: String = ClanUi.raid_text(sim.raid.summary(), sim.calendar_time(), "ru")
		sim.calendar_offset += float(raid.due_at) - sim.calendar_time() + 0.1
		sim.raid.advance(0.0)
		var day := int(raid.day)
		_check(day == (turn + 1) * 2, "Wave %d arrives on an even day" % (turn + 1))
		var expected := Rules.group_size(turn + 1, day, heroes)
		armies += int(day > 20)
		var active: Dictionary = sim.raid.summary()
		var engines: int = active.get("engines", []).size()
		_check(raid.state == "active" and int(active.remaining) == expected and planned == expected,
			"Raid %d on day %d plans %d raiders" % [turn + 1, day, expected])
		_check(int(active.active_count) + engines <= sim.raid.MAX_ACTIVE, "Raid %d respects the live limit" % (turn + 1))
		_check(engines == Rules.Engines.train(turn + 1).size(), "All engines of raid %d" % (turn + 1))
		_check(line.begins_with("Армия") == (day > 20) and line.ends_with(str(planned)), "The ledger tells about it: " + line)
		for group in 12:
			for id: String in sim.raid.living_ids(sim, raid.id):
				sim.raid.hit(id, 100000.0, Sim.position(sim.data.bandits[id]), true)
			if raid.state == "completed":
				break
			sim.clock += sim.raid.REINFORCEMENT_SECONDS + 0.1
			sim.raid.advance(Rules.SIM_STEP)
		_check(raid.state == "completed", "Raid %d is over" % (turn + 1))
		sim.clock += Rules.AFTERMATH + 0.1
		sim.raid.advance(0.0)
		_check(is_equal_approx(float(sim.data.first_raid.due_at) - float(raid.due_at), 2.0 * Calendar.DAY_SECONDS), "The next raid comes in two days")
	_check(armies >= 2, "Armies came")

func _check_reload() -> void:
	var sim := _begin(1)
	# A save of an older version planned a larger group on day five.
	var raid: Dictionary = sim.data.first_raid
	raid.erase("fixed_days")
	raid.size = 20
	raid.day = 5
	raid.due_minute = 4 * Calendar.MINUTES_PER_DAY + int(raid.minute)
	raid.due_at = (int(raid.due_minute) - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY
	sim.save()
	var again := Sim.new()
	_check(again.open(0, path).is_empty(), "The world opens again")
	_login(again, 1)
	var migrated: Dictionary = again.data.first_raid
	_check(migrated.day == 2 and migrated.minute == raid.minute and migrated.id == raid.id and Calendar.minutes(float(migrated.due_at) + 0.001) == migrated.due_minute,
		"An unannounced older first raid moves to day two with the same hour and identity")
	_check(int(again.raid.summary().size) == Rules.group_size(int(again.data.first_raid.wave), int(again.data.first_raid.day), 1), "An older plan gets the new size")

func _begin(heroes: int) -> Sim:
	var sim := Sim.new()
	sim.open(1848, path)
	var hero := _login(sim, 1)
	Worlds.settle(sim, hero, 1, "oakwood")
	for index in range(1, heroes):
		_login(sim, index + 1)
	return sim

func _login(sim: Sim, session: int) -> String:
	return sim.login(session, str(session).repeat(48), "Герой %d" % session)

func _check(passed: bool, label: String) -> void:
	if not passed:
		failed += 1
		printerr("RAID_SIZE_SMOKE_FAILED ", label)
