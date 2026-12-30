extends RefCounted

const March = preload("res://scripts/raid_march.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Traps = preload("res://scripts/trap_system.gd")

const SUPPORT_RADIUS := 6.0
const DRAWN_AXES := ["axe", "war_axe", "maul", "hammer", "cleaver", "raid_axe"]
const SIDES := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const LADDER_HP := 72.0
const CLIMB_TIME := 1.6

static func enraged(enemy: Dictionary) -> bool:
	return enemy.get("variant") == "berserker" and float(enemy.health) < float(enemy.max_health) * 0.4

static func attack_interval(enemy: Dictionary, interval: float) -> float:
	return interval * 0.64 if enraged(enemy) else interval

static func incoming_damage(sim: RefCounted, enemy: Dictionary, damage: float, weapon: String) -> float:
	var result := damage
	if enemy.get("variant") == "armored":
		if weapon == "bow":
			result *= 0.52
		elif weapon in DRAWN_AXES:
			result *= 1.25
	if enemy.get("variant") == "berserker":
		result *= 1.1
	if sim.data.bandits.has(enemy.get("banner_aura", "")):
		result *= 0.8
	return result

static func pace(sim: RefCounted, enemy: Dictionary) -> float:
	return 1.24 if sim.data.bandits.has(enemy.get("drum_aura", "")) else 1.0

static func update_auras(raids: RefCounted, sim: RefCounted, ids: Array[String]) -> void:
	var banners: Array[String] = []
	var drummers: Array[String] = []
	for id in ids:
		var enemy: Dictionary = sim.data.bandits[id]
		enemy.erase("banner_aura")
		enemy.erase("drum_aura")
		if sim.is_pinned(id):
			continue
		if enemy.get("variant", "") == "standard_bearer":
			banners.append(id)
		elif enemy.get("variant", "") == "drummer":
			drummers.append(id)
			if sim.clock >= float(enemy.get("next_drum", 0.0)):
				enemy.next_drum = sim.clock + 3.5
				sim.emit_world_sound("raid-drum", raids.point(enemy))
	if banners.is_empty() and drummers.is_empty():
		return
	for id in ids:
		var enemy: Dictionary = sim.data.bandits[id]
		if raids.Engines.is_engine(enemy.get("variant", "")):
			continue
		for kind: Array in [["banner_aura", banners], ["drum_aura", drummers]]:
			for source: String in kind[1]:
				if source != id and raids.point(enemy).distance_squared_to(raids.point(sim.data.bandits[source])) <= SUPPORT_RADIUS ** 2:
					enemy[kind[0]] = source
					break

static func sap(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, enemy: Dictionary) -> bool:
	if sim.clock < float(enemy.get("sapper_retry", 0.0)):
		return false
	var origin: Vector2 = raids.point(enemy)
	var work: Dictionary = enemy.get("disarm", {})
	if not work.is_empty():
		var trap: Dictionary = sim.data.buildings.get(work.target, {})
		if not _is_armed(trap) or origin.distance_to(raids.point(trap)) > 1.5:
			enemy.erase("disarm")
			return false
		enemy.state = "aim"
		if sim.clock >= float(work.at):
			trap.sprung = true
			trap.hp = Traps.SPENT
			enemy.erase("disarm")
			enemy.sapper_retry = sim.clock + 2.0
			sim.emit_world_sound("trap-set", raids.point(trap))
		return true
	enemy.sapper_retry = sim.clock + 0.40
	var nearest := 2.1
	var chosen := ""
	for target: String in sim.by_owner.get(raid.owner, []):
		var trap: Dictionary = sim.data.buildings[target]
		if _is_armed(trap):
			var distance: float = origin.distance_to(raids.point(trap))
			if distance < nearest:
				chosen = target
				nearest = distance
	if chosen.is_empty():
		return false
	var point: Vector2 = raids.point(sim.data.buildings[chosen])
	if nearest > 1.45:
		var beside := Vector2i(origin.round())
		var best := origin.distance_squared_to(point)
		for side: Vector2i in SIDES:
			var tile := Vector2i(point.round()) + side
			var distance := origin.distance_squared_to(Vector2(tile))
			if raids.open_cell(sim, tile) and distance < best:
				beside = tile
				best = distance
		if beside != Vector2i(origin.round()):
			return raids.move_actor(sim, id, enemy, beside, 1.8, raids.Rules.SIM_STEP)
		return false
	enemy.disarm = {"target": chosen, "at": sim.clock + 1.25}
	enemy.erase("sapper_retry")
	enemy.state = "aim"
	raids.face(enemy, point - origin)
	return true

static func _is_armed(trap: Dictionary) -> bool:
	return trap.get("type") in [Traps.PIT, Traps.JAWS, Traps.LOGS, Traps.STAKES] and not trap.has("sprung") and float(trap.get("progress", 0.0)) >= 100.0

static func handle_ladders(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, enemy: Dictionary) -> bool:
	var ladders: Dictionary = raid.get("ladders", {})
	var using: String = enemy.get("climb_wall", "")
	if not using.is_empty():
		var active: Dictionary = ladders.get(using, {})
		if active.is_empty() or not sim.data.buildings.has(using):
			enemy.erase("climb_wall")
			enemy.erase("climb_until")
			return false
		if sim.clock >= float(enemy.climb_until):
			var exit := Vector2i(int(active.in_x), int(active.in_y))
			if raids.open_cell(sim, exit):
				enemy.x = float(exit.x)
				enemy.y = float(exit.y)
				raids.forget_actor_route(id)
			enemy.erase("climb_wall")
			enemy.erase("climb_until")
		return true
	var origin: Vector2 = raids.point(enemy)
	for target: String in ladders:
		var ladder: Dictionary = ladders[target]
		var outer := Vector2(float(ladder.x), float(ladder.y))
		var inner := Vector2i(int(ladder.in_x), int(ladder.in_y))
		if origin.distance_squared_to(outer) > 0.72 or not sim.data.buildings.has(target) or not raids.open_cell(sim, inner):
			continue
		var queued := func(other: String) -> bool: return sim.data.bandits[other].get("climb_wall") == target
		if sim.data.bandits.keys().any(queued):
			return false
		enemy.climb_wall = target
		enemy.climb_until = sim.clock + CLIMB_TIME
		enemy.state = "climb"
		raids.face(enemy, Vector2(inner) - origin)
		return true
	if enemy.get("variant") != "ladderman" or enemy.has("placed_ladder") or sim.clock < float(enemy.get("ladder_retry", 0.0)):
		return false
	enemy.ladder_retry = sim.clock + 0.45
	for wall in sim.by_owner.get(raid.owner, []):
		var fence: Dictionary = sim.data.buildings[wall]
		if not Placement.is_fence(fence.type) or Placement.is_gate(fence) or ladders.has(wall) or float(fence.progress) < 100.0:
			continue
		var tile := Vector2i(raids.point(fence).round())
		if Vector2(tile).distance_squared_to(origin) > 12.25:
			continue
		var axis := March.direction_of(Vector2i((origin - Vector2(tile)).round()))
		if axis == Vector2i.ZERO:
			continue
		var outer := tile + axis
		var inner := tile - axis
		if not raids.open_cell(sim, outer) or not raids.open_cell(sim, inner):
			continue
		if origin.distance_to(Vector2(outer)) > 0.58:
			return raids.move_actor(sim, id, enemy, outer, 1.7, raids.Rules.SIM_STEP)
		if not enemy.has("ladder_work"):
			enemy.ladder_work = sim.clock + 1.0
		if sim.clock >= float(enemy.ladder_work):
			ladders[wall] = {"hp": LADDER_HP, "x": outer.x, "y": outer.y, "in_x": inner.x, "in_y": inner.y}
			raid.ladders = ladders
			enemy.placed_ladder = true
			enemy.erase("ladder_work")
			sim.emit_world_sound("construction-complete", Vector2(outer))
		enemy.state = "aim"
		return true
	return false

static func hit_ladder(sim: RefCounted, raid: Dictionary, player: Dictionary, building: String) -> String:
	var ladder: Dictionary = raid.get("ladders", {}).get(building, {})
	if raid.state != "active" or ladder.is_empty() or sim.position(player).distance_to(Vector2(ladder.x, ladder.y)) > 2.2:
		return "denied"
	ladder.hp = maxf(0.0, float(ladder.hp) - 24.0)
	sim.emit_world_sound("wood-chop", Vector2(ladder.x, ladder.y))
	if float(ladder.hp) <= 0.0:
		raid.ladders.erase(building)
		return "ladder_broken"
	return "ladder_hit"
