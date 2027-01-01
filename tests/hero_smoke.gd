extends "res://tests/checks.gd"
## Experience, levels and skills of heroes: rules on the server, old saves and the skill window.

const Sim = preload("res://scripts/simulation.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const RaidRules = preload("res://scripts/raid_rules.gd")
const Hud = preload("res://scripts/game_ui.gd")
const HeroUI = preload("res://scripts/hero_ui.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const ALLY := "efefefefefefefefefefefefefefefefefefefefefefefef"

var paths: Array[String] = []

func _run() -> void:
	check_levels()
	check_learning()
	check_sources()
	check_passives()
	check_dash()
	check_whirl()
	check_rally()
	check_saves()
	for language: String in ["ru", "en"]:
		await check_window(language)
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("HERO_SMOKE_OK levels, sources, nine skills, saves and the window")
	quit(0)

func check_levels() -> void:
	_check(Heroes.level({}) == 1 and Heroes.points({}) == 0, "a new hero starts at the first level")
	_check(Heroes.level({"xp": 59}) == 1 and Heroes.level({"xp": 60}) == 2 and Heroes.level({"xp": 180}) == 3, "levels follow the experience")
	_check(Heroes.level({"xp": 999999}) == Heroes.MAX_LEVEL and Heroes.progress({"xp": 999999}) == Vector2i.ZERO, "the last level is final")
	_check(Heroes.progress({"xp": 70}) == Vector2i(10, 120), "progress inside a level")
	var total := 0
	for skill: String in Heroes.SKILLS:
		total += int(Heroes.SKILLS[skill].ranks)
	_check(total > Heroes.MAX_LEVEL - 1, "nobody learns everything")
	var village := found()
	var sim: RefCounted = village.sim
	village.player.health = 20.0
	village.player.stamina = 5.0
	sim.grant_xp(village.id, 59)
	_check(village.player.health == 20.0, "experience alone does not heal")
	sim.grant_xp(village.id, 1)
	_check(village.player.health == 100.0 and village.player.stamina == 100.0, "a new level restores the hero")
	_check(sim.nearby_world_sounds(Sim.position(village.player)).any(func(event: Dictionary) -> bool: return event.cue == "level-up"), "a new level is heard")

func check_learning() -> void:
	var village := found()
	var sim: RefCounted = village.sim
	_check(act(sim, "learn_skill", ["might"]) == "skill_points", "a skill needs a point")
	_check(act(sim, "learn_skill", ["flight"]) == "denied" and act(sim, "learn_skill", [3]) == "denied", "unknown skills are refused")
	sim.grant_xp(village.id, Heroes.xp_for(5))
	_check(act(sim, "learn_skill", ["whirl"]) == "skill_locked", "an active skill needs its branch")
	_check(act(sim, "use_skill", ["whirl", Vector2.RIGHT]) == "skill_unknown", "an unlearned skill does not work")
	for _index in 3:
		_check(act(sim, "learn_skill", ["vigor"]) == "skill_gained", "learn a rank")
	_check(act(sim, "learn_skill", ["vigor"]) == "skill_learned", "ranks are limited")
	_check(village.player.max_health == 145.0 and village.player.health == 145.0, "a tough body has more health")
	_check(act(sim, "learn_skill", ["whirl"]) == "skill_gained" and Heroes.points(village.player) == 0, "the branch opens the active skill")
	sim.combat_until[village.id] = sim.clock + 60.0
	_check(act(sim, "forget_skills") == "in_combat", "no change of skills in a fight")
	sim.combat_until.clear()
	_check(act(sim, "forget_skills") == "skills_forgotten", "forget the skills")
	_check(Heroes.points(village.player) == 4 and village.player.health == 100.0 and village.player.max_health == 100.0, "the points return")
	_check(act(sim, "forget_skills") == "no_skills", "nothing to forget")

func check_sources() -> void:
	var village := found()
	var sim: RefCounted = village.sim
	var player: Dictionary = village.player
	var friend: String = sim.login(2, ALLY, "Мирон")
	var spot := Sim.position(player)
	move_to(sim.data.players[friend], spot + Vector2(0.0, 3.0))
	foe(sim, spot + Vector2(1.0, 0.0), "", 1.0)
	hold(player, "iron_sword")
	var result := act(sim, "attack", [Vector2.RIGHT, "foe"])
	if result == "bandit_kneels":
		result = act(sim, "attack", [Vector2.RIGHT, "foe"])
	_check(result == "bandit_defeated", "beat a barbarian, got " + result)
	_check(int(player.xp) == 15 and int(sim.data.players[friend].xp) == 8, "the slayer and a close friend gain experience")
	foe(sim, spot + Vector2(1.0, 0.0), "boss_ulf", 1.0)
	_check(act(sim, "attack", [Vector2.RIGHT, "foe"]) == "bandit_kneels", "a leader falls to his knees first")
	act(sim, "attack", [Vector2.RIGHT, "foe"])
	_check(int(player.xp) == 135, "a leader is worth more, xp %d" % int(player.xp))
	# A guard's victory teaches the hero nothing.
	foe(sim, spot + Vector2(1.0, 0.0), "", 1.0)
	var guard := {"owner": village.owner, "x": spot.x, "y": spot.y}
	_check(sim.attack_bandit(guard, "foe", Vector2.RIGHT, "iron_sword") == "bandit_defeated" and int(player.xp) == 135, "guards keep their victories")
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"state": "active", "owner": sim.settlement_owner(village.id), "wave": 3}, true)
	sim.raid.finish_raid(sim, raid, false)
	_check(int(player.xp) == 135, "a lost raid gives nothing")
	raid = Sim.Raids.Rules.schedule_next(raid, int(raid.due_minute))
	sim.data.first_raid = raid
	raid.state = "active"
	raid.owner = sim.settlement_owner(village.id)
	sim.raid.finish_raid(sim, raid, true)
	_check(int(player.xp) == 215, "a repelled raid rewards the village")
	var tree := resource(sim, spot, "wood")
	move_to(player, Vector2(tree.stand))
	hold(player, "axe")
	for _index in 8:
		player.stamina = 100.0
		if act(sim, "gather", [tree.cell]).begins_with("tree_felled:"):
			break
	_check(int(player.xp) == 220, "a felled tree teaches, xp %d" % int(player.xp))
	var solo := found()
	var site: String = solo.sim.place_building(solo.owner, "campfire", Vector2i(4, 4), {})
	var building: Dictionary = solo.sim.data.buildings[site]
	move_to(solo.player, Vector2(solo.sim.entrance_of(building)))
	_check(act(solo.sim, "work", [site]) == "working", "work on a site")
	for _index in 2000:
		if float(building.progress) >= 100.0:
			break
		solo.sim.worker_system.advance(0.1)
	_check(int(solo.player.xp) == 15, "a finished building teaches, xp %d" % int(solo.player.xp))

func check_passives() -> void:
	var plain := found()
	var skilled := found()
	var sim: RefCounted = skilled.sim
	skilled.player.xp = Heroes.xp_for(Heroes.MAX_LEVEL)
	skilled.player.skills = {"might": 3, "stride": 3, "breath": 3}
	_check(is_equal_approx(sim.strike_damage(skilled.player, 10.0), 13.0), "a heavy hand")
	_check(is_equal_approx(sim.strike_damage({"owner": skilled.owner}, 10.0), 10.0), "guards do not borrow the skill")
	var ways: Array[float] = []
	var left: Array[float] = []
	for village: Dictionary in [plain, skilled]:
		var start := open_field(village.sim, Sim.position(village.player))
		move_to(village.player, start)
		village.sim.input_for(1, Vector2.RIGHT, true, false)
		for _index in 6:
			village.sim.advance(0.05)
		ways.append(Sim.position(village.player).distance_to(start))
		left.append(100.0 - float(village.player.stamina))
	_check(absf(ways[1] / ways[0] - 1.18) < 0.01, "a light step, %.3f" % (ways[1] / ways[0]))
	_check(absf(left[1] / left[0] - 0.64) < 0.01, "a steady breath, %.3f" % (left[1] / left[0]))
	var totals: Array[int] = []
	for village: Dictionary in [plain, skilled]:
		village.player.skills = {} if village == plain else {"bounty": 3}
		var total := 0
		var tree := resource(village.sim, Sim.position(village.player), "stone")
		move_to(village.player, Vector2(tree.stand))
		for _index in 60:
			village.sim.data.deposits.clear()
			village.sim.data.drops.clear()
			var outcome := ""
			while not outcome.begins_with("rock_broken:"):
				village.player.stamina = 100.0
				outcome = village.sim.harvest_at(village.player, tree.cell, "stone", "pickaxe", true)
				if outcome.is_empty() or not outcome.begins_with("rock"):
					_check(false, "break a rock, got " + outcome)
					return
			total += int(outcome.get_slice(":", 2))
		totals.append(total)
	_check(absf(float(totals[1]) / totals[0] - 1.6) < 0.12, "a rich haul, %d against %d" % [totals[1], totals[0]])

func check_dash() -> void:
	var village := found()
	var sim: RefCounted = village.sim
	var player: Dictionary = village.player
	player.xp = 600
	player.skills = {"stride": 2, "dash": 1}
	var start := open_field(sim, Sim.position(player))
	move_to(player, start)
	_check(act(sim, "use_skill", ["dash", Vector2.ZERO]) == "denied" and player.stamina == 100.0, "a dash needs a direction")
	_check(act(sim, "use_skill", ["dash", Vector2(NAN, 0.0)]) == "denied", "a broken direction is refused")
	_check(act(sim, "use_skill", ["dash", Vector2.RIGHT]).is_empty() and player.stamina == 82.0, "a dash takes stamina")
	sim.advance(0.05)
	_check(sim.damage_player(village.id, 50.0) == "miss" and player.health == 100.0, "nothing hurts during a dash")
	for _index in 10:
		sim.advance(0.05)
	var way := Sim.position(player).distance_to(start)
	_check(way > 2.8 and way < 4.0, "a dash covers a few steps, %.2f" % way)
	_check(sim.damage_player(village.id, 5.0) == "hit", "the shelter ends with the dash")
	_check(act(sim, "use_skill", ["dash", Vector2.RIGHT]) == "skill_resting", "a dash needs rest")
	sim.clock += 5.0
	# A wall stops the dash.
	move_to(player, start)
	for y in range(-2, 3):
		sim.place_building(village.owner, "wood_fence", Vector2i(start.round()) + Vector2i(2, y), {})
	for id: String in sim.by_owner[village.owner]:
		sim.data.buildings[id].progress = 100.0
	_check(act(sim, "use_skill", ["dash", Vector2.RIGHT]).is_empty(), "dash again")
	for _index in 10:
		sim.advance(0.05)
	_check(float(player.x) < start.x + 2.0, "walls stop a dash")
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(village.id)
	_check(frame.players[village.id].skill.id == "dash" and float(frame.skill_ready.dash) > sim.clock, "the snapshot tells about the dash")

func check_whirl() -> void:
	var village := found()
	var sim: RefCounted = village.sim
	var player: Dictionary = village.player
	player.xp = 600
	player.skills = {"might": 2, "whirl": 1}
	var start := open_field(sim, Sim.position(player))
	move_to(player, start)
	_check(act(sim, "use_skill", ["whirl", Vector2.RIGHT]) == "whirl_weapon", "a whirlwind needs a weapon")
	hold(player, "iron_sword")
	for index in 3:
		foe(sim, start + Vector2.from_angle(TAU * index / 3.0) * 1.6, "", 200.0, "foe%d" % index)
	foe(sim, start + Vector2(4.0, 0.0), "", 200.0, "far")
	_check(act(sim, "use_skill", ["whirl", Vector2.RIGHT]).is_empty(), "spin")
	for index in 3:
		var wounded: Dictionary = sim.data.bandits["foe%d" % index]
		_check(is_equal_approx(200.0 - float(wounded.health), Sim.Items.melee_damage("iron_sword") * 1.2 * 1.5), "every foe nearby is hit")
	_check(float(sim.data.bandits.far.health) == 200.0, "distant foes are safe")
	_check(sim.command(1, "attack", [Vector2.RIGHT, "foe0"]) == "", "no second blow in the same moment")

func check_rally() -> void:
	var village := found()
	var sim: RefCounted = village.sim
	var player: Dictionary = village.player
	player.xp = 600
	player.skills = {"bounty": 2, "rally": 1}
	player.health = 80.0
	var spot := Sim.position(player)
	sim.data.npcs.guard = {"owner": village.owner, "x": spot.x + 2.0, "y": spot.y, "health": 40.0, "role": "guard", "state": "idle", "bag": Pack.new_bag()}
	sim.data.npcs.stranger = {"owner": "other", "x": spot.x + 2.0, "y": spot.y, "health": 40.0, "role": "guard", "state": "idle", "bag": Pack.new_bag()}
	_check(act(sim, "use_skill", ["rally", Vector2.ZERO]).is_empty(), "call")
	_check(player.health == 100.0 and sim.data.npcs.guard.health == 75.0 and sim.data.npcs.stranger.health == 40.0, "the cry heals friends only")

func check_saves() -> void:
	var village := found()
	var sim: RefCounted = village.sim
	village.player.xp = 400
	village.player.skills = {"vigor": 2, "might": 1}
	village.player.max_health = 130.0
	village.player.health = 125.0
	_check(sim.save() == OK, "save the hero")
	var again := Sim.new()
	_check(again.open(0, village.path).is_empty(), "reload the hero")
	var loaded: Dictionary = again.data.players[village.id]
	_check(Heroes.level(loaded) == 4 and Heroes.rank(loaded, "vigor") == 2 and loaded.health == 125.0, "level, skills and health survive a reload")
	# A world from an older build has neither skills nor a health limit.
	loaded.erase("skills")
	loaded.erase("max_health")
	loaded.health = 100.0
	_check(again.save() == OK and sim.open(0, village.path).is_empty(), "open an older world")
	loaded = sim.data.players[village.id]
	_check(loaded.skills.is_empty() and loaded.max_health == 100.0 and Heroes.points(loaded) == 3, "an old hero keeps experience and gets the points")
	loaded.skills = {"might": 90, "vigor": "x", "ghost": 1, "whirl": 1, "stride": 3}
	Heroes.restore(loaded)
	_check(loaded.skills.is_empty(), "more ranks than levels are not accepted")

func check_window(language: String) -> void:
	for extent: Vector2 in [Vector2(1440, 900), Vector2(1280, 720), Vector2(1152, 720)]:
		var stage := Control.new()
		root.add_child(stage)
		stage.size = extent
		var hud := Hud.new()
		stage.add_child(hud)
		hud.setup(language)
		var keys := {"hero": "H", "skill_dash": "Space", "skill_whirl": "F", "skill_rally": "G"}
		hud.set_bindings(keys)
		var hero := {"name": "Алёна", "xp": 700, "skills": {"vigor": 2, "whirl": 1}, "max_health": 130.0, "health": 120.0, "stamina": 100.0}
		var frame := {"players": {"me": hero}, "game_time": 10.0, "skill_ready": {"whirl": 15.0}}
		hud.refresh(frame, "me")
		_check(hud.health_bar.max_value == 130.0 and hud.health_bar.value == 120.0 and hud.xp_bar.modulate.a == 0.0, "the bar knows the health limit")
		_check(hud.skill_bar.slots.whirl.visible and not hud.skill_bar.slots.dash.visible and hud.skill_bar.slots.whirl.left == 5.0, "learned skills show their rest")
		hero.xp = 715
		hud.refresh(frame, "me")
		_check(hud.xp_bar.modulate.a == 1.0, "the experience bar appears with a gain")
		var window := HeroUI.new()
		hud.add_child(window)
		window.setup(language)
		window.set_bindings(keys)
		window.refresh(hero)
		window.show()
		var asked: Array[String] = []
		window.learned.connect(func(skill: String) -> void: asked.append(skill))
		window.cards.might.button.pressed.emit()
		_check(asked == ["might"] and not window.cards.might.button.disabled, "learn from the window")
		_check(window.cards.dash.button.disabled and window.cards.whirl.button.disabled, "locked and finished skills cannot be learned")
		await process_frame
		await process_frame
		var plate: Control = window.get_child(1).get_child(0)
		_check(Rect2(Vector2.ZERO, extent).encloses(plate.get_global_rect()), "%s window fits %s, takes %s" % [language, extent, plate.get_global_rect()])
		var vitals: Rect2 = hud.vitals.get_global_rect()
		_check(Rect2(Vector2.ZERO, extent).encloses(vitals) and not vitals.intersects(hud.skill_bar.get_global_rect()), "vitals %s and skill bar do not overlap" % vitals)
		stage.queue_free()
		await process_frame

func found() -> Dictionary:
	var path := "user://hero-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	var sim := Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a world")
	var id: String = sim.login(1, KEY, "Алёна")
	var owner: String = sim.settlement_owner(id)
	var altar: String = sim.place_building(sim.settlement_owner(owner), "settlement_center", Vector2i.ZERO, {})
	sim.data.buildings[altar].progress = 100.0
	sim.building_finished(sim.data.buildings[altar])
	var player: Dictionary = sim.data.players[id]
	move_to(player, Vector2(sim.entrance_of(sim.data.buildings[altar])))
	return {"sim": sim, "id": id, "owner": owner, "player": player, "path": path}

func foe(sim: RefCounted, at: Vector2, variant: String, health: float, id := "foe") -> void:
	sim.data.first_raid.state = "active"
	sim.data.bandits[id] = RaidRules.warrior(2, 0)
	sim.data.bandits[id].merge({"variant": variant, "raid_id": sim.data.first_raid.id, "x": at.x, "y": at.y, "state": "advance", "health": health, "max_health": 200.0}, true)
	# One more warrior keeps the raid going.
	if not sim.data.bandits.has("last"):
		sim.data.bandits.last = sim.data.bandits[id].duplicate()
		sim.data.bandits.last.merge({"x": 60.0, "y": 60.0, "health": 200.0}, true)

func hold(player: Dictionary, item: String) -> void:
	player.bag[0] = {"item": item, "qty": 1}
	player.equipped = 0

## A place with free ground five cells to the right and around it.
func open_field(sim: RefCounted, near: Vector2) -> Vector2:
	var origin := Vector2i(near.round())
	for radius in range(3, 30):
		for turn in 32:
			var cell := origin + Vector2i((Vector2.from_angle(TAU * turn / 32.0) * radius).round())
			var free := true
			for x in range(-2, 6):
				for y in range(-2, 3):
					free = free and sim.can_move(Vector2(cell + Vector2i(x, y)))
			if free:
				return Vector2(cell)
	_check(false, "find open ground")
	return near

func resource(sim: RefCounted, near: Vector2, kind: String) -> Dictionary:
	var origin := Vector2i(near.round())
	for radius in range(2, 50):
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				var cell := origin + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != radius or sim.world.resource_at(cell) != kind or sim.footprint.has(cell):
					continue
				for side: Vector2i in Sim.World.DIRECTIONS:
					if sim.can_move(Vector2(cell + side)):
						return {"cell": cell, "stand": cell + side}
	_check(false, "find " + kind)
	return {"cell": origin, "stand": origin}

func act(sim: RefCounted, action: String, args := []) -> String:
	sim.clock += 1.0
	return sim.command(1, action, args)

func move_to(actor: Dictionary, point: Vector2) -> void:
	actor.x = point.x
	actor.y = point.y
