extends RefCounted
## The end of a fight hand to hand: shields that split, raiders who drop to their knees and the last blow of a hero.
## Only the server runs it. The client reads from the snapshot who kneels, how much is left of a shield and who strikes.

const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")

## So much harm a shield stops before it splits. Stronger raiders of later waves carry stronger shields.
const SHIELD_STRENGTH := 70.0
## Axes and hammers split wood faster, arrows only stick in it.
const SPLITTERS := ["axe", "war_axe", "maul", "hammer", "pickaxe"]
const SPLITTER_POWER := 1.5
const ARROW_POWER := 0.4
## Whoever has just lost the shield stands open for so long.
const REEL_SECONDS := 1.5

const KNEEL_SECONDS := 5.0
## The one who was left alone gets up with this share of the health, and does not kneel a second time.
const RISEN_HEALTH := 0.3
## Strong raiders always fall to their knees. Of the others only every third does, or a big fight would take twice as long.
const STRONG := ["brute", "enforcer", "shieldman", "berserker", "armored", "standard_bearer"]
const USUAL_SHARE := 3
## Nobody hurts a hero in the middle of the last blow.
const FINISH_SECONDS := 1.3
## The clips of them are in finish_motion_3d.gd.
const BLOWS := ["above", "side", "spin", "leap"]

# -- shields ------------------------------------------------------------------

static func has_shield(bandit: Dictionary) -> bool:
	return bandit.get("variant", "") == "shieldman" and float(bandit.get("shield", 1.0)) > 0.0

## How much of the shield is left, from 1 to 0.
static func shield_share(bandit: Dictionary) -> float:
	return float(bandit.get("shield", 1.0))

## The shield takes a blow of this power. Returns true when it splits.
static func wear_shield(bandit: Dictionary, damage: float, weapon: String, ranged: bool, usual_health: float, clock: float) -> bool:
	var power := ARROW_POWER if ranged else (SPLITTER_POWER if weapon in SPLITTERS else 1.0)
	var strength := SHIELD_STRENGTH * maxf(1.0, float(bandit.max_health) / usual_health)
	bandit.shield = maxf(0.0, shield_share(bandit) - damage * power / strength)
	if bandit.shield > 0.0:
		return false
	bandit.reels_until = clock + REEL_SECONDS
	_drop_plans(bandit)
	return true

# -- on the knees -------------------------------------------------------------

static func kneels(bandit: Dictionary) -> bool:
	return bandit.has("kneels_until")

## On the knees, or out of balance after losing the shield.
static func is_helpless(bandit: Dictionary, clock: float) -> bool:
	return kneels(bandit) or clock < float(bandit.get("reels_until", 0.0))

## Whether a blow of a hero that would kill this raider brings him to his knees instead.
static func should_kneel(sim: RefCounted, id: String, bandit: Dictionary) -> bool:
	var variant := str(bandit.get("variant", ""))
	if bandit.has("knelt") or Engines.is_engine(variant) or variant == sim.rescue.Elshibek.VARIANT:
		return false
	# He is off his feet already, or has nowhere to kneel.
	if sim.is_prone(id) or sim.is_pinned(id) or bandit.has("climb_wall") or bandit.has("leap") or bandit.has("held_until") \
			or sim.in_water(sim.position(bandit)):
		return false
	return variant in STRONG or Bosses.is_boss(variant) or posmod(id.hash(), USUAL_SHARE) == 0 or _is_last(sim, bandit)

static func _is_last(sim: RefCounted, bandit: Dictionary) -> bool:
	var raid: Dictionary = sim.data.first_raid
	return not str(bandit.get("raid_id", "")).is_empty() and bandit.raid_id == raid.get("id") \
		and sim.raid.pending(raid) == 0 and sim.raid.living_ids(sim, raid.id).size() <= 1

static func kneel(sim: RefCounted, id: String, bandit: Dictionary) -> void:
	bandit.health = 1.0
	bandit.knelt = true
	bandit.kneels_until = sim.clock + KNEEL_SECONDS
	bandit.state = "waiting"
	bandit.erase("reels_until")
	_drop_plans(bandit)
	sim.raid.forget_actor_route(id)

static func _drop_plans(bandit: Dictionary) -> void:
	for plan: String in ["aim", "cast", "disarm", "ladder_work"]:
		bandit.erase(plan)
	bandit.swing_until = 0.0

## Gets a raider up whom nobody has finished in time.
static func tend(bandit: Dictionary, clock: float) -> void:
	if kneels(bandit) and clock >= float(bandit.kneels_until):
		bandit.erase("kneels_until")
		bandit.health = maxf(float(bandit.health), float(bandit.max_health) * RISEN_HEALTH)
		bandit.attack_at = maxf(float(bandit.get("attack_at", 0.0)), clock + 1.0)

# -- the last blow ------------------------------------------------------------

## Remembers the last blow for the pictures of everybody around and keeps the hero unharmed while it lasts.
static func finish(intent: Dictionary, bandit_id: String, grand: bool, clock: float) -> void:
	intent.finishing = {"id": bandit_id, "at": clock, "grand": grand, "blow": _next_blow(intent, bandit_id, clock)}
	intent.grace_until = maxf(float(intent.get("grace_until", 0.0)), clock + FINISH_SECONDS)

# All the blows come round before one of them comes again, and never the same twice in a row.
static func _next_blow(intent: Dictionary, bandit_id: String, clock: float) -> String:
	var left: Array = intent.get("blows_left", [])
	if left.is_empty():
		left = BLOWS.duplicate()
		if intent.has("finishing"):
			left.erase(intent.finishing.blow)
	var blow: String = left.pop_at(posmod(("%s %.2f" % [bandit_id, clock]).hash(), left.size()))
	intent.blows_left = left
	return blow

static func show_hero(intent: Dictionary, record: Dictionary, clock: float) -> void:
	if intent.has("finishing") and clock - float(intent.finishing.at) < FINISH_SECONDS:
		record.finishing = intent.finishing

static func show_raider(bandit: Dictionary, record: Dictionary, clock: float) -> void:
	if kneels(bandit):
		record.kneels = true
	elif clock < float(bandit.get("reels_until", 0.0)):
		record.reels = true
	if bandit.get("variant", "") == "shieldman":
		record.shield = shield_share(bandit)
