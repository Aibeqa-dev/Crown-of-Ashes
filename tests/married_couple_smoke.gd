extends "res://tests/checks.gd"
## Asylbek and Gulzhan: they come after the second raid, share a house, quarrel when they rest and make up.
## godot --headless --path . -s tests/married_couple_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/winter_worlds.gd")
const Glade = preload("res://tests/boss_worlds.gd")
const Couple = preload("res://scripts/married_couple.gd")
const Lines = preload("res://scripts/couple_lines.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const KEY := "abababababababababababababababababababababababab"
const STEP := 0.25

var sim: RefCounted
var hero := ""
var owner := ""
var path := ""
var him := ""
var her := ""

func _run() -> void:
	check_words()
	open_village()
	check_waves()
	check_refusal()
	if check_welcome():
		check_day_quarrel()
		check_interruptions()
		check_evening()
		check_widow()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if _passed:
		print("MARRIED_COUPLE_OK arrival, refusal, one house, quarrels by day and at the fire, orders, raids, reload and grief")
	quit(0 if _passed else 1)

func open_village() -> void:
	sim = Sim.new()
	path = "user://couple-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	Worlds.settle(sim, hero, 0.0, {"log": 6, "firewood": 40, "camp_meal": 20})
	owner = sim.settlement_owner(hero)
	quiet()
	sim.refresh_spatial()

func quiet() -> void:
	sim.data.first_raid.merge({"state": "scheduled", "due_at": 1.0e9, "due_minute": 1 << 40}, true)
	sim.data.map_events.next_at = 1.0e9

func live(seconds: float) -> void:
	for _index in ceili(seconds / STEP):
		sim.clock += STEP
		sim.newcomers.advance(STEP)
		sim.worker_system.advance_residents(sim, STEP)

func set_hour(hour: float) -> void:
	sim.calendar_offset += fposmod(hour * 60.0 - Routine.minute_of_day(sim.calendar_time()), 1440.0) * Calendar.DAY_SECONDS / 1440.0

func finish(wave: int, repelled: bool) -> void:
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"wave": wave, "owner": owner, "state": "active"}, true)
	sim.RaidStats.begin(sim, raid)
	sim.raid.finish_raid(sim, raid, repelled)
	quiet()
	sim.data.erase("mourning_until")

func check_words() -> void:
	for quarrel: Array in Lines.QUARRELS:
		_check(quarrel.any(func(line: Array) -> bool: return line[Lines.BLOW]), "every quarrel has a blow")
		_check(not quarrel.back()[Lines.BLOW], "and ends in peace")
		for line: Array in quarrel:
			_check(line.size() == 4 and not line[Lines.RU].is_empty() and not line[Lines.EN].is_empty(), "two languages: %s" % [line])
			_check(not line[Lines.BLOW] or line[Lines.SPEAKER] == Lines.WIFE, "only she has the ladle")

func check_waves() -> void:
	set_hour(22.0)
	finish(1, false)
	_check(not sim.data.newcomers.has("couple"), "nobody after the first wave")
	finish(2, false)
	_check(sim.data.newcomers.couple == "due", "they set out after the second one, even a lost one")
	live(2.0)
	_check(sim.data.refugees.is_empty(), "not at night")
	set_hour(6.1)
	live(1.5)
	var names: Array = sim.data.refugees.values().map(func(person: Dictionary) -> String: return person.name)
	_check(names == ["Асылбек", "Гульжан"], "only the two of them come in the morning: %s" % [names])
	_check(sim.newcomers.overview().couple, "the heroes hear who it is")

func check_refusal() -> void:
	live(1.0)
	set_hour(23.0)
	live(120.0)
	_check(sim.data.refugees.is_empty() and sim.data.newcomers.couple == "due", "without a house they leave and try again")
	set_hour(6.1)
	finish(3, true)
	sim.data.newcomers.count = 1
	sim.data.newcomers.due_minute = 0
	live(1.5)
	_check(sim.data.refugees.size() == 3, "the next morning they come together with a refugee: %d" % sim.data.refugees.size())

func check_welcome() -> bool:
	live(45.0)
	for id: String in sim.data.refugees:
		match sim.data.refugees[id].get("persona", ""):
			Couple.ASYLBEK: him = id
			Couple.GULZHAN: her = id
	_check(sim.snapshot(hero) != {}, "a snapshot")
	var spot := Rescues.point(sim.data.refugees[her])
	sim.data.players[hero].x = spot.x
	sim.data.players[hero].y = spot.y
	for npc: Dictionary in sim.data.npcs.values():
		if not npc.has("home"):
			npc.home = "elsewhere"
	var houses: Array = sim.data.buildings.keys().filter(func(id: String) -> bool: return sim.data.buildings[id].type == "house" and sim.data.buildings[id].owner == owner)
	var people: Array = sim.data.npcs.values()
	for index in houses.size():
		if index < people.size():
			people[index].home = houses[index]
		else:
			sim.data.buildings[houses[index]].progress = 50.0
	_check(sim.command(1, "welcome", [her]) == "guest_beds" and sim.data.refugees.size() == 3, "no free house, and nobody is lost")
	people[0].home = "elsewhere"
	sim.clock += 1.0
	var answer: String = sim.command(1, "welcome", [her])
	_check(answer == "couple_welcomed", "take them in: " + answer)
	if not sim.data.npcs.has(him) or not sim.data.npcs.has(her):
		_check(false, "both live in the village")
		return false
	_check(sim.data.npcs[him].home == houses[0] and sim.data.npcs[her].home == houses[0], "one house for two")
	_check(sim.data.npcs[him].spouse == her and sim.data.npcs[her].spouse == him, "they know each other")
	_check(sim.data.npcs[him].temper == Tempers.HENPECKED and sim.data.npcs[her].temper == Tempers.BOSSY, "tempers of their own")
	_check(sim.data.refugees.size() == 1 and sim.data.newcomers.couple == "home", "the other refugee still waits")
	finish(4, true)
	_check(sim.data.newcomers.couple == "home", "they come only once")
	sim.data.newcomers.erase("due_minute")
	set_hour(9.0)
	live(60.0)
	_check(sim.data.npcs[him].arrived and sim.data.npcs[her].arrived, "they reach their house")
	return true

func together() -> void:
	sim.data.npcs[her].x = sim.data.npcs[him].x
	sim.data.npcs[her].y = sim.data.npcs[him].y
	sim.worker_system.routes.erase(her)

func quarrelling() -> bool:
	return sim.data.npcs[him].job_status == Couple.SPAT and sim.data.npcs[her].job_status == Couple.SPAT

func wait_for_quarrel(seconds: float) -> bool:
	for _index in ceili(seconds / STEP):
		live(STEP)
		if quarrelling():
			return true
	return false

func check_day_quarrel() -> void:
	set_hour(9.0)
	live(1.0)
	together()
	sim.worker_system.couple._next_at = sim.clock
	_check(wait_for_quarrel(20.0), "they quarrel by day: %s, %s" % [sim.data.npcs[him].job_status, sim.data.npcs[her].job_status])
	var health := float(sim.data.npcs[him].health)
	var morale := float(sim.data.npcs[him].get("morale", 50.0))
	var heard := {}
	var pick := -1
	for _index in 240:
		live(STEP)
		var seen: Dictionary = sim.spatial_npc(sim.data.npcs[her])
		if not seen.has("spat"):
			break
		pick = seen.spat[0]
		if seen.spat[1] >= 0:
			heard[seen.spat[1]] = true
			_check(sim.spatial_npc(sim.data.npcs[him]).spat == seen.spat, "both are in the same scene")
			_check(Sim.position(sim.data.npcs[him]).distance_to(Sim.position(sim.data.npcs[her])) <= Couple.ARM + 0.01, "she stands beside him")
	_check(pick >= 0 and heard.size() == Lines.QUARRELS[pick].size(), "every line is heard: %s of %d" % [heard.keys(), pick])
	_check(not quarrelling() and float(sim.data.npcs[him].health) == health, "it ends and takes no health")
	_check(float(sim.data.npcs[him].morale) > morale, "peace cheers them up")
	live(20.0)
	_check(not quarrelling(), "not again at once")

func check_interruptions() -> void:
	together()
	sim.worker_system.couple._next_at = sim.clock
	_check(wait_for_quarrel(20.0), "one more quarrel")
	sim.data.first_raid.merge({"state": "active", "spawned_at": sim.clock - 1.0}, true)
	live(1.0)
	_check(not quarrelling() and sim.data.npcs[him].get("priority") == "shelter" and sim.data.npcs[her].get("priority") == "shelter", "a raid ends the quarrel")
	quiet()
	live(1.0)
	together()
	sim.worker_system.couple._next_at = sim.clock
	_check(wait_for_quarrel(20.0), "and another")
	sim.data.npcs[him].bag = sim.Pack.new_bag()
	sim.clock += 1.0
	var answer: String = sim.worker_system.assign_task(owner, him, {"kind": "gather", "item": "log", "amount": 5, "radius": 24})
	live(1.0)
	_check(answer == "task_assigned" and not quarrelling() and not sim.worker_system.couple.is_quarrelling(), "an order ends it: " + answer)
	sim.worker_system.clear_task(owner, him)
	sim.data.npcs[him].carried = 0
	sim.data.npcs[him].cargo = {}
	live(1.0)
	together()
	sim.worker_system.couple._next_at = sim.clock
	_check(wait_for_quarrel(20.0), "the last one before a reload")
	_check(sim.save() == OK, "save in the middle")
	sim = Sim.new()
	_check(sim.open(0, path).is_empty(), "reload")
	sim.login(1, KEY, "Мира")
	quiet()
	live(2.0)
	_check(not quarrelling() and sim.data.npcs[him].persona == Couple.ASYLBEK and sim.data.npcs[him].spouse == her, "after a reload they are at peace and still married")

func check_evening() -> void:
	set_hour(18.9)
	sim.worker_system.couple._next_at = 1.0e9
	var spats := int(sim.data.newcomers.spats)
	var side_by_side := false
	var quarrelled := false
	for _index in 280:
		live(STEP)
		quarrelled = quarrelled or quarrelling()
		if sim.data.npcs[him].job_status == Routine.AT_FIRE and sim.data.npcs[her].job_status == Routine.AT_FIRE:
			side_by_side = Sim.position(sim.data.npcs[him]).distance_to(Sim.position(sim.data.npcs[her])) < 1.5
	_check(side_by_side, "they sit side by side")
	_check(quarrelled and int(sim.data.newcomers.spats) >= spats + 1, "a scene at the fire every evening")
	set_hour(1.0)
	live(60.0)
	_check(sim.data.npcs[him].job_status == Routine.SLEEPING and Sim.position(sim.data.npcs[him]).is_equal_approx(Sim.position(sim.data.npcs[her])), "they sleep in one house")

func check_widow() -> void:
	set_hour(10.0)
	_check(not sim.spatial_npc(sim.data.npcs[him]).has("widowed"), "she is alive")
	sim.worker_system.forget(her)
	sim.data.npcs.erase(her)
	live(10.0)
	_check(sim.spatial_npc(sim.data.npcs[him]).get("widowed", false) and not quarrelling(), "he is left alone")
