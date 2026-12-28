extends SceneTree
## The bear den: its place in the world, a sleeping bear, a creeping thief, the roar, the paw and the slam, the way home,
## the pelts, the cloak and the next bear a year later.

const Sim = preload("res://scripts/simulation.gd")
const Places = preload("res://scripts/rare_places.gd")
const Bear = preload("res://scripts/den_bear.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Client = preload("res://scripts/client.gd")
const Sounds = preload("res://scripts/sound_library.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "adadadadadadadadadadadadadadadadadadadadadadadad"
const GUEST := "bdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbdbd"
const STEP := 0.1
const NOON := 30.0
const NIGHT := 240.0

var failed := false
var paths := PackedStringArray()
var sim: RefCounted
var id := ""
var hero: Dictionary
var camp: Dictionary
var bear: Dictionary
var den: Vector2

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check_place()
	check_day()
	check_thief()
	check_steps()
	check_fight()
	check_lure()
	check_unreachable()
	check_next_year()
	check_save()
	check_things()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("BEAR_DEN_OK place, day and night, thief, steps, fight, slam, lure, arrows, next year, save, cloak and models")
	quit(1 if failed else 0)

func open_world(when := NOON) -> void:
	var path := "user://den-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	sim = Sim.new()
	check(sim.open(1848, path).is_empty(), "open a world")
	id = sim.login(1, KEY, "Мира")
	hero = sim.data.players[id]
	bind()
	Worlds.clear_glade(sim, Vector2i(den) + Vector2i(0, 6))
	sim.intents[id].erase("grace_until")
	# No wolves around, so that every wound comes from the bear.
	var middle: Vector2i = sim.wildlife._region(Vector2i(den))
	for y in range(-2, 3):
		for x in range(-2, 3):
			sim.data.wildlife_regions["%d,%d" % [middle.x + x, middle.y + y]] = true
	for other: String in sim.data.animals:
		if other != Bear.ID:
			sim.data.animals[other].hp = 0.0
			sim.data.animals[other].respawn_at = INF
	at_time(when)

func bind() -> void:
	camp = sim.data.rescue_camps[Bear.CAMP]
	den = Sim.position(camp)
	bear = sim.data.animals[Bear.ID]

func at_time(when: float) -> void:
	sim.calendar_offset = when - sim.clock

## The world lives on, but the hero does not freeze, starve or bleed to death.
func run(seconds: float, until := Callable()) -> bool:
	for _step in ceili(seconds / STEP):
		sim.advance(STEP)
		if until.is_valid() and until.call():
			return true
	return false

func put(offset: Vector2) -> void:
	hero.x = den.x + offset.x
	hero.y = den.y + offset.y

func crouch(down: bool) -> void:
	sim.intents[id].merge({"crouch": down, "input_until": INF}, true)
	check(sim.is_crouching(id) == down, "the hero crouches: %s" % down)

func take() -> String:
	return sim.rescue.open_chest(hero, Bear.CAMP)

func check_place() -> void:
	open_world()
	check(camp.place == "den" and bear.species == "bear" and Sim.position(bear) == den + Vector2(Bear.BED), "a bear lies beside its furs")
	check(sim.world.terrain(Vector2i(den)) in ["forest", "hill"], "the den is in the woods or on a hill")
	check(not sim.rescue.has_fire(camp) and not sim.rescue.has_nearby_fire(den, 3.0), "a bear has no fire")
	var others: Array = sim.data.animals.values().filter(func(animal: Dictionary) -> bool: return animal.species == "bear")
	check(others.size() == 1, "there is one bear in the world")
	check(not Jobs.hunt_exists("bear_hide", "") and not Jobs.hunt_exists("animal_fat", "bear") and Jobs.hunt_exists("animal_fat", ""), "residents leave the bear alone")

func check_day() -> void:
	open_world()
	put(Vector2(0, 30))
	run(3.0)
	check(bear.state in ["idle", "wander"], "the bear is awake by day: " + bear.state)
	put(Vector2(-1, 1))
	check(take() == "bear_guards", "an awake bear keeps its furs")
	run(0.3)
	check(bear.state == "rise", "it roars before it attacks: " + bear.state)
	var health := float(hero.health)
	check(not run(Bear.RISE_TIME - 0.4, func() -> bool: return float(hero.health) < health - 3.0), "the roar gives time to run")
	for season_day: float in [6.1, 7.2]:
		at_time(Calendar.DAY_SECONDS * season_day)
		check(Bear.is_sleepy(sim, {}), "it sleeps through the winter")

func check_thief() -> void:
	open_world(NIGHT - 12.0)
	put(Vector2(0, 14))
	check(run(20.0, func() -> bool: return bear.state == "sleep"), "it falls asleep at night: " + bear.state)
	put(Vector2(-1, 1))
	crouch(true)
	run(2.0)
	check(bear.state == "sleep", "a creeping hero does not wake it")
	check(take() == "furs_taken", "and takes the furs")
	check(bear.state == "rise", "that wakes the bear")
	var pelts := 0
	for drop: Dictionary in sim.data.drops.values():
		pelts += int(drop.qty) if drop.item == "bear_hide" else 0
	check(pelts == 2, "two pelts for a hero: %d" % pelts)
	check(take() == "chest_empty", "once")
	crouch(false)
	run(2.0)
	check(bear.state in ["hunt", "cast"], "the bear goes for the thief: " + bear.state)
	put(Vector2(0, 40))
	check(run(60.0, func() -> bool: return bear.state == "sleep"), "it goes back to bed when the thief is gone: " + bear.state)
	check(Sim.position(bear).distance_to(den + Vector2(Bear.BED)) < 0.3, "at its old place")

func check_steps() -> void:
	open_world(NIGHT)
	put(Vector2(0, 14))
	run(1.0)
	check(bear.state == "sleep", "asleep")
	put(Vector2(2, 6))
	run(0.5)
	check(bear.state == "sleep", "steps far away do not wake it")
	put(Vector2(2, 3))
	run(0.3)
	check(bear.state == "rise", "steps nearby do")

func check_fight() -> void:
	open_world()
	var guest: String = sim.login(2, GUEST, "Борис")
	var friend: Dictionary = sim.data.players[guest]
	sim.intents[guest].erase("grace_until")
	friend.x = den.x
	friend.y = den.y + 40.0
	put(Vector2(2, 3))
	var paws := 0
	var slams := 0
	var warned := true
	var cast := {}
	for _step in 220:
		var health := float(hero.health)
		if bear.has("cast"):
			cast = bear.cast
		sim.advance(STEP)
		var lost := health - float(hero.health)
		if lost > 25.0:
			slams += 1
			warned = warned and not cast.is_empty() and sim.clock >= float(cast.at) - 0.01
		elif lost > 10.0:
			paws += 1
		hero.health = 100.0
	check(paws >= 4 and slams >= 2, "it strikes and slams: %d and %d" % [paws, slams])
	check(warned, "the slam is shown before it lands")
	# Whoever steps out of the mark is safe.
	check(run(20.0, func() -> bool:
		hero.health = 100.0
		return bear.has("cast")), "another slam")
	var where := Sim.position(bear)
	hero.x = where.x
	hero.y = where.y + 3.4
	hero.health = 100.0
	run(1.15)
	check(float(hero.health) > 95.0, "a hero dodges it: %.0f" % float(hero.health))
	# Two heroes close to the bear get a slam at once.
	for player: Dictionary in [hero, friend]:
		player.x = float(bear.x) + (0.8 if player == hero else -0.8)
		player.y = float(bear.y) + 0.9
	check(run(6.0, func() -> bool:
		hero.health = 100.0
		friend.health = 100.0
		return bear.has("cast")), "a slam for two")
	run(1.3)
	check(float(hero.health) < 80.0 and float(friend.health) < 80.0, "it hits both")
	var before: float = hero.get("xp", 0.0)
	hero.health = 100.0
	hero.x = float(bear.x)
	hero.y = float(bear.y) + 1.2
	var blows := 0
	while float(bear.hp) > 0.0 and blows < 40:
		blows += 1
		sim._hit_animal(hero, Bear.ID, 26.0, Sim.position(hero))
	check(blows == 10, "ten blows of a stone sword: %d" % blows)
	check(float(hero.get("xp", 0.0)) != before or int(hero.get("level", 1)) > 1, "the kill gives experience")
	run(0.2)
	var loot := {}
	for drop: Dictionary in sim.data.drops.values():
		if drop.get("group", "") == Bear.ID:
			loot[drop.item] = int(loot.get(drop.item, 0)) + int(drop.qty)
	check(int(loot.get("bear_hide", 0)) == 2 and int(loot.get("animal_fat", 0)) >= 3, "pelts and fat: %s" % loot)
	put(Vector2(-1, 1))
	check(take() == "furs_taken", "nobody keeps the furs now")
	check(sim.snapshot(id).places[Bear.CAMP].taken, "the map shows an empty den")

func check_lure() -> void:
	open_world()
	var guest: String = sim.login(2, GUEST, "Борис")
	var friend: Dictionary = sim.data.players[guest]
	friend.x = den.x
	friend.y = den.y + 1.0
	bear.x = den.x
	bear.y = den.y + 9.0
	check(sim.rescue.open_chest(friend, Bear.CAMP) == "furs_taken", "a friend takes the furs while the bear is away")
	var pelts := 0
	for drop: Dictionary in sim.data.drops.values():
		pelts += int(drop.qty) if drop.item == "bear_hide" else 0
	check(pelts == 4, "pelts for both heroes: %d" % pelts)

## A bear that cannot get to the archer goes home, and its wounds close faster than arrows open them.
func check_unreachable() -> void:
	open_world()
	put(Vector2(0, 30))
	run(1.0)
	bear.hp = 100.0
	run(8.0)
	check(float(bear.hp) > 200.0, "wounds heal in peace: %.0f" % float(bear.hp))
	put(Vector2(2, 9))
	sim.wildlife.hit(Bear.ID, 16.0, Sim.position(hero))
	run(1.5)
	check(bear.state == "hunt", "an arrow from afar brings the bear: " + bear.state)
	put(Vector2(2, 25))
	run(25.0)
	check(Sim.position(bear).distance_to(den + Vector2(Bear.BED)) <= Bear.STRAY + 1.0, "it does not follow beyond its woods")

func check_next_year() -> void:
	open_world()
	sim.wildlife.hit(Bear.ID, 1000.0, den)
	put(Vector2(-1, 1))
	check(take() == "furs_taken", "take the furs")
	run(1.0)
	sim.clock += Bear.YEAR + 5.0
	run(2.0)
	check(float(sim.data.animals[Bear.ID].hp) <= 0.0, "no bear appears before the eyes of a hero")
	put(Vector2(0, 40))
	run(4.0)
	bind()
	check(float(bear.hp) == float(bear.max_hp) and not camp.chest.opened, "a year later there are a new bear and new furs")
	check(sim.wildlife.nearby(den, 6.0).count(Bear.ID) == 1, "one bear")

func check_save() -> void:
	open_world(NIGHT)
	put(Vector2(0, 14))
	run(1.0)
	check(sim.save() == OK, "save")
	var again := Sim.new()
	check(again.open(0, paths[-1]).is_empty(), "reload")
	again.login(1, KEY, "Мира")
	for _step in 10:
		again.advance(STEP)
	check(again.data.animals[Bear.ID].state == "sleep", "the bear still sleeps after a reload")
	# A world of an older version gets a den.
	again.data.rescue_camps.erase(Bear.CAMP)
	again.data.rare_places.erase("den")
	again.data.animals.erase(Bear.ID)
	check(again.save() == OK, "save an older world")
	var old := Sim.new()
	old.open(0, paths[-1])
	old.login(1, KEY, "Мира")
	check(old.data.rescue_camps.has(Bear.CAMP) and old.data.animals.has(Bear.ID), "an older world gets its bear")

func check_things() -> void:
	check(Gear.ITEMS.bear_cloak.warmth > Gear.ITEMS.wolf_mantle.warmth and Gear.fits("bear_cloak", "shoulders"), "the bear cloak is the warmest")
	check(Pack.RECIPES.bear_cloak.bear_hide == 2 and Pack.recipe_stations("bear_cloak") == ["tailor"], "a tailor makes it from two pelts")
	for code: String in ["bear_guards", "furs_taken"]:
		check(Client.RESULTS.has(code), "words for " + code)
	check(Client.PLACE_HINTS.has("den"), "words for the den")
	for cue: String in ["bear-growl", "bear-roar"]:
		check(Sounds.cue(cue) != null, "a sound for " + cue)
	var models := Models.new()
	var body := models.animal_model("bear")
	var player: AnimationPlayer = body.get_child(body.get_child_count() - 1)
	for clip: String in ["Idle", "Walk", "Run", "Attack", "Slam", "Howl", "Sleep"]:
		check(player.has_animation(clip), "clip " + clip)
	body.free()
	for thing: String in ["bear_den", "fur_heap", "loot_bear_hide", "loot_bear_cloak"]:
		var model := models.instantiate_model(thing)
		check(not model.scene_file_path.is_empty(), "a model of " + thing)
		if thing == "fur_heap":
			check(model.find_child("Furs", true, false) != null, "the furs can be taken off the bed")
		model.free()

func check(passed: bool, label: String) -> void:
	if not passed:
		failed = true
		push_error("BEAR_DEN: " + label)
