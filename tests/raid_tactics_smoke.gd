extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Tactics = preload("res://scripts/raid_tactics.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const SoundBank = preload("res://scripts/sound_library.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	var path := "user://td-tactics-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Open world")
	var hero := sim.login(1, "5".repeat(48), "Defender")
	Worlds.settle(sim, hero, 1, "oakwood")
	var raid: Dictionary = sim.data.first_raid
	raid.owner = sim.settlement_owner(hero)
	raid.target = sim.altar_id(raid.owner)
	raid.state = "active"
	raid.wave = 18
	var center := Vector2i(Sim.position(sim.data.buildings[raid.target]).round())
	var fighters: Array[String] = []
	for variant: String in ["berserker", "sapper", "armored", "standard_bearer", "drummer", "ladderman"]:
		var id := "test_" + variant
		_add(sim, raid, id, variant, center)
		fighters.append(id)
		_check(variant in Rules.Warriors.party(18), "%s appears in mixed raids" % variant)
	var berserker: Dictionary = sim.data.bandits.test_berserker
	berserker.health = 20.0
	_check(Tactics.enraged(berserker) and Tactics.attack_interval(berserker, 1.0) < 1.0, "Berserker attacks faster below 40 percent")
	var armor: Dictionary = sim.data.bandits.test_armored
	_check(Tactics.incoming_damage(sim, armor, 10.0, "bow") < 6.0, "Armor stops arrows")
	_check(Tactics.incoming_damage(sim, armor, 10.0, "maul") > 10.0, "Maul penetrates armor")
	Tactics.update_auras(sim.raid, sim, fighters)
	_check(is_equal_approx(Tactics.incoming_damage(sim, armor, 10.0, "spear"), 8.0), "Banner reduces incoming damage")
	_check(Tactics.pace(sim, armor) > 1.0 and SoundBank.cue("raid-drum") != null, "Drum aura and sound")
	sim.data.bandits.erase("test_standard_bearer")
	sim.data.bandits.erase("test_drummer")
	_check(Tactics.pace(sim, armor) == 1.0 and Tactics.incoming_damage(sim, armor, 10.0, "spear") == 10.0, "Auras disappear as their sources fall")
	var trap := Worlds.build(sim, raid.owner, "jaw_trap", center)
	var sapper: Dictionary = sim.data.bandits.test_sapper
	var trap_at := Sim.position(sim.data.buildings[trap])
	_set_location(sapper, trap_at + Vector2(1, 0))
	_check(Tactics.sap(sim.raid, sim, raid, "test_sapper", sapper) and sapper.has("disarm"), "Sapper begins disarm")
	sim.raid.hit("test_sapper", 1, trap_at, true)
	_check(not sapper.has("disarm") and not sim.data.buildings[trap].has("sprung"), "Damage interrupts disarming")
	sim.clock += 2.0
	Tactics.sap(sim.raid, sim, raid, "test_sapper", sapper)
	sim.clock += 1.5
	Tactics.sap(sim.raid, sim, raid, "test_sapper", sapper)
	_check(sim.data.buildings[trap].get("sprung", false), "Uninterrupted sapper disarms the trap")
	var wall := Worlds.build(sim, raid.owner, "wood_fence", center)
	var wall_at := Sim.position(sim.data.buildings[wall])
	var ladderman: Dictionary = sim.data.bandits.test_ladderman
	_set_location(ladderman, wall_at + Vector2(1, 0))
	Tactics.handle_ladders(sim.raid, sim, raid, "test_ladderman", ladderman)
	sim.clock += 1.2
	Tactics.handle_ladders(sim.raid, sim, raid, "test_ladderman", ladderman)
	_check(raid.get("ladders", {}).has(wall), "Ladderman builds a ladder")
	if raid.get("ladders", {}).has(wall):
		var player: Dictionary = sim.data.players[hero]
		_set_location(player, wall_at - Vector2(1, 0))
		Tactics.handle_ladders(sim.raid, sim, raid, "test_ladderman", ladderman)
		_check(ladderman.has("climb_wall"), "Climbing starts on the outside")
		sim.clock += Tactics.CLIMB_TIME + 0.1
		Tactics.handle_ladders(sim.raid, sim, raid, "test_ladderman", ladderman)
		_check(Sim.position(ladderman) == wall_at - Vector2(1, 0), "Ladder crosses the wall")
		for index in range(3):
			var result: String = sim.use_building(hero, player, wall, "break_ladder")
			_check(result == ("ladder_broken" if index == 2 else "ladder_hit"), "Player can break the ladder")
		_check(raid.ladders.is_empty(), "Broken ladder clears the crossing")
	if failures == 0:
		print("RAID_TACTICS_SMOKE_OK six enemy roles, armor, auras, interrupted disarm and destructible ladders")
	quit(mini(failures, 1))

func _add(sim: Sim, raid: Dictionary, id: String, variant: String, at: Vector2i) -> void:
	var kind: Dictionary = Rules.Warriors.KINDS[variant]
	sim.data.bandits[id] = {"variant": variant, "raid_id": raid.id, "health": kind.health, "max_health": kind.health,
		"x": float(at.x), "y": float(at.y), "state": "advance", "held_item": kind.weapon}

func _set_location(record: Dictionary, where: Vector2) -> void:
	record.x = where.x
	record.y = where.y

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("RAID_TACTICS_FAILED ", message)
