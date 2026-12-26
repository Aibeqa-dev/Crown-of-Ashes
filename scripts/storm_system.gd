extends RefCounted
## What strong wind and lightning do to the world: trees fall, lightning strikes and fire spreads.
## Only the server runs it. Burning and fallen trees are kept in the deposits, so they are saved and sent with them.

const Wind = preload("res://scripts/wind.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

const TICK := 0.5
## Storms act around the players, where somebody can see it.
const NEAR := 4.0
const FAR := 19.0
const VISIBLE := 45.0

const TOPPLING_WIND := 0.75
const TOPPLE_SECONDS := 6.0
const TOPPLE_CHANCE := 0.5
const TRUNK_LENGTH := 2.2
const TRUNK_WIDTH := 0.6
## The trunk needs this long to reach the ground, as in tree_remains_3d.gd. Whoever sees it can step aside.
const FALL_SECONDS := 1.15
const TRUNK_DAMAGE := 22.0
const TRUNK_WRECK := 0.12

const STRIKE_CHANCE := 0.7
const STRIKE_REACH := 4
const STRIKE_RADIUS := 1.7
const STRIKE_DAMAGE := 30.0
const STRIKE_KEPT := 3.0
const SPLIT_CHANCE := 0.25

const BURN_SECONDS := Vector2(26.0, 42.0)
const FIRE_REACH := 3
## The chance per second that a neighbor two cells down the wind catches fire in dry weather.
const SPREAD := 0.028
const SPREAD_AFTER := 5.0
const RAIN_SPREAD := 0.35
## The chance per second that rain or snow puts a fire out.
const QUENCH := 0.03
const MOST_FIRES := 24
## A wildfire dies after this many trees, so that no storm can clear a whole forest.
const MOST_TREES := 36
const FLAME_RADIUS := 1.1
const FLAME_DAMAGE := 5.0
const HOUSE_REACH := 1.8
const HOUSE_SPREAD := 0.02
const HOUSE_SECONDS := 24.0
const HOUSE_WRECK := 0.03
const HOUSE_REST := 240.0
## Storm and fire never destroy a building or kill a resident. They leave damage to repair.
const SPARED_HOUSE := 0.25
const SPARED_HEALTH := 25.0

const WOODEN := ["log", "wood", "plank", "firewood", "reed"]
const MINERAL := ["stone", "clay"]

## Recent lightning: number, place and time.
var strikes: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()
var _fires: Dictionary[Vector2i, bool] = {}
var _houses: Dictionary[String, bool] = {}
var _falling: Array[Dictionary] = []
var _burnt_trees := 0
var _elapsed := 0.0
var _topple_in := TOPPLE_SECONDS
var _last_flash := -1
var _serial := 0

func setup(sim: RefCounted) -> void:
	_rng.seed = hash([sim.weather_seed(), sim.clock, "storm"])
	for entry: Dictionary in sim.data.deposits.values():
		if entry.has("burning"):
			_fires[Vector2i(sim.position(entry))] = true
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].has("burning"):
			_houses[id] = true

func is_burning(cell: Vector2i) -> bool:
	return _fires.has(cell)

func advance(sim: RefCounted, delta: float) -> void:
	_land_trunks(sim)
	_elapsed += delta
	if _elapsed < TICK:
		return
	var step := _elapsed
	_elapsed = 0.0
	strikes = strikes.filter(func(strike: Dictionary) -> bool: return sim.clock - float(strike.at) < STRIKE_KEPT)
	var weather := Calendar.weather(sim.calendar_time(), sim.weather_seed())
	if weather == "storm":
		_thunder(sim)
	_topple(sim, step)
	if not _fires.is_empty() or not _houses.is_empty():
		_burn(sim, step, weather != "clear")
	else:
		_burnt_trees = 0

## Lightning that a player can see from this place.
func visible_strikes(point: Vector2) -> Array[Dictionary]:
	return strikes.filter(func(strike: Dictionary) -> bool: return point.distance_to(strike.position) <= VISIBLE)

func _thunder(sim: RefCounted) -> void:
	var flash := Wind.flash(sim.calendar_time(), sim.weather_seed())
	var serial := int(flash.x)
	if serial == _last_flash or flash.y < 0.0:
		return
	_last_flash = serial
	if flash.y > 1.0 or _rng.randf() > STRIKE_CHANCE:
		return
	var spot := _spot(sim)
	if spot != Vector2.INF:
		strike(sim, spot)

## The bolt picks the nearest tree, the highest thing around, and hits the ground only where no tree stands.
func strike(sim: RefCounted, spot: Vector2) -> void:
	var tree := _nearest_tree(sim, Vector2i(spot.round()), STRIKE_REACH)
	var at := spot if tree == Vector2i.MAX else Vector2(tree)
	_serial += 1
	strikes.append({"id": _serial, "position": at, "at": sim.clock})
	_harm_people(sim, func(point: Vector2) -> bool: return point.distance_to(at) <= STRIKE_RADIUS, STRIKE_DAMAGE)
	if tree == Vector2i.MAX:
		return
	if _rng.randf() < SPLIT_CHANCE:
		topple_tree(sim, tree, _rng.randf() * TAU)
	else:
		ignite(sim, tree)

func _topple(sim: RefCounted, step: float) -> void:
	_topple_in -= step
	if _topple_in > 0.0:
		return
	_topple_in = TOPPLE_SECONDS
	if sim.wind.length() < TOPPLING_WIND or _rng.randf() > TOPPLE_CHANCE:
		return
	var spot := _spot(sim)
	if spot == Vector2.INF:
		return
	var tree := _nearest_tree(sim, Vector2i(spot.round()), STRIKE_REACH)
	if tree != Vector2i.MAX:
		topple_tree(sim, tree, sim.wind.angle() + _rng.randf_range(-0.35, 0.35))

## Brings a standing tree down in the given direction. Its logs lie at the stump.
func topple_tree(sim: RefCounted, cell: Vector2i, angle: float) -> bool:
	if not _stands(sim, cell) or not sim.drop_deposit_yield(cell, "log", sim.world.resource_amount(cell, "wood")):
		return false
	_fell(sim, cell, angle, false)
	return true

func ignite(sim: RefCounted, cell: Vector2i) -> bool:
	if _fires.size() >= MOST_FIRES or _burnt_trees >= MOST_TREES or _fires.has(cell) or not _stands(sim, cell):
		return false
	var key: String = sim.cell_key(cell)
	var entry: Dictionary = sim.data.deposits.get(key, {}).duplicate()
	if entry.is_empty() or int(entry.left) == 0:
		entry = {"x": cell.x, "y": cell.y, "kind": "wood", "left": sim.world.resource_amount(cell, "wood"),
			"cycle": sim.resource_cycle(entry)}
	entry.burning = sim.clock
	entry.burns = _rng.randf_range(BURN_SECONDS.x, BURN_SECONDS.y)
	sim.data.deposits[key] = entry
	_fires[cell] = true
	_burnt_trees += 1
	sim.emit_world_sound("fire-burst", Vector2(cell))
	return true

func ignite_building(sim: RefCounted, id: String) -> bool:
	if not can_ignite(sim, id):
		return false
	var building: Dictionary = sim.data.buildings[id]
	building.burning = sim.clock
	_houses[id] = true
	sim.emit_world_sound("fire-burst", sim.position(building))
	return true

static func can_ignite(sim: RefCounted, id: String) -> bool:
	var building: Dictionary = sim.data.buildings.get(id, {})
	return not building.is_empty() and not building.has("burning") and float(building.progress) >= 100.0 \
		and sim.clock >= float(building.get("scorched_until", 0.0)) and is_flammable(building.type)

static func is_flammable(kind: String) -> bool:
	var design: Resource = Economy.BUILDINGS.get(kind)
	if design == null or not design.blocking:
		return false
	var wood := 0
	var stone := 0
	for item: String in design.materials:
		wood += int(design.materials[item]) if item in WOODEN else 0
		stone += int(design.materials[item]) if item in MINERAL else 0
	return wood > stone * 1.2

func _burn(sim: RefCounted, step: float, wet: bool) -> void:
	var share := RAIN_SPREAD if wet else 1.0
	for cell: Vector2i in _fires.keys():
		var entry: Dictionary = sim.data.deposits.get(sim.cell_key(cell), {})
		if not entry.has("burning") or int(entry.left) <= 0 or sim.footprint.has(cell):
			entry.erase("burning")
			entry.erase("burns")
			_fires.erase(cell)
			continue
		var age: float = sim.clock - float(entry.burning)
		if age >= float(entry.get("burns", BURN_SECONDS.x)):
			_fell(sim, cell, sim.wind.angle() + _rng.randf_range(-0.8, 0.8), true)
			continue
		if wet and age > SPREAD_AFTER and _rng.randf() < QUENCH * step:
			entry.erase("burning")
			entry.erase("burns")
			_fires.erase(cell)
			continue
		if age > SPREAD_AFTER:
			spread(sim, Vector2(cell), share * step)
	for id: String in _houses.keys():
		_burn_building(sim, id, step, wet, share)
	_harm_people(sim, func(point: Vector2) -> bool:
		for cell: Vector2i in _fires:
			if point.distance_to(cell) <= FLAME_RADIUS:
				return true
		return false, FLAME_DAMAGE * step)

## Sparks from a fire at this place. `share` is the time in seconds, less of it in the rain.
func spread(sim: RefCounted, from: Vector2, share: float) -> void:
	var middle := Vector2i(from.round())
	var tried := {}
	for y in range(-FIRE_REACH, FIRE_REACH + 1):
		for x in range(-FIRE_REACH, FIRE_REACH + 1):
			var cell := middle + Vector2i(x, y)
			var offset := Vector2(cell) - from
			var distance := offset.length()
			if distance < 0.5 or distance > FIRE_REACH:
				continue
			# Sparks fly far with the wind and hardly ever against it.
			var chance: float = SPREAD * share * 2.0 / distance * maxf(0.1, 0.6 + 1.8 * sim.wind.dot(offset / distance))
			if sim.footprint.has(cell):
				var id: String = sim.footprint[cell]
				if distance <= HOUSE_REACH and not tried.has(id):
					tried[id] = true
					if _rng.randf() < chance:
						ignite_building(sim, id)
			elif _rng.randf() < chance and _stands(sim, cell):
				ignite(sim, cell)

func _burn_building(sim: RefCounted, id: String, step: float, wet: bool, share: float) -> void:
	var building: Dictionary = sim.data.buildings.get(id, {})
	if not building.has("burning"):
		_houses.erase(id)
		return
	var age: float = sim.clock - float(building.burning)
	if age >= HOUSE_SECONDS or (wet and age > SPREAD_AFTER and _rng.randf() < QUENCH * step):
		building.erase("burning")
		building.scorched_until = sim.clock + HOUSE_REST
		_houses.erase(id)
		return
	_scathe(building, HOUSE_WRECK * step)
	if age < SPREAD_AFTER:
		return
	for cell: Vector2i in Placement.building_cells(building):
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other: String = sim.footprint.get(cell + side, "")
			if not other.is_empty() and other != id \
					and _rng.randf() < HOUSE_SPREAD * share * step * maxf(0.1, 0.6 + 1.8 * sim.wind.dot(Vector2(side))):
				ignite_building(sim, other)

func _scathe(building: Dictionary, share: float) -> void:
	var design: Resource = Economy.BUILDINGS.get(building.type)
	if design != null:
		building.hp = minf(float(building.hp), maxf(design.hit_points * SPARED_HOUSE, float(building.hp) - design.hit_points * share))

func _fell(sim: RefCounted, cell: Vector2i, angle: float, burnt: bool) -> void:
	var key: String = sim.cell_key(cell)
	var cycle: int = sim.resource_cycle(sim.data.deposits.get(key, {}))
	var entry := {"x": cell.x, "y": cell.y, "kind": "wood", "left": 0, "cycle": cycle, "felled_at": sim.clock, "fall": angle,
		"regrow_at": sim.clock + Calendar.DAY_SECONDS * sim.world.resource_respawn_days(cell, "wood", cycle)}
	if burnt:
		entry.burnt = true
	sim.data.deposits[key] = entry
	_fires.erase(cell)
	_falling.append({"from": Vector2(cell), "to": Vector2(cell) + Vector2.from_angle(angle) * TRUNK_LENGTH, "at": sim.clock + FALL_SECONDS})
	sim.emit_world_sound("tree-fall", Vector2(cell))

func _land_trunks(sim: RefCounted) -> void:
	while not _falling.is_empty() and sim.clock >= float(_falling[0].at):
		var trunk: Dictionary = _falling.pop_front()
		_harm_people(sim, func(point: Vector2) -> bool:
			return Geometry2D.get_closest_point_to_segment(point, trunk.from, trunk.to).distance_to(point) <= TRUNK_WIDTH, TRUNK_DAMAGE)
		var hit := {}
		for step in range(1, 5):
			var id: String = sim.footprint.get(Vector2i(Vector2(trunk.from).lerp(trunk.to, step / 4.0).round()), "")
			if not id.is_empty() and not hit.has(id):
				hit[id] = true
				if float(sim.data.buildings[id].progress) >= 100.0:
					_scathe(sim.data.buildings[id], TRUNK_WRECK)

func _harm_people(sim: RefCounted, within: Callable, damage: float) -> void:
	for id: String in sim.intents.keys():
		var player: Dictionary = sim.data.players[id]
		if float(player.health) > 0.0 and sim.clock >= float(sim.intents[id].get("grace_until", 0.0)) and within.call(sim.position(player)):
			sim._apply_player_damage(id, player, damage)
	for npc: Dictionary in sim.data.npcs.values():
		var health := float(npc.get("health", 100.0))
		if health > SPARED_HEALTH and npc.get("job_status") != "sheltered" and within.call(sim.position(npc)):
			npc.health = maxf(SPARED_HEALTH, health - damage)
	for id: String in sim.data.bandits.keys():
		var bandit: Dictionary = sim.data.bandits[id]
		var place: Vector2 = sim.position(bandit)
		if float(bandit.health) > 0.0 and within.call(place):
			var system: RefCounted = sim.rescue if bandit.has("camp_id") else sim.raid
			system.hit(id, damage, place, true)

func _stands(sim: RefCounted, cell: Vector2i) -> bool:
	return sim.world.resource_at(cell) == "wood" and sim.resource_left(cell, "wood") > 0

func _nearest_tree(sim: RefCounted, middle: Vector2i, reach: int) -> Vector2i:
	var best := INF
	var found := Vector2i.MAX
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var cell := middle + Vector2i(x, y)
			var distance := Vector2(x, y).length_squared()
			if distance < best and not _fires.has(cell) and _stands(sim, cell):
				best = distance
				found = cell
	return found

func _spot(sim: RefCounted) -> Vector2:
	var ids: Array = sim.intents.keys()
	if ids.is_empty():
		return Vector2.INF
	var player: Dictionary = sim.data.players[ids[_rng.randi() % ids.size()]]
	return sim.position(player) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(NEAR, FAR)
