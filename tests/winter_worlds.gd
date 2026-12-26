extends SceneTree
## Writes ready worlds for trying the winter: the last days of autumn, a blizzard, a village without firewood and ice on the water.
## godot --headless --path . -s tests/winter_worlds.gd -- --out=/some/folder
## Copy the content of the folder into the user folder of the game and pick a world under "Continue".

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Clans = preload("res://scripts/clans.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const DAY := Calendar.DAY_SECONDS
const WINTER := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS
const VILLAGE := ["campfire", "house", "warehouse", "kitchen", "house", "well", "garden", "warehouse", "house", "watchtower", "tailor", "carpenter", "house"]
const PEOPLE := [["Мирон", "lumberjack"], ["Савва", "idle"], ["Лада", "idle"], ["Веста", "idle"], ["Тихон", "idle"], ["Злата", "idle"]]
const GEAR := {"axe": 1, "iron_sword": 1, "camp_meal": 4, "bandage": 4, "seeds": 20, "herbs": 14}
## Title, the moment at which the world opens, and what lies in the warehouse.
const VIEWS := [
	["Зима 1: осень, готовимся", WINTER - DAY * 0.96, {"log": 24, "firewood": 6, "camp_meal": 2}],
	["Зима 2: метель", WINTER + 100.0, {"firewood": 90, "camp_meal": 8, "roast_meat": 6}],
	["Зима 3: дрова кончились", WINTER + 60.0, {"log": 6, "firewood": 2, "camp_meal": 1}],
	["Зима 4: лёд на воде", WINTER + DAY + 20.0, {"firewood": 90, "camp_meal": 8, "roast_meat": 6}],
]
const QUIET_DAYS := 4

func _initialize() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if out.is_empty():
		printerr("WINTER_WORLDS_FAILED pass -- --out=folder")
		quit(1)
		return
	for view: Array in VIEWS:
		var problem := write_world(out, view)
		if not problem.is_empty():
			printerr("WINTER_WORLDS_FAILED ", problem)
			quit(1)
			return
	print("WINTER_WORLDS_OK %d worlds in %s" % [VIEWS.size(), out])
	quit(0)

func write_world(out: String, view: Array) -> String:
	# The same id every time, so that a second copy resets the world and adds no new one.
	var id := str(view[0]).md5_text()
	var character := Profiles.profile({"name": Worlds.HERO})
	var record := {"id": id, "mode": "solo", "title": view[0], "character": character, "token": Profiles.new_token(), "seed": Worlds.SEED}
	var profiles := out.path_join("character_profiles/worlds")
	DirAccess.make_dir_recursive_absolute(out.path_join("worlds"))
	DirAccess.make_dir_recursive_absolute(profiles)
	var sim := Sim.new()
	var problem: String = sim.open(Worlds.SEED, out.path_join("worlds").path_join(id + ".json"))
	if not problem.is_empty():
		return problem
	var hero: String = sim.login(1, record.token, Worlds.HERO, character)
	settle(sim, hero, view[1], view[2])
	if sim.save() != OK or not Profiles.new().write_profile(profiles.path_join(id + ".json"), record):
		return "could not write " + str(view[0])
	return ""

static func settle(sim: RefCounted, hero: String, moment: float, stores: Dictionary) -> void:
	sim.clock = moment
	var player: Dictionary = sim.data.players[hero]
	var owner: String = sim.settlement_owner(hero)
	var center := Vector2i(Sim.position(player).round())
	Worlds.clear_glade(sim, center)
	var altar := Worlds.build(sim, owner, "settlement_center", center)
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[altar])
	for kind: String in VILLAGE:
		var id := Worlds.build(sim, owner, kind, center)
		if kind == "warehouse":
			sim.data.buildings[id].stock = stores.duplicate()
	player.x = entrance.x
	player.y = entrance.y
	player.clothing = "padded_clothing"
	for item: String in GEAR:
		Pack.add(player.bag, item, GEAR[item])
	sim.choose_clan(sim.settlement_owner(owner), Clans.CLANS.keys()[0])
	for index in PEOPLE.size():
		var spot: Vector2i = sim._clear_standing_cell(entrance + Vector2i(index * 2 - 5, 3), entrance)
		sim.data.npcs[sim.next_id("n")] = {
			"owner": sim.settlement_owner(owner), "name": PEOPLE[index][0], "x": spot.x, "y": spot.y, "health": 100.0, "role": PEOPLE[index][1], "tool": "axe",
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(),
		}
	var due := Calendar.minutes(sim.calendar_time()) + QUIET_DAYS * Calendar.MINUTES_PER_DAY
	sim.data.first_raid.merge({
		"due_minute": due, "due_at": (due - Calendar.START_MINUTE) * DAY / Calendar.MINUTES_PER_DAY,
		"day": floori(float(due) / Calendar.MINUTES_PER_DAY) + 1, "minute": due % Calendar.MINUTES_PER_DAY,
	}, true)
