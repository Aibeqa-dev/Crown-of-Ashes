extends SceneTree
## Seasons, winter stores, cold residents and heroes, frozen gardens, blizzards, old saves and the season plate.

const Sim = preload("res://scripts/simulation.gd")
const Winter = preload("res://scripts/winter.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Hud = preload("res://scripts/game_ui.gd")
const KEY := "abababababababababababababababababababababababab"
const DAY := Calendar.DAY_SECONDS
const WINTER := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS

var failed := false
var paths: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check_seasons()
	check_stores()
	check_shortage()
	check_hero()
	check_plants()
	check_blizzard()
	check_old_world()
	for language: String in ["ru", "en"]:
		check_plate(language)
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed:
		quit(1)
		return
	print("WINTER_SMOKE_OK seasons, stores, illness, heroes, plants, blizzard, old worlds and the season plate")
	quit(0)

func check_seasons() -> void:
	for index in 8:
		check(Calendar.season(index * DAY + 1.0) == Calendar.SEASONS[index / 2], "two days for every season: %d" % index)
	check(Calendar.until_winter(0.0) == 6.0 * DAY and Calendar.until_winter(WINTER + 5.0) == 0.0, "count the days to winter")
	check(Calendar.season(Calendar.YEAR_SECONDS + 1.0) == "spring" and Calendar.year(Calendar.YEAR_SECONDS + 1.0) == 1, "the year goes round")
	for seed_value in [1, 1848, 77]:
		var before := Calendar.snow_cover(0.0, seed_value)
		var air := Calendar.air_temperature(0.0)
		for second in range(1, int(Calendar.YEAR_SECONDS) + 300):
			var snow := Calendar.snow_cover(second, seed_value)
			var now := Calendar.air_temperature(second)
			if not Calendar.is_winter(second):
				check(is_zero_approx(snow) and Calendar.weather(second, seed_value) not in ["snow", "blizzard"],
					"no snow on the ground or in the air outside winter: %d" % second)
			check(absf(snow - before) < 0.08, "snow never jumps: %d, %.2f to %.2f" % [second, before, snow])
			check(absf(now - air) < 1.0, "air never jumps: %d, %.1f to %.1f" % [second, air, now])
			before = snow
			air = now
			if second > WINTER + 40.0 and second < Calendar.YEAR_SECONDS - 40.0:
				check(snow >= Calendar.SWEPT_SNOW - 0.01 and now < 0.0, "winter is white and frosty: %d" % second)
		for day in Calendar.YEAR_DAYS:
			check(Drifts.growth(Calendar.snow_cover((day + 1) * DAY - 0.01, seed_value)) < 0.001, "drifts are gone when their places change")
	check(Calendar.weather(313.0, 4) == "clear" and Calendar.season(313.0) == "spring", "clear spring night on day two at 00:08")
	check(Calendar.weather(WINTER + 370.0, 1848) == "snow", "winter nights still bring snow")
	check(is_equal_approx(Calendar.blizzard_seconds(WINTER, Calendar.YEAR_SECONDS, 1848), 98.0) and Calendar.blizzard_seconds(0.0, WINTER, 1848) == 0.0, "a blizzard on every winter day")

func check_stores() -> void:
	var village := found(4)
	var sim: RefCounted = village.sim
	var chest: Dictionary = village.chest
	set_time(sim, WINTER - DAY)
	var need := Winter.summary(sim, village.owner)
	check(need.firewood == 0 and need.firewood_need == 36 and need.food_need == 8, "the plan for four residents: %s" % [need])
	chest.stock.firewood = need.firewood_need
	chest.stock.camp_meal = 4
	chest.stock.roast_meat = 2
	check(Winter.summary(sim, village.owner).food == 8, "roast meat feeds two")
	pass_time(sim, DAY - 1.0)
	check(chest.stock.firewood == 36 and chest.stock.camp_meal == 4, "nothing is taken before winter")
	var xp := int(village.player.xp)
	var coldest := 100.0
	for _step in int(Calendar.SEASON_SECONDS / 2.0):
		pass_time(sim, 2.0)
		if Calendar.is_winter(sim.calendar_time()):
			check(not sim.data.settlements[village.owner].cold and not sim.data.settlements[village.owner].hungry, "the plan is enough at %.0f" % sim.calendar_time())
		for npc: Dictionary in village.people:
			coldest = minf(coldest, float(npc.health))
	check(coldest == 100.0, "residents with stores stay healthy")
	check(int(chest.stock.firewood) <= 1 and int(chest.stock.get("camp_meal", 0)) + int(chest.stock.get("roast_meat", 0)) <= 1, "and use them up: %s" % [chest.stock])
	pass_time(sim, 2.0)
	var record: Dictionary = sim.data.settlements[village.owner]
	check(record.winters == 1 and not record.has("cold") and int(village.player.xp) == xp + Winter.SURVIVAL_XP, "a survived winter is remembered and rewarded")
	check(Winter.summary(sim, village.owner).firewood_need > 36, "the next winter asks for more")

func check_shortage() -> void:
	var village := found(2)
	var sim: RefCounted = village.sim
	var npc: Dictionary = village.people[0]
	var guard: Dictionary = village.people[1].duplicate(true)
	guard.fighter = "oakwood"
	guard.max_health = 110.0
	sim.data.npcs.guard = guard
	set_time(sim, WINTER)
	check(Winter.pace(npc) == 1.0, "a healthy resident works at full speed")
	pass_time(sim, 130.0)
	check(sim.data.settlements[village.owner].cold and Winter.pace(npc) == Winter.COLD_PACE, "without firewood residents slow down")
	pass_time(sim, 330.0)
	check(npc.warmth == 0.0 and npc.satiety == 0.0 and is_equal_approx(Winter.pace(npc), Winter.COLD_PACE * Winter.HUNGRY_PACE), "cold and hunger add up")
	pass_time(sim, 440.0)
	var xp := int(village.player.xp)
	check(is_equal_approx(npc.health, Winter.WORST_HEALTH), "illness has a limit: %.1f" % npc.health)
	check(not guard.has("warmth") and guard.health == 100.0, "clan fighters look after themselves")
	check(float(npc.morale) < 45.0, "morale falls")
	var stock: Dictionary = village.chest.stock
	stock.firewood = 50
	stock.meal = 20
	pass_time(sim, 60.0)
	check(not npc.has("satiety") and Winter.pace(npc) == 1.0, "firewood and food bring them back")
	check(stock.meal < 20 and stock.firewood < 50, "the stores are used")
	set_time(sim, Calendar.YEAR_SECONDS)
	pass_time(sim, 1.0)
	var record: Dictionary = sim.data.settlements[village.owner]
	check(int(village.player.xp) == xp and record.winters == 1 and not record.has("suffered"), "a hungry winter brings no experience")
	# A sick resident goes to bed on their own.
	var priorities: RefCounted = sim.worker_system.priorities
	npc.health = 30.0
	check(priorities.tick(sim, village.ids[0], npc, 0.25) and npc.needs_care, "a sick resident seeks a bed")

func check_hero() -> void:
	var village := found(0)
	var sim: RefCounted = village.sim
	var player: Dictionary = village.player
	var spot := open_ground(sim)
	player.x = spot.x
	player.y = spot.y
	var lost := {}
	for case: Array in [["summer", 2.0 * DAY + 60.0, ""], ["bare", WINTER + 60.0, ""], ["padded", WINTER + 60.0, "padded_clothing"], ["night", WINTER + 420.0, ""]]:
		set_time(sim, case[1])
		player.warmth = 60.0
		player.clothing = case[2]
		sim.intents[village.id].erase("snow")
		sim.gale = false
		Services.advance(sim, 1.0)
		lost[case[0]] = 60.0 - float(player.warmth)
	check(lost.summer < 0.0 and lost.bare > 0.3 and lost.night > lost.bare, "winter bites by day and more by night: %s" % [lost])
	check(is_equal_approx(lost.padded, lost.bare * 0.4), "padded clothes keep the warmth")
	set_time(sim, WINTER + 60.0)
	player.clothing = ""
	player.warmth = 10.0
	check(sim.snapshot(village.id).needs.get("cold_damage", false), "frost hurts by day")
	sim.gale = true
	player.warmth = 60.0
	Services.advance(sim, 1.0)
	check(is_equal_approx(60.0 - float(player.warmth), lost.bare * Services.BLIZZARD_CHILL), "a blizzard is colder")

func check_plants() -> void:
	var village := found(0)
	var sim: RefCounted = village.sim
	set_time(sim, WINTER - 20.0)
	sim.data.buildings[village.garden].crop = {"item": "herbs", "ready_at": sim.clock + 200.0}
	sim.data.deposits["900,900"] = {"x": 900, "y": 900, "kind": "herbs", "left": 0, "regrow_at": sim.clock + 200.0}
	sim.data.deposits["901,900"] = {"x": 901, "y": 900, "kind": "wood", "left": 0, "regrow_at": sim.clock + 200.0}
	pass_time(sim, 320.0)
	var left: float = float(sim.data.buildings[village.garden].crop.ready_at) - sim.clock
	check(absf(left - 180.0) < 2.0, "a garden sleeps through winter: %.1f" % left)
	check(float(sim.data.deposits["900,900"].regrow_at) > sim.clock + 170.0 and float(sim.data.deposits["901,900"].regrow_at) < sim.clock, "herbs wait for spring, trees do not")
	set_time(sim, DAY + 140.0)
	sim.data.buildings[village.garden].crop.ready_at = sim.clock + 100.0
	Winter.advance(sim, 10.0)
	check(is_equal_approx(float(sim.data.buildings[village.garden].crop.ready_at) - sim.clock, 95.0), "rain helps the garden")

func check_blizzard() -> void:
	var village := found(0)
	var sim: RefCounted = village.sim
	set_time(sim, WINTER + Calendar.weather_shift(6, sim.weather_seed()) + 140.0)
	sim.advance(0.05)
	check(sim.gale and is_equal_approx(sim.snow_speed("nobody", 4.0), 4.0 * Winter.WALKER_PACE), "a blizzard slows walkers")
	set_time(sim, WINTER + 40.0)
	sim.advance(0.05)
	check(not sim.gale and sim.snow_speed("nobody", 4.0) == 4.0, "and passes")

func check_old_world() -> void:
	var village := found(3)
	var sim: RefCounted = village.sim
	set_time(sim, WINTER + 100.0)
	sim.data.erase("mild_until")
	check(sim.save() == OK, "save an old world")
	var opened := Sim.new()
	check(opened.open(1848, sim.save_path).is_empty() and opened.data.mild_until == Calendar.YEAR_SECONDS, "an old world opens in a mild winter")
	check(not Winter.is_harsh(opened) and Winter.summary(opened, village.owner).mild, "it asks for nothing")
	check(Winter.summary(opened, village.owner).firewood_need > 27, "and shows what the next winter needs")
	opened.calendar_offset += Calendar.YEAR_SECONDS
	check(Winter.is_harsh(opened), "the next one is real")
	check(sim.save() == OK and opened.open(1848, sim.save_path).is_empty() and opened.data.mild_until == Calendar.YEAR_SECONDS, "the mercy is given once")

func check_plate(language: String) -> void:
	var hud: Control = Hud.new()
	root.add_child(hud)
	hud.setup(language)
	var village := found(5)
	set_time(village.sim, 0.0)
	hud.refresh(village.sim.snapshot(village.id), village.id)
	var plate: Control = hud.season_plate
	check(not plate.stores.visible and plate.countdown.text.contains("6"), "spring only counts the days")
	set_time(village.sim, WINTER - 100.0)
	hud.refresh(village.sim.snapshot(village.id), village.id)
	check(plate.stores.visible and plate.firewood.text.contains("0 / 45") and hud.settlement_winter.text.contains("45"), "autumn shows the stores: " + plate.firewood.text)
	set_time(village.sim, WINTER + 10.0)
	pass_time(village.sim, 1.0)
	hud.refresh(village.sim.snapshot(village.id), village.id)
	check(plate.trouble.visible, "winter complains about empty stores")
	check(plate.size.y < 150.0, "the complaints do not stretch the plate: %s" % plate.size)
	check(plate.get_combined_minimum_size().x <= 279.0, "the plate keeps its width: %s" % plate.get_combined_minimum_size())
	hud.queue_free()

func open_ground(sim: RefCounted) -> Vector2:
	for x in range(20, 60):
		var spot := Vector2(x, 0)
		if sim.can_move(spot) and not Services.has_nearby_heat(sim, spot):
			return spot
	return Vector2.ZERO

func set_time(sim: RefCounted, elapsed: float) -> void:
	sim.calendar_offset = elapsed - sim.clock

## Runs the winter rules alone, or a whole step of the world for the plants.
func pass_time(sim: RefCounted, seconds: float, step := 0.5) -> void:
	for _index in ceili(seconds / step):
		sim.clock += step
		sim.gale = Calendar.weather(sim.calendar_time(), sim.weather_seed()) == "blizzard"
		Winter.advance(sim, step)

func found(count: int) -> Dictionary:
	var sim := Sim.new()
	var path := "user://winter-smoke-%d-%d.json" % [Time.get_ticks_usec(), paths.size()]
	paths.append(path)
	check(sim.open(1848, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Мира")
	var player: Dictionary = sim.data.players[id]
	var owner: String = sim.settlement_owner(id)
	var center := Vector2i(Sim.position(player).round())
	Worlds.clear_glade(sim, center)
	Worlds.build(sim, owner, "settlement_center", center)
	Worlds.build(sim, owner, "house", center)
	var chest: Dictionary = sim.data.buildings[Worlds.build(sim, owner, "warehouse", center)]
	var garden := Worlds.build(sim, owner, "garden", center)
	var people: Array[Dictionary] = []
	var ids: Array[String] = []
	for index in count:
		var spot: Vector2i = sim._clear_standing_cell(center + Vector2i(index - 2, 4), center)
		ids.append(sim.next_id("n"))
		sim.data.npcs[ids[-1]] = {"owner": sim.settlement_owner(owner), "name": "Житель", "x": spot.x, "y": spot.y, "health": 100.0, "role": "idle",
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
		people.append(sim.data.npcs[ids[-1]])
	sim.refresh_spatial()
	return {"sim": sim, "id": id, "owner": owner, "player": player, "chest": chest, "garden": garden, "people": people, "ids": ids}

func check(condition: bool, message: String) -> void:
	if not condition and not failed:
		failed = true
		printerr("WINTER_SMOKE_FAILED ", message)
