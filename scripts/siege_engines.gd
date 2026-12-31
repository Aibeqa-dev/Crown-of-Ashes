extends RefCounted
## Siege engines of the barbarians: a ram that breaks gates and a Siege Hewer that shells the village.
## An engine is a member of the raid like a raider, but raiders have to push it. Without a crew it stands still.
## The server runs the engines and the stones in the air, the client reads names, looks and tips.

const Clans = preload("res://scripts/clans.gd")
const Scenarios = preload("res://scripts/raid_scenarios.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const KINDS := {
	"ram": {
		"ru": "Таран «Зубр»", "en": "Aurochs Ram",
		"omen_ru": "Слышен скрип колёс: Серые Плащи тащат таран к воротам.",
		"omen_en": "Wheels creak in the distance: the Greycloaks are dragging a ram to the gates.",
		"tip_ru": "Рубите таран топором или перебейте тех, кто его толкает", "tip_en": "Chop the ram with an axe or kill those who push it",
		"broken_ru": "Таран разбит!", "broken_en": "The ram is broken!",
		"from": 2, "second": 7, "health": 340.0, "speed": 1.0, "interval": 2.6, "wall": 26.0, "wreck": 14.0,
		# Where the crew walks: to the side and ahead of the middle.
		"slots": [Vector2(-0.66, -0.12), Vector2(0.66, -0.12)],
		"loot": {"wood": 8, "rope": 2, "iron_ingot": 1},
	},
	"catapult": {
		"ru": "Камнемёт «Осадник»", "en": "Siege Hewer",
		"omen_ru": "За холмом стучат топоры: Серые Плащи собирают камнемёт.",
		"omen_en": "Axes knock behind the hill: the Greycloaks are building a Siege Hewer.",
		"tip_ru": "Она бьёт издалека: выйдите за стены и сломайте её", "tip_en": "It strikes from afar: leave the walls and break it",
		"broken_ru": "Камнемёт разрушен!", "broken_en": "The Siege Hewer is broken!",
		"from": 3, "second": 9, "health": 240.0, "speed": 0.85, "interval": 9.0, "wreck": 20.0, "power": 30.0, "radius": 1.5,
		"slots": [Vector2(-0.52, -0.95), Vector2(0.52, -0.95)],
		"loot": {"wood": 6, "rope": 4, "stone": 6},
	},
}
## The Siege Hewer rolls until it is this close to its goal, and throws at most so far.
const SIEGE_RANGE := 11.0
const THROW_RANGE := 14.0
const THROW_NEAR := 4.0
## A stone is this long in the air, and the ground shows where it lands.
const FLIGHT := 2.2
const SETUP_SECONDS := 4.0
const HERO_SHARE := 0.4
const SWING_SECONDS := 0.5
const RAM_REACH := 0.8
const ARRIVAL_DISTANCE := 17.0
const ARRIVAL_SEARCH := 1500
## On the way to the village an engine rolls faster than among the houses.
const ROAD_PACE := 1.8
const CREW := 2
const LONE_PACE := 0.6
const CREW_REACH := 1.7
const CREW_SPEED := 2.6
## A crew fights only those who come this close and does not run after anybody.
const CREW_GUARD := 3.0
const RECRUIT_RADIUS := 16.0
const RECRUIT_SECONDS := 1.0
const PLAN_SECONDS := 1.0
## An engine that finds no way for so long is left behind.
const STUCK_SECONDS := 15.0
## More than any engine withstands.
const COLLAPSE := 1000000.0
const AXE_BONUS := 2.0
const ARROW_SHARE := 0.35

static func is_engine(variant: Variant) -> bool:
	return variant is String and KINDS.has(variant)

static func text(variant: String, field: String, language: String) -> String:
	return str(Clans.text(KINDS.get(variant, {}), field, language))

## Engines of the raid of this strength.
static func train(wave: int, scenario := "") -> Array[String]:
	var found: Array[String] = []
	for kind: String in KINDS:
		for from: String in ["from", "second"]:
			if wave >= int(KINDS[kind][from]):
				found.append(kind)
	found.append_array(Scenarios.extra_engines(wave, scenario))
	return found

## Axes cut the wood quickly, arrows only stick in it.
static func factor(variant: Variant, tool: String, ranged := false) -> float:
	if not is_engine(variant):
		return 1.0
	if ranged:
		return ARROW_SHARE
	return AXE_BONUS if tool == "axe" else 1.0

## Brings the engines along with a raid that has just spawned. Its last warriors push them.
static func arrive(raids: RefCounted, sim: RefCounted, raid: Dictionary) -> void:
	var wave := int(raid.get("wave", 1))
	var growth: float = raids.Rules.Difficulty.health_multiplier(wave)
	var hands := warriors(raids, sim, raid)
	var serial := int(raid.get("serial", 1))
	var kinds := train(wave, str(raid.get("scenario", "")))
	if kinds.is_empty() or hands.is_empty():
		return
	var places := _far_places(raids, sim, raid, sim.data.bandits[hands.back()], kinds.size())
	# A small group gives every engine one raider first.
	var crews := kinds.map(func(_kind: String) -> Array: return [])
	for _round in CREW:
		for crew: Array in crews:
			if not hands.is_empty():
				crew.append(hands.pop_back())
	for index in kinds.size():
		var kind := kinds[index]
		var crew: Array = crews[index]
		if crew.is_empty():
			return
		var first: Dictionary = sim.data.bandits[crew[0]]
		if not places.is_empty():
			var place: Vector2i = places.pop_front()
			for hand: String in crew:
				sim.data.bandits[hand].x = place.x
				sim.data.bandits[hand].y = place.y
		var health := roundf(float(KINDS[kind].health) * growth)
		var id := "engine_%d_%s_%d" % [serial, kind, sim.data.bandits.size()]
		sim.data.bandits[id] = {"raid_id": raid.id, "variant": kind, "x": first.x, "y": first.y, "health": health, "max_health": health,
			"held_item": "", "state": "waiting", "swing_until": 0.0, "attack_at": sim.clock, "moved_at": sim.clock,
			"facing_x": first.facing_x, "facing_y": first.facing_y}
		for hand: String in crew:
			sim.data.bandits[hand].crew = id

## Open ground farther from the village than the other raiders, so that the defenders have time to ride out.
## Every place has a way to the raiders that is wide enough for the wheels.
static func _far_places(raids: RefCounted, sim: RefCounted, raid: Dictionary, first: Dictionary, count: int) -> Array[Vector2i]:
	var center: Vector2 = raids.siege_origin(sim, raid)
	var farthest := maxf(ARRIVAL_DISTANCE, raids.point(first).distance_to(center)) + 8.0
	var viewers: Array[Vector3i] = raids.March.watchers(sim)
	var start := Vector2i(raids.point(first).round())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var found: Array[Vector2i] = []
	var head := 0
	while head < queue.size() and head < ARRIVAL_SEARCH and found.size() < count:
		var cell := queue[head]
		head += 1
		if Vector2(cell).distance_to(center) >= ARRIVAL_DISTANCE and not raids.March.Fog.is_in_sight(cell, viewers) and found.all(func(other: Vector2i) -> bool: return other.distance_squared_to(cell) >= 9):
			found.append(cell)
		for side: Vector2i in Placement.World.DIRECTIONS:
			var next := cell + side
			if not seen.has(next) and raids.dry_cell(sim, next) and not sim.is_obstacle(next) and Vector2(next).distance_to(center) <= farthest:
				seen[next] = true
				queue.append(next)
	return found

## Raiders on foot who can push an engine: everybody but the leaders and those with a trade of their own.
static func warriors(raids: RefCounted, sim: RefCounted, raid: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for id: String in raids.living_ids(sim, raid.id):
		var variant: Variant = sim.data.bandits[id].get("variant", "")
		if not is_engine(variant) and not raids.Bosses.is_boss(variant) and not raids.Warriors.is_special(variant):
			found.append(id)
	return found

static func summary(sim: RefCounted, living: Array[String]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id in living:
		var engine: Dictionary = sim.data.bandits[id]
		if is_engine(engine.get("variant", "")):
			found.append({"id": id, "variant": engine.variant, "health": engine.health, "max_health": engine.max_health, "x": engine.x, "y": engine.y})
	return found

## Nobody is left to push the engines, so they fall apart. Returns true when that ended the raid.
static func abandon(raids: RefCounted, sim: RefCounted, living: Array[String]) -> bool:
	if living.any(func(id: String) -> bool: return not is_engine(sim.data.bandits[id].get("variant", ""))):
		return false
	for id in living:
		raids.hit(id, COLLAPSE, raids.point(sim.data.bandits[id]), true)
	return true

## A raider of a crew stays with the engine. Returns true while that replaces the ordinary fight for this step.
static func serve(raids: RefCounted, sim: RefCounted, id: String, bandit: Dictionary, targets: Array[Dictionary]) -> bool:
	if not bandit.has("crew"):
		return false
	var engine: Dictionary = sim.data.bandits.get(bandit.crew, {})
	if engine.is_empty():
		bandit.erase("crew")
		return false
	if not targets.is_empty() and raids.point(bandit).distance_to(targets[0].position) <= CREW_GUARD:
		return false
	# A crew in a drift first gets out of it.
	if sim.is_prone(id):
		return false
	var place: Vector2 = raids.point(bandit)
	var middle: Vector2 = raids.point(engine)
	if place.distance_to(middle) > CREW_REACH:
		if raids.move_actor(sim, id, bandit, Vector2i(middle.round()), sim.snow_speed(id, CREW_SPEED), raids.Rules.SIM_STEP, true):
			bandit.state = "chase"
			return true
		return false
	raids.forget_actor_route(id)
	var spot := _slot(raids, sim, id, bandit, engine)
	# A pit or a jaw trap keeps hold of whoever pushes, and tar slows him down.
	var next := place.move_toward(spot, CREW_SPEED * float(sim.traps.pace(id)) * float(raids.Rules.SIM_STEP))
	if raids.open_cell(sim, Vector2i(next.round())):
		bandit.x = next.x
		bandit.y = next.y
	raids.face(bandit, Vector2(engine.facing_x, engine.facing_y))
	bandit.state = "advance"
	return true

static func _slot(raids: RefCounted, sim: RefCounted, id: String, bandit: Dictionary, engine: Dictionary) -> Vector2:
	var ahead := Vector2(engine.facing_x, engine.facing_y)
	var middle: Vector2 = raids.point(engine)
	var slots: Array = KINDS[engine.variant].slots
	var mates := crew(sim, bandit.crew)
	var slot: Vector2 = slots[maxi(0, mates.find(id)) % slots.size()]
	for share: float in [1.0, 0.5]:
		var spot := middle + ahead * slot.y + ahead.orthogonal() * slot.x * share
		if raids.open_cell(sim, Vector2i(spot.round())):
			return spot
	return middle

static func crew(sim: RefCounted, engine_id: String) -> Array[String]:
	var found: Array[String] = []
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.get("crew", "") == engine_id and float(bandit.health) > 0.0:
			found.append(id)
	return found

static func advance(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, engine: Dictionary) -> void:
	var mates := crew(sim, id)
	if mates.size() < CREW and sim.clock >= float(engine.get("recruit_at", 0.0)):
		engine.recruit_at = sim.clock + RECRUIT_SECONDS
		_recruit(raids, sim, raid, id, engine)
	var hands := mates.filter(func(mate: String) -> bool:
		return not sim.is_prone(mate) and sim.traps.pace(mate) > 0.0 and raids.point(sim.data.bandits[mate]).distance_to(raids.point(engine)) <= CREW_REACH).size()
	if hands == 0:
		engine.state = "waiting"
		# Standing without a crew is not the same as finding no way.
		engine.moved_at = sim.clock
		return
	var speed := float(KINDS[engine.variant].speed) * (1.0 if hands >= CREW else LONE_PACE)
	if raids.march.is_running(raids, anchor, id, engine, ARRIVAL_DISTANCE) and raids.march.advance(raids, sim, raid, anchor, id, engine, sim.snow_speed(id, speed * ROAD_PACE)):
		engine.state = "advance"
		engine.moved_at = sim.clock
		engine.attack_at = sim.clock + SETUP_SECONDS
		return
	var busy := _batter(raids, sim, raid, anchor, id, engine, speed) if engine.variant == "ram" \
		else _shell(raids, sim, raid, anchor, id, engine, speed)
	if busy:
		engine.moved_at = sim.clock
		return
	engine.state = "waiting"
	if sim.clock - float(engine.get("moved_at", sim.clock)) >= STUCK_SECONDS:
		sim.data.bandits.erase(id)
		raids.forget_actor_route(id)

static func _recruit(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, engine: Dictionary) -> void:
	var best := RECRUIT_RADIUS
	var chosen := ""
	for other in warriors(raids, sim, raid):
		var bandit: Dictionary = sim.data.bandits[other]
		var distance: float = raids.point(bandit).distance_to(raids.point(engine))
		if not bandit.has("crew") and distance < best:
			best = distance
			chosen = other
	if not chosen.is_empty():
		sim.data.bandits[chosen].crew = id
		raids.forget_actor_route(chosen)

static func _batter(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, engine: Dictionary, speed: float) -> bool:
	var origin: Vector2 = raids.point(engine)
	var plan: Dictionary = raids.siege_plan(id)
	var building: Dictionary = sim.data.buildings.get(plan.get("target", ""), {})
	if not raids.local_structure(sim, raid.owner, anchor, building) or Placement.gate_open(building):
		if sim.clock < float(plan.get("plan_at", 0.0)):
			return false
		plan = _choose_wall(raids, sim, raid, anchor, origin)
		plan.plan_at = sim.clock + PLAN_SECONDS
		raids.keep_siege_plan(id, plan)
		building = sim.data.buildings.get(plan.get("target", ""), {})
		if building.is_empty():
			return false
	var aim: Vector2 = sim.building_attack_point(origin, building)
	if origin.distance_to(aim) <= RAM_REACH and raids.can_strike_structure(sim, origin, building):
		engine.state = "attack"
		raids.face(engine, aim - origin)
		if sim.clock >= float(engine.attack_at):
			engine.attack_at = sim.clock + float(KINDS.ram.interval)
			engine.swing_until = sim.clock + SWING_SECONDS
			sim.emit_world_sound("ram-hit", aim)
			var power: float = KINDS.ram.wall if Placement.is_fence(building.type) else KINDS.ram.wreck
			sim.npc_attack_building(origin, plan.target, power * Clans.bonus(sim.clan_of(raid.owner), "structure_damage"))
		return true
	if raids.follow_path(sim, engine, plan.get("path", []), sim.snow_speed(id, speed), raids.Rules.SIM_STEP):
		engine.state = "advance"
		return true
	# Something closed the way, so think again.
	raids.keep_siege_plan(id, {"plan_at": plan.get("plan_at", 0.0)})
	return false

## The nearest closed gate that the ram can drive up to, then whatever stands between it and the goal of the raid.
static func _choose_wall(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, origin: Vector2) -> Dictionary:
	var gates: Array[String] = []
	for id: String in sim.by_owner.get(raid.owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if Placement.is_gate(building) and not Placement.gate_open(building) and raids.local_structure(sim, raid.owner, anchor, building):
			gates.append(id)
	gates.sort_custom(func(a: String, b: String) -> bool:
		return origin.distance_squared_to(raids.point(sim.data.buildings[a])) < origin.distance_squared_to(raids.point(sim.data.buildings[b])))
	var targets: Array = gates.slice(0, 3)
	var planned: Dictionary = raids.plan_attack(sim, raid.owner, anchor, raid.target, origin, true)
	if planned.has("target"):
		targets.append(planned.target)
	for target: String in targets:
		var way: Dictionary = raids.path_to_structure(sim, Vector2i(origin.round()), sim.data.buildings[target], sim.navigation_blockers(), false, true)
		if not way.is_empty():
			way.target = target
			return way
	return {}

static func _shell(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, engine: Dictionary, speed: float) -> bool:
	var origin: Vector2 = raids.point(engine)
	var goal: Dictionary = sim.data.buildings.get(raid.target, {})
	if goal.is_empty():
		return false
	if origin.distance_to(raids.point(goal)) > SIEGE_RANGE:
		var plan: Dictionary = raids.siege_plan(id)
		if plan.get("target", "") != raid.target or plan.get("path", []).is_empty():
			if sim.clock >= float(plan.get("plan_at", 0.0)):
				plan = raids.plan_attack(sim, raid.owner, anchor, raid.target, origin, true).duplicate()
				# A breach on the way does not matter: the catapult stops before it.
				plan.target = raid.target
				plan.plan_at = sim.clock + PLAN_SECONDS
				raids.keep_siege_plan(id, plan)
		if raids.follow_path(sim, engine, plan.get("path", []), sim.snow_speed(id, speed), raids.Rules.SIM_STEP):
			engine.state = "advance"
			engine.attack_at = sim.clock + SETUP_SECONDS
			return true
		plan.path = []
		if origin.distance_to(raids.point(goal)) > THROW_RANGE:
			return false
	engine.state = "attack"
	if sim.clock >= float(engine.attack_at):
		var spot := _aim(raids, sim, raid, anchor, origin)
		if spot == Vector2.INF:
			return true
		engine.attack_at = sim.clock + float(KINDS.catapult.interval)
		engine.swing_until = sim.clock + SWING_SECONDS
		raids.face(engine, spot - origin)
		sim.emit_world_sound("catapult-shot", origin)
		raid.get_or_add("stones", []).append({"id": "%s@%.2f" % [id, sim.clock], "move": "stone", "at": sim.clock + FLIGHT, "wind": FLIGHT,
			"radius": KINDS.catapult.radius, "from": [origin.x, origin.y], "spots": [[spot.x, spot.y]], "power": KINDS.catapult.power, "wreck": KINDS.catapult.wreck})
	return true

## Mostly a building of the village, sometimes a hero in the open. Walls and gates are left to the ram.
static func _aim(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, origin: Vector2) -> Vector2:
	var fits := func(spot: Vector2) -> bool:
		var distance := spot.distance_to(origin)
		return distance >= THROW_NEAR and distance <= THROW_RANGE
	var heroes: Array[Vector2] = []
	for id: String in sim.sessions.values():
		var spot: Vector2 = raids.point(sim.data.players[id])
		if float(sim.data.players[id].health) > 0.0 and sim.clock >= float(sim.intents.get(id, {}).get("grace_until", 0.0)) and fits.call(spot):
			heroes.append(spot)
	var houses: Array[Vector2] = []
	for id: String in raids.siege_objectives(sim, raid.owner, anchor, origin):
		var building: Dictionary = sim.data.buildings[id]
		# The middle of a wide building lies between its cells.
		var spot: Vector2 = raids.point(building) + Vector2(Placement.size_of(building) - Vector2i.ONE) * 0.5
		if fits.call(spot):
			houses.append(spot)
	var pool := heroes if not heroes.is_empty() and (houses.is_empty() or sim._combat_rng.randf() < HERO_SHARE) else houses
	return Vector2.INF if pool.is_empty() else pool[sim._combat_rng.randi_range(0, pool.size() - 1)]

## Stones fly on even when their catapult is already broken.
static func advance_stones(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2) -> void:
	var stones: Array = raid.get("stones", [])
	for index in range(stones.size() - 1, -1, -1):
		var stone: Dictionary = stones[index]
		if sim.clock < float(stone.at):
			continue
		stones.remove_at(index)
		var spot := Vector2(stone.spots[0][0], stone.spots[0][1])
		var radius := float(stone.radius)
		sim.emit_world_sound("stone-break", spot)
		Traces.leave(sim, Traces.CRATER, spot)
		for id: String in sim.sessions.values():
			if sim.data.players.has(id) and raids.point(sim.data.players[id]).distance_to(spot) <= radius:
				sim.damage_player(id, float(stone.power) * Clans.bonus(sim.clan_of(sim.settlement_owner(id)), "raid_damage"))
		for npc: Dictionary in sim.data.npcs.values():
			if npc.get("arrived", true) and raids.is_guard(npc) and raids.point(npc).distance_to(spot) <= radius:
				raids.damage_guard(sim, npc, float(stone.power))
		for id: String in sim.by_owner.get(raid.owner, []).duplicate():
			var building: Dictionary = sim.data.buildings.get(id, {})
			if raids.local_structure(sim, raid.owner, anchor, building) and sim.building_attack_point(spot, building).distance_to(spot) <= radius * 0.6:
				sim.ruins._damage_building(id, float(stone.wreck) * Clans.bonus(sim.clan_of(raid.owner), "structure_damage"))
