extends RefCounted
## A kind soul runs to a wounded defender in a raid and lifts them, see tempers.gd. The danger must be over by then:
## near a raider the helper turns back to the shelter. Only the server runs it, and nothing of it is saved.

const Priorities = preload("res://scripts/resident_priorities.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Village = preload("res://scripts/lost_village.gd")
const Wounded = preload("res://scripts/wounded_guards.gd")

const HELPING := "helping_wounded"
const REACH := 16.0
const DANGER := 3.0
const TOUCH := 1.45
const LIFT_SECONDS := 3.0
const SPEED := 4.2
## Whoever found nobody to help looks again after this many seconds.
const RETRY := 1.5
const WAY_NODES := 700

## The helper's id: whom they help, the way there and since when they stand beside.
var _errands: Dictionary[String, Dictionary] = {}
var _retry_at: Dictionary[String, float] = {}

func forget(id: String) -> void:
	_errands.erase(id)
	_retry_at.erase(id)

## Returns whether the resident is busy with a wounded defender.
func tick(sim: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	if npc.get("temper", "") != Tempers.KIND or sim.data.first_raid.state != "active" or Tempers.on_watch(npc) \
			or not Village.concerns(sim.data.first_raid, npc) or npc.get("needs_care", false):
		_errands.erase(id)
		return false
	var errand: Dictionary = _errands.get(id, {})
	if errand.is_empty():
		if sim.clock < float(_retry_at.get(id, 0.0)):
			return false
		_retry_at[id] = sim.clock + RETRY
		errand = _find(sim, id, npc)
		if errand.is_empty():
			return false
		_errands[id] = errand
	var wounded: Dictionary = sim.data.npcs.get(errand.id, {})
	if not _needs_help(sim, errand.id, wounded) or _is_danger(sim, wounded) or _is_danger(sim, npc):
		_errands.erase(id)
		return false
	Priorities.status(npc, HELPING)
	var here: Vector2 = sim.position(npc)
	var there: Vector2 = sim.position(wounded)
	if here.distance_to(there) <= TOUCH:
		npc.working = true
		errand.held = float(errand.held) + interval
		if errand.held >= LIFT_SECONDS:
			_errands.erase(id)
			npc.working = false
			Wounded.lift_by_resident(sim, wounded)
		return true
	if errand.path.is_empty() or not Priorities.open_cell(sim, errand.path[0]):
		_errands.erase(id)
		return false
	var step := here.move_toward(Vector2(errand.path[0]), sim.snow_speed(id, SPEED) * interval)
	npc.x = step.x
	npc.y = step.y
	if step.is_equal_approx(Vector2(errand.path[0])):
		errand.path.pop_front()
	return true

func _find(sim: RefCounted, id: String, npc: Dictionary) -> Dictionary:
	var here: Vector2 = sim.position(npc)
	var best := ""
	var nearest := REACH
	for other: String in sim.data.npcs:
		var wounded: Dictionary = sim.data.npcs[other]
		if not _needs_help(sim, other, wounded) or wounded.owner != npc.owner or here.distance_to(sim.position(wounded)) >= nearest \
				or _errands.values().any(func(errand: Dictionary) -> bool: return errand.id == other) or _is_danger(sim, wounded):
			continue
		best = other
		nearest = here.distance_to(sim.position(wounded))
	if best.is_empty() or best == id:
		return {}
	var from := Vector2i(here.round())
	var goal := Vector2i(sim.position(sim.data.npcs[best]).round())
	var path: Array[Vector2i] = sim.find_way(from, goal, sim.navigation_blockers(), WAY_NODES)
	if path.is_empty() and from != goal:
		return {}
	return {"id": best, "path": path, "held": 0.0}

## Whom a hero already carries away, nobody runs after, see teamwork.gd.
static func _needs_help(sim: RefCounted, id: String, npc: Dictionary) -> bool:
	return npc.has("raid_recover_at") and npc.has("fell_at") and not npc.has("fort_stand") and sim.teamwork.carrier_of(id).is_empty()

static func _is_danger(sim: RefCounted, npc: Dictionary) -> bool:
	var at: Vector2 = sim.position(npc)
	for bandit: Dictionary in sim.data.bandits.values():
		if float(bandit.get("health", 0.0)) > 0.0 and sim.position(bandit).distance_to(at) < DANGER:
			return true
	return false
