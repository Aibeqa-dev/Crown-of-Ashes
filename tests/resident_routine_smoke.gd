extends SceneTree
## A day of the village: work, supper at the fire, sleep at home, work again. Orders, the watch and raids come before rest.

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/winter_worlds.gd")
const Glade = preload("res://tests/boss_worlds.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const KEY := "abababababababababababababababababababababababab"
const HOUR := Calendar.DAY_SECONDS / 24.0
const STEP := 0.25

var sim: RefCounted
var hero := ""
var owner := ""
var path := ""
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	open_village()
	check_day()
	check_orders()
	check_watch_and_raid()
	check_damage()
	check_save()
	check_storm()
	check_without_fire()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed:
		quit(1)
		return
	print("RESIDENT_ROUTINE_OK supper, sleep, morning, orders at night, watch, raid, lost homes, save, storm and a village without a fire")
	quit(0)

func open_village() -> void:
	sim = Sim.new()
	path = "user://resident-routine-%d.json" % Time.get_ticks_usec()
	check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	Worlds.settle(sim, hero, 0.0, {"log": 6, "firewood": 40, "camp_meal": 20})
	owner = sim.settlement_owner(hero)
	var houses: Array = buildings("house")
	for index in people().size():
		var npc := person(index)
		npc.tool = "axe"
		npc.clothing = "clothing"
		if index < houses.size():
			npc.home = houses[index]
	Glade.build(sim, owner, "shelter", Vector2i(Sim.position(sim.data.players[hero]).round()))
	sim.data.first_raid.due_at = 1.0e9
	sim.data.first_raid.due_minute = 1 << 40
	sim.refresh_spatial()

func check_day() -> void:
	set_hour(12.0)
	order(1, {"kind": "gather", "item": "log", "amount": 500, "radius": 24})
	var worked := false
	for _index in 240:
		sim.advance(STEP)
		worked = worked or person(1).job_status in ["working", "moving", "delivering"]
		check(not people().any(func(id: String) -> bool: return sim.data.npcs[id].has("rest")), "nobody rests at noon")
	check(worked, "the woodcutter works by day: %s" % person(1).job_status)
	set_hour(18.7)
	pass_hours(3.2)
	for index in people().size():
		check(person(index).job_status == Routine.AT_FIRE, "%s sits at the fire at ten: %s" % [person(index).name, person(index).job_status])
	check(person(1).get("cargo", {}).is_empty() and int(person(0).carried) == 0, "the last load is in the store")
	var seats := {}
	for id in people():
		seats[Vector2i(Sim.position(sim.data.npcs[id]).round())] = true
	check(seats.size() == people().size(), "everybody has a seat of their own")
	var fire := Sim.position(sim.data.buildings[buildings("campfire")[0]])
	var seen: Dictionary = sim.spatial_npc(person(2))
	check(Vector2(seen.facing_x, seen.facing_y).normalized().is_equal_approx((fire - Sim.position(person(2))).normalized()), "faces look at the fire")
	check(float(person(2).morale) > 52.0, "company lifts the spirits: %.1f" % person(2).morale)
	pass_hours(3.0)
	var houses := buildings("house")
	for index in people().size():
		var npc := person(index)
		check(npc.job_status == Routine.SLEEPING and Routine.is_indoors(npc), "%s sleeps under a roof at one: %s" % [npc.name, npc.job_status])
		if index < houses.size():
			check(Vector2i(Sim.position(npc).round()) == sim.entrance_of(sim.data.buildings[houses[index]]), "%s sleeps at home" % npc.name)
	check(visible_people() == 0, "nobody is seen behind the doors")
	set_hour(4.5)
	var got_up := {}
	for _index in int(2.0 * HOUR / STEP):
		sim.advance(STEP)
		for id in people():
			if not got_up.has(id) and not sim.data.npcs[id].has("rest"):
				got_up[id] = snappedf(sim.clock, 1.0)
	check(got_up.size() == people().size(), "all are up in the morning")
	var moments := {}
	for moment: float in got_up.values():
		moments[moment] = true
	check(moments.size() > 2, "people do not get up all at once")
	pass_hours(1.0)
	check(person(1).job_status in ["working", "moving", "delivering"], "the woodcutter is back at work: %s" % person(1).job_status)
	check(visible_people() == people().size(), "everybody is outside again")

func check_orders() -> void:
	set_hour(1.0)
	pass_hours(1.0)
	check(person(1).job_status == Routine.SLEEPING, "asleep before the order: %s" % person(1).job_status)
	check(order(2, {"kind": "gather", "item": "log", "amount": 500, "radius": 24}) == "task_assigned", "give an order at night")
	pass_hours(1.0)
	check(not person(2).has("rest") and person(2).job_status not in Routine.STATUSES, "it is carried out at once: %s" % person(2).job_status)
	check(person(1).job_status == Routine.SLEEPING, "the others sleep on")
	check(sim.worker_system.clear_task(owner, people()[2]) in ["task_cancelled", "task_pending"], "take it back")
	pass_hours(1.0)
	check(person(2).job_status in [Routine.SLEEPING, Routine.TO_BED], "without the order he goes back to bed: %s" % person(2).job_status)
	var spot: Vector2i = sim._clear_standing_cell(Vector2i(Sim.position(sim.data.players[hero]).round()) + Vector2i(0, 2), Vector2i.ZERO)
	check(sim.worker_system.order(owner, people()[3], spot) == "ordered", "call a sleeper outside")
	var came := false
	for _index in 80:
		sim.advance(STEP)
		came = came or Sim.position(person(3)).distance_to(Vector2(spot)) < 0.1
	check(came, "he comes")
	order(2, {"kind": "gather", "item": "log", "amount": 500, "radius": 24})
	set_hour(21.9)
	pass_hours(1.0)
	check(person(2).has("rest"), "the next evening is free again: %s" % person(2).job_status)

func check_watch_and_raid() -> void:
	set_hour(20.0)
	check(sim.worker_system.assign_job(owner, people()[4], "guard") == "job_assigned", "post a guard")
	pass_hours(5.0)
	check(not person(4).has("rest") and person(4).job_status == "guard", "the guard stands on the tower at night: %s" % person(4).job_status)
	var raid: Dictionary = sim.data.first_raid
	sim.raid.start_raid(sim, raid, Calendar.minutes(sim.calendar_time()))
	check(raid.state == "active", "start a real raid: %s" % raid.state)
	for index in [0, 1, 2, 3, 5]:
		sim.worker_system.tick_resident(sim, people()[index], person(index), STEP)
		check(person(index).job_status in ["sheltered", "seeking_shelter"], "the alarm wakes %s: %s" % [person(index).name, person(index).job_status])
	sim.worker_system.tick_resident(sim, people()[4], person(4), STEP)
	check(not Routine.is_indoors(person(4)), "the guard does not hide")
	for id: String in sim.data.bandits.keys():
		if not str(sim.data.bandits[id].get("raid_id", "")).is_empty():
			sim.data.bandits.erase(id)
	raid.merge({"state": "scheduled", "due_at": 1.0e9, "due_minute": 1 << 40}, true)
	set_hour(1.0)
	pass_hours(1.0)
	check(person(1).job_status == Routine.SLEEPING, "after the raid people go back to bed: %s" % person(1).job_status)
	sim.worker_system.assign_job(owner, people()[4], "idle")

func check_damage() -> void:
	set_hour(1.0)
	pass_hours(1.0)
	var home: String = person(3).home
	sim.data.buildings[home].progress = 50.0
	pass_hours(1.5)
	check(person(3).job_status == Routine.SLEEPING and Routine.is_indoors(person(3)), "whoever lost the house finds another roof: %s" % person(3).job_status)
	sim.data.buildings[home].progress = 100.0

func check_save() -> void:
	set_hour(1.0)
	pass_hours(1.0)
	check(sim.save() == OK, "save at night")
	while sim._writing != null and not sim.save_done():
		OS.delay_msec(5)
	var again := Sim.new()
	check(again.open(1848, path).is_empty(), "open the world again")
	again.calendar_offset = sim.calendar_offset
	sim = again
	hero = sim.login(1, KEY, "Мира")
	check(person(1).job_status == Routine.SLEEPING, "the save keeps the sleepers")
	for _index in 8:
		sim.advance(STEP)
	check(person(1).job_status == Routine.SLEEPING and Routine.is_indoors(person(1)), "they sleep on")
	# A world from before the routine knows nothing of all this.
	for id in people():
		for field in ["rest", "works_until"]:
			sim.data.npcs[id].erase(field)
		sim.data.npcs[id].merge({"job_status": "idle", "state": "idle"}, true)
	pass_hours(1.5)
	check(person(1).job_status == Routine.SLEEPING, "an older world gets the routine")

func check_storm() -> void:
	set_hour(8.0)
	for _index in 4:
		sim.advance(STEP)
	set_hour(21.0)
	sim.worker_system.routine.plans.clear()
	sim.gale = true
	check(sim.worker_system.routine._plan(sim, people()[1], person(1), "fire").kind .is_empty(), "nobody sits outside in a storm")
	sim.gale = false

func check_without_fire() -> void:
	set_hour(12.0)
	for _index in 8:
		sim.advance(STEP)
	for id: String in buildings("campfire") + buildings("house") + buildings("shelter"):
		sim.data.buildings[id].progress = 50.0
	set_hour(20.9)
	pass_hours(1.0)
	check(not person(1).has("rest"), "without a fire the work goes on in the evening: %s" % person(1).job_status)
	pass_hours(3.0)
	check(person(1).job_status == Routine.SLEEPING and not Routine.is_indoors(person(1)), "without a roof people sleep outside: %s" % person(1).job_status)
	check(sim.spatial_npc(person(1)).get("snow") == Drifts.SLEEP, "they lie on the ground")
	pass_hours(5.0)
	check(not person(1).has("rest"), "and get up in the morning")

func people() -> Array:
	return sim.data.npcs.keys()

func person(index: int) -> Dictionary:
	return sim.data.npcs[people()[index]]

func buildings(kind: String) -> Array:
	return sim.data.buildings.keys().filter(func(id: String) -> bool:
		return sim.data.buildings[id].type == kind and sim.data.buildings[id].owner == owner)

func order(index: int, task: Dictionary) -> String:
	return sim.worker_system.assign_task(owner, people()[index], task)

func visible_people() -> int:
	sim.refresh_spatial()
	return sim.snapshot(hero).npcs.size()

## Moves the calendar on to this hour and leaves the clock of the work alone.
func set_hour(hour: float) -> void:
	# A falling tree may have hit somebody, and care comes before rest.
	for id in people():
		sim.data.npcs[id].health = 100.0
	var now := Routine.minute_of_day(sim.calendar_time()) / 60.0
	sim.calendar_offset += fposmod(hour - now, 24.0) * HOUR
	while Calendar.is_winter(sim.calendar_time()):
		sim.calendar_offset += Calendar.DAY_SECONDS

func pass_hours(hours: float) -> void:
	for _index in roundi(hours * HOUR / STEP):
		sim.advance(STEP)

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("RESIDENT_ROUTINE_FAILED ", message)
