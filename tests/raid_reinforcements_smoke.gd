extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for total: int in [50, 100, 250, 500]:
		_test_groups(total, total == 100)
	if failed == 0:
		print("RAID_REINFORCEMENTS_SMOKE_OK 50, 100, 250 and 500 raiders, live limit and reload")
	quit(mini(failed, 1))

func _test_groups(total: int, reload: bool) -> void:
	var path := "user://td-reinforcements-%d-%d.json" % [total, Time.get_ticks_usec()]
	var sim := Sim.new()
	_check(sim.open(1848, path).is_empty(), "Open temporary world")
	var hero := sim.login(1, "3".repeat(48), "Defender")
	Worlds.settle(sim, hero, 1, "oakwood")
	var raid: Dictionary = sim.data.first_raid
	raid.wave = 20
	sim.raid.start_raid(sim, raid, int(raid.due_minute))
	_check(raid.state == "active", "First group appeared")
	if raid.state != "active":
		return
	# Force these exact stress counts without changing the production balance.
	raid.size = total
	var seen := {}
	var defeated := 0
	var peak := 0
	for group in range(total):
		var alive: Array[String] = sim.raid.living_ids(sim, raid.id)
		peak = maxi(peak, alive.size())
		_check(not alive.is_empty() and alive.size() <= sim.raid.MAX_ACTIVE, "Population limit for %d" % total)
		_check(int(sim.raid.summary().remaining) == total - defeated, "Remaining count for %d" % total)
		for id in alive:
			_check(not seen.has(id), "Unique raider ID " + id)
			seen[id] = true
			defeated += int(not Rules.Engines.is_engine(sim.data.bandits[id].variant))
			sim.raid.hit(id, 1.0e6, Sim.position(sim.data.bandits[id]), true)
		if defeated == total:
			_check(raid.state == "completed" and raid.repelled, "Wave ended after every group")
			_check(sim.data.raids_repelled.get(raid.owner, 0) == 1, "Exactly one victory awarded")
			break
		_check(raid.state == "active" and not raid.has("completed_at"), "No early victory between groups")
		if reload and group == 0:
			_check(sim.save() == OK, "Save between squads")
			sim = Sim.new()
			_check(sim.open(1848, path).is_empty(), "Restore queued squads")
			raid = sim.data.first_raid
			_check(int(raid.spawned_count) == defeated, "Save retained the spawn cursor")
		sim.clock = float(raid.reinforcement_at) + 0.1
		sim.raid.advance(Rules.SIM_STEP)
	_check(defeated == total, "%d raiders spawned, got %d" % [total, defeated])
	print("TD total=%d peak=%d" % [total, peak])
	for suffix in ["", ".bak"]:
		var file := ProjectSettings.globalize_path(path + suffix)
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(file)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("TD_REINFORCEMENTS_FAILED ", message)
