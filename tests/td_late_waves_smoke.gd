extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for setting in [[50, 1, 120], [100, 1, 250], [100, 2, 500]]:
		_run_raid(int(setting[0]), int(setting[1]), int(setting[2]))
	if failed == 0:
		print("TD_LATE_WAVES_SMOKE_OK waves 50 and 100, 500 raiders, reconnect and load during combat")
	quit(mini(failed, 1))

func _run_raid(wave: int, heroes: int, expected: int) -> void:
	var sim := Sim.new()
	var path := "user://late-raids-%d-%d-%d.json" % [wave, heroes, Time.get_ticks_usec()]
	_check(sim.open(1848, path).is_empty(), "Open late raid test world")
	var hero := sim.login(1, "3".repeat(48), "Mason")
	Worlds.settle(sim, hero, 1, "oakwood")
	var ally := ""
	if heroes == 2:
		ally = sim.login(2, "4".repeat(48), "Archer")
	var raid := Rules._schedule_at({"state": "scheduled", "id": "test-late-raid", "serial": wave, "wave": wave,
		"target": "", "owner": "", "loot_pending": {}}, 19 * 60, (2 * wave - 1) * 1440)
	sim.data.first_raid = raid
	sim.calendar_offset = float(raid.due_at) - sim.clock + 0.2
	sim.raid.advance(0.0)
	_check(raid.state == "active" and int(raid.size) == expected, "Real wave %d plans %d raiders" % [wave, expected])
	if raid.state != "active":
		return
	var seen := {}
	var defeated := 0
	var peak := 0
	var first := true
	for group in range(expected):
		var active: Array[String] = sim.raid.living_ids(sim, raid.id)
		peak = maxi(peak, active.size())
		_check(active.size() <= sim.raid.MAX_ACTIVE, "Live population stays bounded")
		if active.is_empty():
			break
		if first:
			first = false
			for _step in range(12):
				sim.clock += Rules.SIM_STEP
				sim.raid.advance(Rules.SIM_STEP)
			if not ally.is_empty():
				sim.sessions.erase(2)
				_check(sim.login(3, "4".repeat(48), "Archer") == ally, "Ally rejoins during ongoing raid")
			_check(sim.save() == OK, "Save active raid and remaining force")
			sim = Sim.new()
			_check(sim.open(1848, path).is_empty(), "Load active late raid")
			raid = sim.data.first_raid
			sim.login(1, "3".repeat(48), "Mason")
			active = sim.raid.living_ids(sim, raid.id)
		for id: String in active:
			_check(not seen.has(id), "The same id did not spawn twice")
			seen[id] = true
			defeated += int(not Rules.Engines.is_engine(sim.data.bandits[id].variant))
			sim.raid.hit(id, 1.0e6, Sim.position(sim.data.bandits[id]), true)
		if raid.state == "completed":
			break
		sim.clock = maxf(sim.clock, float(raid.reinforcement_at)) + 0.1
		sim.raid.advance(Rules.SIM_STEP)
	_check(defeated == expected and raid.state == "completed" and raid.repelled, "%d enemies defeated across all groups" % expected)
	_check(int(sim.data.td_reports[raid.owner].kills) == expected, "The report includes the complete army after reload")
	print("wave=%d heroes=%d total=%d peak=%d" % [wave, heroes, defeated, peak])

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("TD_LATE_WAVES_FAILED ", message)
