extends SceneTree
## Raids start out of everybody's sight and run to the village from there.
## godot --headless --path . -s tests/raid_approach_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const March = preload("res://scripts/raid_march.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEYS := ["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "cccccccccccccccccccccccccccccccccccccccccccccccc"]
const STEP := 0.125

var sim: RefCounted
var middle := Vector2.ZERO
var failed := 0
var path := "user://raid-approach-%s.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for seed_value: int in [1848, 7, 42, 90210]:
		for wave: int in [1, 3, 9]:
			_check_run(seed_value, wave)
	_check_friends()
	_check_reload()
	_check_fight_on_the_way()
	_check_watched()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed == 0:
		print("RAID_APPROACH_SMOKE_OK hidden start, run to the village, engines, friends on every side, reload, fight on the way and a watched country")
	quit(mini(failed, 1))

## A village with a hero in its middle, just before the raid.
func _begin(seed_value: int, wave: int, heroes := 1) -> void:
	sim = Sim.new()
	sim.open(seed_value, path)
	var hero: String = sim.login(1, KEYS[0], "Мирон")
	Worlds.settle(sim, hero, wave, "oakwood")
	for index in range(1, heroes):
		sim.login(index + 1, KEYS[index], "Друг %d" % index)
	var altar: String = sim.altar_id(sim.settlement_owner(hero))
	middle = Sim.position(sim.data.buildings[altar])

func _put(session: int, where: Vector2) -> void:
	var hero: Dictionary = sim.data.players[sim.sessions[session]]
	hero.x = where.x
	hero.y = where.y
	hero.health = 100.0

func _spawn() -> int:
	var before := Time.get_ticks_usec()
	sim.raid.start_raid(sim, sim.data.first_raid, int(sim.data.first_raid.due_minute))
	return Time.get_ticks_usec() - before

func _living() -> Array[String]:
	return sim.raid.living_ids(sim, sim.data.first_raid.id)

func _seen() -> Array[String]:
	var sight: Array[Vector3i] = []
	for id: String in sim.sessions.values():
		var at := Sim.position(sim.data.players[id])
		sight.append(Vector3i(roundi(at.x), roundi(at.y), Fog.PLAYER_RADIUS))
	for npc: Dictionary in sim.data.npcs.values():
		sight.append(Vector3i(roundi(npc.x), roundi(npc.y), Fog.RESIDENT_RADIUS))
	return _living().filter(func(id: String) -> bool: return Fog.is_in_sight(Vector2i(Sim.position(sim.data.bandits[id]).round()), sight))

func _raid_step() -> void:
	sim.clock += STEP
	sim.raid.advance(STEP)

func _check_run(seed_value: int, wave: int) -> void:
	_begin(seed_value, wave)
	_put(1, middle + Vector2(0, 2))
	var label := "seed %d, raid %d" % [seed_value, wave]
	var cost := _spawn()
	if not _check(sim.data.first_raid.state == "active", label + ": the raid starts"):
		return
	_check(_seen().is_empty(), label + ": nobody sees the raiders appear")
	# Nobody attacks the hero, so that nothing stops the raiders on the way.
	sim.intents[sim.sessions[1]].grace_until = INF
	var walkers := _living().filter(func(id: String) -> bool:
		return not Engines.is_engine(sim.data.bandits[id].variant) and not sim.data.bandits[id].has("crew"))
	var start: String = walkers[0]
	var from := Sim.position(sim.data.bandits[start])
	var slowest := 0
	var fastest_run := 0.0
	var arrived := {}
	var seconds := 0.0
	while seconds < 60.0 and arrived.size() < walkers.size() and sim.data.first_raid.state == "active":
		var place := Sim.position(sim.data.bandits[start]) if sim.data.bandits.has(start) else Vector2.INF
		var tick := Time.get_ticks_usec()
		_raid_step()
		slowest = maxi(slowest, Time.get_ticks_usec() - tick)
		seconds += STEP
		if sim.data.bandits.has(start) and seconds <= 3.0:
			fastest_run = maxf(fastest_run, place.distance_to(Sim.position(sim.data.bandits[start])) / STEP)
		for id: String in walkers:
			if not sim.data.bandits.has(id) or Sim.position(sim.data.bandits[id]).distance_to(middle) <= March.RUN_END + 0.5:
				arrived[id] = true
	_check(arrived.size() == walkers.size(), label + ": everybody reaches the village, %d of %d" % [arrived.size(), walkers.size()])
	_check(fastest_run > 3.0, label + ": they run, %.1f" % fastest_run)
	print("%s: start %.0f from the village, %.0f ms; there in %.0f s, slowest step %.0f ms" % [label, from.distance_to(middle), cost / 1000.0, seconds, slowest / 1000.0])
	if wave >= 3:
		var shot := false
		for _step in 480:
			_raid_step()
			if not sim.data.first_raid.get("stones", []).is_empty():
				shot = true
				break
		_check(shot or sim.data.first_raid.state != "active", label + ": the catapult gets there and throws")

func _check_friends() -> void:
	_begin(1848, 2, 3)
	_put(1, middle + Vector2(22, 0))
	_put(2, middle + Vector2(-20, 0))
	_put(3, middle + Vector2(0, 20))
	_spawn()
	_check(sim.data.first_raid.state == "active" and _seen().is_empty(), "Three friends around the village see no raider appear")

func _check_reload() -> void:
	_begin(1848, 3)
	_spawn()
	sim.intents[sim.sessions[1]].grace_until = INF
	for _step in 16:
		_raid_step()
	var group := _living().size()
	_check(sim.save() == OK, "Save in the middle of the run")
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "Load in the middle of the run")
	var before := {}
	for id in _living():
		before[id] = Sim.position(sim.data.bandits[id]).distance_to(middle)
	for _step in 16:
		_raid_step()
	_check(_living().size() == group, "The whole group is still there")
	_check(_living().all(func(id: String) -> bool: return Sim.position(sim.data.bandits[id]).distance_to(middle) < before[id]), "A loaded group runs on")
	# The goal falls while they are still far away.
	var raid: Dictionary = sim.data.first_raid
	sim._damage_building(raid.target, 100000.0)
	_raid_step()
	_check(raid.state == "active" and sim.data.buildings.has(raid.target), "They choose another goal from afar")

func _check_fight_on_the_way() -> void:
	_begin(1848, 1)
	_spawn()
	var foe := _living()[0]
	var away := (Sim.position(sim.data.bandits[foe]) - middle).normalized()
	var hero: Dictionary = sim.data.players[sim.sessions[1]]
	for _step in 40:
		if Sim.position(sim.data.bandits[foe]).distance_to(middle) < 24.0:
			break
		_put(1, Sim.position(sim.data.bandits[foe]) - away * 0.8)
		_raid_step()
		if float(hero.health) < 100.0:
			break
	_check(float(hero.health) < 100.0, "A raider far from the village strikes a hero who stands in his way")

func _check_watched() -> void:
	_begin(1848, 1)
	# Eyes everywhere: residents do not have to be on a cell of their own for this.
	for x in range(-60, 61, 12):
		for y in range(-60, 61, 12):
			sim.data.npcs["eye_%d_%d" % [x, y]] = {"x": middle.x + x, "y": middle.y + y, "owner": "", "health": 100.0}
	_spawn()
	_check(sim.data.first_raid.state == "active" and _living().size() == int(sim.data.first_raid.size), "A raid comes even when every place is watched")

func _check(ok: bool, label: String) -> bool:
	if not ok:
		failed += 1
		printerr("RAID_APPROACH_SMOKE_FAILED ", label)
	return ok
