extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Forts = preload("res://scripts/fortifications.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_switchbacks()
	var sim := Sim.new()
	var path := "user://td-forts-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Test world")
	var hero := sim.login(1, "9".repeat(48), "Mason")
	Worlds.settle(sim, hero, 1, "oakwood")
	var owner := sim.settlement_owner(hero)
	var center := Vector2i(Sim.position(sim.data.buildings[sim.altar_id(owner)]).round())
	var player: Dictionary = sim.data.players[hero]
	player.bag = Pack.new_bag()
	var wall := Worlds.build(sim, owner, "wood_fence", center)
	_near(sim, player, wall)
	_check(sim.use_building(hero, player, wall, "fortify") == "cost", "No construction without supplies")
	for item: String in ["plank", "nails", "stone", "clay", "iron_ingot", "metal_parts", "rope"]:
		Pack.add(player.bag, item, 45)
	# Isolate each structure's bill by topping up supplies before work on the next one.
	var structures := [wall, Worlds.build(sim, owner, "watchtower", center), Worlds.build(sim, owner, "ballista", center)]
	for id: String in structures:
		player.bag = Pack.new_bag()
		for item: String in ["plank", "nails", "stone", "clay", "iron_ingot", "metal_parts", "rope"]:
			Pack.add(player.bag, item, 45)
		_near(sim, player, id)
		var building: Dictionary = sim.data.buildings[id]
		var previous := float(building.hp)
		for target in range(2, 6):
			_check(sim.use_building(hero, player, id, "fortify") == "fence_upgrade_started", "Schedule tier %d for %s" % [target, building.type])
			_check(Forts.level(building) == target - 1, "Tier changes only when work finishes")
			sim.worker_system.work(sim, building, 100.0, player)
			_check(Forts.level(building) == target and float(building.hp) > previous, "Finish tier %d for %s" % [target, building.type])
			previous = float(building.hp)
	var finished: Dictionary = sim.data.buildings[wall]
	_near(sim, player, wall)
	sim.Places.grant(sim, "ballista")
	_check(sim.use_building(hero, player, wall, "mount_ballista") == "fence_upgrade_started", "Mounting a ballista is a paid project")
	sim.worker_system.work(sim, finished, 100.0, player)
	_check(finished.get("mounted_ballista", false), "Ballista mounted at wall height")
	_check(finished.type == "stone_fence" and Forts.deck_height(finished) == Forts.WALK_HEIGHT, "Fortified stone wall is walkable")
	var wall_cell := Vector2i(Sim.position(finished))
	var side := Vector2i.ZERO
	for direction: Vector2i in Forts.SIDES:
		if sim.can_move(Vector2(wall_cell + direction)) and not sim.is_obstacle(wall_cell + direction):
			side = direction
			break
	_check(side != Vector2i.ZERO, "The wall has a clear landing")
	if side == Vector2i.ZERO:
		quit(1)
		return
	var foot := Vector2(wall_cell + side)
	player.x = foot.x
	player.y = foot.y
	_check(sim.command(1, "use_building", [wall, "ascend_fort"]) == "fort_ladder_missing", "A wall needs an installed ladder")
	sim.advance(0.26)
	_check(sim.command(1, "use_building", [wall, "install_fort_ladder"]) == "cost", "A ladder costs three wood and one rope")
	sim.advance(0.26)
	Pack.add(player.bag, "wood", 3)
	var rope := int(Pack.summary(player.bag).rope)
	_check(sim.command(1, "use_building", [wall, "install_fort_ladder"]) == "fort_ladder_installed", "Install from the chosen side")
	_check(Forts.WallLadder.direction(finished) == side and Pack.summary(player.bag).wood == 0
		and Pack.summary(player.bag).rope == rope - 1, "Persist the side and charge once")
	sim.advance(0.26)
	_check(sim.command(1, "use_building", [wall, "install_fort_ladder"]) == "denied", "Do not install twice")
	sim.advance(0.26)
	player.x = wall_cell.x - side.x
	player.y = wall_cell.y - side.y
	_check(sim.command(1, "use_building", [wall, "ascend_fort"]) == "fort_ladder_near", "The opposite side cannot mount the ladder")
	sim.advance(0.26)
	player.x = foot.x
	player.y = foot.y
	_check(sim.command(1, "use_building", [wall, "ascend_fort"]) == "fort_ladder_ascending", "Start the ascent")
	sim.input_for(1, Vector2.RIGHT, true, true)
	sim.advance(1.5)
	_check(player.has("fort_climb") and not player.has("fort_stand") and not sim.active_block(hero)
		and Sim.position(player).is_equal_approx(Vector2(wall_cell) + Vector2(side.y, -side.x) *
			(Forts.WallLadder.END_X + Forts.WallLadder.TURN_RADIUS) + Vector2(side) * (Forts.WallLadder.LOWER + Forts.WallLadder.UPPER) * 0.5),
		"The climb moves along its path and masks movement input")
	_check(sim.command(1, "attack", [Vector2.RIGHT]) == "fort_ladder_busy", "Hands are occupied during the climb")
	sim.advance(1.6)
	_check(player.get("fort_stand") == wall and player.get("fort_height") == Forts.WALK_HEIGHT
		and not player.has("fort_climb"), "Finish on the deck")
	var where := Sim.position(player)
	Forts.walk(sim, player, owner, Vector2(0.1, 0.0))
	_check(Sim.position(player).distance_to(where) > 0.05, "Walk on the deck")
	Forts.walk(sim, player, owner, Vector2(6.0, 0.0))
	_check(Sim.position(player).distance_to(where) < 0.2, "Cannot walk off the deck")
	_check(sim.command(1, "use_building", [wall, "descend_fort"]) == "fort_ladder_descending", "Start the descent")
	sim.advance(1.5)
	_check(player.get("fort_climb", {}).get("down", false), "The descent takes time")
	sim.advance(1.6)
	_check(not player.has("fort_climb") and not player.has("fort_stand") and Sim.position(player).is_equal_approx(Forts.WallLadder.exit_point(Vector2(wall_cell), foot)), "Finish clear of the steps on the same tile")
	_check(sim.command(1, "use_building", [wall, "remove_fort_ladder"]) == "fort_ladder_removed"
		and Pack.summary(player.bag).wood == 3 and not finished.has("fort_ladder"), "Remove the ladder and recover its materials")
	sim.advance(0.26)
	_check(sim.command(1, "use_building", [wall, "install_fort_ladder"]) == "fort_ladder_installed", "Reinstall on the same wall")
	sim.advance(0.26)
	_check(sim.command(1, "use_building", [wall, "ascend_fort"]) == "fort_ladder_ascending", "Start another ascent")
	sim.advance(1.5)
	_check(sim.save() == OK, "Save partway up the ladder")
	_check_last_exit(sim, player, wall, side)
	var again := Sim.new()
	_check(again.open(1848, path).is_empty() and Forts.level(again.data.buildings[wall]) == 5
		and Forts.WallLadder.direction(again.data.buildings[wall]) == side, "Reload the wall and ladder")
	_check(again.login(1, "9".repeat(48), "Mason") == hero and again.data.players[hero].has("fort_climb"),
		"Reconnect during the saved climb")
	again.advance(1.6)
	_check(again.data.players[hero].get("fort_stand") == wall, "Complete the saved ascent")
	_check(again.command(1, "use_building", [wall, "descend_fort"]) == "fort_ladder_descending", "Descend after reconnecting")
	again._damage_building(wall, 90000.0)
	_check(not again.data.players[hero].has("fort_stand") and not again.data.players[hero].has("fort_climb")
		and not again.data.buildings.has(wall), "Destroying the wall releases the climber")
	var legacy := {"type": "stone_fence", "progress": 100.0, "hp": 101.0}
	_check(Forts.level(legacy) == 3 and float(legacy.hp) == 101.0, "Legacy stone wall maps to tier 3 without resetting damage")
	if failed == 0:
		print("FORTIFICATIONS_SMOKE_OK upgrades, ladder payments, ascent, descent, save and destruction")
	quit(mini(failed, 1))

func _check_last_exit(sim: Sim, player: Dictionary, wall: String, side: Vector2i) -> void:
	var other := sim.login(2, "c".repeat(48), "Builder")
	var builder: Dictionary = sim.data.players[other]
	var owner := sim.settlement_owner(other)
	var cell := Vector2i(Sim.position(sim.data.buildings[wall]))
	var along := Vector2i(-side.y, side.x)
	var adjacent := sim.place_building(owner, "stone_fence", cell + along, {})
	var section: Dictionary = sim.data.buildings[adjacent]
	section.progress = 100.0
	section.fort_level = Forts.WALK_LEVEL
	sim.building_finished(section)
	builder.x = cell.x + side.x
	builder.y = cell.y + side.y
	builder.bag = Pack.new_bag()
	_check(sim.use_building(other, builder, wall, "remove_fort_ladder") == "fort_ladder_busy", "Keep the ladder under a climber")
	sim.advance(1.6)
	Forts.walk(sim, player, owner, Vector2(along))
	_check(player.get("fort_stand") == adjacent, "Walk to the adjoining wall")
	_check(sim.use_building(other, builder, wall, "remove_fort_ladder") == "fort_ladder_busy"
		and Pack.summary(builder.bag).wood == 0, "Protect the last exit without refunding materials")
	section.fort_ladder = [-along.x, -along.y]
	_check(sim.use_building(other, builder, wall, "remove_fort_ladder") == "fort_ladder_busy",
		"A ladder with a blocked landing is not an exit")
	section.fort_ladder = [side.x, side.y]
	_check(sim.use_building(other, builder, wall, "remove_fort_ladder") == "fort_ladder_removed"
		and player.get("fort_stand") == adjacent and Pack.summary(builder.bag).wood == 3,
		"Allow removal with another reachable exit and refund once")
	_check(Forts.climb_wall(sim, player, adjacent, section, true) == "fort_ladder_descending", "Use the remaining exit")

func _near(sim: Sim, player: Dictionary, building: String) -> void:
	var point := sim.entrance_of(sim.data.buildings[building])
	player.x = float(point.x)
	player.y = float(point.y)

func _check_switchbacks() -> void:
	var center := Vector2(-3, 5)
	for side: Vector2i in Forts.SIDES:
		var foot := center + Vector2(side)
		var start := Forts.WallLadder.exit_point(center, foot)
		var up := {"center_x": center.x, "center_y": center.y, "foot_x": foot.x, "foot_y": foot.y,
			"start_x": start.x, "start_y": start.y, "down": false}
		var down := up.merged({"start_x": center.x, "start_y": center.y, "down": true}, true)
		var previous := Vector3(start.x, 0.0, start.y)
		for tick in 181:
			var time := float(tick) / 180.0
			var point := Forts.WallLadder.sample(up, time)
			_check(point.is_equal_approx(Forts.WallLadder.sample(down, 1.0 - time)), "Reverse the same path on all four faces")
			_check(point.y >= previous.y and point.distance_to(previous) < 0.05, "A continuous ascent without jumps")
			previous = point
		_check(previous.is_equal_approx(Vector3(center.x, 1.0, center.y)), "Land on the right wall section")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("FORTIFICATIONS_FAILED ", message)
