extends "res://tests/checks.gd"
## The black winter: its time, sight, food, packs out of the white, their fear of fire, a raid, the end and a saved world.
## godot --headless --path . -s tests/black_winter_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Winter = preload("res://scripts/winter.gd")
const BlackWinter = preload("res://scripts/black_winter.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Village = preload("res://tests/winter_worlds.gd")
const KEY := "abcdabcdabcdabcdabcdabcdabcdabcdabcdabcdabcdabcd"
const DAY := Calendar.DAY_SECONDS
const BLACK := 2.0 * Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS

var paths: Array[String] = []
var slowest := 0.0

func _run() -> void:
	check_time()
	check_sight_and_food()
	check_wolves()
	check_fire()
	check_raid_and_end()
	check_save()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("slowest step of the black winter: %.1f ms" % slowest)
	_finish()

func check_time() -> void:
	for seed_value in [1, 1848, 77]:
		var before := 0.0
		var air := Calendar.air_temperature(BLACK - DAY)
		var raging := 0
		for second in range(int(BLACK - DAY), int(BLACK + Calendar.SEASON_SECONDS + 200.0)):
			var gale := Calendar.blizzard(second, seed_value)
			_check(absf(gale - before) < 0.08, "the blizzard never jumps: %d" % second)
			_check(absf(Calendar.air_temperature(second) - air) < 1.0, "the air never jumps: %d" % second)
			before = gale
			air = Calendar.air_temperature(second)
			raging += int(Calendar.is_black(second))
			if Calendar.is_black(second):
				_check(Calendar.weather(second, seed_value) == "blizzard", "no break in the blizzard: %d" % second)
		_check(absf(raging - Calendar.black_seconds(0.0, 1.0e6)) <= 1.0 and raging > 1.7 * DAY, "about two days: %d s" % raging)
		_check(is_equal_approx(Calendar.blizzard_seconds(BLACK, BLACK + Calendar.SEASON_SECONDS, seed_value), Calendar.black_seconds(0.0, 1.0e6)), "the daily blizzards are not counted twice")
	for year in 6:
		var winter := (year + 1) * Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS
		_check(Calendar.is_black(winter + 400.0) == (year == 1), "once in a game: year %d" % year)

func check_sight_and_food() -> void:
	var sim := open_village(BLACK - DAY)
	var id: String = sim.sessions[1]
	_check(sim.snapshot(id).fog.sight[0].z == Fog.PLAYER_RADIUS, "the usual sight before the blizzard")
	var owner: String = sim.settlement_owner(id)
	var need := Winter.summary(sim, owner)
	var people := Winter.residents(sim, owner)
	var usual := ceili(people * Winter.severity(BLACK) * 2.0)
	_check(int(need.food_need) > usual * 1.7, "the plan asks for food for the black winter: %d against %d" % [need.food_need, usual])
	at(sim, BLACK + 200.0)
	_check(sim.snapshot(id).fog.sight[0].z == BlackWinter.HERO_SIGHT, "a few steps in the blizzard")
	var hero: Dictionary = sim.data.players[id]
	var eaten := {}
	for moment: float in [BLACK - DAY, BLACK + 200.0]:
		at(sim, moment)
		hero.satiety = 90.0
		sim._advance_player_needs(1.0)
		eaten[moment] = 90.0 - float(hero.satiety)
	_check(is_equal_approx(eaten[BLACK + 200.0], eaten[BLACK - DAY] * BlackWinter.HERO_HUNGER), "a hero gets hungry faster")

func check_wolves() -> void:
	var sim := open_village(BLACK + 200.0)
	var hero: Dictionary = sim.data.players[sim.sessions[1]]
	var place := away_from_fire(sim)
	hero.merge({"x": place.x, "y": place.y}, true)
	_check(pack(sim).is_empty(), "no wolves at first")
	var bitten := false
	var came := false
	for _step in 1800:
		step(sim)
		hero.warmth = 90.0
		if not came and not pack(sim).is_empty():
			came = true
			for id: String in pack(sim):
				var start := Sim.position(sim.data.animals[id])
				_check(start.distance_to(Sim.position(hero)) > BlackWinter.HERO_SIGHT, "a pack starts out of sight: %.1f" % start.distance_to(Sim.position(hero)))
			_check(sim.world_sounds.any(func(sound: Dictionary) -> bool: return sound.cue == BlackWinter.HOWL), "it howls")
		if float(hero.health) < 99.0:
			bitten = true
			break
	_check(came and bitten, "wolves come and bite a hero in the village without a fire: came %s, bitten %s" % [came, bitten])
	for id: String in pack(sim).duplicate():
		sim.wildlife.hit(id, 500.0, place)
	sim.data.black_winter.next_at = sim.clock + 500.0
	for _step in 30:
		step(sim)
	_check(pack(sim).is_empty(), "dead wolves are forgotten")
	_check(sim.data.drops.values().any(func(drop: Dictionary) -> bool: return drop.item == "wolf_hide"), "and leave their hides")

func check_fire() -> void:
	var sim := open_village(BLACK + 200.0)
	var hero: Dictionary = sim.data.players[sim.sessions[1]]
	var fire := ""
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == "campfire":
			fire = id
	var beside: Vector2i = sim.entrance_of(sim.data.buildings[fire])
	hero.merge({"x": beside.x, "y": beside.y, "health": 100.0}, true)
	step(sim)
	var before := Time.get_ticks_usec()
	_check(sim.black_winter.call_pack(4), "a pack finds the way to the fire")
	print("a pack costs the host %.1f ms" % ((Time.get_ticks_usec() - before) * 0.001))
	var nearest := INF
	for _step in 900:
		step(sim)
		for id: String in pack(sim):
			nearest = minf(nearest, Sim.position(sim.data.animals[id]).distance_to(Sim.position(hero)))
	_check(float(hero.health) >= 99.0, "nobody is bitten at a fire: %.0f" % float(hero.health))
	_check(nearest > 2.5 and nearest < BlackWinter.HERO_SIGHT, "the wolves wait around it in sight: %.1f" % nearest)

func check_raid_and_end() -> void:
	var sim := open_village(BLACK + 200.0)
	var raid: Dictionary = sim.data.first_raid
	sim.data.black_winter.next_at = sim.clock + 1.0
	var state: String = raid.get("state", "")
	raid.state = "active"
	_check(sim.raid.summary().get("state") == "active", "a raid goes on")
	sim.clock += 5.0
	sim.black_winter.advance()
	_check(pack(sim).is_empty(), "no wolves during a raid")
	raid.state = state
	sim.clock += 20.0
	sim.black_winter.advance()
	_check(not pack(sim).is_empty(), "they come after it")
	at(sim, BLACK + Calendar.SEASON_SECONDS - 20.0)
	for id: String in pack(sim):
		sim.data.animals[id].x = float(sim.data.animals[id].x) + 60.0
	sim.clock += 1.0
	sim.black_winter.advance()
	_check(pack(sim).is_empty(), "the wolves leave with the blizzard")
	_check(not sim.data.animals.keys().any(func(id: String) -> bool: return id.begins_with("storm_wolf")), "and nothing of them stays")

func check_save() -> void:
	var sim := open_village(BLACK + 200.0)
	_check(sim.black_winter.call_pack(3) and pack(sim).size() == 3, "call a pack")
	_check(sim.save() == OK, "save the black winter")
	var opened := Sim.new()
	_check(opened.open(1848, sim.save_path).is_empty(), "open it again")
	_check(pack(opened).size() == 3 and opened.data.animals.has(pack(opened)[0]) and opened.calendar_black(), "with the same wolves")
	opened.data.erase("black_winter")
	_check(opened.save() == OK and Sim.new().open(1848, sim.save_path).is_empty(), "a world from before the black winter opens")

func open_village(moment: float) -> Sim:
	var path := "user://black-winter-%d-%d.json" % [Time.get_ticks_usec(), paths.size()]
	paths.append(path)
	var sim := Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a world")
	var hero: String = sim.login(1, KEY, "Мирон")
	Village.settle(sim, hero, moment, {"firewood": 90, "camp_meal": 20})
	sim.data.mild_until = 0.0
	sim.intents[hero].grace_until = 0.0
	at(sim, moment)
	return sim

func at(sim: Sim, moment: float) -> void:
	sim.calendar_offset = moment - sim.clock

func step(sim: Sim) -> void:
	var before := Time.get_ticks_usec()
	sim.advance(0.05)
	slowest = maxf(slowest, (Time.get_ticks_usec() - before) * 0.001)

func pack(sim: Sim) -> Array:
	return sim.data.black_winter.pack

func away_from_fire(sim: Sim) -> Vector2:
	var middle := Vector2i(Sim.position(sim.data.settlements.values()[0]).round())
	for reach in range(3, 20):
		for turn in 16:
			var cell := middle + Vector2i((Vector2.from_angle(TAU * turn / 16.0) * reach).round())
			if sim.can_move(Vector2(cell)) and not sim.is_obstacle(cell) and not sim.footprint.has(cell) \
					and not sim.Services.has_nearby_heat(sim, Vector2(cell)):
				return Vector2(cell)
	return Vector2(middle)
