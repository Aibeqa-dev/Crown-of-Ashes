extends SceneTree

const Pack = preload("res://scripts/pack_inventory.gd")
const Services = preload("res://scripts/settlement_services.gd")
const StationWork = preload("res://scripts/station_work.gd")
const OWNER := "p1"

class ServiceWorld extends RefCounted:
	var data := {"buildings": {}, "players": {}, "settlements": {}, "npcs": {}}
	var by_owner := {}
	var intents := {}
	var clock := 0.0

	func calendar_time() -> float:
		return clock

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
	if not personal_services() or not settlement_services() or not livestock():
		quit(1)
		return
	print("SETTLEMENT_SERVICES_OK water, washing, fire, bed, defense, sign, livestock, morale, sanitation and meals")
	quit(0)

func personal_services() -> bool:
	if not check(Services.use(world, "other", player, "well") == "denied", "only the owner can use the building"):
		return false
	if not expect("well", "water_drawn:3") or not expect("well", "service_busy") or not expect("washhouse", "washed"):
		return false
	if not check(Pack.summary(player.bag).water == 2 and player.hygiene == 100.0, "washing spends one water and restores hygiene"):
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
	if not expect("warning_sign", "sign_cleared"):
		return false
	world.clock += 1.1
	return expect("warning_sign", "sign_marked") and check(world.data.buildings.warning_sign.marked, "warning flag is persisted")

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
	if not check(Pack.summary(player.bag).firewood == 0 and world.data.settlements[OWNER].sanitation == 100.0,
			"sanitation consumes fuel and raises a saved settlement condition"):
		return false
	Pack.add(player.bag, "camp_meal", 1)
	player.stamina = 30.0
	return check(StationWork.use_item(player, "camp_meal") == "meal_eaten" and player.stamina == 60.0,
			"a camp meal restores personal stamina")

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
