extends RefCounted
## Finished ballistas shoot by themselves at the raiders. Their bolts fly with the arrows of the raiders, see raid_warriors.gd.

const Warriors = preload("res://scripts/raid_warriors.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const KIND := "ballista"
const Fortifications = preload("res://scripts/fortifications.gd")
const RANGE := 14.0
## Nobody can aim it at a raider right beside it.
const CLOSE := 1.8
const DAMAGE := 40.0
const RELOAD := 5.0
const SPEED := 17.0
const LOOK_PERIOD := 0.25
## A bolt still finds a raider who has walked this far from the place where it was aimed.
const HIT_RADIUS := 2.2

var _look_at := 0.0
var _ready_at := {}

func advance(sim: RefCounted) -> void:
	var raid: Dictionary = sim.data.first_raid
	if raid.state != "active" or sim.clock < _look_at:
		return
	_look_at = sim.clock + LOOK_PERIOD
	for id: String in sim.data.buildings:
		var building: Dictionary = sim.data.buildings[id]
		if (building.type != KIND and not building.get("mounted_ballista", false)) or float(building.progress) < 100.0 or sim.clock < float(_ready_at.get(id, 0.0)):
			continue
		var origin := middle(building)
		var tier := Fortifications.level(building)
		var target := _target(sim, raid, origin, (RANGE + (tier - 1) * 1.4) * sim.RaidRewards.factor(sim.data, building.owner, "ballista_range"))
		if target.is_empty():
			continue
		var aim: Vector2 = sim.position(sim.data.bandits[target])
		_ready_at[id] = sim.clock + maxf(1.6, (RELOAD - (tier - 1) * 0.54) / sim.RaidRewards.factor(sim.data, building.owner, "reload_speed"))
		sim.RaidStats.fired(raid, id, KIND, "ballista")
		Warriors.launch(sim, raid, id, "bolt", origin, aim, origin.distance_to(aim) / SPEED, {"victim": target, "power": DAMAGE * (1.0 + (tier - 1) * 0.12), "high": true, "height": Fortifications.deck_height(building)})
		sim.emit_world_sound("catapult-shot", origin)

static func middle(building: Dictionary) -> Vector2:
	return Placement.point(building) + (Vector2(Placement.size_of(building)) - Vector2.ONE) * 0.5

func _target(sim: RefCounted, raid: Dictionary, origin: Vector2, reach := RANGE) -> String:
	var nearest := reach
	var target := ""
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.get("raid_id", "") != raid.id or float(bandit.health) <= 0.0:
			continue
		var distance: float = sim.position(bandit).distance_to(origin)
		if distance >= CLOSE and distance < nearest:
			nearest = distance
			target = id
	return target

static func land(raids: RefCounted, sim: RefCounted, missile: Dictionary) -> void:
	var bandit: Dictionary = sim.data.bandits.get(missile.victim, {})
	if bandit.is_empty() or sim.position(bandit).distance_to(Vector2(missile.to[0], missile.to[1])) > HIT_RADIUS:
		return
	var variant := str(bandit.get("variant", ""))
	var result: String = raids.hit(missile.victim, float(missile.power), Vector2(missile.from[0], missile.from[1]), true,
		"", "ballista", str(missile.id).get_slice("@", 0))
	if result in ["bandit_hit", "bandit_blocked", "shield_split"]:
		sim.combat_until[missile.victim] = sim.clock + sim.COMBAT_DISPLAY_TIME
	elif result == "bandit_defeated" and Engines.is_engine(variant):
		sim.emit_world_sound("stone-break", sim.position(bandit))
