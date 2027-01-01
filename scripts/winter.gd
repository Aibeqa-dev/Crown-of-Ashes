extends RefCounted
## What winter asks of a settlement. In winter its residents burn firewood and eat from the stores.
## Without them they get cold and hungry, slow down and fall ill, but they never die of it.
## The server applies the rules, the client reads the summary.

const Calendar = preload("res://scripts/game_calendar.gd")

## What one resident needs for a winter day.
const FIREWOOD := 4.0
const FOOD := 1.0
## A blizzard burns this many times more firewood.
const BLIZZARD_FIRE := 2.0
## The black winter takes this many times more food.
const BLACK_FOOD := 2.0
## Every winter asks for more than the one before, up to a limit.
const YEARLY_GROWTH := 0.25
const LARGEST_GROWTH := 1.0
const STORES := ["warehouse"]
## Portions in one piece, in the order in which residents eat.
const PORTIONS := {"camp_meal": 1.0, "fried_eggs": 1.5, "roast_chicken": 1.5, "roast_meat": 2.0, "roast_venison": 2.0, "meal": 2.0, "eggs": 0.5}
const GARDEN_RAIN := 0.5
## Wild plants that do not grow back while the ground is frozen.
const PLANTS := ["fiber", "reed", "cotton", "seeds", "herbs"]

## Below these a resident works slower. At zero health goes down, but not past the limit.
const LOW_WARMTH := 35.0
const LOW_SATIETY := 30.0
const COLD_PACE := 0.6
const HUNGRY_PACE := 0.75
const CHILLING := 0.35
const STARVING := 0.25
const RECOVERY := 2.0
const ILLNESS := 0.3
const WORST_HEALTH := 25.0
const GLOOM := 0.2
const DEEPEST_GLOOM := 10.0
const DEFAULT_WARMTH := 70.0
## Pace of everyone on foot in a blizzard.
const HERO_PACE := 0.85
const WALKER_PACE := 0.75
const SURVIVAL_XP := 40

## A world from before the seasons may open right in the cold. Its first winter asks for nothing.
static func grace(elapsed: float) -> float:
	if Calendar.season(elapsed) not in ["autumn", "winter"]:
		return 0.0
	return (Calendar.year(elapsed) + 1) * Calendar.YEAR_SECONDS

static func is_harsh(sim: RefCounted) -> bool:
	var elapsed: float = sim.calendar_time()
	return Calendar.is_winter(elapsed) and elapsed >= float(sim.data.get("mild_until", 0.0))

static func severity(elapsed: float) -> float:
	return 1.0 + minf(LARGEST_GROWTH, YEARLY_GROWTH * Calendar.year(elapsed))

static func residents(sim: RefCounted, owner: String) -> int:
	var count := 0
	for npc: Dictionary in sim.data.npcs.values():
		count += int(npc.owner == owner and lives_here(npc))
	return count

static func lives_here(npc: Dictionary) -> bool:
	return npc.get("arrived", true) and not npc.has("fighter")

static func stores(sim: RefCounted, owner: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id: String in sim.by_owner.get(owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if building.type in STORES and float(building.progress) >= 100.0:
			found.append(building.stock)
	return found

static func advance(sim: RefCounted, delta: float) -> void:
	var elapsed: float = sim.calendar_time()
	var harsh := is_harsh(sim)
	_advance_plants(sim, delta, harsh)
	for owner: String in sim.data.settlements:
		var village: Dictionary = sim.data.settlements[owner]
		if harsh:
			var demand := residents(sim, owner) * severity(elapsed) * delta / Calendar.DAY_SECONDS
			if demand > 0.0:
				village.wintering = true
			var stocks := stores(sim, owner)
			var blaze := BLIZZARD_FIRE if sim.gale else 1.0
			village.cold = not _consume(village, "burning", demand * FIREWOOD * blaze, stocks, {"firewood": 1.0})
			var appetite := BLACK_FOOD if Calendar.is_black(elapsed) else 1.0
			village.hungry = not _consume(village, "eaten", demand * FOOD * appetite, stocks, PORTIONS)
			if village.cold or village.hungry:
				village.suffered = true
		elif village.has("cold"):
			for field in ["cold", "hungry", "burning", "eaten"]:
				village.erase(field)
			if village.has("wintering"):
				village.erase("wintering")
				village.winters = int(village.get("winters", 0)) + 1
				# Only a village that lacked nothing has something to celebrate.
				if not village.has("suffered"):
					sim.grant_settlement_xp(owner, SURVIVAL_XP)
			village.erase("suffered")
	for npc: Dictionary in sim.data.npcs.values():
		if lives_here(npc):
			_advance_resident(npc, sim.data.settlements.get(npc.owner, {}), delta, sim.gale)

## Takes the demand from what is already in use and then from the stores. False if they are empty.
static func _consume(village: Dictionary, field: String, demand: float, stocks: Array[Dictionary], values: Dictionary) -> bool:
	var left := float(village.get(field, 0.0)) - demand
	for item: String in values:
		for stock in stocks:
			while left < 0.0 and int(stock.get(item, 0)) > 0:
				stock[item] = int(stock[item]) - 1
				left += float(values[item])
	village[field] = maxf(0.0, left)
	return left >= 0.0

static func _advance_resident(npc: Dictionary, village: Dictionary, delta: float, gale: bool) -> void:
	var cold: bool = village.get("cold", false)
	var hungry: bool = village.get("hungry", false)
	if not cold and not hungry and not npc.has("satiety"):
		return
	var warmth := float(npc.get("warmth", DEFAULT_WARMTH))
	var satiety := float(npc.get("satiety", 100.0))
	npc.warmth = maxf(0.0, warmth - CHILLING * (2.0 if gale else 1.0) * delta) if cold else move_toward(warmth, 100.0, RECOVERY * delta)
	npc.satiety = maxf(0.0, satiety - STARVING * delta) if hungry else move_toward(satiety, 100.0, RECOVERY * delta)
	var ills := int(npc.warmth <= 0.0) + int(npc.satiety <= 0.0)
	var health := float(npc.get("health", 100.0))
	if ills > 0 and health > WORST_HEALTH:
		npc.health = maxf(WORST_HEALTH, health - ILLNESS * ills * delta)
	if pace(npc) < 1.0:
		var morale := float(npc.get("morale", 50.0))
		npc.morale = minf(morale, move_toward(morale, DEEPEST_GLOOM, GLOOM * delta))
	# Once recovered, the resident goes back to an ordinary record.
	if not cold and not hungry and npc.warmth >= 100.0 and npc.satiety >= 100.0:
		npc.erase("warmth")
		npc.erase("satiety")

## Share of the usual speed at which a resident walks and works.
static func pace(npc: Dictionary) -> float:
	var share := 1.0
	if npc.has("satiety"):
		share *= COLD_PACE if float(npc.get("warmth", DEFAULT_WARMTH)) < LOW_WARMTH else 1.0
		share *= HUNGRY_PACE if float(npc.satiety) < LOW_SATIETY else 1.0
	return share

## Gardens and wild plants wait for spring. Rain helps the gardens the rest of the year.
static func _advance_plants(sim: RefCounted, delta: float, harsh: bool) -> void:
	var rain := Calendar.weather(sim.calendar_time(), sim.weather_seed()) in ["rain", "storm"]
	if not harsh and not rain:
		return
	var shift := delta if harsh else -GARDEN_RAIN * delta
	for building: Dictionary in sim.data.buildings.values():
		if building.type == "garden" and not building.get("crop", {}).is_empty() and float(building.crop.ready_at) > sim.clock:
			building.crop.ready_at = float(building.crop.ready_at) + shift
	if not harsh:
		return
	for entry: Dictionary in sim.data.deposits.values():
		if entry.get("kind") in PLANTS and float(entry.get("regrow_at", 0.0)) > sim.clock:
			entry.regrow_at = float(entry.regrow_at) + delta

## Stores of the settlement and what the rest of this winter, or the whole next one, will take.
static func summary(sim: RefCounted, owner: String) -> Dictionary:
	var elapsed: float = sim.calendar_time()
	var result := {"mild": elapsed < float(sim.data.get("mild_until", 0.0))}
	var village: Dictionary = sim.data.settlements.get(owner, {})
	if village.is_empty():
		return result
	var firewood := 0
	var food := 0.0
	for stock in stores(sim, owner):
		firewood += int(stock.get("firewood", 0))
		for item: String in PORTIONS:
			food += int(stock.get(item, 0)) * float(PORTIONS[item])
	var need := plan(residents(sim, owner), maxf(elapsed, float(sim.data.get("mild_until", 0.0))), sim.weather_seed())
	result.merge({"firewood": firewood, "food": floori(food),
		"firewood_need": maxi(0, ceili(need.x - float(village.get("burning", 0.0)))),
		"food_need": maxi(0, ceili(need.y - float(village.get("eaten", 0.0)))),
		"cold": village.get("cold", false), "hungry": village.get("hungry", false), "winters": int(village.get("winters", 0))})
	return result

## Firewood and portions of food that these residents need until the end of the current or the next winter.
static func plan(count: int, elapsed: float, world_seed: int) -> Vector2:
	var from := elapsed + Calendar.until_winter(elapsed)
	var to := from + Calendar.season_left(from)
	var share := count * severity(from) / Calendar.DAY_SECONDS
	var fires := (to - from) + (BLIZZARD_FIRE - 1.0) * Calendar.blizzard_seconds(from, to, world_seed)
	var meals := (to - from) + (BLACK_FOOD - 1.0) * Calendar.black_seconds(from, to)
	return Vector2(fires * FIREWOOD, meals * FOOD) * share
