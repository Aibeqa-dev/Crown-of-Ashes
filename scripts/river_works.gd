extends RefCounted
## Bridges that people break and mend, and old dams that let the water loose on whoever wades through the ford below.
## The places come from river_sites.gd, the host keeps what has become of them in data.river_works.
##
## A bridge is whole or broken. A dam goes through its states in turn: a ruin that has to be mended, then the water
## gathers behind it, then somebody pulls the lever, and after the flood it is a ruin again.

const Sites = preload("res://scripts/river_sites.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")

const RUIN := "ruin"
const FILLING := "filling"
const READY := "ready"
const FLOOD := "flood"
const REACH := 2.0
const BREAK_SECONDS := 5.0
const MEND_SECONDS := 10.0
const DAM_SECONDS := 16.0
const SETTLE_SECONDS := 0.4
## A quarter of a day.
const FILL_SECONDS := 120.0
const BRIDGE_PRICE := {"wood": 6}
const DAM_PRICE := {"wood": 10, "stone": 6}
const BRIDGE_REMAINS := {"wood": 3}
## The front runs so many cells a second, and the water stays high for so long behind it.
const FRONT_SPEED := 7.0
const HIGH_SECONDS := 9.0
## Whoever stands in the bed is swept away. On the banks the water only knocks people about.
const BED_DAMAGE := 160.0
const BANK_DAMAGE := 26.0
const HERO_BED_DAMAGE := 30.0
const HERO_BANK_DAMAGE := 6.0
const HERO_BED_PUSH := 6.5
const HERO_BANK_PUSH := 3.5
const STAGGER := 1.6
## People wade through a ford at this speed at most.
const FORD_PACE := 1.1

## The places that this world has. An old village may stand where a bridge would be, then the place is left out.
var plan: Dictionary[String, Dictionary] = {}
## Grows with every change of the ways over the water.
var revision := 0

var _busy: Dictionary[String, Dictionary] = {}
## Who has been hit by the flood of a dam already.
var _struck := {}

func open(sim: RefCounted) -> void:
	plan = {}
	_busy.clear()
	_struck.clear()
	if not sim.data.get("river_works") is Dictionary:
		sim.data.river_works = {}
	var states: Dictionary = sim.data.river_works
	var known := Sites.plan(sim.world)
	for id in known:
		if _is_free(sim, known[id]):
			plan[id] = known[id]
	# A dam is worth nothing without its ford.
	for id: String in plan.keys():
		if plan[id].kind == Sites.DAM and not plan.has(plan[id].ford):
			plan.erase(id)
	for id: String in states.keys():
		if not plan.has(id):
			states.erase(id)
	for id in plan:
		if states.has(id):
			continue
		match plan[id].kind:
			Sites.BRIDGE: states[id] = {"broken": false, "seconds": 0.0}
			Sites.DAM: states[id] = {"state": RUIN, "seconds": 0.0}
	sim.world.set_river(channels_of(plan), shallows_of(plan))
	_lay(sim)

## Nothing of an older world is flooded or built over.
static func _is_free(sim: RefCounted, site: Dictionary) -> bool:
	for cell: Vector2i in site.cells + [site.near, site.far]:
		if sim.footprint.has(cell) or sim.world.is_trench(cell):
			return false
	for group: String in ["rescue_camps", "expedition_sites"]:
		for record: Dictionary in sim.data.get(group, {}).values():
			var at := Vector2i(Placement.point(record).round())
			if site.cells.any(func(cell: Vector2i) -> bool: return cell.distance_squared_to(at) <= 2):
				return false
	return true

static func channels_of(sites: Dictionary[String, Dictionary]) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for site in sites.values():
		for cell: Vector2i in site.get("channel", []):
			cells[cell] = true
	return cells

static func shallows_of(sites: Dictionary[String, Dictionary]) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for site in sites.values():
		if site.kind == Sites.FORD:
			for cell: Vector2i in site.cells:
				cells[cell] = true
	return cells

## Brings the ways over the water in line with the public states. The host and the guests both use this.
static func lay(world: World, sites: Dictionary[String, Dictionary], states: Dictionary) -> bool:
	var decks: Dictionary[Vector2i, bool] = {}
	var fords: Dictionary[Vector2i, bool] = {}
	var dams: Dictionary[Vector2i, bool] = {}
	for id in sites:
		var site := sites[id]
		match site.kind:
			Sites.BRIDGE:
				if not states.get(id, {}).get("broken", false):
					for cell: Vector2i in site.cells:
						if world.is_water(cell):
							decks[cell] = true
			Sites.DAM:
				for cell: Vector2i in site.cells:
					dams[cell] = true
				if not states.get(id, {}).get("shut", false):
					for cell: Vector2i in sites.get(site.ford, {}).get("cells", []):
						fords[cell] = true
	return world.set_crossings(decks, fords, dams)

## What everybody learns: the state of every bridge and dam, and how far the work or the water has come.
func public(sim: RefCounted) -> Dictionary:
	var shown := {}
	for id in plan:
		if plan[id].kind == Sites.FORD:
			continue
		var state: Dictionary = sim.data.river_works[id]
		var record := {}
		if plan[id].kind == Sites.BRIDGE:
			record.broken = state.broken
		else:
			record.state = state.state
			record.shut = state.get("shut", false)
			if state.state == FILLING:
				record.share = snappedf(clampf((sim.clock - float(state.at)) / FILL_SECONDS, 0.0, 1.0), 0.05)
			elif state.state == FLOOD:
				record.age = snappedf(sim.clock - float(state.at), 0.05)
		shown[id] = record
	return shown

## The work of a hero: the place, the finished share and the point to look at.
func labor(sim: RefCounted, id: String) -> Dictionary:
	if not _busy.has(id):
		return {}
	var site: String = _busy[id].site
	return {"site": site, "at": work_point(plan[site], sim.position(sim.data.players[id])),
		"share": snappedf(clampf(float(sim.data.river_works[site].seconds) / _seconds(sim, site), 0.0, 1.0), 0.02)}

## The near edge of a bridge or a dam.
static func work_point(site: Dictionary, from: Vector2) -> Vector2:
	var ends: Array[Vector2] = [Vector2(site.near) + Vector2(site.along) * 0.7, Vector2(site.far) - Vector2(site.along) * 0.7]
	return ends[0] if from.distance_squared_to(ends[0]) <= from.distance_squared_to(ends[1]) else ends[1]

## The bridge or the dam whose end is in reach, or "".
static func nearby(sites: Dictionary[String, Dictionary], from: Vector2) -> String:
	var found := ""
	var closest := REACH * REACH
	for id in sites:
		var site := sites[id]
		if site.kind == Sites.FORD:
			continue
		for bank: Vector2i in [site.near, site.far]:
			var distance := from.distance_squared_to(Vector2(bank))
			if distance <= closest:
				closest = distance
				found = id
	return found

static func _is_beside(site: Dictionary, from: Vector2) -> bool:
	return minf(from.distance_squared_to(Vector2(site.near)), from.distance_squared_to(Vector2(site.far))) <= REACH * REACH

static func price(kind: String) -> Dictionary:
	return DAM_PRICE if kind == Sites.DAM else BRIDGE_PRICE

func _seconds(sim: RefCounted, id: String) -> float:
	if plan[id].kind == Sites.DAM:
		return DAM_SECONDS
	return MEND_SECONDS if sim.data.river_works[id].broken else BREAK_SECONDS

func _needs_materials(sim: RefCounted, id: String) -> bool:
	return plan[id].kind == Sites.DAM or sim.data.river_works[id].broken

## A hero presses the key beside a bridge or a dam. Pressing it again stops the work.
func use(sim: RefCounted, id: String, site_id: String) -> String:
	if _busy.get(id, {}).get("site") == site_id:
		stop(id)
		return ""
	stop(id)
	if not plan.has(site_id) or plan[site_id].kind == Sites.FORD:
		return "denied"
	var player: Dictionary = sim.data.players[id]
	var place: Vector2 = sim.position(player)
	if sim.is_wet(player):
		return "in_water"
	if Vector2i(place.round()) in plan[site_id].cells:
		return "bridge_step_off"
	if not _is_beside(plan[site_id], place):
		return "too_far"
	var state: Dictionary = sim.data.river_works[site_id]
	match str(state.get("state", "")):
		FILLING: return "dam_filling"
		FLOOD: return "dam_flooding"
		READY:
			_release(sim, id, site_id)
			return "dam_opened"
	if _needs_materials(sim, site_id) and not _pay(sim, player, site_id, false):
		return "dam_materials" if plan[site_id].kind == Sites.DAM else "bridge_materials"
	for busy: String in ["work_on", "work_line", "bow_draw"]:
		sim.intents[id].erase(busy)
	_busy[id] = {"site": site_id, "since": sim.clock}
	return "dam_mending" if plan[site_id].kind == Sites.DAM else ("bridge_mending" if state.broken else "bridge_breaking")

func stop(id: String) -> void:
	_busy.erase(id)

func _pay(sim: RefCounted, player: Dictionary, site_id: String, take: bool) -> bool:
	var payment: Dictionary = sim.prepare_payment(sim.SHARED_OWNER, player, price(plan[site_id].kind))
	if payment.is_empty():
		return false
	if take:
		sim.commit_payment(player, payment)
	return true

func _is_interrupted(sim: RefCounted, id: String) -> bool:
	var intent: Dictionary = sim.intents.get(id, {})
	if intent.is_empty() or sim.fallen.has(id) or sim.is_prone(id) or sim.active_block(id):
		return true
	var place: Vector2 = sim.position(sim.data.players[id])
	var site := plan[_busy[id].site]
	return sim.is_wet(sim.data.players[id]) or not _is_beside(site, place) \
		or (sim.clock - float(_busy[id].since) > SETTLE_SECONDS and sim.clock < float(intent.get("input_until", 0.0))
			and Vector2(intent.get("direction", Vector2.ZERO)).length_squared() > 0.01)

func advance(sim: RefCounted, delta: float) -> void:
	for id: String in _busy.keys():
		if not _busy.has(id):
			continue
		if _is_interrupted(sim, id):
			stop(id)
			continue
		var site_id: String = _busy[id].site
		var state: Dictionary = sim.data.river_works[site_id]
		# Two heroes work twice as fast.
		state.seconds = float(state.seconds) + delta
		if state.seconds >= _seconds(sim, site_id):
			_finish(sim, id, site_id)
	for id: String in sim.data.river_works:
		var state: Dictionary = sim.data.river_works[id]
		match str(state.get("state", "")):
			FILLING:
				if sim.clock - float(state.at) >= FILL_SECONDS:
					state.state = READY
			FLOOD: _run(sim, id, state)

func _finish(sim: RefCounted, id: String, site_id: String) -> void:
	var state: Dictionary = sim.data.river_works[site_id]
	var player: Dictionary = sim.data.players[id]
	if _needs_materials(sim, site_id) and not _pay(sim, player, site_id, true):
		# Somebody has taken the materials in the meantime.
		state.seconds = 0.0
		stop(id)
		return
	for other: String in _busy.keys():
		if _busy[other].site == site_id:
			stop(other)
	state.seconds = 0.0
	var place: Vector2 = sim.position(player)
	if plan[site_id].kind == Sites.DAM:
		state.state = FILLING
		state.at = sim.clock
		sim.emit_world_sound("construction-complete", place)
		sim.grant_xp(id, sim.Heroes.XP.building)
		return
	state.broken = not state.broken
	if state.broken:
		sim.emit_world_sound("tree-fall", Vector2(plan[site_id].near + plan[site_id].far) * 0.5)
		sim.drop_materials(place, BRIDGE_REMAINS, "bridge_" + site_id)
	else:
		sim.emit_world_sound("construction-complete", place)
	_lay(sim)

func _release(sim: RefCounted, id: String, site_id: String) -> void:
	var state: Dictionary = sim.data.river_works[site_id]
	state.state = FLOOD
	state.at = sim.clock
	state.by = id
	_struck[site_id] = {}
	sim.emit_world_sound("flood", Vector2(plan[site_id].near + plan[site_id].far) * 0.5)

## When the front reaches a cell, counted from the lever.
static func arrival(steps: int) -> float:
	return steps / FRONT_SPEED

static func is_high(steps: int, age: float) -> bool:
	return age >= arrival(steps) and age <= arrival(steps) + HIGH_SECONDS

func _run(sim: RefCounted, site_id: String, state: Dictionary) -> void:
	var site := plan[site_id]
	var age: float = sim.clock - float(state.at)
	if age > arrival(Sites.FLOOD_REACH + 1) + HIGH_SECONDS:
		state.state = RUIN
		state.shut = false
		state.seconds = 0.0
		state.erase("by")
		_struck.erase(site_id)
		_lay(sim)
		return
	var struck: Dictionary = _struck.get_or_add(site_id, {})
	var bed: Dictionary = site.flood.bed
	if sim.ice.firm:
		var reached: Array[Vector2i] = []
		for cell: Vector2i in bed:
			if is_high(bed[cell], age) and sim.ice.is_solid(cell):
				reached.append(cell)
		sim.river_people.break_ice(sim.ice.burst(reached, sim.clock))
	for id: String in sim.data.bandits.keys():
		var bandit: Dictionary = sim.data.bandits[id]
		var hit := _hit_at(sim, site, bandit, age)
		if hit.is_empty() or struck.has(id) or float(bandit.health) <= 0.0 or bandit.has("leap"):
			continue
		struck[id] = true
		bandit.attack_at = maxf(float(bandit.get("attack_at", 0.0)), sim.clock + STAGGER)
		sim.flood_hit(str(state.get("by", "")), id, BED_DAMAGE if hit == "bed" else BANK_DAMAGE)
	for id: String in sim.sessions.values():
		var player: Dictionary = sim.data.players[id]
		var hit := _hit_at(sim, site, player, age)
		if hit.is_empty() or struck.has(id) or float(player.health) <= 0.0:
			continue
		struck[id] = true
		stop(id)
		sim.strike_player(id, HERO_BED_DAMAGE if hit == "bed" else HERO_BANK_DAMAGE,
			_push(site, Vector2i(sim.position(player).round()), hit) * (HERO_BED_PUSH if hit == "bed" else HERO_BANK_PUSH))
	if not state.get("shut", false) and age >= _front_at_ford(site):
		state.shut = true
		_lay(sim)

## The ford closes when the first water gets there.
func _front_at_ford(site: Dictionary) -> float:
	var soonest := 1 << 20
	for cell: Vector2i in plan[site.ford].cells:
		soonest = mini(soonest, int(site.flood.bed.get(cell, soonest)))
	return arrival(soonest) if soonest < 1 << 20 else 0.0

## "bed", "bank" or "" when the water does not touch this one now. Whoever walks over a bridge stays dry.
static func _hit_at(sim: RefCounted, site: Dictionary, actor: Dictionary, age: float) -> String:
	var cell := Vector2i(Placement.point(actor).round())
	if site.flood.bed.has(cell):
		return "bed" if is_high(site.flood.bed[cell], age) and (not sim.world.is_bridged(cell) or actor.get("below_deck", false)) else ""
	return "bank" if site.flood.banks.has(cell) and is_high(site.flood.banks[cell], age) else ""

## Down the river in the bed, away from it on the banks.
static func _push(site: Dictionary, cell: Vector2i, hit: String) -> Vector2:
	var away := Vector2.ZERO
	var bed: Dictionary = site.flood.bed
	for y in range(-2, 3):
		for x in range(-2, 3):
			var near := cell + Vector2i(x, y)
			if hit == "bed" and bed.has(near):
				away += Vector2(x, y) * (int(bed[near]) - int(bed[cell]))
			elif hit == "bank" and bed.has(near):
				away -= Vector2(x, y)
	return away.normalized()

func _lay(sim: RefCounted) -> void:
	var passable := {}
	for cell: Vector2i in sim.world.shallows():
		passable[cell] = sim.world.is_walkable(cell)
	var before: Array = plan.values().filter(func(site: Dictionary) -> bool: return site.kind == Sites.BRIDGE)
	for site: Dictionary in before:
		for cell: Vector2i in site.cells:
			passable[cell] = sim.world.is_walkable(cell)
	var low: Dictionary = sim.river_people.people_in_river()
	if not lay(sim.world, plan, sim.data.river_works):
		return
	sim.river_people.keep_below(low)
	revision += 1
	var gone := {}
	for cell: Vector2i in passable:
		if passable[cell] and not sim.world.is_walkable(cell):
			gone[cell] = true
	sim.gates.crossings_changed(gone)
