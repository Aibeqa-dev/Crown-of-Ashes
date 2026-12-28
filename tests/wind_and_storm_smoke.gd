extends SceneTree
## godot --headless --path . -s tests/wind_and_storm_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Wind = preload("res://scripts/wind.gd")
const Storms = preload("res://scripts/storm_system.gd")
const TreeFalls = preload("res://scripts/tree_falls.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Weather = preload("res://scripts/world_weather.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const SEED := 1848
const STEP := 0.05

var sim: Sim
var id: String
var player: Dictionary
var _passed := true

func _initialize() -> void:
	_check_wind()
	_check_rustle()
	sim = Sim.new()
	_check(sim.open(SEED, "user://wind-smoke-%d.json" % Time.get_ticks_usec()).is_empty(), "A fresh world opens")
	id = sim.login(1, "wind-check", "Путник")
	player = sim.data.players[id]
	_check_walking()
	_check_falling_tree()
	_check_fire()
	_check_house()
	_check_thunderstorm()
	_check_saving()
	print("WIND_AND_STORM_OK" if _passed else "WIND_AND_STORM_FAILED")
	quit(0 if _passed else 1)

func _check_wind() -> void:
	var felt := 0
	var jump := 0.0
	var before := Wind.at(0.0, SEED)
	for second in range(1, int(Calendar.YEAR_SECONDS)):
		var wind := Wind.at(second, SEED)
		jump = maxf(jump, wind.distance_to(before))
		before = wind
		var weather := Calendar.weather(second, SEED)
		felt += int(wind.length() > Wind.FELT and weather not in ["storm", "blizzard"])
	_check(jump < 0.3, "The wind changes smoothly, the largest jump is %.2f" % jump)
	_check(felt / Calendar.YEAR_SECONDS < 0.1, "Outside storms the wind hardly ever slows anyone: %.3f" % (felt / Calendar.YEAR_SECONDS))
	var storm := _storm_second(0)
	_check(Wind.strength(storm, SEED) > 0.6, "A thunderstorm brings strong wind")
	_check(is_equal_approx(Wind.pace(Vector2.RIGHT, Vector2(0.3, 0.0)), 1.0), "A light wind slows nobody")
	_check(Wind.pace(Vector2.LEFT, Vector2.RIGHT) < 0.6 and Wind.pace(Vector2.RIGHT, Vector2.RIGHT) > 1.0, "The direction matters")
	_check(is_equal_approx(Wind.pace(Vector2.UP, Vector2.RIGHT), 1.0), "A side wind does not slow")

## The grass keeps an even pace for hours. A pace multiplied by TIME made it shake after some minutes.
func _check_rustle() -> void:
	var weather := Weather.new()
	weather.setup(SEED)
	var delta := 1.0 / 60.0
	var slowest := INF
	var fastest := 0.0
	for start: float in [60.0, 3400.0, _storm_second(0) - 10.0]:
		weather.blow(start, delta)
		for frame in range(1, 1200):
			var before: float = weather._rustle
			weather.blow(start + frame * delta, delta)
			var pace := fposmod(weather._rustle - before, TAU) / delta
			slowest = minf(slowest, pace)
			fastest = maxf(fastest, pace)
	weather.free()
	_check(slowest >= Weather.RUSTLE_PACE - 0.01 and fastest <= Weather.RUSTLE_PACE + Weather.RUSTLE_GALE + 0.01,
		"The grass rustles evenly: %.2f to %.2f rad/s" % [slowest, fastest])
	var shader := FileAccess.get_file_as_string("res://GraphicsOverhaul/Vegetation/overhaul_grass.gdshader")
	_check(shader.contains("wind_rustle") and not shader.contains("sin(TIME"), "The blades follow the added up rustle")

func _check_walking() -> void:
	var start := _open_ground()
	_set_calendar(_storm_second(0) + 6.0)
	var wind := Wind.at(sim.calendar_time(), SEED).normalized()
	var against := _walk(start, -wind)
	var along := _walk(start, wind)
	_set_calendar(20.0)
	var calm := _walk(start, wind)
	_check(against < calm * 0.8 and along > calm, "Walking 0.6 s: against %.2f, calm %.2f, along %.2f" % [against, calm, along])
	# A guest predicts the same walk as the host.
	_set_calendar(_storm_second(0) + 6.0)
	player.x = start.x
	player.y = start.y
	sim.input_for(1, -wind, false, false, 1)
	sim.advance(STEP)
	sim.refresh_spatial()
	var guest := Prediction.new()
	guest.setup(sim.world)
	guest.sent(1, -wind, false, false)
	guest.observe(sim.snapshot(id), player)
	for _step in 8:
		sim.input_for(1, -wind, false, false, 1)
		sim.advance(STEP)
		guest.advance(STEP)
	_check(guest.position.distance_to(sim.position(player)) < 0.06, "The guest is off by %.3f" % guest.position.distance_to(sim.position(player)))

func _check_falling_tree() -> void:
	_set_calendar(20.0)
	var tree := _tree_near(sim.position(player))
	# The hero of the last check would walk on, up to the stump, where a trunk hurts nobody.
	sim.input_for(1, Vector2.ZERO, false, false)
	player.x = tree.x + 1.2
	player.y = tree.y
	player.health = 100.0
	sim.intents[id].grace_until = 0.0
	_check(sim.storms.topple_tree(sim, tree, 0.0), "A tree falls")
	var entry: Dictionary = sim.data.deposits[Sim.cell_key(tree)]
	_check(int(entry.left) == 0 and float(entry.regrow_at) > sim.clock and entry.fall == 0.0, "The fallen tree grows again later")
	_check(sim.data.drops.values().any(func(drop: Dictionary) -> bool: return drop.item == "log" and Sim.position(drop) == Vector2(tree)), "Its logs lie there")
	_advance(0.8)
	_check(player.health > 99.0, "The trunk gives time to step aside")
	_advance(0.6)
	_check(is_equal_approx(snappedf(100.0 - float(player.health), 1.0), TreeFalls.DAMAGE), "The trunk hurts whoever stays: %.1f" % player.health)

func _check_fire() -> void:
	_set_calendar(20.0)
	player.health = 100.0
	var trees := _forest()
	player.x = trees[0].x + 12.0
	player.y = trees[0].y
	_check(sim.storms.ignite(sim, trees[0]), "A tree catches fire")
	_check(sim.resource_left(trees[0], "wood") > 0 and sim.storms.is_burning(trees[0]), "It burns standing")
	var most := 0
	for _index in 400:
		sim.storms.advance(sim, 0.5)
		sim.clock += 0.5
		sim.wind = Vector2(0.8, 0.0)
		most = maxi(most, sim.storms._fires.size())
		# A thunderstorm later in the day may light another fire.
		if sim.storms._fires.is_empty():
			break
	var burnt := 0
	var ahead := 0.0
	for entry: Dictionary in sim.data.deposits.values():
		if entry.has("burnt"):
			burnt += 1
			ahead += float(entry.x) - trees[0].x
	_check(burnt > 1 and burnt <= Storms.MOST_TREES and most <= Storms.MOST_FIRES, "Dry fire took %d trees, %d at once" % [burnt, most])
	_check(ahead > 0.0, "The fire goes down the wind")
	_check(sim.storms._fires.is_empty(), "The fire has ended")

func _check_house() -> void:
	_check(Storms.is_flammable("house") and not Storms.is_flammable("smith") and not Storms.is_flammable("campfire"), "Stone does not burn")
	_set_calendar(20.0)
	var start := _open_ground()
	sim.data.buildings.burning_house = {"type": "house", "x": start.x, "y": start.y, "owner": sim.settlement_owner(id), "progress": 100.0,
		"hp": 120.0, "paid": {}, "stock": {}, "turns": 0, "entry_dx": 0, "entry_dy": 1}
	sim.index_building("burning_house")
	var house: Dictionary = sim.data.buildings.burning_house
	_check(sim.storms.ignite_building(sim, "burning_house"), "A house catches fire")
	for _index in 80:
		sim.storms.advance(sim, 0.5)
		sim.clock += 0.5
	_check(float(house.hp) < 90.0 and float(house.hp) >= 120.0 * Storms.SPARED_HOUSE, "The house is damaged and stands: %.0f" % house.hp)
	_check(not house.has("burning"), "The house has stopped burning")

func _check_thunderstorm() -> void:
	var struck := 0
	var fallen := 0
	for day in range(1, 5):
		sim.data.deposits.clear()
		sim.data.drops.clear()
		sim.storms.setup(sim)
		sim.storms._fires.clear()
		player.health = 100.0
		_set_calendar(day * Calendar.DAY_SECONDS + Calendar.weather_shift(day, SEED) + Calendar.STORM.x)
		var seen := {}
		for _index in 1000:
			sim.wind = Wind.at(sim.calendar_time(), SEED)
			sim.clock += STEP
			sim.storms.advance(sim, STEP)
			for strike: Dictionary in sim.storms.visible_strikes(sim.position(player)):
				seen[strike.id] = true
		struck += seen.size()
		for entry: Dictionary in sim.data.deposits.values():
			fallen += int(entry.has("fall") and not entry.has("burnt"))
	_check(struck >= 5 and struck <= 20, "Lightning in four storms: %d" % struck)
	_check(fallen >= 4 and fallen <= 30, "Trees blown down in four storms: %d" % fallen)

func _check_saving() -> void:
	_set_calendar(20.0)
	var tree := _tree_near(sim.position(player))
	sim.storms.ignite(sim, tree)
	_check(sim.save() == OK, "The world is saved")
	var again := Sim.new()
	_check(again.open(SEED, sim.save_path).is_empty() and again.storms.is_burning(tree), "A loaded world goes on burning")

func _walk(start: Vector2, direction: Vector2) -> float:
	player.x = start.x
	player.y = start.y
	player.stamina = 100.0
	player.health = 100.0
	for _step in 12:
		sim.input_for(1, direction, false, false)
		sim.advance(STEP)
	return start.distance_to(sim.position(player))

func _advance(seconds: float) -> void:
	for _step in roundi(seconds / STEP):
		sim.advance(STEP)

func _set_calendar(second: float) -> void:
	sim.calendar_offset = second - sim.clock

func _storm_second(day: int) -> float:
	return day * Calendar.DAY_SECONDS + Calendar.weather_shift(day, SEED) + Calendar.STORM.x + 10.0

func _open_ground() -> Vector2:
	var middle := Vector2i(sim.position(player).round())
	for ring in 30:
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var cell := middle + Vector2i(x, y)
				if _is_bare(cell):
					return Vector2(cell)
	_check(false, "No open ground")
	return Vector2(middle)

func _is_bare(cell: Vector2i) -> bool:
	for y in range(-3, 4):
		for x in range(-3, 4):
			var spot := cell + Vector2i(x, y)
			if not sim.can_move(Vector2(spot)) or sim._obstacle_radius(spot) > 0.0 or sim.footprint.has(spot):
				return false
	return true

func _tree_near(point: Vector2) -> Vector2i:
	for reach in [5, 12, 25]:
		var tree: Vector2i = sim.storms._nearest_tree(sim, Vector2i(point.round()), reach)
		if tree != Vector2i.MAX:
			return tree
	_check(false, "No tree")
	return Vector2i.ZERO

## The tree with the most neighbors around the start.
func _forest() -> Array[Vector2i]:
	var middle := Vector2i(sim.position(player).round())
	var best: Array[Vector2i] = []
	for y in range(-30, 31, 2):
		for x in range(-30, 31, 2):
			var center := middle + Vector2i(x, y)
			var found: Array[Vector2i] = []
			for down in range(-3, 4):
				for right in range(-3, 4):
					var cell := center + Vector2i(right, down)
					if sim.storms._stands(sim, cell):
						found.append(cell)
			if found.size() > best.size():
				best = found
	return best

func _check(condition: bool, message: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
