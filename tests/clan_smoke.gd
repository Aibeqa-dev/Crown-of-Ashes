extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Clans = preload("res://scripts/clans.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const RaidRules = preload("res://scripts/raid_rules.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const ResidentFixture = preload("res://tests/resident_fixture.gd")
const KEY := "abababababababababababababababababababababababab"

var failed := false
var paths: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check_choice()
	check_bonuses()
	check_hiring()
	check_fighters()
	check_raids()
	check_old_save()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed:
		quit(1)
		return
	print("CLAN_SMOKE_OK choice, bonuses, fighters, repeated raids and old saves")
	quit(0)

func check_choice() -> void:
	var village := found_village("")
	var sim: RefCounted = village.sim
	check(act(sim, "hire_fighter") == "clan_required", "a fighter needs a clan")
	check(act(sim, "choose_clan", ["north"]) == "denied", "an unknown clan is refused")
	check(sim.snapshot(village.id).clan.is_empty(), "a new settlement has no clan")
	check(act(sim, "choose_clan", ["oakwood"]) == "clan_joined", "join a clan")
	check(act(sim, "choose_clan", ["greycliff"]) == "clan_taken", "a clan is chosen once")
	check(sim.save() == OK, "save the clan")
	var again := Sim.new()
	check(again.open(0, village.path).is_empty(), "reload the clan")
	again.login(1, KEY, "Алёна")
	var frame: Dictionary = again.snapshot(village.id)
	check(frame.clan.id == "oakwood" and frame.clans[village.owner] == "oakwood" and frame.clan.limit == 1, "the clan survives a reload and is published")

func check_bonuses() -> void:
	for clan: String in Clans.CLANS:
		var village := found_village(clan)
		var sim: RefCounted = village.sim
		var player: Dictionary = village.player
		var plain := found_village("")
		check(is_equal_approx(sim.strike_damage(player, 10.0), 12.0 if clan == "emberforge" else 10.0), clan + " weapon damage")
		var full_cost: int = plain.sim.weapon_upgrade_cost(plain.player, "stone_sword")
		var cost: int = sim.weapon_upgrade_cost(player, "stone_sword")
		check(cost == (ceili(full_cost * 0.5) if clan == "emberforge" else full_cost) and cost > 0, clan + " upgrade cost")
		for pair in [village, plain]:
			pair.player.satiety = 80.0
			pair.sim.advance(4.0)
		var hunger: float = (80.0 - float(player.satiety)) / (80.0 - float(plain.player.satiety))
		check(absf(hunger - (0.67 if clan == "stillford" else 1.0)) < 0.02, clan + " hunger")
		var limit := int(Clans.bonus(clan, "residents", Clans.BASE_RESIDENTS))
		check(limit == (10 if clan == "stillford" else 8), clan + " residents")
		for index in limit - 1:
			sim.data.npcs["filler_%d" % index] = {"owner": village.owner, "home": "", "x": 0, "y": 0}
		var house: String = sim.place_building(village.owner, "house", Vector2i(5, 3), {})
		sim.data.buildings[house].progress = 100.0
		sim.building_finished(sim.data.buildings[house])
		check(ResidentFixture.arriving(sim, village.owner, "Мира") == "rescued", clan + " takes residents up to its limit")
		check(ResidentFixture.arriving(sim, village.owner, "Лада") == "beds", clan + " refuses residents over its limit")

func check_hiring() -> void:
	var village := found_village("greycliff")
	var sim: RefCounted = village.sim
	var player: Dictionary = village.player
	check(act(sim, "hire_fighter") == "cost", "a fighter costs materials")
	stock(player)
	var spot := Sim.position(player)
	move_to(player, spot + Vector2(12, 0))
	check(act(sim, "hire_fighter") == "near_altar", "fighters are called at the ledger")
	move_to(player, spot)
	var before := int(Pack.summary(player.bag).get("wood", 0))
	check(act(sim, "hire_fighter") == "fighter_hired" and int(Pack.summary(player.bag).get("wood", 0)) == before - int(Clans.FIGHTER_COST.wood), "hire and pay")
	stock(player)
	check(act(sim, "hire_fighter") == "fighter_limit", "one fighter before any victory")
	sim.data.raids_repelled[village.owner] = 2
	check(act(sim, "hire_fighter") == "fighter_hired", "a second fighter after two victories")
	var ids: Array = sim.fighter_ids(village.owner)
	check(act(sim, "resident_task", [ids[0], {"kind": "builder"}]) != "task_assigned", "a fighter takes no village work")
	var public: Dictionary = sim.spatial_npc(sim.data.npcs[ids[0]])
	check(public.fighter == "greycliff" and public.tool == "iron_sword", "the fighter and weapon are published")
	check(sim.save() == OK, "save fighters")
	var again := Sim.new()
	check(again.open(0, village.path).is_empty() and again.fighter_ids(village.owner).size() == 2, "fighters survive a reload")

func check_fighters() -> void:
	for clan: String in Clans.FIGHTERS:
		var village := found_village(clan)
		var sim: RefCounted = village.sim
		stock(village.player)
		check(act(sim, "hire_fighter") == "fighter_hired", clan + " hires")
		var npc: Dictionary = sim.data.npcs[sim.fighter_ids(village.owner)[0]]
		begin_raid(sim)
		var origin := Sim.position(npc)
		var ids := members(sim)
		for id in ids.slice(2):
			sim.data.bandits.erase(id)
		var spot := origin + Vector2(4 if clan == "oakwood" else 1, 0)
		for id: String in ids.slice(0, 2):
			sim.data.bandits[id].merge({"x": spot.x, "y": spot.y, "health": 500.0, "max_health": 500.0, "attack_at": INF}, true)
		move_to(village.player, origin + Vector2(0, 1))
		village.player.health = 50.0
		npc.raid_attack_at = 0.0
		sim.clock += 0.01
		sim.raid.tick_guard(sim.fighter_ids(village.owner)[0], npc, 0.25)
		var first: float = 500.0 - float(sim.data.bandits[ids[0]].health)
		var second: float = 500.0 - float(sim.data.bandits[ids[1]].health)
		var fighter: Dictionary = Clans.FIGHTERS[clan]
		var strike := float(fighter.damage) * Clans.bonus(clan, "damage")
		check(is_equal_approx(maxf(first, second), strike), "%s strikes for %s, dealt %s" % [clan, strike, maxf(first, second)])
		check(is_equal_approx(minf(first, second), strike * float(fighter.get("splash", 0.0))), clan + " splash")
		check((float(village.player.health) > 50.0) == fighter.has("healing"), clan + " healing")
		npc.health = 100.0
		sim.raid.damage_guard(sim, npc, 10.0)
		check(is_equal_approx(100.0 - float(npc.health), 10.0 * float(fighter.get("armor", 1.0)) * Clans.bonus(clan, "raid_damage")), clan + " armor")

func check_raids() -> void:
	var village := found_village("emberforge")
	var sim: RefCounted = village.sim
	var previous := 0
	for wave in range(1, 5):
		begin_raid(sim)
		var raid: Dictionary = sim.data.first_raid
		check(int(raid.wave) == wave and members(sim).size() == int(raid.size) + Engines.train(wave).size() and int(raid.size) > previous, "raid %d is larger than the last" % wave)
		var variants := members(sim).map(func(id: String) -> String: return sim.data.bandits[id].variant)
		check(variants.has("brute") == (wave >= RaidRules.BRUTE_WAVE) and variants.filter(Bosses.is_boss) == Bosses.leaders(wave), "warriors of raid %d" % wave)
		previous = int(raid.size)
		for id in members(sim):
			sim.raid.hit(id, 10000, Sim.position(sim.data.bandits[id]))
		check(raid.state == "completed" and raid.repelled and sim.data.raids_repelled[village.owner] == wave, "count victory %d" % wave)
		sim.clock += RaidRules.AFTERMATH + 0.5
		sim.raid.advance(0.25)
		var wait: float = float(sim.data.first_raid.due_at) - sim.calendar_time()
		check(sim.data.first_raid.state == "scheduled" and wait > 1.99 * Calendar.DAY_SECONDS and wait < 3.01 * Calendar.DAY_SECONDS, "rest between raids")
	check(RaidRules.schedule_next(1, {"serial": 40, "wave": 40, "repelled": true}, 0).size == RaidRules.LARGEST_GROUP, "group size is capped")
	var lost := RaidRules.schedule_next(1, {"serial": 3, "wave": 3, "repelled": false}, 0)
	check(int(lost.wave) == 3 and int(lost.serial) == 4, "a lost raid does not make the next one stronger")

func check_old_save() -> void:
	var village := found_village("")
	var sim: RefCounted = village.sim
	sim.data.erase("clans")
	sim.data.erase("raids_repelled")
	var raid: Dictionary = sim.data.first_raid
	for field in ["serial", "wave"]:
		raid.erase(field)
	raid.state = "completed"
	raid.completed_at = sim.clock
	check(sim.save() == OK, "write a save from before clans")
	var again := Sim.new()
	check(again.open(0, village.path).is_empty(), "open a save from before clans")
	again.login(1, KEY, "Алёна")
	check(act(again, "choose_clan", ["stillford"]) == "clan_joined", "an old settlement can join a clan")
	again.advance(RaidRules.AFTERMATH + 1.0)
	check(again.data.first_raid.state == "scheduled" and int(again.data.first_raid.wave) == 2, "an old world with a finished raid gets the next one")

func begin_raid(sim: RefCounted) -> void:
	sim.clock += maxf(0.0, float(sim.data.first_raid.due_at) - sim.calendar_time()) + 0.01
	sim.raid.advance(0.0)
	check(sim.data.first_raid.state == "active", "the raid starts")

func members(sim: RefCounted) -> Array[String]:
	return sim.raid.living_ids(sim, sim.data.first_raid.id)

func found_village(clan: String) -> Dictionary:
	var path := "user://clan-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	var sim := Sim.new()
	check(sim.open(1848, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Алёна")
	var owner: String = sim.settlement_owner(id)
	var altar: String = sim.place_building(sim.settlement_owner(owner), "settlement_center", Vector2i.ZERO, {})
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	var player: Dictionary = sim.data.players[id]
	move_to(player, Vector2(sim.entrance_of(sim.data.buildings[altar])))
	if not clan.is_empty():
		check(sim.choose_clan(sim.settlement_owner(owner), clan) == "clan_joined", "found a village of " + clan)
	return {"sim": sim, "id": id, "owner": owner, "player": player, "path": path, "altar": altar}

func stock(player: Dictionary) -> void:
	for item: String in Clans.FIGHTER_COST:
		Pack.add(player.bag, item, Clans.FIGHTER_COST[item])

func act(sim: RefCounted, action: String, args := []) -> String:
	sim.clock += 1.0
	return sim.command(1, action, args)

func move_to(actor: Dictionary, point: Vector2) -> void:
	actor.x = point.x
	actor.y = point.y

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("CLAN_SMOKE_FAILED ", label)
