extends "res://tests/checks_aloud.gd"
## The great assault of day 30: all the leaders together, the victory, the deeds of everybody, and the game without an end.

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Chronicle = preload("res://scripts/chronicle.gd")
const GameOver = preload("res://scripts/game_over.gd")
const Wounded = preload("res://scripts/wounded_guards.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const HERO := "555555555555555555555555555555555555555555555555"
const FRIEND := "666666666666666666666666666666666666666666666666"
const HOUR := 19 * 60

var path := "user://victory-%d.json" % Time.get_ticks_usec()
var sim: Sim
var hero: String
var friend: String
var owner: String

func _run() -> void:
	_calendar()
	_open_world()
	_deeds()
	_assault()
	_after_loading()
	_play_on()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	_finish()

func _calendar() -> void:
	var before := {"id": "x", "state": "completed", "repelled": true, "serial": 14, "wave": 14, "due_minute": 27 * 1440 + HOUR, "slot_minute": HOUR}
	var assault := Rules.schedule_next(before, 27 * 1440 + HOUR)
	_check(int(assault.day) == Rules.FINAL_DAY and Rules.is_final(assault), "the raid of day 30 is the great assault")
	assault.merge({"state": "completed", "repelled": false}, true)
	var again := Rules.schedule_next(assault, int(assault.due_minute))
	_check(int(again.day) == 32 and Rules.is_final(again), "it comes again while nobody has repelled it")
	assault.repelled = true
	var next := Rules.schedule_next(assault, int(assault.due_minute))
	next.state = "completed"
	_check(not Rules.is_final(next) and next.won and not Rules.is_final(Rules.schedule_next(next, int(next.due_minute))), "and never after the victory")
	var older := {"state": "scheduled", "fixed_days": true, "day": 44, "wave": 20, "due_at": 1.0e6, "scenario": "army"}
	Rules.restore_schedule(older, 0.0)
	_check(Rules.is_final(older), "a world that is already older meets it next")

func _open_world() -> void:
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, HERO, "Mason")
	Worlds.settle(sim, hero, 1, "oakwood")
	friend = sim.login(2, FRIEND, "Archer")
	owner = sim.settlement_owner(hero)
	_check(int(sim.data.chronicle.since) == 1 and not sim.snapshot(hero).has("victory"), "nothing is won yet")

func _deeds() -> void:
	var middle := Vector2i(Sim.position(sim.data.settlements[owner]))
	var before := _village("built")
	for index in 2:
		var site: String = sim.place_building(owner, "campfire", middle + Vector2i(16 + 3 * index, 0), {})
		if index == 0:
			sim.intents[hero].work_on = site
			sim.intents[friend].work_on = site
		sim.worker_system.construct(sim, sim.data.buildings[site], 1.0e4)
		_check(float(sim.data.buildings[site].progress) >= 100.0, "the building stands")
		for id: String in [hero, friend]:
			sim.intents[id].erase("work_on")
	_check(_deed(hero, "built") == 1 and _deed(friend, "built") == 1 and _village("built") == before + 1, "whoever helps has built it, and otherwise the village")
	var player: Dictionary = sim.data.players[friend]
	sim.data.players[hero].merge({"x": player.x, "y": player.y}, true)
	_check(sim.fallen.fall(sim, friend) and sim.fallen.lift(sim, hero, friend) == "lifting", "a friend falls and is helped")
	sim.fallen._raise(sim, friend)
	_check(_deed(hero, "saved") == 1 and _deed(friend, "fell") == 0, "whoever helps a friend up has saved one")
	sim.respawn(friend, player)
	_check(_deed(friend, "fell") == 1, "a death counts")

func _assault() -> void:
	var raid := Rules._schedule_at({"state": "scheduled", "id": "assault", "serial": 15, "wave": 15,
		"target": "", "owner": "", "loot_pending": {}}, HOUR, 29 * 1440)
	sim.data.first_raid = raid
	sim.data.raids_repelled[owner] = 14
	sim.calendar_offset = float(raid.due_at) - sim.clock + 0.2
	sim.raid.advance(0.0)
	_check(raid.state == "active" and int(raid.day) == 30, "the great assault begins")
	var public: Dictionary = sim.raid.summary()
	_check(public.bosses.size() == Rules.Bosses.ORDER.size() and public.scenario == "final", "all the leaders come together: %d" % public.bosses.size())
	_check(int(raid.size) == ceili(Rules.group_size(15, 30, 2) * Rules.FINAL_FORCE) and public.fronts.size() > 1, "a larger force from several sides: %d from %d" % [int(raid.size), public.fronts.size()])
	var victim: String = sim.data.npcs.keys().filter(func(id: String) -> bool: return sim.data.npcs[id].has("fighter"))[0]
	var fallen_name: String = sim.data.npcs[victim].name
	Wounded._bury(sim, victim, sim.data.npcs[victim])
	var slain := {hero: 0, "": 0}
	for _round in 60:
		for id: String in sim.raid.living_ids(sim, raid.id):
			var bandit: Dictionary = sim.data.bandits[id]
			var engine: bool = Rules.Engines.is_engine(bandit.variant)
			var by_hero: bool = not engine and slain[hero] < 7
			if by_hero:
				sim._hit_bandit(sim.data.players[hero], id, 1.0e6, Sim.position(bandit), true)
			else:
				sim.raid.hit(id, 1.0e6, Sim.position(bandit), true, "", "trap", "")
			slain[hero if by_hero else ""] += int(not engine)
		if raid.state != "active":
			break
		raid.reinforcement_at = 0.0
		for _step in 20:
			sim.clock += Rules.SIM_STEP
			sim.raid.advance(Rules.SIM_STEP)
	_check(raid.state == "completed" and raid.repelled, "the great assault is beaten")
	_check(not sim.data.has("victory"), "the village takes a breath first")
	for _step in ceili((Rules.AFTERMATH + 1.0) / 0.1):
		sim.advance(0.1)
	var record: Dictionary = sim.snapshot(friend).get("victory", {})
	_check(not record.is_empty() and int(record.day) >= 30 and int(record.wave) == 15 and int(record.repelled) == 15, "then it has won: %s" % record)
	var results: Dictionary = record.results
	_check(results.heroes.size() == 2 and results.heroes[0].id == hero and int(results.heroes[0].kills) == 7 and int(results.village.kills) == slain[""]
		and int(record.kills) == 7 + slain[""], "every raider is counted once: %s" % slain)
	_check(results.lost == [fallen_name] and int(results.lost_count) == 1, "the dead are named")
	var clock := sim.clock
	for _step in 10:
		sim.advance(0.1)
	_check(sim.clock == clock and sim.command(1, "found", []) == "game_won", "the world stands still and takes no orders")

func _after_loading() -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while sim._writing != null and Time.get_ticks_msec() < deadline:
		sim.advance(0.1)
		OS.delay_msec(10)
	var record := JSON.stringify(sim.data.victory.results.lost)
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty() and GameOver.stands_still(sim), "a won world still waits after loading")
	sim.login(1, HERO, "Mason")
	sim.login(2, FRIEND, "Archer")
	_check(JSON.stringify(sim.snapshot(hero).victory.results.lost) == record and preload("res://scripts/world_summary.gd").facts_of(sim.data).won, "with the same results")

func _play_on() -> void:
	_check(sim.command(2, "play_on", []) == "played_on" and sim.command(1, "play_on", []).is_empty(), "any player lets it go on, once")
	var clock := sim.clock
	sim.advance(0.1)
	var raid: Dictionary = sim.data.first_raid
	_check(sim.clock > clock and not sim.snapshot(hero).has("victory"), "the world goes on")
	_check(raid.state == "scheduled" and int(raid.wave) == 16 and not Rules.is_final(raid) and raid.won, "and the ordinary raids too")
	sim.ruins._damage_building(sim.altar_id(owner), 1.0e6)
	var over: Dictionary = sim.snapshot(hero).game_over
	_check(over.get("won", false) and over.results.heroes.size() == 2, "a later defeat remembers the victory and the deeds")
	_check(sim.command(1, "play_on", []).is_empty() and GameOver.is_over(sim), "and is final")

func _deed(id: String, deed: String) -> int:
	return int(sim.data.chronicle.deeds.get(id, {}).get(deed, 0))

func _village(deed: String) -> int:
	return _deed(Chronicle.VILLAGE, deed)
