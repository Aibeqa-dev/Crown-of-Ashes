extends SceneTree
## The size of a raid follows the number of heroes, and after the twentieth day armies come.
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
	_check_waves()
	_check_reload()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed == 0:
		print("RAID_SIZE_SMOKE_OK four for a hero, one more every raid, two days between raids, armies after day 20, a friend who joins, reload")
	quit(mini(failed, 1))

func _check_numbers() -> void:
	for heroes in range(1, 6):
		_check(Rules.group_size(1, 4, heroes) == 4 * heroes, "The first raid brings 4 for each of %d" % heroes)
		_check(Rules.group_size(2, 6, heroes) == 5 * heroes and Rules.group_size(9, 20, heroes) == 12 * heroes, "One more for each of %d" % heroes)
		_check(Rules.group_size(1, 21, heroes) == 15 * heroes and Rules.group_size(30, 80, heroes) == 15 * heroes, "An army has 15 for each of %d" % heroes)
	_check(Rules.group_size(1, 4, 0) == 4, "An empty world still plans a raid")

## The whole run of raids for two heroes, and a third one who joins before the last raid.
func _check_waves() -> void:
	var sim := _begin(2)
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"wave": 1, "serial": 1}, true)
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
		var each := 15 if day > 20 else 4 + turn
		armies += int(day > 20)
		var walkers: Array = sim.raid.living_ids(sim, raid.id)
		var engines: int = sim.raid.summary().engines.size()
		_check(raid.state == "active" and walkers.size() - engines == each * heroes and planned == each * heroes,
			"Raid %d on day %d: %d raiders, %d planned, %d wanted" % [turn + 1, day, walkers.size() - engines, planned, each * heroes])
		_check(engines == Rules.Engines.train(turn + 1).size(), "All engines of raid %d" % (turn + 1))
		_check(line.begins_with("Армия") == (day > 20) and line.ends_with(str(planned)), "The ledger tells about it: " + line)
		for id: String in walkers:
			sim.raid.hit(id, 100000.0, Sim.position(sim.data.bandits.get(id, {"x": 0, "y": 0})), true)
		_check(raid.state == "completed", "Raid %d is over" % (turn + 1))
		sim.clock += Rules.AFTERMATH + 0.1
		var ended: float = sim.calendar_time()
		sim.raid.advance(0.0)
		_check(absf(float(sim.data.first_raid.due_at) - ended - 2.0 * Calendar.DAY_SECONDS) < 1.0, "The next raid comes in two days")
	_check(armies >= 2, "Armies came")

func _check_reload() -> void:
	var sim := _begin(1)
	# A save of an older version planned a larger group.
	sim.data.first_raid.size = 20
	sim.save()
	var again := Sim.new()
	_check(again.open(0, path).is_empty(), "The world opens again")
	_login(again, 1)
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
