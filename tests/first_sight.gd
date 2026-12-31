extends "res://tests/whole_load.gd"
## What comes into the game later than the start must not stop the picture when it is seen for the first time.
## Prints the longest step of the picture and the shaders that the driver had to build, for every novelty.
## godot --headless --path . -s tests/first_sight.gd     only the loading of models
## godot --path . --resolution 96x54 -s tests/first_sight.gd     needs a window, also counts the shaders

const Couple = preload("res://scripts/married_couple.gd")
const Traces = preload("res://scripts/battle_traces.gd")

func _run() -> void:
	seed(7)
	_begin(["quiet", 1, 1, 0])
	_set_hour(11.0)
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	Overhaul.apply(view)
	view.rehearsal.prepare_battle()
	view.set_process(false)
	view.set_display_preferences("high", false, "E")
	view.snap_focus(Sim.position(sim.data.players[hero]))
	var drawn := DisplayServer.get_name() != "headless"
	for _index in 8 if drawn else 200:
		await _look("")
	await _look("nothing new")
	await _look("nothing new again")
	var owner: String = sim.settlement_owner(hero)
	var at := Sim.position(sim.data.players[hero])
	for id: String in Couple.PEOPLE:
		var spot: Vector2i = sim._clear_standing_cell(Vector2i(at) + Vector2i(2, 2), Vector2i(at))
		sim.data.npcs[id] = {"owner": owner, "name": Couple.PEOPLE[id].name, "temper": Couple.PEOPLE[id].temper, "persona": id, "x": spot.x, "y": spot.y,
			"health": 100.0, "role": "idle", "state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Village.Pack.new_bag()}
		await _look(id)
	sim.data.players[hero].bag[0] = {"item": "hand_torch", "qty": 1, "durability": 100}
	sim.data.players[hero].equipped = 0
	await _look("torch in the hand")
	sim.data.graves = [{"name": "Мирон", "at": 0.0, "x": int(at.x) + 2, "y": int(at.y), "temper": "merry"}]
	await _look("grave")
	view.light_candles(sim.data.graves)
	await _look("candles")
	for kind: int in [Traces.CRATER, Traces.LOGS, Traces.SPEAR]:
		for index in 3:
			sim.data.get_or_add("traces", []).append({"kind": kind, "x": at.x + kind, "y": at.y + index, "at": sim.calendar_time()})
		await _look("trace %d" % kind)
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"due_at": sim.calendar_time() + 40.0, "side": [1.0, 0.0, at.x, at.y]}, true)
	await _look("torches of scouts")
	view = null
	sim = null
	quit(0)

func _look(what: String) -> void:
	var compiled := _pipelines()
	var longest := 0.0
	for index in 5:
		var from := Time.get_ticks_usec()
		if index == 0:
			sim.refresh_spatial()
			view.set_snapshot(sim.snapshot(hero).duplicate(true), "")
		view._process(TICK)
		longest = maxf(longest, (Time.get_ticks_usec() - from) / 1000.0)
		await process_frame
	if not what.is_empty():
		print("%-20s %6.1f ms, %d shaders" % [what, longest, _pipelines() - compiled])
