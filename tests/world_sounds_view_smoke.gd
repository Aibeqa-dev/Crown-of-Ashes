extends "res://tests/world_physics_smoke.gd"
## What is heard in the world: steps, blows, deaths, gates, water and voices, and that every cue has a recording.

const Library = preload("res://scripts/sound_library.gd")
const Voices = preload("res://scripts/world_voices.gd")
const HeroLines = preload("res://scripts/hero_lines.gd")
const Mixer = preload("res://scripts/game_audio.gd")
const Weather = preload("res://scripts/world_weather.gd")
const SURFACES := ["grass", "dirt", "stone", "snow", "mud", "water", "ice"]

var log: Array[String] = []

func _run() -> void:
	_check_recordings()
	await _open()
	_listen()
	_check_blows()
	_check_shield()
	_check_deaths()
	await _open()
	_listen()
	_check_steps()
	_check_gate()
	_check_animals()
	await _open()
	_listen()
	_check_voices()
	_check_english()
	_check_every_cue()
	if not _failed:
		print("WORLD_SOUNDS_VIEW_OK recordings, blows, shield, deaths, steps, gate, animals and voices")
	Library.clear()
	quit(int(_failed))

func _listen() -> void:
	log.clear()
	view.sounds.heard.connect(func(cue: String, _place: Vector2) -> void: log.append(cue))
	view.sounds._focus = Vector2.ZERO

func _heard(cue: String) -> bool:
	return log.any(func(entry: String) -> bool: return entry.match(cue))

func _wait(seconds: float) -> void:
	for _index in ceili(seconds / 0.05):
		view.sounds.advance(0.05, Vector2.ZERO, 0.0)

func _check_recordings() -> void:
	for cue: String in Mixer.CUES + Mixer.WORLD_CUES:
		_check(Library.cue(cue) != null, "a recording of " + cue)
	for surface: String in SURFACES:
		_check(Library.cue("step-" + surface).streams_count >= 4, "enough different steps on " + surface)
	for loop in ["rain", "storm-rain", "wind", "blizzard", "birds", "crickets", "fire", "wildfire", "stream", "cart"]:
		var stream := Library.loop(loop) as AudioStreamOggVorbis
		_check(stream != null and stream.loop, loop + " goes on without an end")
	for voice: String in Voices.RAIDERS:
		for kind in ["charge", "fight", "roar", "hurt", "death"]:
			_check(Library.has_cue("voice/%s-%s" % [voice, kind]), "%s: %s" % [voice, kind])
	for voice: String in Voices.BOSSES.values():
		for kind in ["arrive", "move", "roar", "hurt", "death"]:
			_check(Library.has_cue("voice/%s-%s" % [voice, kind]), "%s: %s" % [voice, kind])
	for voice: String in [Voices.MAN, Voices.WOMAN]:
		for kind in ["alarm", "fire", "greet", "work", "hurt", "death"]:
			_check(Library.has_cue("voice/%s-%s" % [voice, kind]), "%s: %s" % [voice, kind])
	for voice: String in Voices.HEROES:
		_check(Library.has_cue("voice/%s-hurt" % voice) and Library.has_cue("voice/%s-death" % voice), voice)
		for kind: String in HeroLines.TROUBLES:
			_check(Library.has_cue("voice/%s-%s" % [voice, kind]), "%s: %s" % [voice, kind])

func _check_blows() -> void:
	frame.players.hero.swing = true
	_sync()
	_check(_heard("swing") and not _heard("hit"), "a blow into the air only swishes: %s" % [log])
	frame.players.hero.swing = false
	_sync()
	log.clear()
	frame.players.hero.swing = true
	frame.players.hero.facing_x = 1.0
	frame.bandits.thief.health = 40.0
	_sync()
	_check(_heard("hit") and _heard("voice/*-hurt"), "a wounded raider cries out: %s" % [log])
	log.clear()
	_sync()
	_check(log.is_empty(), "the same snapshot sounds once: %s" % [log])
	frame.players.hero.swing = false
	frame.players.hero.held_item = "bow"
	_sync()
	frame.players.hero.swing = true
	frame.bandits.thief.health = 30.0
	_sync()
	_check(_heard("arrow-shot") and not _heard("arrow-hit"), "the string is heard before the arrow lands: %s" % [log])
	_wait(1.0)
	_check(_heard("arrow-hit"), "then the arrow hits")

func _check_shield() -> void:
	log.clear()
	frame.players.hero.block = true
	frame.players.hero.combat_hits = 1
	frame.players.hero.health = 96.0
	_sync()
	_sync()
	frame.players.hero.combat_hits = 2
	_sync()
	_check(_heard("shield-block"), "a blow lands on the shield: %s" % [log])

func _check_deaths() -> void:
	log.clear()
	var id := "thief"
	frame.bandits.erase(id)
	_sync()
	_check(not _heard("voice/*-death"), "a raider who has only left the view does not die")
	frame.bandits.other = {"x": 1.4, "y": 0.0, "health": 60.0, "held_item": "stone_knife"}
	_sync()
	frame.bandits.erase("other")
	frame.drops.a = {"x": 1.4, "y": 0.0, "item": "wood", "qty": 1, "group": "other"}
	frame.drops.b = {"x": 1.4, "y": 0.0, "item": "stone", "qty": 1, "group": "other"}
	_sync()
	_wait(1.0)
	_check(log.count("body-fall") == 1 and _heard("voice/*-death"), "a fallen raider is heard once: %s" % [log])

func _check_steps() -> void:
	var entity: Dictionary = view._entities["players:hero"]
	for _index in 12:
		frame.players.hero.x += 0.4
		_sync()
		for _step in 8:
			view._move_actor(entity, STEP)
			if is_instance_valid(entity.animation):
				entity.animation.advance(STEP)
			view.sounds.advance(STEP, Vector2(frame.players.hero.x, 0.0), 0.0)
	var steps := log.filter(func(cue: String) -> bool: return cue.begins_with("step-"))
	_check(steps.size() >= 2 and steps.size() <= 14, "walking is heard step by step: %s" % [log])
	view.motion.climate = Vector2(0.0, 1.0)
	_check(view.sounds.surface_at(Vector2.ZERO) == "snow", "snow creaks")
	view.motion.climate = Vector2.ZERO
	_check(view.sounds.surface_at(Vector2.ZERO) in ["grass", "dirt"], "the glade is soft")

func _check_gate() -> void:
	log.clear()
	frame.buildings = {"g": {"x": 4.0, "y": 4.0, "type": "wood_fence", "progress": 100.0, "hp": 100.0, "gate_axis": "x", "gate_open": false, "owner": "s"}}
	_sync()
	_check(log.is_empty(), "a gate that comes into view is silent")
	frame.buildings.g.gate_open = true
	_sync()
	_check(_heard("gate-open"), "the gate creaks")
	frame.buildings.g.gate_open = false
	_sync()
	_check(_heard("gate-close"), "the gate closes")
	frame.buildings.erase("g")
	_sync()
	_check(_heard("gate-break"), "a destroyed gate crashes")

func _check_animals() -> void:
	log.clear()
	_wait(25.0)
	_check(_heard("pig"), "a pig grunts from time to time")
	log.clear()
	frame.animals.pig.hp = 20.0
	_sync()
	_check(_heard("pig-squeal"), "a wounded pig squeals")

func _check_voices() -> void:
	frame.npcs = {"n": {"x": 1.0, "y": 1.0, "health": 100.0, "name": "Vera", "owner": "s", "role": "idle", "state": "idle"}}
	_sync()
	log.clear()
	_wait(8.0)
	_check(_heard("voice/elizaveta-greet"), "Vera greets the hero: %s" % [log])
	frame.raid = {"state": "active", "id": "r"}
	_sync()
	_wait(2.0)
	_check(_heard("voice/elizaveta-alarm"), "she raises the alarm")
	frame.bandits.boss = {"x": 5.0, "y": 0.0, "health": 600.0, "variant": "boss_morana", "held_item": "seer_staff"}
	_sync()
	_wait(1.0)
	_check(_heard("voice/morana-arrive"), "the leader names herself: %s" % [log])
	frame.bandits.boss.health = 500.0
	_sync()
	_check(_heard("voice/morana-hurt"), "the leader has her own cry")
	_wait(20.0)
	_check(_heard("voice/*-charge") or _heard("voice/*-fight") or _heard("voice/*-roar"), "raiders shout: %s" % [log])

func _check_english() -> void:
	view._language = "en"
	_sync()
	log.clear()
	frame.bandits.chief = {"x": 5.0, "y": 1.0, "health": 600.0, "variant": "boss_ulf", "held_item": "cleaver"}
	_sync()
	_wait(40.0)
	_check(_heard("voice/ulf-roar"), "in English the leader roars")
	for cue in log:
		if cue.begins_with("voice/"):
			_check(cue.get_slice("-", 1) in ["roar", "hurt", "death"], "no Russian words in English: " + cue)

# Everything the code can ask for by name has at least one take.
func _check_every_cue() -> void:
	for path in ["res://scripts/world_sounds_3d.gd", "res://scripts/world_view_3d.gd"]:
		var found := RegEx.create_from_string("play_at\\(\"([a-z-]*[a-z])\"").search_all(FileAccess.get_file_as_string(path))
		_check(not found.is_empty(), "cues in " + path)
		for match_ in found:
			_check(Library.has_cue(match_.get_string(1)), "a recording of " + match_.get_string(1))

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		printerr("WORLD_SOUNDS_VIEW_FAILED ", label)
