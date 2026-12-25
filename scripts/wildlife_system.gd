extends RefCounted

const Catalog = preload("res://scripts/wildlife_catalog.gd")
const ResidentJobs = preload("res://scripts/resident_jobs.gd")
const STEP := 0.10
const REGION_SWEEP := 0.65
const REGIONS_PER_SWEEP := 4
const FLIGHT_TIME := 2.4
const MAX_RANGE_FROM_HOME := 10
const REGION_OFFSETS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const NO_CELL := Vector2i(1000000, 1000000)

var _simulation: WeakRef
var _region_members := {}
var _active := {}
var _routes := {}
var _elapsed := 0.0
var _sweep := REGION_SWEEP


func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	if not sim.data.get("animals") is Dictionary:
		sim.data.animals = {}
	if not sim.data.get("wildlife_regions") is Dictionary:
		sim.data.wildlife_regions = {}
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
	var reach := Vector2.ONE * (radius + MAX_RANGE_FROM_HOME)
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


func hit(id: String, damage: float, attacker_pos: Vector2) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var animal: Dictionary = sim.data.animals.get(id, {})
	if animal.is_empty() or not visible(animal) or not is_finite(damage) or damage <= 0.0:
		return "miss"
	animal.hp = maxf(0.0, float(animal.hp) - damage)
	_routes.erase(id)
	if visible(animal):
		animal.state = "flee"
		animal.flee_until = sim.clock + FLIGHT_TIME
		animal.flee_x = attacker_pos.x
		animal.flee_y = attacker_pos.y
		animal.decision_at = sim.clock
		return "animal_hit"
	var rule: Dictionary = Catalog.SPECIES[animal.species]
	animal.state = "dead"
	var cycle := int(animal.get("cycle", 0))
	var salt := id.hash() + cycle
	animal.respawn_at = sim.clock + Catalog.DAY_SECONDS * _pick_range(_home(animal), salt, rule.respawn_days)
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
		if sim.data.wildlife_regions.has(key):
			continue
		_populate(sim, region)
		sim.data.wildlife_regions[key] = true
		expanded += 1
		if expanded >= REGIONS_PER_SWEEP:
			break


func _add_active(regions: Dictionary, point: Vector2) -> void:
	var center := _region(Vector2i(point.floor()))
	for offset in REGION_OFFSETS:
		regions[center + offset] = true


func _populate(sim: RefCounted, region: Vector2i) -> void:
	for species: String in Catalog.SPECIES:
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
		if _region(point) != region or not _can_step(sim, point) or sim.is_obstacle(point) or not _natural_distance(sim, point):
			continue
		if not _open_neighbor(sim, point) or _used_home(sim, point) or not _outside_player_space(sim, point):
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


func _natural_distance(sim: RefCounted, point: Vector2i) -> bool:
	for site in sim.data.settlements.values():
		if Vector2(point).distance_squared_to(_position(site)) < 49.0:
			return false
	for player in sim.data.players.values():
		var spawn := Vector2(float(player.get("spawn_x", player.x)), float(player.get("spawn_y", player.y)))
		if Vector2(point).distance_squared_to(spawn) < 25.0:
			return false
	return true


func _outside_player_space(sim: RefCounted, cell: Vector2i) -> bool:
	for owner in sim.sessions.values():
		if Vector2(cell).distance_squared_to(_position(sim.data.players[owner])) < 6.25:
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
	if not _drop_loot(sim, id, animal) or sim.clock < float(animal.get("respawn_at", INF)):
		return
	var species: String = animal.species
	var rule: Dictionary = Catalog.SPECIES[species]
	var cell := _home(animal)
	var cycle := int(animal.get("cycle", 0)) + 1
	if not _can_step(sim, cell) or not _natural_distance(sim, cell) or not _open_neighbor(sim, cell):
		cell = _find_habitat(sim, region, rule, int(sim.data.seed) ^ id.hash() ^ cycle)
		if cell == NO_CELL:
			animal.respawn_at = sim.clock + REGION_SWEEP
			return
	if not _outside_player_space(sim, cell):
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
	var rule: Dictionary = Catalog.SPECIES[animal.species]
	var fleeing := float(sim.clock) < float(animal.get("flee_until", 0.0))
	if _routes.has(id) and animal.state == "flee" and not fleeing:
		_routes.erase(id)
	if not _routes.has(id):
		animal.state = "flee" if fleeing else "idle"
		if sim.clock >= float(animal.get("decision_at", 0.0)):
			_plan(sim, id, animal, point, rule, fleeing)
		return
	var path: Array = _routes[id]
	var next: Vector2i = path.front()
	if not _can_step(sim, next):
		_routes.erase(id)
		return
	var step := float(rule.flee_speed if fleeing else rule.speed) * interval
	var moved := point.move_toward(Vector2(next), step)
	animal.x = moved.x
	animal.y = moved.y
	if moved.is_equal_approx(Vector2(next)):
		path.pop_front()
		if path.is_empty():
			_routes.erase(id)
			animal.decision_at = sim.clock + (0.12 if fleeing else 1.45)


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
	for attempt in range(8):
		var dx := _roll(home, salt + 123 + 113 * attempt, radius * 2 + 1) - radius
		var dy := _roll(home, salt + 527 + 827 * attempt, radius * 2 + 1) - radius
		var goal := home + Vector2i(dx, dy)
		if goal == from or not _can_step(sim, goal) or sim.is_obstacle(goal):
			continue
		if fleeing and not away.is_zero_approx() and (Vector2(goal) - position).dot(away) <= 0.0:
			continue
		var path: Array[Vector2i] = sim.find_way(from, goal, sim.navigation_blockers(), 80)
		# An animal picks another goal rather than squeeze past a trunk, unless it is locked in.
		if not sim.is_clear(path) and sim.has_room_beside(from):
			continue
		if path.is_empty() or path.any(func(cell: Vector2i) -> bool:
			return absi(home.x - cell.x) > MAX_RANGE_FROM_HOME or absi(home.y - cell.y) > MAX_RANGE_FROM_HOME):
			continue
		_routes[id] = path
		animal.state = "flee" if fleeing else "wander"
		return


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
