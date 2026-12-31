extends RefCounted
## Traps against barbarians: a pit with stakes, an iron jaw trap and a patch of tar that an arrow sets on fire.
## They are buildings, so placing, building, saving and sending them works as for any other. Only the server runs this file.
## Friends know where the traps are and never set them off. Burning tar hurts everybody.

const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const GateDefenses = preload("res://scripts/gate_defenses.gd")

const PIT := "spike_pit"
const JAWS := "jaw_trap"
const TAR := "tar_patch"
const LOGS := "log_trap"
const STAKES := "stake_trench"
const LOG_DAMAGE := 36.0
const STAKE_DAMAGE := 18.0
const LOG_RELOAD := 7.0

## How near the middle of a trap an enemy has to step.
const TRIGGER := 0.42
const PIT_DAMAGE := 46.0
const JAWS_DAMAGE := 14.0
const PIT_HOLD := 3.0
const JAWS_HOLD := 7.0
## A leader pulls free sooner.
const LEADER_HOLD := 0.35
## Whoever was moved this far away is no longer in the trap.
const FREE_DISTANCE := 0.75
## Siege engines roll over pits and jaws. Tar catches their wheels and burns them.
## A trap that has gone off keeps this little of its strength, until somebody works on it again.
const SPENT := 1.0

const TAR_PACE := 0.45
const LEADER_TAR_PACE := 0.7
const TAR_SECONDS := 14.0
const TAR_DAMAGE := 12.0
const FLAME_REACH := 0.75
const FRIEND_DAMAGE := 6.0
const SPARED_HEALTH := 25.0
## Tar that lies side by side takes fire one patch after another.
const NEIGHBOR := 1.5
const CREEP_SECONDS := 0.45
## Enemies who have waded through burning tar carry the flames on for a while.
const ABLAZE_SECONDS := 4.0
const ABLAZE_DAMAGE := 5.0
const SPARKS_AFTER := 2.0
const TICK := 0.5
const LIGHTNING_REACH := 1.7
const ARROW_SPEED := 17.0

var _simulation: WeakRef
var _elapsed := 0.0

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)

static func is_tar(building: Dictionary) -> bool:
	return building.get("type") == TAR and float(building.get("progress", 0.0)) >= 100.0

static func is_alight(building: Dictionary, clock: float) -> bool:
	return building.has("alight") and clock >= float(building.alight)

## Share of the usual speed that an enemy keeps here.
func pace(id: String) -> float:
	var sim: RefCounted = _simulation.get_ref()
	var enemy: Dictionary = sim.data.bandits.get(id, {})
	if enemy.is_empty():
		return 1.0
	if sim.clock < float(enemy.get("held_until", 0.0)):
		return 0.0
	if sim.clock < float(enemy.get("stakes_until", 0.0)):
		return 0.56
	if is_tar(_trap_at(sim, sim.position(enemy))):
		return LEADER_TAR_PACE if Bosses.is_boss(enemy.get("variant", "")) else TAR_PACE
	return 1.0

func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var burning := {}
	_elapsed += delta
	var tick := _elapsed >= TICK
	var step := _elapsed
	if tick:
		_elapsed = 0.0
	for id: String in sim.data.buildings.keys():
		var building: Dictionary = sim.data.buildings[id]
		if tick and building.get("oil_guard", false):
			GateDefenses.automatic(sim, building)
		if not Placement.is_trap(building.type):
			continue
		if building.has("sprung") and sim.clock >= float(building.get("reload_at", 0.0)) \
				and float(building.hp) >= float(Economy.BUILDINGS[building.type].hit_points):
			building.erase("sprung")
			sim.emit_world_sound("trap-set", sim.position(building))
		if building.type != TAR:
			continue
		if building.has("alight"):
			if sim.clock >= float(building.alight) + TAR_SECONDS:
				sim.ruins._destroy_building(id, building)
				continue
			if is_alight(building, sim.clock):
				burning[id] = building
		elif tick and _catches_fire(sim, building):
			ignite(id)
	# A death can end the raid and take the others away with it.
	for id: String in sim.data.bandits.keys():
		if sim.data.bandits.has(id):
			_step_on_traps(sim, id, sim.data.bandits[id])
	if not burning.is_empty():
		_burn(sim, burning, delta, tick, step)
	_burn_the_burning(sim, delta)

## Sets a patch of tar on fire, now or when the arrow gets there. Returns whether it was cold until then.
func ignite(id: String, delay := 0.0) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var building: Dictionary = sim.data.buildings.get(id, {})
	if not is_tar(building) or float(building.get("alight", INF)) <= sim.clock + delay:
		return false
	var cold := not building.has("alight")
	building.alight = sim.clock + delay
	if cold:
		sim.RaidStats.fired(sim.data.first_raid, id, TAR, "trap")
		sim.emit_world_sound("fire-burst", sim.position(building))
	return cold

## Fire that lands on the ground lights all the tar it touches.
func ignite_near(point: Vector2, radius: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	for id: String in sim.data.buildings.keys():
		var building: Dictionary = sim.data.buildings[id]
		if is_tar(building) and sim.position(building).distance_to(point) <= radius:
			ignite(id)

## The arrow carries fire only when it goes to tar, or to somebody who stands in it.
func light_with_arrow(origin: Vector2, target: Vector2) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var id: String = sim.footprint.get(Vector2i(target.round()), "")
	return not id.is_empty() and ignite(id, origin.distance_to(target) / ARROW_SPEED)

func _trap_at(sim: RefCounted, point: Vector2) -> Dictionary:
	var building: Dictionary = sim.data.buildings.get(sim.footprint.get(Vector2i(point.round()), ""), {})
	return building if Placement.is_trap(str(building.get("type", ""))) and float(building.progress) >= 100.0 else {}

func _step_on_traps(sim: RefCounted, id: String, enemy: Dictionary) -> void:
	if float(enemy.health) <= 0.0 or enemy.has("leap"):
		return
	var place: Vector2 = sim.position(enemy)
	if enemy.has("held_until") and (sim.clock >= float(enemy.held_until) \
			or place.distance_to(Vector2(enemy.held_x, enemy.held_y)) > FREE_DISTANCE):
		_release(enemy)
	var trap := _trap_at(sim, place)
	if not trap.is_empty() and trap.type in [LOGS, STAKES]:
		_step_heavy_trap(sim, id, enemy, trap, place)
		return
	if trap.is_empty() or trap.type == TAR or trap.has("sprung") or enemy.has("held_until") \
			or Engines.is_engine(enemy.get("variant", "")) or place.distance_to(sim.position(trap)) > TRIGGER:
		return
	trap.sprung = true
	trap.hp = SPENT
	var pit: bool = trap.type == PIT
	var middle: Vector2 = sim.position(trap)
	enemy.x = middle.x
	enemy.y = middle.y
	enemy.held_until = sim.clock + (PIT_HOLD if pit else JAWS_HOLD) * (LEADER_HOLD if Bosses.is_boss(enemy.get("variant", "")) else 1.0)
	enemy.held_x = middle.x
	enemy.held_y = middle.y
	enemy.held_by = trap.type
	sim.emit_world_sound("pit-fall" if pit else "jaws-snap", middle)
	var device: String = sim.footprint.get(Vector2i(middle.round()), "")
	sim.RaidStats.fired(sim.data.first_raid, device, trap.type, "trap")
	_hurt(sim, id, (PIT_DAMAGE if pit else JAWS_DAMAGE) * sim.RaidRewards.factor(sim.data, trap.owner, "trap_power"), device)

func _step_heavy_trap(sim: RefCounted, id: String, enemy: Dictionary, trap: Dictionary, place: Vector2) -> void:
	var middle: Vector2 = sim.position(trap)
	if place.distance_squared_to(middle) > 0.48 * 0.48 or trap.has("sprung"):
		return
	var device: String = sim.footprint.get(Vector2i(middle.round()), "")
	if trap.type == STAKES:
		if float(trap.hp) <= 1.0 or sim.clock < float(enemy.get("stakes_until", 0.0)) or Engines.is_engine(enemy.get("variant", "")):
			return
		enemy.stakes_until = sim.clock + 2.1
		trap.hp = maxf(1.0, float(trap.hp) - 9.0)
		sim.emit_world_sound("pit-fall", middle)
		sim.RaidStats.fired(sim.data.first_raid, device, trap.type, "trap")
		_hurt(sim, id, STAKE_DAMAGE * sim.RaidRewards.factor(sim.data, trap.owner, "trap_power"), device)
		return
	trap.sprung = true
	trap.hp = SPENT
	trap.reload_at = sim.clock + LOG_RELOAD / sim.RaidRewards.factor(sim.data, trap.owner, "reload_speed")
	sim.emit_world_sound("tree-fall", middle)
	sim.RaidStats.fired(sim.data.first_raid, device, trap.type, "trap")
	for target: String in sim.data.bandits.keys():
		var other: Dictionary = sim.data.bandits.get(target, {})
		if other.is_empty():
			continue
		var at: Vector2 = sim.position(other)
		if at.distance_squared_to(middle) > 1.85 * 1.85:
			continue
		_hurt(sim, target, LOG_DAMAGE * sim.RaidRewards.factor(sim.data, trap.owner, "trap_power"), device)
		if not sim.data.bandits.has(target) or Engines.is_engine(other.get("variant", "")):
			continue
		var heading := middle.direction_to(at)
		if heading == Vector2.ZERO:
			heading = -Vector2(float(other.get("facing_x", 1.0)), float(other.get("facing_y", 0.0)))
		var pushed := at + heading * 0.7
		if sim.can_cross(pushed) and not sim.is_obstacle(Vector2i(pushed.round())) \
				and not sim.world.is_deck_edge(Vector2i(at.round()), Vector2i(pushed.round())):
			other.x = pushed.x
			other.y = pushed.y

static func _release(enemy: Dictionary) -> void:
	for field: String in ["held_until", "held_x", "held_y", "held_by"]:
		enemy.erase(field)

func _burn(sim: RefCounted, burning: Dictionary, delta: float, tick: bool, step: float) -> void:
	var spots: Array[Vector2] = []
	for id: String in burning:
		var building: Dictionary = burning[id]
		var here: Vector2 = sim.position(building)
		spots.append(here)
		var age: float = sim.clock - float(building.alight)
		if tick and age >= SPARKS_AFTER:
			sim.storms.spread(sim, here, step)
		if age < CREEP_SECONDS or building.has("crept"):
			continue
		building.crept = true
		ignite_near(here, NEIGHBOR)
	var inside := func(point: Vector2) -> bool:
		return spots.any(func(spot: Vector2) -> bool: return spot.distance_to(point) <= FLAME_REACH)
	for id: String in sim.data.bandits.keys():
		var enemy: Dictionary = sim.data.bandits.get(id, {})
		if float(enemy.get("health", 0.0)) > 0.0 and inside.call(sim.position(enemy)):
			enemy.ablaze_until = sim.clock + ABLAZE_SECONDS
			var device: String = sim.footprint.get(Vector2i(sim.position(enemy).round()), "")
			if not burning.has(device):
				for patch: String in burning:
					if sim.position(burning[patch]).distance_to(sim.position(enemy)) <= FLAME_REACH:
						device = patch
						break
			enemy.ablaze_trap = device
			_hurt(sim, id, TAR_DAMAGE * delta * sim.RaidRewards.factor(sim.data, burning.get(device, {}).get("owner", ""), "trap_power"), device)
	for id: String in sim.intents.keys():
		var player: Dictionary = sim.data.players[id]
		if float(player.health) > 0.0 and sim.clock >= float(sim.intents[id].get("grace_until", 0.0)) and inside.call(sim.position(player)):
			sim._apply_player_damage(id, player, FRIEND_DAMAGE * delta)
	for npc: Dictionary in sim.data.npcs.values():
		var health := float(npc.get("health", 100.0))
		if health > SPARED_HEALTH and not sim.Workers.Routine.is_indoors(npc) and inside.call(sim.position(npc)):
			npc.health = maxf(SPARED_HEALTH, health - FRIEND_DAMAGE * delta)

func _burn_the_burning(sim: RefCounted, delta: float) -> void:
	for id: String in sim.data.bandits.keys():
		var enemy: Dictionary = sim.data.bandits.get(id, {})
		if not enemy.has("ablaze_until"):
			continue
		if sim.clock >= float(enemy.ablaze_until) or sim.sunk.has(id):
			enemy.erase("ablaze_until")
		elif float(enemy.health) > 0.0:
			_hurt(sim, id, ABLAZE_DAMAGE * delta, str(enemy.get("ablaze_trap", "")))

## Trees and houses that burn next to tar set it on fire, and so does lightning.
func _catches_fire(sim: RefCounted, tar: Dictionary) -> bool:
	var here: Vector2 = sim.position(tar)
	var cell := Vector2i(here)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var beside := cell + Vector2i(x, y)
			if sim.storms.is_burning(beside) or sim.data.buildings.get(sim.footprint.get(beside, ""), {}).has("burning"):
				return true
	return sim.storms.strikes.any(func(strike: Dictionary) -> bool:
		return sim.clock - float(strike.at) <= TICK * 2.0 and here.distance_to(strike.position) <= LIGHTNING_REACH)

func _hurt(sim: RefCounted, id: String, damage: float, device := "") -> void:
	var enemy: Dictionary = sim.data.bandits[id]
	var variant := str(enemy.get("variant", ""))
	var place: Vector2 = sim.position(enemy)
	var camp: bool = enemy.has("camp_id")
	var result: String = sim.rescue.hit(id, damage, place, true) if camp else sim.raid.hit(id, damage, place, true, "", "trap", device)
	if result != "bandit_defeated":
		return
	# Whoever defends this place learns from it as much as from the kill of a friend.
	var kind := "leader" if Bosses.is_boss(variant) else ("engine" if Engines.is_engine(variant) \
		else ("brute" if variant in ["brute", "enforcer", "shieldman", "elshibek"] else "warrior"))
	for hero: String in sim.sessions.values():
		if sim.position(sim.data.players[hero]).distance_to(place) <= sim.Heroes.SHARE_RADIUS:
			sim.grant_combat_xp(hero, roundi(sim.Heroes.XP[kind] * sim.Heroes.SHARE), not camp)
