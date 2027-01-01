extends "res://tests/checks.gd"
## Everybody who can live in the village has a Kazakh name, and people of an older world get theirs when it opens.
## godot --headless --path . -s tests/people_names_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Names = preload("res://scripts/people_names.gd")
const Voices = preload("res://scripts/world_voices.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Couple = preload("res://scripts/married_couple.gd")
const KEY := "acacacacacacacacacacacacacacacacacacacacacacacac"

func _run() -> void:
	check_lists()
	check_new_world()
	check_older_world()
	if _passed:
		print("PEOPLE_NAMES_OK lists, voices, a new world and an older world")
	quit(0 if _passed else 1)

func check_lists() -> void:
	var all: Array = Names.CAPTIVES + Names.REFUGEES + Names.SETTLERS + Names.TRADERS + Names.FIGHTERS
	var seen := {}
	for person: String in all:
		_check(not seen.has(person), "%s is one person" % person)
		seen[person] = true
		_check(not Names.FORMER.has(person), "%s is a new name" % person)
	for person: String in Names.TRADERS + Names.FIGHTERS:
		_check(not Names.is_woman(person), "%s is a man" % person)
	# The captives and the returning settlers alternate, as their former names did.
	for index in Names.CAPTIVES.size():
		_check(Names.is_woman(Names.CAPTIVES[index]) == (index % 2 == 0), "%s keeps the sex" % Names.CAPTIVES[index])
	for index in Names.REFUGEES.size():
		_check(Names.is_woman(Names.REFUGEES[index]) == (index % 2 == 0), "%s keeps the sex" % Names.REFUGEES[index])
	for former: String in Names.FORMER:
		_check(Names.is_woman(former) == Names.is_woman(Names.FORMER[former]), "%s stays the same person" % former)
		_check(not Names.FORMER.has(Names.FORMER[former]), "%s is renamed once" % former)
	_check(Names.is_woman(Couple.PEOPLE[Couple.GULZHAN].name) and not Names.is_woman(Couple.PEOPLE[Couple.ASYLBEK].name), "the couple")
	_check(Voices.voice_of("npcs", "a", "", {"name": "Айгуль"}) == Voices.WOMAN, "a woman has the voice of a woman")
	_check(Voices.voice_of("npcs", "a", "", {"name": "Нурлан"}) == Voices.MAN, "a man has the voice of a man")
	for boss: String in Bosses.ORDER:
		for language: String in ["ru", "en"]:
			_check(Bosses.title(boss, language).get_slice(" ", 0) in Bosses.BOSSES[boss]["omen_" + language], "%s is announced by the same name" % boss)

func check_new_world() -> void:
	var sim := _world("new")
	_check(sim.data.captives.size() > 0, "somebody is held captive")
	for captive: Dictionary in sim.data.captives.values():
		_check(captive.name in Names.CAPTIVES, "the captive is %s" % captive.name)
	_remove(sim)

func check_older_world() -> void:
	var sim := _world("old")
	var captive: String = sim.data.captives.keys()[0]
	sim.data.captives[captive].name = "Ивена"
	sim.data.graves = [{"name": "Лавр", "at": 0.0, "x": 3, "y": 3}]
	sim.data.first_raid.lost = [{"name": "Лавр", "at": 0.0, "x": 3, "y": 3}]
	sim.data.chronicle.lost = ["Лавр", "Ерболат"]
	sim.data.refugees = {"n_old": {"name": "Мирослава", "x": 5.0, "y": 5.0, "goal_x": 5.0, "goal_y": 5.0, "from_x": 9.0, "from_y": 9.0}}
	# The player chose this name, so it stays.
	var hero: String = sim.data.players.keys()[0]
	_check(sim.data.players[hero].name == "Савва", "the hero has a former name of a trader")
	sim.save()
	var again := Sim.new()
	_check(again.open(1848, sim.save_path).is_empty(), "open the older world")
	_check(again.data.captives[captive].name == "Айгерим", "the captive has a new name")
	_check(again.data.refugees.n_old.name == "Айгуль", "the refugee has a new name")
	_check(again.data.graves[0].name == "Нурлан" and again.data.first_raid.lost[0].name == "Нурлан", "so does the grave")
	_check(again.data.chronicle.lost == ["Нурлан", "Ерболат"], "and the results of the game: %s" % [again.data.chronicle.lost])
	_check(again.data.players[hero].name == "Савва", "the hero keeps the name")
	_remove(sim)

func _world(title: String) -> RefCounted:
	var sim := Sim.new()
	_check(sim.open(1848, "user://names-%s-%d.json" % [title, Time.get_ticks_usec()]).is_empty(), "open a world")
	sim.login(1, KEY, "Савва")
	for _step in 20:
		sim.advance(0.5)
	return sim

func _remove(sim: RefCounted) -> void:
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(sim.save_path + suffix))
