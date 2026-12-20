extends RefCounted

const Rules = preload("res://scripts/raid_rules.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const World = preload("res://scripts/world_system.gd")

var _simulation: WeakRef
var _routes := {}
var _elapsed := 0.0
var _retry_spawn_at := 0.0
var _retry_loot_at := 0.0

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	if not sim.data.get("first_raid") is Dictionary or sim.data.first_raid.is_empty():
		sim.data.first_raid = Rules.schedule(int(sim.data.seed), str(sim.data.get("world_id", "")))
	if not sim.data.get("bandits") is Dictionary:
		sim.data.bandits = {}

func summary() -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	var public := {"id": raid.id, "state": raid.state, "day": int(raid.day), "minute": int(raid.minute),
		"due_minute": int(raid.due_minute), "due_at": float(raid.due_at), "size": int(raid.size), "remaining": 0,
		"owner": raid.owner, "target": raid.target}
	for field in ["spawned_at", "spawned_minute", "completed_at"]:
		if raid.has(field):
			public[field] = raid[field]
	if raid.state == "active":
		public.remaining = living_ids(sim, raid.id).size()
	return public

func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	retry_loot(sim, raid)
	if raid.state == "completed":
		return
	if raid.state != "active":
		var minute := Calendar.minutes(sim.calendar_time() + 0.000001)
		if minute >= int(raid.due_minute) and sim.clock >= _retry_spawn_at:
			start_raid(sim, raid, minute)
		# A time jump that triggers the raid leaves the attackers at their visible spawn.
		return
	_elapsed += minf(maxf(delta, 0.0), Rules.SIM_STEP)
	if _elapsed + 0.000001 < Rules.SIM_STEP:
		return
	_elapsed = maxf(0.0, _elapsed - Rules.SIM_STEP)
	var attackers := living_ids(sim, raid.id)
	if attackers.is_empty():
		finish_raid(sim, raid)
		return
	for id in attackers:
		advance_bandit(sim, raid, id, sim.data.bandits[id])

func start_raid(sim: RefCounted, raid: Dictionary, minute: int) -> void:
	var altar := first_altar(sim)
	if altar.is_empty():
		raid.state = "awaiting_settlement"
		return
	var center: Dictionary = sim.data.buildings[altar]
	var approach: Vector2i = sim.entrance_of(center)
	var cells := choose_spawn(sim, center, approach, int(raid.size))
	if cells.size() != int(raid.size):
		raid.state = "awaiting_settlement"
		_retry_spawn_at = sim.clock + Rules.SPAWN_RETRY
		return
	for index in cells.size():
		var cell: Vector2i = cells[index]
		var facing := Vector2(approach - cell).normalized()
		var id := "bandit_first_%02d" % (index + 1)
		sim.data.bandits[id] = {"raid_id": raid.id, "x": cell.x, "y": cell.y,
			"health": Rules.BANDIT_HEALTH, "max_health": Rules.BANDIT_HEALTH, "state": "advance",
			"held_item": Rules.BANDIT_WEAPON, "swing_until": 0.0, "attack_at": sim.clock + float(index) * 0.16,
			"facing_x": facing.x, "facing_y": facing.y}
	raid.owner = center.owner
	raid.target = altar
	raid.spawned_at = sim.clock
	raid.spawned_minute = minute
	raid.state = "active"

func first_altar(sim: RefCounted) -> String:
	var selected := ""
	var first_time := INF
	for owner: String in sim.data.settlements:
		var altar: String = sim.altar_id(owner)
		if altar.is_empty():
			continue
		var settlement: Dictionary = sim.data.settlements[owner]
		var building: Dictionary = sim.data.buildings[altar]
		# Historical worlds have no founding timestamps. Their older altar IDs retain creation order.
		var founded_at := float(settlement.get("founded_at", building.get("completed_at", -1.0)))
		if selected.is_empty() or founded_at < first_time or (founded_at == first_time and altar.naturalnocasecmp_to(selected) < 0):
			selected = altar
			first_time = founded_at
	return selected

func choose_spawn(sim: RefCounted, center: Dictionary, entrance: Vector2i, count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not open_cell(sim, entrance):
		return cells
	var anchor := Vector2i(point(center).round())
	var occupied := {}
	for resident: Dictionary in sim.data.npcs.values():
		occupied[Vector2i(point(resident).round())] = true
	for group in ["bandits", "captives"]:
		for actor: Dictionary in sim.data.get(group, {}).values():
			occupied[Vector2i(point(actor).round())] = true
	for owner in sim.sessions.values():
		occupied[Vector2i(point(sim.data.players[owner]).round())] = true
	var settlements: Array[Vector2] = []
	for site: Dictionary in sim.data.settlements.values():
		var where := point(site)
		if where.distance_to(Vector2(anchor)) <= Rules.SPAWN_RADIUS + sim.TERRITORY + 1.0:
			settlements.append(where)
	var territory_squared := float(sim.TERRITORY) * float(sim.TERRITORY)

	# Enumerate the altar's reachable component once so every candidate has a walkable route.
	var visited := {entrance: true}
	var queue: Array[Vector2i] = [entrance]
	var head := 0
	while head < queue.size() and cells.size() < Rules.SPAWN_CANDIDATES:
		var cell := queue[head]
		head += 1
		if Vector2(cell).distance_squared_to(Vector2(anchor)) > territory_squared and not occupied.has(cell):
			if not settlements.any(func(where: Vector2) -> bool: return where.distance_squared_to(Vector2(cell)) <= territory_squared):
				cells.append(cell)
		for offset: Vector2i in World.DIRECTIONS:
			var next := cell + offset
			if absi(next.x - anchor.x) > Rules.SPAWN_RADIUS or absi(next.y - anchor.y) > Rules.SPAWN_RADIUS:
				continue
			if not visited.has(next) and open_cell(sim, next):
				visited[next] = true
				queue.append(next)
	if cells.size() < count:
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.data.seed) ^ hash(anchor)
	var rally := cells[rng.randi_range(0, cells.size() - 1)]
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var first := a.distance_squared_to(rally)
		var second := b.distance_squared_to(rally)
		return first < second if first != second else a.x < b.x or (a.x == b.x and a.y < b.y))
	return cells.slice(0, count)

func advance_bandit(sim: RefCounted, raid: Dictionary, id: String, bandit: Dictionary) -> void:
	var position := point(bandit)
	var altar: Dictionary = sim.data.buildings.get(raid.target, {})
	if altar.is_empty():
		bandit.state = "waiting"
		return
	var entry: Vector2i = sim.entrance_of(altar)
	var targets := combat_targets(sim, position, Vector2(entry))
	for target in targets:
		var where: Vector2 = target.position
		if sim.in_melee_range(position, where, where - position):
			_routes.erase(id)
			bandit.state = "attack"
			face(bandit, where - position)
			if sim.clock >= float(bandit.get("attack_at", 0.0)):
				bandit.attack_at = sim.clock + Rules.BANDIT_SWING_INTERVAL
				bandit.swing_until = sim.clock + 0.38
				if target.guard:
					damage_guard(sim, sim.data.npcs[target.id])
				else:
					sim.damage_player(target.id, Rules.BANDIT_DAMAGE)
			return
		if move_actor(sim, id, bandit, Vector2i(where.round()), Rules.BANDIT_SPEED, Rules.SIM_STEP, true):
			bandit.state = "chase"
			return
	if position.distance_squared_to(Vector2(entry)) > 2.25 and move_actor(sim, id, bandit, entry, Rules.BANDIT_SPEED, Rules.SIM_STEP):
		bandit.state = "advance"
	else:
		bandit.state = "waiting"

func combat_targets(sim: RefCounted, origin: Vector2, altar: Vector2) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for id: String in sim.sessions.values():
		if sim.clock < float(sim.intents.get(id, {}).get("grace_until", 0.0)):
			continue
		var where := point(sim.data.players[id])
		if nearby_target(origin, altar, where):
			targets.append({"id": id, "position": where, "guard": false, "distance": where.distance_squared_to(origin)})
	for id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[id]
		if not npc.get("arrived", true) or not is_guard(npc) or npc.has("raid_recover_at") or float(npc.get("health", 100.0)) <= 0.0:
			continue
		var where := point(npc)
		if nearby_target(origin, altar, where):
			targets.append({"id": id, "position": where, "guard": true, "distance": where.distance_squared_to(origin)})
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.distance < b.distance if a.distance != b.distance else a.id < b.id)
	return targets

func tick_guard(id: String, npc: Dictionary, interval: float) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var route_id := "guard/" + id
	if npc.has("raid_recover_at"):
		if sim.clock < float(npc.raid_recover_at):
			npc.state = "downed"
			npc.working = false
			npc.swing = false
			return true
		npc.health = float(npc.get("max_health", 100.0))
		npc.erase("raid_recover_at")
		npc.state = "idle"
	var raid: Dictionary = sim.data.first_raid
	if not is_guard(npc) or raid.state != "active" or sim.clock <= float(raid.spawned_at):
		_routes.erase(route_id)
		return false
	var origin := point(npc)
	var targets := living_ids(sim, raid.id)
	targets.sort_custom(func(a: String, b: String) -> bool:
		return origin.distance_squared_to(point(sim.data.bandits[a])) < origin.distance_squared_to(point(sim.data.bandits[b])))
	npc.swing = sim.clock < float(npc.get("swing_until", 0.0))
	for target in targets:
		var where := point(sim.data.bandits[target])
		if where.distance_squared_to(origin) > Rules.PURSUIT_RADIUS * Rules.PURSUIT_RADIUS:
			break
		if sim.in_melee_range(origin, where, where - origin):
			_routes.erase(route_id)
			npc.state = "guard"
			npc.working = false
			if sim.clock >= float(npc.get("raid_attack_at", 0.0)):
				npc.raid_attack_at = sim.clock + Rules.GUARD_SWING_INTERVAL
				npc.swing_until = sim.clock + 0.38
				npc.swing = true
				var damage := float(sim.MELEE_DAMAGE.get(npc.get("tool", ""), Rules.GUARD_DAMAGE))
				hit(target, damage, origin)
			return true
		if move_actor(sim, route_id, npc, Vector2i(where.round()), Rules.GUARD_SPEED, minf(interval, 0.25), true):
			npc.state = "guard"
			npc.working = false
			return true
	_routes.erase(route_id)
	return false

func damage_guard(sim: RefCounted, npc: Dictionary) -> void:
	var health := float(npc.get("health", 100.0))
	if health <= 0.0 or npc.has("raid_recover_at"):
		return
	npc.health = maxf(0.0, health - Rules.BANDIT_DAMAGE)
	if npc.health <= 0.0:
		npc.raid_recover_at = sim.clock + Rules.GUARD_RECOVERY
		npc.state = "downed"
		npc.working = false
		npc.swing = false

func hit(id: String, damage: float, attacker_position: Vector2) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	var bandit: Dictionary = sim.data.bandits.get(id, {})
	if raid.state != "active" or bandit.get("raid_id") != raid.id or not is_finite(damage) or damage <= 0.0 or not attacker_position.is_finite():
		return "miss"
	if float(bandit.get("health", 0.0)) <= 0.0:
		return "miss"
	var where := point(bandit)
	if not sim.in_melee_range(attacker_position, where, where - attacker_position):
		return "miss"
	bandit.health = maxf(0.0, float(bandit.health) - damage)
	if bandit.health > 0.0:
		return "bandit_hit"
	var loot := Rules.loot(int(sim.data.seed), id)
	if not sim.drop_materials(where, loot, id):
		var pending: Dictionary = raid.get("loot_pending", {})
		pending[id] = {"x": where.x, "y": where.y, "items": loot}
		raid.loot_pending = pending
	sim.data.bandits.erase(id)
	_routes.erase(id)
	if living_ids(sim, raid.id).is_empty():
		finish_raid(sim, raid)
	return "bandit_defeated"

func retry_loot(sim: RefCounted, raid: Dictionary) -> void:
	var pending: Dictionary = raid.get("loot_pending", {})
	if pending.is_empty() or sim.clock < _retry_loot_at:
		return
	_retry_loot_at = sim.clock + 1.0
	for id: String in pending.keys():
		var parcel: Dictionary = pending[id]
		if sim.drop_materials(point(parcel), parcel.items, id):
			pending.erase(id)

func finish_raid(sim: RefCounted, raid: Dictionary) -> void:
	raid.state = "completed"
	raid.completed_at = sim.clock

func forget_actor_route(id: String) -> void:
	_routes.erase(id)

func move_actor(sim: RefCounted, id: String, actor: Dictionary, goal: Vector2i, speed: float, interval: float, alternate := false) -> bool:
	var origin := Vector2i(point(actor).round())
	var route: Dictionary = _routes.get(id, {})
	var previous: Vector2i = route.get("goal", goal)
	var path: Array = route.get("path", [])
	if route.is_empty() or previous.distance_squared_to(goal) > 2 or path.is_empty():
		if previous == goal and sim.clock < float(route.get("retry_at", 0.0)):
			return false
		path = route_to(sim, origin, goal, alternate)
		if path.is_empty():
			_routes[id] = {"goal": goal, "retry_at": sim.clock + 0.3}
			return false
		_routes[id] = {"goal": goal, "path": path}
	var waypoint: Vector2i = path[0]
	if not open_cell(sim, waypoint):
		_routes.erase(id)
		return false
	var start := point(actor)
	var moved := start.move_toward(Vector2(waypoint), speed * interval)
	face(actor, moved - start)
	actor.x = moved.x
	actor.y = moved.y
	if moved.is_equal_approx(Vector2(waypoint)):
		path.pop_front()
	return true

func route_to(sim: RefCounted, origin: Vector2i, goal: Vector2i, alternate: bool) -> Array[Vector2i]:
	var choices: Array[Vector2i] = [goal]
	if alternate:
		for offset: Vector2i in World.DIRECTIONS:
			choices.append(goal + offset)
	for tile in choices:
		if tile == origin or not open_cell(sim, tile):
			continue
		var path: Array[Vector2i] = sim.world.find_path(origin, tile, sim.navigation_blockers(), 650)
		if not path.is_empty():
			return path
	return []

static func living_ids(sim: RefCounted, raid_id: String) -> Array[String]:
	var live: Array[String] = []
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.get("raid_id") == raid_id and float(bandit.get("health", 0.0)) > 0.0:
			live.append(id)
	return live

static func nearby_target(origin: Vector2, altar: Vector2, target: Vector2) -> bool:
	return origin.distance_squared_to(target) <= Rules.PURSUIT_RADIUS * Rules.PURSUIT_RADIUS and altar.distance_squared_to(target) <= Rules.PURSUIT_FROM_ALTAR * Rules.PURSUIT_FROM_ALTAR

static func is_guard(npc: Dictionary) -> bool:
	return npc.get("role") == "guard" or npc.get("task", {}).get("kind") == "guard"

static func open_cell(sim: RefCounted, tile: Vector2i) -> bool:
	return not sim.navigation_blockers().has(tile) and sim.can_move(Vector2(tile))

static func face(actor: Dictionary, direction: Vector2) -> void:
	if direction.length_squared() > 0.001:
		var heading := direction.normalized()
		actor.facing_x = heading.x
		actor.facing_y = heading.y

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))

