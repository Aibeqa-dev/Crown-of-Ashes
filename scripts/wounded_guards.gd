extends RefCounted
## A defender who falls in a raid lies wounded and waits for help. A hero lifts them, or the others do when the raid is over.
## Whoever waits too long dies and gets a grave with a name behind the village.
## Only the server runs it. The world keeps the graves under "graves".

const Drifts = preload("res://scripts/snow_drifts.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const Village = preload("res://scripts/lost_village.gd")

const WAIT_SECONDS := 60.0
## After the raid the others need a moment to come.
const HELP_SECONDS := 3.0
const HEALTH_SHARE := 0.35
## Graves stand in rows on free land, first at this distance from the middle of the village.
const NEAREST := 13
const FARTHEST := 24
const ROW := 5
const ROWS := 4
const MOST_GRAVES := 60
const KNOWN_AROUND := 9

## The defender has no health left. Outside of a raid people get up by themselves.
static func fall(sim: RefCounted, npc: Dictionary) -> void:
	npc.raid_recover_at = sim.clock + Rules.GUARD_RECOVERY
	if sim.data.first_raid.state == "active":
		npc.fell_at = sim.clock
		npc.raid_recover_at = sim.clock + WAIT_SECONDS
	npc.state = "downed"
	npc.working = false
	npc.swing = false

## Returns whether the defender still lies there, or is no more.
static func waits(sim: RefCounted, id: String, npc: Dictionary) -> bool:
	if sim.clock < float(npc.raid_recover_at):
		npc.state = "downed"
		npc.working = false
		npc.swing = false
		return true
	if sim.data.first_raid.state == "active" and npc.has("fell_at"):
		_bury(sim, id, npc)
		return true
	_rise(npc, 1.0)
	return false

static func lift(sim: RefCounted, helper: String, id: String) -> String:
	var npc: Dictionary = sim.data.npcs[id]
	var from: Vector2 = sim.position(sim.data.players[helper])
	var to: Vector2 = sim.position(npc)
	if not npc.has("raid_recover_at"):
		return "lift_late"
	if not sim.teamwork.carrier_of(id).is_empty():
		return "carry_taken"
	if from.distance_to(to) > Fallen.REACH or not sim._attack_path_clear(from, to, "", false):
		return "lift_far"
	if sim.fallen.has(helper) or sim.is_swimming(sim.data.players[helper]):
		return "in_water"
	_rise(npc, HEALTH_SHARE)
	sim.Chronicle.add(sim, helper, "saved")
	sim.emit_world_sound("level-up", to)
	return "guard_lifted"

## Another resident has helped, see resident_rescuers.gd.
static func lift_by_resident(sim: RefCounted, npc: Dictionary) -> void:
	_rise(npc, HEALTH_SHARE)
	sim.Chronicle.add(sim, "", "saved")
	sim.emit_world_sound("level-up", sim.position(npc))

## The raid is over, so nobody dies of these wounds any more.
static func raid_over(sim: RefCounted) -> void:
	for npc: Dictionary in sim.data.npcs.values():
		if npc.has("raid_recover_at"):
			npc.raid_recover_at = minf(float(npc.raid_recover_at), sim.clock + HELP_SECONDS)

## What everybody sees of a wounded defender: the same as of a fallen hero.
static func show(npc: Dictionary, clock: float, public: Dictionary) -> void:
	if npc.has("raid_recover_at") and npc.has("fell_at"):
		public.fallen = _state(npc, clock)
		public.snow = Drifts.FALL if clock - float(npc.fell_at) < Drifts.FALL_SECONDS else Drifts.CRAWL

static func overview(sim: RefCounted) -> Dictionary:
	var result := {}
	if sim.data.first_raid.state == "active":
		for id: String in sim.data.npcs:
			var npc: Dictionary = sim.data.npcs[id]
			if npc.has("raid_recover_at") and npc.has("fell_at"):
				result[id] = _state(npc, sim.clock)
				result[id].carried = not sim.teamwork.carrier_of(id).is_empty()
				result[id].merge({"name": npc.name, "x": npc.x, "y": npc.y})
	return result

static func graves(sim: RefCounted, point: Vector2, is_explored: Callable) -> Array:
	return sim.data.get("graves", []).filter(func(grave: Dictionary) -> bool:
		return sim.position(grave).distance_to(point) <= sim.SNAPSHOT_RANGE and is_explored.call(Vector2i(sim.position(grave))))

static func _state(npc: Dictionary, clock: float) -> Dictionary:
	return {"left": snappedf(maxf(0.0, float(npc.raid_recover_at) - clock), 0.1), "wait": WAIT_SECONDS, "lifted": 0.0, "helped": false, "carried": false}

static func _rise(npc: Dictionary, share: float) -> void:
	npc.health = float(npc.get("max_health", 100.0)) * share
	npc.erase("raid_recover_at")
	npc.erase("fell_at")
	npc.state = "idle"

static func _bury(sim: RefCounted, id: String, npc: Dictionary) -> void:
	var goods := Pack.summary(npc.get("bag", []))
	for item: String in npc.get("cargo", {}):
		goods[item] = maxi(int(goods.get(item, 0)), int(npc.cargo[item]))
	sim.ruins.leave_goods("grave:" + id, sim.position(npc), goods)
	sim.RaidStats.defender(sim.data.first_raid, id, npc, true)
	sim.Chronicle.lose(sim, npc.name)
	Traces.mourn(sim)
	var list: Array = sim.data.get_or_add("graves", [])
	var middle: Dictionary = Village.center_for(sim, npc)
	var place := _free_place(sim, list, Vector2i(sim.position(npc if middle.is_empty() else middle).round()))
	if list.size() >= MOST_GRAVES:
		list.pop_front()
	var grave := {"name": npc.name, "at": sim.calendar_time(), "x": place.x, "y": place.y}
	if npc.has("temper"):
		grave.temper = npc.temper
	list.append(grave)
	sim.data.first_raid.get_or_add("lost", []).append(grave.duplicate())
	# The whole village knows where its dead lie.
	for history: Dictionary in sim.data.exploration.values():
		Fog.survey(history, [Vector3i(place.x, place.y, KNOWN_AROUND)], Fog.world_limits(sim.world))
	sim._last_fog.clear()
	sim.worker_system.forget(id)
	sim.raid.forget_actor_route("guard/" + id)
	sim.data.npcs.erase(id)

## The next place in the rows of the graveyard, or a new graveyard where there is none near this village.
static func _free_place(sim: RefCounted, list: Array, middle: Vector2i) -> Vector2i:
	var taken := {}
	var corner := Vector2i.MAX
	for grave: Dictionary in list:
		var cell := Vector2i(sim.position(grave))
		taken[cell] = true
		if corner == Vector2i.MAX and cell.distance_to(middle) <= FARTHEST + ROW:
			corner = cell
	if corner == Vector2i.MAX:
		corner = _graveyard(sim, middle)
	for place in ROW * ROWS * 3:
		var cell := corner + Vector2i(place % ROW, place / ROW * 2)
		if not taken.has(cell) and _is_free(sim, cell):
			return cell
	return corner

## The nearest ground with room for the rows. In a cramped place the best of what there is.
static func _graveyard(sim: RefCounted, middle: Vector2i) -> Vector2i:
	var best := middle + Vector2i(0, NEAREST)
	var most := -1
	for reach in range(NEAREST, FARTHEST, 2):
		for turn in 16:
			var corner := middle + Vector2i((Vector2.from_angle(TAU * turn / 16.0) * reach).round())
			var room := 0
			for place in ROW * ROWS:
				room += int(_is_free(sim, corner + Vector2i(place % ROW, place / ROW * 2)))
			if room == ROW * ROWS:
				return corner
			if room > most:
				most = room
				best = corner
	return best

static func _is_free(sim: RefCounted, cell: Vector2i) -> bool:
	return sim.world.is_walkable(cell) and not sim.world.is_water(cell) and not sim.footprint.has(cell) \
		and sim.world.resource_at(cell).is_empty() and not sim.world._is_road(cell)
