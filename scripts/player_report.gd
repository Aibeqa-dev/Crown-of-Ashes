extends RefCounted
## What the host tells one player about the world: only what that player can see or has a right to know.

const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Workers = preload("res://scripts/worker_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const BlackWinter = preload("res://scripts/black_winter.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const Winter = preload("res://scripts/winter.gd")
const GameOver = preload("res://scripts/game_over.gd")
const Homes = preload("res://scripts/homes.gd")
const Prologue = preload("res://scripts/prologue.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const Wounded = preload("res://scripts/wounded_guards.gd")
const RaidRewards = preload("res://scripts/raid_rewards.gd")

# The entrance of a building lies at its walls, so a hero in reach of it stands no farther than this from the corner.
const STATION_SEARCH := 8.0
const STATION_KINDS := ["carpenter", "smith", "garden", "herbalist", "trader", "campfire", "bonfire", "kitchen", "tailor"]

var _told_kinds := {}
var _simulation: WeakRef

func _init(simulation: RefCounted) -> void:
	_simulation = weakref(simulation)

## What is the same for everybody in the settlement and hardly changes during one turn of snapshots.
func _village_affairs(owner: String, shared: Dictionary) -> Dictionary:
	if not shared.has(owner):
		var sim: RefCounted = _simulation.get_ref()
		shared[owner] = {"clan": _clan_summary(owner), "winter": Winter.summary(sim, owner), "status": sim.building_counts(owner)}
	return shared[owner]

## The residents, what they see and the raid. Whoever refreshes the moving things has to drop it from `shared`.
func _village_view(owner: String, shared: Dictionary) -> Dictionary:
	if shared.has(owner):
		return shared[owner]
	var sim: RefCounted = _simulation.get_ref()
	var known: Dictionary = shared.get("people", {})
	var residents := {}
	var sight: Array[Vector3i] = []
	var reach := BlackWinter.resident_sight(sim.calendar_time())
	for nid: String in sim.data.npcs:
		var resident: Dictionary = sim.data.npcs[nid]
		if resident.owner != owner or not resident.get("arrived", true):
			continue
		residents[nid] = known[nid] if known.has(nid) else sim.spatial_npc(resident)
		if not Workers.Routine.is_indoors(resident) and float(resident.get("health", 100.0)) > 0.0:
			var tile := Vector2i(sim.position(resident).round())
			sight.append(Vector3i(tile.x, tile.y, reach))
	shared[owner] = {"residents": residents, "sight": sight, "seen": {}, "raid": sim.raid.summary()}
	return shared[owner]

func _survey_snapshot(id: String, player: Dictionary, residents_sight: Array[Vector3i]) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var center := Vector2i(sim.position(player).round())
	var sight: Array[Vector3i] = []
	if float(player.get("health", 0.0)) > 0.0 or sim.fallen.has(id):
		sight.append(Vector3i(center.x, center.y, BlackWinter.hero_sight(sim.calendar_time())))
	sight.append_array(residents_sight)
	var history: Dictionary = sim.data.exploration.get_or_add(id, {})
	var last: Dictionary = sim._last_fog.get(id, {})
	var previous: Array = last.get("sight", [])
	var moved: Array = sight.filter(func(disc: Vector3i) -> bool: return disc not in previous)
	var learned := Fog.survey(history, moved, Fog.world_limits(sim.world))
	var bounds := Fog.snapshot_bounds(sim.world, center)
	# People mostly walk over known ground, and then there is no need to unpack the whole map again.
	var is_same: bool = not learned and last.get("bounds") == bounds
	var fog := {"bounds": bounds, "sight": sight, "explored": last.explored if is_same else Fog.chunks_in(history, bounds)}
	sim._last_fog[id] = fog
	return fog

func _clan_summary(owner: String) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var clan: String = sim.clan_of(owner)
	if clan.is_empty():
		return {}
	var repelled := int(sim.data.raids_repelled.get(owner, 0))
	return {"id": clan, "repelled": repelled, "fighters": sim.fighter_ids(owner).size(), "limit": sim.fighter_capacity(owner)}

## What the player `id` learns about the world. Everyone shares one village, so snapshots made one after another
## can take the same `shared` dictionary and describe each building only once.
func snapshot(id: String, shared := {}) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	# Asked for every record near the player, so they are looked up once.
	var data: Dictionary = sim.data
	var spatial: Dictionary = sim.spatial
	var still: Dictionary = sim._still
	var farthest: float = sim.SNAPSHOT_RANGE * sim.SNAPSHOT_RANGE
	var views: Dictionary = shared.get_or_add("views", {})
	var stocks: Dictionary = shared.get_or_add("stocks", {})
	var ledger: Dictionary = shared.get_or_add("ledger", {})
	sim.yards.refresh(data.buildings, sim._landmark_cells)
	var player: Dictionary = data.players[id]
	var owner: String = sim.settlement_owner(id)
	var point: Vector2 = sim.position(player)
	var start: Vector2i = sim.world.chunk_coord(Vector2i(point) - Vector2i.ONE * sim.SNAPSHOT_RANGE)
	var end: Vector2i = sim.world.chunk_coord(Vector2i(point) + Vector2i.ONE * sim.SNAPSHOT_RANGE)
	var affairs := _village_affairs(owner, shared.get_or_add("villages", {}))
	var village := _village_view(owner, shared.get_or_add("moving", {}))
	var fog := _survey_snapshot(id, player, village.sight)
	var sight: Array = fog.sight
	var own_sight: Array = sight.slice(0, sight.size() - village.sight.size())
	var explored: Dictionary = fog.explored
	var settlements := {}
	for sid: String in data.settlements:
		var settlement: Dictionary = data.settlements[sid]
		if sid == owner or Fog.has_explored(Vector2i(sim.position(settlement).round()), explored):
			settlements[sid] = settlement
	var status: Dictionary = affairs.status
	var center: String = sim.altar_id(owner, point)
	var book := {"available": false, "clock": sim.clock, "residents": {}, "sites": {}}
	if not center.is_empty():
		var entrance: Vector2i = sim.entrance_of(data.buildings[center])
		book.altar = entrance
		book.available = sim.near_ledger(player, entrance)
		book.post = not Village.hall(sim).is_empty()
	var result := {
		"game_over": GameOver.record(sim), "game_time": sim.clock, "calendar_time": sim.calendar_time(), "players": {}, "npcs": {}, "buildings": {}, "deposits": {}, "drops": {}, "animals": {},
		"bandits": {}, "raid": village.raid, "clans": data.clans, "clan": affairs.clan, "winter": affairs.winter,
		"raid_reward": RaidRewards.offer(sim, owner), "raid_report": data.get("td_reports", {}).get(owner, {}),
		"construction_discount": RaidRewards.rank(sim.data, owner, "build_price") / 100.0,
		"captives": {}, "camps": sim.rescue.overview(point), "fog": fog,
		"sound_events": sim.nearby_world_sounds(point),
		"settlements": {}, "known_settlements": settlements,
		"inventory": Pack.summary(player.bag), "bag": player.bag.duplicate(true), "equipped": int(player.equipped),
		"clothing": player.clothing,
		"stock": Items.empty_stock(), "stations": {}, "craft_stations": {}, "storages": {}, "residents": {}, "resident_inventories": {}, "map_marks": {},
		"completed": status.completed, "build_counts": status.counts, "own_houses": int(not Homes.house_of(sim, id).is_empty()),
		"available_materials": sim.available_materials(owner, player),
		"delivered": 0, "population": 0, "own_settlement": data.settlements.get(owner, {}), "settlement_owner": owner,
		"center_rebuild_required": sim.center_rebuild_required(owner), "center_rebuild_placed": sim.center_rebuild_placed(owner),
		"resident_book": book, "manual_work": sim.intents[id].get("work_on", ""),
	}
	result.skill_ready = sim.intents[id].get("skill_ready", {}).duplicate()
	result.input = sim._input_summary(id, player)
	_tell(result, "victory", GameOver.victory(sim))
	var cracks: Dictionary = sim.ice.visible(point, sim.SNAPSHOT_RANGE * 0.5)
	for cell: Vector2i in cracks.keys():
		if not Fog.is_in_sight(cell, sight):
			cracks.erase(cell)
	if not cracks.is_empty():
		result.ice = cracks
	if sim.world.has_trenches():
		result.trenches = sim.world.trench_list()
	if not sim.trenches.plan_list().is_empty():
		result.trench_plan = sim.trenches.plan_list()
	if not sim.river.plan.is_empty():
		result.river = sim.river.public(sim)
	_tell(result, "strikes", sim.storms.visible_strikes(point))
	_tell(result, "friends", _friends_of(id))
	_tell(result, "slain", sim.nearby_slain(point))
	_tell(result, "fallen", sim.fallen.overview(sim).merged(Wounded.overview(sim)))
	var knows := func(cell: Vector2i) -> bool: return Fog.has_explored(cell, explored)
	_tell(result, "traces", Traces.seen(sim, point, knows))
	_tell(result, "graves", Wounded.graves(sim, point, knows))
	if Traces.mourns(sim):
		result.mourning = true
	_tell(result, "needs", sim._player_needs(player, Calendar.is_night(result.calendar_time) or Winter.is_harsh(sim), true))
	_tell(result, "sites", Sites.known(sim, explored, sight))
	result.places = Places.known(sim, func(cell: Vector2i) -> bool: return Fog.is_in_sight(cell, sight))
	result.boons = data.get("boons", {})
	_tell(result, "village", Village.known(sim, func(cell: Vector2i) -> bool: return Fog.is_in_sight(cell, sight)))
	_tell(result, "shrines", sim.rescue.spirits.overview(sim, point, sim.rescue.CAMP_MARK_RANGE))
	_tell(result, "events", sim.map_events.overview())
	_tell(result, "refugees", sim.newcomers.overview())
	if sim.newcomers.repair_share(owner) < 1.0:
		result.repair_share = sim.newcomers.repair_share(owner)
	_tell(result, "used", sim.intents[id].get("used", {}))
	var draw: Dictionary = sim._active_bow_draw(player, sim.intents[id])
	if not draw.is_empty():
		result.bow_draw = {"id": draw.id, "ready_at": draw.ready_at}
	var shorts := Prologue.drop(player)
	if not shorts.is_empty():
		result.drops[Prologue.DROP_ID] = shorts
	for item: String in sim.STARTER_OFFSETS:
		var drop: Dictionary = sim.starter_drop(player, item)
		if not drop.is_empty() and Fog.is_in_sight(Vector2i(sim.position(drop).round()), sight):
			result.drops["starter_" + item] = drop
	for x in range(start.x, end.x + 1):
		for y in range(start.y, end.y + 1):
			var chunk := Vector2i(x, y)
			# The fog is kept by the same chunks, so there is nothing to look for in an unknown one.
			if explored.has(chunk):
				var seen: PackedByteArray = explored[chunk]
				for source: Array in sim._deposit_keys.get(chunk, []):
					var place: Vector2i = source[1]
					if Vector2(place).distance_squared_to(point) > farthest or not Fog.is_marked(seen, place - chunk * Fog.SIDE):
						continue
					var deposit: Dictionary = data.deposits.get(source[0], {})
					if not deposit.is_empty() and (int(deposit.left) != 0 or not sim.resource_ready(place, deposit)):
						result.deposits[source[0]] = deposit
			for entry: Array in still.get(chunk, []) + spatial.get(chunk, []):
				var location: Vector2 = entry[3]
				if location.distance_squared_to(point) > farthest:
					continue
				var kind: String = entry[0]
				if kind == "buildings" and not data.buildings.has(entry[1]):
					continue
				var record: Dictionary = entry[2]
				var cell := Vector2i(location.round())
				if kind in Fog.MOVING_GROUPS:
					if not Fog.is_in_sight(cell, own_sight) and (kind != "players" or entry[1] != id):
						# What the residents see is the same for every player.
						if not village.seen.has(cell):
							village.seen[cell] = Fog.is_in_sight(cell, village.sight)
						if not village.seen[cell]:
							continue
				elif (kind != "buildings" or record.owner != owner) and not Fog.has_explored(cell, explored):
					continue
				if kind == "buildings":
					if not views.has(entry[1]):
						record = record.duplicate(false)
						if not sim.yards.plan.get(entry[1], []).is_empty():
							record.yard = sim.yards.plan[entry[1]]
						if record.owner == owner and not Homes.is_house(record):
							record.stock = Items.stock_totals(record.stock)
						else:
							record.erase("stock")
						if record.has("keeper"):
							record.keeper_name = data.players.get(record.keeper, {}).get("name", "")
						views[entry[1]] = record
					record = views[entry[1]]
				result[kind][entry[1]] = record
	var near_kinds := {}
	for bid in sim.by_owner.get(owner, []):
		var building: Dictionary = data.buildings[bid]
		# Most of a village is fences, and there is nothing to tell about them away from the ledger.
		if not book.available and not _is_told(building.type):
			continue
		var capacity: int = sim.resident_storage_capacity(building)
		if building.type in STATION_KINDS and point.distance_squared_to(sim.position(building)) <= STATION_SEARCH * STATION_SEARCH:
			near_kinds[building.type] = true
		var private := Homes.is_house(building)
		if capacity <= 0 and not private and not book.available and building.type != "warning_sign" and not Pack.is_workstation(building.type):
			continue
		# Only the keeper learns what lies in a house.
		var opens: bool = private and (building.get("keeper", "") == id or (str(building.get("keeper", "")).is_empty() and result.own_houses == 0))
		if not stocks.has(bid):
			stocks[bid] = Items.stock_totals(building.stock)
		var stock: Dictionary = stocks[bid] if not private or opens else {}
		if Pack.is_workstation(building.type) and not sim.reachable_station(owner, player, bid).is_empty():
			result.craft_stations[bid] = {"type": building.type, "crop": building.get("crop", {})}
		if building.type == "warning_sign" and float(building.progress) >= 100.0 and building.get("marked", true):
			result.map_marks[bid] = {"x": building.x, "y": building.y, "type": building.type, "marked": true}
		if book.available:
			if not ledger.has(bid):
				var entry: Vector2i = sim.entrance_of(building)
				ledger[bid] = {"type": building.type, "x": building.x, "y": building.y, "progress": building.progress,
					"entry_x": entry.x, "entry_y": entry.y, "capacity": capacity, "stock": {} if private else stock}
			book.sites[bid] = ledger[bid]
		if opens:
			capacity = sim.storage_capacity(building)
		if capacity > 0:
			result.storages[bid] = {"type": building.type, "stock": stock, "near": sim.near_entrance(player, building),
				"capacity": capacity, "unlimited": capacity == sim.UNLIMITED_STOCK_CAPACITY, "progress": building.progress}
			if result.storages[bid].near and building.type in sim.UNLIMITED_STORAGE_TYPES and float(building.progress) >= 100.0:
				var next_uses := Items.next_stock_uses(building.stock)
				if not next_uses.is_empty():
					result.storages[bid].next_uses = next_uses
			if not private:
				for kind: String in stock:
					result.stock[kind] += int(stock[kind])
	for kind: String in STATION_KINDS:
		if not near_kinds.has(kind):
			continue
		var station: String = sim.station_near(owner, player, kind)
		if not station.is_empty():
			result.stations[kind] = {"id": station, "crop": data.buildings[station].get("crop", {})}
	for nid: String in data.npcs:
		var npc: Dictionary = data.npcs[nid]
		if village.residents.has(nid):
			result.residents[nid] = village.residents[nid]
			if sim.accessible_resident(owner, npc) and sim.resident_in_reach(player, npc):
				result.resident_inventories[nid] = resident_inventory(npc)
			if npc.has("fighter"):
				continue
			if book.available:
				if not ledger.has(nid):
					ledger[nid] = _ledger_page(npc)
				book.residents[nid] = ledger[nid]
			result.population += 1
			result.delivered += int(npc.delivered)
	return result

func _ledger_page(npc: Dictionary) -> Dictionary:
	var page: Dictionary = npc.duplicate(false)
	# The ledger displays material totals. Real slots are published only within reach.
	page.erase("cargo_durabilities")
	page.erase("bag_cargo")
	page.erase("cargo_delivery")
	var supplies := []
	var totals := Pack.summary(npc.get("bag", []))
	for item: String in totals:
		if int(totals[item]) > 0:
			supplies.append({"item": item, "qty": totals[item]})
	page.bag = supplies
	return page

## Whether a player needs to know about buildings of this kind wherever the player is.
func _is_told(kind: String) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	if not _told_kinds.has(kind):
		_told_kinds[kind] = kind in STATION_KINDS or kind in sim.UNLIMITED_STORAGE_TYPES or kind in [Homes.HOUSE, "warning_sign"] or Pack.is_workstation(kind)
	return _told_kinds[kind]

## Leaves out what has nothing to tell, so that the network does not carry empty fields.
static func _tell(result: Dictionary, field: String, value: Variant) -> void:
	if not value.is_empty():
		result[field] = value

## Everyone plays on one team, so the map shows the other players wherever they are.
func _friends_of(id: String) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var friends := {}
	for other: String in sim.sessions.values():
		if other != id:
			var friend: Dictionary = sim.data.players[other]
			friends[other] = {"name": friend.name, "x": snappedf(friend.x, 0.1), "y": snappedf(friend.y, 0.1)}
	return friends

func resident_inventory(npc: Dictionary) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var bag: Variant = npc.get("bag")
	return {"bag": bag.duplicate(true) if Pack.valid(bag) else Pack.new_bag(),
		"name": npc.get("name", ""), "health": npc.get("health", 100.0), "max_health": npc.get("max_health", 100.0),
		"role": npc.get("role", "idle"), "state": npc.get("state", "idle"), "job_status": npc.get("job_status", "idle"),
		"tool": npc.get("tool", ""), "tool_durability": sim.resident_tool_durability(npc), "clothing": npc.get("clothing", "")}
