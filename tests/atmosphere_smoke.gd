extends "res://tests/checks.gd"
## The raid is felt before it comes, and it leaves traces, wounded defenders, mourning and graves behind.

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/winter_worlds.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const Wounded = preload("res://scripts/wounded_guards.gd")
const FiresideTalk = preload("res://scripts/fireside_talk.gd")
const Motion = preload("res://scripts/snow_motion_3d.gd")
const Raids = preload("res://scripts/raid_system.gd")
const KEY := "abababababababababababababababababababababababab"
const HOUR := Calendar.DAY_SECONDS / 24.0
const STEP := 0.25

var sim: RefCounted
var hero := ""
var guard := ""
var path := ""

func _run() -> void:
	path = "user://atmosphere-%d.json" % Time.get_ticks_usec()
	open_village()
	check_dread()
	check_wounded()
	check_death()
	check_traces()
	check_save()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	_finish()

func open_village() -> void:
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	Worlds.settle(sim, hero, 0.0, {"log": 6, "firewood": 40, "camp_meal": 20})
	guard = sim.data.npcs.keys()[0]
	# Everybody hides and falls alike here. The tempers have a check of their own.
	for npc: Dictionary in sim.data.npcs.values():
		npc.temper = "merry"
	sim.data.npcs[guard].role = "guard"
	sim.data.npcs[guard].health = 100.0
	sim.data.first_raid.fixed_days = true

func check_dread() -> void:
	set_hour(12.0)
	sim.data.first_raid.due_at = sim.calendar_time() + Raids.Rules.WARNING + 5.0
	sim.data.first_raid.due_minute = Calendar.minutes(sim.data.first_raid.due_at)
	_check(not sim.raid.summary().has("side"), "nobody knows the side too early")
	pass_seconds(10.0)
	var side: Array = sim.raid.summary().get("side", [])
	_check(side.size() == 4 and absf(Vector2(side[0], side[1]).length() - 1.0) < 0.05, "the lookouts name the side: %s" % [side])
	_check(not people().any(func(npc: Dictionary) -> bool: return npc.has("priority")), "two minutes before the raid people still work")
	pass_seconds(Raids.Rules.WARNING - 20.0)
	for id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[id]
		_check((npc.get("priority", "") == "shelter") == (id != guard), "%s hides and the guard does not: %s" % [npc.name, npc.get("job_status")])
	for _index in 80:
		sim.advance(STEP)
		if sim.data.first_raid.state == "active":
			break
	_check(sim.data.first_raid.state == "active", "the raid comes")
	var front: Dictionary = sim.data.first_raid.fronts[0]
	_check(not sim.data.first_raid.way.is_empty() or Vector2(front.dx, front.dy).dot(Vector2(side[0], side[1])) > 0.5, "the raiders come from the side of the torches")

func check_wounded() -> void:
	calm_down()
	var npc: Dictionary = sim.data.npcs[guard]
	sim.raid.damage_guard(sim, npc, 1000.0)
	var player: Dictionary = sim.data.players[hero]
	player.x = npc.x + 1.0
	player.y = npc.y
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	_check(frame.get("fallen", {}).has(guard) and frame.npcs.get(guard, {}).has("fallen"), "everybody sees the wounded guard")
	pass_seconds(Raids.Rules.GUARD_RECOVERY + 2.0)
	_check(npc.get("state") == "downed", "nobody gets up alone in the middle of a raid")
	player.x = npc.x + 9.0
	_check(sim.command(1, "lift", [guard]) == "lift_far", "help needs a hand")
	pass_seconds(1.0)
	player.x = npc.x + 1.0
	player.y = npc.y
	var answer: String = sim.command(1, "lift", [guard])
	_check(answer == "guard_lifted" and float(npc.health) > 0.0 and not npc.has("raid_recover_at"), "a hero helps the guard up: " + answer)
	pass_seconds(1.0)
	_check(sim.command(1, "lift", [guard]) == "lift_late", "nobody lifts the guard twice")
	sim.raid.damage_guard(sim, npc, 1000.0)
	sim.data.first_raid.state = "completed"
	sim.data.first_raid.completed_at = sim.clock
	Wounded.raid_over(sim)
	pass_seconds(Wounded.HELP_SECONDS + 1.0)
	_check(sim.data.npcs.has(guard) and float(npc.health) > 50.0 and not npc.has("fell_at"), "after the raid the others help")

func check_death() -> void:
	sim.data.first_raid.state = "active"
	calm_down()
	var npc: Dictionary = sim.data.npcs[guard]
	npc.bag = sim.Pack.new_bag()
	sim.Pack.add(npc.bag, "stone", 3)
	var stones := lying("stone")
	sim.raid.damage_guard(sim, npc, 1000.0)
	pass_seconds(Wounded.WAIT_SECONDS + 1.0)
	_check(not sim.data.npcs.has(guard) and not sim.worker_system.routes.has(guard) and not sim.worker_system.overrides.has(guard), "a guard without help dies")
	_check(lying("stone") == stones + 3, "what the guard carried lies on the ground")
	var graves: Array = sim.data.get("graves", [])
	_check(graves.size() == 1 and graves[0].name == npc.name, "the guard has a grave with a name")
	var middle: Vector2 = Sim.position(sim.data.settlements[npc.owner])
	var place := Vector2(graves[0].x, graves[0].y)
	_check(place.distance_to(middle) >= Wounded.NEAREST - 1.0 and not sim.footprint.has(Vector2i(place)) and sim.world.is_walkable(Vector2i(place)), "the grave is behind the village")
	_check(Traces.mourns(sim), "the village mourns")
	for clock in 40:
		_check(FiresideTalk.clip_of("n1", clock * 3.0, true) == Motion.SIT, "mourners sit in silence")
	var player: Dictionary = sim.data.players[hero]
	player.x = place.x + 1.0
	player.y = place.y
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	_check(frame.get("graves", []).size() == 1 and frame.get("mourning", false), "the grave and the mourning are in the snapshot")

func check_traces() -> void:
	sim.data.first_raid = Raids.Rules.schedule_next(sim.data.first_raid, 1 << 30, "")
	sim.data.traces = []
	var middle := Vector2i(Sim.position(sim.data.settlements[sim.data.settlements.keys()[0]]).round())
	var free: Array[Vector2i] = []
	for y in range(-9, 10, 3):
		for x in range(-9, 10, 3):
			var cell := middle + Vector2i(x, y)
			if not sim.is_obstacle(cell) and sim.world.is_walkable(cell) and not sim.world.is_water(cell):
				free.append(cell)
	for index in 3:
		Traces.leave(sim, index, Vector2(free[index]))
		Traces.leave(sim, index, Vector2(free[index]) + Vector2(0.2, 0.0))
	_check(sim.data.traces.size() == 3, "one trace in one place: %d" % sim.data.traces.size())
	var before: int = sim.data.traces.size()
	var house := ""
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == "house":
			house = id
	sim.ruins._damage_building(house, 100000.0)
	_check(sim.data.traces.size() > before, "a lost house leaves charred logs")
	var player: Dictionary = sim.data.players[hero]
	player.x = middle.x
	player.y = middle.y + 2
	sim.refresh_spatial()
	_check(sim.snapshot(hero).get("traces", PackedInt32Array()).size() >= 9, "the traces are in the snapshot")
	set_hour(9.0)
	pass_seconds(60.0)
	_check(sim.data.traces.size() > before, "on the first day nobody clears")
	for trace: Dictionary in sim.data.traces:
		trace.at = sim.calendar_time() - Traces.CLEARED_AFTER
	var cleared := false
	for _index in 1200:
		sim.advance(STEP)
		cleared = cleared or people().any(func(npc: Dictionary) -> bool: return npc.get("job_status") == Traces.TASK)
		if sim.data.traces.is_empty():
			break
	_check(cleared and sim.data.traces.size() <= 1, "the residents clear the field: %d left" % sim.data.traces.size())
	Traces.leave(sim, Traces.CRATER, Vector2(free[0]))
	sim.data.traces.back().at = sim.calendar_time() - Traces.GONE_AFTER - 1.0
	Traces.advance(sim)
	_check(sim.data.traces.all(func(trace: Dictionary) -> bool: return sim.calendar_time() - float(trace.at) < Traces.GONE_AFTER), "old traces are gone")

func check_save() -> void:
	for step in 12:
		Traces.leave(sim, Traces.CRATER, Sim.position(sim.data.players[hero]) + Vector2(step, step))
	var traces: Array = sim.data.traces.duplicate(true)
	_check(not traces.is_empty(), "a trace")
	_check(sim.save() == OK, "save the world")
	var again := Sim.new()
	_check(again.open(1848, path).is_empty() and again.data.traces.size() == traces.size() and again.data.graves.size() == 1, "traces and graves come back")

## The raid goes on, but its raiders are too far away to disturb the check.
func calm_down() -> void:
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		bandit.x = 500.0 + id.hash() % 20
		bandit.y = 500.0
		sim.snowbound[id] = {"until": INF}

func people() -> Array:
	return sim.data.npcs.values()

func lying(item: String) -> int:
	var count := 0
	for drop: Dictionary in sim.data.drops.values():
		if drop.item == item:
			count += int(drop.qty)
	return count

func set_hour(hour: float) -> void:
	var day := floorf(sim.calendar_time() / Calendar.DAY_SECONDS) * Calendar.DAY_SECONDS
	sim.calendar_offset += day + Calendar.DAY_SECONDS + (hour * 60.0 - Calendar.START_MINUTE) / 60.0 * HOUR - sim.calendar_time()

func pass_seconds(seconds: float) -> void:
	for _index in ceili(seconds / STEP):
		sim.advance(STEP)
