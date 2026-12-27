extends "res://tests/army_load.gd"
## Checks that an army shares its turns out over the ticks and comes into view one by one:
## godot --headless --path . -s res://tests/army_smoke.gd

var failed := false

func _run() -> void:
	_begin(RAIDS[3])
	var raid: Dictionary = sim.data.first_raid
	var army: Array[String] = sim.raid.living_ids(sim, raid.id)
	_check(army.size() >= 75, "the army is there")
	_check_turns(raid, army)
	await _check_arrivals()
	print("ARMY_SMOKE_FAILED" if failed else "ARMY_SMOKE_OK turns over several ticks, everybody acts, arrivals one by one")
	quit(int(failed))

func _check(good: bool, what: String) -> void:
	if not good:
		failed = true
		print("  FAIL ", what)

func _check_turns(raid: Dictionary, army: Array[String]) -> void:
	var turns := {}
	var most := 0
	for _index in 120:
		var before: Array = sim.raid._turns.duplicate()
		_tick()
		var after: Array = sim.raid._turns
		var begun: bool = after.size() > before.size()
		var queue: Array = before + sim.raid.living_ids(sim, raid.id) if begun else before
		var done: int = queue.size() - after.size()
		most = maxi(most, done)
		for id: String in queue.slice(0, done):
			turns[id] = int(turns.get(id, 0)) + 1
	_check(raid.state == "active", "the raid goes on")
	_check(most > 0 and most <= 20, "no more than 20 raiders think within one tick, not %d" % most)
	var idle := army.filter(func(id: String) -> bool: return sim.data.bandits.has(id) and int(turns.get(id, 0)) < 8)
	_check(idle.is_empty(), "everybody has had enough turns in two seconds, %d had not" % idle.size())
	# A long step still moves the whole army at once.
	sim.raid.advance(Rules.SIM_STEP)
	sim.raid.advance(Rules.SIM_STEP)
	_check(sim.raid._turns.size() <= army.size() / 2, "a long step leaves nobody behind")

func _check_arrivals() -> void:
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.snap_focus(Sim.position(sim.data.players[hero]))
	sim.refresh_spatial()
	var full: Dictionary = sim.snapshot(hero).duplicate(true)
	var empty := full.duplicate(true)
	empty.bandits = {}
	view.set_snapshot(empty, "")
	_check(_raiders() == 0, "nobody is there yet")
	view.set_snapshot(full.duplicate(true), "")
	_check(_raiders() == 1, "one raider appears with the snapshot, not %d" % _raiders())
	view._process(0.01)
	view._process(0.01)
	_check(_raiders() == 2, "and one more with a frame, not %d" % _raiders())
	for _index in 90:
		view._process(0.01)
	var visible: int = full.bandits.keys().filter(func(id: String) -> bool:
		return view._entity_visible("bandits", id, full.bandits[id], view._point(full.bandits[id]))).size()
	_check(visible > 20 and _raiders() == visible, "all %d are in view at last, not %d" % [visible, _raiders()])
	view.queue_free()
	await process_frame

func _raiders() -> int:
	return view._entities.values().filter(func(entity: Dictionary) -> bool: return entity.group == "bandits").size()
