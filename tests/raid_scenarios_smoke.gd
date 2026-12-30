extends SceneTree

const Rules = preload("res://scripts/raid_rules.gd")
const Scenarios = preload("res://scripts/raid_scenarios.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var ordinary_hour := 540
	var raid := Rules._schedule_at({"wave": 1, "serial": 1}, ordinary_hour, 0)
	for wave in range(2, 151):
		raid = Rules.schedule_next(raid, int(raid.due_minute))
		_check(int(raid.day) == wave * 2 and int(raid.slot_minute) == ordinary_hour, "Two-day schedule on wave %d" % wave)
		_check(str(raid.scenario).is_empty() == (wave % 5 != 0), "Special on every fifth raid")
		if raid.scenario == "mist":
			var start := float(raid.due_at) + 0.001
			_check(Calendar.is_night(start) and int(raid.minute) == Scenarios.NIGHTFALL, "Mist raids start after dark")
		else:
			_check(int(raid.minute) == ordinary_hour, "Normal schedule restored after mist")
	_check(Rules.Engines.train(10).count("ram") >= 3 and Rules.Engines.train(40).count("catapult") >= 4, "Greater sieges bring extra engines")
	_check(Rules.Bosses.leaders(30).size() == 3 and Rules.Bosses.leaders(50).size() == 3, "Commander waves bring a third leader")
	_check(Rules.front_count(20) == 4, "The great army attacks from four sides")
	for wave in [5, 15, 25, 35, 45]:
		var feature: String = Scenarios.SPECIALISTS[Scenarios.kind(wave)]
		var size := Rules.group_size(wave, wave * 2, 1)
		var found := 0
		for index in range(size):
			found += int(Rules.warrior(wave, index, size).variant == feature)
		_check(found > 0, "Wave %d contains the advertised specialist" % wave)
	var sim := Sim.new()
	_check(sim.open(1848, "user://td-scenario-%d.json" % Time.get_ticks_usec()).is_empty(), "Open scenario world")
	var hero := sim.login(1, "6".repeat(48), "Defender")
	Worlds.settle(sim, hero, 1, "oakwood")
	var live := Rules._schedule_at({"id": "mist-test", "wave": 15, "serial": 15, "state": "scheduled", "loot_pending": {}}, ordinary_hour, 0)
	sim.data.first_raid = live
	sim.raid.start_raid(sim, live, int(live.due_minute))
	_check(sim.raid.summary().mist, "Mist is active during the special raid")
	var field: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(field)
	field.setup(sim.world)
	var prior: float = field._environment.fog_density
	field.raid_mist = true
	field._update_raid_fog()
	_check(field._environment.fog_enabled and field._environment.fog_density > prior, "The renderer applies the raid fog")
	sim.raid.finish_raid(sim, live, true)
	_check(not sim.raid.summary().mist, "Weather returns after victory")
	field.raid_mist = false
	field._update_raid_fog()
	_check(is_equal_approx(field._environment.fog_density, prior), "The renderer restores the ordinary fog")
	if failures == 0:
		print("RAID_SCENARIOS_SMOKE_OK milestones, special compositions, night scheduling and reset")
	quit(mini(failures, 1))

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("TD_SCENARIOS_FAILED ", message)
