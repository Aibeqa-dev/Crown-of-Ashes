extends SceneTree
## Nobody climbs out of the water onto a bridge. Heroes swim below it and enter it from the bank, raiders do too.
## godot --headless --path . --script res://tests/bridge_water_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Sites = preload("res://scripts/river_sites.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const World = preload("res://scripts/world_system.gd")
const KEY := "under-hero-under-hero-under-hero"
const STEP := 0.05

var sim: Sim
var hero: String
var player: Dictionary
var site_id: String
var site: Dictionary
## The river side of a lane in the middle of the deck: water, the lanes of the deck, water.
var lane: Array[Vector2i] = []
var _failed := false
var _path := "user://bridge-water-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_begin()
	for check: Callable in [_check_swim, _check_bank, _check_jump, _check_winter, _check_raiders, _check_mending, _check_save]:
		if not _failed:
			check.call()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path + suffix))
	if not _failed:
		print("BRIDGE_WATER_SMOKE_OK swim below, bank, jump, ice, raiders, mending, save")
	quit(int(_failed))

func _check_swim() -> void:
	for reverse: bool in [false, true]:
		var way := lane.duplicate()
		if reverse:
			way.reverse()
		_stand(way[0])
		var guess := Prediction.new()
		guess.setup(sim.world)
		var covered := 0
		var apart := 0.0
		for step in 400:
			guess.observe(_look(), _look().players[hero])
			guess._walk({"direction": Vector2(way[-1] - way[0]).normalized(), "sprint": false, "block": false, "crouch": false}, STEP)
			_walk(way[-1] - way[0])
			var cell := Vector2i(Sim.position(player).round())
			apart = maxf(apart, guess.position.distance_to(Sim.position(player)))
			if sim.world.is_bridged(cell):
				covered += 1
				_check(_look().players[hero].swimming, "the hero gets onto the deck from the water at %s" % cell)
			if cell == way[-1]:
				break
		_check(covered > 0 and Vector2i(Sim.position(player).round()) == way[-1], "he swims out on the other side: %s, wanted %s" % [Sim.position(player), way[-1]])
		_check(sim.afloat(Sim.position(player)) and not player.has("below_deck"), "and is in open water again")
		_check(apart < 0.02, "a guest foresees the same way: %.3f" % apart)

func _check_bank() -> void:
	_stand(lane[0])
	var middle: Vector2i = lane[lane.size() / 2]
	_go(middle)
	_check(player.get("below_deck", false), "he is below the deck")
	_go(site.near)
	_check(Vector2i(Sim.position(player).round()) == site.near and not sim.is_wet(player), "he gets ashore from below the bridge")
	_go(site.far)
	_check(Vector2i(Sim.position(player).round()) == site.far and not _was_wet, "and crosses the bridge with dry feet")

func _check_jump() -> void:
	_stand(site.near)
	_go(lane[lane.size() / 2])
	_check(not sim.is_wet(player), "he stands on the deck")
	_go(lane[0])
	_check(sim.is_swimming(player), "he can still jump off")

func _check_winter() -> void:
	sim.ice.firm = true
	_check(not sim.ice.is_solid(lane[1]) and sim.ice.is_solid(lane[0]), "there is ice beside the bridge")
	var steps: Array[Vector2i] = sim.world.find_path(lane[0], lane[-1], {}, 4000, Vector2i.ZERO, 0, sim.ice)
	steps.push_front(lane[0])
	for index in steps.size() - 1:
		_check(not sim.world.is_deck_edge(steps[index], steps[index + 1]), "a way over the ice goes up the side of the bridge: %s" % [steps])
	player.below_deck = true
	_put(lane[1])
	_check(not sim.is_wet(player) and not sim.is_swimming(player), "below the bridge there is ice as well")
	sim.ice.firm = false
	_check(sim.is_swimming(player), "until the thaw")

func _check_raiders() -> void:
	_stand(site.near - site.along * 6)
	sim.data.bandits["raider"] = {"x": float(lane[0].x), "y": float(lane[0].y), "health": 1000.0, "max_health": 1000.0, "variant": "raider", "raid_id": "none", "facing": "down", "attack_at": INF, "state": "hold"}
	var before := lane[0]
	for step in 1200:
		sim.clock += STEP
		sim._advance_sunk(STEP)
		var cell := Vector2i(Sim.position(sim.data.bandits.raider).round())
		_check(not sim.world.is_deck_edge(before, cell), "a raider climbs onto the bridge at %s" % cell)
		before = cell
		if not sim.in_water(Vector2(cell)):
			break
	_check(not sim.in_water(Vector2(before)), "he reaches the bank")
	sim.data.bandits.clear()

func _check_mending() -> void:
	var middle: Vector2i = lane[lane.size() / 2]
	sim.data.river_works[site_id].broken = true
	sim.river._lay(sim)
	_stand(middle)
	sim.data.bandits["raider"] = {"x": float(middle.x), "y": float(middle.y), "health": 100.0, "max_health": 100.0, "variant": "raider", "raid_id": "none", "facing": "down", "attack_at": INF, "state": "hold"}
	sim.data.river_works[site_id].broken = false
	sim.river._lay(sim)
	_check(sim.is_swimming(player) and player.get("below_deck", false), "a mended bridge does not lift the swimmer")
	_check(not sim.world.is_bridged(Vector2i(Sim.position(sim.data.bandits.raider).round())), "nor a raider")
	sim.data.bandits.clear()

func _check_save() -> void:
	_check(sim.save() == OK, "save below the bridge")
	var again := Sim.new()
	_check(again.open(1848, _path).is_empty() and again.data.players[hero].get("below_deck", false), "he is still there in the saved world")
	again.login(1, KEY, "Мирон")
	_check(again.is_swimming(again.data.players[hero]), "and swims")

func _begin() -> void:
	sim = Sim.new()
	_check(sim.open(1848, _path).is_empty(), "open the world")
	hero = sim.login(1, KEY, "Мирон")
	player = sim.data.players[hero]
	for group: String in ["bandits", "rescue_camps", "captives", "animals"]:
		sim.data[group].clear()
	for id: String in sim.river.plan:
		var found: Dictionary = sim.river.plan[id]
		if found.kind != Sites.BRIDGE or sim.is_obstacle(found.near) or sim.is_obstacle(found.far):
			continue
		var across := Vector2i(absi(found.along.y), absi(found.along.x))
		for step in range(1, found.length + 1):
			var row: Array[Vector2i] = []
			for side in range(-2, 3):
				row.append(found.near + found.along * step + across * side)
			if [0, 4].all(func(index: int) -> bool: return sim.world.is_swimmable(row[index])) \
					and row.slice(1, 4).all(func(cell: Vector2i) -> bool: return sim.world.is_bridged(cell)):
				site_id = id
				site = found
				lane = row
				return
	_check(false, "there is a bridge with open water on both sides")

var _was_wet := false

## Straight there, along the river first when he is below the deck.
func _go(goal: Vector2i) -> void:
	_was_wet = false
	for step in 600:
		var left := Vector2(goal) - Sim.position(player)
		if left.length() < 0.15:
			break
		_walk(left)
		_was_wet = _was_wet or sim.is_wet(player)
	sim.input_for(1, Vector2.ZERO, false, false)

func _walk(direction: Vector2) -> void:
	player.health = 100.0
	sim.input_for(1, Vector2(direction).normalized(), false, false)
	sim.advance(STEP)

func _stand(cell: Vector2i) -> void:
	player.erase("below_deck")
	_put(cell)

func _put(cell: Vector2i) -> void:
	player.x = float(cell.x)
	player.y = float(cell.y)

func _look() -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(hero)

func _check(value: bool, what: String) -> void:
	if not value and not _failed:
		_failed = true
		printerr("BRIDGE_WATER_SMOKE_FAILED ", what)
