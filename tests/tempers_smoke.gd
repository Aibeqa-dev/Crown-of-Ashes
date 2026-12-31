extends "res://tests/checks.gd"
## People with tempers: who hides, who fights, who helps in a raid, and how they spend the evening at the fire.
## godot --headless --path . -s tests/tempers_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/winter_worlds.gd")
const Glade = preload("res://tests/boss_worlds.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Rescuers = preload("res://scripts/resident_rescuers.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const FiresideTalk = preload("res://scripts/fireside_talk.gd")
const KEY := "abababababababababababababababababababababababab"
const HOUR := Calendar.DAY_SECONDS / 24.0
const STEP := 0.25

var sim: RefCounted
var hero := ""
var owner := ""
var path := ""
var quiet_raid := {}

func _run() -> void:
	check_words()
	open_village()
	check_mix()
	check_dread()
	check_raid()
	check_helper()
	check_grave()
	check_fire()
	check_save()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if _passed:
		print("TEMPERS_OK mix, dread, volunteers, deserters, helpers, epitaphs, evening at the fire and an older world")
	quit(0 if _passed else 1)

func open_village() -> void:
	sim = Sim.new()
	path = "user://tempers-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	Worlds.settle(sim, hero, 0.0, {"log": 6, "firewood": 40, "camp_meal": 20})
	owner = sim.settlement_owner(hero)
	Glade.build(sim, owner, "shelter", Vector2i(Sim.position(sim.data.players[hero]).round()))
	for npc: Dictionary in sim.data.npcs.values():
		npc.role = "idle"
	calm()
	sim.refresh_spatial()

func calm() -> void:
	sim.data.bandits.clear()
	if quiet_raid.is_empty():
		quiet_raid = sim.data.first_raid.duplicate(true)
	sim.data.first_raid = quiet_raid.duplicate(true)
	sim.data.first_raid.merge({"id": "test", "state": "scheduled", "owner": owner, "due_at": 1.0e9, "due_minute": 1 << 40}, true)

func attack() -> void:
	sim.data.first_raid.merge({"state": "active", "spawned_at": sim.clock - 1.0, "spawned_count": 1}, true)

func ids() -> Array:
	return sim.data.npcs.keys()

func person(index: int) -> Dictionary:
	return sim.data.npcs[ids()[index]]

## Lets only the residents act, so that the raid cannot end or hurt anybody by itself.
func live(seconds: float) -> void:
	for _index in ceili(seconds / STEP):
		sim.clock += STEP
		sim.worker_system.advance_residents(sim, STEP)

func set_hour(hour: float) -> void:
	sim.calendar_offset += fposmod(hour * 60.0 - Routine.minute_of_day(sim.calendar_time()), 1440.0) * Calendar.DAY_SECONDS / 1440.0

func check_words() -> void:
	for temper: String in Tempers.KINDS:
		for language in ["ru", "en"]:
			_check(not Tempers.title(temper, language).is_empty() and not Tempers.about(temper, language).is_empty()
				and not Tempers.epitaph(temper, language).is_empty(), "words for %s in %s" % [temper, language])
	for temper: String in FiresideTalk.TEMPER_TALKS:
		_check(Tempers.KINDS.has(temper), "talks of " + temper)
		for talk: Array in FiresideTalk.TEMPER_TALKS[temper]:
			_check(talk.size() == 2 and talk[0].size() == 2 and talk[1].size() == 2, "a remark and an answer in two languages")

func check_mix() -> void:
	set_hour(12.0)
	for npc: Dictionary in sim.data.npcs.values():
		npc.erase("temper")
	live(1.0)
	var kinds := {}
	for npc: Dictionary in sim.data.npcs.values():
		kinds[npc.get("temper", "")] = true
	_check(kinds.size() == Tempers.COMMON.size() and not kinds.has(""), "six people have all five tempers: %s" % [kinds.keys()])
	var before: Array = sim.data.npcs.values().map(func(npc: Dictionary) -> String: return npc.temper)
	live(2.0)
	_check(before == sim.data.npcs.values().map(func(npc: Dictionary) -> String: return npc.temper), "a temper is for life")
	_check(sim.spatial_npc(person(0)).temper == person(0).temper, "everybody sees the temper")
	var fighter := {"fighter": "berserker", "owner": owner}
	Tempers.tick(sim, "f", fighter)
	_check(not fighter.has("temper"), "a clan fighter has none")
	# From here on everybody has a known temper: the order of the residents.
	for index in ids().size():
		person(index).temper = [Tempers.COWARD, Tempers.BRAVE, Tempers.MERRY, Tempers.GRUMPY, Tempers.KIND, Tempers.MERRY][index]

func check_dread() -> void:
	var raid: Dictionary = sim.data.first_raid
	raid.way_target = sim.altar_id(owner)
	raid.due_at = sim.calendar_time() + 60.0
	live(1.0)
	_check(person(0).get("priority") == "shelter", "the coward hides a minute before the raid")
	_check(not person(2).has("priority") and not person(1).has("priority"), "the others still work")
	raid.due_at = sim.calendar_time() + 20.0
	live(1.0)
	_check(person(2).get("priority") == "shelter" and person(3).get("priority") == "shelter", "now the others hide as well")
	_check(not person(1).has("priority"), "the brave one does not")
	calm()
	live(1.0)
	_check(not person(0).has("priority"), "no raid, no fear")

func check_raid() -> void:
	attack()
	live(1.0)
	var brave := person(1)
	_check(brave.get("volunteer", false) and Tempers.defends(brave) and sim.raid.is_guard(brave), "the brave one takes up arms")
	_check(sim.spatial_npc(brave).get("volunteer", false), "and everybody sees it")
	_check(person(2).get("priority") == "shelter" and not Tempers.defends(person(2)), "the merry one hides")
	var id := "raider"
	sim.data.bandits[id] = {"x": brave.x + 1.0, "y": brave.y, "health": 500.0, "max_health": 500.0, "raid_id": "test", "variant": "warrior", "owner": ""}
	live(3.0)
	_check(float(sim.data.bandits[id].health) < 500.0, "the volunteer strikes the raider: %s" % brave.job_status)
	brave.health = 45.0
	live(0.5)
	_check(brave.get("hides", false) and not brave.has("volunteer") and brave.get("priority") == "shelter", "badly wounded, the volunteer retreats")
	var coward := person(0)
	coward.role = "guard"
	coward.health = 100.0
	live(0.5)
	_check(Tempers.defends(coward), "a healthy coward stands on watch")
	coward.health = 40.0
	live(0.5)
	_check(coward.get("hides", false) and coward.get("priority") == "shelter", "a wounded coward leaves the post")
	calm()
	live(1.0)
	_check(not coward.has("hides") and not brave.has("hides") and Tempers.defends(coward), "after the raid everything is forgotten")
	coward.role = "idle"
	for npc: Dictionary in sim.data.npcs.values():
		npc.health = 100.0
		npc.erase("needs_care")
	live(1.0)

func check_helper() -> void:
	attack()
	var helper := person(4)
	var brave := person(1)
	live(1.0)
	brave.x = roundf(helper.x)
	brave.y = roundf(helper.y)
	var cell: Vector2i = sim.standing_cell(Sim.position(helper) + Vector2(3, 0))
	brave.x = cell.x
	brave.y = cell.y
	brave.health = 0.0
	sim.Wounded.fall(sim, brave)
	sim.data.bandits.raider = {"x": brave.x + 1.0, "y": brave.y, "health": 500.0, "max_health": 500.0, "raid_id": "test", "variant": "warrior", "owner": ""}
	live(3.0)
	_check(helper.job_status != Rescuers.HELPING and brave.has("raid_recover_at"), "nobody helps beside a raider")
	sim.data.bandits.clear()
	var helped := false
	for _index in 80:
		live(STEP)
		helped = helped or helper.job_status == Rescuers.HELPING
	_check(helped and not brave.has("raid_recover_at") and float(brave.health) > 0.0, "the kind soul lifts the wounded: %s" % helper.job_status)
	_check(sim.Chronicle.results(sim).village.saved == 1, "the results of the game remember it")
	live(1.0)
	_check(helper.get("priority") == "shelter", "and hides after that")
	calm()
	live(1.0)
	brave.health = 100.0
	brave.erase("needs_care")

func check_grave() -> void:
	attack()
	var id: String = ids()[5]
	var npc: Dictionary = sim.data.npcs[id]
	npc.role = "guard"
	npc.health = 0.0
	person(4).temper = Tempers.MERRY
	sim.Wounded.fall(sim, npc)
	npc.raid_recover_at = sim.clock
	live(0.5)
	_check(not sim.data.npcs.has(id) and sim.data.graves.back().temper == Tempers.MERRY, "the grave remembers the temper")
	person(4).temper = Tempers.KIND
	sim.data.erase("mourning_until")
	calm()
	live(1.0)

func check_fire() -> void:
	var grumpy := person(3)
	var tired := {"task": {"kind": "gather"}, "temper": Tempers.MERRY}
	var stubborn := {"task": {"kind": "gather"}, "temper": Tempers.GRUMPY}
	var id := "x"
	var late := posmod(id.hash(), Routine.SPREAD)
	var evening := (Routine.WORK_ENDS + late + 5 - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / 1440.0
	_check(sim.worker_system.routine._wish(evening, id, tired) == "fire" and sim.worker_system.routine._wish(evening, id, stubborn) == "", "the grumpy one works longer")
	for npc: Dictionary in sim.data.npcs.values():
		npc.morale = 50.0
	set_hour(20.5)
	live(25.0)
	for index in ids().size():
		_check(person(index).job_status == Routine.AT_FIRE, "%s sits at the fire: %s" % [person(index).temper, person(index).job_status])
	var fire := Vector2(float(grumpy.rest.x), float(grumpy.rest.y))
	for index in ids().size():
		_check(Sim.position(person(index)).distance_to(fire) <= Sim.position(grumpy).distance_to(fire) + 0.01, "nobody sits farther than the grumpy one")
	person(0).morale = 80.0
	live(4.0)
	_check(float(person(0).morale) > 81.0, "jokes cheer up more than a quiet fire: %.1f" % person(0).morale)
	for index in ids().size():
		if person(index).temper == Tempers.MERRY:
			person(index).temper = Tempers.COWARD
	person(0).morale = 80.0
	live(4.0)
	_check(is_equal_approx(float(person(0).morale), 80.0), "without a joker good spirits have a lower limit")
	person(2).temper = Tempers.MERRY
	for time in 600:
		var clip := FiresideTalk.clip_of("a", time, false, Tempers.GRUMPY)
		_check(clip in FiresideTalk.Motion.SEATED, "a seated clip")

func check_save() -> void:
	set_hour(12.0)
	var kept := {}
	for id: String in ids():
		kept[id] = person(ids().find(id)).temper
	person(0).erase("temper")
	kept.erase(ids()[0])
	_check(sim.save() == OK, "save")
	var again := Sim.new()
	_check(again.open(0, path).is_empty(), "reload")
	for id: String in kept:
		_check(again.data.npcs[id].temper == kept[id], "the temper survives a reload")
	sim = again
	sim.clock += 1.0
	live(1.0)
	_check(person(0).has("temper"), "people of an older world get a temper")
