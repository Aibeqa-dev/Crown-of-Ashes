extends RefCounted

const Rules = preload("res://scripts/raid_rules.gd")
const Raid = preload("res://scripts/raid_system.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const CAMP_COUNT := 4
const CAMP_SPACING := 10.0
const ORIGIN_SPACING := 10.0
const START_BUFFER := 9.0
const MAX_START_WALK := 36
const CAMP_MARK_RANGE := 40.0
const CAMP_ACTIVE_RANGE := 24.0
const CAMP_LEASH := 9.0
const ALERT_RANGE := 6.5
const FIRE_OFFSETS: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
const RESCUE_NAMES := ["Mira", "Radek", "Vera", "Tarin", "Darya", "Ivar", "Lada", "Edwin"]
const ENEMIES := {
	"sentry": {"health": 34.0, "damage": 6.0, "weapon": "stone_knife"},
	"enforcer": {"health": 52.0, "damage": 11.0, "weapon": "stone_sword"},
}
const WAITING_FEEDBACK := {
	"found_first": "rescue_found_first", "needs_home": "rescue_needs_home",
	"beds": "rescue_beds", "no_path": "rescue_no_path",
}

var _simulation: WeakRef
var _elapsed := 0.0
var _followup_at := 0.0

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	for key in ["rescue_camps", "captives", "rescue_origins"]:
		if not sim.data.get(key) is Dictionary:
			sim.data[key] = {}

func ensure_near(origin: Vector2i) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var origin_key := "%d:%d" % [origin.x, origin.y]
	for record: Dictionary in sim.data.rescue_origins.values():
		if Vector2(origin).distance_squared_to(point(record)) < ORIGIN_SPACING * ORIGIN_SPACING:
			return
	var depths := {origin: 0}
	var queue: Array[Vector2i] = [origin]
	var candidates: Array[Vector2i] = []
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var depth := int(depths[cell])
		if depth >= MAX_START_WALK:
			continue
		var distance := cell.distance_squared_to(origin)
		if distance >= 121 and distance <= 729:
			candidates.append(cell)
		for offset: Vector2i in World.DIRECTIONS:
			var next := cell + offset
			if not depths.has(next) and open_cell(sim, next):
				depths[next] = depth + 1
				queue.append(next)
	var seed_value := int(sim.data.seed)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var a_score := camp_score(a, int(depths[a]), seed_value)
		var b_score := camp_score(b, int(depths[b]), seed_value)
		return a_score < b_score if a_score != b_score else a.x < b.x or (a.x == b.x and a.y < b.y))
	var placed := 0
	for cell in candidates:
		if not camp_site_open(sim, cell):
			continue
		var steps: Array[Vector2i] = []
		for offset: Vector2i in World.DIRECTIONS:
			var side := cell + offset
			if empty_ground(sim, side):
				steps.append(side)
		if steps.size() < 3:
			continue
		place_camp(sim, cell, steps, placed > 0 and (placed % 2 == 1))
		placed += 1
		if placed == CAMP_COUNT:
			break
	if placed > 0:
		sim.data.rescue_origins[origin_key] = {"x": origin.x, "y": origin.y}

func camp_site_open(sim: RefCounted, cell: Vector2i) -> bool:
	if not empty_ground(sim, cell):
		return false
	var nearest_start := Vector2i(maxi(0, roundi(float(cell.x) / World.SPAWN_SPACING)),
		maxi(0, roundi(float(cell.y) / World.SPAWN_SPACING))) * World.SPAWN_SPACING
	if cell.distance_squared_to(nearest_start) < START_BUFFER * START_BUFFER:
		return false
	for settlement: Dictionary in sim.data.settlements.values():
		if Placement.within_territory(Placement.territory_centers(settlement), Vector2(cell), sim.TERRITORY + 2.0):
			return false
	for camp: Dictionary in sim.data.rescue_camps.values():
		if point(camp).distance_squared_to(Vector2(cell)) < CAMP_SPACING * CAMP_SPACING:
			return false
	return true

func place_camp(sim: RefCounted, cell: Vector2i, steps: Array[Vector2i], has_enforcer: bool) -> void:
	var camp_id := "camp_%d_%d" % [cell.x, cell.y]
	var camp := {"x": cell.x, "y": cell.y, "guards": [], "captives": [], "loot_pending": {}}
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.data.seed) ^ hash(cell)
	var name_index := rng.randi_range(0, RESCUE_NAMES.size() - 1)
	for index in 2:
		var captive_cell := cell if index == 0 else steps[0]
		var captive_id := "%s_captive_%d" % [camp_id, index + 1]
		camp.captives.append(captive_id)
		sim.data.captives[captive_id] = {"x": captive_cell.x, "y": captive_cell.y, "camp_id": camp_id,
			"name": RESCUE_NAMES[(name_index + index) % RESCUE_NAMES.size()], "owner": ""}
	for index in 2:
		var start: Vector2i = steps[index + 1]
		var bandit_id := "%s_bandit_%d" % [camp_id, index + 1]
		var variant := "enforcer" if index == 1 and has_enforcer else "sentry"
		var enemy: Dictionary = ENEMIES[variant]
		camp.guards.append(bandit_id)
		sim.data.bandits[bandit_id] = {"raid_id": "", "camp_id": camp_id, "variant": variant,
			"x": start.x, "y": start.y, "base_x": start.x, "base_y": start.y,
			"health": enemy.health, "max_health": enemy.health, "held_item": enemy.weapon,
			"state": "waiting", "attack_at": 0.0, "swing_until": 0.0}
	sim.data.rescue_camps[camp_id] = camp

func hit(id: String, damage: float, attacker_position: Vector2, ranged := false) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var bandit: Dictionary = sim.data.bandits.get(id, {})
	if bandit.get("camp_id", "").is_empty() or not is_finite(damage) or damage <= 0.0 or not attacker_position.is_finite():
		return "miss"
	var where := point(bandit)
	if float(bandit.health) <= 0.0 or (not ranged and not sim.in_melee_range(attacker_position, where, where - attacker_position)):
		return "miss"
	bandit.health = maxf(0.0, float(bandit.health) - damage)
	if bandit.health > 0.0:
		return "bandit_hit"
	var camp: Dictionary = sim.data.rescue_camps[bandit.camp_id]
	var loot := Rules.loot(int(sim.data.seed), id)
	if not sim.drop_materials(where, loot, id):
		camp.loot_pending[id] = {"x": where.x, "y": where.y, "items": loot}
	camp.guards.erase(id)
	sim.data.bandits.erase(id)
	sim.raid.forget_actor_route(id)
	return "bandit_defeated"

func release(owner: String, player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var captive: Dictionary = sim.data.captives.get(id, {})
	if captive.is_empty():
		return "captive_missing"
	if not sim.can_reach_resource(player, Vector2i(point(captive))):
		return "too_far"
	if not captive.owner.is_empty() and captive.owner != owner:
		return "captive_claimed"
	var camp: Dictionary = sim.data.rescue_camps[captive.camp_id]
	if not camp.guards.is_empty():
		return "captive_guarded"
	captive.owner = owner
	var result := admit(sim, id, captive)
	return WAITING_FEEDBACK.get(result, result)

func admit(sim: RefCounted, id: String, captive: Dictionary) -> String:
	var result: String = sim.accept_rescued_resident(captive.owner, captive)
	if result == "rescued":
		sim.data.rescue_camps[captive.camp_id].captives.erase(id)
		sim.data.captives.erase(id)
	return result

func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if sim.clock >= _followup_at:
		_followup_at = sim.clock + 1.0
		for id: String in sim.data.captives.keys():
			var captive: Dictionary = sim.data.captives[id]
			if not captive.owner.is_empty():
				admit(sim, id, captive)
		for camp: Dictionary in sim.data.rescue_camps.values():
			var pending: Dictionary = camp.loot_pending
			for id: String in pending.keys():
				var parcel: Dictionary = pending[id]
				if sim.drop_materials(point(parcel), parcel.items, id):
					pending.erase(id)
	_elapsed += minf(maxf(delta, 0.0), Rules.SIM_STEP)
	if _elapsed + 0.000001 < Rules.SIM_STEP:
		return
	_elapsed = maxf(0.0, _elapsed - Rules.SIM_STEP)
	var players: Array[Dictionary] = []
	for id: String in sim.sessions.values():
		if not sim.fallen.has(id):
			players.append({"id": id, "point": point(sim.data.players[id])})
	for camp: Dictionary in sim.data.rescue_camps.values():
		if camp.guards.is_empty():
			continue
		var center := point(camp)
		var nearby := players.filter(func(player: Dictionary) -> bool:
			return center.distance_squared_to(player.point) <= CAMP_ACTIVE_RANGE * CAMP_ACTIVE_RANGE)
		for id: String in camp.guards:
			advance_enemy(sim, id, sim.data.bandits[id], center, nearby)

func advance_enemy(sim: RefCounted, id: String, enemy: Dictionary, center: Vector2, players: Array) -> void:
	if sim.is_pinned(id):
		return
	var origin := point(enemy)
	var speed: float = sim.snow_speed(id, Rules.BANDIT_SPEED)
	# Whoever already fights does not lose a hero that sits down.
	var alert: bool = enemy.state in ["chase", "attack"]
	var targets := players.filter(func(player: Dictionary) -> bool:
		return sim.clock >= float(sim.intents[player.id].get("grace_until", 0.0)) \
			and center.distance_squared_to(player.point) <= CAMP_LEASH * CAMP_LEASH \
			and origin.distance_squared_to(player.point) <= ALERT_RANGE * ALERT_RANGE \
			and (alert or sim.notices(player.id, origin.distance_to(player.point), ALERT_RANGE)))
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return origin.distance_squared_to(a.point) < origin.distance_squared_to(b.point))
	for target: Dictionary in targets:
		var where: Vector2 = target.point
		if sim.in_melee_range(origin, where, where - origin):
			sim.raid.forget_actor_route(id)
			enemy.state = "attack"
			Raid.face(enemy, where - origin)
			if sim.clock >= float(enemy.attack_at):
				enemy.attack_at = sim.clock + Rules.BANDIT_SWING_INTERVAL
				enemy.swing_until = sim.clock + 0.38
				var guard_factor: float = sim.Clans.bonus(sim.clan_of(sim.settlement_owner(target.id)), "raid_damage")
				sim.damage_player(target.id, float(ENEMIES[enemy.variant].damage) * guard_factor)
			return
		if sim.raid.move_actor(sim, id, enemy, sim.standing_cell(where), speed, Rules.SIM_STEP, true):
			enemy.state = "chase"
			return
	var post: Vector2i = sim.standing_cell(Vector2(int(enemy.base_x), int(enemy.base_y)))
	if origin.distance_squared_to(Vector2(post)) > 0.25 \
			and sim.raid.move_actor(sim, id, enemy, post, speed, Rules.SIM_STEP):
		enemy.state = "advance"
	else:
		enemy.state = "waiting"

func public_captive(captive: Dictionary) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var camp: Dictionary = sim.data.rescue_camps[captive.camp_id]
	return {"x": captive.x, "y": captive.y, "camp_id": captive.camp_id, "name": captive.name,
		"owner": captive.owner, "remaining": camp.guards.size()}

func overview(origin: Vector2, mark_range := CAMP_MARK_RANGE) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var camps := {}
	for id: String in sim.data.rescue_camps:
		var camp: Dictionary = sim.data.rescue_camps[id]
		if not camp.captives.is_empty() and point(camp).distance_squared_to(origin) <= mark_range * mark_range:
			camps[id] = {"x": camp.x, "y": camp.y, "remaining": camp.guards.size(), "captives": camp.captives.size(),
				"fire_position": _fire_position(sim, camp)}
	return camps

func has_nearby_fire(position: Vector2, radius: float) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var max_distance := radius + 1.0
	for camp: Dictionary in sim.data.rescue_camps.values():
		if camp.captives.is_empty() or point(camp).distance_squared_to(position) > max_distance * max_distance:
			continue
		if _fire_position(sim, camp).distance_squared_to(position) <= radius * radius:
			return true
	return false

static func _fire_position(sim: RefCounted, camp: Dictionary) -> Vector2:
	var center := point(camp)
	for offset: Vector2i in FIRE_OFFSETS:
		var cell := Vector2i(center.round()) + offset
		if not sim.world.is_walkable(cell) or sim.footprint.has(cell) or not sim.world.resource_at(cell).is_empty():
			continue
		var captive_here := false
		for id: String in camp.captives:
			var captive: Dictionary = sim.data.captives.get(id, {})
			if not captive.is_empty() and point(captive).distance_squared_to(Vector2(cell)) < 0.4:
				captive_here = true
				break
		if not captive_here:
			return Vector2(cell)
	return center + Vector2(-0.62, -0.52)

static func camp_score(cell: Vector2i, depth: int, seed_value: int) -> int:
	return absi(depth - 15) * 12 + posmod(hash([seed_value, cell]), 43)

static func empty_ground(sim: RefCounted, cell: Vector2i) -> bool:
	return open_cell(sim, cell) and sim.world.resource_at(cell).is_empty()

static func open_cell(sim: RefCounted, cell: Vector2i) -> bool:
	return not sim.navigation_blockers().has(cell) and sim.can_move(Vector2(cell))

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))
