extends SceneTree
## A hero without health waits for a friend: the rules on the server, without a window.
## godot --headless --path . -s tests/fallen_friend_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const STEP := 0.05

var _passed := true
var _paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_lift()
	_check_interruptions()
	_check_time_runs_out()
	_check_alone()
	_check_leaving()
	_check_enemies()
	for path in _paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("FALLEN_FRIEND_OK" if _passed else "FALLEN_FRIEND_FAILED")
	quit(0 if _passed else 1)

func _check_lift() -> void:
	var team := _team(2)
	var sim: RefCounted = team.sim
	var hurt: Dictionary = sim.data.players[team.ids[0]]
	var id: String = team.ids[0]
	var friend: String = team.ids[1]
	hurt.bag[0] = {"item": "axe", "qty": 1, "durability": 10}
	_check(sim.damage_player(id, 500.0) == "fallen" and hurt.health == 0.0 and int(hurt.respawns) == 0, "a hero with a friend nearby falls")
	_check(sim.damage_player(id, 500.0) == "miss" and not sim._apply_player_damage(id, hurt, 50.0) and sim.fallen.has(id), "nothing finishes off a fallen hero")
	_check(sim.command(1, "attack", [Vector2.RIGHT]) == "fallen" and sim.command(1, "slot_drop", [0, 1]) == "fallen", "a fallen hero cannot act")
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(friend)
	_check(frame.fallen.has(id) and frame.fallen[id].left == Fallen.BLEED_SECONDS and frame.players[id].has("fallen")
		and frame.players[id].snow == "fall", "the friend sees who fell and how long is left")
	_run_for(sim, 2.0)
	var before := Sim.position(hurt)
	_run_for(sim, 1.0, {1: Vector2.RIGHT})
	var crawled := before.distance_to(Sim.position(hurt))
	_check(crawled > 0.2 and crawled < 0.8, "a fallen hero crawls: %.2f" % crawled)
	_place(sim, friend, Sim.position(hurt) + Vector2(1.0, 0.0))
	sim.grant_xp(id, 5000)
	_check(hurt.health == 0.0, "a new level does not raise a fallen hero")
	_check(sim.command(2, "lift", [id]) == "lifting", "the friend starts to help")
	var left: float = sim.fallen.public(id).left
	before = Sim.position(hurt)
	_run_for(sim, 1.5, {1: Vector2.LEFT})
	_check(absf(float(sim.fallen.public(id).left) - left) < 0.11 and sim.fallen.public(id).helped, "the time stands still while a friend helps")
	_check(before.distance_to(Sim.position(hurt)) < 0.05, "a hero who is being helped lies still")
	sim.refresh_spatial()
	_check(sim.snapshot(id).players[friend].lifting == id, "everyone sees who helps")
	_run_for(sim, 1.7)
	_check(not sim.fallen.has(id) and hurt.health == roundf(sim.Heroes.max_health(hurt) * Fallen.HEALTH_SHARE) and int(hurt.respawns) == 0
		and hurt.bag[0].item == "axe", "the hero gets up with a part of the health and all things")
	_check(sim.damage_player(id, 5.0) == "miss", "nobody hits a hero who is getting up")
	_run_for(sim, 4.0)
	_check(sim.damage_player(id, 5.0) == "hit" and not sim.is_prone(id), "then the fight goes on")

func _check_interruptions() -> void:
	var team := _team(2)
	var sim: RefCounted = team.sim
	var id: String = team.ids[0]
	var friend: String = team.ids[1]
	sim.damage_player(id, 500.0)
	_place(sim, friend, Sim.position(sim.data.players[id]) + Vector2(5.0, 0.0))
	_check(sim.command(2, "lift", [id]) == "lift_far", "help needs to be close")
	_place(sim, friend, Sim.position(sim.data.players[id]) + Vector2(1.0, 0.0))
	_run_for(sim, 0.3)
	sim.command(2, "lift", [id])
	_run_for(sim, 2.0)
	_run_for(sim, 0.2, {2: Vector2.RIGHT})
	_check(sim.fallen.helped_by(friend).is_empty() and sim.fallen.public(id).lifted == 0.0, "a friend who walks away starts anew")
	_run_for(sim, 0.6)
	_place(sim, friend, Sim.position(sim.data.players[id]) + Vector2(1.0, 0.0))
	_check(sim.command(2, "lift", [id]) == "lifting", "help starts again")
	sim.command(2, "attack", [Vector2.RIGHT])
	_check(sim.fallen.helped_by(friend).is_empty(), "a blow stops the help")
	_run_for(sim, 0.6)
	sim.command(2, "lift", [id])
	_run_for(sim, 0.5)
	var answer: String = sim.command(2, "lift", [id])
	_check(answer == "lift_stopped", "the same key lets go: " + answer)
	_run_for(sim, 0.5)
	sim.command(2, "lift", [id])
	sim.damage_player(friend, 500.0)
	_check(not sim.fallen.has(friend) and int(sim.data.players[friend].respawns) == 1 and sim.fallen.has(id) and not sim.fallen.is_helped(id),
		"the last hero on their feet dies at once, and the fallen one waits for them to return")
	var three := _team(3)
	sim = three.sim
	id = three.ids[0]
	sim.damage_player(id, 500.0)
	for index in [1, 2]:
		_place(sim, three.ids[index], Sim.position(sim.data.players[id]) + Vector2(1.0 if index == 1 else -1.0, 0.0))
		sim.command(index + 1, "lift", [id])
	_run_for(sim, 1.7)
	_check(not sim.fallen.has(id), "two friends help twice as fast")

func _check_time_runs_out() -> void:
	var team := _team(2)
	var sim: RefCounted = team.sim
	var id: String = team.ids[0]
	var hurt: Dictionary = sim.data.players[id]
	hurt.bag[0] = {"item": "axe", "qty": 1, "durability": 10}
	sim.damage_player(id, 500.0)
	_run_for(sim, Fallen.BLEED_SECONDS - 1.0)
	_check(sim.fallen.has(id), "the hero still waits after nineteen seconds")
	_run_for(sim, 1.2)
	_check(not sim.fallen.has(id) and int(hurt.respawns) == 1 and hurt.health > 0.0 and sim.data.death_packs.size() == 1, "then the hero dies and leaves the backpack")
	_run_for(sim, 6.0)
	sim.damage_player(id, 500.0)
	_check(sim.fallen.has(id) and sim.command(1, "give_up", []) == "" and int(hurt.respawns) == 2, "a hero may give up")
	_check(sim.command(1, "give_up", []) != "" or int(hurt.respawns) == 2, "a standing hero cannot give up")

func _check_alone() -> void:
	var team := _team(1)
	var sim: RefCounted = team.sim
	_check(sim.damage_player(team.ids[0], 500.0) == "defeated" and int(sim.data.players[team.ids[0]].respawns) == 1, "a hero who plays alone dies as before")
	team = _team(2)
	sim = team.sim
	sim.data.players[team.ids[1]].x += Fallen.HELP_RANGE + 5.0
	_check(sim.damage_player(team.ids[0], 500.0) == "defeated", "a friend who is too far away does not count")

func _check_leaving() -> void:
	var team := _team(2)
	var sim: RefCounted = team.sim
	var id: String = team.ids[0]
	sim.damage_player(id, 500.0)
	sim.logout(1)
	_check(not sim.fallen.has(id) and sim.data.players[id].health > 0.0 and int(sim.data.players[id].respawns) == 1, "leaving the game is no way out")
	team = _team(2)
	sim = team.sim
	id = team.ids[0]
	sim.damage_player(id, 500.0)
	sim.logout(2)
	_run_for(sim, 0.1)
	_check(int(sim.data.players[id].respawns) == 1, "without friends in the game the wait ends")
	team = _team(2)
	sim = team.sim
	id = team.ids[0]
	sim.damage_player(id, 500.0)
	_check(sim.save() == OK, "save while a hero lies")
	var again := Sim.new()
	_check(again.open(1848, team.path).is_empty(), "load the world")
	_check(again.login(1, _key(0), "Hero") == id and again.data.players[id].health > 0.0 and int(again.data.players[id].respawns) == 1, "the hero comes back alive")

func _check_enemies() -> void:
	var team := _team(2)
	var sim: RefCounted = team.sim
	var id: String = team.ids[0]
	var place := Sim.position(sim.data.players[id])
	_place(sim, team.ids[1], place + Vector2(3.0, 0.0))
	_check(sim.raid.combat_targets(sim, place, place)[0].id == id, "an enemy goes for the nearest hero")
	sim.damage_player(id, 500.0)
	var targets: Array = sim.raid.combat_targets(sim, place, place)
	_check(targets.size() == 1 and targets[0].id == team.ids[1], "and leaves the fallen one for the next")

func _team(count: int) -> Dictionary:
	var sim := Sim.new()
	var path := "user://fallen-%d-%d.json" % [Time.get_ticks_usec(), _paths.size()]
	_paths.append(path)
	_check(sim.open(1848, path).is_empty(), "open a world")
	var ids: Array[String] = []
	for index in count:
		ids.append(sim.login(index + 1, _key(index), "Hero"))
	var place := Sim.position(sim.data.players[ids[0]])
	for index in count:
		_place(sim, ids[index], place)
	sim.advance(STEP)
	return {"sim": sim, "ids": ids, "path": path}

func _key(index: int) -> String:
	return "abcdef"[index].repeat(48)

func _place(sim: RefCounted, id: String, place: Vector2) -> void:
	sim.data.players[id].merge({"x": place.x, "y": place.y}, true)

func _run_for(sim: RefCounted, seconds: float, walks := {}) -> void:
	for _index in roundi(seconds / STEP):
		for peer: int in walks:
			sim.input_for(peer, walks[peer], false, false)
		sim.advance(STEP)

func _check(condition: bool, message: String) -> void:
	if not condition:
		print("  FAIL ", message)
		_passed = false
