extends "res://tests/clan_smoke.gd"
## Rare places: where they stand, who guards them, what each of them gives, and how the spirits of the shrine burn.

const Places = preload("res://scripts/rare_places.gd")
const Spirits = preload("res://scripts/shrine_spirits.gd")
const Placement = preload("res://scripts/building_placement.gd")
const World = preload("res://scripts/world_system.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const GUEST := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const SEEDS := [1848, 7, 20251228, 99, 5150]

## Open flat ground, so that only walls stand in the way.
class Field extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN
	func resource_at(_cell: Vector2i) -> String:
		return ""

func _run() -> void:
	check_worlds()
	check_old_world()
	check_smithy_and_mine()
	check_ballista()
	check_walls()
	check_weapons_pass()
	for seed_value: int in SEEDS:
		check_alone(seed_value)
	check_blown_out()
	check_forgotten()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("RARE_PLACES_OK worlds, older worlds, guards, treasures, ballista, blessed walls, spirits and fire, solo victory")
	quit(0)

func camp(sim: RefCounted, kind: String) -> Dictionary:
	return sim.data.rescue_camps.get(sim.data.rare_places[kind], {})

func fresh(seed_value: int) -> Dictionary:
	var path := "user://places-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	var sim := Sim.new()
	_check(sim.open(seed_value, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Алёна")
	return {"sim": sim, "id": id, "player": sim.data.players[id], "path": path}

func check_worlds() -> void:
	for seed_value: int in SEEDS:
		var world := fresh(seed_value)
		var sim: RefCounted = world.sim
		var start := Vector2i(Sim.position(world.player))
		for kind: String in Places.KINDS:
			var place := camp(sim, kind)
			if place.is_empty():
				_check(false, "world %d has a %s" % [seed_value, kind])
				continue
			var cell := Vector2i(int(place.x), int(place.y))
			var way: Array[Vector2i] = sim.world.find_path(start, cell, sim.navigation_blockers(), 20000)
			_check(way.size() > Places.SHORT_WALK, "%s of world %d lies far away and can be reached: %d" % [kind, seed_value, way.size()])
			_check(place.guards.size() == Places.KINDS[kind].crew.size(), kind + " has its guards")
			for id: String in place.guards:
				_check(not sim.is_obstacle(Vector2i(Sim.position(sim.data.bandits[id]))), "no guard stands in a wall")
			for other: String in Places.KINDS:
				if other != kind and not camp(sim, other).is_empty():
					_check(Sim.position(camp(sim, other)).distance_to(Vector2(cell)) >= Places.TIGHT_SPACING, "places keep apart")
		var frame: Dictionary = sim.snapshot(world.id)
		_check(frame.places.size() == Places.KINDS.size() and frame.places.values().all(func(mark: Dictionary) -> bool: return mark.kind == "" and not mark.taken),
			"the map shows every place as unknown")
		_check(not sim.data.expedition_sites.values().any(func(site: Dictionary) -> bool: return site.kind == "old_mine"), "no second mine")
		var before: Dictionary = sim.data.rare_places.duplicate()
		_check(sim.save() == OK, "save")
		var again := Sim.new()
		_check(again.open(0, world.path).is_empty(), "reload")
		again.login(1, KEY, "Алёна")
		_check(again.data.rare_places == before and again.data.rescue_camps.size() == sim.data.rescue_camps.size(), "a reload adds nothing")

## A world of an older version gets its places at the next login, and its mine stays where it was.
func check_old_world() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	for id: String in sim.data.rare_places.values():
		for guard: String in sim.data.rescue_camps[id].guards:
			sim.data.bandits.erase(guard)
		sim.data.rescue_camps.erase(id)
	sim.data.erase("rare_places")
	var mine := Vector2i.ZERO
	var start := Vector2i(Sim.position(world.player))
	for radius in range(24, 60):
		for angle in 32:
			var cell := start + Vector2i((Vector2.RIGHT.rotated(TAU * angle / 32.0) * radius).round())
			if mine == Vector2i.ZERO and Places._fits(sim.rescue, sim, cell - Places.HOUSE, "mine", 0.0) \
					and not sim.world.find_path(start, cell, {}, 20000).is_empty():
				mine = cell
	sim.data.expedition_sites["old_mine_site"] = {"x": mine.x, "y": mine.y, "kind": "old_mine", "opened": true}
	_check(sim.save() == OK, "save the older world")
	var again := Sim.new()
	_check(again.open(0, world.path).is_empty(), "open the older world")
	again.login(1, KEY, "Алёна")
	_check(again.data.rare_places.size() == Places.KINDS.size() and Places.house(camp(again, "mine")) == Vector2(mine), "the old mine becomes the lost mine at its place")
	_check(not again.data.expedition_sites.has("old_mine_site") and not again.data.has("mine_spots"), "the old record is gone")

func check_smithy_and_mine() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	var guest: String = sim.login(2, GUEST, "Борис")
	for kind: String in ["smithy", "mine"]:
		var id: String = sim.data.rare_places[kind]
		var place := camp(sim, kind)
		move_to(world.player, Sim.position(place) + Vector2(0, 1))
		_check(act(sim, "open_chest", [id]) == "captive_guarded", "guards keep the chest of the " + kind)
		for guard: String in place.guards.duplicate():
			_check(sim.rescue.hit(guard, 1000.0, Sim.position(sim.data.bandits[guard]), true) == "bandit_defeated", "a guard falls")
		_check(act(sim, "open_chest", [id]) == "boon_found", "open the chest of the " + kind)
		_check(act(sim, "open_chest", [id]) == "chest_empty", "only once")
		var frame: Dictionary = sim.snapshot(guest)
		_check(frame.boons.has(Places.KINDS[kind].boon) and frame.places[id].taken, "everybody learns of the treasure")
		_check(sim.snapshot(world.id).places[id].kind == kind, "whoever was there knows the place")
	var blades := 0
	for drop: Dictionary in sim.data.drops.values():
		blades += int(drop.qty) if drop.item == Places.BLADE else 0
	_check(blades == 2, "a blade for every hero, found %d" % blades)
	var craftable: float = Items.WEAPON_DAMAGE.keys().filter(func(item: String) -> bool: return item != Places.BLADE).map(func(item: String) -> float:
		return maxf(Items.melee_damage(item), Items.melee_damage(item + "_3") if item + "_3" in Items.WEAPON_VARIANTS else 0.0)).max()
	_check(Items.melee_damage(Places.BLADE) > craftable and not Pack.RECIPES.has(Places.BLADE), "nothing in the village is as strong")
	# The place stays when the days pass, and nobody builds through it.
	sim.clock += Calendar.DAY_SECONDS * 3.0
	move_to(world.player, Vector2.ZERO)
	sim.rescue.advance(0.2)
	_check(not camp(sim, "smithy").is_empty(), "the place stays on the map")
	var record: Dictionary = sim.rescue.overview(Vector2.ZERO, INF)[sim.data.rare_places.smithy]
	_check(Obstacles.loose(Places.house(record), {}, {"smithy": record}, {}).size() >= 2 and Obstacles.landmarks({}, {"smithy": record}, {}).size() >= 9,
		"the house has to be walked around")
	var field := Field.new(1848)
	var stand := Places.house(record) + Vector2(0, 5)
	var plan := {"players": {"me": {"x": stand.x, "y": stand.y, "spawn_x": stand.x, "spawn_y": stand.y}}, "own_settlement": {"x": 0, "y": 0},
		"completed": {"settlement_center": 1}, "camps": {"smithy": record}, "available_materials": {"wood": 99, "rope": 99}}
	_check(Placement.preview(field, plan, "me", "wood_fence", Vector2i(Places.house(record))) == "place_stands", "no fence goes through the house")

func check_ballista() -> void:
	var village := found_village("")
	var sim: RefCounted = village.sim
	sim.world = Field.new(1848)
	var owner: String = sim.settlement_owner(village.id)
	var smith: String = sim.place_building(owner, "smith", Vector2i(5, 0), {})
	sim.data.buildings[smith].progress = 100.0
	var design: Resource = Economy.BUILDINGS.ballista
	for item: String in design.cost():
		Pack.add(village.player.bag, item, design.cost()[item])
	var yard := Vector2i(-4, 3)
	_check(act(sim, "build", ["ballista", yard, 0]) == "prerequisite", "no ballista without the drawing")
	Places.grant(sim, "ballista")
	_check(act(sim, "build", ["ballista", yard, 0]) == "placed", "the drawing allows a ballista")
	var id := ""
	for other: String in sim.data.buildings:
		if sim.data.buildings[other].type == "ballista":
			id = other
	begin_raid(sim)
	var raiders := members(sim)
	var target: String = raiders[0]
	for other in raiders:
		move_to(sim.data.bandits[other], Vector2(60, 60))
	sim.data.bandits[target].merge({"x": -4.0, "y": 13.0, "health": 500.0, "variant": "warrior"}, true)
	for _step in 8:
		sim.clock += 0.3
		sim.ballistas.advance(sim)
	_check(not sim.data.first_raid.has("missiles"), "a building site does not shoot")
	sim.data.buildings[id].progress = 100.0
	var shots := 0
	for _step in 80:
		sim.clock += 0.125
		var before: int = sim.data.first_raid.get("missiles", []).size()
		sim.ballistas.advance(sim)
		shots += maxi(0, sim.data.first_raid.get("missiles", []).size() - before)
		sim.raid.Warriors.advance_missiles(sim.raid, sim, sim.data.first_raid, Vector2.ZERO)
	_check(shots == 2, "it reloads for five seconds: %d shots in ten" % shots)
	_check(is_equal_approx(float(sim.data.bandits[target].health), 500.0 - 2.0 * sim.Ballistas.DAMAGE), "every bolt hits")
	move_to(sim.data.bandits[target], Vector2(40, 40))
	sim.clock += 10.0
	sim.ballistas.advance(sim)
	_check(sim.data.first_raid.get("missiles", []).is_empty(), "nobody far away is shot at")

func check_walls() -> void:
	var village := found_village("")
	var sim: RefCounted = village.sim
	var owner: String = sim.settlement_owner(village.id)
	var fence: String = sim.place_building(owner, "stone_fence", Vector2i(8, 0), {})
	var house: String = sim.place_building(owner, "house", Vector2i(10, 4), {})
	var plain: float = sim.data.buildings[fence].hp
	sim.ruins._damage_building(fence, 15.0)
	_check(is_equal_approx(plain - sim.data.buildings[fence].hp, 15.0), "a plain wall")
	Places.grant(sim, "walls")
	sim.ruins._damage_building(fence, 15.0)
	_check(is_equal_approx(plain - sim.data.buildings[fence].hp, 25.0), "a blessed wall takes less damage")
	var roof: float = sim.data.buildings[house].hp
	sim.ruins._damage_building(house, 15.0)
	_check(is_equal_approx(roof - sim.data.buildings[house].hp, 15.0), "houses are not blessed")

func shrine(seed_value := 1848) -> Dictionary:
	var world := fresh(seed_value)
	world.camp = camp(world.sim, "shrine")
	world.key = world.sim.data.rare_places.shrine
	world.center = Sim.position(world.camp)
	world.player.grace_until = 0.0
	world.sim.intents[world.id].erase("grace_until")
	return world

func tick(sim: RefCounted) -> void:
	sim.clock += RaidRules.SIM_STEP
	sim.rescue.spirits.advance(sim, RaidRules.SIM_STEP)

func check_weapons_pass() -> void:
	var world := shrine()
	var sim: RefCounted = world.sim
	move_to(world.player, world.center + Vector2(0, 2))
	tick(sim)
	var rite: Dictionary = sim.rescue.spirits.rite(world.key, world.camp)
	_check(rite.spirits.size() == Spirits.COUNT, "spirits guard the shrine")
	for spirit: Dictionary in rite.spirits:
		spirit.point = Sim.position(world.player) + Vector2(1, 0)
	world.player.bag[0] = {"item": Places.BLADE, "qty": 1}
	world.player.equipped = 0
	_check(act(sim, "attack", [Vector2.RIGHT]) == "spirit_unharmed", "a blade passes through a spirit")
	_check(act(sim, "attack", [Vector2.LEFT]) == "miss", "a blow into the air stays a miss")
	_check(rite.spirits.all(func(spirit: Dictionary) -> bool: return spirit.health == Spirits.HEALTH), "and does not hurt it")
	move_to(world.player, world.center + Vector2(0, 1))
	_check(act(sim, "open_chest", [world.key]) == "shrine_haunted", "the spirits keep the chest")

## A lone hero without armour draws the spirits to one side and sprints to the
## opposite fire. Guard that fire until the spirits burn, then light the rest.
func check_alone(seed_value: int) -> void:
	var world := shrine(seed_value)
	var sim: RefCounted = world.sim
	var player: Dictionary = world.player
	var spots := Places.braziers(world.camp)
	move_to(player, world.center + Vector2(0, 7))
	var lowest := 100.0
	var seconds := 0.0
	# Pass south of the shrine, then visit the braziers clockwise.
	var route := [Vector2(-4.8, 1.5), Vector2(3.5, 1.5), Vector2(5, -1), Vector2(4, 4), Vector2(-4, 4), Vector2(-5, -1)]
	var fires := [-1, -1, 1, 3, 2, 0]
	var stage := 0
	var lure := 0.0
	while seconds < 240.0 and not world.camp.get("cleansed", false):
		seconds += RaidRules.SIM_STEP
		sim.advance(RaidRules.SIM_STEP)
		if sim.fallen.has(world.id) or Sim.position(player).distance_to(world.center) > 15.0:
			break
		lowest = minf(lowest, float(player.health))
		var rite: Dictionary = sim.rescue.spirits.rite(world.key, world.camp)
		var at := Sim.position(player) - Vector2(world.center)
		if OS.has_environment("TRACE") and fmod(seconds, 2.0) < 0.1:
			print("%.0f hp %.0f at %s lit %s k %s sp %s" % [seconds, player.health, at, rite.lit, rite.kindling, rite.spirits])
		if stage >= route.size():
			break
		var goal: Vector2 = route[stage]
		var target: int = fires[stage]
		var ready := goal.distance_to(at) < 0.32
		if target >= 0:
			# Reach the far side of the first brazier before standing still.
			ready = Sim.position(player).distance_to(spots[target]) <= Spirits.LIGHT_REACH and (target != 1 or at.x >= 4.72)
		if not ready:
			sim.input_for(1, at.direction_to(goal), true, false)
			continue
		sim.input_for(1, Vector2.ZERO, false, false)
		if stage == 0:
			lure += RaidRules.SIM_STEP
			if lure < 2.5:
				continue
		if target >= 0:
			if not rite.lit[target]:
				sim.rescue.spirits.kindle(sim, world.id, world.key, target)
				continue
			if not rite.spirits.is_empty():
				continue
		stage += 1
	_check(world.camp.get("cleansed", false), "one hero cleans the shrine of world %d: %.0f s, health %.0f" % [seed_value, seconds, lowest])
	print("  alone in world %d: %.0f s, lowest health %.0f" % [seed_value, seconds, lowest])
	_check(Places.has_boon(sim, "walls") and sim.snapshot(world.id).shrines[world.key].spirits.is_empty(), "the walls are blessed and the spirits are gone")
	move_to(player, world.center + Vector2(0, 1))
	_check(act(sim, "open_chest", [world.key]) == "chest_opened", "the chest is free")
	_check(sim.save() == OK, "save the clean shrine")
	var again := Sim.new()
	_check(again.open(0, world.path).is_empty(), "reload the clean shrine")
	again.login(1, KEY, "Алёна")
	var state: Dictionary = again.rescue.spirits.overview(again, world.center, 10.0)[world.key]
	_check(state.cleansed and state.spirits.is_empty() and not state.lit.has(false) and Places.has_boon(again, "walls"), "the shrine stays clean")

## Left alone, a fire is blown out. A hero beside it keeps it, and the spirit burns.
func check_blown_out() -> void:
	for guarded: bool in [false, true]:
		var world := shrine()
		var sim: RefCounted = world.sim
		var fire: Vector2 = Places.braziers(world.camp)[2]
		move_to(world.player, fire + Vector2(0, 0.9) if guarded else world.center + Vector2(0, 20))
		tick(sim)
		var rite: Dictionary = sim.rescue.spirits.rite(world.key, world.camp)
		rite.lit[2] = true
		var out := false
		for _index in 240:
			world.player.health = 100.0
			tick(sim)
			out = out or not rite.lit[2]
		_check(out != guarded, "a fire with a hero beside it stays alight" if guarded else "a lonely fire goes out")
		_check((rite.spirits.size() < Spirits.COUNT) == guarded, "spirits burn at a guarded fire: %d left" % rite.spirits.size())

func check_forgotten() -> void:
	var world := shrine()
	var sim: RefCounted = world.sim
	move_to(world.player, world.center + Vector2(0, 6))
	tick(sim)
	sim.rescue.spirits.rite(world.key, world.camp).lit[0] = true
	move_to(world.player, world.center + Vector2(0, 60))
	for _index in 260:
		tick(sim)
	_check(not sim.rescue.spirits.rite(world.key, world.camp).lit.has(true), "the shrine goes dark when everybody has left")
