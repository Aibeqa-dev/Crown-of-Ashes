extends "res://tests/resident_routine_view.gd"
## Two whole games side by side over ENet: Asylbek complains, Gulzhan makes a scene, the village flees or fights by temper.
## godot --path . --fixed-fps 30 -s tests/residents_view.gd -- --port=24799 [--out=/folder] [--size=900x700] [--zoom=1.8]   (needs a window)

const Couple = preload("res://scripts/married_couple.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Family = preload("res://scripts/couple_lines.gd")
const HIM := "asylbek"
const HER := "gulzhan"

func _run() -> void:
	if not await _start("Характеры", "residents-view", 24799):
		quit(1)
		return
	Village.settle(sim, host.client.own_id, sim.clock, {"firewood": 40, "camp_meal": 20})
	sim.data.first_raid.merge({"due_at": 1.0e9, "due_minute": 1 << 40}, true)
	var owner: String = sim.settlement_owner(host.client.own_id)
	var people: Array = sim.data.npcs.keys()
	for index in people.size():
		sim.data.npcs[people[index]].merge({"role": "idle", "temper": Tempers.COMMON[index % 5]}, true)
	for game in [host, guest]:
		sim.intents[game.client.own_id].grace_until = INF
	var middle := _clearing()
	for id: String in [HIM, HER]:
		sim.data.npcs[id] = {"owner": owner, "name": Couple.PEOPLE[id].name, "temper": Couple.PEOPLE[id].temper, "persona": id, "x": middle.x, "y": middle.y,
			"spouse": HER if id == HIM else HIM, "health": 100.0, "role": "idle", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag()}
	_hold(HER, middle + Vector2(-8, -3))
	_hold(HIM, middle)
	_clear_screens(float(options.get("zoom", "1.8")))
	_place(host, middle + Vector2(-1.8, 1.4))
	_place(guest, middle + Vector2(0.4, 2.2))
	_set_hour(11.0)
	await _until(func() -> bool: return _words(guest, HIM) != "" and _words(host, HIM) != "", "he complains to both heroes")
	_check(Family.COMPLAINTS.any(func(line: Array) -> bool: return line[0] == _words(guest, HIM)), "while she is away: " + _words(guest, HIM))
	await _pass(10)
	await _shoot("1-complaint")
	_hold(HER, middle + Vector2(-3, -2))
	sim.data.newcomers.spats = posmod(1 - int(sim.data.seed), Family.QUARRELS.size())
	sim.worker_system.couple._next_at = 0.0
	await _until(func() -> bool: return _words(host, HER) == Family.QUARRELS[1][2][1] and _words(guest, HER) == _words(host, HER), "both see the same quarrel")
	await _pass(9)
	await _shoot("2-blow")
	_check(guest.client.view._entities["npcs:" + HIM].get("combat_bar") == null, "no health bar over him")
	await _until(func() -> bool: return _words(guest, HER) == Family.QUARRELS[1][4][1], "she makes up")
	await _pass(12)
	await _shoot("3-peace")
	sim.worker_system.couple._next_at = 1.0e9
	_hold(HER, middle + Vector2(1, 0))
	for index in 4:
		_hold(people[index], middle + Vector2(index - 1, -2))
	var raid: Dictionary = sim.data.first_raid
	_check(guest.client.view._entities["npcs:" + HER].spec == HER and guest.client.view._entities["npcs:" + HIM].spec == HIM, "with bodies of their own")
	var before := raid.duplicate(true)
	raid.merge({"way_target": sim.altar_id(owner), "due_at": sim.calendar_time() + 20.0}, true)
	await _until(func() -> bool: return _words(guest, HER) != "" or _words(guest, HIM) != "" or _words(guest, people[1]) != "", "they run and shout")
	await _pass(8)
	await _shoot("4-flight")
	sim.data.first_raid = before
	sim.data.get_or_add("graves", []).append({"name": "Мирон", "at": 0.0, "x": int(middle.x), "y": int(middle.y), "temper": Tempers.MERRY})
	await _until(func() -> bool: return guest.client.view._battlefield._name.text.contains(Tempers.epitaph(Tempers.MERRY, "ru")), "the epitaph")
	await _pass(20)
	await _shoot("5-grave")
	_finish()

## Puts a resident somewhere and lets them stand there for a while.
func _hold(id: String, at: Vector2) -> void:
	sim.data.npcs[id].x = at.x
	sim.data.npcs[id].y = at.y
	sim.worker_system.overrides.erase(id)
	sim.worker_system.routes[id] = {"task": "idle", "path": [], "remaining": 60.0}

func _words(game: Dictionary, id: String) -> String:
	return game.client.view._resident_lines.spoken(id)
