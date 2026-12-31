extends "res://tests/clan_smoke.gd"
## Elshibek: his camp, his five lines, the fight, the hour on the ground, the talk, the next fight, traps, saves and old worlds.

const Elshibek = preload("res://scripts/elshibek.gd")
const Library = preload("res://scripts/sound_library.gd")
const Voices = preload("res://scripts/world_voices.gd")
const Audio = preload("res://scripts/game_audio.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const LINES := ["greet", "fight", "beaten", "sitting", "again"]

func _run() -> void:
	check_recordings()
	check_places()
	check_fight()
	check_solo()
	check_saves()
	check_old_world()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("ELSHIBEK_OK recordings, camp, greeting, fight, rest, talk, next round, saves and older worlds")
	quit(0)

func fresh(seed_value: int) -> Dictionary:
	var path := "user://elshibek-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	var sim := Sim.new()
	_check(sim.open(seed_value, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Алёна")
	sim.data.first_raid.due_at = 1e9
	sim.intents[id].grace_until = 0.0
	return {"sim": sim, "id": id, "player": sim.data.players[id], "path": path}

func him(sim: RefCounted) -> Dictionary:
	return sim.data.bandits.get(Elshibek.CAMP + "_bandit_1", {})

func put(record: Dictionary, at: Vector2) -> void:
	record.x = at.x
	record.y = at.y

## The lines said since the last look, in order.
func said(sim: RefCounted) -> Array:
	var lines: Array = sim.world_sounds.filter(func(event: Dictionary) -> bool: return event.cue.begins_with("voice/")) \
		.map(func(event: Dictionary) -> String: return event.cue.trim_prefix("voice/elshibek-"))
	sim.world_sounds.clear()
	return lines

func run(sim: RefCounted, seconds: float) -> void:
	for _step in ceili(seconds / 0.1):
		sim.advance(0.1)
	sim.refresh_moving()

func check_recordings() -> void:
	for line: String in LINES:
		var cue := "voice/elshibek-" + line
		_check(Library.has_cue(cue) and Library.cue(cue).get_stream(0).get_length() > 0.4, "the recording is there: " + line)
		_check(cue in Audio.WORLD_CUES, "everybody nearby hears it: " + line)
	_check(Voices.voice_of("bandits", "x", Elshibek.VARIANT) == "elshibek", "he has no voice of the Greycloaks")
	_check(ResourceLoader.exists("res://art/ash/people/elshibek.glb") and not Avatar._body_source(Elshibek.VARIANT).is_empty(), "he has a body")

func check_places() -> void:
	for seed_value: int in [1848, 7, 20251228, 99, 5150, 31]:
		var world := fresh(seed_value)
		var sim: RefCounted = world.sim
		var camp: Dictionary = sim.data.rescue_camps.get(Elshibek.CAMP, {})
		_check(not camp.is_empty() and camp.guards.size() == 1 and not him(sim).is_empty(), "world %d has him" % seed_value)
		if camp.is_empty():
			continue
		var at := Sim.position(camp)
		var way: int = sim.world.find_path(Vector2i(Sim.position(world.player)), Vector2i(Sim.position(him(sim))), {}, 20000).size()
		_check(way > Elshibek.SHORT_WALK, "he can be reached on foot, %d steps" % way)
		for id: String in sim.data.rescue_camps:
			if id != Elshibek.CAMP:
				_check(Sim.position(sim.data.rescue_camps[id]).distance_to(at) >= sim.rescue.CAMP_SPACING, "he lives apart from " + id)

func check_fight() -> void:
	var world := fresh(1848)
	var sim: RefCounted = world.sim
	var player: Dictionary = world.player
	var camp: Dictionary = sim.data.rescue_camps[Elshibek.CAMP]
	var enemy := him(sim)
	var id := Elshibek.CAMP + "_bandit_1"
	var spot := Sim.position(enemy)
	run(sim, 1.0)
	_check(said(sim).is_empty(), "far away he is silent")
	var out := Vector2.ZERO
	for angle in 32:
		var there := spot + Vector2.from_angle(TAU * angle / 32.0) * 8.0
		if sim.can_move(there) and not sim.is_obstacle(Vector2i(there.round())) and there.distance_to(Sim.position(camp)) > 7.0:
			out = there
	put(player, out)
	run(sim, 1.5)
	_check(said(sim) == ["greet"] and enemy.state == "waiting", "he speaks to whoever walks up, once")
	put(player, spot + Vector2(0.0, 1.0) if sim.can_move(spot + Vector2(0.0, 1.0)) and not sim.is_obstacle(Vector2i(spot + Vector2(0.0, 1.0))) else spot + Vector2(1.0, 0.0))
	player.health = 100.0
	run(sim, 3.5)
	_check(said(sim).has("fight") and float(player.health) < 100.0, "he fights and shouts")
	_check(sim.snapshot(world.id).bandits.get(id, {}).get("variant") == "elshibek" and sim.snapshot(world.id).camps[Elshibek.CAMP].loner, "the snapshot shows him and his camp")
	put(player, Sim.position(camp) + Vector2(0, 1))
	_check(act(sim, "open_chest", [Elshibek.CAMP]) == "captive_guarded", "his chest is shut")
	_check(act(sim, "talk", [id]) == "elshibek_up", "nobody chats in a fight")
	said(sim)
	# The last blow.
	put(player, Sim.position(enemy))
	enemy.health = 1.0
	var experience := int(player.xp)
	var drops: int = sim.data.drops.size()
	_check(sim._hit_bandit(player, id, 5.0, Sim.position(player), true) == "elshibek_beaten", "he is beaten")
	_check(said(sim) == ["beaten"] and enemy.state == "sit" and enemy.health == 0.0, "he sits down and says so")
	_check(int(player.xp) > experience and sim.data.drops.size() > drops, "the hero gets experience and loot")
	sim.refresh_moving()
	_check(sim.snapshot(world.id).bandits.get(id, {}).get("state") == "sit" and sim.snapshot(world.id).camps[Elshibek.CAMP].remaining == 0, "everybody sees him sit")
	_check(sim.rescue.hit(id, 50.0, Sim.position(enemy), true) == "miss" and sim._bow_actor(id).is_empty(), "nobody hits a man on the ground")
	player.health = 100.0
	run(sim, 3.0)
	_check(enemy.state == "sit" and float(player.health) >= 100.0 and said(sim).is_empty(), "he rests in peace")
	_check(act(sim, "talk", [id]) == "elshibek_talks" and said(sim) == ["sitting"], "he answers a click")
	put(player, Sim.position(enemy) + Vector2(4.0, 0.0))
	_check(act(sim, "talk", [id]) == "too_far" and said(sim).is_empty(), "but not from afar")
	put(player, Sim.position(camp) + Vector2(0, 1))
	_check(act(sim, "open_chest", [Elshibek.CAMP]) == "chest_opened", "his chest is free")
	said(sim)
	# One hour of the game.
	var left: float = float(enemy.rise_at) - sim.calendar_time()
	_check(left > 0.0 and left < Elshibek.HOUR and is_equal_approx(Elshibek.HOUR, 20.0), "he rests for an hour")
	put(player, Sim.position(enemy))
	run(sim, left - 0.3)
	_check(enemy.state == "sit", "not before the hour is over")
	run(sim, 0.6)
	_check(enemy.state == "rise" and said(sim) == ["again"] and enemy.health == enemy.max_health, "he gets up as good as new and says so")
	player.health = 100.0
	run(sim, 1.0)
	_check(float(player.health) >= 100.0, "he does not strike while he gets up")
	run(sim, 4.0)
	_check(camp.guards == [id] and float(player.health) < 100.0, "and fights again")
	# The second victory of the day brings no second loot, and the chest stays empty until the next day.
	enemy.health = 1.0
	drops = sim.data.drops.size()
	sim.rescue.hit(id, 5.0, Sim.position(enemy), true)
	_check(enemy.state == "sit" and sim.data.drops.size() == drops and camp.chest.opened, "loot comes once a day")
	put(player, Vector2(sim.world.find_spawn(0)))
	sim.clock += Calendar.DAY_SECONDS
	run(sim, 3.0)
	_check(sim.data.rescue_camps.has(Elshibek.CAMP) and enemy.state == "waiting" and not camp.chest.opened, "a day later the camp stands and the chest is full")
	# A wounded man recovers when everybody has gone.
	enemy.health = 40.0
	run(sim, 0.5)
	_check(enemy.health == enemy.max_health, "he recovers alone")

## A hero with a good sword can beat him, and one without armour has to be careful.
func check_solo() -> void:
	var world := fresh(7)
	var sim: RefCounted = world.sim
	var enemy := him(sim)
	var player: Dictionary = world.player
	put(player, Sim.position(enemy))
	player.health = 100000.0
	var spent := 0.0
	var before := float(player.health)
	while enemy.state != "sit" and spent < 90.0:
		put(player, Sim.position(enemy))
		player.health = maxf(player.health, 1000.0)
		sim._hit_bandit(player, Elshibek.CAMP + "_bandit_1", sim.Items.melee_damage("iron_sword"), Sim.position(player), true)
		run(sim, 0.7)
		spent += 0.7
	print("solo: %.1f s" % spent)
	_check(spent > 5.0 and spent < 40.0 and before > 0.0, "the fight lasts, %.1f s" % spent)

func check_saves() -> void:
	var world := fresh(99)
	var sim: RefCounted = world.sim
	var enemy := him(sim)
	sim.rescue.hit(Elshibek.CAMP + "_bandit_1", 1000.0, Sim.position(enemy), true)
	run(sim, 5.0)
	_check(sim.save() == OK, "save while he sits")
	var again := Sim.new()
	_check(again.open(0, world.path).is_empty(), "load")
	again.login(1, KEY, "Алёна")
	again.data.first_raid.due_at = 1e9
	run(again, 1.0)
	_check(him(again).state == "sit" and again.data.rescue_camps[Elshibek.CAMP].guards.is_empty(), "he still sits after a load")
	run(again, 18.0)
	_check(him(again).state == "waiting" and again.data.rescue_camps[Elshibek.CAMP].guards.size() == 1, "and gets up in time")
	_check(again.data.bandits.values().filter(func(record: Dictionary) -> bool: return record.variant == "elshibek").size() == 1, "there is only one of him")

func check_old_world() -> void:
	var world := fresh(5150)
	var sim: RefCounted = world.sim
	sim.data.bandits.erase(Elshibek.CAMP + "_bandit_1")
	sim.data.rescue_camps.erase(Elshibek.CAMP)
	var camps: Array = sim.data.rescue_camps.keys()
	_check(sim.save() == OK, "save a world without him")
	var again := Sim.new()
	_check(again.open(0, world.path).is_empty(), "open the older world")
	again.login(1, KEY, "Алёна")
	_check(again.data.rescue_camps.has(Elshibek.CAMP) and not him(again).is_empty(), "he comes to an older world")
	_check(camps.all(func(id: String) -> bool: return again.data.rescue_camps.has(id)), "all other camps stay")
