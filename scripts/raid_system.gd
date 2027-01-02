extends RefCounted

const Rules = preload("res://scripts/raid_rules.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Clans = preload("res://scripts/clans.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const Tactics = preload("res://scripts/raid_tactics.gd")
const March = preload("res://scripts/raid_march.gd")
const Formation = preload("res://scripts/raid_formation.gd")
const ResidentJobs = preload("res://scripts/resident_jobs.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const Village = preload("res://scripts/lost_village.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const Wounded = preload("res://scripts/wounded_guards.gd")
const Tempers = preload("res://scripts/tempers.gd")
const GameOver = preload("res://scripts/game_over.gd")
const Chronicle = preload("res://scripts/chronicle.gd")
const Finishers = preload("res://scripts/finishers.gd")
const STRUCTURE_DAMAGE := 4.0
## Raiders tear down what stands so near to the town hall. Larger buildings make a village wider than its TERRITORY.
const VILLAGE_REACH := 12.0
const SIEGE_RETRY := 0.75
const MOAT_NEAR := 12.0
const MOAT_MEMORY := 3.0
## So many raiders think within one tick. A larger group shares its turn out over the ticks of a step.
const AT_ONCE := 10
## Looking for a way is the slowest thought. After so many of them the others think within the next tick.
const SEARCHES_AT_ONCE := 3
const SPARE_PACE := 1.25
## Give a defender at least two simulation steps between incoming melee blows.
const STRIKE_GAP := 2.0 * Rules.SIM_STEP
const MIN_ACTIVE := 20
const MAX_ACTIVE := 30
const REINFORCEMENT_SECONDS := 18.0
const SPAWN_BLOCKED_SECONDS := 60.0
const TURN_BUDGET_USEC := 6000
## So long before the raiders come everybody without a weapon runs home.
## A small group is enough to learn from which side the raid will come.
const SCOUTS := 8
const LOOK_SECONDS := 4.0

var _simulation: WeakRef
var formation := Formation.new()
var _next_strike := {}
var _routes := {}
var _unreachable := {}
var _siege_plans := {}
# Set while a plan may lead through trenches.
var _ford: RefCounted
# Where and when the last search found no dry way, so that a whole band does not search in vain.
var _moat_at := Vector2.INF
var _moat_seen := 0.0
var _elapsed := 0.0
# Those who have not had their turn yet.
var _turns: Array[String] = []
var _turns_in_step := 0
var _searches := 0
var march := March.new()
var _retry_spawn_at := 0.0
var _retry_loot_at := 0.0
var _active_limit := MAX_ACTIVE
var _turn_cost := 0.0
var _retune_at := 0.0

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	if not sim.data.get("first_raid") is Dictionary or sim.data.first_raid.is_empty():
		sim.data.first_raid = Rules.schedule(int(sim.data.seed), str(sim.data.get("world_id", "")), Calendar.minutes(sim.calendar_time()))
	else:
		Rules.restore_schedule(sim.data.first_raid, sim.calendar_time())
	if not sim.data.get("bandits") is Dictionary:
		sim.data.bandits = {}
	if sim.data.first_raid.get("state") == "active":
		siege_origin(sim, sim.data.first_raid)
		if not sim.data.first_raid.has("td_stats"):
			sim.RaidStats.begin(sim, sim.data.first_raid, true)

func summary() -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	var public := {"id": raid.id, "state": raid.state, "day": int(raid.day), "minute": int(raid.minute),
		"due_minute": int(raid.due_minute), "due_at": float(raid.due_at), "size": _group_size(sim, raid) if raid.state in ["scheduled", "awaiting_settlement"] else int(raid.size), "remaining": 0,
		"owner": raid.owner, "target": raid.target, "wave": int(raid.get("wave", 1)),
		"post": bool(raid.get("post", false)) if raid.state in ["active", "completed"] else not _raid_post(sim, raid).is_empty()}
	public.front_count = _front_count(raid)
	public.scenario = str(raid.get("scenario", ""))
	public.mist = raid.state == "active" and public.scenario == "mist"
	for field in ["spawned_at", "spawned_minute", "completed_at", "repelled", "way", "side", "fronts", "won", "lost"]:
		if raid.has(field):
			public[field] = raid[field]
	if raid.state == "active":
		var living := living_ids(sim, raid.id)
		public.engines = Engines.summary(sim, living)
		public.stones = raid.get("stones", [])
		public.missiles = raid.get("missiles", [])
		public.ladders = raid.get("ladders", {})
		public.active_count = living.size() - public.engines.size()
		public.reinforcements = pending(raid)
		public.remaining = int(public.active_count) + int(public.reinforcements)
		if int(public.reinforcements) > 0:
			public.reinforcement_in = maxf(0.0, float(raid.get("reinforcement_at", 0.0)) - sim.clock)
		public.engaged = raid.get("engaged", false)
		public.bosses = []
		for id in living:
			var bandit: Dictionary = sim.data.bandits[id]
			if Bosses.is_boss(bandit.get("variant", "")):
				public.bosses.append({"variant": bandit.variant, "health": bandit.health, "max_health": bandit.max_health})
	return public

func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	retry_loot(sim, raid)
	if raid.state == "completed":
		if sim.clock >= float(raid.get("completed_at", 0.0)) + Rules.AFTERMATH:
			if Rules.is_won(raid):
				GameOver.declare_victory(sim, raid)
			sim.data.first_raid = Rules.schedule_next(raid,
				Calendar.minutes(sim.calendar_time() + 0.000001), str(sim.data.get("world_id", "")))
		return
	if raid.state != "active":
		var minute := Calendar.minutes(sim.calendar_time() + 0.000001)
		if not raid.has("way") and sim.calendar_time() >= float(raid.due_at) - Rules.WARNING:
			var altar := _altar_of(sim, raid)
			if not altar.is_empty():
				raid.way = march.foresee(self, sim, raid.id, sim.data.buildings[altar], altar)
				raid.way_target = altar
				raid.side = _foresee_side(sim, raid, sim.data.buildings[altar], altar)
		if minute >= int(raid.due_minute) and sim.clock >= _retry_spawn_at:
			start_raid(sim, raid, minute)
		# A time jump that triggers the raid leaves the attackers at their visible spawn.
		return
	_elapsed += minf(maxf(delta, 0.0), Rules.SIM_STEP)
	if _elapsed + 0.000001 >= Rules.SIM_STEP:
		_elapsed = maxf(0.0, _elapsed - Rules.SIM_STEP)
		if not _begin_step(sim, raid):
			_turns.clear()
			return
	# A little faster than needed, to make up for the ticks with long searches.
	var share := ceili(_turns_in_step * SPARE_PACE * maxf(delta, 0.0) / Rules.SIM_STEP)
	var started := Time.get_ticks_usec()
	_take_turns(sim, raid, maxi(AT_ONCE, share), delta + 0.000001 < Rules.SIM_STEP)
	_update_budget(sim.clock, Time.get_ticks_usec() - started)

func _update_budget(clock: float, elapsed_usec: int) -> void:
	_turn_cost = lerpf(_turn_cost, float(elapsed_usec), 0.10)
	if clock < _retune_at:
		return
	_retune_at = clock + 3.0
	if _turn_cost > TURN_BUDGET_USEC:
		_active_limit = maxi(MIN_ACTIVE, _active_limit - 2)
	elif _turn_cost < TURN_BUDGET_USEC * 0.5:
		_active_limit = mini(MAX_ACTIVE, _active_limit + 1)

## The side from which the raid will come, as a direction, and the middle of the village.
## The first signs of the raid show up there.
func _foresee_side(sim: RefCounted, raid: Dictionary, center: Dictionary, altar: String) -> Array:
	var anchor := Vector2i(point(center).round())
	var from := anchor
	if not raid.way.is_empty():
		from = Vector2i(int(raid.way.x), int(raid.way.y))
	else:
		var scouts := march.gather(self, sim, raid.id, center, sim.entrance_of(center), SCOUTS, siege_blockers(sim, center.owner, Vector2(anchor), altar))
		march.renew()
		if not scouts.is_empty():
			from = scouts[0]
	var side := Vector2(from - anchor).normalized()
	return [snappedf(side.x, 0.01), snappedf(side.y, 0.01), anchor.x, anchor.y]

## Whether the raid is so near that the resident should already hide from it.
func is_dreaded_by(npc: Dictionary) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	if raid.state != "scheduled" or not raid.has("way_target") or sim.calendar_time() < float(raid.due_at) - Tempers.hides_before(npc):
		return false
	var target: Dictionary = sim.data.buildings.get(raid.way_target, {})
	return target.get("owner") == npc.owner and (raid.way_target == Village.hall(sim)) == bool(npc.get("post", false))

## People who stand idle look round to the side where the torches are.
func show_worry(npc: Dictionary, public: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	if raid.state != "scheduled" or not raid.has("side") or public.has("facing_x") or public.has("snow") or npc.get("working", false):
		return
	if posmod(str(npc.get("name", "")).hash() + int(sim.clock / LOOK_SECONDS), 3) != 0:
		public.facing_x = raid.side[0]
		public.facing_y = raid.side[1]

static func pending(raid: Dictionary) -> int:
	return maxi(0, int(raid.size) - int(raid.get("spawned_count", raid.size)))

## What happens once in a step. Returns false when the raid is over.
func _begin_step(sim: RefCounted, raid: Dictionary) -> bool:
	var attackers := living_ids(sim, raid.id)
	if pending(raid) > 0 and sim.clock >= float(raid.get("reinforcement_at", 0.0)):
		_reinforce(sim, raid, attackers.size())
		if raid.state != "active":
			return false
		attackers = living_ids(sim, raid.id)
	if attackers.is_empty():
		if pending(raid) == 0:
			finish_raid(sim, raid, true)
		return false
	if Engines.abandon(self, sim, attackers):
		return false
	var anchor := siege_origin(sim, raid)
	Engines.advance_stones(self, sim, raid, anchor)
	Warriors.advance_missiles(self, sim, raid, anchor)
	if not ensure_siege_target(sim, raid, anchor, attackers):
		return false
	formation.begin(sim, attackers)
	Tactics.update_auras(self, sim, attackers)
	var ladders: Dictionary = raid.get("ladders", {})
	for wall: String in ladders.keys():
		if not sim.data.buildings.has(wall):
			ladders.erase(wall)
	_turns_in_step = attackers.size()
	# Whoever is late comes first and has another turn of the new step after that. Nobody is late by more than a step.
	_turns = _turns.slice(-attackers.size()) + attackers
	return true

func _take_turns(sim: RefCounted, raid: Dictionary, count: int, sparing := false) -> void:
	if _turns.is_empty() or count <= 0:
		return
	var attackers: Array[String] = _turns.slice(0, count)
	_turns = _turns.slice(count)
	var anchor := siege_origin(sim, raid)
	_searches = 0
	for index in attackers.size():
		# The raid may end in the middle of a turn.
		if raid.state != "active":
			_turns.clear()
			return
		if sparing and _searches >= SEARCHES_AT_ONCE:
			_turns = attackers.slice(index) + _turns
			return
		var id := attackers[index]
		# An engine that is left behind goes in the middle of a step, and others fall between two ticks.
		if float(sim.data.bandits.get(id, {}).get("health", 0.0)) > 0.0:
			var bandit: Dictionary = sim.data.bandits[id]
			var facing := Vector2(float(bandit.get("facing_x", 0.0)), float(bandit.get("facing_y", 0.0)))
			advance_bandit(sim, raid, anchor, id, bandit)
			Warriors.turn(bandit, facing, Rules.SIM_STEP)
		# The approach is over with the first blow of either side.
		if float(sim.data.bandits.get(id, {}).get("swing_until", 0.0)) > 0.0:
			raid.engaged = true
		if not local_structure(sim, raid.owner, anchor, sim.data.buildings.get(raid.target, {})) \
				and not ensure_siege_target(sim, raid, anchor, living_ids(sim, raid.id)):
			_turns.clear()
			break

func start_raid(sim: RefCounted, raid: Dictionary, minute: int) -> void:
	var altar := _altar_of(sim, raid)
	if altar.is_empty():
		raid.state = "awaiting_settlement"
		return
	var center: Dictionary = sim.data.buildings[altar]
	var approach: Vector2i = sim.entrance_of(center)
	# The post may be won or lost after the lookouts have spoken. The raid then goes elsewhere, and that crossing is not on its way.
	if raid.get("way_target", altar) != altar:
		raid.way = {}
		raid.erase("side")
	raid.size = _group_size(sim, raid)
	var engine_count := _engine_count(raid)
	var first_count := mini(int(raid.size), _active_limit - engine_count)
	var fronts := _gather_fronts(sim, raid, center, altar, first_count, raid.get("way", {}))
	if fronts.is_empty():
		raid.state = "awaiting_settlement"
		_retry_spawn_at = sim.clock + Rules.SPAWN_RETRY
		return
	raid.spawned_count = 0
	raid.first_batch_size = 0
	for group in fronts:
		raid.first_batch_size += group.cells.size()
	_spawn_fronts(sim, raid, fronts, Vector2i(point(center).round()), approach)
	raid.owner = center.owner
	raid.target = altar
	raid.post = altar == Village.hall(sim)
	raid.siege_origin = [center.x, center.y]
	raid.spawned_at = sim.clock
	raid.spawned_minute = minute
	raid.state = "active"
	sim.RaidStats.begin(sim, raid)
	if not str(raid.get("scenario", "")).is_empty():
		sim.emit_world_sound("raid-drum", Vector2(approach))
	Engines.arrive(self, sim, raid)

func _gather_fronts(sim: RefCounted, raid: Dictionary, center: Dictionary, target: String, count: int,
		way: Dictionary) -> Array[Dictionary]:
	march.begin_groups()
	var planned := _plan_fronts(sim, raid, center, target, count, way)
	march.end_groups()
	return planned

func _plan_fronts(sim: RefCounted, raid: Dictionary, center: Dictionary, target: String, count: int,
		way: Dictionary) -> Array[Dictionary]:
	var approach: Vector2i = sim.entrance_of(center)
	var anchor := Vector2i(point(center).round())
	var blockers := siege_blockers(sim, center.owner, Vector2(anchor), target)
	var desired := mini(_front_count(raid), count)
	var share := ceili(float(count) / desired)
	if desired > 1 and not raid.has("spawned_count"):
		var crew_count := _engine_count(raid) * Engines.CREW
		share = clampi(maxi(share, crew_count + 1), 1, count - desired + 1)
	var primary: Array[Vector2i] = []
	if way.is_empty() and raid.has("side"):
		# The scouts have already been seen on this side.
		var side := Vector2i((Vector2(raid.side[0], raid.side[1]) * 100.0).round())
		primary = march.gather(self, sim, raid.id, center, approach, share, blockers, {}, March.direction_of(side))
	if primary.is_empty():
		primary = march.gather(self, sim, raid.id, center, approach, share, blockers, way)
	if primary.is_empty():
		return []
	var main_direction := March.direction_of(primary[0] - anchor)
	var planned: Array[Dictionary] = [{"cells": primary, "direction": main_direction}]
	if desired == 1:
		return planned
	var reserved := {}
	for cell in primary:
		reserved[cell] = true
	var left := count - primary.size()
	for axis: Vector2i in [-main_direction, Vector2i(-main_direction.y, main_direction.x), Vector2i(main_direction.y, -main_direction.x)]:
		if left <= 0 or planned.size() >= desired:
			break
		var share_left := ceili(float(left) / (desired - planned.size()))
		var cells: Array[Vector2i] = march.gather(self, sim, raid.id, center, approach, share_left, blockers, {}, axis, reserved)
		if cells.is_empty():
			continue
		planned.append({"cells": cells, "direction": axis})
		for cell in cells:
			reserved[cell] = true
		left -= cells.size()
	# The common search rebuilds once for the actual positions of all newly spawned groups.
	march.renew()
	return planned

func _spawn_fronts(sim: RefCounted, raid: Dictionary, groups: Array[Dictionary],
		anchor: Vector2i, approach: Vector2i) -> void:
	# The last men are picked for engine crews. Keep the main approach together.
	var fronts: Array[Dictionary] = []
	for group in groups:
		var axis: Vector2i = group.direction
		fronts.append({"x": anchor.x + axis.x * 15, "y": anchor.y + axis.y * 15, "dx": axis.x, "dy": axis.y})
	for index in range(groups.size() - 1, -1, -1):
		var group: Dictionary = groups[index]
		_spawn_group(sim, raid, group.cells, approach, group.direction)
	raid.fronts = fronts

func _spawn_group(sim: RefCounted, raid: Dictionary, cells: Array[Vector2i], approach: Vector2i,
		direction: Vector2i) -> void:
	var start := int(raid.spawned_count)
	var serial := int(raid.serial)
	for offset in cells.size():
		var cell := cells[offset]
		var facing := Vector2(approach - cell).normalized()
		var index := start + offset
		var id := ("bandit_first_%02d" % (index + 1)) if serial == 1 else "bandit_%d_%02d" % [serial, index + 1]
		sim.data.bandits[id] = Rules.warrior(int(raid.wave), index, int(raid.size), int(raid.get("first_batch_size", 0)), str(raid.get("scenario", "")))
		sim.data.bandits[id].merge({"raid_id": raid.id, "x": cell.x, "y": cell.y, "state": "advance",
			"swing_until": 0.0, "attack_at": sim.clock + float(offset) * 0.16, "facing_x": facing.x, "facing_y": facing.y,
			"front_x": direction.x, "front_y": direction.y})
	raid.spawned_count = start + cells.size()
	raid.reinforcement_at = sim.clock + REINFORCEMENT_SECONDS
	raid.erase("reinforcements_blocked_at")

func _reinforce(sim: RefCounted, raid: Dictionary, living: int) -> void:
	var left := pending(raid)
	var count := mini(left, _active_limit - living)
	if count < mini(left, 5):
		return
	var anchor := siege_origin(sim, raid)
	var center: Dictionary = sim.data.buildings.get(raid.target, {})
	if not local_structure(sim, raid.owner, anchor, center):
		if living > 0:
			return
		var alternatives := siege_objectives(sim, raid.owner, anchor, anchor)
		if alternatives.is_empty():
			finish_raid(sim, raid, false)
			return
		raid.target = alternatives[0]
		center = sim.data.buildings[raid.target]
	var ways: Dictionary = raid.get("way", {}).duplicate()
	var fronts := _gather_fronts(sim, raid, center, raid.target, count, ways)
	if fronts.is_empty() and count > 4:
		fronts = _gather_fronts(sim, raid, center, raid.target, 4, ways)
	if not fronts.is_empty():
		_spawn_fronts(sim, raid, fronts, Vector2i(anchor.round()), sim.entrance_of(center))
		return
	if not raid.has("reinforcements_blocked_at"):
		raid.reinforcements_blocked_at = sim.clock
	raid.reinforcement_at = sim.clock + Rules.SPAWN_RETRY
	if living == 0 and sim.clock - float(raid.reinforcements_blocked_at) >= SPAWN_BLOCKED_SECONDS:
		finish_raid(sim, raid, false)

## Everybody who plays right now brings raiders of his own.
static func _group_size(sim: RefCounted, raid: Dictionary) -> int:
	return Rules.force(int(raid.get("wave", 1)), int(raid.day), sim.sessions.size(), str(raid.get("scenario", "")))

static func _front_count(raid: Dictionary) -> int:
	return Rules.front_count(int(raid.get("wave", 1)), str(raid.get("scenario", "")))

static func _engine_count(raid: Dictionary) -> int:
	return Engines.train(int(raid.wave), str(raid.get("scenario", ""))).size()

## The great assault never turns aside to the second post.
static func _raid_post(sim: RefCounted, raid: Dictionary) -> String:
	return "" if Rules.is_final(raid) else Village.raid_target(sim, int(raid.get("serial", 1)))

func _altar_of(sim: RefCounted, raid: Dictionary) -> String:
	var post := _raid_post(sim, raid)
	return _settlement_altar(sim, 1 if Rules.is_final(raid) else int(raid.get("serial", 1))) if post.is_empty() else post

## The oldest settlement meets the first raid, then the raids go round every settlement in turn.
## Now and then a raid goes to the second post instead.
func raid_altar(sim: RefCounted, serial: int) -> String:
	var post := Village.raid_target(sim, serial)
	return _settlement_altar(sim, serial) if post.is_empty() else post

func _settlement_altar(sim: RefCounted, serial: int) -> String:
	var altars: Array[Array] = []
	for owner: String in sim.data.settlements:
		var altar: String = sim.altar_id(owner)
		if altar.is_empty():
			continue
		# Historical worlds have no founding timestamps. Their older altar IDs retain creation order.
		altars.append([float(sim.data.settlements[owner].get("founded_at", sim.data.buildings[altar].get("completed_at", -1.0))), altar])
	altars.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1].naturalnocasecmp_to(b[1]) < 0)
	return altars[(serial - 1) % altars.size()][1] if not altars.is_empty() else ""

func advance_bandit(sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, bandit: Dictionary) -> void:
	var position := point(bandit)
	Finishers.tend(bandit, sim.clock)
	if sim.is_pinned(id):
		return
	if Engines.is_engine(bandit.get("variant", "")):
		Engines.advance(self, sim, raid, anchor, id, bandit)
		return
	var targets := combat_targets(sim, position, anchor)
	if Engines.serve(self, sim, id, bandit, targets):
		return
	if (bandit.has("climb_wall") or targets.is_empty()) and Tactics.handle_ladders(self, sim, raid, id, bandit):
		return
	if (targets.is_empty() or bandit.get("variant", "") == "arsonist") and run_in(sim, raid, anchor, id, bandit):
		return
	if Bosses.is_boss(bandit.get("variant", "")) and Bosses.act(self, sim, raid, anchor, id, bandit, targets):
		return
	if Warriors.is_special(bandit.get("variant", "")) and Warriors.act(self, sim, raid, anchor, id, bandit, targets):
		return
	var speed: float = sim.snow_speed(id, Rules.BANDIT_SPEED * Bosses.pace(sim, bandit) * Warriors.pace(bandit) * Tactics.pace(sim, bandit))
	for target in targets:
		if target.get("elevated", false):
			continue
		var action := engage(sim, formation, id, bandit, target.id, target.position, speed)
		if action.is_empty():
			continue
		if action == "hit":
			var damage := Bosses.damage(sim, raid, bandit, Rules.BANDIT_DAMAGE)
			if target.guard:
				damage_guard(sim, sim.data.npcs[target.id], damage)
			else:
				sim.damage_player(target.id, damage * Clans.bonus(sim.clan_of(sim.settlement_owner(target.id)), "raid_damage"))
		return
	if _routes.get(id, {}).has("path"):
		_routes.erase(id)
	advance_siege(sim, raid, anchor, id, bandit)

## Shared by raiders and camp sentries. Only the first fighter in a crowded cell
## can swing. The others look for a free side or take a different target.
func engage(sim: RefCounted, group: Formation, id: String, actor: Dictionary, target: String, aim: Vector2, speed: float) -> String:
	var origin := point(actor)
	var cell := Vector2i(origin.round())
	var route: Dictionary = _routes.get(id, {})
	var path: Array = route.get("path", [])
	var too_far: bool = not path.is_empty() and Vector2(path.back()).distance_to(aim) > sim.MELEE_REACH
	var in_place: bool = path.is_empty() or path.back() == cell or too_far
	if in_place and not group.occupied(cell, id) and sim.in_melee_range(origin, aim, aim - origin):
		forget_actor_route(id)
		group.reserve(cell, id)
		group.engage(target)
		return "hit" if start_bandit_swing(sim, id, actor, target, aim) else "ready"
	# A second defender must not reset the retry delay for a blocked first one.
	if sim.clock < float(_unreachable.get(id, {}).get(target, 0.0)):
		return ""
	# Reuse the route already checked for a swing. A chase chooses a free
	# flank, unlike the direct routes used by guards and siege crews.
	var before := _searches
	if path.is_empty() or too_far or group.occupied(path.back(), id):
		var goal := Vector2i(aim.round())
		if route.get("goal") == goal and sim.clock < float(route.get("retry_at", 0.0)):
			return ""
		var places := group.flanks(sim, id, cell, aim)
		path = _route_choices(sim, cell, places, sim.ice, true) if not places.is_empty() else places
		if path.is_empty():
			_routes[id] = {"goal": goal, "retry_at": sim.clock + 0.3}
			if _searches > before:
				_unreachable.get_or_add(id, {})[target] = sim.clock + SIEGE_RETRY
			return ""
		group.take_flank(sim, id, cell, path)
		_routes[id] = {"goal": goal, "path": path}
	group.reserve(path.back(), id)
	if not follow_path(sim, actor, path, speed, Rules.SIM_STEP):
		_routes.erase(id)
		if _searches > before:
			_unreachable.get_or_add(id, {})[target] = sim.clock + SIEGE_RETRY
		return ""
	_siege_plans.erase(id)
	group.engage(target)
	actor.state = "chase"
	return "chase"

## From afar everybody runs, leaders and ordinary raiders alike. Returns false near the village and in the middle of a special move.
func run_in(sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, bandit: Dictionary) -> bool:
	if bandit.has("cast") or bandit.has("leap") or bandit.has("aim") or not march.is_running(self, anchor, id, bandit):
		return false
	if not march.advance(self, sim, raid, anchor, id, bandit, sim.snow_speed(id, March.SPEED * Tactics.pace(sim, bandit))):
		return false
	bandit.state = "advance"
	return true

func siege_origin(sim: RefCounted, raid: Dictionary) -> Vector2:
	var saved: Array = raid.get("siege_origin", [])
	if saved.size() == 2:
		return Vector2(float(saved[0]), float(saved[1]))
	var site: Dictionary = sim.data.buildings.get(raid.target, {})
	if site.get("owner") != raid.owner:
		site = sim.data.settlements.get(raid.owner, {})
	if site.is_empty():
		return Vector2.INF
	raid.siege_origin = [site.x, site.y]
	return point(site)

func ensure_siege_target(sim: RefCounted, raid: Dictionary, anchor: Vector2, attackers: Array[String]) -> bool:
	if local_structure(sim, raid.owner, anchor, sim.data.buildings.get(raid.target, {})):
		return true
	for target in siege_objectives(sim, raid.owner, anchor, anchor):
		for id in attackers:
			if not sim.data.bandits.has(id):
				continue
			var place := march.arrival(self, sim, raid, anchor, point(sim.data.bandits[id]))
			var plan := plan_attack(sim, raid.owner, anchor, target, place)
			if not plan.is_empty():
				raid.target = target
				if place == point(sim.data.bandits[id]):
					save_siege_plan(sim, id, target, plan)
				return true
	# The remaining group leaves when there is no local objective it can reach or breach.
	for id: String in sim.data.bandits.keys():
		if sim.data.bandits[id].get("raid_id") == raid.id:
			sim.data.bandits.erase(id)
			forget_actor_route(id)
	raid.target = ""
	finish_raid(sim, raid, false)
	return false

func siege_objectives(sim: RefCounted, owner: String, anchor: Vector2, near: Vector2) -> Array[String]:
	var objectives: Array[String] = []
	var distances := {}
	for id: String in sim.by_owner.get(owner, []):
		var building: Dictionary = sim.data.buildings.get(id, {})
		if local_structure(sim, owner, anchor, building) and not Placement.is_fence(building.type) and not Placement.is_trap(building.type) \
				and float(building.progress) >= 100.0:
			objectives.append(id)
			distances[id] = near.distance_squared_to(point(building))
	objectives.sort_custom(func(a: String, b: String) -> bool:
		return a < b if distances[a] == distances[b] else distances[a] < distances[b])
	return objectives

static func local_structure(sim: RefCounted, owner: String, anchor: Vector2, building: Dictionary) -> bool:
	return not owner.is_empty() and building.get("owner") == owner and float(building.get("hp", 0.0)) > 0.0 \
		and anchor.distance_squared_to(sim.building_attack_point(anchor, building)) <= VILLAGE_REACH * VILLAGE_REACH

func siege_blockers(sim: RefCounted, owner: String, anchor: Vector2, objective: String) -> Dictionary:
	var breaches := {}
	var blocked: Dictionary = sim.navigation_blockers()
	for id: String in sim.by_owner.get(owner, []):
		if id == objective:
			continue
		var building: Dictionary = sim.data.buildings.get(id, {})
		if local_structure(sim, owner, anchor, building):
			for cell in Placement.building_cells(building):
				if blocked.has(cell) and sim.world.is_walkable(cell):
					breaches[cell] = id
	return breaches

func advance_siege(sim: RefCounted, raid: Dictionary, anchor: Vector2, id: String, bandit: Dictionary) -> void:
	var position := point(bandit)
	var plan: Dictionary = _siege_plans.get(id, {})
	var objective := str(raid.target)
	var next_goal: Dictionary = sim.data.buildings.get(plan.get("objective", ""), {})
	if _front_count(raid) > 1 and not next_goal.is_empty() \
			and Placement.is_fence(next_goal.type) and not Placement.gate_open(next_goal) \
			and local_structure(sim, raid.owner, anchor, next_goal):
		objective = plan.objective
	var target: Dictionary = sim.data.buildings.get(plan.get("target", ""), {})
	var waiting: bool = not plan.has("target") and sim.clock < float(plan.get("retry_at", 0.0))
	if plan.get("objective") != objective or (not waiting and not local_structure(sim, raid.owner, anchor, target)) \
			or (plan.get("breach", false) and (Placement.gate_open(target) or sim.clock >= float(plan.retry_at))):
		var attack_axis := Vector2i(int(bandit.get("front_x", 0)), int(bandit.get("front_y", 0)))
		if _front_count(raid) > 1 and attack_axis != Vector2i.ZERO:
			objective = _flank_goal(sim, raid, anchor, attack_axis)
		plan = plan_attack(sim, raid.owner, anchor, objective, position, false, id)
		if plan.is_empty() and objective != raid.target:
			objective = raid.target
			plan = plan_attack(sim, raid.owner, anchor, objective, position, false, id)
		if plan.is_empty():
			for candidate in siege_objectives(sim, raid.owner, anchor, position):
				if candidate != raid.target:
					plan = direct_attack(sim, candidate, position, false, id)
					if not plan.is_empty():
						break
		if plan.has("path"):
			formation.take_flank(sim, id, Vector2i(position.round()), plan.path)
		save_siege_plan(sim, id, objective, plan)
		target = sim.data.buildings.get(plan.get("target", ""), {})
	var cell := Vector2i(position.round())
	if plan.has("target") and not formation.occupied(cell, id) and can_strike_structure(sim, position, target):
		formation.reserve(cell, id)
		var aim: Vector2 = sim.building_attack_point(position, target)
		if start_bandit_swing(sim, id, bandit, plan.target, aim):
			var damage := STRUCTURE_DAMAGE * float(bandit.get("structure", 1.0)) * Clans.bonus(sim.clan_of(raid.owner), "structure_damage")
			var result: String = sim.npc_attack_building(position, plan.target, damage)
			if result != "building_hit":
				_siege_plans.erase(id)
		return
	if not plan.get("path", []).is_empty():
		formation.reserve(plan.path.back(), id)
		if plan.path.size() == 1 and formation.occupied(plan.path[0], id):
			# When the whole perimeter is taken, wait for space instead of
			# stacking up on the last tile and searching again every step.
			save_siege_plan(sim, id, objective, {})
			bandit.state = "waiting"
			return
	if plan.has("path") and follow_path(sim, bandit, plan.path, sim.snow_speed(id, Rules.BANDIT_SPEED * Bosses.pace(sim, bandit) * Warriors.pace(bandit) * Tactics.pace(sim, bandit)), Rules.SIM_STEP):
		bandit.state = "advance"
		return
	if plan.has("target"):
		_siege_plans.erase(id)
	bandit.state = "waiting"

func _flank_goal(sim: RefCounted, raid: Dictionary, anchor: Vector2, direction: Vector2i) -> String:
	var result := str(raid.target)
	var best := INF
	for id: String in sim.by_owner.get(raid.owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if not Placement.is_fence(building.type) or Placement.gate_open(building) \
				or not local_structure(sim, raid.owner, anchor, building):
			continue
		var offset := Vector2i((point(building) - anchor).round())
		if not March.in_sector(offset, direction):
			continue
		var score := float(building.hp) + 4.0 * absf(Vector2(offset).cross(Vector2(direction)))
		if score < best or (score == best and id < result):
			best = score
			result = id
	return result

func save_siege_plan(sim: RefCounted, id: String, objective: String, plan: Dictionary) -> void:
	plan.objective = objective
	plan.retry_at = sim.clock + SIEGE_RETRY
	_siege_plans[id] = plan

func siege_plan(id: String) -> Dictionary:
	return _siege_plans.get(id, {})

func keep_siege_plan(id: String, plan: Dictionary) -> void:
	_siege_plans[id] = plan

## Those who are too heavy for the ice plan with `dry`. The others wade through a trench when there is no dry way.
func plan_attack(sim: RefCounted, owner: String, anchor: Vector2, objective: String, position: Vector2, dry := false, id := "") -> Dictionary:
	var may_wade: bool = not dry and sim.world.has_trenches()
	var cut_off := may_wade and position.distance_to(_moat_at) < MOAT_NEAR and absf(sim.clock - _moat_seen) < MOAT_MEMORY
	var plan := {} if cut_off else _plan_way(sim, owner, anchor, objective, position, dry, id)
	if plan.is_empty() and may_wade:
		if not cut_off:
			_moat_at = position
			_moat_seen = sim.clock
		_ford = Trenches.Ford.new(sim.world, sim.ice)
		plan = _plan_way(sim, owner, anchor, objective, position, false, id)
		_ford = null
	return plan

func _plan_way(sim: RefCounted, owner: String, anchor: Vector2, objective: String, position: Vector2, dry: bool, id: String) -> Dictionary:
	_searches += 1
	var direct := direct_attack(sim, objective, position, dry, id)
	if not direct.is_empty():
		return direct
	var breaches := siege_blockers(sim, owner, anchor, objective)
	if breaches.is_empty():
		return {}
	var blocked: Dictionary = sim.navigation_blockers().duplicate()
	for cell in breaches:
		blocked.erase(cell)
	var destination: Dictionary = sim.data.buildings[objective]
	while not breaches.is_empty():
		var approach := path_to_structure(sim, Vector2i(position.round()), destination, blocked, true, dry)
		var blocker := ""
		for cell: Vector2i in approach.get("path", []):
			if breaches.has(cell):
				blocker = breaches[cell]
				break
		if blocker.is_empty():
			break
		var plan := direct_attack(sim, blocker, position, dry, id)
		if not plan.is_empty():
			plan.breach = true
			return plan
		# A hypothetical crossing can approach a wide gate from an unusable side.
		for cell in Placement.building_cells(sim.data.buildings[blocker]):
			if breaches.erase(cell):
				blocked[cell] = blocker
	return {}

func direct_attack(sim: RefCounted, target: String, position: Vector2, dry := false, id := "") -> Dictionary:
	var building: Dictionary = sim.data.buildings[target]
	if (id.is_empty() or not formation.occupied(Vector2i(position.round()), id)) and can_strike_structure(sim, position, building):
		return {"target": target, "path": []}
	var approach := path_to_structure(sim, Vector2i(position.round()), building, sim.navigation_blockers(), false, dry, id)
	if not approach.is_empty():
		approach.target = target
	return approach

func path_to_structure(sim: RefCounted, origin: Vector2i, building: Dictionary, blocked: Dictionary, hypothetical := false, dry := false, id := "") -> Dictionary:
	var approaches: Array[Vector2i] = []
	if Placement.is_fence(building.type):
		approaches = Placement.fence_approaches(sim.world, building, blocked)
	else:
		var entry := Placement.entrance_of(building)
		var perimeter := {entry: true}
		for cell in Placement.building_cells(building):
			for offset: Vector2i in World.DIRECTIONS:
				perimeter[cell + offset] = true
		for side: Vector2i in perimeter:
			if not blocked.has(side) and sim.world.is_walkable(side):
				approaches.append(side)
	approaches.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if not id.is_empty() and formation.occupied(a, id) != formation.occupied(b, id):
			return not formation.occupied(a, id)
		var crowded: bool = sim.is_obstacle(a)
		if crowded != sim.is_obstacle(b):
			return not crowded
		return a.distance_squared_to(origin) < b.distance_squared_to(origin))
	var squeeze: Array[Vector2i] = []
	for goal in approaches:
		if not hypothetical and not can_strike_structure(sim, Vector2(goal), building):
			continue
		if origin == goal:
			return {"path": [goal]}
		var path: Array[Vector2i] = sim.find_way(origin, goal, blocked, 650, Vector2i.ZERO, 0, null if dry else (_ford if _ford != null else sim.ice))
		if sim.is_clear(path) and not path.is_empty():
			return {"path": path}
		if squeeze.is_empty():
			squeeze = path
	return {} if squeeze.is_empty() else {"path": squeeze}

static func can_strike_structure(sim: RefCounted, position: Vector2, building: Dictionary) -> bool:
	var aim: Vector2 = sim.building_attack_point(position, building)
	return position.distance_squared_to(aim) <= sim.MELEE_REACH * sim.MELEE_REACH \
		and sim.can_attack_building(position, building, aim - position, sim.MELEE_REACH)

func start_bandit_swing(sim: RefCounted, id: String, bandit: Dictionary, target: String, aim: Vector2) -> bool:
	bandit.state = "attack"
	face(bandit, aim - point(bandit))
	if sim.clock < float(bandit.get("attack_at", 0.0)) or sim.clock < float(_next_strike.get(target, 0.0)):
		return false
	_next_strike[target] = sim.clock + STRIKE_GAP
	var recovery := Rules.BANDIT_SWING_INTERVAL + (id.hash() % 3) * Rules.SIM_STEP
	bandit.attack_at = sim.clock + Tactics.attack_interval(bandit, Bosses.swing_interval(bandit, recovery))
	bandit.swing_until = sim.clock + 0.38
	return true

func combat_targets(sim: RefCounted, origin: Vector2, altar: Vector2) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	# The leash is the same for every defender this raider considers.
	var leash := maxf(Rules.PURSUIT_FROM_ALTAR, altar.distance_to(origin) + 1.0)
	var reach_squared := Rules.PURSUIT_RADIUS * Rules.PURSUIT_RADIUS
	for id: String in sim.sessions.values():
		if sim.clock < float(sim.intents.get(id, {}).get("grace_until", 0.0)) or sim.fallen.has(id):
			continue
		var where := point(sim.data.players[id])
		var distance := where.distance_squared_to(origin)
		if distance <= reach_squared and altar.distance_squared_to(where) <= leash * leash:
			targets.append({"id": id, "position": where, "guard": false, "distance": distance, "priority": formation.priority(id, distance),
				"elevated": sim.data.players[id].has("fort_stand")})
	for id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[id]
		if not npc.get("arrived", true) or not is_guard(npc) or npc.has("raid_recover_at") or float(npc.get("health", 100.0)) <= 0.0:
			continue
		var where := point(npc)
		var distance := where.distance_squared_to(origin)
		if distance <= reach_squared and altar.distance_squared_to(where) <= leash * leash:
			if Clans.FIGHTERS.get(npc.get("fighter", ""), {}).has("taunt"):
				distance *= 0.2
			targets.append({"id": id, "position": where, "guard": true, "distance": distance, "priority": formation.priority(id, distance),
				"elevated": npc.has("fort_stand")})
	if targets.size() > 1:
		targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.priority < b.priority if a.priority != b.priority else a.id < b.id)
	return targets

## The builder's side may be outside a sealed village. Pick an approach
## from the archer's side and keep that route until a new obstacle cuts it.
func plan_wall_guard(id: String, post_id: String) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var route_id := "guard/" + id
	var origin := Vector2i(point(sim.data.npcs[id]).round())
	var wall: Dictionary = sim.data.buildings[post_id]
	var choices := Placement.fence_approaches(sim.world, wall, sim.footprint)
	_routes.erase(route_id)
	if origin in choices:
		return true
	choices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(origin) < b.distance_squared_to(origin))
	var path := _route_choices(sim, origin, choices, null)
	if path.is_empty():
		return false
	_routes[route_id] = {"post": post_id, "goal": path.back(), "path": path}
	return true

func tick_guard(id: String, npc: Dictionary, interval: float) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var route_id := "guard/" + id
	if npc.has("raid_recover_at") and Wounded.waits(sim, id, npc):
		return true
	if npc.has("fort_order") and not npc.has("fort_stand"):
		var post: Dictionary = sim.data.buildings.get(npc.fort_order, {})
		if post.get("owner") != npc.owner or sim.Fortifications.deck_height(post) <= 0.0 \
				or (sim.Fortifications.is_wall_deck(post) and sim.Fortifications.wall_armed(post)):
			npc.erase("fort_order")
			_routes.erase(route_id)
		else:
			var post_id: String = npc.fort_order
			if sim.Fortifications.ascend(sim, npc, npc.owner, post_id) == "fort_climbed":
				_routes.erase(route_id)
			elif sim.Fortifications.is_wall_deck(post):
				var route: Dictionary = _routes.get(route_id, {})
				if route.get("post") != post_id or route.path.is_empty() or not open_cell(sim, route.path[0]):
					if not plan_wall_guard(id, post_id):
						npc.erase("fort_order")
						return false
					route = _routes.get(route_id, {})
				if not follow_path(sim, npc, route.get("path", []), 2.6, interval):
					npc.erase("fort_order")
					_routes.erase(route_id)
			else:
				move_actor(sim, route_id, npc, sim.entrance_of(post), 2.6, interval)
			return true
	var elevated := str(npc.get("fort_stand", ""))
	var raid: Dictionary = sim.data.first_raid
	if not is_guard(npc) or raid.state != "active" or sim.clock <= float(raid.spawned_at):
		_routes.erase(route_id)
		return not elevated.is_empty()
	var origin := point(npc)
	var fighter: Dictionary = Clans.FIGHTERS.get(npc.get("fighter", ""), {})
	if fighter.has("healing"):
		heal_allies(sim, npc, float(fighter.healing) * interval)
	var pursuit := Clans.FIGHTER_PURSUIT if not fighter.is_empty() else Rules.PURSUIT_RADIUS
	var speed: float = sim.snow_speed(id, float(fighter.get("speed", Rules.GUARD_SPEED)))
	# Defenders need their feet to fight. Raiders strike even from the ground.
	var lying: bool = sim.is_prone(id)
	# Those on their knees are left to the heroes. Whoever is too far away is not worth sorting.
	var targets := living_ids(sim, raid.id).filter(func(other: String) -> bool:
		return origin.distance_squared_to(point(sim.data.bandits[other])) <= pursuit * pursuit and not Finishers.kneels(sim.data.bandits[other]))
	targets.sort_custom(func(a: String, b: String) -> bool:
		return origin.distance_squared_to(point(sim.data.bandits[a])) < origin.distance_squared_to(point(sim.data.bandits[b])))
	npc.swing = sim.clock < float(npc.get("swing_until", 0.0))
	for target in targets:
		var where := point(sim.data.bandits[target])
		if not fighter.is_empty() and fighter_reaches(sim, origin, where, fighter, elevated):
			_routes.erase(route_id)
			npc.state = "guard"
			npc.working = false
			if not lying:
				fighter_strike(sim, npc, fighter, target, origin)
			return true
		if not elevated.is_empty():
			continue
		if sim.in_melee_range(origin, where, where - origin):
			_routes.erase(route_id)
			npc.state = "guard"
			npc.working = false
			if not lying and sim.clock >= float(npc.get("raid_attack_at", 0.0)):
				npc.raid_attack_at = sim.clock + Rules.GUARD_SWING_INTERVAL / sim.RaidRewards.factor(sim.data, npc.owner, "guard_speed")
				npc.swing_until = sim.clock + 0.38
				npc.swing = true
				var jobs: RefCounted = sim.worker_system.jobs
				if not Items.is_weapon(npc.get("tool", "")):
					jobs.equip_from_bag(npc, ResidentJobs.HUNT_TOOLS, "tool")
				var tool: String = npc.get("tool", "")
				var damage: float = sim.strike_damage(npc, float(sim.MELEE_DAMAGE.get(tool, Rules.GUARD_DAMAGE)))
				damage *= Engines.factor(sim.data.bandits[target].get("variant", ""), tool)
				if hit(target, damage, origin, false, tool, "guard") != "miss" and Items.is_weapon(tool):
					jobs.wear_tool(sim, id, npc)
					npc.state = "guard"
			return true
		if move_actor(sim, route_id, npc, sim.standing_cell(where), speed, minf(interval, 0.25), true):
			npc.state = "guard"
			npc.working = false
			return true
	_routes.erase(route_id)
	return not elevated.is_empty()

func fighter_reaches(sim: RefCounted, origin: Vector2, target: Vector2, fighter: Dictionary, elevated := "") -> bool:
	if not fighter.has("reach"):
		return sim.in_melee_range(origin, target, target - origin)
	var reach := float(fighter.reach)
	return origin.distance_squared_to(target) <= reach * reach and sim.can_shoot(origin, target, elevated)

func fighter_strike(sim: RefCounted, npc: Dictionary, fighter: Dictionary, target: String, origin: Vector2) -> void:
	if sim.clock < float(npc.get("raid_attack_at", 0.0)):
		return
	npc.raid_attack_at = sim.clock + float(fighter.interval) / sim.RaidRewards.factor(sim.data, npc.owner, "guard_speed")
	npc.swing_until = sim.clock + 0.38
	npc.swing = true
	var damage: float = sim.strike_damage(npc, float(fighter.damage))
	if fighter.get("weapon") == "bow":
		damage *= sim.RaidRewards.factor(sim.data, npc.owner, "archer_power")
	var where := point(sim.data.bandits[target])
	var ranged := fighter.has("reach")
	damage *= Engines.factor(sim.data.bandits[target].get("variant", ""), "", ranged)
	var station := str(npc.get("fort_stand", ""))
	if not station.is_empty() and sim.data.buildings.has(station):
		sim.RaidStats.fired(sim.data.first_raid, station, sim.data.buildings[station].type, "guard")
	hit(target, damage, origin, ranged, str(fighter.get("weapon", "")), "guard", station)
	if fighter.has("splash"):
		for other in living_ids(sim, sim.data.first_raid.id):
			if other != target and point(sim.data.bandits[other]).distance_to(where) <= Clans.SPLASH_RADIUS:
				hit(other, damage * float(fighter.splash), origin, true, "", "guard")

func heal_allies(sim: RefCounted, healer: Dictionary, amount: float) -> void:
	amount *= sim.RaidRewards.factor(sim.data, healer.owner, "healing")
	var origin := point(healer)
	for id: String in sim.sessions.values():
		var player: Dictionary = sim.data.players[id]
		if sim.settlement_owner(id) == healer.owner and not sim.fallen.has(id) and origin.distance_to(point(player)) <= Clans.HEALING_RADIUS:
			player.health = minf(sim.Heroes.max_health(player), float(player.health) + amount)
	for npc: Dictionary in sim.data.npcs.values():
		if npc.owner == healer.owner and not npc.has("raid_recover_at") and origin.distance_to(point(npc)) <= Clans.HEALING_RADIUS:
			npc.health = minf(float(npc.get("max_health", 100.0)), float(npc.get("health", 100.0)) + amount)

func damage_guard(sim: RefCounted, npc: Dictionary, damage: float) -> void:
	var health := float(npc.get("health", 100.0))
	if health <= 0.0 or npc.has("raid_recover_at"):
		return
	damage *= Clans.bonus(sim.clan_of(npc.owner), "raid_damage")
	damage *= float(Clans.FIGHTERS.get(npc.get("fighter", ""), {}).get("armor", 1.0))
	npc.health = maxf(0.0, health - damage)
	if npc.health <= 0.0:
		var id := str(sim.data.npcs.find_key(npc))
		sim.RaidStats.defender(sim.data.first_raid, id, npc, false)
		Wounded.fall(sim, npc)

func hit(id: String, damage: float, attacker_position: Vector2, ranged := false, weapon := "", source := "", device := "") -> String:
	var sim: RefCounted = _simulation.get_ref()
	var raid: Dictionary = sim.data.first_raid
	var bandit: Dictionary = sim.data.bandits.get(id, {})
	if raid.state != "active" or bandit.get("raid_id") != raid.id or not is_finite(damage) or damage <= 0.0 or not attacker_position.is_finite():
		return "miss"
	if float(bandit.get("health", 0.0)) <= 0.0:
		return "miss"
	var where := point(bandit)
	if not ranged and not sim.in_melee_range(attacker_position, where, where - attacker_position):
		return "miss"
	raid.engaged = true
	var blocked := Warriors.blocks(sim, id, bandit, attacker_position)
	var split := false
	if blocked:
		split = Finishers.wear_shield(bandit, damage, weapon, ranged, float(Warriors.KINDS.shieldman.health), sim.clock)
		damage *= Warriors.SHIELD_SHARE
		bandit.blocked_at = sim.clock
		sim.emit_world_sound("shield-block", where)
	damage = minf(float(bandit.health), Tactics.incoming_damage(sim, bandit, damage, weapon))
	if damage >= float(bandit.health) and source == "hero" and not ranged and not weapon.is_empty() and Finishers.should_kneel(sim, id, bandit):
		sim.RaidStats.damage(raid, maxf(0.0, damage - 1.0), source, device, false, false, false, {})
		Finishers.kneel(sim, id, bandit)
		return "bandit_kneels"
	bandit.health = float(bandit.health) - damage
	if bandit.health > 0.0:
		sim.RaidStats.damage(raid, damage, source, device, false, false, false, {})
		Warriors.hurt(sim, bandit)
		if split:
			return "shield_split"
		return "bandit_blocked" if blocked else "bandit_hit"
	var variant := str(bandit.get("variant", ""))
	var loot := Rules.loot(int(sim.data.seed), id, variant)
	sim.RaidStats.damage(raid, damage, source, device, true, Bosses.is_boss(variant), Engines.is_engine(variant), loot)
	if source != "hero" and not Engines.is_engine(variant):
		Chronicle.add(sim, "", "kills")
	if not sim.drop_materials(where, loot, id):
		var pending: Dictionary = raid.get("loot_pending", {})
		pending[id] = {"x": where.x, "y": where.y, "items": loot}
		raid.loot_pending = pending
	sim.mark_slain(id, where)
	Traces.raider_fell(sim, id, where)
	sim.data.bandits.erase(id)
	forget_actor_route(id)
	if Bosses.is_boss(variant):
		Bosses.fallen(self, sim, raid)
	if pending(raid) == 0 and living_ids(sim, raid.id).is_empty():
		finish_raid(sim, raid, true)
	return "bandit_defeated"

func retry_loot(sim: RefCounted, raid: Dictionary) -> void:
	var pending: Dictionary = raid.get("loot_pending", {})
	if pending.is_empty() or sim.clock < _retry_loot_at:
		return
	_retry_loot_at = sim.clock + 1.0
	for id: String in pending.keys():
		var parcel: Dictionary = pending[id]
		if sim.drop_materials(point(parcel), parcel.items, id):
			pending.erase(id)

func finish_raid(sim: RefCounted, raid: Dictionary, repelled: bool) -> void:
	if raid.state == "completed":
		return
	_next_strike.clear()
	raid.state = "completed"
	raid.repelled = repelled
	if repelled:
		sim.data.raids_repelled[raid.owner] = int(sim.data.raids_repelled.get(raid.owner, 0)) + 1
		sim.grant_settlement_xp(raid.owner, sim.Heroes.XP.raid + sim.Heroes.XP.raid_wave * int(raid.get("wave", 1)), true)
		sim.RaidRewards.award(sim, raid)
		sim.newcomers.raid_repelled(raid)
	sim.newcomers.raid_over(raid)
	raid.completed_at = sim.clock
	Traces.raid_over(sim, raid)
	Wounded.raid_over(sim)
	sim.RaidStats.finish(sim, raid, repelled)
	raid.erase("stones")
	raid.erase("missiles")
	raid.erase("ladders")

## After the thaw raiders who can no longer reach the village go home.
func leave_stranded(sim: RefCounted, ids: Array) -> void:
	var raid: Dictionary = sim.data.first_raid
	if raid.state != "active":
		return
	var anchor := siege_origin(sim, raid)
	for id: String in ids:
		var bandit: Dictionary = sim.data.bandits.get(id, {})
		# Those in the water are judged when they climb out.
		if bandit.get("raid_id") != raid.id or sim.in_water(point(bandit)) \
				or not local_structure(sim, raid.owner, anchor, sim.data.buildings.get(raid.target, {})):
			continue
		if plan_attack(sim, raid.owner, anchor, raid.target, march.arrival(self, sim, raid, anchor, point(bandit))).is_empty():
			sim.data.bandits.erase(id)
			forget_actor_route(id)

func forget_actor_route(id: String) -> void:
	_routes.erase(id)
	_unreachable.erase(id)
	_siege_plans.erase(id)
	march.forget(id)

func move_actor(sim: RefCounted, id: String, actor: Dictionary, goal: Vector2i, speed: float, interval: float, alternate := false) -> bool:
	var origin := Vector2i(point(actor).round())
	var route: Dictionary = _routes.get(id, {})
	var previous: Vector2i = route.get("goal", goal)
	var path: Array = route.get("path", [])
	if path.is_empty() or previous.distance_squared_to(goal) > 2:
		if previous == goal and sim.clock < float(route.get("retry_at", 0.0)):
			return false
		# Defenders stay on their bank, so that the thaw does not part them from the village.
		path = route_to(sim, origin, goal, alternate, null if actor.has("owner") else sim.ice)
		if path.is_empty():
			_routes[id] = {"goal": goal, "retry_at": sim.clock + 0.3}
			return false
		_routes[id] = {"goal": goal, "path": path}
	if follow_path(sim, actor, path, speed, interval):
		return true
	_routes.erase(id)
	return false

func follow_path(sim: RefCounted, actor: Dictionary, path: Array, speed: float, interval: float) -> bool:
	if path.is_empty() or not (open_cell(sim, path[0]) or _wades(sim, actor, path[0])):
		return false
	var waypoint: Vector2i = path[0]
	var start := point(actor)
	var moved := start.move_toward(Vector2(waypoint), speed * sim.Wind.pace(Vector2(waypoint) - start, sim.wind) * interval)
	face(actor, moved - start)
	actor.x = moved.x
	actor.y = moved.y
	if moved.is_equal_approx(Vector2(waypoint)):
		path.pop_front()
	return true

## Residents and engines stay out of a trench. What a raider does in the water is up to _advance_sunk of the simulation.
static func _wades(sim: RefCounted, actor: Dictionary, cell: Vector2i) -> bool:
	return sim.world.is_trench(cell) and not actor.has("owner") and not Engines.is_engine(actor.get("variant", ""))

## The water ahead of a raider and the first cell behind it.
func crossing(sim: RefCounted, id: String) -> Array:
	var ahead := []
	for cell: Vector2i in _siege_plans.get(id, {}).get("path", []):
		ahead.append(cell)
		if open_cell(sim, cell):
			return ahead
	return march.crossing(self, sim, Vector2i(point(sim.data.bandits[id]).round()))

func route_to(sim: RefCounted, origin: Vector2i, goal: Vector2i, alternate: bool, ice: RefCounted) -> Array[Vector2i]:
	var choices: Array[Vector2i] = [goal]
	if alternate:
		for offset: Vector2i in World.DIRECTIONS:
			choices.append(goal + offset)
	return _route_choices(sim, origin, choices, ice)

func _route_choices(sim: RefCounted, origin: Vector2i, choices: Array[Vector2i], ice: RefCounted, melee := false) -> Array[Vector2i]:
	var squeeze: Array[Vector2i] = []
	var searched := false
	for tile in choices:
		if tile == origin or not open_cell(sim, tile):
			continue
		if melee:
			var lane := Formation.clear_lane(sim, origin, tile)
			if not lane.is_empty():
				return lane
		if not searched:
			_searches += 1
			searched = true
		var path: Array[Vector2i] = sim.find_way(origin, tile, sim.navigation_blockers(), 650, Vector2i.ZERO, 0, ice)
		if sim.is_clear(path) and not path.is_empty():
			return path
		if squeeze.is_empty():
			squeeze = path
	return squeeze

static func living_ids(sim: RefCounted, raid_id: String) -> Array[String]:
	var live: Array[String] = []
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.get("raid_id") == raid_id and float(bandit.get("health", 0.0)) > 0.0:
			live.append(id)
	return live

static func is_guard(npc: Dictionary) -> bool:
	return Tempers.defends(npc)

static func open_cell(sim: RefCounted, tile: Vector2i) -> bool:
	return not sim.navigation_blockers().has(tile) and sim.can_cross(Vector2(tile))

static func dry_cell(sim: RefCounted, tile: Vector2i) -> bool:
	return not sim.navigation_blockers().has(tile) and sim.is_land_open(tile)

static func face(actor: Dictionary, direction: Vector2) -> void:
	if direction.length_squared() > 0.001:
		var heading := direction.normalized()
		actor.facing_x = heading.x
		actor.facing_y = heading.y

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))

