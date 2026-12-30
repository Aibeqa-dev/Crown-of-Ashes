extends "res://tests/world_physics_smoke.gd"
## A hero says that he is tired, wounded, cold, hungry or dirty: when, how often, in whose voice, and what hangs over his head.

const Library = preload("res://scripts/sound_library.gd")
const Lines = preload("res://scripts/hero_lines.gd")
const Sim = preload("res://scripts/simulation.gd")

var log: Array[String] = []

func _run() -> void:
	_check_real_records()
	await _start()
	_check_tired()
	await _start()
	_check_order_and_battle()
	await _start()
	_check_cold()
	await _start()
	_check_friend_and_fall()
	await _start()
	_check_english()
	if not _failed:
		print("HERO_LINES_OK real records, tired, order, battle, cold, friend, fall and English")
	Library.clear()
	quit(int(_failed))

func _start() -> void:
	await _open()
	log.clear()
	view.sounds.heard.connect(func(cue: String, _place: Vector2) -> void:
		if cue.begins_with("voice/"):
			log.append(cue))
	view.sounds._focus = Vector2.ZERO
	for hero: Dictionary in frame.players.values():
		hero.merge({"stamina": 100.0, "satiety": 100.0, "hygiene": 100.0, "warmth": 70.0, "max_health": 100.0}, true)
	frame.bandits.clear()
	_sync()

func _wait(seconds: float) -> void:
	for _index in ceili(seconds / 0.05):
		view.sounds.advance(0.05, Vector2.ZERO, 0.0)
		view._hero_lines.advance(0.05, 19.2)

func _label(id := "hero") -> Label3D:
	return view._hero_lines._heroes[id].get("label")

# The snapshot of a real world must carry every field that the lines are about, for friends too.
func _check_real_records() -> void:
	var sim := Sim.new()
	var path := "user://hero-lines-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "open a world")
	var hero := sim.login(1, "hero-lines-profile-one", "Алёна")
	var friend := sim.login(2, "hero-lines-profile-two", "Ярослав")
	# Warmth and hygiene appear with the first count of the needs.
	for _index in 20:
		sim.advance(0.1)
	sim.refresh_spatial()
	var players: Dictionary = sim.snapshot(hero).players
	for id: String in [hero, friend]:
		for trouble: Dictionary in Lines.TROUBLES.values():
			_check(players.get(id, {}).has(trouble.field), "%s is sent for everybody" % trouble.field)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func _check_tired() -> void:
	_wait(10.0)
	_check(log.is_empty(), "a healthy hero says nothing: %s" % [log])
	frame.players.hero.stamina = 5.0
	_sync()
	_wait(2.0)
	_check(log == ["voice/dmitry-tired"], "he says once that he is tired: %s" % [log])
	_check(_label().visible and _label().text == "Я устал…", "the words hang over his head")
	_check(_label().position.y > view._entities["players:hero"].node.position.y + 1.8, "above the name and the health bar")
	_wait(3.0)
	_check(not _label().visible, "and go away")
	# He runs out of breath again and again, but does not repeat it every time.
	for _index in 4:
		frame.players.hero.stamina = 60.0
		_sync()
		_wait(2.0)
		frame.players.hero.stamina = 5.0
		_sync()
		_wait(2.0)
	_check(log.size() == 1, "no chatter while he runs: %s" % [log])
	_wait(40.0)
	_check(log.size() == 2, "a reminder comes later: %s" % [log])

func _check_order_and_battle() -> void:
	frame.players.hero.merge({"health": 30.0, "satiety": 10.0, "hygiene": 0.0}, true)
	frame.players.hero.appearance = {"gender": 1, "voice": 3}
	frame.raid = {"state": "active", "id": "r"}
	_forget_voice()
	_sync()
	_wait(30.0)
	_check(log.count("voice/ann-wounded") == 1 and not _said("hungry") and not _said("dirty"), "in a raid only the wound matters: %s" % [log])
	frame.raid = {}
	_sync()
	_wait(20.0)
	_check(log.find("voice/ann-hungry") > 0 and log.find("voice/ann-dirty") > log.find("voice/ann-hungry"), "then hunger, then dirt: %s" % [log])
	frame.players.hero.merge({"health": 90.0, "satiety": 90.0, "hygiene": 90.0}, true)
	_sync()
	log.clear()
	_wait(300.0)
	_check(log.is_empty(), "nothing hurts any more: %s" % [log])

# A hero keeps the voice that was heard first, so the actor is made anew.
func _forget_voice() -> void:
	view._entities["players:hero"].erase("voice")

func _said(kind: String) -> bool:
	return log.any(func(cue: String) -> bool: return cue.ends_with("-" + kind))

func _check_cold() -> void:
	for warmth in [29.0, 30.0]:
		frame.players.hero.warmth = warmth
		_sync()
	_wait(5.0)
	_check(log.is_empty(), "whoever does not get colder is silent: %s" % [log])
	frame.players.hero.warmth = 29.5
	_sync()
	_wait(3.0)
	_check(log == ["voice/dmitry-cold"], "he freezes: %s" % [log])
	frame.players.hero.warmth = 31.0
	_sync()
	_wait(200.0)
	_check(log.size() == 1, "at a fire he complains no more: %s" % [log])

func _check_friend_and_fall() -> void:
	frame.players.rival.merge({"satiety": 20.0}, true)
	frame.players.rival.appearance = {"gender": 1, "voice": 4}
	view._entities["players:rival"].erase("voice")
	_sync()
	_wait(3.0)
	_check(log == ["voice/lumi-hungry"] and _label("rival").text == "Я хочу есть…", "a friend is heard too: %s" % [log])
	frame.players.rival.health = 0.0
	frame.players.rival.fallen = {"left": 20.0}
	_sync()
	_check(view._hero_lines.spoken("rival").is_empty() and _label("rival") == null, "a fallen hero falls silent")
	log.clear()
	_wait(20.0)
	_check(log.is_empty(), "and stays silent: %s" % [log])
	frame.players.erase("rival")
	_sync()
	_wait(1.0)
	_check(not view._hero_lines._heroes.has("rival"), "whoever leaves is forgotten")

func _check_english() -> void:
	view.set_language("en")
	frame.players.hero.stamina = 5.0
	_sync()
	_wait(2.0)
	_check(log.is_empty() and _label().text == "I'm tired…", "in English only the words are shown: %s" % [log])

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		printerr("HERO_LINES_FAILED ", label)
