extends SceneTree
## People who come to the village: refugees after a repelled raid, captives with a craft and the healed peddler.
## godot --headless --path . -s tests/newcomers_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Newcomers = preload("res://scripts/newcomers.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const RepairCost = preload("res://scripts/repair_cost.gd")
const Placement = preload("res://scripts/building_placement.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const GUEST := "efefefefefefefefefefefefefefefefefefefefefefefef"

var failed := false
var paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for seed_value in [1848, 7, 99]:
		check_refugees(seed_value)
	check_walls()
	check_crafts()
	check_trader()
	check_older_world()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("NEWCOMERS_SMOKE_OK refugees, a shut gate, crafts, the peddler, saves and an older world")
	quit(1 if failed else 0)

func start(seed_value := 1848) -> Sim:
	var path := "user://newcomers-%d-%d.json" % [Time.get_ticks_usec(), paths.size()]
	paths.append(path)
	var sim := Sim.new()
	check(sim.open(seed_value, path).is_empty(), "open a world")
	sim.login(1, KEY, "Мира")
	quiet(sim)
	return sim

## No raid and no event disturbs the test.
func quiet(sim: Sim) -> void:
	sim.data.first_raid.due_minute = 1000000000
	sim.data.first_raid.due_at = 1e9
	sim.data.map_events.next_at = 1e9

func reload(sim: Sim) -> Sim:
	check(sim.save() == OK, "save")
	var again := Sim.new()
	check(again.open(0, sim.save_path).is_empty(), "reload")
	again.login(1, KEY, "Мира")
	quiet(again)
	return again

func to_time(sim: Sim, day: int, hour: float) -> void:
	sim.calendar_offset = ((day - 1) * 1440 + hour * 60.0 - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / 1440.0 - sim.clock

func run(sim: Sim, seconds: float) -> void:
	for _step in ceili(seconds / 0.125):
		sim.clock += 0.125
		sim.newcomers.advance(0.125)

func hero(sim: Sim) -> Dictionary:
	return sim.data.players[sim.sessions[1]]

func put(sim: Sim, where: Vector2) -> void:
	hero(sim).x = where.x
	hero(sim).y = where.y

func act(sim: Sim, action: String, args: Array) -> String:
	sim.clock += 1.0
	return sim.command(1, action, args)

func build(sim: Sim, kind: String, cell: Vector2i) -> String:
	var id: String = sim.place_building(sim.SHARED_OWNER, kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

## A place for a house beside the yard whose door can be reached.
func build_near(sim: Sim, kind: String, home: Vector2i) -> String:
	for radius in range(5, 14):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := home + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != radius:
					continue
				var free := true
				for dy in range(-1, 7):
					for dx in range(-1, 6):
						free = free and sim.can_build_at(cell + Vector2i(dx, dy)) and not sim.is_obstacle(cell + Vector2i(dx, dy))
				if free and not sim.world.find_path(cell + Vector2i(-1, -1), home, sim.navigation_blockers(), 2000).is_empty():
					var id := build(sim, kind, cell)
					if not sim.world.find_path(sim.entrance_of(sim.data.buildings[id]), home, sim.navigation_blockers(), 2000).is_empty():
						return id
	check(false, "a place for " + kind)
	return ""

func village(sim: Sim) -> Vector2i:
	return sim.entrance_of(sim.data.buildings[build(sim, "settlement_center", sim.world.find_spawn(0))])

func win(sim: Sim, wave: int) -> void:
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"wave": wave, "owner": sim.SHARED_OWNER, "state": "active"}, true)
	sim.RaidStats.begin(sim, raid)
	sim.raid.finish_raid(sim, raid, true)
	raid.state = "scheduled"

func check_refugees(seed_value: int) -> void:
	var sim := start(seed_value)
	var home := village(sim)
	put(sim, Vector2(home))
	to_time(sim, 2, 23)
	run(sim, 2.0)
	check(sim.data.refugees.is_empty(), "nobody comes without a victory")
	win(sim, 2 - posmod(seed_value, 2) + 1)
	run(sim, 2.0)
	check(sim.data.refugees.is_empty(), "nobody comes at night")
	to_time(sim, 3, 6.1)
	run(sim, 1.5)
	check(sim.data.refugees.size() == 2, "seed %d: two refugees in the morning, not %d" % [seed_value, sim.data.refugees.size()])
	if sim.data.refugees.size() != 2:
		return
	var id: String = sim.data.refugees.keys()[0]
	var first: Dictionary = sim.data.refugees[id]
	var began := Rescues.point(first)
	check(began.distance_to(Vector2(home)) >= 9.0, "they come from afar")
	check(first.name != sim.data.refugees.values()[1].name, "two different names")
	run(sim, 40.0)
	first = sim.data.refugees[id]
	var spot := Rescues.point(first)
	check(spot.is_equal_approx(Vector2(first.goal_x, first.goal_y)), "they walk up to the village: %s" % first)
	print("  seed %d  walked from %s to %s, home %s" % [seed_value, began, spot, home])
	var shot: Dictionary = sim.snapshot(sim.sessions[1])
	check(shot.refugees.count == 2 and shot.refugees.room == 0 and shot.population == 0, "everybody knows of them: %s" % shot.refugees)
	check(act(sim, "welcome", [id]) == "too_far", "too far")
	put(sim, spot)
	sim.refresh_moving()
	shot = sim.snapshot(sim.sessions[1])
	check(shot.npcs.has(id) and shot.npcs[id].refugee and shot.npcs[id].owner == "", "a hero beside them sees them")
	check(act(sim, "welcome", [id]) == "guest_beds", "no free house")
	check(act(sim, "welcome", [7]) == "denied" and act(sim, "welcome", ["nobody"]) == "refugee_gone", "bad requests")
	sim = reload(sim)
	check(sim.data.refugees.size() == 2 and Rescues.point(sim.data.refugees[id]).is_equal_approx(spot), "they survive a reload")
	var house := build_near(sim, "house", home)
	put(sim, spot)
	var name: String = sim.data.refugees[id].name
	check(sim.snapshot(sim.sessions[1]).refugees.room == 1, "one free house")
	var answer := act(sim, "welcome", [id])
	check(answer == "refugee_welcomed", "take one in, not " + answer)
	check(sim.data.npcs.has(id) and sim.data.npcs[id].name == name and sim.data.npcs[id].home == house and not sim.data.refugees.has(id), "the refugee becomes a resident")
	check(not sim.data.npcs[id].has("craft"), "refugees have no craft")
	var other: String = sim.data.refugees.keys()[0]
	put(sim, Rescues.point(sim.data.refugees[other]))
	check(act(sim, "welcome", [other]) == "guest_beds", "one house is one bed")
	to_time(sim, 3, 20.1)
	run(sim, 1.5)
	check(sim.snapshot(sim.sessions[1]).refugees.leaving, "in the evening they leave")
	check(act(sim, "welcome", [other]) == "refugee_gone", "too late")
	put(sim, Vector2(home) + Vector2(400, 0))
	sim.data.npcs.clear()
	run(sim, 2.0)
	check(sim.data.refugees.is_empty() and not sim.snapshot(sim.sessions[1]).has("refugees"), "they vanish out of sight")
	# A full village gets nobody.
	win(sim, 1)
	for index in 8:
		sim.data.npcs["n90%d" % index] = {"owner": sim.SHARED_OWNER, "name": "Ж", "x": home.x, "y": home.y, "home": "", "health": 100.0, "role": "idle", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
	to_time(sim, 4, 7)
	run(sim, 1.5)
	check(sim.data.refugees.is_empty() and not sim.data.newcomers.has("due_minute"), "nobody comes to a full village")

## The village is closed all around, with one shut gate.
func check_walls() -> void:
	var sim := start()
	var home := village(sim)
	put(sim, Vector2(home))
	build_near(sim, "house", home)
	var ring := 15
	var fences: Array[String] = []
	for y in range(-ring, ring + 1):
		for x in range(-ring, ring + 1):
			var cell := home + Vector2i(x, y)
			if maxi(absi(x), absi(y)) == ring and not sim.footprint.has(cell) and sim.world.is_walkable(cell):
				fences.append(build(sim, "wood_fence", cell))
	check(sim.newcomers._search(sim, home, false).is_empty(), "the fence has no gap")
	# The first place for a gate with a road behind it.
	var gate: Dictionary = {}
	for id: String in fences:
		gate = sim.data.buildings[id]
		gate.merge({"gate_axis": "x", "gate_open": false, "gate_span": 1}, true)
		if not sim.newcomers._search(sim, home, false).is_empty():
			break
		gate.erase("gate_axis")
	check(gate.has("gate_axis"), "a gate with a road")
	var doorway := Vector2i(Rescues.point(gate))
	win(sim, 1)
	to_time(sim, 3, 6.1)
	run(sim, 45.0)
	check(not sim.data.refugees.is_empty(), "a closed village still gets refugees")
	for person: Dictionary in sim.data.refugees.values():
		var at := Rescues.point(person)
		check(maxf(absf(at.x - home.x), absf(at.y - home.y)) > ring, "they stay outside the fence: %s" % at)
		check(at.distance_to(Vector2(doorway)) <= 4.0, "they wait at the gate %s, not at %s" % [doorway, at])
	var id: String = sim.data.refugees.keys()[0]
	put(sim, Rescues.point(sim.data.refugees[id]))
	check(act(sim, "welcome", [id]) == "guest_no_path", "the gate is shut")

func add_resident(sim: Sim, craft: String, home: Vector2i) -> Dictionary:
	var id: String = sim.next_id("n")
	sim.data.npcs[id] = {"owner": sim.SHARED_OWNER, "name": "Лавр", "craft": craft, "x": home.x, "y": home.y, "home": "", "health": 100.0,
		"role": "idle", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
	return sim.data.npcs[id]

func check_crafts() -> void:
	var sim := start()
	var home := village(sim)
	put(sim, Vector2(home))
	var order := {}
	for turn in 3:
		var craft := Newcomers.next_craft(sim, turn + 1)
		order[craft] = true
		add_resident(sim, craft, home)
	check(order.size() == 3, "three captives know three crafts: %s" % [order.keys()])
	sim.data.npcs.clear()
	var store := build_near(sim, "warehouse", home)
	var house: Dictionary = sim.data.buildings[build_near(sim, "house", home)]
	house.hp = 1.0
	var before := RepairCost.full_price(house)
	check(sim.newcomers.repair_share(sim.SHARED_OWNER) == 1.0 and not sim.snapshot(sim.sessions[1]).has("repair_share"), "the usual price")
	add_resident(sim, "smith", home)
	check(sim.snapshot(sim.sessions[1]).repair_share == 0.5, "the client knows the price")
	var after := RepairCost.full_price(house, 0.5)
	for item: String in before:
		check(int(after.get(item, 0)) == ceili(int(before[item]) * 0.5), "half of %s: %s and %s" % [item, before, after])
	add_resident(sim, "hunter", home)
	add_resident(sim, "trader", home)
	add_resident(sim, "medic", home)
	hero(sim).health = 50.0
	run(sim, 10.0)
	check(absf(float(hero(sim).health) - 60.0) < 1.6, "the healer heals: %s" % hero(sim).health)
	var stock: Dictionary = sim.data.buildings[store].stock
	var goods: int = sim.Items.count(stock)
	to_time(sim, 5, 7)
	run(sim, 3.0)
	check(int(stock.get("raw_venison", 0)) == 2 and int(stock.get("leather", 0)) == 1 and sim.Items.count(stock) >= goods + 5, "gifts in the morning: %s" % stock)
	goods = sim.Items.count(stock)
	run(sim, 5.0)
	sim = reload(sim)
	run(sim, 2.0)
	check(sim.Items.count(sim.data.buildings[store].stock) == goods, "once a day, also after a reload")
	check(sim.data.npcs.values().all(func(npc: Dictionary) -> bool: return npc.has("craft")), "crafts are saved")

func check_trader() -> void:
	var sim := start()
	var home := village(sim)
	check(sim.map_events.begin("trader"), "the peddler comes")
	var id: String = sim.data.map_events.active.keys()[0]
	var event: Dictionary = sim.data.map_events.active[id]
	put(sim, Rescues.point(event))
	check(act(sim, "welcome", [id]) == "trader_gone", "first his wounds")
	Pack.add(hero(sim).bag, "bandage", 1)
	check(act(sim, "tend", [id]) == "trader_tended", "dress his wounds")
	check(sim.snapshot(sim.sessions[1]).events[id].get("invite", false), "he may be invited")
	check(act(sim, "welcome", [id]) == "guest_beds", "no house")
	var house := build_near(sim, "house", home)
	var answer := act(sim, "welcome", [id])
	check(answer == "trader_joined", "he joins, not " + answer)
	var npc: Dictionary = sim.data.npcs.values()[0]
	check(npc.craft == "trader" and npc.home == house and npc.look == id, "a peddler lives here")
	check(sim.snapshot(sim.sessions[1]).events[id].get("joined", false) and act(sim, "welcome", [id]) == "trader_gone", "only once")
	sim.clock += 30.0
	sim.map_events.advance()
	check(sim.data.map_events.active.is_empty(), "the event is over")
	for _step in 900:
		sim.advance(0.125)
		if npc.get("arrived", true):
			break
	check(npc.get("arrived", true) or Rescues.point(npc).distance_to(Rescues.point(event)) > 40.0, "he walks home")

## A world of version 0.1.31 counted the captives by ten days and knows nothing of refugees.
func check_older_world() -> void:
	var sim := start()
	for case: Array in [[8, 0, 1], [12, 1, 0], [15, 1, 1]]:
		to_time(sim, case[0], 12)
		for key in ["captive_days", "refugees", "newcomers"]:
			sim.data.erase(key)
		sim.data.captive_round = case[1]
		for id: String in sim.data.captives.keys():
			sim.data.rescue_camps[sim.data.captives[id].camp_id].captives.erase(id)
			sim.data.captives.erase(id)
		var old := reload(sim)
		for _step in 4:
			old.advance(0.5)
		check(old.data.captives.size() == case[2], "day %d: %d captives come at once, not %d" % [case[0], case[2], old.data.captives.size()])
		check(old.data.refugees.is_empty(), "no refugees yet")

func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("NEWCOMERS_SMOKE_FAILED ", label)
