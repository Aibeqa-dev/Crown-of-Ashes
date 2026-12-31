extends "res://tests/raid_warriors_smoke.gd"
## Features that were made side by side and meet in one world: traps under crews, engines and new raiders,
## stones and arrows around a fallen hero, fire at a house with belongings.
## godot --headless --path . -s tests/all_together_smoke.gd

const Traps = preload("res://scripts/trap_system.gd")
const Homes = preload("res://scripts/homes.gd")

func _run() -> void:
	check_crew_in_trap()
	check_engine_over_traps()
	check_engine_in_tar()
	check_special_raiders_in_traps()
	check_fallen_under_fire()
	check_burning_home()
	check_reload_together()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("ALL_TOGETHER_OK crews, engines and raiders in traps, fallen heroes under stones and arrows, burning homes, reload")
	quit(0)

func check_crew_in_trap() -> void:
	arrive(2)
	keep_only_crew("ram")
	var id := engine("ram")
	var ram: Dictionary = sim.data.bandits[id]
	move_to(village.player, Vector2(60, 0))
	move_to(ram, Vector2(14, 0))
	var mates := Engines.crew(sim, id)
	var caught: Dictionary = sim.data.bandits[mates[0]]
	var free: Dictionary = sim.data.bandits[mates[1]]
	caught.health = 500.0
	raise(Traps.JAWS, Vector2i(14, 1))
	move_to(caught, Vector2(14, 1))
	move_to(free, Vector2(14, -1))
	free.held_until = sim.clock + 3.0
	free.held_x = free.x
	free.held_y = free.y
	free.held_by = Traps.JAWS
	both(0.25)
	_check(caught.get("held_by", "") == Traps.JAWS, "a raider who pushes the ram steps into the jaws")
	var start := Sim.position(ram)
	for _i in 8:
		both(0.25)
	_check(Sim.position(caught).distance_to(Vector2(14, 1)) < 0.05 and caught.has("held_by"), "the jaws hold him although he pushes")
	_check(Sim.position(ram).distance_to(start) < 0.05, "nobody pushes while the whole crew is caught")
	for _i in 60:
		both(0.25)
	_check(not caught.has("held_by") and Sim.position(ram).distance_to(start) > 1.0, "the ram rolls on when they are free")

func check_engine_over_traps() -> void:
	arrive(2)
	var id := only("ram")
	var ram: Dictionary = sim.data.bandits[id]
	var pit := raise(Traps.PIT, Vector2i(14, 0))
	move_to(ram, Vector2(14, 0))
	var full := float(ram.health)
	sim.traps.advance(0.25)
	_check(float(ram.health) == full and not sim.data.buildings[pit].has("sprung"), "a ram rolls over a pit")
	sim.data.bandits.erase(id)

func check_engine_in_tar() -> void:
	arrive(3)
	keep_only_crew("catapult")
	var id := engine("catapult")
	var catapult: Dictionary = sim.data.bandits[id]
	var tar := raise(Traps.TAR, Vector2i(14, 0))
	move_to(catapult, Vector2(14, 0))
	move_to(village.player, Vector2(14, 5))
	_check(sim.traps.pace(id) == Traps.TAR_PACE, "tar holds the wheels")
	var full := float(catapult.health)
	sim._bow_hit(village.player, Vector2.UP, id)
	_check(sim.data.buildings[tar].has("alight"), "an arrow at the catapult lights the tar below it")
	var wound := full - float(catapult.health)
	for _i in 12:
		both(0.25)
	_check(full - float(catapult.health) > wound + 10.0, "the catapult burns: %.0f lost" % (full - float(catapult.health)))
	catapult.health = 0.5
	var xp := int(village.player.get("xp", 0))
	both(0.25)
	_check(not sim.data.bandits.has(id) and int(village.player.xp) - xp == roundi(sim.Heroes.XP.engine * sim.Heroes.SHARE), "an engine that burns down is worth an engine: %d" % (int(village.player.xp) - xp))

func check_special_raiders_in_traps() -> void:
	for kind: String in Warriors.KINDS:
		arrive(maxi(4, int(Warriors.KINDS[kind].from)))
		var id := only(kind)
		var foe: Dictionary = sim.data.bandits.get(id, {})
		if foe.is_empty():
			continue
		foe.health = 200.0
		var damage: float = sim.Raids.Tactics.incoming_damage(sim, foe, Traps.PIT_DAMAGE, "")
		move_to(village.player, Vector2(60, 0))
		raise(Traps.PIT, Vector2i(12, 0))
		move_to(foe, Vector2(12, 0))
		foe.aim = {"at": sim.clock + 9.0, "wind": 1.0, "target": ""}
		sim.traps.advance(0.05)
		_check(foe.get("held_by", "") == Traps.PIT and is_equal_approx(float(foe.health), 200.0 - damage), kind + " falls onto the stakes, shield or not")
		_check(not foe.has("aim"), kind + " loses the aim in the pit")
		for _i in 6:
			both(0.25)
		_check(Sim.position(foe).distance_to(Vector2(12, 0)) < 0.05, kind + " cannot walk out at once")

func check_fallen_under_fire() -> void:
	arrive(4)
	var id := only("bowman")
	move_to(sim.data.bandits[id], Vector2(30, 30))
	var friend: String = sim.login(2, "friend-key", "Друг")
	var mate: Dictionary = sim.data.players[friend]
	var hurt: Dictionary = village.player
	hero_at(Vector2(0, 6))
	move_to(mate, Vector2(0.55, 6))
	sim.intents[friend].grace_until = 0.0
	sim.data.first_raid.stones = [stone_at(Vector2(0, 6), 500.0)]
	move_to(mate, Vector2(9, 6))
	step()
	step()
	_check(sim.fallen.has(village.id) and float(hurt.health) == 0.0, "a stone of the catapult fells the hero, who waits for the friend")
	sim.data.first_raid.stones = [stone_at(Vector2(0, 6), 500.0)]
	step()
	step()
	_check(sim.fallen.has(village.id) and int(hurt.get("respawns", 0)) == 0, "a second stone does not finish off the fallen hero")
	move_to(mate, Vector2(0.55, 6))
	mate.health = 100.0
	_check(sim.fallen.lift(sim, friend, village.id) == "lifting", "the friend begins to help")
	sim.data.first_raid.missiles = [{"id": "x", "kind": "arrow", "from": [9.0, 9.0], "to": [0.0, 6.0], "at": sim.clock, "flight": 0.6, "power": 12.0, "high": false}]
	step()
	_check(float(mate.health) < 100.0, "a fallen hero does not catch the arrow for the friend beside")
	var targets: Array = sim.raid.combat_targets(sim, Vector2(0, 9), Vector2.ZERO).map(func(target: Dictionary) -> String: return target.id)
	_check(friend in targets and village.id not in targets, "raiders leave the fallen hero alone")
	for _i in 80:
		sim.clock += 0.05
		sim.fallen.advance(sim, 0.05)
	_check(not sim.fallen.has(village.id) and float(hurt.health) > 0.0, "the hero is back on their feet")

func check_burning_home() -> void:
	arrive(3)
	var home := raise(Homes.HOUSE, Vector2i(3, -4))
	var building: Dictionary = sim.data.buildings[home]
	building.keeper = village.id
	building.stock = {"plank": 7}
	var id := only("arsonist")
	move_to(sim.data.bandits[id], Vector2(12, -4))
	move_to(village.player, Vector2(60, 0))
	for _i in 200:
		step()
		if building.has("burning"):
			break
	_check(building.has("burning"), "an arsonist sets the house of a hero on fire")
	for _i in 200:
		sim.storms.advance(sim, 0.25) if sim.storms.has_method("advance") else null
	_check(sim.data.buildings.has(home) and building.stock == {"plank": 7} and building.keeper == village.id, "the belongings survive the fire")
	var drops: int = sim.data.drops.size()
	sim.ruins._destroy_building(home, building)
	_check(sim.data.drops.size() > drops, "a house that falls leaves the belongings on the ground")

func check_reload_together() -> void:
	arrive(4)
	raise(Traps.PIT, Vector2i(12, 0))
	var home := raise(Homes.HOUSE, Vector2i(3, -4))
	sim.data.buildings[home].keeper = village.id
	sim.data.buildings[home].stock = {"plank": 7}
	var foe: Dictionary = sim.data.bandits[only("shieldman")]
	move_to(foe, Vector2(12, 0))
	foe.health = 200.0
	sim.traps.advance(0.05)
	_check(sim.save() == OK, "save a world with everything in it")
	var again := Sim.new()
	_check(again.open(0, village.path).is_empty(), "open it again")
	again.login(1, KEY, "Алёна")
	_check(again.data.buildings[home].stock.get("plank", 0) == 7 and again.data.buildings[home].keeper == village.id, "the house keeps its things")
	_check(again.data.bandits.values().any(func(bandit: Dictionary) -> bool: return bandit.get("held_by", "") == Traps.PIT), "the shieldman still sits in the pit")

func both(seconds: float) -> void:
	step()
	sim.traps.advance(seconds)

func stone_at(spot: Vector2, power: float) -> Dictionary:
	return {"id": "s", "move": "stone", "at": sim.clock, "wind": 2.2, "radius": 1.5, "from": [0.0, 0.0], "spots": [[spot.x, spot.y]], "power": power, "wreck": 0.0}
