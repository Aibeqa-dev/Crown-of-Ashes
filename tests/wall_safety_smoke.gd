extends SceneTree
## Multi-actor regressions for building along an occupied wall, loss of access and legacy gates.
const Sim = preload("res://scripts/simulation.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Forts = preload("res://scripts/fortifications.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

var sim := Sim.new()
var owner := ""
var hero := ""
var walker: Dictionary
var builder: Dictionary
var walls := {}
var site := Vector2i.ZERO
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("WALL_SAFETY_FAILED ", message)

func _place(actor: Dictionary, at: Vector2) -> void:
	actor.x = at.x
	actor.y = at.y

func _section(cell: Vector2i) -> String:
	var id := sim.place_building(owner, "stone_fence", cell, {})
	var wall: Dictionary = sim.data.buildings[id]
	wall.progress = 100.0
	wall.fort_level = 4
	sim.building_finished(wall)
	return id

func _walk(count: int, direction: Vector2, sprint := false) -> void:
	for index in count:
		sim.input_for(1, direction, sprint, false)
		sim.advance(0.05)
	sim.input_for(1, Vector2.ZERO, false, false)

func _run() -> void:
	var path := "user://wall-safety-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Open isolated world")
	hero = sim.login(1, "9".repeat(48), "Walker")
	walker = sim.data.players[hero]
	builder = sim.data.players[sim.login(2, "8".repeat(48), "Builder")]
	owner = sim.settlement_owner(hero)
	site = Vector2i(Sim.position(walker).round()) + Vector2i(-8, -12)
	_check(Placement.cells(site - Vector2i(5, 3), Vector2i(11, 7)).all(sim.world.is_buildable), "Clear site")
	Worlds.clear_glade(sim, site)
	Worlds.build(sim, owner, "settlement_center", site + Vector2i(-4, -3))
	for actor: Dictionary in [walker, builder]:
		actor.bag = Pack.new_bag()
		for item: String in ["wood", "rope", "stone", "log"]:
			Pack.add(actor.bag, item, 15)
	for x in range(-2, 3):
		walls[x] = _section(site + Vector2i(x, 0))
	_check_occupied_wall()
	_check_gate()
	_check_legacy(path)
	if failed == 0:
		print("WALL_SAFETY_SMOKE_OK stairs, sprint, occupied decks, piers, exits, mounted guns and save recovery")
	quit(mini(failed, 1))

func _check_occupied_wall() -> void:
	var foot := site + Vector2i(-2, 1)
	_place(walker, Vector2(foot))
	_place(builder, Vector2(site + Vector2i.DOWN))
	_check(sim.command(1, "use_building", [walls[-2], "install_fort_ladder"]) == "fort_ladder_installed", "Install stairs")
	sim.advance(0.3)
	_check(sim.command(1, "use_building", [walls[-2], "ascend_fort"]) == "fort_ladder_ascending", "Climb")
	_walk(63, Vector2.ZERO)
	_check(sim.command(2, "build", ["wood_fence", foot]) == "fort_ladder_blocked" and not sim.footprint.has(foot),
		"Protect the landing against another player building")
	_check(sim.build_fence_line(sim.sessions[2], builder, "wood_fence", foot, foot + Vector2i.LEFT, true) == "fort_ladder_blocked",
		"Protect the landing against a fence drag")
	_check(Sim.Trenches.ground_problem(sim.world, sim.data, foot, {}) == "fort_ladder_blocked", "Protect the landing against digging")
	walker.stamina = 40.0
	_walk(6, Vector2.RIGHT, true)
	_check(walker.get("fort_stand") == walls[-1] and sim.intents[hero].running and is_equal_approx(walker.stamina, 34.6),
		"Normal stamina cost and run state on a wall")
	var before := Pack.summary(builder.bag)
	_check(sim.command(2, "convert_gate", [walls[0]]) == "gate_deck_busy" and Pack.summary(builder.bag) == before,
		"Never remove an occupied side section or charge for a refused conversion")
	_walk(2, Vector2.ZERO)
	_check(walker.get("fort_stand") == walls[-1] and sim.data.buildings.has(walls[-1]), "No forced drop on the next tick")
	_walk(11, Vector2.LEFT)
	_check(walker.get("fort_stand") == walls[-2] and Forts.has_exit(sim, walls[-2]), "Stairs still available")
	for lane: int in [-1, 0, 1]:
		var section: Dictionary = sim.data.buildings[walls[lane]]
		section.mounted_ballista = true
		_check(sim.convert_gate(owner, builder, walls[0]) == "gate_armed" and sim.data.buildings.has(walls[lane])
			and Pack.summary(builder.bag) == before, "Protect a paid ballista on lane %d" % lane)
		section.erase("mounted_ballista")

func _check_gate() -> void:
	_check(sim.convert_gate(owner, builder, walls[0]) == "gate_converted", "Convert free sections")
	_walk(37, Vector2.RIGHT)
	_check(walker.get("fort_stand") == walls[2] and Forts.has_exit(sim, walls[2]), "Walk across the span")
	_check(sim.set_gate(owner, builder, walls[0], true) == "gate_opened", "Open below the gallery")
	var gate: Dictionary = sim.data.buildings[walls[0]]
	var predicted := Prediction.new()
	predicted.setup(sim.world)
	for axis: String in ["x", "z"]:
		var model := gate.duplicate()
		model.gate_axis = axis
		predicted._built = Prediction._nearby_buildings({"gate": model}, Vector2(site))
		var along := Vector2(Placement.gate_along(axis))
		var across := Vector2(Placement.gate_across(axis))
		for lane: int in [-1, 0, 1]:
			var tile := Vector2(site) + along * lane
			_check(predicted._free(tile - across, tile) and (axis != "x" or sim.can_move(tile)), "Keep all three lanes open")
			if lane != 0:
				var post := Vector2(site) + along * lane * Placement.PIER_X
				_check(not predicted._free(tile, post) and (axis != "x" or not sim.can_move(post)), "Block a pier inside the same tile")
	_place(builder, Vector2(site) + Vector2(Placement.PIER_X, -1.0))
	for index in 15:
		sim.input_for(2, Vector2.DOWN, false, false)
		sim.advance(0.05)
	_check(builder.y <= site.y - 0.5, "An open gate cannot be crossed through its pier")
	_check(sim._damage_building(walls[0], 10000.0) == "building_destroyed", "Destroy gallery")
	_check(not walker.has("fort_stand") and not walker.has("fort_height") and sim.can_move(Sim.position(walker)),
		"Hero across the gap returns to safe ground when the only route breaks")
	# If the severed side has its own descent the hero should stay there.
	var survivor: Dictionary = sim.data.buildings[walls[2]]
	survivor.fort_ladder = [0, 1]
	_place(walker, Sim.position(survivor))
	walker.fort_stand = walls[2]
	walker.fort_height = Forts.WALK_HEIGHT
	var link := _section(site + Vector2i.RIGHT)
	sim._damage_building(link, 10000.0)
	_check(walker.get("fort_stand") == walls[2] and Forts.has_exit(sim, walls[2]), "An alternate exit keeps the hero on the deck")

func _check_legacy(path: String) -> void:
	var middle := _section(site)
	var wing := _section(site + Vector2i.LEFT)
	_section(site + Vector2i.RIGHT)
	var gate: Dictionary = sim.data.buildings[middle]
	gate.gate_axis = "x"
	gate.gate_open = true
	gate.mounted_ballista = true
	gate.fort_paid = Forts.MOUNT_COST.duplicate()
	sim.data.buildings[wing].mounted_ballista = true
	_check(sim.save() == OK, "Save original single gate with paid mounts")
	var loaded := Sim.new()
	_check(loaded.open(0, path).is_empty(), "Load legacy world")
	var restored: Dictionary = loaded.data.buildings[middle]
	_check(Placement.gate_span(restored) == 1 and loaded.data.buildings.get(wing, {}).get("mounted_ballista", false),
		"Automatic widening must preserve the armed neighbouring section")
	_check(not restored.has("mounted_ballista") and restored.fort_paid.is_empty(), "Retire a ghost mount without double salvage")
	var refunded := {}
	for drop: Dictionary in loaded.data.drops.values():
		if drop.item in Forts.MOUNT_COST:
			refunded[drop.item] = int(refunded.get(drop.item, 0)) + int(drop.qty)
	_check(refunded == Forts.MOUNT_COST, "Return the full mount price")
	_check(loaded.save() == OK, "Save repaired world")
	var again := Sim.new()
	_check(again.open(0, path).is_empty() and again.data.drops.size() == loaded.data.drops.size(), "Never refund twice")
