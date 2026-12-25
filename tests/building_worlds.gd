extends SceneTree
## Writes ready worlds for looking at the buildings: a village with every kind of them, by day and under snow.
## godot --headless --path . -s tests/building_worlds.gd -- --out=/some/folder
## Copy the content of the folder into the user folder of the game and pick a world under "Continue".

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Clans = preload("res://scripts/clans.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const WALL := ["wood_fence", "wood_fence", "wood_fence", "stone_fence", "stone_fence", "stone_fence", "stone_fence"]
const GATE := 4
## Title and the second of the day at which the world opens. Snow falls from the 300th to the 392nd.
const VIEWS := [["Постройки: день", 0.0], ["Постройки: снег", 330.0]]
const QUIET_DAYS := 10

func _initialize() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if out.is_empty():
		printerr("BUILDING_WORLDS_FAILED pass -- --out=folder")
		quit(1)
		return
	for view: Array in VIEWS:
		var problem := write_world(out, view[0], view[1])
		if not problem.is_empty():
			printerr("BUILDING_WORLDS_FAILED ", problem)
			quit(1)
			return
	print("BUILDING_WORLDS_OK %d worlds in %s" % [VIEWS.size(), out])
	quit(0)

func write_world(out: String, title: String, second: float) -> String:
	# The same id every time, so that a second copy resets the world and adds no new one.
	var id := title.md5_text()
	var character := Profiles.profile({"name": Worlds.HERO})
	var record := {"id": id, "mode": "solo", "title": title, "character": character, "token": Profiles.new_token(), "seed": Worlds.SEED}
	var profiles := out.path_join("character_profiles/worlds")
	DirAccess.make_dir_recursive_absolute(out.path_join("worlds"))
	DirAccess.make_dir_recursive_absolute(profiles)
	var sim := Sim.new()
	var problem: String = sim.open(Worlds.SEED, out.path_join("worlds").path_join(id + ".json"))
	if not problem.is_empty():
		return problem
	var hero: String = sim.login(1, record.token, Worlds.HERO, character)
	sim.clock = second
	problem = settle(sim, hero)
	if problem.is_empty() and (sim.save() != OK or not Profiles.new().write_profile(profiles.path_join(id + ".json"), record)):
		problem = "could not write " + title
	return problem

static func settle(sim: RefCounted, hero: String) -> String:
	var player: Dictionary = sim.data.players[hero]
	var owner: String = sim.settlement_owner(hero)
	var center := Vector2i(Sim.position(player).round())
	for offset in [Vector2i.ZERO, Vector2i(6, 6), Vector2i(6, -6), Vector2i(-6, 6), Vector2i(-6, -6)]:
		Worlds.clear_glade(sim, center + offset)
	var altar := Worlds.build(sim, owner, "settlement_center", center)
	for kind: String in Sim.BUILDINGS:
		if kind != "settlement_center" and kind not in WALL and Worlds.build(sim, owner, kind, center).is_empty():
			return "no place for " + kind
	if not raise_wall(sim, owner, center):
		return "no place for the wall"
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[altar])
	player.x = entrance.x
	player.y = entrance.y
	sim.choose_clan(sim.settlement_owner(owner), Clans.CLANS.keys()[0])
	var due := Calendar.minutes(sim.calendar_time()) + QUIET_DAYS * Calendar.MINUTES_PER_DAY
	sim.data.first_raid.merge({
		"due_minute": due, "due_at": (due - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY,
		"day": floori(float(due) / Calendar.MINUTES_PER_DAY) + 1, "minute": due % Calendar.MINUTES_PER_DAY,
	}, true)
	return ""

## A palisade that goes over into a stone wall with a gate, on the nearest free line in front of the village.
static func raise_wall(sim: RefCounted, owner: String, center: Vector2i) -> bool:
	for row in range(4, 24):
		for side in [0, 2, -2, 4, -4, 6, -6]:
			var first := center + Vector2i(side - WALL.size() / 2, row)
			var free := true
			for x in WALL.size():
				for y in range(-1, 2):
					free = free and sim.can_build_at(first + Vector2i(x, y))
			if free:
				for x in WALL.size():
					var id: String = sim.place_building(sim.settlement_owner(owner), WALL[x], first + Vector2i(x, 0), {})
					var part: Dictionary = sim.data.buildings[id]
					part.progress = 100.0
					sim.building_finished(part)
					if x == GATE:
						part.gate_axis = "x"
				return true
	return false
