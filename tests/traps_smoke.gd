extends SceneTree
## Pits, jaw traps and burning tar on the server.
## godot --headless --path . -s tests/traps_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Traps = preload("res://scripts/trap_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const World = preload("res://scripts/world_system.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const STEP := 0.05

class Plain extends World:
	func is_walkable(cell: Vector2i) -> bool:
		return absi(cell.x) <= 40 and absi(cell.y) <= 40

	func is_buildable(cell: Vector2i) -> bool:
		return is_walkable(cell)

	func is_swimmable(_cell: Vector2i) -> bool:
		return false

	func resource_at(_cell: Vector2i) -> String:
		return ""

var sim: Sim
var id: String
var player: Dictionary
var _serial := 0
var _passed := true

func _initialize() -> void:
	_start()
	_check_placement()
	_check_pit()
	_check_jaws()
	_check_leaders_and_engines()
	_check_rearming()
	_check_arrow()
	_check_fire()
	_check_other_fires()
	_check_walking_around()
	_check_raid()
	_check_saving()
	print("TRAPS_OK" if _passed else "TRAPS_FAILED")
	quit(0 if _passed else 1)

func _start() -> void:
	sim = Sim.new()
	_check(sim.open(1848, "user://traps-%d.json" % Time.get_ticks_usec()).is_empty(), "A fresh world opens")
	id = sim.login(1, "trap-check", "Путник")
	player = sim.data.players[id]
	sim.world = Plain.new()
	sim.ice.setup(sim.world)
	sim.calendar_offset = 20.0 - sim.clock
	sim.data.first_raid.due_at = 1.0e9
	for kind: String in ["wildlife", "bandits", "npcs", "deposits"]:
		if sim.data.has(kind):
			sim.data[kind].clear()
	for camp: Dictionary in sim.data.rescue_camps.values():
		camp.guards.clear()
	_put(player, Vector2.ZERO)
	_build("settlement_center", Vector2i(-8, -8))

func _check_placement() -> void:
	for material: String in ["log", "wood", "rope", "iron_ingot", "firewood", "animal_fat"]:
		Pack.add(player.bag, material, 20)
	for index in Traps.Placement.TRAP_KINDS.size():
		var kind: String = Placement.TRAP_KINDS[index]
		var cell := Vector2i(2 + index * 2, 2)
		var reply: String = _command("build", [kind, cell, 0])
		var trap: Dictionary = sim.data.buildings.get(sim.footprint.get(cell, ""), {})
		_check(trap.get("type") == kind, "%s can be placed: %s" % [kind, reply])
		if trap.is_empty():
			continue
		_check(sim.can_move(Vector2(cell)) and not sim.navigation_blockers().has(cell), "It closes the way for nobody")
		_put(player, Vector2(cell) + Vector2(1.0, 0.0))
		_command("work", [sim.footprint[cell]])
		_advance(Economy.BUILDINGS[kind].build_seconds + 1.0)
		_check(trap.progress >= 100.0, "It is built by hand from the side: %.0f %%" % trap.progress)
	_check(_command("build", ["jaw_trap", Vector2i(2, 2), 0]) == "overlap_building", "No two traps in one place")
	var many: Dictionary = sim.snapshot(id)
	for index in Placement.MAX_BUILDINGS:
		many.buildings["trap%d" % index] = {"type": "jaw_trap", "owner": sim.settlement_owner(id), "x": 30, "y": index - 32, "progress": 100.0, "entry_dx": 0, "entry_dy": 1}
	_check(Placement.preview(sim.world, many, id, "campfire", Vector2i(4, 5), Callable(), 0) not in ["building_limit", "limit"], "Traps leave room for buildings")
	_clear()

func _check_pit() -> void:
	var trap := _build(Traps.PIT, Vector2i(4, 0))
	_put(player, Vector2(4, 0))
	_advance(0.2)
	_check(not trap.has("sprung") and player.health == 100.0, "A friend walks over a pit")
	_put(player, Vector2(-3, 0))
	var foe := _foe(Vector2(4.2, 0.1))
	var weak := _foe(Vector2(4.9, 0.0), 40.0)
	_advance(STEP)
	var enemy: Dictionary = sim.data.bandits[foe]
	_check(is_equal_approx(enemy.health, 100.0 - Traps.PIT_DAMAGE) and trap.sprung, "The stakes hurt whoever steps in: %.0f left" % enemy.health)
	_check(sim.position(enemy) == Vector2(4, 0) and sim.snow_speed(foe, 2.0) == 0.0, "It sits in the middle and cannot walk")
	sim.refresh_spatial()
	_check(sim.snapshot(id).bandits.get(foe, {}).get("held") == Traps.PIT, "Everybody sees who sits in the pit")
	_put(sim.data.bandits[weak], Vector2(4, 0))
	_advance(0.2)
	_check(is_equal_approx(sim.data.bandits[weak].health, 40.0), "An open pit catches nobody else")
	_advance(Traps.PIT_HOLD)
	_check(sim.snow_speed(foe, 2.0) == 2.0 and not enemy.has("held_by"), "It climbs out")
	_clear()
	_build(Traps.PIT, Vector2i(4, 0))
	var xp := float(player.get("hero", player).get("xp", 0))
	var bags: int = sim.data.drops.size()
	foe = _foe(Vector2(4, 0), 40.0)
	_advance(STEP * 2.0)
	_check(not sim.data.bandits.has(foe) and sim.data.drops.size() > bags, "A weak one dies there and leaves its things")
	_check(float(player.get("hero", player).get("xp", 0)) > xp, "Heroes nearby learn from it")
	_clear()

func _check_jaws() -> void:
	var trap := _build(Traps.JAWS, Vector2i(4, 0))
	var foe := _foe(Vector2(4.3, 0.0))
	_advance(STEP)
	var enemy: Dictionary = sim.data.bandits[foe]
	_check(is_equal_approx(enemy.health, 100.0 - Traps.JAWS_DAMAGE) and trap.has("sprung"), "The jaws bite")
	_advance(Traps.JAWS_HOLD - 1.0)
	_check(sim.snow_speed(foe, 2.0) == 0.0, "They hold long")
	_put(enemy, Vector2(6, 0))
	_advance(STEP * 2.0)
	_check(sim.snow_speed(foe, 2.0) == 2.0, "Whoever is thrown out of them is free")
	_clear()

func _check_leaders_and_engines() -> void:
	_build(Traps.JAWS, Vector2i(4, 0))
	var chief := _foe(Vector2(4, 0), 600.0)
	sim.data.bandits[chief].variant = "boss_morana"
	_advance(STEP)
	_check(sim.data.bandits[chief].held_until - sim.clock < Traps.JAWS_HOLD * 0.5, "A leader pulls free sooner")
	_clear()
	for kind: String in [Traps.PIT, Traps.JAWS]:
		var trap := _build(kind, Vector2i(4, 0))
		var ram := _foe(Vector2(4, 0), 300.0)
		sim.data.bandits[ram].variant = "ram"
		_advance(STEP)
		_check(not trap.has("sprung") and not sim.data.bandits[ram].has("held_by"), "A ram rolls over %s" % kind)
		_clear()

func _check_rearming() -> void:
	for kind: String in [Traps.PIT, Traps.JAWS]:
		var trap := _build(kind, Vector2i(4, 0))
		var foe := _foe(Vector2(4, 0))
		_advance(STEP)
		sim.data.bandits.erase(foe)
		_put(player, Vector2(5, 0))
		_command("work", [sim.footprint[Vector2i(4, 0)]])
		_advance(Economy.BUILDINGS[kind].hit_points / 10.0 + 0.6)
		_check(not trap.has("sprung") and trap.hp >= Economy.BUILDINGS[kind].hit_points, "%s is set again by hand" % kind)
		foe = _foe(Vector2(4, 0))
		_advance(STEP)
		_check(trap.has("sprung"), "It works again")
		_clear()

func _check_arrow() -> void:
	var tar := _build(Traps.TAR, Vector2i(5, 0))
	var name: String = sim.footprint[Vector2i(5, 0)]
	_put(player, Vector2.ZERO)
	var foe := _foe(Vector2(5, 0))
	_check(is_equal_approx(sim.snow_speed(foe, 2.0), 2.0 * Traps.TAR_PACE), "Tar holds the feet")
	_check(sim.attack(id, player, Vector2.RIGHT, name) == "building_allied", "Bare hands do not light it")
	Pack.add(player.bag, "bow", 1)
	Pack.add(player.bag, "arrow", 10)
	for index in player.bag.size():
		if player.bag[index].get("item") == "bow":
			player.equipped = index
	player.stamina = 100.0
	player.morale = 80.0
	_check(sim.attack(id, player, Vector2.RIGHT, name) == "tar_lit", "An arrow lights the tar")
	_check(tar.alight > sim.clock and not Traps.is_alight(tar, sim.clock), "It burns when the arrow has arrived")
	Pack.remove(player.bag, "arrow", 8)
	_check(sim.attack(id, player, Vector2.RIGHT, name) == "tar_burns", "The second arrow is saved")
	_check(Pack.has_materials(player.bag, {"arrow": 1}), "It stays in the quiver")
	_clear()
	tar = _build(Traps.TAR, Vector2i(5, 0))
	foe = _foe(Vector2(5.2, 0))
	player.stamina = 100.0
	var hit: String = sim.attack(id, player, Vector2.RIGHT, foe)
	_check(hit == "bandit_hit" and tar.has("alight"), "So does an arrow into whoever stands in it: %s" % hit)
	_clear()

func _check_fire() -> void:
	_put(player, Vector2(-3, 0))
	var first := _build(Traps.TAR, Vector2i(4, 0))
	var second := _build(Traps.TAR, Vector2i(5, 0))
	var third := _build(Traps.TAR, Vector2i(6, 1))
	var apart := _build(Traps.TAR, Vector2i(4, 5))
	var foe := _foe(Vector2(4, 0), 1000.0)
	sim.traps.ignite(sim.footprint[Vector2i(4, 0)])
	_advance(1.0)
	var lost: float = 1000.0 - sim.data.bandits[foe].health
	_check(absf(lost - Traps.TAR_DAMAGE - Traps.ABLAZE_DAMAGE) < 2.0, "Fire hurts: %.1f in a second" % lost)
	_advance(0.3)
	_check(first.has("alight") and second.has("alight") and third.has("alight") and not apart.has("alight"), "It runs along the tar and no further")
	_put(sim.data.bandits[foe], Vector2(4, 8))
	var before: float = sim.data.bandits[foe].health
	_advance(1.0)
	sim.refresh_spatial()
	_check(sim.snapshot(id).bandits[foe].get("ablaze", false), "Everybody sees who burns")
	_advance(Traps.ABLAZE_SECONDS)
	lost = before - sim.data.bandits[foe].health
	_check(absf(lost - Traps.ABLAZE_DAMAGE * Traps.ABLAZE_SECONDS) < 2.0 and not sim.data.bandits[foe].has("ablaze_until"), "It burns on for a while: %.1f" % lost)
	player.health = 100.0
	sim.intents[id].grace_until = 0.0
	_put(player, Vector2(5, -0.65))
	_advance(0.5)
	_check(player.health < 99.0, "Fire burns friends too: %.1f" % player.health)
	_put(player, Vector2(-3, 0))
	_advance(Traps.TAR_SECONDS)
	_check(not sim.footprint.has(Vector2i(4, 0)) and not sim.footprint.has(Vector2i(6, 1)) and sim.footprint.has(Vector2i(4, 5)), "Tar burns out and is gone")
	player.health = 100.0
	_clear()

func _check_other_fires() -> void:
	var tar := _build(Traps.TAR, Vector2i(4, 0))
	sim.storms.strikes.append({"id": 999, "position": Vector2(4.5, 0.5), "at": sim.clock})
	_advance(0.6)
	_check(tar.has("alight"), "Lightning lights tar")
	_clear()
	sim.storms.strikes.clear()
	tar = _build(Traps.TAR, Vector2i(4, 0))
	var house := _build("house", Vector2i(5, 0))
	_check(sim.storms.ignite_building(sim, sim.footprint[Vector2i(5, 0)]), "A house burns")
	_advance(0.6)
	_check(tar.has("alight") and house.has("burning"), "Tar beside it takes fire")
	_clear()

func _check_walking_around() -> void:
	_build(Traps.PIT, Vector2i(4, 0))
	_check(not sim.is_obstacle(Vector2i(4, 0)), "Nobody goes around a covered pit")
	var foe := _foe(Vector2(4, 0))
	_advance(STEP)
	sim.data.bandits.erase(foe)
	_advance(1.1)
	_check(Vector2i(4, 0) not in sim.find_way(Vector2i(1, 0), Vector2i(8, 0), {}), "Everybody goes around an open one")
	var guest := Prediction.new()
	guest.setup(sim.world)
	_put(player, Vector2(2.6, 0.1))
	sim.intents[id].grace_until = 0.0
	var closest := INF
	var gap := 0.0
	for step in 48:
		guest.sent(step + 1, Vector2.RIGHT, false, false)
		sim.input_for(1, Vector2.RIGHT, false, false, step + 1)
		sim.advance(STEP)
		guest.advance(STEP)
		closest = minf(closest, sim.position(player).distance_to(Vector2(4, 0)))
		if guest.active:
			gap = maxf(gap, guest.position.distance_to(sim.position(player)))
		if step % 8 == 0:
			sim.refresh_spatial()
			guest.observe(sim.snapshot(id), player)
	sim.input_for(1, Vector2.ZERO, false, false, 60)
	_check(closest > 0.45 and sim.position(player).x > 4.8, "A hero slides around it: %.2f" % closest)
	_check(gap < 0.2, "The guest guesses the same way, off by %.3f" % gap)
	_clear()

## A real raid walks over a belt of traps towards the settlement.
func _check_raid() -> void:
	_put(player, Vector2(-30, 30))
	var belt := {}
	for x in range(-14, 3):
		for y in range(-14, 3):
			if (x in [-14, 2] or y in [-14, 2]) and (x + y) % 2 == 0:
				belt[_id_of(_build(Traps.PIT if (x + y) % 4 else Traps.JAWS, Vector2i(x, y)))] = true
	sim.calendar_offset = 0.0
	sim.data.first_raid.due_at = sim.calendar_time() + 0.1
	sim.data.first_raid.due_minute = 0
	var caught := {}
	for _step in 1200:
		sim.advance(STEP)
		for foe: String in sim.data.bandits:
			if sim.data.bandits[foe].has("held_by"):
				caught[foe] = true
	_check(not caught.is_empty(), "Raiders walk into traps: %d caught" % caught.size())
	_check(belt.keys().all(func(name: String) -> bool: return sim.data.buildings.has(name)), "They do not attack traps")
	var held: bool = sim.data.bandits.values().any(func(enemy: Dictionary) -> bool: return enemy.has("held_until") and enemy.held_until < sim.clock)
	_check(not held, "Nobody stays caught for ever")
	sim.data.first_raid.due_at = 1.0e9
	_clear()

func _check_saving() -> void:
	var trap := _build(Traps.JAWS, Vector2i(4, 0))
	var tar := _build(Traps.TAR, Vector2i(9, 0))
	var foe := _foe(Vector2(4, 0))
	_advance(STEP)
	sim.traps.ignite(sim.footprint[Vector2i(9, 0)])
	_advance(1.0)
	_check(sim.save() == OK, "The world is saved")
	var again := Sim.new()
	_check(again.open(0, sim.save_path).is_empty(), "It opens again")
	var copy: Dictionary = again.data.buildings.get(_id_of(trap), {})
	_check(copy.get("sprung") == true and again.data.buildings[_id_of(tar)].has("alight"), "A sprung trap and burning tar are kept")
	_check(again.can_move(Vector2(4, 0)) and again.data.bandits[foe].get("held_by") == Traps.JAWS, "So is the one in the jaws")
	again.advance(Traps.TAR_SECONDS)
	again.advance(STEP)
	_check(not again.data.buildings.has(_id_of(tar)), "The tar burns out after loading")

func _build(kind: String, cell: Vector2i) -> Dictionary:
	var name: String = sim.place_building(sim.settlement_owner(id), kind, cell, {})
	var building: Dictionary = sim.data.buildings[name]
	building.progress = 100.0
	building.hp = float(Economy.BUILDINGS[kind].hit_points)
	sim.building_finished(building)
	return building

func _id_of(building: Dictionary) -> String:
	for name: String in sim.data.buildings:
		if is_same(sim.data.buildings[name], building):
			return name
	return ""

## A camp guard far from its camp stands still, and takes damage without a raid.
func _foe(at: Vector2, health := 100.0) -> String:
	_serial += 1
	var name := "trap-foe-%d" % _serial
	var camp: String = sim.data.rescue_camps.keys()[0]
	sim.data.bandits[name] = {"raid_id": "", "camp_id": camp, "variant": "", "x": at.x, "y": at.y, "base_x": at.x, "base_y": at.y,
		"health": health, "max_health": health, "state": "idle", "swing_until": 0.0, "attack_at": 1.0e9, "facing_x": 0.0, "facing_y": 1.0}
	return name

func _clear() -> void:
	sim.data.bandits.clear()
	for name: String in sim.data.buildings.keys():
		if sim.data.buildings[name].type != "settlement_center":
			sim._destroy_building(name, sim.data.buildings[name])
	sim.data.drops.clear()

func _command(action: String, args: Array) -> String:
	sim.intents[id].erase(action)
	return sim.command(1, action, args)

func _put(actor: Dictionary, at: Vector2) -> void:
	actor.x = at.x
	actor.y = at.y

func _advance(seconds: float) -> void:
	for _step in ceili(seconds / STEP):
		sim.advance(STEP)

func _check(condition: bool, message: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
