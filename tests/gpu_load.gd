extends "res://tests/storm_speed.gd"
## Counts what the graphics card has to draw at several zooms and measures its time.
## Triangles and draws are exact on any machine, the times mean something only on a real graphics card.
## godot --path . --disable-vsync --resolution 1920x1080 -s tests/gpu_load.gd -- [--quality=high] [--zoom=9,13,19.2,26] [--frames=240] [--weather=clear,storm] [--out=/folder]

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var quality: String = options.get("quality", "high")
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://gpu-load-%d.json" % Time.get_ticks_usec())
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(quality, false, "E")
	Overhaul.apply(view)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("%s, %s, %s" % [RenderingServer.get_video_adapter_name(), root.size, quality])
	var focus := sim.position(sim.data.settlements.values()[0])
	for weather: String in options.get("weather", "clear,storm").split(","):
		_calendar(_windiest(2, weather))
		for zoom: String in options.get("zoom", "9,13,19.2,26").split(","):
			await _count(weather, float(zoom), focus)
	print("GPU_LOAD_OK")
	quit()

func _count(weather: String, zoom: float, focus: Vector2) -> void:
	sim.wind = Wind.at(sim.calendar_time(), sim.weather_seed())
	_refresh_view()
	var frames := int(options.get("frames", "240"))
	var viewport := root.get_viewport_rid()
	var gpu := PackedFloat32Array()
	var cpu := 0.0
	for index in frames * 2:
		view._zoom = zoom
		view.camera.size = zoom
		view.snap_focus(focus)
		await process_frame
		if index >= frames:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	gpu.sort()
	var line := "load %s zoom %.1f: gpu %.2f ms, slowest 5%% %.2f ms, render cpu %.2f ms" % [weather, zoom,
		gpu[gpu.size() >> 1], gpu[int(gpu.size() * 0.95)], cpu / frames]
	for pass_type: Array in [["picture", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE], ["shadows", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]]:
		line += "; %s %d things, %d thousand triangles, %d draws" % [pass_type[0],
			RenderingServer.viewport_get_render_info(viewport, pass_type[1], RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			RenderingServer.viewport_get_render_info(viewport, pass_type[1], RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000,
			RenderingServer.viewport_get_render_info(viewport, pass_type[1], RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)]
	print(line)
	if options.has("out"):
		root.get_texture().get_image().save_png("%s/%s-%s.png" % [options.out, weather, zoom])
