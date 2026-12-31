extends RefCounted
## Leaders of the barbarian raids. The server runs their moves, the client reads names, looks and marks.
## Every move is announced: the leader stops, the ground shows where it lands, and whoever leaves the mark is safe.

const Clans = preload("res://scripts/clans.gd")
const Scenarios = preload("res://scripts/raid_scenarios.gd")
const FIRST_WAVE := 2
## From this raid on two leaders come together.
const PAIR_WAVE := 8
const ORDER := ["boss_ulf", "boss_ragna", "boss_gundar", "boss_morana"]
const CAST_CLIPS := {"howl": &"Howl", "leap": &"Charge", "slam": &"Slam", "fire": &"Cast"}
const FRENZY_SECONDS := 8.0
const FRENZY_PACE := 1.3
const FRENZY_DAMAGE := 1.25
## Raiders lose heart once the last leader of the raid has fallen.
const LEADERLESS_DAMAGE := 0.7
const VICTORY_MORALE := 12.0

const BOSSES := {
	"boss_ulf": {
		"ru": "Борибай Серый Вой", "en": "Boribay Greyhowl",
		"omen_ru": "Дозорные слышат волчий вой: набег ведёт Борибай Серый Вой.",
		"omen_en": "The lookouts hear wolves howl: Boribay Greyhowl leads the raid.",
		"tip_ru": "Его вой приводит Серых Плащей в ярость", "tip_en": "His howl drives Greycloaks into a frenzy",
		"weapon": "cleaver", "size": 1.14, "health": 620.0, "damage": 17.0, "interval": 1.3, "speed": 1.05, "structure": 1.5,
		"move": "howl", "wind": 1.0, "rest": 13.0, "radius": 9.0,
		"loot": {"iron_sword": 1, "leather": 3, "remedy": 1},
	},
	"boss_ragna": {
		"ru": "Жанбике Алый Стяг", "en": "Zhanbike Redbanner",
		"omen_ru": "На холмах подняли алое знамя: набег ведёт Жанбике Алый Стяг.",
		"omen_en": "A crimson banner rises on the hills: Zhanbike Redbanner leads the raid.",
		"tip_ru": "Прыгает на цель, а раненой бьёт быстрее", "tip_en": "Leaps at her target and strikes faster when wounded",
		"weapon": "war_axe", "size": 1.12, "health": 640.0, "damage": 16.0, "interval": 1.15, "speed": 1.15, "structure": 1.5,
		"move": "leap", "wind": 0.8, "rest": 6.5, "radius": 1.6, "power": 24.0, "near": 2.4, "reach": 7.5, "rage": 0.5,
		"loot": {"iron_shield": 1, "iron_ingot": 3, "remedy": 1},
	},
	"boss_gundar": {
		"ru": "Балгабай Разломный Молот", "en": "Balgabay Riftmaul",
		"omen_ru": "Земля дрожит под тяжёлыми шагами: набег ведёт Балгабай Разломный Молот.",
		"omen_en": "The ground shakes under heavy steps: Balgabay Riftmaul leads the raid.",
		"tip_ru": "Удар молотом бьёт всех в круге", "tip_en": "His hammer hits everyone in the circle",
		"weapon": "maul", "size": 1.34, "health": 900.0, "damage": 20.0, "interval": 1.8, "speed": 0.82, "structure": 3.0,
		"move": "slam", "wind": 1.2, "rest": 7.0, "radius": 2.5, "power": 36.0, "near": 0.0, "reach": 2.3, "wreck": 24.0,
		"loot": {"iron_ingot": 5, "iron_pickaxe": 1, "remedy": 2},
	},
	"boss_morana": {
		"ru": "Жанар Зелёный Огонь", "en": "Zhanar Greenflame",
		"omen_ru": "Небо над лесом светится зелёным: набег ведёт Жанар Зелёный Огонь.",
		"omen_en": "The sky glows green above the forest: Zhanar Greenflame leads the raid.",
		"tip_ru": "Жжёт землю издалека и лечит своих", "tip_en": "Burns the ground from afar and heals her own",
		"weapon": "seer_staff", "size": 1.10, "health": 680.0, "damage": 12.0, "interval": 1.6, "speed": 0.95, "structure": 1.0,
		"move": "fire", "wind": 1.3, "rest": 4.5, "radius": 1.6, "power": 22.0, "near": 0.0, "reach": 8.0, "rage": 0.5,
		"healing": 3.0, "healing_radius": 5.0,
		"loot": {"remedy": 4, "bandage": 3, "bow": 1, "arrow": 20},
	},
}
const LEAP_SPEED := 9.0
const HOLD_RANGE := 7.0

static func is_boss(variant: Variant) -> bool:
	return variant is String and BOSSES.has(variant)

## Who leads the raid of this strength. Leaders take turns and come back stronger.
static func leaders(wave: int, scenario := "") -> Array[String]:
	var found: Array[String] = []
	if scenario == Scenarios.FINAL:
		found.assign(ORDER)
		return found
	if wave >= FIRST_WAVE:
		found.append(ORDER[(wave - FIRST_WAVE) % ORDER.size()])
	if wave >= PAIR_WAVE:
		found.append(ORDER[(wave - FIRST_WAVE + 2) % ORDER.size()])
	if Scenarios.kind(wave) in ["marshal", "bosses"]:
		found.append(ORDER[(wave - FIRST_WAVE + 1) % ORDER.size()])
	return found

static func title(variant: String, language: String) -> String:
	return str(Clans.text(BOSSES.get(variant, {}), "", language))

static func raging(boss: Dictionary) -> bool:
	return float(boss.health) <= float(boss.max_health) * float(BOSSES.get(boss.get("variant", ""), {}).get("rage", 0.0))

## Speed against an ordinary raider.
static func pace(sim: RefCounted, bandit: Dictionary) -> float:
	var kind: Dictionary = BOSSES.get(bandit.get("variant", ""), {})
	return float(kind.get("speed", 1.0)) * (FRENZY_PACE if frenzied(sim, bandit) else 1.0)

static func swing_interval(bandit: Dictionary, ordinary: float) -> float:
	var kind: Dictionary = BOSSES.get(bandit.get("variant", ""), {})
	if kind.is_empty():
		return ordinary
	return float(kind.interval) * (0.6 if kind.move == "leap" and raging(bandit) else 1.0)

static func frenzied(sim: RefCounted, bandit: Dictionary) -> bool:
	return sim.clock < float(bandit.get("frenzy_until", 0.0))

static func damage(sim: RefCounted, raid: Dictionary, bandit: Dictionary, ordinary: float) -> float:
	var amount := float(bandit.get("damage", ordinary))
	if frenzied(sim, bandit):
		amount *= FRENZY_DAMAGE
	return amount * (LEADERLESS_DAMAGE if raid.get("leaderless", false) else 1.0)

## Runs the leader's own move. Returns true while it replaces the ordinary fight for this step.
static func act(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, boss: Dictionary, targets: Array[Dictionary]) -> bool:
	var kind: Dictionary = BOSSES[boss.variant]
	if boss.has("leap"):
		_fly(sim, raid, boss, kind)
		return true
	if boss.has("cast"):
		boss.state = "cast"
		if sim.clock >= float(boss.cast.at):
			var cast: Dictionary = boss.cast
			boss.erase("cast")
			_land(raids, sim, raid, anchor, boss, kind, cast)
		return true
	if kind.has("healing"):
		_heal(raids, sim, raid, id, boss, kind)
	# A leader who lies in the snow has only a weapon to fight with.
	if targets.is_empty() or sim.is_prone(id):
		return false
	if sim.clock >= float(boss.get("move_at", 0.0)) and _begin(raids, sim, raid, id, boss, kind, targets):
		raids.forget_actor_route(id)
		return true
	if kind.move == "fire" and float(targets[0].distance) <= HOLD_RANGE * HOLD_RANGE:
		var where: Vector2 = targets[0].position
		if not sim.in_melee_range(raids.point(boss), where, where - raids.point(boss)) and sim.can_shoot(raids.point(boss), where):
			# The seer keeps her distance while the fire gathers.
			raids.face(boss, where - raids.point(boss))
			raids.forget_actor_route(id)
			boss.state = "waiting"
			return true
	return false

static func _begin(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, boss: Dictionary, kind: Dictionary, targets: Array[Dictionary]) -> bool:
	var origin: Vector2 = raids.point(boss)
	var spots: Array = []
	match str(kind.move):
		"howl":
			var pack: Array = raids.living_ids(sim, raid.id).filter(func(other: String) -> bool:
				return other != id and not raids.Engines.is_engine(sim.data.bandits[other].get("variant", "")) and raids.point(sim.data.bandits[other]).distance_to(origin) <= float(kind.radius))
			if pack.is_empty():
				return false
			spots.append([origin.x, origin.y])
		"slam":
			var where: Vector2 = targets[0].position
			if where.distance_to(origin) > float(kind.reach):
				return false
			var ahead := (where - origin).limit_length(1.0)
			raids.face(boss, ahead)
			spots.append([origin.x + ahead.x, origin.y + ahead.y])
		_:
			for target in targets:
				var where: Vector2 = target.position
				var distance := where.distance_to(origin)
				if distance < float(kind.near) or distance > float(kind.reach) or (kind.move == "leap" and not _open_line(raids, sim, origin, where)):
					continue
				if spots.is_empty():
					raids.face(boss, where - origin)
				spots.append([where.x, where.y])
				# A wounded seer burns two places at once.
				if spots.size() == (2 if kind.move == "fire" and raging(boss) else 1):
					break
	if spots.is_empty():
		return false
	boss.state = "cast"
	boss.cast = {"move": kind.move, "at": sim.clock + float(kind.wind), "wind": kind.wind, "radius": kind.radius, "spots": spots}
	boss.move_at = sim.clock + float(kind.wind) + float(kind.rest)
	if kind.move == "howl":
		sim.emit_world_sound("war-horn", origin)
	return true

static func _land(raids: RefCounted, sim: RefCounted, raid: Dictionary, anchor: Vector2, boss: Dictionary, kind: Dictionary, cast: Dictionary) -> void:
	var origin: Vector2 = raids.point(boss)
	# Nobody swings in the same moment as the move lands.
	boss.attack_at = maxf(float(boss.get("attack_at", 0.0)), sim.clock + 0.9)
	match str(cast.move):
		"howl":
			for other: String in raids.living_ids(sim, raid.id):
				var bandit: Dictionary = sim.data.bandits[other]
				if not raids.Engines.is_engine(bandit.get("variant", "")) and raids.point(bandit).distance_to(origin) <= float(cast.radius):
					bandit.frenzy_until = sim.clock + FRENZY_SECONDS
		"leap":
			boss.leap = {"x": cast.spots[0][0], "y": cast.spots[0][1], "radius": cast.radius}
		"slam":
			var spot := Vector2(cast.spots[0][0], cast.spots[0][1])
			sim.emit_world_sound("stone-break", spot)
			_strike(raids, sim, raid, boss, kind, spot, float(cast.radius))
			for id: String in sim.by_owner.get(raid.owner, []).duplicate():
				var building: Dictionary = sim.data.buildings.get(id, {})
				if raids.local_structure(sim, raid.owner, anchor, building) and sim.building_attack_point(spot, building).distance_to(spot) <= float(cast.radius):
					sim.npc_attack_building(origin, id, float(kind.wreck) * Clans.bonus(sim.clan_of(raid.owner), "structure_damage"))
		"fire":
			for at: Array in cast.spots:
				sim.emit_world_sound("fire-burst", Vector2(at[0], at[1]))
				_strike(raids, sim, raid, boss, kind, Vector2(at[0], at[1]), float(cast.radius))
				sim.traps.ignite_near(Vector2(at[0], at[1]), float(cast.radius))

static func _fly(sim: RefCounted, raid: Dictionary, boss: Dictionary, kind: Dictionary) -> void:
	var raids: RefCounted = sim.raid
	var goal := Vector2(boss.leap.x, boss.leap.y)
	var step := LEAP_SPEED * float(raids.Rules.SIM_STEP) * 0.5
	boss.state = "chase"
	for _half in 2:
		var next: Vector2 = raids.point(boss).move_toward(goal, step)
		if not raids.open_cell(sim, Vector2i(next.round())):
			# A gate closed or a wall went up in the way.
			goal = raids.point(boss)
			break
		boss.x = next.x
		boss.y = next.y
	if raids.point(boss).distance_to(goal) > 0.05:
		return
	var radius := float(boss.leap.radius)
	boss.erase("leap")
	boss.swing_until = sim.clock + 0.38
	boss.state = "attack"
	_strike(raids, sim, raid, boss, kind, goal, radius)

static func _open_line(raids: RefCounted, sim: RefCounted, origin: Vector2, goal: Vector2) -> bool:
	var steps := ceili(origin.distance_to(goal) / 0.25)
	for index in range(1, steps + 1):
		if not raids.open_cell(sim, Vector2i(origin.lerp(goal, float(index) / steps).round())):
			return false
	return true

## Hurts every hero and guard who still stands inside the mark.
static func _strike(raids: RefCounted, sim: RefCounted, raid: Dictionary, boss: Dictionary, kind: Dictionary, spot: Vector2, radius: float) -> void:
	var power := float(kind.power) * damage(sim, raid, boss, float(kind.damage)) / float(kind.damage)
	for id: String in sim.sessions.values():
		if sim.data.players.has(id) and raids.point(sim.data.players[id]).distance_to(spot) <= radius:
			sim.damage_player(id, power * Clans.bonus(sim.clan_of(sim.settlement_owner(id)), "raid_damage"))
	for npc: Dictionary in sim.data.npcs.values():
		if npc.get("arrived", true) and raids.is_guard(npc) and raids.point(npc).distance_to(spot) <= radius:
			raids.damage_guard(sim, npc, power)

static func _heal(raids: RefCounted, sim: RefCounted, raid: Dictionary, id: String, boss: Dictionary, kind: Dictionary) -> void:
	for other: String in raids.living_ids(sim, raid.id):
		var bandit: Dictionary = sim.data.bandits[other]
		if other != id and not raids.Engines.is_engine(bandit.get("variant", "")) and raids.point(bandit).distance_to(raids.point(boss)) <= float(kind.healing_radius):
			bandit.health = minf(float(bandit.get("max_health", bandit.health)), float(bandit.health) + float(kind.healing) * raids.Rules.SIM_STEP)

## The last leader takes the courage of the raid along, and the defenders cheer.
static func fallen(raids: RefCounted, sim: RefCounted, raid: Dictionary) -> void:
	if raids.living_ids(sim, raid.id).any(func(id: String) -> bool: return is_boss(sim.data.bandits[id].get("variant", ""))):
		return
	raid.leaderless = true
	for id: String in raids.living_ids(sim, raid.id):
		sim.data.bandits[id].erase("frenzy_until")
	for id: String in sim.sessions.values():
		if sim.settlement_owner(id) == raid.owner:
			var player: Dictionary = sim.data.players[id]
			player.morale = clampf(float(player.get("morale", 50.0)) + VICTORY_MORALE, 0.0, 100.0)
