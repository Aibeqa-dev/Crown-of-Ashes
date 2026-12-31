extends RefCounted
## Asylbek and his wife Gulzhan. They come to the gate on the morning after the second raid, see newcomers.gd, and share
## one house. When both rest, she makes a scene and hits him with a ladle. It takes no health, and it ends in peace.
## The server keeps the time of the quarrel and nothing of it is saved. The words are in couple_lines.gd.

const Calendar = preload("res://scripts/game_calendar.gd")
const Lines = preload("res://scripts/couple_lines.gd")
const Priorities = preload("res://scripts/resident_priorities.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Traces = preload("res://scripts/battle_traces.gd")

const ASYLBEK := "asylbek"
const GULZHAN := "gulzhan"
const PEOPLE := {
	ASYLBEK: {"name": "Асылбек", "temper": Tempers.HENPECKED},
	GULZHAN: {"name": "Гульжан", "temper": Tempers.BOSSY},
}
## They come when this raid is over.
const WAVE := 2
const SPAT := "spat"
const LINE_SECONDS := 3.0
const HEARING := 9.0
const ARM := 1.25
const SPEED := 3.4
const LONGEST_WAY := 14.0
const WAY_NODES := 400
## Seconds between two quarrels. The first one of every evening at the fire does not wait.
const PAUSE := Vector2(110.0, 240.0)
const FIRST := 25.0
const RETRY := 2.0
const COMFORT := 6.0
const HIGH_SPIRITS := 90.0
const FREE := ["", "idle", "wandering", "completed", "cancelled", Routine.AT_FIRE]

var _scene := {}
var _next_at := -1.0
var _evening := -1
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	_rng.randomize()

func is_quarrelling() -> bool:
	return not _scene.is_empty()

## Returns whether the resident takes part in a quarrel now.
func tick(sim: RefCounted, workers: RefCounted, id: String, npc: Dictionary, interval: float) -> bool:
	if not npc.has("persona"):
		return false
	if _scene.is_empty():
		if npc.persona != GULZHAN or not _begin(sim, workers, id, npc):
			return false
	var wife: Dictionary = sim.data.npcs.get(_scene.wife, {})
	var husband: Dictionary = sim.data.npcs.get(_scene.husband, {})
	if not _is_free(sim, wife) or not _is_free(sim, husband):
		_end(sim, false)
		return false
	Priorities.status(npc, SPAT)
	if npc.persona == GULZHAN:
		_play(sim, id, npc, husband, interval)
	return not _scene.is_empty()

func _begin(sim: RefCounted, workers: RefCounted, id: String, wife: Dictionary) -> bool:
	if _next_at < 0.0:
		_next_at = sim.clock + FIRST
	var evening := floori(sim.calendar_time() / Calendar.DAY_SECONDS)
	var at_fire: bool = wife.get("job_status", "") == Routine.AT_FIRE and evening != _evening
	if sim.clock < _next_at and not at_fire:
		return false
	var husband_id := str(wife.get("spouse", ""))
	var husband: Dictionary = sim.data.npcs.get(husband_id, {})
	if at_fire and sim.clock < _next_at and husband.get("job_status", "") != Routine.AT_FIRE:
		return false
	if Traces.mourns(sim) or not _rests(sim, workers, id, wife) or not _rests(sim, workers, husband_id, husband):
		_next_at = maxf(_next_at, sim.clock + RETRY)
		return false
	var from: Vector2 = sim.position(wife)
	var to: Vector2 = sim.position(husband)
	var path: Array[Vector2i] = []
	if from.distance_to(to) > ARM:
		if from.distance_to(to) <= HEARING:
			path = sim.find_way(Vector2i(from.round()), Vector2i(to.round()), sim.navigation_blockers(), WAY_NODES)
		if path.is_empty() or path.size() > LONGEST_WAY:
			_next_at = maxf(_next_at, sim.clock + RETRY)
			return false
	if at_fire:
		_evening = evening
	var state: Dictionary = sim.data.newcomers
	var count := int(state.get("spats", 0))
	state.spats = count + 1
	_scene = {"pick": posmod(int(sim.data.seed) + count, Lines.QUARRELS.size()), "line": -1, "until": 0.0,
		"wife": id, "husband": husband_id, "path": path}
	return true

func _play(sim: RefCounted, id: String, wife: Dictionary, husband: Dictionary, interval: float) -> void:
	if _scene.line < 0:
		var here: Vector2 = sim.position(wife)
		if here.distance_to(sim.position(husband)) > ARM:
			if _scene.path.is_empty() or not Priorities.open_cell(sim, _scene.path[0]):
				_end(sim, false)
				return
			var next := Vector2(_scene.path[0])
			var step := here.move_toward(next, sim.snow_speed(id, SPEED) * interval)
			wife.x = step.x
			wife.y = step.y
			if step.is_equal_approx(next):
				_scene.path.pop_front()
			return
	elif sim.clock < float(_scene.until):
		return
	_scene.line += 1
	_scene.until = sim.clock + LINE_SECONDS
	if _scene.line >= Lines.QUARRELS[_scene.pick].size():
		_end(sim, true)

func _end(sim: RefCounted, in_peace: bool) -> void:
	for id: String in [_scene.wife, _scene.husband]:
		var npc: Dictionary = sim.data.npcs.get(id, {})
		Priorities.stand_down(npc, [SPAT])
		if in_peace:
			var morale := float(npc.get("morale", 50.0))
			npc.morale = maxf(morale, minf(HIGH_SPIRITS, morale + COMFORT))
	_scene = {}
	_next_at = sim.clock + _rng.randf_range(PAUSE.x, PAUSE.y)

## Nobody quarrels with work, a wound or a raid at hand.
static func _is_free(sim: RefCounted, npc: Dictionary) -> bool:
	return not npc.is_empty() and npc.get("arrived", true) and npc.get("role", "idle") == "idle" and npc.get("task", {}).is_empty() \
		and npc.get("pending_task", {}).is_empty() and not npc.has("priority") and not npc.has("raid_recover_at") \
		and not npc.get("needs_care", false) and int(npc.get("carried", 0)) == 0 and npc.get("cargo", {}).is_empty() \
		and sim.data.first_raid.state != "active" and not sim.raid.is_dreaded_by(npc)

static func _rests(sim: RefCounted, workers: RefCounted, id: String, npc: Dictionary) -> bool:
	return _is_free(sim, npc) and npc.get("job_status", "") in FREE and workers.overrides.get(id, "rest") == "rest" \
		and workers.routes.get(id, {}).get("task", "") in ["", "idle", "wandering"]

## What everybody sees: which line of which quarrel it is, and that the two look at each other.
func show(sim: RefCounted, npc: Dictionary, public: Dictionary) -> void:
	if not npc.has("persona"):
		return
	if npc.has("spouse") and not sim.data.npcs.has(npc.spouse):
		public.widowed = true
	if _scene.is_empty() or npc.get("job_status", "") != SPAT:
		return
	public.spat = [_scene.pick, _scene.line]
	var other: Dictionary = sim.data.npcs.get(_scene.husband if npc.persona == GULZHAN else _scene.wife, {})
	if not other.is_empty() and int(_scene.line) >= 0:
		public.facing_x = float(other.x) - float(npc.x)
		public.facing_y = float(other.y) - float(npc.y)
