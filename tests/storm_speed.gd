extends "res://tests/wind_view_smoke.gd"
## Measures how long the graphics card and the processor work on a frame in calm air, a storm and a wildfire,
## with the new graphics off and on. Every state runs in real time, so do not pass --fixed-fps.
## godot --path . --disable-vsync --resolution 1920x1080 -s tests/storm_speed.gd -- [--quality=high] [--state=before,after]

const WARM_SECONDS := 2.5
const TIMED_SECONDS := 4.0
const SNAPSHOT_SECONDS := 0.1

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var quality: String = options.get("quality", "high")
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://storm-speed-%d.json" % Time.get_ticks_usec())
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(quality, false, "E")
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("%s, %s, %s" % [RenderingServer.get_video_adapter_name(), root.size, quality])
	for state: String in options.get("state", "before,after").split(","):
		Overhaul.apply(view, state == "after")
		await _time(state, "calm", _windiest(2, "clear", true))
		await _time(state, "storm", _windiest(2, "storm"))
		var trees := _light_fires()
		await _time(state, "fire", _windiest(2, "clear"), Vector2(trees[0]))
		print("  burning: %d" % view._wildfire.count())
		for entry: Dictionary in sim.data.deposits.values() + sim.data.buildings.values():
			entry.erase("burning")
			entry.erase("burns")
	print("STORM_SPEED_OK")
	quit()

## As many trees as one storm may set on fire at once, and a house.
func _light_fires() -> Array[Vector2i]:
	_calendar(_windiest(2, "clear"))
	_refresh_view()
	# The fires of the pass before are out, and the limit on burnt trees starts over.
	sim.storms._fires.clear()
	sim.storms._houses.clear()
	sim.storms._burnt_trees = 0
	var trees := _trees()
	for index in mini(sim.storms.MOST_FIRES, trees.size()):
		sim.storms.ignite(sim, trees[index])
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == "house":
			sim.storms.ignite_building(sim, id)
			break
	for entry: Dictionary in sim.data.deposits.values():
		if entry.has("burning"):
			entry.burning = sim.clock - 8.0
			entry.burns = 60.0
	return trees

func _refresh_view() -> void:
	sim.refresh_spatial()
	view.set_snapshot(sim.snapshot(hero).duplicate(true), "")

func _time(state: String, id: String, second: float, middle := Vector2.INF) -> void:
	_calendar(second)
	var focus := sim.position(sim.data.settlements.values()[0]) if middle == Vector2.INF else middle
	var gpu := 0.0
	var cpu := 0.0
	var frames := PackedFloat32Array()
	var total := 0.0
	var fresh := 0.0
	var last := Time.get_ticks_usec()
	while total < WARM_SECONDS + TIMED_SECONDS or frames.size() < 3:
		sim.wind = Wind.at(sim.calendar_time(), sim.weather_seed())
		if fresh <= 0.0:
			fresh = SNAPSHOT_SECONDS
			_refresh_view()
		view._zoom = 13.0
		view.camera.size = 13.0
		view.snap_focus(focus)
		await process_frame
		var now := Time.get_ticks_usec()
		var step := (now - last) / 1000000.0
		last = now
		sim.clock += step
		total += step
		fresh -= step
		if total > WARM_SECONDS:
			frames.append(step * 1000.0)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
	var mean := 0.0
	for step in frames:
		mean += step / frames.size()
	frames.sort()
	print("time %s %s: gpu %.2f ms, render cpu %.2f ms, frame %.2f ms (%.0f FPS), slowest 1%% %.2f ms, %d frames" % [state, id,
		gpu / frames.size(), cpu / frames.size(), mean, 1000.0 / mean, frames[int(frames.size() * 0.99)], frames.size()])
