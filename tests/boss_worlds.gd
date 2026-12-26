extends SceneTree
## Writes ready worlds for trying the raid leaders: a guarded village and a raid that is about to start.
## godot --headless --path . -s tests/boss_worlds.gd -- --out=/some/folder
## Copy the content of the folder into the user folder of the game and pick a world under "Continue".

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Clans = preload("res://scripts/clans.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Placement = preload("res://scripts/building_placement.gd")
const RaidRules = preload("res://scripts/raid_rules.gd")
const HERO := "Амир"
const SEED := 1848
const VILLAGE := ["campfire", "house", "warehouse", "smith", "well", "watchtower", "house", "kitchen", "warehouse", "garden", "tavern"]
const GEAR := {"iron_sword": 1, "bow": 1, "arrow": 30, "remedy": 5, "bandage": 5, "camp_meal": 6, "axe": 1, "iron_pickaxe": 1}
const STORES := {"wood": 60, "stone": 40, "rope": 10}
const GUARDS := ["Мирон", "Савва", "Лада"]
const GLADE := 9
const NOTICE_SECONDS := 70.0

func _initialize() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if out.is_empty():
		printerr("BOSS_WORLDS_FAILED pass -- --out=folder")
		quit(1)
		return
	var waves: Array = range(Bosses.FIRST_WAVE, Bosses.FIRST_WAVE + Bosses.ORDER.size())
	waves.append(Bosses.PAIR_WAVE)
	for index in waves.size():
		var names := PackedStringArray()
		for boss in Bosses.leaders(waves[index]):
			names.append(Bosses.title(boss, "ru").get_slice(" ", 0))
		var problem := write_world(out, waves[index], "%d. %s" % [index + 1, " и ".join(names)], index)
		if not problem.is_empty():
			printerr("BOSS_WORLDS_FAILED ", problem)
			quit(1)
			return
	print("BOSS_WORLDS_OK %d worlds in %s" % [waves.size(), out])
	quit(0)

func write_world(out: String, wave: int, title: String, index: int) -> String:
	# The same id every time, so that a second copy resets the world and adds no new one.
	var id := ("boss-world-%d" % wave).md5_text()
	var character := Profiles.profile({"name": HERO})
	var record := {"id": id, "mode": "solo", "title": title, "character": character, "token": Profiles.new_token(), "seed": SEED}
	var folder := out.path_join("worlds")
	var profiles := out.path_join("character_profiles/worlds")
	DirAccess.make_dir_recursive_absolute(folder)
	DirAccess.make_dir_recursive_absolute(profiles)
	var path := folder.path_join(id + ".json")
	var sim := Sim.new()
	var problem: String = sim.open(SEED, path)
	if not problem.is_empty():
		return problem
	var hero: String = sim.login(1, record.token, HERO, character)
	settle(sim, hero, wave, Clans.CLANS.keys()[index % Clans.CLANS.size()])
	if sim.save() != OK or not Profiles.new().write_profile(profiles.path_join(id + ".json"), record):
		return "could not write " + title
	return ""

static func settle(sim: RefCounted, hero: String, wave: int, clan: String) -> void:
	var player: Dictionary = sim.data.players[hero]
	var owner: String = sim.settlement_owner(hero)
	var center := Vector2i(Sim.position(player).round())
	clear_glade(sim, center)
	var altar := build(sim, owner, "settlement_center", center)
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[altar])
	for kind: String in VILLAGE:
		build(sim, owner, kind, center)
	player.x = entrance.x
	player.y = entrance.y
	sim.choose_clan(sim.settlement_owner(owner), clan)
	sim.data.raids_repelled[sim.settlement_owner(owner)] = wave - 1
	for item: String in GEAR:
		Pack.add(player.bag, item, GEAR[item])
	for _index in Clans.fighter_limit(wave - 1):
		for item: String in Clans.FIGHTER_COST:
			Pack.add(player.bag, item, Clans.FIGHTER_COST[item])
		sim.hire_fighter(owner, player)
	for item: String in STORES:
		Pack.add(player.bag, item, STORES[item])
	for index in GUARDS.size():
		var spot: Vector2i = sim._clear_standing_cell(entrance + Vector2i(index * 2 - 2, 3), entrance)
		sim.data.npcs[sim.next_id("n")] = {
			"owner": sim.settlement_owner(owner), "name": GUARDS[index], "x": spot.x, "y": spot.y, "health": 100.0, "role": "guard", "tool": "stone_sword",
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(),
		}
	# The hero has grown along with the village and has skill points to spend.
	player.xp = Heroes.xp_for(mini(Heroes.MAX_LEVEL, wave + 3))
	var raid: Dictionary = sim.data.first_raid
	var due := Calendar.minutes(sim.calendar_time()) + roundi(NOTICE_SECONDS * Calendar.MINUTES_PER_DAY / Calendar.DAY_SECONDS)
	raid.merge({
		"wave": wave, "serial": wave, "id": "raid-%d-%s" % [wave, sim.data.get("world_id", "")],
		"size": mini(RaidRules.LARGEST_GROUP, RaidRules.MIN_BANDITS + (wave - 1) * RaidRules.WAVE_GROWTH),
		"due_minute": due, "due_at": (due - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
		"day": floori(float(due) / Calendar.MINUTES_PER_DAY) + 1, "minute": due % Calendar.MINUTES_PER_DAY,
	}, true)

## The village has long cut down the trees around it.
static func clear_glade(sim: RefCounted, center: Vector2i) -> void:
	for x in range(-GLADE, GLADE + 1):
		for y in range(-GLADE, GLADE + 1):
			var cell := center + Vector2i(x, y)
			var kind: String = sim.world.resource_at(cell)
			if not kind.is_empty() and Vector2(x, y).length() <= GLADE:
				sim.data.deposits[sim.cell_key(cell)] = {"x": cell.x, "y": cell.y, "kind": kind, "left": 0, "regrow_at": sim.clock + 7200.0}

## Puts a finished building on the nearest free place, with a way around it.
static func build(sim: RefCounted, owner: String, kind: String, center: Vector2i) -> String:
	var size: Vector2i = Sim.BUILDINGS[kind].footprint
	for reach in range(0, 24):
		for turn in 32:
			var cell := center + Vector2i((Vector2.from_angle(TAU * turn / 32.0) * reach).round())
			var free := true
			for x in range(-1, size.x + 1):
				for y in range(-1, size.y + 1):
					free = free and sim.can_build_at(cell + Vector2i(x, y))
			if free:
				var id: String = sim.place_building(sim.settlement_owner(owner), kind, cell, {})
				sim.data.buildings[id].progress = 100.0
				sim.building_finished(sim.data.buildings[id])
				return id
	return ""
