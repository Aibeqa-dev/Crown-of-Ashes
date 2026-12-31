extends SceneTree
## Bridges that are broken and mended, old dams that flood the ford below them, and raids that come over the river.
## godot --headless --path . --script res://tests/river_works_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Sites = preload("res://scripts/river_sites.gd")
const Works = preload("res://scripts/river_works.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const World = preload("res://scripts/world_system.gd")
const KEY := "river-hero-river-hero-river-hero"
const STEP := 0.1

var sim: Sim
var hero: String
var player: Dictionary
var _failed := false
var _path := "user://river-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for check: Callable in ([_check_raids] if "--raids" in OS.get_cmdline_user_args() else [_check_places, _check_bridge, _check_dam, _check_winter, _check_old_world, _check_raids]):
		if not _failed:
			check.call()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	if not _failed:
		print("RIVER_WORKS_SMOKE_OK places, bridge, dam, winter, old world, raids")
	quit(int(_failed))

func _check_places() -> void:
	for seed_value: int in [1848, 742190, 5, 77123]:
		var world := World.new(seed_value)
		var plan := Sites.plan(world)
		var kinds := {}
		var used := {}
		for id in plan:
			var site := plan[id]
			kinds[site.kind] = int(kinds.get(site.kind, 0)) + 1
			for cell: Vector2i in site.cells:
				_check(not used.has(cell), "seed %d: two places share %s" % [seed_value, cell])
				used[cell] = true
			if site.kind == Sites.DAM:
				var ford := plan[site.ford]
				_check(ford.cells.all(func(cell: Vector2i) -> bool: return site.flood.bed.has(cell)), "seed %d: the flood of %s covers its ford" % [seed_value, id])
		_check(kinds.get(Sites.BRIDGE, 0) >= 4 and kinds.get(Sites.DAM, 0) >= 3 and kinds.get(Sites.FORD, 0) >= 3, "seed %d has places: %s" % [seed_value, kinds])
		world.set_river(Works.channels_of(plan), Works.shallows_of(plan))
		_check(Works.lay(world, plan, {}), "lay the crossings")
		for site in plan.values():
			for cell: Vector2i in site.cells:
				if world.is_water(cell):
					_check(world.is_walkable(cell) == (site.kind != Sites.DAM) and not world.is_buildable(cell), "seed %d: %s at %s" % [seed_value, site.kind, cell])

func _check_bridge() -> void:
	_begin(1848)
	var id := _nearest(Sites.BRIDGE)
	var site: Dictionary = sim.river.plan[id]
	var inside: Vector2i = site.cells[site.cells.size() / 2]
	_check(sim.can_move(Vector2(inside)) and not sim.in_water(Vector2(inside)), "a whole bridge is dry")
	var straight := sim.find_way(site.near, site.far, {}, 4000).size()
	_stand(inside)
	_check(sim.command(1, "river", [id]) == "bridge_step_off", "nobody saws off his own branch")
	_stand(site.near)
	_wait(0.6)
	sim.data.bandits["raider"] = _raider(inside)
	_check(sim.command(1, "river", [id]) == "bridge_breaking", "start to break the bridge")
	_check(_look().players[hero].get("river_work", {}).get("site") == id, "everybody sees the work")
	_wait(2.0)
	sim.command(1, "river", [id])
	_check(_look().players[hero].get("river_work", {}).is_empty(), "the same key stops it")
	_wait(0.6)
	sim.command(1, "river", [id])
	_wait(3.4)
	_check(sim.data.river_works[id].broken and _look().river[id].broken, "the work goes on where it stopped")
	_check(sim.world.is_swimmable(inside) and not sim.world.is_walkable(inside), "there is water instead of the bridge")
	_check(sim.afloat(Sim.position(sim.data.bandits.raider)), "whoever stood on it is in the water")
	sim.data.bandits.clear()
	var around := sim.find_way(site.near, site.far, {}, 4000).size()
	_check(around == 0 or around > straight + 6, "the way around is long: %d instead of %d" % [around, straight])
	_wait(0.6)
	player.bag = Pack.new_bag()
	_check(sim.command(1, "river", [id]) == "bridge_materials", "a new bridge costs wood")
	Pack.add(player.bag, "wood", 8)
	_wait(0.6)
	_check(sim.command(1, "river", [id]) == "bridge_mending", "mend it")
	_check(sim.save() == OK, "save in the middle")
	_wait(10.4)
	_check(not sim.data.river_works[id].broken and sim.can_move(Vector2(inside)) and int(Pack.summary(player.bag).get("wood", 0)) == 2, "the bridge stands again for six wood: %s" % [player.bag])
	var again := Sim.new()
	_check(again.open(1848, _path).is_empty() and again.data.river_works[id].broken and again.world.is_swimmable(inside), "the saved world has it broken")

func _check_dam() -> void:
	_begin(1848)
	var id := _nearest(Sites.DAM)
	var site: Dictionary = sim.river.plan[id]
	var ford: Dictionary = sim.river.plan[site.ford]
	var middle: Vector2i = ford.cells[ford.cells.size() / 2]
	var lever: Vector2i = site.near
	_check(sim.can_move(Vector2(middle)) and sim.wades(Vector2(middle)), "people wade through the ford")
	_check(not sim.can_move(Vector2(site.cells[0])), "nobody walks over the dam")
	_stand(lever)
	player.bag = Pack.new_bag()
	_check(sim.command(1, "river", [id]) == "dam_materials", "an old dam needs wood and stone")
	Pack.add(player.bag, "wood", 10)
	Pack.add(player.bag, "stone", 6)
	_wait(0.6)
	_check(sim.command(1, "river", [id]) == "dam_mending", "mend the dam")
	_wait(16.4)
	_check(sim.data.river_works[id].state == Works.FILLING and int(Pack.summary(player.bag).get("wood", 0)) + int(Pack.summary(player.bag).get("stone", 0)) == 0, "it is shut and the water rises: %s" % [sim.data.river_works[id]])
	_check(sim.command(1, "river", [id]) == "dam_filling", "it is not full at once")
	sim.data.river_works[id].at = sim.clock - Works.FILL_SECONDS
	_wait(0.6)
	_check(sim.data.river_works[id].state == Works.READY, "it is full")
	_check(sim.save() == OK, "save a full dam")
	sim = Sim.new()
	_check(sim.open(1848, _path).is_empty() and sim.data.river_works[id].state == Works.READY, "it stays full in a saved world")
	hero = sim.login(1, KEY, "Мирон")
	player = sim.data.players[hero]
	_stand(lever)
	var raid: Dictionary = sim.data.first_raid
	raid.state = "active"
	raid.spawned_at = sim.clock
	raid.size = 2
	sim.data.bandits["wader"] = _raider(middle)
	sim.data.bandits["safe"] = _raider(ford.near - ford.along * 5)
	for id_of_raider: String in ["wader", "safe"]:
		sim.data.bandits[id_of_raider].raid_id = raid.id
	_check(sim.command(1, "river", [id]) == "dam_opened", "pull the lever")
	var closed := false
	var hit_at := -1.0
	for step in 160:
		sim.clock += STEP
		sim.river.advance(sim, STEP)
		_stand(lever)
		if hit_at < 0.0 and (not sim.data.bandits.has("wader") or float(sim.data.bandits.wader.health) <= 0.0):
			hit_at = (step + 1) * STEP
		elif sim.data.bandits.has("wader") and hit_at < 0.0:
			sim.data.bandits.wader.x = float(middle.x)
			sim.data.bandits.wader.y = float(middle.y)
		closed = closed or not sim.world.is_walkable(middle)
	var due := Works.arrival(site.flood.bed[middle])
	_check(absf(hit_at - due) < 0.4, "the front takes the wader away after %.1f s, due %.1f" % [hit_at, due])
	_check(sim.data.bandits.has("safe") and float(sim.data.bandits.safe.health) == 100.0, "the one on dry land is well")
	_check(float(player.health) == 100.0, "the hero at the lever is well: %s" % player.health)
	_check(closed and sim.can_move(Vector2(middle)) and sim.data.river_works[id].state == Works.RUIN, "the ford is shut during the flood, then the dam is a ruin again")

func _check_winter() -> void:
	_begin(1848)
	var id := _nearest(Sites.DAM)
	var site: Dictionary = sim.river.plan[id]
	sim.ice.firm = true
	var under: Array = site.flood.bed.keys().filter(func(cell: Vector2i) -> bool: return sim.ice.is_solid(cell))
	_check(not under.is_empty(), "there is ice in the bed")
	sim.data.river_works[id].state = Works.READY
	_stand(site.near)
	_check(sim.command(1, "river", [id]) == "dam_opened", "pull the lever in winter")
	for step in 60:
		sim.ice.firm = true
		sim.river.advance(sim, STEP)
		sim.clock += STEP
	_check(under.filter(func(cell: Vector2i) -> bool: return sim.ice.is_solid(cell)).size() < under.size() / 2, "the flood breaks the ice")

## A world from before the bridges has none of the data, and may have a building in the way.
func _check_old_world() -> void:
	_begin(1848)
	var id := _nearest(Sites.BRIDGE)
	var bank: Vector2i = sim.river.plan[id].near
	sim.data.erase("river_works")
	sim.place_building(sim.settlement_owner(hero), "campfire", bank, {})
	_check(sim.save() == OK, "save an old world")
	var again := Sim.new()
	_check(again.open(1848, _path).is_empty() and not again.river.plan.has(id) and again.river.plan.size() > 5, "a place with a building on it is left out")

func _check_raids() -> void:
	var over := 0
	var runs := 0
	for seed_value: int in [1848, 742190, 5, 77123]:
		for broken: bool in [false, true]:
			_begin(seed_value)
			_settle_by_the_river()
			var raid: Dictionary = sim.data.first_raid
			sim.clock = float(raid.due_at) - sim.calendar_offset - 60.0
			var before := Time.get_ticks_usec()
			sim.raid.advance(STEP)
			var cost := Time.get_ticks_usec() - before
			var way: Dictionary = raid.get("way", {})
			print("seed %d: way %s in %.0f ms" % [seed_value, way, cost / 1000.0])
			if way.is_empty():
				continue
			_check(sim.raid.summary().way == way, "everybody hears of the way")
			if broken and way.kind != Sites.BRIDGE:
				continue
			if broken:
				sim.data.river_works[way.id].broken = true
				sim.river._lay(sim)
			runs += 1
			var crossed := _run_raid(raid, sim.river.plan[way.id], broken)
			over += int(crossed and not broken)
	_check(runs >= 3 and over >= 2, "raiders come over the river: %d of %d" % [over, runs])

func _run_raid(raid: Dictionary, site: Dictionary, broken: bool) -> bool:
	var altar := Sim.position(sim.data.buildings[sim.altar_id(sim.settlement_owner(hero))])
	sim.clock = float(raid.due_at) - sim.calendar_offset - STEP
	sim.intents[hero].grace_until = INF
	var crossed := {}
	var arrived := {}
	var seconds := 0.0
	var slowest := 0
	var band := 0
	while seconds < 90.0:
		seconds += STEP
		sim.clock += STEP
		var before := Time.get_ticks_usec()
		sim.raid.advance(STEP)
		sim.river.advance(sim, STEP)
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
		var living: Array[String] = sim.raid.living_ids(sim, raid.id)
		band = maxi(band, living.size())
		for id: String in living:
			var place := Sim.position(sim.data.bandits[id])
			if Vector2i(place.round()) in site.cells and sim.world.is_water(Vector2i(place.round())):
				crossed[id] = true
			if place.distance_to(altar) < 14.0:
				arrived[id] = true
		if band > 0 and arrived.size() >= band:
			break
	print("  %s %s: band %d, crossed %d, arrived %d in %.0f s, slowest step %.0f ms" % ["broken" if broken else "whole", site.kind, band, crossed.size(), arrived.size(), seconds, slowest / 1000.0])
	_check(band > 0 and arrived.size() >= band, "everybody reaches the village")
	if broken:
		_check(crossed.is_empty(), "nobody crosses a broken bridge")
	return crossed.size() * 2 >= band

## The altar goes near to the most convenient crossing on the side where the clearing is.
func _settle_by_the_river() -> void:
	Worlds.settle(sim, hero, 2, "oakwood")
	sim.data.npcs.clear()
	sim.data.animals.clear()

func _begin(seed_value: int) -> void:
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	sim = Sim.new()
	_check(sim.open(seed_value, _path).is_empty(), "open the world")
	# The name of the world decides by which bridge a raid comes. A new world gets a random one.
	sim.data.world_id = "river-works-%d" % seed_value
	hero = sim.login(1, KEY, "Мирон")
	player = sim.data.players[hero]
	sim.data.bandits.clear()
	sim.data.rescue_camps.clear()
	sim.data.captives.clear()
	sim.data.animals.clear()

func _nearest(kind: String) -> String:
	var found := ""
	var closest := INF
	for id in sim.river.plan:
		var site: Dictionary = sim.river.plan[id]
		var distance := Vector2(site.near).length()
		if site.kind == kind and distance < closest and not sim.is_obstacle(site.near) and not sim.is_obstacle(site.far):
			closest = distance
			found = id
	return found

func _raider(cell: Vector2i) -> Dictionary:
	return {"x": float(cell.x), "y": float(cell.y), "health": 100.0, "max_health": 100.0, "variant": "raider", "raid_id": "none", "facing": "down", "attack_at": INF, "state": "hold"}

func _wait(seconds: float) -> void:
	var where := Sim.position(player)
	for step in roundi(seconds / STEP):
		sim.input_for(1, Vector2.ZERO, false, false)
		sim.advance(STEP)
		_check(Sim.position(player).distance_to(where) < 0.5, "the hero stays where he is")

func _stand(cell: Vector2i) -> void:
	player.x = float(cell.x)
	player.y = float(cell.y)

func _check(value: bool, what: String) -> void:
	if not value and not _failed:
		_failed = true
		printerr("RIVER_WORKS_SMOKE_FAILED ", what)

func _look() -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(hero)
