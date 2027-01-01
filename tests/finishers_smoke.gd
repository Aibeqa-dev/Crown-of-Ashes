extends "res://tests/siege_engines_smoke.gd"
## The end of a fight hand to hand: shields that split, raiders on their knees and the last blow.

const Finishers = preload("res://scripts/finishers.gd")
const Settings = preload("res://scripts/settings_system.gd")
const PLACE := Vector2(12, 0)

func _run() -> void:
	check_shield()
	check_who_kneels()
	check_helpless_and_up_again()
	check_last_blow()
	check_blows_differ()
	check_last_raider()
	check_camp_guard()
	check_reload()
	check_setting()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("FINISHERS_OK shields, axes and arrows, who kneels, getting up, last blow, last raider, camps, reload, setting")
	quit(0)

func check_shield() -> void:
	var blows := {}
	for tool: String in ["iron_sword", "axe", "bow"]:
		var foe := shieldman()
		var count := 0
		var result := ""
		while result != "shield_split" and count < 60:
			result = strike(Vector2.RIGHT, tool)
			count += 1
		blows[tool] = count
		_check(result == "shield_split" and not Finishers.has_shield(foe), "the %s splits the shield after %d blows" % [tool, count])
		if tool == "axe":
			_check(sim.is_pinned("foe") and raider_record().get("reels", false) and raider_record().shield == 0.0, "he reels, and everybody sees it")
			_check(strike(Vector2.RIGHT, tool) == "bandit_hit", "now his front is open")
			pass_seconds(Finishers.REEL_SECONDS + 0.1)
			_check(not sim.is_pinned("foe") and sim.raid.Warriors.pace(foe) == 1.0, "then he comes on, faster than with the shield")
	_check(blows.iron_sword >= 2 and blows.iron_sword <= 8 and blows.axe <= blows.iron_sword and blows.bow > blows.iron_sword, "axes are quicker and arrows slower: %s" % blows)
	var foe := shieldman()
	strike(Vector2.LEFT, "axe")
	_check(Finishers.shield_share(foe) == 1.0, "a blow in the back does not touch the shield")

func check_who_kneels() -> void:
	for variant: String in Finishers.STRONG + ["boss_ulf"]:
		raider(variant)
		_check(strike(Vector2.LEFT, "iron_sword") == "bandit_kneels", variant + " falls to his knees")
	for way: Array in [["an arrow", "bow"], ["a trap", ""]]:
		raider("brute")
		var result: String = strike(Vector2.LEFT, way[1]) if way[1] == "bow" else sim.raid.hit("foe", 500.0, PLACE, true, "", "trap")
		_check(result == "bandit_defeated", way[0] + " kills at once: " + result)
	raider("brute")
	_check(sim.raid.hit("foe", 500.0, PLACE + Vector2.LEFT, false, "", "guard") == "bandit_defeated", "a guard kills at once")
	raider("ram")
	_check(strike(Vector2.LEFT, "axe") == "engine_broken", "a ram has no knees")
	var kneeling := 0
	for index in 90:
		raider("", "usual-%d" % index)
		kneeling += int(strike(Vector2.LEFT, "iron_sword", "usual-%d" % index) == "bandit_kneels")
	_check(kneeling > 15 and kneeling < 45, "some of the ordinary ones, %d of 90" % kneeling)

func check_helpless_and_up_again() -> void:
	var foe := raider("berserker")
	sim.intents[village.id].grace_until = 0.0
	strike(Vector2.LEFT, "iron_sword")
	var at := Sim.position(foe)
	village.player.health = 100.0
	pass_seconds(Finishers.KNEEL_SECONDS - 0.5)
	_check(Sim.position(foe) == at and float(village.player.health) == 100.0, "on his knees he neither walks nor strikes")
	_check(raider_record().get("kneels", false), "everybody sees him on his knees")
	pass_seconds(1.0)
	_check(not Finishers.kneels(foe) and is_equal_approx(float(foe.health), float(foe.max_health) * Finishers.RISEN_HEALTH), "left alone he gets up with %.0f health" % float(foe.health))
	foe.health = 1.0
	move_to(foe, PLACE)
	_check(strike(Vector2.LEFT, "iron_sword") == "bandit_defeated", "he does not kneel twice")

func check_last_blow() -> void:
	raider("brute")
	strike(Vector2.LEFT, "iron_sword")
	sim.refresh_spatial()
	_check(not sim.snapshot(village.id).players[village.id].has("finishing"), "no last blow yet")
	sim.intents[village.id].grace_until = 0.0
	var xp := int(village.player.get("xp", 0))
	var drops: int = sim.data.drops.size()
	_check(strike(Vector2.LEFT, "iron_sword") == "bandit_defeated", "the next blow is the last one")
	_check(int(village.player.xp) - xp == sim.Heroes.XP.brute and sim.data.drops.size() > drops, "it gives experience and loot once")
	sim.refresh_spatial()
	var shown: Dictionary = sim.snapshot(village.id).players[village.id].get("finishing", {})
	_check(shown.get("id", "") == "foe" and not shown.grand and shown.blow in Finishers.BLOWS, "the picture learns about it: %s" % shown)
	village.player.health = 100.0
	sim.damage_player(village.id, 30.0)
	_check(float(village.player.health) == 100.0, "nobody hurts the hero in the middle of it")
	sim.clock += Finishers.FINISH_SECONDS + 0.1
	sim.damage_player(village.id, 30.0)
	_check(float(village.player.health) < 100.0, "the shelter is short")
	sim.refresh_spatial()
	_check(not sim.snapshot(village.id).players[village.id].has("finishing"), "then it is over")

func check_blows_differ() -> void:
	var intent := {}
	var seen: Array[String] = []
	for index in 40:
		Finishers.finish(intent, "foe-%d" % index, false, index * 1.7)
		seen.append(intent.finishing.blow)
		_check(index == 0 or seen[index] != seen[index - 1], "never the same blow twice in a row")
	for blow: String in Finishers.BLOWS:
		_check(blow in seen.slice(0, 4), "the first four blows are all different: %s" % [seen.slice(0, 4)])
		_check(seen.count(blow) >= 7, "%s comes as often as the others: %d" % [blow, seen.count(blow)])

func check_last_raider() -> void:
	raider("", "plain-0")
	sim.data.bandits.erase("other")
	sim.data.first_raid.merge({"spawned": sim.data.first_raid.size}, true)
	if sim.raid.pending(sim.data.first_raid) > 0:
		_check(false, "nobody else is on the way: %d" % sim.raid.pending(sim.data.first_raid))
	_check(strike(Vector2.LEFT, "iron_sword", "plain-0") == "bandit_kneels", "the last raider of a wave always kneels")
	strike(Vector2.LEFT, "iron_sword", "plain-0")
	_check(sim.intents[village.id].finishing.grand, "and his end is a great one")

func check_camp_guard() -> void:
	arrive(2)
	var camp: String = sim.data.rescue_camps.keys()[0]
	var guard: String = sim.data.rescue_camps[camp].guards[0]
	var foe: Dictionary = sim.data.bandits[guard]
	foe.variant = "enforcer"
	foe.health = 1.0
	move_to(foe, PLACE)
	_check(strike(Vector2.LEFT, "iron_sword", guard) == "bandit_kneels", "a guard of a camp kneels too")
	_check(strike(Vector2.LEFT, "iron_sword", guard) == "bandit_defeated", "and is finished")

func check_reload() -> void:
	var foe := shieldman()
	strike(Vector2.RIGHT, "iron_sword")
	var left := Finishers.shield_share(foe)
	raider("brute", "kneeling")
	strike(Vector2.LEFT, "iron_sword", "kneeling")
	_check(sim.save() == OK, "save")
	var other := Sim.new()
	_check(other.open(1848, village.path).is_empty(), "open again")
	var again: Dictionary = other.data.bandits
	_check(again.has("foe") and is_equal_approx(Finishers.shield_share(again.foe), left), "the worn shield stays worn")
	_check(again.has("kneeling") and again.kneeling.has("knelt"), "who knelt does not kneel again")
	Finishers.tend(again.kneeling, other.clock + Finishers.KNEEL_SECONDS + 1.0)
	_check(not Finishers.kneels(again.kneeling), "nobody stays on his knees for ever")

func check_setting() -> void:
	var settings := Settings.new()
	_check(settings.defaults().finisher_camera, "the close view is on")
	settings.free()

func shieldman() -> Dictionary:
	var foe := raider("shieldman")
	foe.merge({"health": 1000.0, "facing_x": 1.0, "facing_y": 0.0}, true)
	return foe

## One raider alone with the hero, a blow away from death. Another one far away keeps the raid going.
func raider(variant: String, id := "foe") -> Dictionary:
	if sim == null or id in ["foe", "plain-0"]:
		arrive(4)
		sim.data.first_raid.erase("trickle")
		for other in sim.data.bandits.keys():
			if sim.data.bandits[other].get("raid_id", "") == sim.data.first_raid.id:
				if not sim.data.bandits.has("other"):
					sim.data.bandits.other = sim.data.bandits[other]
				sim.data.bandits.erase(other)
		move_to(sim.data.bandits.other, Vector2(60, 60))
	var foe: Dictionary = sim.data.bandits.other.duplicate(true)
	foe.merge({"variant": variant, "health": 1.0, "max_health": 90.0}, true)
	sim.data.bandits[id] = foe
	move_to(foe, PLACE)
	return foe

func strike(side: Vector2, tool: String, id := "foe") -> String:
	sim.clock += 0.1
	move_to(village.player, PLACE + side)
	if tool == "bow":
		return sim._bow_hit(village.player, -side, id)
	return sim.attack_bandit(village.player, id, -side, tool)

func raider_record() -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(village.id).bandits.get("foe", {})

func pass_seconds(seconds: float) -> void:
	for _index in roundi(seconds / RaidRules.SIM_STEP):
		step()
