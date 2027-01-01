extends RefCounted

const Catalog = preload("res://scripts/wildlife_catalog.gd")
const ResidentJobs = preload("res://scripts/resident_jobs.gd")
const DenBear = preload("res://scripts/den_bear.gd")
const STEP := 0.10
const REGION_SWEEP := 0.65
const REGIONS_PER_SWEEP := 4
const FLIGHT_TIME := 2.4
const MAX_RANGE_FROM_HOME := 10
# A hunting pack follows a hero farther than animals wander. See the leash in the catalog.
const FARTHEST := 16
const HERO_SPACE := 2.5
# Wolves do not follow anybody this close to the heart of a settlement.
const REFUGE := 9.0
const BITE_REACH := 1.2
const BITE_TIME := 0.45
const PACK_SPACE := 0.8
# After a bite a wolf leaps back and faces its prey, still within reach of a sword. Then it lunges again.
const STAND_OFF := 1.6
const LEAP_PACE := 2.4
const LUNGE_TIME := 0.3
# The members of a pack lunge one after another.
const TURN_TIME := 0.55
# A wounded wolf hunts from farther away, and one close to death gives up.
const ANGER_TIME := 10.0
const ANGER_SIGHT := 13.0
const COURAGE := 0.3
# The wolves of the black winter smell a hero from anywhere near and follow for a long way, see black_winter.gd.
const STORM_SIGHT := 24.0
const STORM_LEASH := 48.0
const PROWL_TIME := 1.6
const PROWL_SPACE := 4.5
const REGION_OFFSETS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const NEVER := 1.0e15
const NO_CELL := Vector2i(1000000, 1000000)

var _simulation: WeakRef
var _region_members := {}
var _active := {}
var _routes := {}
# Hunts and anger last for a session only, like routes.
var _hunts := {}
var _angry := {}
var _turns := {}
var _elapsed := 0.0
var _sweep := REGION_SWEEP


func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	if not sim.data.get("animals") is Dictionary:
		sim.data.animals = {}
	if not sim.data.get("wildlife_regions") is Dictionary:
		sim.data.wildlife_regions = {}
	if not sim.data.has("wildlife_species"):
		sim.data.wildlife_species = Catalog.SPECIES.keys()
		for key: String in sim.data.wildlife_regions:
			sim.data.wildlife_regions[key] = false
	for id in sim.data.animals:
		var animal: Dictionary = sim.data.animals[id]
		_index(str(id), _home(animal))


func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	_sweep += delta
	if _sweep >= REGION_SWEEP:
		_sweep = 0.0
		_update_regions(sim)
	_elapsed += delta
	if _elapsed < STEP:
		return
	var interval := _elapsed
	_elapsed = 0.0
	for region in _active:
		for id in _region_members.get(region, []):
			var animal: Dictionary = sim.data.animals[id]
			if visible(animal):
				_move(sim, id, animal, interval)
			elif sim.clock >= float(animal.get("respawn_at", INF)) or animal.has("pending_loot"):
				_recover(sim, id, animal, region)


static func visible(record: Dictionary) -> bool:
	return float(record.get("hp", 0.0)) > 0.0


func nearby(point: Vector2, radius: float) -> Array[String]:
	var sim: RefCounted = _simulation.get_ref()
	var reach := Vector2.ONE * (radius + FARTHEST)
	var first := _region(Vector2i((point - reach).floor()))
	var last := _region(Vector2i((point + reach).floor()))
	var candidates: Array[String] = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for id in _region_members.get(Vector2i(x, y), []):
				var animal: Dictionary = sim.data.animals[id]
				if visible(animal) and _position(animal).distance_squared_to(point) <= radius * radius:
					candidates.append(id)
	candidates.sort_custom(func(a: String, b: String) -> bool:
		var da := _position(sim.data.animals[a]).distance_squared_to(point)
		var db := _position(sim.data.animals[b]).distance_squared_to(point)
		return a < b if is_equal_approx(da, db) else da < db)
	return candidates


## An animal that comes for a while and never returns after death, see map_events.gd.
func add_visitor(id: String, species: String, cell: Vector2i) -> void:
	var sim: RefCounted = _simulation.get_ref()
	sim.data.animals[id] = _new_animal(sim, species, cell, 0)
	sim.data.animals[id].visitor = true
	_index(id, cell)


func remove(id: String) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if sim.data.animals.has(id):
		_region_members[_region(_home(sim.data.animals[id]))].erase(id)
		sim.data.animals.erase(id)
	_calm(id, {})
	_routes.erase(id)


func hit(id: String, damage: float, attacker_pos: Vector2) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var animal: Dictionary = sim.data.animals.get(id, {})
	if animal.is_empty() or not visible(animal) or not is_finite(damage) or damage <= 0.0:
		return "miss"
	animal.hp = maxf(0.0, float(animal.hp) - damage)
	_routes.erase(id)
	if visible(animal):
		if id == DenBear.ID:
			DenBear.wake(sim, attacker_pos)
			anger(id)
			return "animal_hit"
		if _provoke(sim, id, animal):
			return "animal_hit"
		animal.state = "flee"
		animal.flee_until = sim.clock + FLIGHT_TIME
		animal.flee_x = attacker_pos.x
		animal.flee_y = attacker_pos.y
		animal.decision_at = sim.clock
		return "animal_hit"
	var rule: Dictionary = Catalog.SPECIES[animal.species]
	_calm(id, animal)
	animal.state = "dead"
	sim.mark_slain(id, _position(animal))
	var cycle := int(animal.get("cycle", 0))
	var salt := id.hash() + cycle
	animal.respawn_at = sim.clock + Catalog.DAY_SECONDS * _pick_range(_home(animal), salt, rule.respawn_days)
	if animal.has("visitor"):
		animal.respawn_at = NEVER
	var loot := {}
	for item in rule.loot:
		var entry: Dictionary = rule.loot[item]
		var loot_salt := salt + String(item).hash()
		if _roll(_home(animal), loot_salt + 1723, 10000) >= float(entry.chance) * 10000.0:
			continue
		var quantity := _pick_range(_home(animal), loot_salt, entry.amount)
		if quantity > 0:
			loot[item] = quantity
	animal.pending_loot = loot
	_drop_loot(sim, id, animal)
	return "animal_killed"


func _update_regions(sim: RefCounted) -> void:
	var next_active := {}
	for owner in sim.sessions.values():
		_add_active(next_active, _position(sim.data.players[owner]))
	for npc in sim.data.npcs.values():
		var task: Dictionary = npc.get("task", {})
		if npc.get("role", "") == "hunter" or task.get("kind", "") == "hunt":
			_add_active(next_active, _position(npc))
			if task.has("work_anchor"):
				var center := ResidentJobs.work_center(task)
				var reach := Vector2i.ONE * ResidentJobs.WORK_RADIUS
				var first := _region(center - reach)
				var last := _region(center + reach)
				for y in range(first.y, last.y + 1):
					for x in range(first.x, last.x + 1):
						next_active[Vector2i(x, y)] = true
	_active = next_active
	var expanded := 0
	for region: Vector2i in _active:
		var key := "%d,%d" % [region.x, region.y]
		var known: bool = sim.data.wildlife_regions.has(key)
		if known and bool(sim.data.wildlife_regions[key]):
			continue
		_populate(sim, region, Catalog.FIRST_SPECIES if known else [])
		sim.data.wildlife_regions[key] = true
		expanded += 1
		if expanded >= REGIONS_PER_SWEEP:
			break


func _add_active(regions: Dictionary, point: Vector2) -> void:
	var center := _region(Vector2i(point.floor()))
	for offset in REGION_OFFSETS:
		regions[center + offset] = true


func _populate(sim: RefCounted, region: Vector2i, settled: Array) -> void:
	for species: String in Catalog.SPECIES:
		if species in settled:
			continue
		var rule: Dictionary = Catalog.SPECIES[species]
		var salt := int(sim.data.seed) ^ species.hash()
		if float(_roll(region, salt, 10000)) >= float(rule.chance) * 10000.0:
			continue
		var size := mini(int(rule.limit), _pick_range(region, salt + 71, rule.pack))
		var first := NO_CELL
		for slot in size:
			var id := "wild_%d_%d_%s_%d" % [region.x, region.y, species, slot]
			if sim.data.animals.has(id):
				if first == NO_CELL:
					first = _home(sim.data.animals[id])
				continue
			var cell := _find_habitat(sim, region, rule, salt + 131 * slot, first)
			if cell == NO_CELL:
				continue
			if first == NO_CELL:
				first = cell
			sim.data.animals[id] = _new_animal(sim, species, cell, 0)
			_index(id, cell)


func _find_habitat(sim: RefCounted, region: Vector2i, rule: Dictionary, salt: int, near := NO_CELL) -> Vector2i:
	var origin := region * Catalog.REGION_SIDE
	var extent := 4
	for sample in range(32):
		var try_near := near != NO_CELL and sample < 16
		var range_side := extent * 2 + 1 if try_near else Catalog.REGION_SIDE
		var dx := _roll(region, salt + 101 + 177 * sample, range_side)
		var dy := _roll(region, salt + 419 + 479 * sample, range_side)
		var point := (near - Vector2i(extent, extent) if try_near else origin) + Vector2i(dx, dy)
		if _region(point) != region or not _can_step(sim, point) or sim.is_obstacle(point) or not _natural_distance(sim, point, rule):
			continue
		if not _open_neighbor(sim, point) or _used_home(sim, point) or not _outside_player_space(sim, point, rule):
			continue
		var habitat := int(rule.terrain.get(sim.world.terrain(point), 0))
		if habitat > _roll(point, salt + 359, 100):
			return point
	return NO_CELL


func _used_home(sim: RefCounted, point: Vector2i) -> bool:
	for id in _region_members.get(_region(point), []):
		var animal: Dictionary = sim.data.animals[id]
		if _home(animal) == point:
			return true
	return false


func _natural_distance(sim: RefCounted, point: Vector2i, rule: Dictionary) -> bool:
	var apart := float(rule.get("apart", 0.0))
	for site in sim.data.settlements.values():
		if Vector2(point).distance_squared_to(_position(site)) < maxf(49.0, apart * apart):
			return false
	for player in sim.data.players.values():
		var spawn := Vector2(float(player.get("spawn_x", player.x)), float(player.get("spawn_y", player.y)))
		if Vector2(point).distance_squared_to(spawn) < maxf(25.0, apart * apart):
			return false
	return true


func _outside_player_space(sim: RefCounted, cell: Vector2i, rule: Dictionary) -> bool:
	var space := float(rule.get("apart", HERO_SPACE))
	for owner in sim.sessions.values():
		if Vector2(cell).distance_squared_to(_position(sim.data.players[owner])) < space * space:
			return false
	return true


func _open_neighbor(sim: RefCounted, point: Vector2i) -> bool:
	for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if _can_step(sim, point + direction):
			return true
	return false


func _can_step(sim: RefCounted, point: Vector2i) -> bool:
	return not sim.navigation_blockers().has(point) and sim.can_move(Vector2(point))


func _new_animal(sim: RefCounted, species: String, cell: Vector2i, cycle: int) -> Dictionary:
	var health: float = Catalog.SPECIES[species].health
	return {"species": species, "x": float(cell.x), "y": float(cell.y), "home_x": cell.x, "home_y": cell.y,
		"hp": health, "max_hp": health, "state": "idle", "cycle": cycle, "phase": 0,
		"decision_at": sim.clock + 0.25, "respawn_at": 0.0}


func _drop_loot(sim: RefCounted, id: String, animal: Dictionary) -> bool:
	if not animal.has("pending_loot"):
		return true
	var point := _position(animal)
	var cell := Vector2i(point.round())
	if not _can_step(sim, cell):
		var found := false
		for offset in REGION_OFFSETS:
			if _can_step(sim, cell + offset):
				point = Vector2(cell + offset)
				found = true
				break
		if not found:
			return false
	if not sim.drop_materials(point, animal.pending_loot, id):
		return false
	animal.erase("pending_loot")
	return true


func _recover(sim: RefCounted, id: String, animal: Dictionary, region: Vector2i) -> void:
	# Another bear comes to the den only when nobody is around.
	# In the black winter nothing but wolves walks the land.
	if not _drop_loot(sim, id, animal) or sim.calendar_black() or sim.clock < float(animal.get("respawn_at", INF)) or id == DenBear.ID:
		return
	var species: String = animal.species
	var rule: Dictionary = Catalog.SPECIES[species]
	var cell := _home(animal)
	var cycle := int(animal.get("cycle", 0)) + 1
	if not _can_step(sim, cell) or not _natural_distance(sim, cell, rule) or not _open_neighbor(sim, cell):
		cell = _find_habitat(sim, region, rule, int(sim.data.seed) ^ id.hash() ^ cycle)
		if cell == NO_CELL:
			animal.respawn_at = sim.clock + REGION_SWEEP
			return
	if not _outside_player_space(sim, cell, rule):
		animal.respawn_at = sim.clock + REGION_SWEEP
		return
	sim.data.animals[id] = _new_animal(sim, species, cell, cycle)


func _move(sim: RefCounted, id: String, animal: Dictionary, interval: float) -> void:
	var point := _position(animal)
	var on_cell := Vector2i(point.round())
	if not _can_step(sim, on_cell):
		_routes.erase(id)
		for offset in REGION_OFFSETS:
			if _can_step(sim, on_cell + offset):
				point = Vector2(on_cell + offset)
				animal.x = point.x
				animal.y = point.y
				break
		return
	if id == DenBear.ID and DenBear.advance(self, sim, animal, interval):
		return
	var rule: Dictionary = Catalog.SPECIES[animal.species]
	if rule.has("wary"):
		_startle(sim, id, animal, point, float(rule.wary))
	var fleeing := float(sim.clock) < float(animal.get("flee_until", 0.0))
	if rule.has("hunt") and id != DenBear.ID and not fleeing and _hunt(sim, id, animal, point, rule.hunt, interval):
		return
	if animal.has("storm") and not fleeing:
		_prowl(sim, id, animal, point)
	if _routes.has(id) and animal.state == "flee" and not fleeing:
		_routes.erase(id)
	if not _routes.has(id):
		animal.state = "flee" if fleeing else "idle"
		if sim.clock >= float(animal.get("decision_at", 0.0)):
			_plan(sim, id, animal, point, rule, fleeing)
		return
	var step := float(rule.flee_speed if fleeing else rule.speed) * interval
	# A fleeing deer must keep the fraction of its stride left at each cell boundary.
	if _follow_route(sim, id, animal, point, step, fleeing and animal.species == "deer"):
		animal.decision_at = sim.clock + (0.12 if fleeing else 1.45)


## A hero nearby scares the animal before the first blow.
func _startle(sim: RefCounted, id: String, animal: Dictionary, point: Vector2, distance: float) -> void:
	for owner: String in sim.sessions.values():
		var hero := _position(sim.data.players[owner])
		var noticed := distance * (2.0 if bool(sim.intents[owner].get("running", false)) else 1.0)
		if not sim.notices(owner, point.distance_to(hero), noticed):
			continue
		if animal.state != "flee":
			_routes.erase(id)
			animal.decision_at = sim.clock
		animal.state = "flee"
		animal.flee_until = sim.clock + 1.2
		animal.flee_x = hero.x
		animal.flee_y = hero.y
		return


## A wounded hunter turns on the nearest hero together with its pack. False when it runs instead.
func _provoke(sim: RefCounted, id: String, animal: Dictionary) -> bool:
	var rule: Dictionary = Catalog.SPECIES[animal.species]
	if not rule.has("hunt") or float(animal.hp) < float(animal.max_hp) * COURAGE:
		_calm(id, animal)
		return false
	var storm := animal.has("storm")
	if _prey(sim, _position(animal), _home(animal), STORM_SIGHT if storm else ANGER_SIGHT, STORM_LEASH if storm else float(rule.hunt.leash), true, storm).is_empty():
		_calm(id, animal)
		return false
	for mate in _region_members.get(_region(_home(animal)), []):
		if sim.data.animals[mate].species == animal.species and visible(sim.data.animals[mate]):
			_angry[mate] = sim.clock + ANGER_TIME
	return true


func _calm(id: String, animal: Dictionary) -> void:
	_hunts.erase(id)
	_angry.erase(id)
	animal.erase("facing_x")
	animal.erase("facing_y")


## The nearest hero that a pack may attack: on foot, away from settlements and not too far from the den.
## A pack on the alert sees a crouching hero as well as a walking one. In the black winter only a fire keeps wolves away.
func _prey(sim: RefCounted, point: Vector2, home: Vector2i, sight: float, leash: float, alert: bool, storm := false) -> String:
	var nearest := sight * sight
	var result := ""
	for owner: String in sim.sessions.values():
		var player: Dictionary = sim.data.players[owner]
		var hero := _position(player)
		var distance := hero.distance_squared_to(point)
		if distance > nearest or hero.distance_squared_to(Vector2(home)) > leash * leash or float(player.health) <= 0.0:
			continue
		if not alert and not sim.notices(owner, sqrt(distance), sight):
			continue
		if sim.clock < float(sim.intents[owner].get("grace_until", 0.0)) or not sim.can_move(hero):
			continue
		if sim.black_winter.is_sheltered(owner) if storm else sim.data.settlements.values().any(func(site: Dictionary) -> bool: return hero.distance_to(_position(site)) < REFUGE):
			continue
		nearest = distance
		result = owner
	return result


## Runs a hunter for one step. False when there is nobody to hunt.
func _hunt(sim: RefCounted, id: String, animal: Dictionary, point: Vector2, rule: Dictionary, interval: float) -> bool:
	var hunt: Dictionary = _hunts.get(id, {})
	if sim.clock < float(hunt.get("rest_until", 0.0)):
		return false
	# A pack that has seen somebody keeps after them a little longer.
	var angry: bool = sim.clock < float(_angry.get(id, 0.0))
	var sight := ANGER_SIGHT if angry else float(rule.sight) + (3.0 if hunt.has("prey") else 0.0)
	var storm := animal.has("storm")
	var prey := _prey(sim, point, _home(animal), STORM_SIGHT if storm else sight, STORM_LEASH if storm else float(rule.leash),
		angry or storm or hunt.has("prey"), storm)
	if prey.is_empty():
		if hunt.has("prey"):
			_give_up(sim, id, animal)
		return false
	if hunt.get("prey") != prey:
		_routes.erase(id)
		hunt = {"prey": prey, "plan_at": 0.0, "bite_at": sim.clock + 0.4}
		_hunts[id] = hunt
	animal.state = "hunt"
	var hero := _position(sim.data.players[prey])
	var offset := hero - point
	var clear: bool = offset.length() <= 2.2 and sim.can_move(point + offset * 0.5) and not sim.is_obstacle(Vector2i((point + offset * 0.5).round()))
	if not clear:
		hunt.erase("lunge")
		return _chase(sim, id, animal, point, hero, hunt, float(rule.speed) * interval)
	_routes.erase(id)
	hunt.plan_at = 0.0
	animal.facing_x = offset.x
	animal.facing_y = offset.y
	if not hunt.has("lunge") and sim.clock >= float(hunt.bite_at) - LUNGE_TIME and sim.clock >= float(_turns.get(prey, 0.0)):
		hunt.lunge = true
		_turns[prey] = sim.clock + TURN_TIME
	var lunging: bool = hunt.has("lunge") or sim.clock < float(animal.get("swing_until", 0.0))
	# The last steps lead straight to the hero, with some room for the rest of the pack.
	var aim: Vector2 = hero - offset.normalized() * BITE_REACH * 0.8 if lunging else hero + hunt.get("stand", -offset.normalized() * STAND_OFF)
	for mate: String in _hunts:
		var other: Dictionary = sim.data.animals[mate]
		var gap := point - _position(other)
		if mate != id and gap.length() < PACK_SPACE:
			aim += (gap.normalized() if gap.length() > 0.05 else offset.orthogonal().normalized()) * (PACK_SPACE - gap.length())
	var moved := point.move_toward(aim, (float(rule.speed) if lunging or not hunt.has("stand") else LEAP_PACE) * interval)
	var cell := Vector2i(moved.round())
	if point.distance_to(aim) > 0.12 and _can_step(sim, cell) and not sim.is_obstacle(cell):
		animal.x = moved.x
		animal.y = moved.y
	if hunt.has("lunge") and offset.length() <= BITE_REACH and sim.clock >= float(hunt.bite_at):
		# Neither the pause nor the place to leap back to repeats, so the pack never moves in step.
		var chance := hash([id, roundi(sim.clock * 10.0)])
		hunt.erase("lunge")
		hunt.bite_at = sim.clock + float(rule.pause) * (0.8 + 0.1 * float(chance % 7))
		hunt.stand = -offset.normalized().rotated(0.15 * float((chance >> 8) % 5 - 2)) * (STAND_OFF + 0.05 * float((chance >> 16) % 4))
		animal.swing_until = sim.clock + BITE_TIME
		sim.damage_player(prey, float(rule.damage))
	return true


func _chase(sim: RefCounted, id: String, animal: Dictionary, point: Vector2, hero: Vector2, hunt: Dictionary, step: float) -> bool:
	animal.erase("facing_x")
	animal.erase("facing_y")
	var goal := Vector2i(hero.round())
	if sim.clock >= float(hunt.plan_at) and (hunt.get("goal") != goal or not _routes.has(id)):
		hunt.plan_at = sim.clock + 0.45
		hunt.goal = goal
		var path: Array[Vector2i] = sim.find_way(Vector2i(point.round()), goal, sim.navigation_blockers(), 240)
		if path.is_empty() or not sim.is_clear(path.slice(0, -1)):
			# Walls, water or a thicket are in the way, so the pack loses interest for a while.
			_give_up(sim, id, animal)
			return false
		_routes[id] = path
	if _routes.has(id):
		_follow_route(sim, id, animal, point, step, true)
	return true


## Wolves that do not dare to attack walk around the nearest hero, at the edge of what people see.
func _prowl(sim: RefCounted, id: String, animal: Dictionary, point: Vector2) -> void:
	if sim.clock < float(animal.get("prowl_at", 0.0)):
		return
	animal.prowl_at = sim.clock + PROWL_TIME
	var hero := Vector2.INF
	for owner: String in sim.sessions.values():
		var place := _position(sim.data.players[owner])
		if place.distance_to(point) < minf(STORM_SIGHT, hero.distance_to(point)):
			hero = place
	if hero == Vector2.INF:
		return
	animal.decision_at = sim.clock + PROWL_TIME * 2.0
	var turn := 0.5 if id.hash() % 2 == 0 else -0.5
	var goal := Vector2i((hero + (point - hero).normalized().rotated(turn) * sim.black_winter.RING).round())
	if not _can_step(sim, goal) or sim.is_obstacle(goal):
		return
	var path: Array[Vector2i] = sim.find_way(Vector2i(point.round()), goal, sim.navigation_blockers(), 160)
	var is_bold := path.any(func(cell: Vector2i) -> bool:
		return hero.distance_to(Vector2(cell)) < minf(PROWL_SPACE, hero.distance_to(point) - 0.5))
	if not path.is_empty() and not is_bold and sim.is_clear(path):
		_routes[id] = path
		animal.state = "wander"


## Predators in pursuit and deer in flight keep moving through waypoints.
## Other animals still pause at the end of a cell. True only on arrival.
func _follow_route(sim: RefCounted, id: String, animal: Dictionary, point: Vector2, step: float, continuous: bool) -> bool:
	var path: Array = _routes[id]
	while step > 0.0 and not path.is_empty():
		var next: Vector2i = path.front()
		if not _can_step(sim, next):
			_routes.erase(id)
			return false
		var moved := point.move_toward(Vector2(next), step)
		if continuous:
			step -= point.distance_to(moved)
		point = moved
		if not point.is_equal_approx(Vector2(next)):
			break
		path.pop_front()
		if not continuous:
			break
	animal.x = point.x
	animal.y = point.y
	if path.is_empty():
		_routes.erase(id)
		return true
	return false


func _give_up(sim: RefCounted, id: String, animal: Dictionary) -> void:
	_calm(id, animal)
	_routes.erase(id)
	_hunts[id] = {"rest_until": sim.clock + 4.0}
	animal.state = "idle"
	animal.decision_at = sim.clock + 0.6


func _plan(sim: RefCounted, id: String, animal: Dictionary, position: Vector2, rule: Dictionary, fleeing: bool) -> void:
	var phase := int(animal.get("phase", 0)) + 1
	animal.phase = phase
	var home := _home(animal)
	var from := Vector2i(position.round())
	var salt := int(sim.data.seed) ^ id.hash() ^ (phase * 997)
	var radius := int(rule.roam)
	var away := Vector2.ZERO
	if fleeing:
		away = position - Vector2(float(animal.get("flee_x", position.x)), float(animal.get("flee_y", position.y)))
	animal.decision_at = sim.clock + (0.20 if fleeing else 1.20)
	# Whoever has followed a hero too far may walk any way that leads home.
	var astray := absi(home.x - from.x) > MAX_RANGE_FROM_HOME or absi(home.y - from.y) > MAX_RANGE_FROM_HOME
	for attempt in range(8):
		var dx := _roll(home, salt + 123 + 113 * attempt, radius * 2 + 1) - radius
		var dy := _roll(home, salt + 527 + 827 * attempt, radius * 2 + 1) - radius
		var goal := home + Vector2i(dx, dy)
		if goal == from or not _can_step(sim, goal) or sim.is_obstacle(goal):
			continue
		if fleeing and not away.is_zero_approx() and (Vector2(goal) - position).dot(away) <= 0.0:
			continue
		var path: Array[Vector2i] = sim.find_way(from, goal, sim.navigation_blockers(), 400 if astray else 80)
		# An animal picks another goal rather than squeeze past a trunk, unless it is locked in.
		if not sim.is_clear(path) and sim.has_room_beside(from):
			continue
		if path.is_empty() or not astray and path.any(func(cell: Vector2i) -> bool:
			return absi(home.x - cell.x) > MAX_RANGE_FROM_HOME or absi(home.y - cell.y) > MAX_RANGE_FROM_HOME):
			continue
		_routes[id] = path
		animal.state = "flee" if fleeing else "wander"
		return


## Puts a new animal at a place of its own, or a new one in place of the old.
func keep(sim: RefCounted, id: String, species: String, cell: Vector2i) -> void:
	var cycle := int(sim.data.animals.get(id, {}).get("cycle", -1)) + 1
	if cycle == 0:
		_index(id, cell)
	_hunts.erase(id)
	_routes.erase(id)
	sim.data.animals[id] = _new_animal(sim, species, cell, cycle)


## What den_bear.gd needs from the hunt of the wolves.
func anger(id: String) -> void:
	_angry[id] = _simulation.get_ref().clock + ANGER_TIME


func hunt_of(id: String) -> Dictionary:
	return _hunts.get(id, {})


func start_hunt(id: String, hunt: Dictionary) -> void:
	_routes.erase(id)
	_hunts[id] = hunt


func prey_for(sim: RefCounted, id: String, animal: Dictionary, rule: Dictionary) -> String:
	var hunt: Dictionary = _hunts.get(id, {})
	if sim.clock < float(hunt.get("rest_until", 0.0)):
		return ""
	var alert: bool = hunt.has("prey") or sim.clock < float(_angry.get(id, 0.0))
	return _prey(sim, _position(animal), _home(animal), ANGER_SIGHT if alert else float(rule.sight), float(rule.leash), alert)


func lose_prey(sim: RefCounted, id: String, animal: Dictionary) -> void:
	_give_up(sim, id, animal)


func chase(sim: RefCounted, id: String, animal: Dictionary, point: Vector2, hero: Vector2, hunt: Dictionary, step: float) -> bool:
	return _chase(sim, id, animal, point, hero, hunt, step)


func follow(id: String, path: Array[Vector2i]) -> void:
	if path.is_empty():
		_routes.erase(id)
	else:
		_routes[id] = path


func forget_route(id: String) -> void:
	_routes.erase(id)


func route_end(id: String) -> Vector2i:
	return _routes[id].back() if _routes.has(id) else NO_CELL


func _index(id: String, home: Vector2i) -> void:
	var key := _region(home)
	if not _region_members.has(key):
		_region_members[key] = []
	_region_members[key].append(id)


static func _region(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / Catalog.REGION_SIDE), floori(float(cell.y) / Catalog.REGION_SIDE))


static func _home(record: Dictionary) -> Vector2i:
	return Vector2i(record.get("home_x", record.get("x", 0)), record.get("home_y", record.get("y", 0)))


static func _position(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))


static func _pick_range(point: Vector2i, salt: int, limits: Vector2i) -> int:
	return limits.x + _roll(point, salt, maxi(1, limits.y - limits.x + 1))


static func _roll(point: Vector2i, salt: int, limit: int) -> int:
	return posmod(hash(Vector3i(point.x, point.y, salt)), limit)
