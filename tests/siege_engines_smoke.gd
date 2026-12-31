extends "res://tests/clan_smoke.gd"
## Siege engines: when they come, who pushes them, what they break and how the village stops them.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Items = preload("res://scripts/inventory_system.gd")

## Open flat ground, so that only walls stand in the way.
class Field extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN
	func resource_at(_cell: Vector2i) -> String:
		return ""

var village: Dictionary
var sim: RefCounted

func _run() -> void:
	check_train()
	check_ram()
	check_catapult()
	check_crew()
	check_blows()
	check_abandoned()
	check_stuck()
	check_reload()
	check_snapshot()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("SIEGE_ENGINES_OK waves, ram and gate, catapult and stones, crews, axes and arrows, abandoned and stuck engines, reload and snapshot")
	quit(0)

func check_train() -> void:
	_check(Engines.train(1).is_empty(), "the first raid has no engines")
	_check(Engines.train(2) == ["ram"] and Engines.train(3) == ["ram", "catapult"], "first a ram, then a catapult")
	_check(Engines.train(9).size() == 4, "late raids bring two of each")
	for kind: String in Engines.KINDS:
		_check(ResourceLoader.exists("res://art/ash/siege/%s.glb" % kind), kind + " has a model")
		for item: String in Engines.KINDS[kind].loot:
			_check(item in Items.STORABLE, "%s drops a real item: %s" % [kind, item])

func check_ram() -> void:
	arrive(2)
	_check(engines().size() == 1 and sim.raid.summary().remaining == int(sim.data.first_raid.size), "the ram is not counted as a barbarian")
	_check(Sim.position(sim.data.bandits[engine("ram")]).length() > 15.0, "the ram comes from afar")
	var gate := wall_in()
	var ram: Dictionary = sim.data.bandits[engine("ram")]
	var health := float(sim.data.buildings[gate].hp)
	keep_only_crew("ram")
	var blows := 0
	for _i in 800:
		step()
		if not sim.data.buildings.has(gate):
			break
		if float(sim.data.buildings[gate].hp) < health:
			blows += 1
			health = float(sim.data.buildings[gate].hp)
	_check(blows >= 2 and not sim.data.buildings.has(gate), "the ram breaks the gate, %d blows" % blows)
	var before := float(sim.data.buildings[village.altar].hp)
	for _i in 400:
		step()
	_check(not sim.data.buildings.has(village.altar) or float(sim.data.buildings[village.altar].hp) < before, "then it goes for the center")
	_check(is_finite(float(ram.x)), "the ram stays on the map")

func check_catapult() -> void:
	arrive(3)
	wall_in()
	keep_only_crew("catapult")
	var id := engine("catapult")
	var catapult: Dictionary = sim.data.bandits[id]
	var goal := Sim.position(sim.data.buildings[village.altar])
	move_to(village.player, goal + Vector2(0, 40))
	var stone := {}
	for _i in 600:
		step()
		if not sim.data.first_raid.get("stones", []).is_empty():
			stone = sim.data.first_raid.stones[0]
			break
	_check(not stone.is_empty(), "the catapult throws a stone")
	if stone.is_empty():
		return
	var distance := Sim.position(catapult).distance_to(goal)
	_check(distance <= Engines.THROW_RANGE and distance > Placement.TERRITORY, "it throws from outside the walls, %.1f away" % distance)
	var spot := Vector2(stone.spots[0][0], stone.spots[0][1])
	var hp := float(sim.data.buildings[village.altar].hp)
	move_to(village.player, spot + Vector2(0, 1.2))
	village.player.health = 100.0
	sim.intents[village.id].grace_until = 0.0
	step()
	_check(float(village.player.health) == 100.0, "the stone is announced before it hurts")
	# The stone that already flies does not stop when the catapult breaks.
	sim.raid.hit(id, 100000.0, Sim.position(catapult), true)
	for _i in 20:
		step()
	_check(float(village.player.health) < 100.0, "whoever stays under the stone is hurt")
	_check(float(sim.data.buildings[village.altar].hp) < hp, "the stone damages the building")
	arrive(3)
	keep_only_crew("catapult")
	catapult = sim.data.bandits[engine("catapult")]
	village.player.health = 100.0
	sim.intents[village.id].grace_until = 0.0
	sim.data.first_raid.stones = [{"id": "x", "move": "stone", "at": sim.clock + 1.0, "wind": 2.2, "radius": 1.5, "from": [0.0, 0.0],
		"spots": [[village.player.x, village.player.y]], "power": 30.0, "wreck": 0.0}]
	step()
	move_to(village.player, Sim.position(village.player) + Vector2(3, 0))
	for _i in 10:
		step()
	_check(float(village.player.health) == 100.0, "stepping out of the circle avoids the stone")

func check_crew() -> void:
	arrive(2)
	var id := engine("ram")
	var ram: Dictionary = sim.data.bandits[id]
	_check(Engines.crew(sim, id).size() == Engines.CREW, "two barbarians push the ram")
	for other in members(sim):
		if other != id and not sim.data.bandits[other].has("crew"):
			sim.data.bandits.erase(other)
	var start := Sim.position(ram)
	for _i in 40:
		step()
	_check(Sim.position(ram).distance_to(start) > 2.0, "the ram rolls")
	for mate in Engines.crew(sim, id):
		_check(Sim.position(sim.data.bandits[mate]).distance_to(Sim.position(ram)) < Engines.CREW_REACH + 0.3, "the crew stays with the ram")
	var mates := Engines.crew(sim, id)
	var spare: Dictionary = sim.data.bandits[mates[0]].duplicate(true)
	spare.erase("crew")
	spare.x = float(ram.x) + 400.0
	sim.data.bandits["spare"] = spare
	for mate in mates:
		sim.raid.hit(mate, 100000.0, Sim.position(sim.data.bandits[mate]), true)
	start = Sim.position(ram)
	for _i in 24:
		step()
	_check(Sim.position(ram) == start, "without a crew the ram stands still")
	spare.x = float(ram.x) + 3.0
	spare.y = float(ram.y)
	for _i in 80:
		step()
	_check(spare.get("crew", "") == id and Sim.position(ram).distance_to(start) > 0.5, "another barbarian takes over")

func check_blows() -> void:
	arrive(3)
	for kind in ["ram", "catapult"]:
		var id := engine(kind)
		var target: Dictionary = sim.data.bandits[id]
		move_to(village.player, Sim.position(target) + Vector2(1, 0))
		var full := float(target.health)
		_check(sim.attack_bandit(village.player, id, Vector2.LEFT, "stone_sword") == "engine_hit", kind + " can be struck")
		var by_sword := full - float(target.health)
		full = float(target.health)
		sim.attack_bandit(village.player, id, Vector2.LEFT, "axe")
		var by_axe := full - float(target.health)
		_check(by_axe > by_sword, "an axe is better against %s than a sword: %.0f and %.0f" % [kind, by_axe, by_sword])
		full = float(target.health)
		sim._bow_hit(village.player, Vector2.LEFT, id)
		var by_arrow := full - float(target.health)
		_check(by_arrow > 0.0 and by_arrow < by_sword * 0.5, "arrows hardly hurt %s: %.0f" % [kind, by_arrow])
		var xp := int(village.player.get("xp", 0))
		target.health = 1.0
		_check(sim.attack_bandit(village.player, id, Vector2.LEFT, "axe") == "engine_broken" and not sim.data.bandits.has(id), kind + " breaks")
		_check(int(village.player.xp) - xp == sim.Heroes.XP.engine, "breaking %s gives experience" % kind)
		var dropped := {}
		for drop: Dictionary in sim.data.drops.values():
			if drop.get("group", "") == id:
				dropped[drop.item] = int(drop.qty)
		_check(dropped == Engines.KINDS[kind].loot, "%s leaves materials: %s" % [kind, dropped])

func check_abandoned() -> void:
	arrive(3)
	for id in members(sim):
		if not Engines.is_engine(sim.data.bandits[id].variant):
			sim.raid.hit(id, 100000.0, Sim.position(sim.data.bandits[id]), true)
	_check(sim.data.first_raid.state == "active" and members(sim).size() == 2, "the engines outlive the barbarians")
	step()
	_check(sim.data.first_raid.state == "completed" and sim.data.first_raid.repelled and members(sim).is_empty(), "engines without barbarians end the raid")

func check_stuck() -> void:
	arrive(2)
	var id := engine("ram")
	keep_only_crew("ram")
	var ram: Dictionary = sim.data.bandits[id]
	# Rock all around: no way for the wheels.
	var here := Vector2i(Sim.position(ram).round())
	for side: Vector2i in World.DIRECTIONS:
		sim.footprint[here + side] = village.altar
	sim._route_footprint_dirty = true
	for mate in Engines.crew(sim, id):
		move_to(sim.data.bandits[mate], Vector2(here))
	for _i in 160:
		step()
	_check(not sim.data.bandits.has(id), "an engine that finds no way is left behind")

func check_reload() -> void:
	arrive(3)
	sim.data.first_raid.stones = [{"id": "x", "move": "stone", "at": sim.clock + 1.0, "wind": 2.2, "radius": 1.5, "from": [0.0, 0.0], "spots": [[3.0, 3.0]], "power": 30.0, "wreck": 20.0}]
	_check(sim.save() == OK, "save in the middle of a siege")
	var again := Sim.new()
	_check(again.open(0, village.path).is_empty(), "reload in the middle of a siege")
	again.login(1, KEY, "Алёна")
	var id := engine("ram")
	_check(again.data.bandits[id].variant == "ram" and Engines.crew(again, id).size() == 2, "engines and crews survive a reload")
	for _i in 16:
		again.clock += RaidRules.SIM_STEP
		again.raid.advance(RaidRules.SIM_STEP)
	_check(again.data.first_raid.get("stones", []).is_empty(), "the stone lands after a reload")

func check_snapshot() -> void:
	arrive(3)
	sim.data.first_raid.stones = [{"id": "x", "move": "stone", "at": sim.clock + 1.0, "wind": 2.2, "radius": 1.5, "from": [0.0, 0.0], "spots": [[3.0, 3.0]], "power": 30.0, "wreck": 20.0}]
	sim.refresh_spatial()
	var raid: Dictionary = sim.snapshot(village.id).raid
	_check(raid.engines.size() == 2 and raid.stones.size() == 1, "every player learns about engines and stones")
	move_to(village.player, Sim.position(sim.data.bandits[engine("catapult")]) + Vector2(2, 0))
	sim.refresh_spatial()
	var seen: Array = sim.snapshot(village.id).bandits.values().map(func(b: Dictionary) -> String: return b.variant)
	_check("catapult" in seen and "ram" in seen, "engines are drawn like raiders")

func arrive(wave: int) -> void:
	village = found_village("")
	sim = village.sim
	sim.world = Field.new(1848)
	# The flat field has no river, so there is no crossing to come over.
	sim.river.plan.clear()
	sim.data.first_raid.erase("way")
	sim.data.first_raid.wave = wave
	begin_raid(sim)
	sim.clock += 1.0

## A square wall around the center with one gate that is locked.
func wall_in() -> String:
	var gate := ""
	for x in range(-4, 6):
		for y in range(-4, 6):
			if x in [-4, 5] or y in [-4, 5]:
				var id: String = sim.place_building(village.sim.settlement_owner(village.id), "wood_fence", Vector2i(x, y), {})
				sim.data.buildings[id].progress = 100.0
				sim.building_finished(sim.data.buildings[id])
				if Vector2i(x, y) == Vector2i(0, 5):
					gate = id
	sim.data.buildings[gate].gate_axis = "x"
	sim.data.buildings[gate].gate_open = false
	return gate

func keep_only_crew(kind: String) -> void:
	var id := engine(kind)
	for other in members(sim):
		if other != id and sim.data.bandits[other].get("crew", "") != id:
			sim.data.bandits.erase(other)

func engines() -> Array:
	return sim.raid.summary().engines

func engine(kind: String) -> String:
	for id in members(sim):
		if sim.data.bandits[id].variant == kind:
			return id
	_check(false, kind + " comes with the raid")
	return ""

func step() -> void:
	sim.clock += RaidRules.SIM_STEP
	sim.raid.advance(RaidRules.SIM_STEP)
