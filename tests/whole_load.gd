extends "res://tests/army_load.gd"
## Measures the work of the processor with everything in the game at once: a peaceful day at home and in the woods,
## an evening at the fire, the black winter and a large raid, with a village of residents, traces of battle and graves. Needs no graphics card and takes about a minute.
## godot --headless --path . -s tests/whole_load.gd [-- --only=evening] [--seconds=5]

const Village = preload("res://tests/winter_worlds.gd")
const HOURS := {"day": 11.0, "away": 11.0, "evening": 21.0, "black": 11.0, "army": 11.0}
## A day in the thick of the black winter.
const BLACK_WINTER := 2.0 * Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS + Calendar.DAY_SECONDS
const PEOPLE := 14
## Where the hero goes for wood while the village lives on without him.
const AWAY := Vector2i(28, 4)

var spent_on := {}
## What the snapshots of one turn have in common, as in network_system.gd.
var shared := {}

func _run() -> void:
	var options := {"only": "day,away,evening,black,army", "seconds": "5"}
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--") and "=" in argument:
			options[argument.get_slice("=", 0).trim_prefix("--")] = argument.get_slice("=", 1)
	for scene: String in str(options.only).split(","):
		seed(7)
		_begin(["army", 10, 22, 75] if scene == "army" else ["quiet", 1, 1, 0])
		if scene == "black":
			sim.calendar_offset += BLACK_WINTER - sim.calendar_time()
		_settle_everybody()
		_set_hour(HOURS[scene])
		if scene == "away":
			var far: Vector2i = sim._clear_standing_cell(Vector2i(Sim.position(sim.data.players[hero])) + AWAY, Vector2i.ZERO)
			sim.data.players[hero].merge({"x": far.x, "y": far.y}, true)
		view = load("res://World3D.tscn").instantiate()
		root.add_child(view)
		view.setup(sim.world)
		Overhaul.apply(view)
		view.set_process(false)
		view.set_display_preferences("high", false, "E")
		view.snap_focus(Sim.position(sim.data.players[hero]))
		await _measure(9.0)
		spent_on.clear()
		await _measure(float(options.seconds))
		var words := PackedStringArray()
		for what: String in spent_on:
			var times: Array = spent_on[what]
			times.sort()
			var sum := 0.0
			for each: float in times:
				sum += each
			words.append("%s %.2f (median %.2f, 99%% %.1f)" % [what, sum / times.size(), times[times.size() >> 1], times[floori(times.size() * 0.99)]])
		var planes: Array[Plane] = view.camera.get_frustum()
		var bystanders: Array = view._entities.values().filter(func(entity: Dictionary) -> bool: return entity.group in ["npcs", "bandits", "animals"])
		print("%s: %d raiders, %d residents, %d of %d bystanders in the picture | ms: %s" % [scene, sim.raid.living_ids(sim, sim.data.first_raid.id).size(), sim.data.npcs.size(),
			bystanders.filter(func(entity: Dictionary) -> bool: return view._is_seen(entity.node.position, planes)).size(), bystanders.size(), ", ".join(words)])
		view.queue_free()
		await process_frame
	shown.clear()
	waiting.clear()
	senders.clear()
	view = null
	sim = null
	await process_frame
	quit(0)

func _settle_everybody() -> void:
	var owner: String = sim.settlement_owner(hero)
	var at := Sim.position(sim.data.players[hero])
	for index in PEOPLE:
		var spot: Vector2i = sim._clear_standing_cell(Vector2i(at) + Vector2i(index % 5 - 2, index / 5 + 2), Vector2i(at))
		sim.data.npcs["load%d" % index] = {"owner": owner, "name": "Житель %d" % index, "x": spot.x, "y": spot.y, "health": 100.0, "role": "woodcutter" if index % 2 else "idle",
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Village.Pack.new_bag()}
	for index in 12:
		sim.data.get_or_add("graves", []).append({"name": "Мирон", "at": 0.0, "x": int(at.x) + index % 6, "y": int(at.y) + 9 + index / 6, "temper": "merry"})

func _set_hour(hour: float) -> void:
	var now := fposmod(sim.calendar_time(), Calendar.DAY_SECONDS)
	var wanted := fposmod(hour * 60.0 - Calendar.START_MINUTE, 1440.0) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY
	var shift := wanted - now
	sim.calendar_offset += shift
	sim.data.first_raid.due_at = float(sim.data.first_raid.due_at) + shift

func _time(what: String, call: Callable) -> void:
	var from := Time.get_ticks_usec()
	call.call()
	spent_on.get_or_add(what, []).append((Time.get_ticks_usec() - from) / 1000.0)

## One picture for every tick of the world, however long either takes.
func _measure(seconds: float) -> void:
	for index in roundi(seconds * 60.0):
		_time("tick", _tick)
		match index % 10:
			0:
				_time("still", sim.refresh_still)
				_time("moving", sim.refresh_moving)
				shared = {"moving": {"people": sim.shown_people}}
				_time("own", func() -> void: shown = sim.snapshot(hero, shared).duplicate(true))
				waiting = senders.keys()
			1:
				_time("show", view.set_snapshot.bind(shown, ""))
			_:
				if not waiting.is_empty():
					var guest: String = waiting.pop_front()
					_time("moving", sim.refresh_moving)
					shared.moving = {"people": sim.shown_people}
					_time("guest", func() -> void:
						var update: Dictionary = senders[guest].pack(sim.snapshot(guest, shared))
						senders[guest].confirm(update.serial))
		_time("view", view._process.bind(TICK))
		await process_frame
