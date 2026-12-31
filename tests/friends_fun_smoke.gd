extends "res://tests/checks.gd"
## Friends throw each other up onto walls, carry the wounded and push raiders into trenches and traps: the rules on the server.
## godot --headless --path . -s tests/friends_fun_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Foes = preload("res://tests/foe_fixture.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const Teamwork = preload("res://scripts/teamwork.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Rescuers = preload("res://scripts/resident_rescuers.gd")
const Wounded = preload("res://scripts/wounded_guards.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const STEP := 0.05

var sim: RefCounted
var hero := ""
var friend := ""
var owner := ""
var middle := Vector2i.ZERO
var _paths: Array[String] = []

func _run() -> void:
	_check_boost()
	_check_boost_refusals()
	_check_carry()
	_check_carry_ends()
	_check_carry_guard()
	_check_push()
	_check_push_places()
	for path in _paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	_finish()

func _check_boost() -> void:
	_open()
	var wall := _wall(middle)
	var player: Dictionary = sim.data.players[friend]
	_place(friend, Vector2(middle) + Vector2(1.0, 0.2))
	_place(hero, Vector2(middle) + Vector2(2.0, 0.2))
	_check(sim.command(1, "boost", [friend]) == "boosted" and player.has("fort_climb") and float(sim.data.players[hero].stamina) < 90.0, "a friend flies up")
	_check(sim.command(2, "attack", [Vector2.RIGHT]) == "fort_ladder_busy" and not sim.active_block(friend), "the one in the air cannot fight")
	sim.refresh_spatial()
	var seen: Dictionary = sim.snapshot(hero).players
	_check(seen[friend].fort_climb.has("toss") and seen[hero].arms.act == Teamwork.BOOST, "both see the throw")
	_run_for(0.35)
	_check(player.has("fort_climb") and Sim.position(player).x < middle.x + 1.0 and Sim.position(player).x > middle.x + 0.3, "half of the way after half of the time")
	_run_for(0.4)
	_check(player.get("fort_stand") == wall and float(player.fort_height) == sim.Fortifications.WALK_HEIGHT and not player.has("fort_climb"), "the friend stands on a wall without a ladder")
	_check(Sim.position(player).distance_to(Vector2(middle)) < 0.6, "on the walk")
	_check(sim.command(2, "jump_down", [Vector2.LEFT]) == "jumped_down", "and jumps off it")
	_run_for(0.75)
	_check(not player.has("fort_stand") and not player.has("fort_climb") and Sim.position(player) == Vector2(middle + Vector2i.LEFT) \
		and float(player.health) == float(sim.Heroes.max_health(player)), "on the other side and unhurt: %s" % Sim.position(player))
	_place(friend, Vector2(middle) + Vector2(1.0, 0.0))
	_run_for(0.6)
	sim.command(1, "boost", [friend])
	_run_for(0.3)
	_check(sim.save() == OK, "save in the middle of the flight")
	var copy: String = _paths[-1] + ".copy"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(_paths[-1]), ProjectSettings.globalize_path(copy))
	_paths.append(copy)
	var again := Sim.new()
	_check(again.open(1848, copy).is_empty() and again.login(1, "b".repeat(48), "Friend") == friend, "load the world")
	for _index in 20:
		again.advance(STEP)
	_check(again.data.players[friend].get("fort_stand") == wall, "the flight ends after loading")
	sim.command(1, "boost", [friend])
	sim.ruins._destroy_building(wall, sim.data.buildings[wall])
	_check(not player.has("fort_climb") and sim.can_move(Sim.position(player)), "a wall that breaks lets the friend down")

func _check_boost_refusals() -> void:
	_open()
	_wall(middle)
	_place(friend, Vector2(middle) + Vector2(3.0, 0.0))
	_place(hero, Vector2(middle) + Vector2(4.0, 0.0))
	_check(sim.command(1, "boost", [friend]) == "boost_no_wall", "no wall")
	_run_for(0.6)
	_place(friend, Vector2(middle) + Vector2(1.0, 0.0))
	_check(sim.command(1, "boost", [friend]) == "boost_far", "too far away")
	_run_for(0.6)
	_check(sim.command(1, "boost", [hero]) == "boost_nobody" and not sim.data.players[hero].has("fort_climb"), "nobody lifts himself")
	_run_for(0.6)
	_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
	_check(sim.command(1, "boost", [friend]) == "boost_far", "not through the wall")
	_run_for(0.6)
	_place(hero, Vector2(middle) + Vector2(2.0, 0.0))
	sim.data.players[hero].stamina = 1.0
	_check(sim.command(1, "boost", [friend]) == "tired", "it takes strength")
	_check(sim.command(1, "jump_down", [Vector2.RIGHT]) == "denied", "nobody jumps down from the ground")
	sim.data.players[hero].stamina = 100.0
	_run_for(0.6)
	sim.damage_player(friend, 500.0)
	_check(sim.command(1, "boost", [friend]) == "boost_busy", "the wounded are not thrown")

func _check_carry() -> void:
	_open()
	var hurt: Dictionary = sim.data.players[friend]
	var bearer: Dictionary = sim.data.players[hero]
	_place(friend, Vector2(middle))
	_place(hero, Vector2(middle) + Vector2(1.0, 0.0))
	_check(sim.command(1, "carry", [friend]) == "lift_late", "a healthy friend walks")
	sim.damage_player(friend, 500.0)
	_run_for(0.5)
	_check(sim.command(1, "carry", [friend]) == "carrying", "take the wounded up")
	_check(Sim.position(hurt) == Sim.position(bearer), "on the shoulders")
	var left: float = sim.fallen.public(friend).left
	var before := Sim.position(bearer)
	_run_for(3.0, {1: Vector2.RIGHT, 2: Vector2.LEFT})
	var walked := before.distance_to(Sim.position(bearer))
	_check(walked > 5.0 and walked < 3.0 * Drifts.WALK_SPEED * 0.8, "slower than alone: %.2f" % walked)
	_check(Sim.position(hurt) == Sim.position(bearer), "the wounded go along and do not crawl away")
	_check(absf(left - float(sim.fallen.public(friend).left) - 1.0) < 0.15, "and bleed three times slower: %.2f" % (left - float(sim.fallen.public(friend).left)))
	_check(not sim.intents[hero].running and not sim.active_block(hero) and not sim.is_crouching(hero), "no running, no shield")
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(friend)
	_check(frame.players[hero].carrying == friend and frame.players[friend].carried_by == hero and frame.fallen[friend].carried, "everybody sees it")
	# The guest's own hero must not run ahead of the host.
	var ahead := Prediction.new()
	ahead.setup(sim.world)
	frame = sim.snapshot(hero)
	ahead.observe(frame, frame.players[hero])
	ahead.sent(1, Vector2.RIGHT, true, false, false)
	for _index in 10:
		ahead.advance(STEP)
		sim.input_for(1, Vector2.RIGHT, true, false, 1)
		sim.advance(STEP)
	_check(ahead.position.distance_to(Sim.position(bearer)) < 0.05, "the guest predicts the same way: %.3f" % ahead.position.distance_to(Sim.position(bearer)))
	_run_for(0.5)
	_check(sim.command(1, "carry", [friend]) == "carry_down" and not hurt.has("fort_climb") and sim.fallen.has(friend), "lay them down")
	_check(sim.command(1, "lift", [friend]) == "lifting", "and help them up")
	_run_for(Fallen.LIFT_SECONDS + 0.2)
	_check(not sim.fallen.has(friend) and float(hurt.health) > 0.0, "the friend lives")

func _check_carry_ends() -> void:
	_open()
	var hurt: Dictionary = sim.data.players[friend]
	_place(friend, Vector2(middle))
	_place(hero, Vector2(middle) + Vector2(1.0, 0.0))
	sim.damage_player(friend, 500.0)
	var third: String = sim.login(3, "c".repeat(48), "Third")
	_place(third, Vector2(middle) + Vector2(-1.0, 0.0))
	sim.command(1, "carry", [friend])
	_place(third, Sim.position(hurt) + Vector2(-1.0, 0.0))
	_check(sim.command(3, "carry", [friend]) == "carry_taken" and sim.command(3, "lift", [friend]) == "carry_taken", "nobody tears the wounded away")
	sim.command(1, "attack", [Vector2.RIGHT])
	_check(sim.teamwork.load_of(hero).is_empty() and sim.fallen.has(friend), "a blow takes both hands")
	_run_for(0.5)
	sim.command(1, "carry", [friend])
	sim.strike_player(hero, 1.0, Vector2(3.0, 0.0))
	_run_for(0.1)
	_check(sim.teamwork.load_of(hero).is_empty(), "a heavy blow knocks the wounded off")
	_run_for(1.5)
	_place(hero, Sim.position(hurt) + Vector2(0.5, 0.0))
	_check(sim.command(1, "carry", [friend]) == "carrying", "take them again")
	sim.damage_player(hero, 5000.0)
	_run_for(0.1)
	_check(sim.teamwork.carrier_of(friend).is_empty() and sim.fallen.has(friend), "a carrier who falls lets go")
	_place(third, Sim.position(hurt) + Vector2(0.5, 0.0))
	_check(sim.command(3, "carry", [friend]) == "carrying", "a third one helps")
	sim.logout(3)
	_check(sim.teamwork.carrier_of(friend).is_empty() and sim.fallen.has(friend), "a carrier who leaves the game lets go")
	_run_for(0.1)
	_check(int(hurt.respawns) == 1, "and with nobody left the hero dies as before")
	# The water stops whoever carries.
	_open()
	hurt = sim.data.players[friend]
	_dig([middle + Vector2i(2, 0), middle + Vector2i(2, 1), middle + Vector2i(2, -1)])
	_place(friend, Vector2(middle))
	_place(hero, Vector2(middle))
	sim.damage_player(friend, 500.0)
	sim.command(1, "carry", [friend])
	_run_for(2.0, {1: Vector2.RIGHT})
	_check(Sim.position(sim.data.players[hero]).x < middle.x + 1.51 and sim.fallen.has(friend), "nobody swims with the wounded")
	_run_for(19.0)
	_check(sim.fallen.has(friend) and sim.teamwork.load_of(hero) == friend, "carried, they live longer than twenty seconds")
	_run_for(45.0)
	_check(not sim.fallen.has(friend) and int(hurt.respawns) == 1 and sim.teamwork.load_of(hero).is_empty(), "but not forever")

func _check_carry_guard() -> void:
	_open()
	var guard: String = sim.fighter_ids(owner)[0]
	var npc: Dictionary = sim.data.npcs[guard]
	sim.data.first_raid.state = "active"
	npc.x = float(middle.x)
	npc.y = float(middle.y)
	sim.raid.damage_guard(sim, npc, 5000.0)
	_place(hero, Vector2(middle) + Vector2(1.0, 0.0))
	_check(sim.command(1, "carry", [guard]) == "carrying", "carry a wounded defender")
	var recover := float(npc.raid_recover_at)
	# Only the carrying itself is checked here, not the raid around it.
	for _index in 60:
		sim.clock += STEP
		sim.data.players[hero].x += 0.05
		sim.teamwork.advance(sim, STEP)
	_check(absf(float(npc.raid_recover_at) - recover - 2.0) < 0.05 and Sim.position(npc) == Sim.position(sim.data.players[hero]), "the defender goes along and waits longer")
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(friend)
	_check(frame.npcs[guard].carried_by == hero and frame.fallen[guard].carried, "everybody sees it")
	_check(sim.save() == OK and not npc.has("carried_by"), "nothing of it goes into the save")
	_check(sim.command(1, "lift", [guard]) == "guard_lifted" and sim.teamwork.load_of(hero).is_empty(), "the other key lays them down and helps them up at once")
	sim.raid.damage_guard(sim, npc, 5000.0)
	var soul := {"owner": npc.owner, "temper": "kind", "x": npc.x, "y": npc.y}
	var rescuers := Rescuers.new()
	_check(rescuers._find(sim, "soul", soul).get("id", "") == guard, "a kind resident comes to a defender on the ground")
	sim.command(1, "carry", [guard])
	_check(rescuers._find(sim, "soul", soul).is_empty(), "but does not run after one whom a hero carries")
	sim.clock += 0.5
	sim.command(1, "carry", [guard])
	Wounded.raid_over(sim)
	sim.data.first_raid.state = "completed"
	_run_for(Wounded.HELP_SECONDS + 1.5)
	_check(sim.teamwork.carrier_of(guard).is_empty() and not npc.has("raid_recover_at"), "a defender on their feet walks alone")

func _check_push() -> void:
	_open()
	var foe := _foe(Vector2(middle))
	var bandit: Dictionary = sim.data.bandits[foe]
	_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
	_check(sim.command(1, "push", [Vector2.LEFT, ""]) == "push_nobody", "nobody behind the back")
	_run_for(0.4)
	bandit.merge({"x": float(middle.x), "y": float(middle.y)}, true)
	var answer: String = sim.command(1, "push", [Vector2.RIGHT, foe])
	_check(answer == "pushed" and sim.is_pinned(foe), "push a raider: " + answer)
	_check(float(bandit.health) > 90.0 and float(bandit.health) < 100.0 and float(sim.data.players[hero].stamina) < 85.0, "it hurts little and takes strength")
	_run_for(0.45)
	_check(absf(float(bandit.x) - middle.x - Teamwork.PUSH_DISTANCE) < 0.11 and absf(float(bandit.y) - middle.y) < 0.01, "he flies back: %.2f" % (float(bandit.x) - middle.x))
	_check(sim.snow_stage(foe) == Drifts.FALL, "and falls on dry land")
	sim.refresh_spatial()
	_check(sim.snapshot(friend).bandits[foe].snow == Drifts.FALL and sim.snapshot(friend).players[hero].arms.act == Teamwork.PUSH, "everybody sees it")
	_check(sim.command(1, "push", [Vector2.RIGHT, foe]) == "push_rest", "the arms rest")
	_run_for(3.0)
	_check(not sim.is_prone(foe) and not sim.snowbound.has(foe), "he gets up again")
	for heavy: String in ["shieldman", sim.Raids.Bosses.ORDER[0], "elshibek", "ram"]:
		var other := _foe(Vector2(middle))
		sim.data.bandits[other].variant = heavy
		sim.data.bandits[other].health = 100.0
		sim.data.players[hero].stamina = 100.0
		_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
		sim.teamwork._arms.clear()
		sim.intents[hero].erase("push")
		answer = sim.command(1, "push", [Vector2.RIGHT, other])
		if heavy == "shieldman":
			_check(answer == "pushed", "a shield does not help against a push: " + answer)
			sim.teamwork._advance_thrown(sim)
			sim.clock += 0.5
			sim.teamwork._advance_thrown(sim)
			_check(absf(float(sim.data.bandits[other].x) - middle.x - Teamwork.HEAVY_DISTANCE) < 0.11 and sim.snow_stage(other).is_empty(), "a heavy one staggers and stands")
		else:
			_check(answer == "push_heavy", "%s does not budge: %s" % [heavy, answer])

func _check_push_places() -> void:
	_open()
	_dig([middle + Vector2i(1, 0), middle + Vector2i(1, 1), middle + Vector2i(1, -1)])
	var foe := _foe(Vector2(middle))
	var bandit: Dictionary = sim.data.bandits[foe]
	_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
	_check(sim.command(1, "push", [Vector2.RIGHT, foe]) == "pushed", "push towards the trench")
	_run_for(0.5)
	_check(sim.sunk.has(foe) and sim.in_water(Sim.position(bandit)), "the raider lies in the trench")
	_check(float(bandit.health) < 100.0 - Teamwork.SPLASH_DAMAGE - Teamwork.PUSH_DAMAGE, "the fall hurts: %.1f" % bandit.health)
	_open()
	_dig([middle + Vector2i(1, 0)])
	foe = _foe(Vector2(middle), 10.0)
	_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
	var before := int(sim.data.players[hero].xp)
	sim.command(1, "push", [Vector2.RIGHT, foe])
	_run_for(0.5)
	_check(not sim.data.bandits.has(foe) and int(sim.data.players[hero].xp) > before, "a weak one drowns, and the hero learns from it: %s, %d after %d" % [sim.data.bandits.get(foe), sim.data.players[hero].xp, before])
	# A trap on the way catches him.
	_open()
	var pit: String = sim.place_building(owner, "spike_pit", middle + Vector2i(1, 0), {})
	sim.data.buildings[pit].progress = 100.0
	sim.building_finished(sim.data.buildings[pit])
	foe = _foe(Vector2(middle))
	bandit = sim.data.bandits[foe]
	_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
	_check(sim.command(1, "push", [Vector2.RIGHT, foe]) == "pushed", "push towards a pit")
	_run_for(0.5)
	_check(sim.data.buildings[pit].has("sprung") and bandit.has("held_until") and Sim.position(bandit) == Vector2(middle + Vector2i(1, 0)), "the pit holds him")
	_check(not sim.teamwork.is_thrown(foe), "and the flight is over")
	# A wall stops him.
	_open()
	_wall(middle + Vector2i(1, 0))
	foe = _foe(Vector2(middle))
	bandit = sim.data.bandits[foe]
	_place(hero, Vector2(middle) + Vector2(-1.0, 0.0))
	_check(sim.command(1, "push", [Vector2.RIGHT, foe]) == "pushed", "push against a wall")
	_run_for(0.5)
	_check(float(bandit.x) < middle.x + 0.51 and sim.can_move(Sim.position(bandit)), "nobody flies through a wall: %.2f" % (float(bandit.x) - middle.x))

func _open() -> void:
	sim = Sim.new()
	var path := "user://friends-fun-%d-%d.json" % [Time.get_ticks_usec(), _paths.size()]
	_paths.append(path)
	_check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, "a".repeat(48), "Hero")
	Worlds.settle(sim, hero, 5, "oakwood")
	friend = sim.login(2, "b".repeat(48), "Friend")
	owner = sim.settlement_owner(hero)
	sim.data.first_raid.fixed_days = true
	sim.data.first_raid.due_at = sim.calendar_time() + 100000.0
	if middle == Vector2i.ZERO:
		# The same seed gives the same land every time.
		middle = _open_ground()
	Worlds.clear_glade(sim, middle)
	_place(friend, Vector2(middle) + Vector2(0.0, 4.0))
	sim.advance(STEP)

func _open_ground() -> Vector2i:
	var village := Vector2i(Sim.position(sim.data.settlements[owner]).round())
	for reach in range(18, 40, 2):
		for turn in 24:
			var place := village + Vector2i((Vector2.from_angle(TAU * turn / 24.0) * reach).round())
			var free := true
			for y in range(-5, 6):
				for x in range(-5, 13):
					var cell := place + Vector2i(x, y)
					free = free and sim.can_move(Vector2(cell)) and not sim.world.is_water(cell) and not sim.footprint.has(cell)
			if free:
				return place
	_check(false, "open ground")
	return village

func _wall(cell: Vector2i) -> String:
	var id: String = sim.place_building(owner, "wood_fence", cell, {}, 0, hero)
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func _dig(cells: Array[Vector2i]) -> void:
	sim.world.set_trenches(cells)
	sim.land_changed()

func _foe(place: Vector2, health := 100.0) -> String:
	var id := Foes.post(sim, place, health)
	sim.data.bandits[id].merge({"variant": "", "state": "guard"}, true)
	return id

func _place(id: String, place: Vector2) -> void:
	sim.data.players[id].merge({"x": place.x, "y": place.y}, true)

func _run_for(seconds: float, walks := {}) -> void:
	for _index in roundi(seconds / STEP):
		for peer: int in walks:
			sim.input_for(peer, walks[peer], false, false)
		sim.advance(STEP)
