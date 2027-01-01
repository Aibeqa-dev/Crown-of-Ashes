extends RefCounted
## Raiders with a trade of their own: a shieldman who has to be flanked, an arsonist who runs for the houses
## and a bowman who shoots over the fence. The server runs them, the client reads names, looks and tips.
## They take the places of ordinary raiders, so the raid does not become larger.

const Clans = preload("res://scripts/clans.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Tactics = preload("res://scripts/raid_tactics.gd")
const Finishers = preload("res://scripts/finishers.gd")
const KNIFE := "stone_knife"
const KINDS := {
	"shieldman": {
		"ru": "Железный заслон", "en": "Iron Bulwark",
		"omen_ru": "Дозорные заметили большие щиты.", "omen_en": "The lookouts have spotted large shields.",
		"tip_ru": "Бейте в спину или расколите щит, топором быстрее", "tip_en": "Strike him from behind or split the shield, an axe does it faster",
		# The first raid that brings one, how many raids until the next joins, and the most of them.
		"from": 2, "every": 3, "most": 3,
		"weapon": "stone_sword", "health": 78.0, "damage": 11.0, "structure": 1.0, "pace": 0.85,
		"loot": {"plank": 2, "iron_ingot": 1},
	},
	"arsonist": {
		"ru": "Сеятель искр", "en": "Sparkbearer",
		"omen_ru": "В темноте мелькают факелы.", "omen_en": "Torches flicker in the dark.",
		"tip_ru": "Бежит к домам с факелом, перехватите его первым", "tip_en": "Runs for the houses with a torch, stop him first",
		"from": 3, "every": 4, "most": 2,
		"weapon": "torch", "health": 38.0, "damage": 7.0, "structure": 0.6, "pace": 1.3,
		"loot": {"animal_fat": 1, "cloth": 1},
	},
	"bowman": {
		"ru": "Стрелок с кряжа", "en": "Ridge Archer",
		"omen_ru": "На опушке нашли чужие стрелы.", "omen_en": "Strange arrows were found at the edge of the forest.",
		"tip_ru": "Стреляет через забор: уходите с линии выстрела или выйдите к нему", "tip_en": "Shoots over the fence: step out of the line or go out to him",
		"from": 4, "every": 3, "most": 3,
		"weapon": "bow", "health": 36.0, "damage": 9.0, "structure": 0.6, "pace": 1.0,
		"loot": {"arrow": 5, "feather": 1},
	},
	"berserker": {
		"ru": "Костолом", "en": "Bonebreaker", "omen_ru": "К поселению приближается Костолом.", "omen_en": "Bonebreaker is approaching.",
		"tip_ru": "В ярости раненый бьёт быстрее", "tip_en": "A wounded berserker attacks faster",
		"from": 8, "every": 4, "most": 2, "weapon": "war_axe", "health": 74.0, "damage": 14.0,
		"structure": 1.25, "pace": 1.05, "loot": {"leather": 2},
	},
	"sapper": {
		"ru": "Петлерез", "en": "Snarecutter", "omen_ru": "К поселению приближается Петлерез.", "omen_en": "Snarecutter is approaching.",
		"tip_ru": "Обезвреживает капканы и ямы. Сбейте ему работу ударом", "tip_en": "Defuses jaws and pits. Interrupt his work with a hit",
		"from": 9, "every": 4, "most": 2, "weapon": "hammer", "health": 56.0, "damage": 8.0,
		"structure": 0.85, "pace": 1, "loot": {"rope": 2},
	},
	"armored": {
		"ru": "Стальная спина", "en": "Ironback", "omen_ru": "К поселению приближается Стальная спина.", "omen_en": "Ironback is approaching.",
		"tip_ru": "Броня держит стрелы. Используйте тяжёлое оружие", "tip_en": "Armor stops arrows. Use heavy weapons",
		"from": 10, "every": 4, "most": 3, "weapon": "maul", "health": 102.0, "damage": 15.0,
		"structure": 2.4, "pace": 0.7, "loot": {"iron_ingot": 2},
	},
	"standard_bearer": {
		"ru": "Страж штандарта", "en": "Standard guard", "omen_ru": "К поселению приближается Страж штандарта.", "omen_en": "Standard guard is approaching.",
		"tip_ru": "Его знамя уменьшает урон по соседним варварам", "tip_en": "His banner reduces damage to nearby raiders",
		"from": 11, "every": 5, "most": 1, "weapon": "iron_sword", "health": 60.0, "damage": 10.0,
		"structure": 1, "pace": 0.9, "loot": {"cloth": 2},
	},
	"drummer": {
		"ru": "Гулкий шаг", "en": "Drumstep", "omen_ru": "К поселению приближается Гулкий шаг.", "omen_en": "Drumstep is approaching.",
		"tip_ru": "Под бой барабана соседние варвары бегут быстрее", "tip_en": "Drums quicken nearby raiders",
		"from": 12, "every": 5, "most": 1, "weapon": "stone_knife", "health": 50.0, "damage": 8.0,
		"structure": 0.7, "pace": 0.95, "loot": {"leather": 2},
	},
	"ladderman": {
		"ru": "Стенной лазутчик", "en": "Wall climber", "omen_ru": "К поселению приближается Стенной лазутчик.", "omen_en": "Wall climber is approaching.",
		"tip_ru": "Ставит лестницу. Сломайте её, пока варвары не перелезли", "tip_en": "Raises a ladder. Break it before raiders climb over",
		"from": 13, "every": 4, "most": 2, "weapon": "axe", "health": 65.0, "damage": 10.0,
		"structure": 1, "pace": 0.92, "loot": {"wood": 2},
	},
}
## The shield covers this much to both sides, and lets through only a little.
const SHIELD_DOT := 0.35
const SHIELD_SHARE := 0.15
## He turns slowly behind the shield, so a single hero can run around him too.
const TURN_RATE := 1.75
const STRIKE_DOT := 0.60
const BLOCK_SHOWN := 0.35

const THROW_REACH := 3.8
const THROW_WIND := 1.1
const THROW_FLIGHT := 0.8
const THROW_WRECK := 8.0
const NEXT_TORCH := 9.0
const PLAN_SECONDS := 4.0
## A closed wall makes him hack at it with the others for so long before he looks for a way again.
const WALL_SECONDS := 2.5

const SHOT_REACH := 7.5
const SHOT_WIND := 0.9
const SHOT_REST := 2.4
const SHOT_POWER := 12.0
const ARROW_SPEED := 9.0
const HIT_RADIUS := 0.6
const TOO_NEAR := 2.6
const RETREAT_SECONDS := 1.0
const RETREAT_REST := 3.5
const HOLD_DISTANCE := 6.5
## A blow while he aims or swings the torch spoils the shot.
const SPOILED := 0.7

static func is_special(variant: Variant) -> bool:
	return variant is String and KINDS.has(variant)

static func text(variant: String, field: String, language: String) -> String:
	return str(Clans.text(KINDS.get(variant, {}), field, language))

## Raiders with a trade who come with the raid of this strength. When there is no room for all, the most numerous kind sends fewer.
static func party(wave: int, room := 1 << 30) -> Array[String]:
	var found: Array[String] = []
	for kind: String in KINDS:
		var from := int(KINDS[kind].from)
		if wave >= from:
			for _index in mini(int(KINDS[kind].most), 1 + floori(float(wave - from) / float(KINDS[kind].every))):
				found.append(kind)
	while found.size() > maxi(0, room):
		var crowded := found[0]
		for kind in found:
			if found.count(kind) > found.count(crowded):
				crowded = kind
		found.erase(crowded)
	return found

## Kinds that the settlement meets for the first time in this raid.
static func newcomers(wave: int) -> Array[String]:
	var found: Array[String] = []
	for kind: String in KINDS:
		if int(KINDS[kind].from) == wave:
			found.append(kind)
	return found

static func pace(bandit: Dictionary) -> float:
	if bandit.get("variant", "") == "shieldman" and not Finishers.has_shield(bandit):
		return 1.0
	return float(KINDS.get(bandit.get("variant", ""), {}).get("pace", 1.0))

## Runs what is special about the raider. Returns true while it replaces the ordinary fight for this step.
static func act(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, bandit: Dictionary, targets: Array[Dictionary]) -> bool:
	# Whoever lies in the snow has only the ordinary blow.
	if sim.is_prone(id):
		bandit.erase("aim")
		return false
	match str(bandit.variant):
		"shieldman": return _face_foe(raids, sim, bandit, targets)
		"arsonist": return _burn(raids, sim, raid, anchor, id, bandit)
		"bowman": return _shoot(raids, sim, raid, id, bandit, targets)
		"sapper": return Tactics.sap(raids, sim, raid, id, bandit)
	return false

# -- shieldman ----------------------------------------------------------------

## Keeps the turn of a shieldman slow, whatever the step has decided.
static func turn(bandit: Dictionary, before: Vector2, seconds: float) -> void:
	if not Finishers.has_shield(bandit) or before.length_squared() < 0.01:
		return
	var wanted := Vector2(bandit.facing_x, bandit.facing_y)
	var angle := clampf(before.angle_to(wanted), -TURN_RATE * seconds, TURN_RATE * seconds)
	var heading := before.normalized().rotated(angle)
	bandit.facing_x = heading.x
	bandit.facing_y = heading.y

static func _face_foe(raids: RefCounted, sim: RefCounted, bandit: Dictionary, targets: Array[Dictionary]) -> bool:
	if targets.is_empty() or not Finishers.has_shield(bandit):
		return false
	var origin: Vector2 = raids.point(bandit)
	var where: Vector2 = targets[0].position
	var ahead := Vector2(bandit.facing_x, bandit.facing_y)
	if not sim.in_melee_range(origin, where, where - origin) or ahead.dot((where - origin).normalized()) >= STRIKE_DOT:
		return false
	# Somebody stands beside or behind him: he has to turn before he can strike.
	raids.face(bandit, where - origin)
	bandit.state = "waiting"
	return true

## True when the shield stops a blow that comes from this place.
static func blocks(sim: RefCounted, id: String, bandit: Dictionary, from: Vector2) -> bool:
	if not Finishers.has_shield(bandit) or Finishers.kneels(bandit) or sim.is_prone(id):
		return false
	var offset := from - Vector2(float(bandit.x), float(bandit.y))
	# Fire, water and traps come from his own place.
	return offset.length() > 0.05 and Vector2(bandit.facing_x, bandit.facing_y).dot(offset.normalized()) >= SHIELD_DOT

## A wounded raider loses the aim.
static func hurt(sim: RefCounted, bandit: Dictionary) -> void:
	if bandit.erase("disarm"):
		bandit.sapper_retry = sim.clock + 1.5
	bandit.erase("ladder_work")
	if bandit.erase("aim"):
		bandit.attack_at = maxf(float(bandit.get("attack_at", 0.0)), sim.clock + SPOILED)

# -- arsonist -----------------------------------------------------------------

static func _burn(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, bandit: Dictionary) -> bool:
	var origin: Vector2 = raids.point(bandit)
	if bandit.has("aim"):
		var house: Dictionary = sim.data.buildings.get(bandit.aim.target, {})
		var id_of_house: String = bandit.aim.target
		if not _can_burn(raids, sim, raid, anchor, id_of_house):
			bandit.erase("aim")
			return true
		bandit.state = "aim"
		raids.face(bandit, _middle(raids, house) - origin)
		if sim.clock >= float(bandit.aim.at):
			bandit.erase("aim")
			bandit.swing_until = sim.clock + 0.38
			bandit.torch_at = sim.clock + NEXT_TORCH
			bandit.held_item = KNIFE
			raids.forget_actor_route(id)
			launch(sim, raid, id, "torch", origin, _middle(raids, house), THROW_FLIGHT, {"target": id_of_house})
		return true
	if sim.clock < float(bandit.get("torch_at", 0.0)) or sim.clock < float(bandit.get("wall_until", 0.0)):
		return false
	var plan: Dictionary = raids.siege_plan(id)
	if plan.get("objective", "") != "torch" or sim.clock >= float(plan.plan_at) or not _can_burn(raids, sim, raid, anchor, plan.get("house", "")):
		plan = _choose_house(raids, sim, raid, anchor, origin)
		if plan.is_empty():
			# Nothing is left to burn, so he fights like the others.
			bandit.held_item = KNIFE
			bandit.torch_at = sim.clock + NEXT_TORCH
			return false
		plan.objective = "torch"
		plan.plan_at = sim.clock + PLAN_SECONDS
		raids.keep_siege_plan(id, plan)
	bandit.held_item = "torch"
	var goal: Dictionary = sim.data.buildings[plan.house]
	if sim.building_attack_point(origin, goal).distance_to(origin) <= THROW_REACH:
		if sim.clock < float(bandit.get("attack_at", 0.0)):
			raids.face(bandit, _middle(raids, goal) - origin)
			bandit.state = "waiting"
			return true
		bandit.aim = {"at": sim.clock + THROW_WIND, "wind": THROW_WIND, "target": plan.house}
		bandit.state = "aim"
		return true
	if raids.follow_path(sim, bandit, plan.path, sim.snow_speed(id, raids.Rules.BANDIT_SPEED * Bosses.pace(sim, bandit) * pace(bandit)), raids.Rules.SIM_STEP):
		bandit.state = "chase"
		return true
	bandit.wall_until = sim.clock + WALL_SECONDS
	raids.forget_actor_route(id)
	return false

static func _choose_house(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, origin: Vector2) -> Dictionary:
	for house: String in raids.siege_objectives(sim, raid.owner, anchor, origin):
		if not _can_burn(raids, sim, raid, anchor, house) or raid.get("missiles", []).any(func(missile: Dictionary) -> bool: return missile.get("target", "") == house):
			continue
		var plan: Dictionary = raids.plan_attack(sim, raid.owner, anchor, house, origin)
		if plan.is_empty():
			continue
		var path: Array = plan.path
		if path.is_empty() and plan.get("breach", false):
			# The others strike a wall from two cells away. He goes up to it, to throw over it.
			path = raids.path_to_structure(sim, Vector2i(origin.round()), sim.data.buildings[plan.target], sim.navigation_blockers()).get("path", [])
			if path.size() == 1 and origin.is_equal_approx(Vector2(path[0])):
				path = []
		return {"house": house, "path": path}
	return {}

static func _can_burn(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String) -> bool:
	var building: Dictionary = sim.data.buildings.get(id, {})
	return raids.local_structure(sim, raid.owner, anchor, building) and not Placement.is_fence(building.type) and sim.storms.can_ignite(sim, id)

static func _middle(raids: RefCounted, building: Dictionary) -> Vector2:
	return raids.point(building) + Vector2(Placement.size_of(building) - Vector2i.ONE) * 0.5

# -- bowman -------------------------------------------------------------------

static func _shoot(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, bandit: Dictionary, targets: Array[Dictionary]) -> bool:
	var origin: Vector2 = raids.point(bandit)
	if bandit.has("aim"):
		for target in targets:
			if target.id == bandit.aim.target:
				raids.face(bandit, target.position - origin)
				bandit.state = "aim"
				if sim.clock >= float(bandit.aim.at):
					bandit.erase("aim")
					_loose(sim, raid, id, bandit, origin, target.position)
				return true
		bandit.erase("aim")
	if not targets.is_empty():
		bandit.held_item = "bow"
		if _step_back(raids, sim, id, bandit, origin, targets[0].position):
			return true
		for target in targets:
			var where: Vector2 = target.position
			if where.distance_to(origin) > SHOT_REACH or not line(sim, origin, where).clear:
				continue
			raids.face(bandit, where - origin)
			raids.forget_actor_route(id)
			bandit.state = "waiting"
			if sim.clock >= float(bandit.get("attack_at", 0.0)):
				bandit.aim = {"at": sim.clock + SHOT_WIND, "wind": SHOT_WIND, "target": target.id}
				bandit.state = "aim"
			return true
		for target in targets:
			if raids.move_actor(sim, id, bandit, sim.standing_cell(target.position), sim.snow_speed(id, raids.Rules.BANDIT_SPEED * Bosses.pace(sim, bandit)), raids.Rules.SIM_STEP, true):
				bandit.state = "chase"
				return true
	if _only_bowmen(raids, sim, raid):
		# Nobody is left to break the walls for him.
		bandit.held_item = KNIFE
		return false
	bandit.held_item = "bow"
	if _should_hold(raids, sim, raid, id, origin):
		bandit.state = "waiting"
		return true
	return false

static func _step_back(raids: RefCounted, sim: RefCounted, id: String, bandit: Dictionary, origin: Vector2, foe: Vector2) -> bool:
	if sim.clock >= float(bandit.get("retreat_until", 0.0)):
		if foe.distance_to(origin) > TOO_NEAR or sim.clock < float(bandit.get("retreat_at", 0.0)):
			return false
		bandit.retreat_until = sim.clock + RETREAT_SECONDS
		bandit.retreat_at = sim.clock + RETREAT_REST
		raids.forget_actor_route(id)
	var away := (origin - foe).normalized() if foe.distance_to(origin) > 0.05 else Vector2.RIGHT
	for angle: float in [0.0, 0.7, -0.7]:
		var goal := Vector2i((origin + away.rotated(angle) * 3.0).round())
		if raids.open_cell(sim, goal) and not sim.is_obstacle(goal) \
				and raids.move_actor(sim, id, bandit, goal, sim.snow_speed(id, raids.Rules.BANDIT_SPEED * Bosses.pace(sim, bandit)), raids.Rules.SIM_STEP):
			bandit.state = "chase"
			return true
	bandit.retreat_until = 0.0
	return false

static func _loose(sim: RefCounted, raid: Dictionary, id: String, bandit: Dictionary, origin: Vector2, where: Vector2) -> void:
	var way := line(sim, origin, where)
	bandit.attack_at = sim.clock + SHOT_REST
	if not way.clear or where.distance_to(origin) > SHOT_REACH + 1.5:
		return
	bandit.swing_until = sim.clock + 0.38
	# Over a wall the arrow flies in a high arc and needs longer.
	var flight := maxf(0.35, where.distance_to(origin) / ARROW_SPEED) * (1.5 if way.high else 1.0)
	var power := SHOT_POWER * Bosses.damage(sim, raid, bandit, float(KINDS.bowman.damage)) / float(KINDS.bowman.damage)
	launch(sim, raid, id, "arrow", origin, where, flight, {"power": power, "high": way.high})
	sim.emit_world_sound("arrow-shot", origin)

static func _only_bowmen(raids: RefCounted, sim: RefCounted, raid: Dictionary) -> bool:
	return raids.living_ids(sim, raid.id).all(func(id: String) -> bool:
		var variant: Variant = sim.data.bandits[id].get("variant", "")
		return variant == "bowman" or Engines.is_engine(variant))

## He leaves walls and houses to the others and waits near them for somebody to shoot at.
static func _should_hold(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, origin: Vector2) -> bool:
	var goal: Dictionary = sim.data.buildings.get(raid.target, {})
	if not goal.is_empty() and origin.distance_to(raids.point(goal)) <= HOLD_DISTANCE:
		return true
	var barrier: Dictionary = sim.data.buildings.get(raids.siege_plan(id).get("target", ""), {})
	return not barrier.is_empty() and not Placement.gate_open(barrier) and raids.can_strike_structure(sim, origin, barrier)

## Arrows of raiders pass over fences and gates, but not over houses and rocks.
static func line(sim: RefCounted, from: Vector2, to: Vector2) -> Dictionary:
	var high := false
	var steps := maxi(1, ceili(from.distance_to(to) / 0.2))
	for index in range(1, steps + 1):
		var cell := Vector2i(from.lerp(to, float(index) / steps).round())
		if sim.can_move(Vector2(cell), true) or sim.ice.is_solid(cell):
			continue
		if not Placement.is_fence(sim.data.buildings.get(sim.footprint.get(cell, ""), {}).get("type", "")):
			return {"clear": false, "high": high}
		high = true
	return {"clear": true, "high": high}

# -- arrows and torches in the air --------------------------------------------

static func launch(sim: RefCounted, raid: Dictionary, id: String, kind: String, from: Vector2, to: Vector2, flight: float, extra: Dictionary) -> void:
	var missile := {"id": "%s@%.2f" % [id, sim.clock], "kind": kind, "from": [from.x, from.y], "to": [to.x, to.y], "at": sim.clock + flight, "flight": flight}
	missile.merge(extra)
	raid.get_or_add("missiles", []).append(missile)

## Arrows and torches fly on even when whoever sent them has fallen.
static func advance_missiles(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2) -> void:
	var missiles: Array = raid.get("missiles", [])
	for index in range(missiles.size() - 1, -1, -1):
		var missile: Dictionary = missiles[index]
		if sim.clock < float(missile.at):
			continue
		missiles.remove_at(index)
		if missile.kind == "torch":
			_land_torch(raids, sim, raid, anchor, missile)
		elif missile.kind == "bolt":
			sim.Ballistas.land(raids, sim, missile)
		else:
			_land_arrow(raids, sim, missile)

static func _land_torch(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, missile: Dictionary) -> void:
	if raids.local_structure(sim, raid.owner, anchor, sim.data.buildings.get(missile.target, {})):
		sim.storms.ignite_building(sim, missile.target)
		sim.ruins._damage_building(missile.target, THROW_WRECK * Clans.bonus(sim.clan_of(raid.owner), "structure_damage"))

## Hits whoever stands nearest to the place at that moment.
static func _land_arrow(raids: RefCounted, sim: RefCounted, missile: Dictionary) -> void:
	var spot := Vector2(missile.to[0], missile.to[1])
	var best := HIT_RADIUS
	var hero := ""
	var guard := {}
	for id: String in sim.sessions.values():
		# The arrow passes over a hero who lies on the ground and must not spare the friend beside.
		if sim.fallen.has(id):
			continue
		var distance: float = raids.point(sim.data.players[id]).distance_to(spot)
		if distance <= best:
			best = distance
			hero = id
	for npc: Dictionary in sim.data.npcs.values():
		var distance: float = raids.point(npc).distance_to(spot)
		if distance < best and npc.get("arrived", true) and raids.is_guard(npc) and not npc.has("raid_recover_at"):
			best = distance
			guard = npc
	if not guard.is_empty():
		raids.damage_guard(sim, guard, float(missile.power) * sim.fort_cover(guard))
	elif not hero.is_empty():
		sim.damage_player(hero, float(missile.power) * sim.fort_cover(sim.data.players[hero]) * Clans.bonus(sim.clan_of(sim.settlement_owner(hero)), "raid_damage"))
