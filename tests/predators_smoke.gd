extends SceneTree
## Wolves and deer: arrival in older worlds, a frightened deer, a hunting pack, its bites, wounds, limits and the way home.

const Sim = preload("res://scripts/simulation.gd")
const Wildlife = preload("res://scripts/wildlife_system.gd")
const Catalog = preload("res://scripts/wildlife_catalog.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "efefefefefefefefefefefefefefefefefefefefefefefef"
const STEP := 0.1

var failed := false
var sim := Sim.new()
var player: Dictionary
var hero := ""
var field: Vector2i

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check_old_world()
	check(sim.open(1848, "user://predators-%d.json" % Time.get_ticks_usec()).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	player = sim.data.players[hero]
	field = Vector2i(Sim.position(player).round())
	Worlds.clear_glade(sim, field)
	check_deer()
	check_deer_pace()
	check_hunt()
	check_leash()
	check_wounds()
	check_refuge()
	check_models()
	if not failed:
		print("PREDATORS_SMOKE_OK older worlds, wary deer, pack hunt, bites, block, leash, wounds, refuge and models")
	quit(1 if failed else 0)

## A world saved before the new species keeps its animals, and the newcomers settle in regions already visited.
func check_old_world() -> void:
	var path := "user://predators-old-%d.json" % Time.get_ticks_usec()
	var old := Sim.new()
	old.open(742190, path)
	old.login(1, KEY, "Мира")
	run(old, 3.0)
	for id: String in old.data.animals.keys():
		if old.data.animals[id].species in ["wolf", "deer"]:
			old.data.animals.erase(id)
	old.data.erase("wildlife_species")
	var before: Array = old.data.animals.keys()
	check(old.save() == OK, "save an older world")
	var loaded := Sim.new()
	check(loaded.open(742190, path).is_empty(), "load an older world")
	loaded.login(1, KEY, "Мира")
	run(loaded, 6.0)
	var species := {}
	for id: String in loaded.data.animals:
		species[loaded.data.animals[id].species] = true
		if loaded.data.animals[id].species in Catalog.FIRST_SPECIES:
			check(id in before, "no extra pigs and chickens: " + id)
	check(species.has("wolf") and species.has("deer") and before.all(func(id: String) -> bool: return loaded.data.animals.has(id)), "newcomers join the old animals")
	check(loaded.data.wildlife_regions.values().all(func(done: Variant) -> bool: return bool(done)), "every visited region is settled once")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func check_deer() -> void:
	stage([["deer", Vector2i(8, 0)]])
	var deer: Dictionary = sim.data.animals.test0
	run(sim, 1.0)
	check(deer.state != "flee", "a deer far away stays calm")
	var from := Sim.position(player) + Vector2(3.0, 0.0)
	deer.x = roundf(from.x)
	deer.y = roundf(from.y)
	var before := Sim.position(deer).distance_to(Sim.position(player))
	run(sim, 0.4)
	check(deer.state == "flee", "a deer runs from a hero nearby")
	run(sim, 2.0)
	check(Sim.position(deer).distance_to(Sim.position(player)) > before + 2.0, "the deer gets away")
	check(sim.wildlife.hit("test0", 99.0, Sim.position(player)) == "animal_killed", "kill the deer")
	var loot := loot_of("test0")
	check(int(loot.get("raw_venison", 0)) in [3, 4, 5] and int(loot.get("deer_hide", 0)) == 1, "a deer gives venison and a hide: %s" % loot)

## The animal tick is 0.1 s, or seven 60 Hz steps when the timer crosses 0.1.
## A straight escape should not slow to a walk at either update interval.
func check_deer_pace() -> void:
	for interval: float in [0.1, 7.0 / 60.0]:
		stage([["deer", Vector2i(1, 0)]])
		var deer: Dictionary = sim.data.animals.test0
		deer.state = "flee"
		deer.flee_until = sim.clock + 2.0
		var route: Array[Vector2i] = []
		for x in range(2, 7):
			route.append(field + Vector2i(x, 0))
		sim.wildlife._routes.test0 = route
		var before := Sim.position(deer)
		for tick in 9:
			sim.wildlife._move(sim, "test0", deer, interval)
		var speed := Sim.position(deer).distance_to(before) / (9.0 * interval)
		check(absf(speed - Catalog.SPECIES.deer.flee_speed) < 0.001 and speed > Sim.RUN_SPEED,
			"a deer flees just faster than the hero at both tick rates: %.2f" % speed)

func check_hunt() -> void:
	stage([["wolf", Vector2i(5, 0)], ["wolf", Vector2i(5, 1)], ["wolf", Vector2i(6, 0)]])
	var pack: Array = sim.data.animals.values()
	var bites := 0
	var closest := INF
	var turned := [0.0, 0.0, 0.0]
	var nearest := [INF, INF, INF]
	var farthest := [0.0, 0.0, 0.0]
	var bitten_at := []
	var health := float(player.health)
	for index in 80:
		var before := pack.map(func(wolf: Dictionary) -> Vector2: return Sim.position(wolf))
		sim.advance(STEP)
		for wolf in 3:
			if index < 30:
				continue
			var place: Vector2 = Sim.position(pack[wolf]) - Sim.position(player)
			turned[wolf] += (before[wolf] - Sim.position(player)).angle_to(place)
			nearest[wolf] = minf(nearest[wolf], place.length())
			farthest[wolf] = maxf(farthest[wolf], place.length())
		if float(player.health) < health:
			check(is_equal_approx(health - float(player.health), 6.0), "one wolf bites at a time")
			bites += 1
			bitten_at.append(sim.clock)
			health = float(player.health)
			check(pack.any(func(wolf: Dictionary) -> bool: return float(wolf.get("swing_until", 0.0)) > sim.clock and wolf.has("facing_x")), "a bite is shown")
	check(pack.all(func(wolf: Dictionary) -> bool: return wolf.state == "hunt"), "the whole pack hunts")
	check(bites >= 6 and health > 0.0, "the pack bites, but a hero lasts for eight seconds: %d bites, %.0f health" % [bites, health])
	for first in 3:
		check(Sim.position(pack[first]).distance_to(Sim.position(player)) < 1.8, "wolves stay around the hero")
		check(nearest[first] < 1.2 and farthest[first] > 1.45, "a wolf leaps back and lunges again: %.2f to %.2f" % [nearest[first], farthest[first]])
		check(absf(turned[first]) < 1.2, "wolves do not run in a ring: %.2f" % turned[first])
		for second in range(first + 1, 3):
			closest = minf(closest, Sim.position(pack[first]).distance_to(Sim.position(pack[second])))
	check(range(1, bitten_at.size()).all(func(index: int) -> bool: return bitten_at[index] - bitten_at[index - 1] > 0.25), "wolves take turns")
	check(closest > 0.35, "wolves do not stand inside each other: %.2f" % closest)
	sim.refresh_spatial()
	check(sim.snapshot(hero).animals.test0.state == "hunt", "guests see the hunt")

func check_leash() -> void:
	stage([["wolf", Vector2i(3, 0)]])
	var wolf: Dictionary = sim.data.animals.test0
	run(sim, 1.5)
	check(wolf.state == "hunt", "a wolf notices the hero")
	var home := Vector2(wolf.home_x, wolf.home_y)
	wolf.x = float(field.x)
	wolf.y = float(field.y)
	player.x = home.x - 20.0
	run(sim, 0.5)
	check(wolf.state != "hunt", "nobody is followed past the leash")
	# Away from the camps, or the hero is slain there and wakes up beside the den.
	player.x = home.x - 40.0
	player.y = home.y - 60.0
	run(sim, 40.0)
	check(Sim.position(wolf).distance_to(home) <= 14.0 and wolf.state != "hunt", "the wolf wanders near its den again")

func check_wounds() -> void:
	stage([["wolf", Vector2i(10, 0)], ["wolf", Vector2i(10, 1)]])
	run(sim, 0.5)
	var wolf: Dictionary = sim.data.animals.test0
	check(wolf.state != "hunt", "a pack ten cells away does not see the hero")
	check(sim.wildlife.hit("test0", 16.0, Sim.position(player)) == "animal_hit", "an arrow wounds a wolf")
	run(sim, 0.5)
	check(wolf.state == "hunt" and sim.data.animals.test1.state == "hunt", "the whole pack answers")
	sim.wildlife.hit("test0", 20.0, Sim.position(player))
	run(sim, 0.3)
	check(wolf.state == "flee" and not wolf.has("facing_x"), "a badly wounded wolf runs away")
	check(sim.wildlife.hit("test0", 99.0, Sim.position(player)) == "animal_killed", "kill the wolf")
	var loot := loot_of("test0")
	check(int(loot.get("wolf_hide", 0)) == 1 and not loot.has("raw_venison"), "a wolf gives a pelt: %s" % loot)
	sim.wildlife.hit("test1", 5.0, Sim.position(player))
	run(sim, 0.2)
	sim.data.animals.test0.respawn_at = sim.clock
	run(sim, 1.0)
	var back: Dictionary = sim.data.animals.test0
	check(not Wildlife.visible(back) or Vector2(back.home_x, back.home_y).distance_to(Sim.position(player)) >= 16.0, "a wolf does not return beside a hero")

func check_refuge() -> void:
	stage([["wolf", Vector2i(5, 0)]])
	Worlds.build(sim, sim.settlement_owner(hero), "settlement_center", field)
	run(sim, 3.0)
	check(sim.data.animals.test0.state != "hunt" and is_equal_approx(player.health, 100.0), "wolves keep away from the heart of a settlement")

func check_models() -> void:
	var models := Models.new()
	for kind: String in Catalog.SPECIES:
		var model := models.animal_model(kind)
		var animation: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
		for clip in ["Idle", "Walk", "Run"] + (["Attack"] if kind == "wolf" else []):
			check(animation.has_animation(clip), "%s has %s" % [kind, clip])
		root.add_child(model)
		check_upright(kind, model, animation)
		check(model.find_children("*", "MeshInstance3D", true, false).all(func(part: MeshInstance3D) -> bool: return part.mesh != null), kind + " has every part")
		check(Models.ANIMAL_EXTENT.has(kind) and Models.ANIMAL_SCALE.has(kind), kind + " has a size")
		model.free()

## No clip and no change between two clips turns an animal over.
func check_upright(kind: String, model: Node3D, animation: AnimationPlayer) -> void:
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var body: Node3D = model.get_node("Body")
	for from in animation.get_animation_list():
		for to in animation.get_animation_list():
			animation.play(from)
			animation.advance(animation.current_animation_length * 0.97)
			animation.play(to, 0.12)
			var least := 1.0
			for _frame in ceili(animation.current_animation_length * 30.0) + 10:
				animation.advance(1.0 / 30.0)
				least = minf(least, body.basis.y.normalized().y)
			# A bear rears up to strike.
			check(least > (0.4 if kind == "bear" and to in ["Attack", "Slam"] else 0.95), "%s stays upright from %s to %s: %.2f" % [kind, from, to, least])

## Clears the field and puts the given animals there, counted from the hero.
func stage(animals: Array) -> void:
	sim.data.animals.clear()
	sim.data.drops.clear()
	for id: String in ["test0", "test1", "test2"]:
		for region: Vector2i in sim.wildlife._region_members:
			sim.wildlife._region_members[region].erase(id)
	sim.wildlife._region_members.clear()
	sim.wildlife._routes.clear()
	sim.wildlife._hunts.clear()
	sim.wildlife._angry.clear()
	player.x = float(field.x)
	player.y = float(field.y)
	player.health = 100.0
	sim.intents[hero].grace_until = 0.0
	for index in animals.size():
		var cell: Vector2i = field + animals[index][1]
		var id := "test%d" % index
		sim.data.animals[id] = sim.wildlife._new_animal(sim, animals[index][0], cell, 0)
		sim.wildlife._index(id, cell)
	for y in range(-4, 5):
		for x in range(-4, 5):
			sim.data.wildlife_regions["%d,%d" % [x, y]] = true

func loot_of(id: String) -> Dictionary:
	var loot := {}
	for drop: Dictionary in sim.data.drops.values():
		if drop.get("group") == id:
			loot[drop.item] = int(drop.qty)
	return loot

func run(world: RefCounted, seconds: float) -> void:
	for _index in roundi(seconds / STEP):
		world.advance(STEP)

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("PREDATORS_SMOKE_FAILED ", message)
