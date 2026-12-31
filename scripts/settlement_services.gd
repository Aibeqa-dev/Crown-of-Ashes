extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Winter = preload("res://scripts/winter.gd")
const DAY_SECONDS := Calendar.DAY_SECONDS
const MAX_HEAT_RADIUS := 5
const HEAT_RADIUS := {"campfire": 3.0, "bonfire": MAX_HEAT_RADIUS, "floor_torch": 2.0}
const FIRE_WARMING := 4.0
const DAY_WARMING := 0.8
# A torch in the hand warms far less than a fire. In winter it only slows the cold down.
const TORCH_WARMING := 0.9
const TORCH_WARMING_IN_WINTER := 0.3
const NIGHT_COOLING_AT_DUSK := 0.30
const NIGHT_COOLING_AT_DAWN := 0.75
# A person in a drift loses warmth this many times faster, and gets it back by day as much slower.
const DRIFT_CHILL := 2.0
const COLD_DAMAGE_WARMTH := 20.0
# In winter the cold never lets go, and clothes slow it down.
const WINTER_COOLING_BY_DAY := 0.35
const WINTER_COOLING_BY_NIGHT := 0.70
const BLIZZARD_CHILL := 1.6
const ICY_WATER_CHILL := 5.0
const GARMENT_CHILL := {"clothing": 0.65, "leather_clothing": 0.55, "padded_clothing": 0.40}
const WATCH_RADIUS := 6.0
const WATCH_TIME := 60.0
const PEN_LIMIT := 4
const PEN_CYCLE := DAY_SECONDS / 2.0
const DEFAULT_WARMTH := 70.0
const DEFAULT_HYGIENE := 90.0
const SWIMMING_HYGIENE_PER_SECOND := 10.0
const DEFAULT_SANITATION := 75.0
const DEFAULT_MORALE := 50.0

const ACTION_FOR_FUNCTION := {
	"hearth": "warm", "light": "warm", "rest": "rest", "housing": "rest", "home": "rest",
	"water": "draw_water", "hygiene": "wash", "guard": "watch",
	"tavern": "feast", "morale": "pray", "sanitation": "sanitize", "marker": "mark",
}
const SERVICE_INTERVAL := {
	"warm": 5.0, "rest": 25.0, "draw_water": 3.0, "wash": 12.0, "watch": WATCH_TIME,
	"feast": 30.0, "pray": DAY_SECONDS / 4.0, "sanitize": 15.0, "mark": 1.0,
}

static func use(sim: RefCounted, owner: String, player: Dictionary, building_id: String, verb: String = "") -> String:
	var building: Dictionary = sim.data.buildings.get(building_id, {})
	if building.is_empty() or building.owner != owner:
		return "denied"
	if float(building.progress) < 100.0:
		return "station_required"
	var function_id: String = Economy.BUILDINGS[building.type].function_id
	if function_id == "livestock":
		return tend_pen(building, player, sim.clock, verb)
	var action: String = ACTION_FOR_FUNCTION.get(function_id, "")
	if action.is_empty() or (not verb.is_empty() and verb != action):
		return "denied"
	if sim.clock < float(building.get("service_ready_at", 0.0)):
		return "service_busy"
	var result := perform(sim, owner, player, building_id, building, action)
	if result not in ["denied", "cost", "bag_full"]:
		building.service_ready_at = sim.clock + float(SERVICE_INTERVAL[action])
	return result

static func perform(sim: RefCounted, owner: String, player: Dictionary, building_id: String,
		building: Dictionary, action: String) -> String:
	match action:
		"warm":
			player.warmth = 100.0
			return "warmed"
		"rest":
			player.stamina = 100.0
			player.warmth = maxf(float(player.get("warmth", DEFAULT_WARMTH)), 85.0)
			player.health = minf(float(player.get("max_health", 100.0)), float(player.health) + 10.0)
			if Economy.BUILDINGS[building.type].function_id == "home" and is_same(sim.data.players.get(building.get("keeper", "")), player):
				player.home_building = building_id
				return "home_rest"
			return "rested"
		"draw_water":
			var collected := Pack.add(player.bag, "water", 3)
			return "water_drawn:%d" % collected if collected > 0 else "bag_full"
		"wash":
			player.hygiene = 100.0
			return "washed"
		"watch":
			building.guard_until = sim.clock + WATCH_TIME
			return "watch_started"
		"feast":
			if not Pack.charge_materials(player.bag, {"meal": 1}) and not Pack.charge_materials(player.bag, {"camp_meal": 1}):
				return "cost"
			raise_morale(sim, owner, player, 25.0)
			return "feast_served"
		"pray":
			raise_morale(sim, owner, player, 15.0)
			return "blessed"
		"sanitize":
			var village: Dictionary = sim.data.settlements.get(owner, {})
			if village.is_empty():
				return "denied"
			if not Pack.charge_materials(player.bag, {"firewood": 1}):
				return "cost"
			village.sanitation = 100.0
			return "sanitized"
		"mark":
			building.marked = not bool(building.get("marked", true))
			return "sign_marked" if building.marked else "sign_cleared"
	return "denied"

static func tend_pen(building: Dictionary, player: Dictionary, clock: float, verb: String) -> String:
	var fed_until := float(building.get("fed_until", 0.0))
	if verb == "collect" or (verb.is_empty() and fed_until > 0.0):
		if fed_until <= 0.0:
			return "pen_empty"
		if clock < fed_until:
			return "pen_wait"
		var eggs := clampi(int(building.get("population", 1)), 1, PEN_LIMIT)
		if Pack.capacity(player.bag, "eggs") < eggs:
			return "bag_full"
		Pack.add(player.bag, "eggs", eggs)
		building.fed_until = 0.0
		return "eggs_collected:%d" % eggs
	if verb not in ["", "feed"]:
		return "denied"
	if fed_until > 0.0:
		return "pen_wait" if clock < fed_until else "pen_collect_first"
	if not Pack.charge_materials(player.bag, {"seeds": 1}):
		return "cost"
	building.population = clampi(int(building.get("population", 0)) + 1, 1, PEN_LIMIT)
	building.fed_until = clock + PEN_CYCLE
	return "pen_fed:%d" % int(building.population)

static func raise_morale(sim: RefCounted, owner: String, player: Dictionary, amount: float) -> void:
	player.morale = minf(100.0, float(player.get("morale", DEFAULT_MORALE)) + amount)
	for npc in sim.data.npcs.values():
		if npc.owner == owner:
			npc.morale = minf(100.0, float(npc.get("morale", DEFAULT_MORALE)) + amount)

static func advance(sim: RefCounted, delta: float) -> void:
	var elapsed: float = sim.calendar_time()
	var night := Calendar.is_night(elapsed)
	var winter := Winter.is_harsh(sim)
	var air := Calendar.air_temperature(elapsed)
	var cold := clampf(inverse_lerp(Calendar.DAY_AIR_TEMPERATURE, Calendar.NIGHT_AIR_TEMPERATURE, air), 0.0, 1.0)
	var cooling := lerpf(NIGHT_COOLING_AT_DUSK, NIGHT_COOLING_AT_DAWN, cold)
	if winter:
		var frost: Vector2 = Calendar.SEASON_AIR.winter
		cooling = lerpf(WINTER_COOLING_BY_DAY, WINTER_COOLING_BY_NIGHT, clampf(inverse_lerp(frost.x, frost.y, air), 0.0, 1.0))
		if sim.gale:
			cooling *= BLIZZARD_CHILL
	for id: String in sim.intents:
		var player: Dictionary = sim.data.players[id]
		var owner: String = sim.settlement_owner(id)
		var location := point(player)
		var warmth := float(player.get("warmth", DEFAULT_WARMTH))
		var chill := 1.0 if str(sim.intents[id].get("snow", {}).get("stage", "")).is_empty() else DRIFT_CHILL
		if winter and sim.is_swimming(player):
			chill = ICY_WATER_CHILL
		elif winter and sim.is_wading(player):
			chill = maxf(chill, DRIFT_CHILL)
		if has_nearby_heat(sim, location):
			player.warmth = move_toward(warmth, 100.0, FIRE_WARMING * delta)
		elif night or winter:
			var loss: float = cooling * chill * float(GARMENT_CHILL.get(player.get("clothing", ""), 1.0)) * (1.0 - sim.Gear.total(player, "warmth"))
			if sim.is_torch_lit(id):
				loss -= TORCH_WARMING_IN_WINTER if winter else TORCH_WARMING
			player.warmth = move_toward(warmth, 0.0 if loss > 0.0 else maxf(warmth, DEFAULT_WARMTH), absf(loss) * delta)
		else:
			player.warmth = move_toward(warmth, maxf(warmth, DEFAULT_WARMTH), DAY_WARMING / chill * delta)
		var hygiene := float(player.get("hygiene", DEFAULT_HYGIENE))
		if sim.is_wet(player):
			player.hygiene = minf(100.0, hygiene + SWIMMING_HYGIENE_PER_SECOND * delta)
		else:
			var village: Dictionary = sim.data.settlements.get(owner, {})
			var hygiene_decay := lerpf(0.10, 0.025, float(village.get("sanitation", DEFAULT_SANITATION)) / 100.0)
			player.hygiene = maxf(0.0, hygiene - hygiene_decay * delta)
		player.morale = move_toward(float(player.get("morale", DEFAULT_MORALE)), DEFAULT_MORALE, 0.055 * delta)
	for settlement in sim.data.settlements.values():
		settlement.sanitation = maxf(0.0, float(settlement.get("sanitation", DEFAULT_SANITATION)) - 0.04 * delta)
	for npc in sim.data.npcs.values():
		npc.morale = move_toward(float(npc.get("morale", DEFAULT_MORALE)), DEFAULT_MORALE, 0.055 * delta)

static func has_nearby_heat(sim: RefCounted, position: Vector2) -> bool:
	var center := Vector2i(position.round())
	for offset_x in range(-MAX_HEAT_RADIUS, MAX_HEAT_RADIUS + 1):
		for offset_y in range(-MAX_HEAT_RADIUS, MAX_HEAT_RADIUS + 1):
			var cell := center + Vector2i(offset_x, offset_y)
			var id: String = sim.footprint.get(cell, "")
			if id.is_empty():
				continue
			var building: Dictionary = sim.data.buildings.get(id, {})
			var radius := float(HEAT_RADIUS.get(building.get("type", ""), 0.0))
			if radius > 0.0 and float(building.progress) >= 100.0 \
					and point(building).distance_squared_to(position) <= radius * radius:
				return true
	var rescue: Variant = sim.get("rescue")
	return rescue != null and rescue.has_nearby_fire(position, float(HEAT_RADIUS.campfire))

static func recovery_factor(player: Dictionary) -> float:
	var need := minf(float(player.get("warmth", DEFAULT_WARMTH)), float(player.get("hygiene", DEFAULT_HYGIENE)))
	return lerpf(0.6, 1.0, clampf(need / 60.0, 0.0, 1.0))

static func work_factor(npc: Dictionary) -> float:
	return clampf(1.0 + (float(npc.get("morale", DEFAULT_MORALE)) - DEFAULT_MORALE) * 0.005, 0.75, 1.25)

static func defended_damage(sim: RefCounted, owner: String, player: Dictionary, damage: float) -> float:
	for id in sim.by_owner.get(owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if building.type == "watchtower" and float(building.progress) >= 100.0 and sim.clock < float(building.get("guard_until", 0.0)):
			if point(building).distance_squared_to(point(player)) <= WATCH_RADIUS * WATCH_RADIUS:
				return maxf(1.0, floorf(damage * 0.75))
	return damage

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))
