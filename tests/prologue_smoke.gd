extends SceneTree
## The first minute of a new hero: the rules on the server, without a window.
## godot --headless --path . -s tests/prologue_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Prologue = preload("res://scripts/prologue.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const STEP := 0.05

var _passed := true
var _paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_sleep()
	_check_shorts()
	_check_return()
	_check_guest()
	_check_places()
	_check_looks()
	for path in _paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("PROLOGUE_OK" if _passed else "PROLOGUE_FAILED")
	quit(0 if _passed else 1)

func _check_sleep() -> void:
	var sim := _world()
	var id := sim.login(1, _token(1), "Новичок")
	var hero: Dictionary = sim.data.players[id]
	_check(_record(sim, id).get("fresh", false) and _record(sim, id).snow == "" and not hero.has("bare"), "a new hero stands and is dressed until the game asks for the prologue")
	_check(sim.command(1, "begin_prologue", []) == "" and _record(sim, id).snow == Drifts.SLEEP, "then the hero sleeps")
	_check(not _record(sim, id).has("fresh") and _record(sim, id).bare and not _record(sim, id).has("shorts") and not _record(sim, id).has("asleep"),
		"everyone sees the pose and nobody the private marks")
	var from := Sim.position(hero)
	_run_for(sim, 2.0, {1: Vector2.RIGHT})
	_check(Sim.position(hero) == from, "a sleeping hero does not walk")
	_check(sim.command(1, "pickup", ["starter_stone"]) == "" and int(Pack.summary(hero.bag).get("stone", 0)) == 0 and sim.command(1, "attack", [Vector2.RIGHT]) == "", "and does nothing else")
	sim.damage_player(id, 500.0)
	_check(float(hero.health) == Sim.Heroes.max_health(hero) and not sim.fallen.has(id), "nobody hurts them")
	_check(sim.command(1, "wake_up", []) == "" and _record(sim, id).snow == Drifts.WAKE, "the hero wakes up")
	_run_for(sim, Drifts.WAKE_SECONDS - 0.3, {1: Vector2.RIGHT})
	_check(Sim.position(hero) == from and _record(sim, id).snow == Drifts.WAKE, "gets up without a step")
	_run_for(sim, 1.5, {1: Vector2.RIGHT})
	_check(_record(sim, id).snow == "" and Sim.position(hero) != from, "and walks")
	sim.damage_player(id, 5.0)
	var safe := float(hero.health)
	_run_for(sim, Prologue.GRACE_SECONDS)
	sim.damage_player(id, 5.0)
	_check(safe == Sim.Heroes.max_health(hero) and float(hero.health) < safe, "the shelter ends a little later")
	_check(sim.command(1, "begin_prologue", []) == "denied" and sim.command(1, "wake_up", []) == "" and _record(sim, id).snow == "", "it happens once")

func _check_shorts() -> void:
	var sim := _world()
	var id := _newcomer(sim, 1)
	var hero: Dictionary = sim.data.players[id]
	var lying: Dictionary = sim.snapshot(id).drops.get(Prologue.DROP_ID, {})
	_check(lying.get("item") == "shorts", "the shorts lie on the ground")
	var place := Sim.position(lying)
	hero.merge({"x": place.x + 3.0, "y": place.y}, true)
	_check(sim.command(1, "pickup", [Prologue.DROP_ID]) == "too_far" and hero.clothing == "", "a far hero does not reach them")
	hero.merge({"x": place.x + 1.0, "y": place.y}, true)
	_run_for(sim, 0.3)
	_check(sim.command(1, "pickup", [Prologue.DROP_ID]) == "clothing_on" and hero.clothing == "shorts", "a near one puts them on")
	_check(not _frame(sim, id).drops.has(Prologue.DROP_ID), "and they are gone from the ground")
	_run_for(sim, 0.3)
	_check(sim.command(1, "pickup", [Prologue.DROP_ID]) == "drop_missing", "there is one pair")
	_check(sim.command(1, "unwear", []) == "clothing_off" and int(Pack.summary(hero.bag).get("shorts", 0)) == 1, "they come off like other clothes")
	var slot: int = hero.bag.find_custom(func(entry: Dictionary) -> bool: return entry.get("item") == "shorts")
	_run_for(sim, 0.3)
	_check(sim.command(1, "wear", [slot]) == "clothing_on" and hero.clothing == "shorts", "and on again")
	_check(sim.save() == OK, "the world is saved")
	var again := Sim.new()
	_check(again.open(1848, _paths[-1]).is_empty() and again.data.players[id].clothing == "shorts" and again.data.players[id].bare, "and keeps them")

func _check_return() -> void:
	var sim := _world()
	var id := sim.login(1, _token(1), "Новичок")
	sim.command(1, "begin_prologue", [])
	var place: Dictionary = sim.data.players[id].shorts.duplicate()
	sim.logout(1)
	sim.save()
	var again := Sim.new()
	again.open(1848, _paths[-1])
	_check(again.login(1, _token(1), "Новичок") == id and _record(again, id).snow == Drifts.SLEEP, "a hero who left asleep still sleeps")
	again.damage_player(id, 500.0)
	_check(float(again.data.players[id].health) > 0.0, "and is still safe")
	_check(Sim.position(_frame(again, id).drops[Prologue.DROP_ID]).is_equal_approx(Sim.position(place)), "the shorts wait in the same place")
	again.command(1, "wake_up", [])
	_run_for(again, 1.0)
	again.logout(1)
	again.login(1, _token(1), "Новичок")
	_check(_record(again, id).snow == "" and not _record(again, id).has("fresh"), "a hero who left while getting up stands")
	_run_for(again, 0.6)
	_check(again.command(1, "begin_prologue", []) == "denied", "an old hero cannot fall asleep again")

func _check_guest() -> void:
	var sim := _world()
	var host := sim.login(1, _token(1), "Хозяин")
	_run_for(sim, 40.0)
	var guest := _newcomer(sim, 2)
	_check(_record(sim, host).snow == "" and not sim.data.players[host].has("bare"), "a guest does not lay the host down")
	_check(_frame(sim, guest).drops.has(Prologue.DROP_ID) and not _frame(sim, host).drops.has(Prologue.DROP_ID), "only the guest sees the shorts")
	_check(sim.command(1, "pickup", [Prologue.DROP_ID]) == "drop_missing", "and only the guest takes them")
	sim.data.players[guest].health = 1.0
	sim.intents[guest].grace_until = 0.0
	sim.respawn(guest, sim.data.players[guest])
	_check(_record(sim, guest).snow == "" and _frame(sim, guest).drops.has(Prologue.DROP_ID), "death does not take the shorts away")

# In every world a new hero reaches the shorts on foot.
func _check_places() -> void:
	var near := 0
	for seed in [1, 7, 42, 99, 1234, 1848, 5005, 90210]:
		var sim := _world(seed)
		var id := sim.login(1, _token(1), "Новичок")
		sim.command(1, "begin_prologue", [])
		var hero: Dictionary = sim.data.players[id]
		var from := Sim.position(hero)
		var to := Sim.position(hero.shorts)
		var distance := from.distance_to(to)
		near += int(distance >= 1.4 and distance <= 3.5)
		sim.command(1, "wake_up", [])
		_run_for(sim, Drifts.WAKE_SECONDS + 0.1)
		_run_for(sim, distance / 2.5, {1: from.direction_to(to)})
		_check(sim.command(1, "pickup", [Prologue.DROP_ID]) == "clothing_on", "world %d: %.1f steps away" % [seed, distance])
	_check(near == 8, "the shorts never lie under the hero")

func _check_looks() -> void:
	_check(Avatar.is_undressed({"bare": true, "clothing": ""}) and not Avatar.is_undressed({"clothing": ""}), "only a hero of the prologue starts without clothes")
	_check(not Avatar.is_undressed({"bare": true, "clothing": "shorts"}) and Avatar.wears_shorts("shorts"), "shorts count as clothes")
	var keys := {}
	for look: Dictionary in [{"clothing": ""}, {"bare": true, "clothing": ""}, {"bare": true, "clothing": "shorts"}, {"clothing": "clothing"}]:
		keys[Avatar.appearance_key(look)] = true
	_check(keys.size() == 4, "every look is drawn anew")

func _world(seed := 1848) -> Sim:
	var sim := Sim.new()
	_paths.append("user://prologue-smoke-%d.json" % _paths.size())
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_paths[-1] + suffix))
	_check(sim.open(seed, _paths[-1]).is_empty(), "open the world %d" % seed)
	return sim

func _newcomer(sim: Sim, peer: int) -> String:
	var id := sim.login(peer, _token(peer), "Новичок %d" % peer)
	sim.command(peer, "begin_prologue", [])
	sim.command(peer, "wake_up", [])
	_run_for(sim, Drifts.WAKE_SECONDS + 0.1)
	return id

func _token(peer: int) -> String:
	return ("%02d" % peer).repeat(24)

func _frame(sim: Sim, id: String) -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(id)

func _record(sim: Sim, id: String) -> Dictionary:
	return _frame(sim, id).players[id]

func _run_for(sim: Sim, seconds: float, moves := {}) -> void:
	for tick in roundi(seconds / STEP):
		for peer: int in moves:
			sim.input_for(peer, moves[peer], false, false)
		sim.advance(STEP)

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
