extends "res://tests/clan_smoke.gd"
## The abandoned village: where it stands, who holds it, how it becomes the second post, how residents move there,
## which raids come for it and how it is lost.

const Village = preload("res://scripts/lost_village.gd")
const Placement = preload("res://scripts/building_placement.gd")
const SEEDS := [1848, 7, 20251228, 99, 5150]

func _run() -> void:
	check_layout()
	for seed_value: int in SEEDS:
		check_world(seed_value)
	check_old_world()
	check_without_settlement()
	check_post()
	check_raids_and_loss()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("LOST_VILLAGE_OK layout, worlds, older worlds, victory, settlers, moving, raids, loss and return")
	quit(0)

func fresh(seed_value: int) -> Dictionary:
	var path := "user://lost-village-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	var sim := Sim.new()
	_check(sim.open(seed_value, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Алёна")
	return {"sim": sim, "id": id, "player": sim.data.players[id], "path": path}

func reopen(sim: RefCounted, path: String) -> RefCounted:
	_check(sim.save() == OK, "save")
	var again := Sim.new()
	_check(again.open(0, path).is_empty(), "reload")
	again.login(1, KEY, "Алёна")
	return again

func garrison(sim: RefCounted) -> Array:
	return sim.data.rescue_camps[Village.ID].guards

func defeat(sim: RefCounted) -> void:
	for guard: String in garrison(sim).duplicate():
		_check(sim.rescue.hit(guard, 1000.0, Sim.position(sim.data.bandits[guard]), true) == "bandit_defeated", "a guard falls")
	settle_step(sim)

func settle_step(sim: RefCounted) -> void:
	sim.clock += 1.1
	sim.rescue.advance(0.2)

## A village of the heroes at the start of a real world.
func home(world: Dictionary) -> void:
	var sim: RefCounted = world.sim
	var owner: String = sim.settlement_owner(world.id)
	var start := Vector2i(Sim.position(world.player))
	for radius in range(3, 20):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := start + Vector2i(x, y)
				var ground := Placement.cells(cell, Vector2i(2, 5))
				if ground.all(func(tile: Vector2i) -> bool: return sim.can_build_at(tile) and not sim.is_obstacle(tile)) \
						and not sim.world.find_path(start, cell + Vector2i(0, 2), {}, 4000).is_empty():
					var center: String = sim.place_building(owner, "settlement_center", cell, {}, 0, world.id)
					sim.data.buildings[center].progress = 100.0
					sim.building_finished(sim.data.buildings[center])
					var house: String = sim.place_building(owner, "house", cell + Vector2i(0, 3), {})
					sim.data.buildings[house].progress = 100.0
					world.owner = owner
					return
	_check(false, "room for a village")

func check_layout() -> void:
	for grown in [1]:
		var taken := {}
		var doors: Array[Vector2i] = []
		for slot: String in Village.LAYOUT:
			var design := Village.design_of(slot)
			var size: Vector2i = design.footprint * (grown if design.kind not in ["wood_fence", "well"] else 1)
			@warning_ignore("integer_division")
			var corner: Vector2i = Village.LAYOUT[slot][1] - Vector2i(size.x / 2, size.y - 1)
			for tile in Placement.cells(corner, size):
				_check(not taken.has(tile), "%s stands apart at size %d" % [slot, grown])
				taken[tile] = slot
			if not Placement.is_fence(design.kind):
				doors.append(Vector2i(Village.LAYOUT[slot][1]) + Vector2i.DOWN)
		for spot: Vector2i in Village.POSTS + doors + [Vector2i.ZERO]:
			_check(not taken.has(spot), "nothing stands at %s" % spot)
	var hall: Vector2i = Village.anchor(Vector2i.ZERO, "hall")
	for slot: String in Village.LAYOUT:
		if not slot.begins_with("fence"):
			_check(Vector2(Village.anchor(Vector2i.ZERO, slot)).distance_to(Vector2(hall)) <= Sim.TERRITORY, slot + " belongs to the hall")

func check_world(seed_value: int) -> void:
	var world := fresh(seed_value)
	var sim: RefCounted = world.sim
	var place := Village.record(sim)
	if place.is_empty():
		_check(false, "world %d has an abandoned village" % seed_value)
		return
	var start := Vector2i(Sim.position(world.player))
	var cell := Vector2i(int(place.x), int(place.y))
	var way: Array[Vector2i] = sim.world.find_path(start, cell, sim.navigation_blockers(), 20000)
	_check(way.size() >= Village.SHORT_WALK, "the village of world %d is far and can be reached: %d" % [seed_value, way.size()])
	_check(place.buildings.size() == Village.LAYOUT.size() and garrison(sim).size() == Village.CREW.size(), "it has its buildings and its guards")
	for id: String in place.buildings.values():
		var building: Dictionary = sim.data.buildings[id]
		_check(building.owner == "" and float(building.hp) < float(Sim.BUILDINGS[building.type].hit_points), "the buildings are old and nobody's")
	for guard: String in garrison(sim):
		var spot := Vector2i(Sim.position(sim.data.bandits[guard]))
		_check(sim.can_move(Vector2(spot)) and not sim.is_obstacle(spot), "a guard has room")
	_check(sim.data.settlements.is_empty() and Village.hall(sim).is_empty(), "nobody owns a village yet")
	var frame: Dictionary = sim.snapshot(world.id)
	_check(not frame.village.seen and not frame.village.held, "the map shows an unknown place")
	var again := reopen(sim, world.path)
	_check(again.data.settlements.is_empty() and Village.record(again).buildings == place.buildings
		and again.data.buildings.size() == sim.data.buildings.size() and garrison(again).size() == Village.CREW.size(), "a reload changes nothing")

func check_old_world() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	for id: String in Village.record(sim).buildings.values():
		sim.ruins._destroy_building(id, sim.data.buildings[id])
	for guard: String in garrison(sim):
		sim.data.bandits.erase(guard)
	sim.data.rescue_camps.erase(Village.ID)
	sim.data.erase(Village.ID)
	home(world)
	var again := reopen(sim, world.path)
	_check(not Village.record(again).is_empty() and garrison(again).size() == Village.CREW.size(), "an older world gets its village at the next login")

func check_without_settlement() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	defeat(sim)
	_check(not Village.is_held(sim) and garrison(sim).is_empty(), "heroes without a village do not take another one")
	home(world)
	settle_step(sim)
	_check(Village.is_held(sim), "it is theirs as soon as they have a home")

func check_post() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	home(world)
	var owner: String = world.owner
	var place := Village.record(sim)
	var square := Vector2(place.x, place.y)
	_check(sim.storage_for(owner, square, false).is_empty(), "the store of the barbarians is closed")
	move_to(world.player, square)
	_check(sim.snapshot(world.id).village.seen, "whoever comes near knows it")
	var guard: String = garrison(sim)[0]
	sim.advance(0.2)
	_check(sim.data.bandits[guard].state in ["chase", "attack"], "the barbarians defend the square")
	world.player.health = 100.0
	_check(act(sim, "demolish", [place.buildings.store]) == "denied", "nobody takes down what is not theirs")
	defeat(sim)
	_check(Village.is_held(sim) and sim.data.settlements[owner].outposts.size() == 1, "the village becomes an outpost")
	_check(sim.has_completed_building(owner, "watchtower") and sim.storage_for(owner, square, false) == place.buildings.store, "its buildings serve the heroes")
	_check(int(sim.data.buildings[place.buildings.store].stock.log) == Village.GOODS.log, "with the goods of the barbarians")
	var people: Array = sim.data.npcs.keys()
	_check(people.size() == Village.SETTLERS and people.all(func(id: String) -> bool: return sim.data.npcs[id].post and Village.is_near(sim, Sim.position(sim.data.npcs[id]))),
		"its people are back")
	_check(sim.rescue.overview(square, INF).get(Village.ID, {}).is_empty(), "the camp fire is gone")
	settle_step(sim)
	_check(sim.data.npcs.size() == Village.SETTLERS, "they come only once")
	# The ledger of the post sends one of them to the main village, and that of the village sends somebody back.
	var hall: Dictionary = sim.data.buildings[Village.hall(sim)]
	move_to(world.player, Vector2(sim.entrance_of(hall)))
	var walker: String = people[0]
	_check(act(sim, "resident_post", [walker, true]) == "post_same", "already there")
	_check(act(sim, "resident_post", [walker, false]) == "post_left", "send a resident home")
	var npc: Dictionary = sim.data.npcs[walker]
	_check(not npc.has("post") and sim.data.buildings[npc.home].owner == owner and not Village.is_near(sim, Sim.position(sim.data.buildings[npc.home])), "with a home there")
	_check(act(sim, "resident_post", [people[1], false]) == "beds", "one house is one bed")
	walk(sim, walker)
	_check(Sim.position(npc).distance_to(Sim.position(sim.data.settlements[owner])) < 10.0, "the resident gets home")
	move_to(world.player, Vector2(sim.entrance_of(sim.data.buildings[sim.altar_id(owner)])))
	_check(sim.snapshot(world.id).resident_book.post, "the ledger offers the post")
	_check(act(sim, "resident_post", [walker, true]) == "post_sent", "and there again")
	var again := reopen(sim, world.path)
	npc = again.data.npcs[walker]
	walk(again, walker)
	_check(npc.get("post", false) and Village.is_near(again, Sim.position(npc)), "a reload on the way does not stop anybody")
	for _index in 400:
		again.clock += 0.25
		again.worker_system.advance(0.25)
	_check(Sim.position(npc).distance_to(square) < 14.0, "whoever lives at the post stays there: %s" % Sim.position(npc))
	npc.role = "guard"
	again.worker_system.routes.erase(walker)
	for _index in 120:
		again.clock += 0.25
		again.worker_system.advance(0.25)
	_check(npc.job_detail == Village.record(again).buildings.tower, "a guard keeps the tower of the post")

func walk(sim: RefCounted, id: String) -> void:
	for _index in 600:
		if sim.data.npcs[id].get("arrived", true):
			return
		sim.clock += 0.25
		sim.worker_system.advance(0.25)
	_check(false, "the way takes too long")

func check_raids_and_loss() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	home(world)
	var owner: String = world.owner
	_check(range(1, 7).all(func(serial: int) -> bool: return sim.raid.raid_altar(sim, serial) == sim.altar_id(owner)), "without a post every raid comes to the village")
	defeat(sim)
	var place := Village.record(sim)
	var hall := Village.hall(sim)
	var targets := range(1, 7).map(func(serial: int) -> bool: return sim.raid.raid_altar(sim, serial) == hall)
	_check(targets == [false, false, true, false, false, true], "every third raid goes to the post")
	var raid: Dictionary = sim.data.first_raid
	raid.serial = 3
	_check(sim.raid.summary().post, "the warning names the post")
	var settler: String = sim.data.npcs.keys()[0]
	var villager := sim.next_id("n") as String
	sim.data.npcs[villager] = sim.data.npcs[settler].duplicate(true)
	sim.data.npcs[villager].erase("post")
	sim.data.npcs[villager].merge({"x": world.player.x, "y": world.player.y, "home": ""}, true)
	sim.raid.start_raid(sim, raid, 0)
	_check(raid.state == "active" and raid.post and raid.target == hall, "the raid marches on the post")
	_check(act(sim, "resident_post", [villager, true]) in ["post_raid", "near_altar"], "nobody sets out now")
	sim.worker_system.advance(0.5)
	_check(sim.data.npcs[settler].get("priority", "") == "shelter" and sim.data.npcs[villager].get("priority", "") != "shelter", "only the post takes shelter")
	for _index in 1600:
		if raid.state != "active" or not sim.data.buildings.has(hall):
			break
		sim.clock += 0.125
		sim.raid.advance(0.125)
	_check(not sim.data.buildings.has(hall), "undefended, the hall falls")
	_check(not sim.data.settlements[owner].has("outposts") and not sim.center_rebuild_required(owner), "the main village stands")
	settle_step(sim)
	_check(Village.is_held(sim), "while the raid goes on, the barbarians do not settle")
	for id: String in sim.raid.living_ids(sim, raid.id):
		sim.data.bandits.erase(id)
	sim.raid.finish_raid(sim, raid, false)
	settle_step(sim)
	_check(Village.is_held(sim), "nobody sees them come")
	for id: String in [settler, sim.data.npcs.keys()[1]]:
		walk(sim, id)
	settle_step(sim)
	_check(not Village.is_held(sim) and garrison(sim).size() == Village.CREW.size() and sim.data.buildings.has(place.buildings.hall), "then they hold it again")
	_check(not sim.data.npcs[settler].has("post") and place.buildings.values().all(func(id: String) -> bool: return sim.data.buildings[id].owner == ""), "the people have left")
	_check(sim.by_owner[owner].all(func(id: String) -> bool: return sim.data.buildings[id].owner == owner), "the lists of buildings agree")
	var again := reopen(sim, world.path)
	var count: int = again.data.npcs.size()
	defeat(again)
	_check(Village.is_held(again) and again.data.npcs.size() == count, "it can be taken again, and nobody new comes")
