extends RefCounted
## A hero without health falls instead of dying while a friend is near enough to help.
## The friend stays beside the fallen hero for a few seconds and gets them back on their feet.
## Whoever dies lies where it happened until the player asks to return to the village.
## Nothing here is saved: a fallen hero who leaves the game, or whose world is closed, wakes up in the village.

const Drifts = preload("res://scripts/snow_drifts.gd")

const BLEED_SECONDS := 20.0
const LIFT_SECONDS := 3.0
## On the shoulders of a friend a hero bleeds slower.
const CARRIED_BLEEDING := 1.0 / 3.0
const REACH := 1.7
# A friend farther away than this could not come in time.
const HELP_RANGE := 60.0
const HEALTH_SHARE := 0.35
# Time to step back after getting up.
const GRACE_SECONDS := 2.0
# The helper may still be sliding to a stop when the lifting starts.
const SETTLE_SECONDS := 0.35

# Hero id: seconds left, seconds of lifting, time of the fall. The dead have only `dead` and the time.
var _lying: Dictionary[String, Dictionary] = {}
# Helper id: the fallen hero and the time when the lifting started.
var _helping: Dictionary[String, Dictionary] = {}
# Hero id: the time when they stand again.
var _rising: Dictionary[String, float] = {}

## True for the wounded and for the dead.
func has(id: String) -> bool:
	return _lying.has(id)

func is_dead(id: String) -> bool:
	return _lying.get(id, {}).has("dead")

## Lies wounded, and a friend may still help.
func can_be_saved(id: String) -> bool:
	return _lying.has(id) and not is_dead(id)

func is_rising(id: String) -> bool:
	return _rising.has(id)

func helped_by(helper: String) -> String:
	return _helping.get(helper, {}).get("target", "")

func is_helped(id: String) -> bool:
	return _helping.values().any(func(help: Dictionary) -> bool: return help.target == id)

## The stage of the pose, the same as in a snowdrift, or an empty string for a hero on their feet.
func stage(id: String, now: float) -> String:
	if _lying.has(id):
		return Drifts.FALL if now - float(_lying[id].since) < Drifts.FALL_SECONDS else Drifts.CRAWL
	return Drifts.RISE if _rising.has(id) else ""

## A lying hero crawls, but holds still for the one who helps.
func can_crawl(id: String, now: float) -> bool:
	return stage(id, now) == Drifts.CRAWL and not is_dead(id) and not is_helped(id) and not _lying[id].get("carried", false)

## True when the hero lies and waits for help. False when nobody can come, so the hero dies at once.
func fall(sim: RefCounted, id: String) -> bool:
	var player: Dictionary = sim.data.players[id]
	if sim.is_swimming(player) or not _friend_near(sim, id):
		return false
	let_go(id)
	_rising.erase(id)
	_lying[id] = {"left": BLEED_SECONDS, "lifted": 0.0, "since": sim.clock}
	_go_limp(sim, id)
	return true

## The body stays here. A hero who was wounded before already lies.
func die(sim: RefCounted, id: String) -> void:
	var since: float = _lying.get(id, {}).get("since", sim.clock)
	forget(id)
	_lying[id] = {"dead": true, "since": since}
	_go_limp(sim, id)

func _go_limp(sim: RefCounted, id: String) -> void:
	sim.data.players[id].health = 0.0
	var intent: Dictionary = sim.intents[id]
	for busy: String in ["dash", "work_on", "work_line", "bow_draw", "swing_until"]:
		intent.erase(busy)

func lift(sim: RefCounted, helper: String, target: String) -> String:
	if helped_by(helper) == target and not target.is_empty():
		let_go(helper)
		return "lift_stopped"
	if not can_be_saved(target):
		return "lift_late"
	if _lying[target].get("carried", false):
		return "carry_taken"
	if not _in_reach(sim, helper, target):
		return "lift_far"
	if sim.is_swimming(sim.data.players[helper]):
		return "in_water"
	var intent: Dictionary = sim.intents[helper]
	for busy: String in ["work_on", "work_line", "bow_draw"]:
		intent.erase(busy)
	_helping[helper] = {"target": target, "since": sim.clock}
	return "lifting"

## A friend takes the hero on the shoulders or lays them down. Whoever was lifting them stops.
func take(id: String, carried: bool) -> void:
	_lying[id].carried = carried
	for helper: String in _helping.keys():
		if _helping[helper].target == id:
			_helping.erase(helper)

func let_go(helper: String) -> void:
	_helping.erase(helper)

## The hero died or left. Whoever was lifting them stops.
func forget(id: String) -> void:
	_lying.erase(id)
	_rising.erase(id)
	let_go(id)
	for helper: String in _helping.keys():
		if _helping[helper].target == id:
			_helping.erase(helper)

func advance(sim: RefCounted, delta: float) -> void:
	for id: String in _rising.keys():
		if sim.clock >= _rising[id]:
			_rising.erase(id)
	var hands: Dictionary[String, int] = {}
	for helper: String in _helping.keys():
		var help: Dictionary = _helping[helper]
		if not _in_reach(sim, helper, help.target) or _walks_away(sim, helper, help) or sim.active_block(helper) \
				or sim.is_prone(helper) or sim.is_swimming(sim.data.players[helper]):
			_helping.erase(helper)
		else:
			hands[help.target] = hands.get(help.target, 0) + 1
	for id: String in _lying.keys():
		var state: Dictionary = _lying[id]
		if state.has("dead"):
			continue
		if hands.has(id):
			# The blood stops while somebody helps. Two friends lift twice as fast.
			state.lifted = float(state.lifted) + delta * hands[id]
			if float(state.lifted) >= LIFT_SECONDS:
				_raise(sim, id)
			continue
		state.lifted = 0.0
		state.left = float(state.left) - delta * (CARRIED_BLEEDING if state.get("carried", false) else 1.0)
		if float(state.left) <= 0.0 or sim.is_swimming(sim.data.players[id]) or not _friend_may_come(sim, id):
			sim.die(id, sim.data.players[id])

## What everyone sees of a fallen hero.
func public(id: String) -> Dictionary:
	var state: Dictionary = _lying[id]
	if state.has("dead"):
		return {"dead": true}
	return {"left": snappedf(maxf(0.0, float(state.left)), 0.1), "lifted": snappedf(clampf(float(state.lifted) / LIFT_SECONDS, 0.0, 1.0), 0.01),
		"helped": is_helped(id), "carried": _lying[id].get("carried", false)}

## Every wounded hero, wherever they lie, because friends must know where to run.
func overview(sim: RefCounted) -> Dictionary:
	var result := {}
	for id: String in _lying:
		if is_dead(id):
			continue
		var player: Dictionary = sim.data.players[id]
		var record := public(id)
		record.merge({"name": player.name, "x": player.x, "y": player.y})
		result[id] = record
	return result

func _raise(sim: RefCounted, id: String) -> void:
	for helper: String in _helping:
		if _helping[helper].target == id:
			sim.Chronicle.add(sim, helper, "saved")
	forget(id)
	var player: Dictionary = sim.data.players[id]
	player.health = maxf(1.0, roundf(sim.Heroes.max_health(player) * HEALTH_SHARE))
	_rising[id] = sim.clock + Drifts.RISE_SECONDS
	sim.intents[id].grace_until = _rising[id] + GRACE_SECONDS
	sim.emit_world_sound("level-up", sim.position(player))

func _friend_near(sim: RefCounted, id: String) -> bool:
	var place: Vector2 = sim.position(sim.data.players[id])
	for other: String in sim.sessions.values():
		if other != id and not _lying.has(other) and sim.settlement_owner(other) == sim.settlement_owner(id) \
				and sim.position(sim.data.players[other]).distance_to(place) <= HELP_RANGE:
			return true
	return false

## Even a dead friend may still return to the village and come from there.
func _friend_may_come(sim: RefCounted, id: String) -> bool:
	for other: String in sim.sessions.values():
		if other != id and not can_be_saved(other) and sim.settlement_owner(other) == sim.settlement_owner(id):
			return true
	return false

func _in_reach(sim: RefCounted, helper: String, target: String) -> bool:
	if helper == target or not can_be_saved(target) or _lying.has(helper) or not sim.intents.has(helper):
		return false
	var from: Vector2 = sim.position(sim.data.players[helper])
	var to: Vector2 = sim.position(sim.data.players[target])
	return from.distance_to(to) <= REACH and sim._attack_path_clear(from, to, "", false)

func _walks_away(sim: RefCounted, helper: String, help: Dictionary) -> bool:
	var intent: Dictionary = sim.intents[helper]
	return sim.clock - float(help.since) > SETTLE_SECONDS and sim.clock < float(intent.get("input_until", 0.0)) \
		and Vector2(intent.get("direction", Vector2.ZERO)).length_squared() > 0.01
