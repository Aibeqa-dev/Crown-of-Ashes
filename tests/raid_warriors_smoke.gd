extends "res://tests/siege_engines_smoke.gd"
## Raiders with a trade: when they come, the shield of the shieldman, the torch of the arsonist and the arrows over the fence.

const WorldAvatar = preload("res://scripts/world_avatar_3d.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")

func _run() -> void:
	check_party()
	check_shield()
	check_shield_turn()
	check_arsonist()
	check_arsonist_stopped()
	check_bowman()
	check_bowman_line()
	check_last_bowman()
	check_whole_raid()
	check_missiles_reload()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("RAID_WARRIORS_OK waves, shield, turning, torches, spoiled throws, arrows over fences, dodging, last bowman, whole raids, reload")
	quit(0)

func check_party() -> void:
	_check(Warriors.party(1).is_empty(), "the first raid has only ordinary raiders")
	_check(Warriors.party(2) == ["shieldman"] and Warriors.party(3) == ["shieldman", "arsonist"] and Warriors.party(4) == ["shieldman", "arsonist", "bowman"], "one new kind joins every raid")
	for wave in range(1, 25):
		for heroes in range(1, 6):
			var size := RaidRules.group_size(wave, 1, heroes)
			var variants := range(size).map(func(index: int) -> String: return RaidRules.warrior(wave, index, size).variant)
			var hands := variants.filter(func(variant: String) -> bool: return variant in ["", "brute"]).size()
			_check(hands >= Engines.train(wave).size(), "raid %d against %d has a raider for every engine: %d" % [wave, heroes, hands])
			_check(variants.filter(Bosses.is_boss) == Bosses.leaders(wave), "all leaders of raid %d against %d" % [wave, heroes])
			for kind in Warriors.party(wave):
				_check(kind in variants, "raid %d against %d brings the %s" % [wave, heroes, kind])
	for kind: String in Warriors.KINDS:
		_check(ResourceLoader.exists("res://art/ash/people/%s.glb" % WorldAvatar.RAIDER_BODY.get(kind, kind)), kind + " has a body")
		_check(ResourceLoader.exists("res://art/ash/tools/%s.glb" % Warriors.KINDS[kind].weapon), kind + " has a weapon")
		for item: String in Warriors.KINDS[kind].loot:
			_check(item in Items.STORABLE, "%s drops a real item: %s" % [kind, item])
	arrive(4)
	_check(sim.raid.summary().remaining == int(sim.data.first_raid.size), "new raiders take the places of ordinary ones")
	for id in members(sim):
		_check(not sim.data.bandits[id].has("crew") or not Warriors.is_special(sim.data.bandits[id].variant), "raiders with a trade do not push engines")

func check_shield() -> void:
	arrive(2)
	var id := only("shieldman")
	var foe: Dictionary = sim.data.bandits[id]
	move_to(foe, Vector2(12, 0))
	foe.facing_x = 1.0
	foe.facing_y = 0.0
	var blow := func(side: Vector2, tool: String) -> Array:
		foe.health = 1000.0
		move_to(village.player, Vector2(12, 0) + side)
		var result: String = sim._bow_hit(village.player, -side, id) if tool == "bow" else sim.attack_bandit(village.player, id, -side, tool)
		return [result, 1000.0 - float(foe.health)]
	var front: Array = blow.call(Vector2.RIGHT, "stone_sword")
	var back: Array = blow.call(Vector2.LEFT, "stone_sword")
	_check(front[0] == "bandit_blocked" and back[0] == "bandit_hit" and front[1] < back[1] * 0.2, "the shield stops a sword in front: %.1f and %.1f" % [front[1], back[1]])
	front = blow.call(Vector2.RIGHT * 4.0, "bow")
	back = blow.call(Vector2.LEFT * 4.0, "bow")
	_check(front[0] == "bandit_blocked" and back[0] == "bandit_hit" and front[1] < back[1] * 0.2, "the shield stops arrows in front: %.1f and %.1f" % [front[1], back[1]])
	_check(blow.call(Vector2.DOWN, "stone_sword")[0] == "bandit_hit", "the side is open")
	foe.health = 1000.0
	sim.raid.hit(id, 10.0, Sim.position(foe), true)
	_check(float(foe.health) == 990.0, "fire from below passes the shield")
	sim.refresh_spatial()
	blow.call(Vector2.RIGHT, "stone_sword")
	sim.refresh_spatial()
	_check(sim.snapshot(village.id).bandits[id].get("blocked", false), "everybody sees the block")
	var xp := int(village.player.get("xp", 0))
	foe.health = 1.0
	move_to(village.player, Vector2(11, 0))
	_check(sim.attack_bandit(village.player, id, Vector2.RIGHT, "stone_sword") == "bandit_kneels", "a blow in the back brings him to his knees")
	_check(sim.attack_bandit(village.player, id, Vector2.RIGHT, "stone_sword") == "bandit_defeated", "the next one finishes him")
	_check(int(village.player.xp) - xp >= sim.Heroes.XP.brute, "he is worth more than an ordinary raider")

func check_shield_turn() -> void:
	arrive(2)
	var id := only("shieldman")
	var foe: Dictionary = sim.data.bandits[id]
	var place := Vector2(8, 0)
	move_to(foe, place)
	foe.facing_x = 1.0
	foe.facing_y = 0.0
	sim.intents[village.id].grace_until = 0.0
	# A hero who walks around at a distance of one cell.
	var angle := 0.0
	var open := 0
	for _i in 48:
		angle += 3.0 * RaidRules.SIM_STEP
		village.player.health = 100.0
		move_to(foe, place)
		move_to(village.player, place + Vector2.from_angle(angle))
		step()
		open += int(not Warriors.blocks(sim, id, foe, Sim.position(village.player)))
	_check(open >= 12, "a single hero gets behind him, %d of 48 moments" % open)
	for _i in 24:
		move_to(foe, place)
		village.player.health = 100.0
		step()
	_check(Warriors.blocks(sim, id, foe, Sim.position(village.player)), "he turns to a hero who stands still")
	village.player.health = 100.0
	for _i in 24:
		move_to(foe, place)
		step()
	_check(float(village.player.health) < 100.0, "he strikes the hero before him")

func check_arsonist() -> void:
	arrive(3)
	var house := raise("house", Vector2i(3, -4))
	var id := only("arsonist")
	var foe: Dictionary = sim.data.bandits[id]
	_check(sim.storms.can_ignite(sim, house), "a wooden house can burn")
	# The hero stands in his way, but he does not stop for a fight.
	sim.intents[village.id].grace_until = 0.0
	move_to(foe, Vector2(16, -4))
	move_to(village.player, Vector2(12, -5))
	village.player.health = 100.0
	var full := float(sim.data.buildings[house].hp)
	var warned := false
	for _i in 200:
		step()
		warned = warned or foe.has("aim")
		if sim.data.buildings[house].has("burning"):
			break
	_check(warned and sim.data.buildings[house].has("burning"), "he sets the house on fire after a warning")
	_check(float(village.player.health) == 100.0, "he runs past the hero")
	_check(float(sim.data.buildings[house].hp) < full and foe.held_item == Warriors.KNIFE, "the torch hurts the house and is gone")
	# A second house, behind a fence.
	arrive(3)
	house = raise("house", Vector2i(1, 2))
	wall_in()
	id = only("arsonist")
	foe = sim.data.bandits[id]
	move_to(foe, Vector2(2, 9))
	move_to(village.player, Vector2(60, 0))
	for _i in 200:
		step()
		if sim.data.buildings.get(house, {}).has("burning"):
			break
	_check(sim.data.buildings.get(house, {}).has("burning") and Sim.position(foe).y > 5.0, "he throws over the fence")

func check_arsonist_stopped() -> void:
	arrive(3)
	var house := raise("house", Vector2i(3, -4))
	var id := only("arsonist")
	var foe: Dictionary = sim.data.bandits[id]
	foe.health = 1000.0
	move_to(village.player, Vector2(60, 0))
	move_to(foe, Vector2(7, -4))
	for _i in 60:
		step()
		if foe.has("aim"):
			break
	_check(foe.has("aim"), "he winds up")
	sim.raid.hit(id, 5.0, Sim.position(foe) + Vector2(1, 0), true)
	for _i in 6:
		step()
	_check(sim.data.first_raid.get("missiles", []).is_empty() and not sim.data.buildings[house].has("burning"), "a blow spoils the throw")
	sim.raid.hit(id, 100000.0, Sim.position(foe), true)
	_check(sim.data.first_raid.state == "completed" and not sim.data.first_raid.has("missiles"), "his death ends the raid")

func check_bowman() -> void:
	arrive(4)
	wall_in()
	var id := only("bowman")
	add_companion()
	var foe: Dictionary = sim.data.bandits[id]
	move_to(foe, Vector2(0, 9))
	var stand := Vector2(0, 4)
	var shot := {}
	hero_at(stand)
	for _i in 60:
		step()
		if not sim.data.first_raid.get("missiles", []).is_empty():
			shot = sim.data.first_raid.missiles[0]
			break
	_check(not shot.is_empty() and shot.high, "he shoots over a closed fence")
	if shot.is_empty():
		return
	_check(float(village.player.health) == 100.0, "the arrow needs time")
	for _i in 14:
		step()
	_check(float(village.player.health) < 100.0, "whoever stands still is hit")
	for _i in 60:
		step()
		if not sim.data.first_raid.get("missiles", []).is_empty():
			break
	village.player.health = 100.0
	move_to(village.player, stand + Vector2(1.5, 0))
	for _i in 10:
		step()
	_check(float(village.player.health) == 100.0, "a step aside saves from the arrow")
	# Close by he gives way.
	move_to(foe, Vector2(0, 14))
	hero_at(Vector2(0, 12.5))
	foe.retreat_at = 0.0
	for _i in 8:
		step()
	_check(Sim.position(foe).distance_to(Sim.position(village.player)) > 2.5, "he steps back from a hero who comes close")

func check_bowman_line() -> void:
	arrive(4)
	var house := raise("house", Vector2i(10, 0))
	_check(not Warriors.line(sim, Vector2(7, 0), Vector2(14, 0)).clear, "no shots through a house")
	_check(Warriors.line(sim, Vector2(7, -4), Vector2(14, -4)).clear and not house.is_empty(), "a free line is a flat shot")
	var id := only("bowman")
	add_companion()
	var foe: Dictionary = sim.data.bandits[id]
	wall_in()
	move_to(village.player, Vector2(60, 0))
	move_to(foe, Vector2(0, 8))
	var walls := fences()
	for _i in 160:
		step()
	_check(fences() == walls and foe.held_item == "bow", "he leaves the fence to the others")

func check_last_bowman() -> void:
	arrive(4)
	var id := only("bowman")
	move_to(village.player, Vector2(60, 0))
	var altar: Dictionary = sim.data.buildings[village.altar]
	var before := float(altar.hp)
	for _i in 400:
		step()
	_check(float(altar.hp) < before and sim.data.bandits.get(id, {}).get("held_item", Warriors.KNIFE) == Warriors.KNIFE, "the last bowman takes the knife, so the raid cannot hang")

## Whole raids run against a village without defenders and always come to an end.
func check_whole_raid() -> void:
	for wave: int in [4, 9]:
		village = found_village("")
		sim = village.sim
		sim.world = Field.new(1848)
		sim.data.first_raid.wave = wave
		begin_raid(sim)
		sim.clock += 1.0
		_check(sim.raid.summary().engines.size() == Engines.train(wave).size(), "all engines of raid %d have come" % wave)
		var kinds := members(sim).map(func(id: String) -> String: return sim.data.bandits[id].variant).filter(Warriors.is_special)
		var room := int(sim.data.first_raid.size) - Bosses.leaders(wave).size() - Engines.train(wave).size()
		_check(kinds == Warriors.party(wave, room), "raid %d brings its new raiders" % wave)
		raise("house", Vector2i(3, -4))
		wall_in()
		move_to(village.player, Vector2(60, 0))
		var started := Time.get_ticks_msec()
		var steps := 0
		while sim.data.first_raid.state == "active" and steps < 4000:
			step()
			steps += 1
		_check(sim.data.first_raid.state == "completed", "raid %d ends after %d steps" % [wave, steps])
		print("  raid %d: %d steps, %.2f ms each" % [wave, steps, float(Time.get_ticks_msec() - started) / steps])

func check_missiles_reload() -> void:
	arrive(4)
	only("bowman")
	sim.data.first_raid.missiles = [{"id": "x", "kind": "arrow", "from": [9.0, 9.0], "to": [3.0, 3.0], "at": sim.clock + 0.5, "flight": 0.6, "power": 12.0, "high": false}]
	sim.refresh_spatial()
	_check(sim.snapshot(village.id).raid.missiles.size() == 1, "every player learns about arrows")
	_check(sim.save() == OK, "save with an arrow in the air")
	var again := Sim.new()
	_check(again.open(0, village.path).is_empty(), "reload with an arrow in the air")
	again.login(1, KEY, "Алёна")
	for _i in 8:
		again.clock += RaidRules.SIM_STEP
		again.raid.advance(RaidRules.SIM_STEP)
	_check(again.data.first_raid.missiles.is_empty() and again.raid.living_ids(again, again.data.first_raid.id).any(func(id: String) -> bool: return again.data.bandits[id].variant == "bowman"), "arrows and new raiders survive a reload")

## Leaves one raider of this kind.
func only(kind: String) -> String:
	var found := ""
	for id in members(sim):
		if found.is_empty() and sim.data.bandits[id].variant == kind:
			found = id
		else:
			sim.data.bandits.erase(id)
	_check(not found.is_empty(), kind + " comes with the raid")
	return found

## Somebody far away, so that the bowman is not the last one.
func add_companion() -> void:
	var other: Dictionary = RaidRules.warrior(1, 0)
	other.merge({"raid_id": sim.data.first_raid.id, "x": 400.0, "y": 0.0, "state": "waiting", "swing_until": 0.0, "attack_at": 0.0, "facing_x": 1.0, "facing_y": 0.0})
	sim.data.bandits["companion"] = other

func hero_at(point: Vector2) -> void:
	move_to(village.player, point)
	village.player.health = 100.0
	sim.intents[village.id].grace_until = 0.0

func raise(kind: String, cell: Vector2i) -> String:
	var id: String = sim.place_building(sim.settlement_owner(village.id), kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func fences() -> float:
	var total := 0.0
	for building: Dictionary in sim.data.buildings.values():
		if Placement.is_fence(building.type):
			total += float(building.hp)
	return total
