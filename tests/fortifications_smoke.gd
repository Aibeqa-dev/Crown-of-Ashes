extends "res://tests/checks.gd"

const Sim = preload("res://scripts/simulation.gd")
const Forts = preload("res://scripts/fortifications.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

func _run() -> void:
	_check_switchbacks()
	_check_walkway()
	_check_gallery()
	_check_low_fences()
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
	# The first game plays on and saves itself later, when the hero has left the ladder. The copy keeps this moment.
	var halfway := path.trim_suffix(".json") + "-halfway.json"
	_check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(halfway)) == OK, "Keep the save of the climb")
	_check_last_exit(sim, player, wall, side)
	var again := Sim.new()
	_check(again.open(1848, halfway).is_empty() and Forts.level(again.data.buildings[wall]) == 5
		and Forts.WallLadder.direction(again.data.buildings[wall]) == side, "Reload the wall and ladder")
	_check(again.login(1, "9".repeat(48), "Mason") == hero and again.data.players[hero].has("fort_climb"),
		"Reconnect during the saved climb")
	again.advance(1.6)
	_check(again.data.players[hero].get("fort_stand") == wall, "Complete the saved ascent")
	_check(again.command(1, "use_building", [wall, "descend_fort"]) == "fort_ladder_descending", "Descend after reconnecting")
	again.ruins._damage_building(wall, 90000.0)
	_check(not again.data.players[hero].has("fort_stand") and not again.data.players[hero].has("fort_climb")
		and not again.data.buildings.has(wall), "Destroying the wall releases the climber")
	var legacy := {"type": "stone_fence", "progress": 100.0, "hp": 101.0}
	_check(Forts.level(legacy) == 3 and float(legacy.hp) == 101.0, "Legacy stone wall maps to tier 3 without resetting damage")
	_check_garrison(again, hero, halfway, structures[1])
	if _passed:
		print("FORTIFICATIONS_SMOKE_OK six archers, deck edges, junctions, upgrades, ladder payments, ascent, descent, save and destruction")
	quit(0 if _passed else 1)

func _check_garrison(sim: Sim, hero: String, path: String, tower: String) -> void:
	var owner := sim.settlement_owner(hero)
	var player: Dictionary = sim.data.players[hero]
	_near(sim, player, sim.altar_id(owner))
	var rewards := Sim.RaidRewards.state(sim.data, owner)
	rewards.perks.recruit = 5
	rewards.vouchers = 5
	for i in 5:
		_check(sim.hire_fighter(owner, player) == "fighter_hired", "Recruit an archer")
	var ids := sim.fighter_ids(owner)
	_check(ids.size() == 6, "The garrison has six archers")
	if ids.size() != 6:
		return
	var mid := Worlds.build(sim, owner, "stone_fence", Vector2i(Sim.position(player)))
	var center := Vector2i(Sim.position(sim.data.buildings[mid]))
	var walls := [mid]
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		var id := sim.place_building(owner, "stone_fence", center + side, {})
		sim.data.buildings[id].progress = 100.0
		sim.building_finished(sim.data.buildings[id])
		walls.append(id)
	for wall: String in walls:
		sim.data.buildings[wall].fort_level = Forts.GUARD_LEVEL
	_check(sim.post_wall_guard("outsider", mid) == "denied", "Only the owner may give orders")
	var section: Dictionary = sim.data.buildings[mid]
	section.gate_axis = "x"
	_check(sim.post_wall_guard(owner, mid) == "denied", "Gates cannot receive archers")
	section.erase("gate_axis")
	section.fort_project = {"mount": true}
	_check(sim.post_wall_guard(owner, mid) == "fort_guard_armed", "Reserve a ballista in construction")
	section.erase("fort_project")
	section.mounted_ballista = true
	_check(sim.post_wall_guard(owner, mid) == "fort_guard_armed", "Do not overlap a mounted ballista")
	section.erase("mounted_ballista")
	for wall: String in walls:
		_near(sim, player, wall)
		for i in 2:
			_check(sim.use_building(hero, player, wall, "post_wall_guard") == "fort_guard_order", "Post one archer")
		_check(sim.use_building(hero, player, wall, "post_wall_guard") == "fort_guard_full", "Reserve both pending orders")
		_check(sim.use_building(hero, player, wall, "mount_ballista") == "fort_guard_busy", "Pending orders block the mount")
	_check(sim.post_wall_guard(owner, mid, true) == "fort_guard_recalled" and Forts.guards_at(sim.data.npcs, owner, mid).size() == 1,
		"Cancel only one pending order")
	_check(sim.post_wall_guard(owner, mid) == "fort_guard_order", "Reuse the cancelled place")
	var positions := {}
	for id: String in ids:
		var guard: Dictionary = sim.data.npcs[id]
		var wall := str(guard.get("fort_order", ""))
		_check(wall in walls, "Each fighter has an order")
		if wall not in walls:
			return
		_near(sim, guard, wall)
		sim.raid.tick_guard(id, guard, 0.1)
		var at := Sim.position(guard)
		var delta := at - Sim.position(sim.data.buildings[wall])
		_check(guard.get("fort_stand") == wall and is_equal_approx(delta.x, delta.y) and absf(absf(delta.x) - 0.23) < 0.001,
			"Arrive at a diagonal spot clear of the centre")
		_check(at not in positions.values(), "Every guard has a separate spot")
		positions[id] = at
	_check(sim.save() == OK, "Save six stationed guards")
	var again := Sim.new()
	_check(again.open(1848, path).is_empty(), "Restore the garrison")
	for id: String in ids:
		_check(Sim.position(again.data.npcs[id]).is_equal_approx(positions[id]), "Remember each occupied slot")
	player = again.data.players[hero]
	_near(again, player, mid)
	_check(again.use_building(hero, player, mid, "recall_wall_guard") == "fort_guard_recalled", "Recall one of two archers")
	var remaining := Forts.guards_at(again.data.npcs, owner, mid)
	_check(remaining.size() == 1, "One guard stays on the wall")
	_check(again.use_building(hero, player, mid, "post_wall_guard") == "fort_guard_order", "Replace the recalled guard")
	for id: String in ids:
		var guard: Dictionary = again.data.npcs[id]
		if not guard.has("fort_stand"):
			_near(again, guard, mid)
			again.raid.tick_guard(id, guard, 0.1)
		_check(Sim.position(guard).is_equal_approx(positions[id]), "Replace the missing archer without moving the other")
	for wall: String in walls:
		_near(again, player, wall)
		for i in 2:
			_check(again.use_building(hero, player, wall, "recall_wall_guard") == "fort_guard_recalled", "Recall one guard at a time")
		_check(again.use_building(hero, player, wall, "recall_wall_guard") == "fort_guard_empty", "An empty recall never posts a guard")
	var landings := {}
	for id: String in ids:
		var guard: Dictionary = again.data.npcs[id]
		_check(not guard.has("fort_order") and not guard.has("fort_stand"), "Release all six orders")
		landings[Sim.position(guard)] = true
	_check(landings.size() == 6, "Give recalled archers distinct landing cells")
	_check(again.post_wall_guard(owner, tower) == "fort_guard_order" and again.post_wall_guard(owner, tower) == "fort_descended",
		"Towers keep their single-guard toggle")

func _check_last_exit(sim: Sim, player: Dictionary, wall: String, side: Vector2i) -> void:
	var other := sim.login(2, "c".repeat(48), "Builder")
	var builder: Dictionary = sim.data.players[other]
	var owner := sim.settlement_owner(other)
	var cell := Vector2i(Sim.position(sim.data.buildings[wall]))
	var along := Vector2i(-side.y, side.x)
	var adjacent := sim.place_building(owner, "stone_fence", cell + along, {})
	var section: Dictionary = sim.data.buildings[adjacent]
	section.progress = 100.0
	section.fort_level = Forts.GUARD_LEVEL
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

## Stairs and the walk belong to every finished fence. Archers and ballistas wait for the fourth level.
func _check_low_fences() -> void:
	var sim := Sim.new()
	_check(sim.open(1848, "user://td-low-forts-%d.json" % Time.get_ticks_usec()).is_empty(), "World for low fences")
	var hero := sim.login(1, "8".repeat(48), "Carpenter")
	Worlds.settle(sim, hero, 1, "oakwood")
	var owner := sim.settlement_owner(hero)
	var center := Vector2i(Sim.position(sim.data.buildings[sim.altar_id(owner)]).round())
	var player: Dictionary = sim.data.players[hero]
	sim.Places.grant(sim, "ballista")
	for tier in [1, 2, 3]:
		var kind := "stone_fence" if tier == 3 else "wood_fence"
		var id := Worlds.build(sim, owner, kind, center)
		var fence: Dictionary = sim.data.buildings[id]
		fence.fort_level = tier
		player.bag = Pack.new_bag()
		for item: String in ["wood", "plank", "nails", "stone", "clay", "iron_ingot", "metal_parts", "rope"]:
			Pack.add(player.bag, item, 45)
		_near(sim, player, id)
		fence.progress = 60.0
		_check(sim.use_building(hero, player, id, "install_fort_ladder") == "denied", "An unfinished fence takes no stairs")
		fence.progress = 100.0
		_check(sim.use_building(hero, player, id, "install_fort_ladder") == "fort_ladder_installed", "Stairs at level %d" % tier)
		_check(sim.use_building(hero, player, id, "ascend_fort") == "fort_ladder_ascending", "Climb at level %d" % tier)
		sim.advance(3.1)
		_check(player.get("fort_stand") == id and player.get("fort_height") == Forts.WALK_HEIGHT, "Stand on level %d" % tier)
		_check(sim.use_building(hero, player, id, "post_wall_guard") == "denied", "No archers at level %d" % tier)
		_check(sim.use_building(hero, player, id, "mount_ballista") != "fence_upgrade_started" and not Forts.can_mount(fence),
			"No ballista at level %d" % tier)
		var side := Forts.WallLadder.direction(fence)
		_check(sim.use_building(hero, player, id, "descend_fort") == "fort_ladder_descending", "Go down at level %d" % tier)
		sim.advance(3.1)
		_check(sim.use_building(hero, player, id, "fortify") == "fence_upgrade_started", "Fortify a fence with stairs")
		sim.worker_system.work(sim, fence, 100.0, player)
		_check(Forts.level(fence) == tier + 1 and Forts.WallLadder.direction(fence) == side, "Stairs stay after the upgrade to level %d" % (tier + 1))

func _check_walkway() -> void:
	var sim := Sim.new()
	var center := Vector2i(-4, 6)
	var section := {"type": "stone_fence", "owner": "team", "progress": 100.0, "fort_level": 4}
	var middle := Vector2(center)
	var limit := Forts.WALK_MARGIN
	_check(is_equal_approx(limit, 0.40), "Allow a wide walkway without stepping into the parapets")
	for side: Vector2i in Forts.SIDES:
		var turn := Vector2i(-side.y, side.x)
		var along := Vector2(side)
		var across := Vector2(turn)
		var hero := {"x": middle.x, "y": middle.y, "fort_stand": "centre"}
		sim.data = {"buildings": {"centre": section, "end": section, "bend": section}}
		sim.footprint = {center: "centre"}
		Forts.walk(sim, hero, "team", along * 0.45)
		_check(Sim.position(hero).is_equal_approx(middle + along * limit), "Stop at the lip of a single wall")
		sim.footprint[center + side] = "end"
		sim.footprint[center + turn] = "bend"
		Forts.walk(sim, hero, "team", along * (0.45 - limit))
		Forts.walk(sim, hero, "team", across * 0.48)
		_check(Sim.position(hero).is_equal_approx(middle + along * 0.45 + across * limit), "Do not cut across an open corner")
		for i in 5:
			Forts.walk(sim, hero, "team", along * 0.11)
		_check(hero.fort_stand == "end" and Sim.position(hero).is_equal_approx(middle + along + across * limit),
			"Follow the edge over a seam")
		Forts.walk(sim, hero, "team", -along)
		Forts.walk(sim, hero, "team", across * (1.0 - limit))
		_check(hero.fort_stand == "bend" and Sim.position(hero).is_equal_approx(middle + across), "Turn onto the perpendicular deck")
		sim.data.buildings.centre = section.merged({"gate_axis": "x"})
		Forts.walk(sim, hero, "team", -across)
		_check(hero.fort_stand == "bend" and Sim.position(hero).is_equal_approx(middle + across * (1.0 - limit)),
			"An old single gate does not extend the walkway")

func _check_gallery() -> void:
	var sim := Sim.new()
	for along: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var axis := "x" if along.x else "z"
		var across := Vector2i(-along.y, along.x)
		var wall := {"type": "stone_fence", "owner": "team", "progress": 100.0, "fort_level": 4}
		var gate := wall.merged({"gate_axis": axis, "gate_span": 3, "x": 0, "y": 0})
		sim.data = {"buildings": {"left": wall, "span": gate, "right": wall, "outside": wall}}
		sim.footprint = {-2 * along: "left", -along: "span", Vector2i.ZERO: "span", along: "span", 2 * along: "right", across: "outside"}
		for opened: bool in [true, false]:
			gate.gate_open = opened
			var hero := {"x": -2 * along.x, "y": -2 * along.y, "fort_stand": "left", "fort_height": 1.8}
			for i in 20:
				Forts.walk(sim, hero, "team", Vector2(along) * 0.1)
			_check(hero.fort_stand == "span" and not Sim.Gates._actor_in_gate(hero, Vector2.ZERO, Vector2.ONE),
				"Walk above the gate independently of the doors")
			Forts.walk(sim, hero, "team", Vector2(across) * 0.9)
			_check(hero.fort_stand == "span" and Sim.position(hero).length() < 0.3, "The posts block lateral movement")
			for i in 20:
				Forts.walk(sim, hero, "team", Vector2(along) * 0.1)
			_check(hero.fort_stand == "right", "Reach the wall across all three gate lanes")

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
