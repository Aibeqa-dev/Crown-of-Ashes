extends SceneTree

const Pack = preload("res://scripts/pack_inventory.gd")
const Services = preload("res://scripts/settlement_services.gd")
const StationWork = preload("res://scripts/station_work.gd")
const OWNER := "p1"

class Shoreline extends RefCounted:
	func is_swimmable(cell: Vector2i) -> bool:
		return cell == Vector2i.RIGHT

class ServiceWorld extends RefCounted:
	var world := Shoreline.new()
	var data := {"buildings": {}, "players": {}, "settlements": {}, "npcs": {}}
	var by_owner := {}
	var footprint := {}
	var intents := {}
	var clock := 0.0

	func calendar_time() -> float:
		return clock

	func settlement_owner(_player_id: String) -> String:
		return OWNER

	func afloat(point: Vector2) -> bool:
		return world.is_swimmable(Vector2i(point.round()))

	func wades(_point: Vector2) -> bool:
		return false

	func in_water(point: Vector2) -> bool:
		return afloat(point)

	func is_swimming(person: Dictionary) -> bool:
		return afloat(Vector2(float(person.x), float(person.y)))

	func is_wading(person: Dictionary) -> bool:
		return wades(Vector2(float(person.x), float(person.y)))

	func is_wet(person: Dictionary) -> bool:
		return in_water(Vector2(float(person.x), float(person.y)))

var world := ServiceWorld.new()
var player := {"x": 0, "y": 0, "health": 65.0, "stamina": 35.0, "bag": Pack.new_bag()}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	world.data.players[OWNER] = player
	world.data.settlements[OWNER] = {}
	world.data.npcs["n1"] = {"owner": OWNER}
	world.intents[OWNER] = {}
	world.by_owner[OWNER] = []
	for kind in ["well", "washhouse", "campfire", "shelter", "player_house", "watchtower", "warning_sign",
			"pen", "tavern", "church", "crematorium"]:
		world.data.buildings[kind] = {"type": kind, "owner": OWNER, "progress": 100.0, "x": 0, "y": 0}
		world.by_owner[OWNER].append(kind)
	world.data.buildings.player_house.keeper = OWNER
	world.footprint[Vector2i.ZERO] = "campfire"
	if not personal_services() or not swimming_hygiene() or not settlement_services() or not food_recovery() or not livestock():
		quit(1)
		return
	print("SETTLEMENT_SERVICES_OK water, washing, fire, bed, defense, sign, livestock, morale, sanitation and meals")
	quit(0)

func personal_services() -> bool:
	if not check(Services.use(world, "other", player, "well") == "denied", "only the owner can use the building"):
		return false
	player.hygiene = 0.0
	if not expect("washhouse", "washed") or not check(Pack.summary(player.bag).water == 0 and player.hygiene == 100.0,
			"the washhouse restores hygiene without any water in the bag"):
		return false
	if not expect("washhouse", "service_busy"):
		return false
	if not expect("well", "water_drawn:3") or not expect("well", "service_busy"):
		return false
	Services.advance(world, 1.0)
	if not check(player.warmth > Services.DEFAULT_WARMTH, "a completed fire provides passive warmth"):
		return false
	if not expect("campfire", "warmed") or not expect("shelter", "rested") or not expect("player_house", "home_rest"):
		return false
	if not check(player.warmth == 100.0 and player.stamina == 100.0 and player.home_building == "player_house",
			"a rest restores stamina and the private bed binds home"):
		return false
	if not expect("watchtower", "watch_started"):
		return false
	if not check(Services.defended_damage(world, OWNER, player, 20.0) == 15.0
			and Services.defended_damage(world, OWNER, {"x": 20, "y": 0}, 20.0) == 20.0,
			"tower defense applies only in range"):
		return false
	world.clock += Services.WATCH_TIME + 1.0
	if not check(Services.defended_damage(world, OWNER, player, 20.0) == 20.0, "tower defense expires"):
		return false
	if not expect("washhouse", "washed") or not check(Pack.summary(player.bag).water == 3, "washing leaves carried water intact"):
		return false
	if not expect("warning_sign", "sign_cleared"):
		return false
	world.clock += 1.1
	return expect("warning_sign", "sign_marked") and check(world.data.buildings.warning_sign.marked, "warning flag is persisted")

func swimming_hygiene() -> bool:
	player.hygiene = 0.01
	Services.advance(world, 1.0)
	if not check(player.hygiene == 0.0, "hygiene reaches zero on land"):
		return false
	player.x = 1.0
	Services.advance(world, 1.0)
	if not check(player.hygiene == 10.0, "bathing in a swimmable tile restores hygiene from zero"):
		return false
	Services.advance(world, 10.0)
	if not check(player.hygiene == 100.0, "bathing caps hygiene at 100"):
		return false
	player.x = 0.0
	Services.advance(world, 1.0)
	return check(player.hygiene < 100.0, "hygiene decays again after leaving the water")

func settlement_services() -> bool:
	if not expect("tavern", "cost"):
		return false
	Pack.add(player.bag, "meal", 1)
	if not expect("tavern", "feast_served") or not expect("church", "blessed"):
		return false
	var npc: Dictionary = world.data.npcs.n1
	if not check(Pack.summary(player.bag).meal == 0 and npc.morale == 90.0 and Services.work_factor(npc) > 1.0,
			"a feast spends food and both social buildings raise worker morale"):
		return false
	Pack.add(player.bag, "firewood", 1)
	if not expect("crematorium", "sanitized"):
		return false
	return check(Pack.summary(player.bag).firewood == 0 and world.data.settlements[OWNER].sanitation == 100.0,
			"sanitation consumes fuel and raises a saved settlement condition")

func food_recovery() -> bool:
	player.erase("satiety")
	player.health = 100.0
	player.stamina = 100.0
	Pack.add(player.bag, "camp_meal", 1)
	if not check(StationWork.use_item(player, "camp_meal") == "healthy" and Pack.summary(player.bag).camp_meal == 1,
			"an older player record at full health and stamina is already full"):
		return false
	player.health = 50.0
	player.stamina = 30.0
	if not check(StationWork.use_item(player, "camp_meal") == "meal_eaten" and player.satiety == 100.0,
			"food persists full satiety for an older player record"):
		return false

	var expected := {"camp_meal": Vector3(35, 55, 60), "fried_eggs": Vector3(30, 56, 55), "roast_chicken": Vector3(45, 62, 70), "meal": Vector3(65, 65, 85), "roast_meat": Vector3(60, 68, 80)}
	for item: String in expected:
		player.satiety = 0.0
		player.health = 50.0
		player.stamina = 30.0
		Pack.add(player.bag, item, 1)
		var result := StationWork.use_item(player, item)
		var actual := Vector3(player.satiety, player.health, player.stamina)
		if not check(result == "meal_eaten" and actual == expected[item] and Pack.summary(player.bag)[item] == 0,
				"%s restores satiety, preserves health and stamina benefits, and consumes one item" % item):
			return false

	player.satiety = 80.0
	player.health = 100.0
	player.stamina = 100.0
	Pack.add(player.bag, "camp_meal", 1)
	if not check(StationWork.use_item(player, "camp_meal") == "meal_eaten" and player.satiety == 100.0
			and player.health == 100.0 and player.stamina == 100.0, "the player can eat for satiety alone and satiety caps at 100"):
		return false

	player.satiety = 10.0
	player.health = 50.0
	player.stamina = 30.0
	return check(StationWork.use_item(player, "camp_meal") == "cost" and player.satiety == 10.0
			and player.health == 50.0 and player.stamina == 30.0, "food that is not in the bag provides no recovery")

func livestock() -> bool:
	Pack.add(player.bag, "seeds", 5)
	if not expect("pen", "pen_empty", "collect"):
		return false
	for cycle in range(1, 6):
		var flock := mini(cycle, Services.PEN_LIMIT)
		if not expect("pen", "pen_fed:%d" % flock, "feed") or not expect("pen", "pen_wait", "collect"):
			return false
		world.clock += Services.PEN_CYCLE
		if not expect("pen", "pen_collect_first", "feed") or not expect("pen", "eggs_collected:%d" % flock, "collect"):
			return false
	return check(world.data.buildings.pen.population == Services.PEN_LIMIT and Pack.summary(player.bag).eggs == 14,
			"a seeded, timed flock stays within its cap and grants eggs once each cycle")

func expect(building: String, result: String, verb: String = "") -> bool:
	var actual := Services.use(world, OWNER, player, building, verb)
	return check(actual == result, "%s expected %s, got %s" % [building, result, actual])

func check(condition: bool, description: String) -> bool:
	if not condition:
		printerr("SETTLEMENT_SERVICES_FAILED " + description)
	return condition
