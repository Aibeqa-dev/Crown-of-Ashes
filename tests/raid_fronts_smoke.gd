extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const March = preload("res://scripts/raid_march.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for wave in [1, 6, 16, 31]:
		_try_wave(1848, wave)
	_try_wave(77417, 31)
	if failures == 0:
		print("RAID_FRONTS_SMOKE_OK one to four directions, valid spawns and reload")
	quit(mini(failures, 1))

func _try_wave(seed_value: int, wave: int) -> void:
	var sim := Sim.new()
	var path := "user://td-fronts-%d-%d-%d.json" % [Time.get_ticks_usec(), seed_value, wave]
	_check(sim.open(seed_value, path).is_empty(), "World opened")
	var hero := sim.login(1, "0".repeat(48), "Defender")
	Worlds.settle(sim, hero, 1, "oakwood")
	var raid: Dictionary = sim.data.first_raid
	raid.wave = wave
	sim.raid.start_raid(sim, raid, int(raid.due_minute))
	_check(raid.state == "active", "Valid settlement for wave %d" % wave)
	if raid.state != "active":
		return
	var frame: Dictionary = sim.raid.summary()
	var front_count: int = frame.fronts.size()
	_check(front_count == Rules.front_count(wave), "Wave %d should have %d fronts, got %d" % [wave, Rules.front_count(wave), front_count])
	var center := Sim.position(sim.data.buildings[raid.target])
	var occupied := {}
	var sector_counts := {}
	for id: String in sim.raid.living_ids(sim, raid.id):
		var enemy: Dictionary = sim.data.bandits[id]
		var point := Sim.position(enemy)
		if Rules.Engines.is_engine(enemy.variant) or enemy.has("crew"):
			continue
		var cell := Vector2i(point.round())
		var axis := Vector2i(int(enemy.front_x), int(enemy.front_y))
		_check(not occupied.has(cell) and not sim.is_obstacle(cell) and not sim.in_water(point), "Spawn cell is clear: " + str(cell))
		_check(point.distance_to(center) > Placement.TERRITORY, "Raid starts outside town")
		if front_count > 1:
			_check(March.direction_of(Vector2i((point - center).round())) == axis, "Raider belongs to its approach")
		occupied[cell] = true
		sector_counts[axis] = int(sector_counts.get(axis, 0)) + 1
	_check(sector_counts.size() == front_count, "Every marked front has raiders")
	if wave == 16:
		_check(sim.save() == OK, "Save in the middle of a multi-front raid")
		var restored := Sim.new()
		_check(restored.open(seed_value, path).is_empty(), "Load a multi-front raid")
		_check(restored.raid.summary().fronts.size() == front_count, "Directions persist")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _check(result: bool, message: String) -> void:
	if not result:
		failures += 1
		printerr("RAID_FRONTS_FAILED ", message)
