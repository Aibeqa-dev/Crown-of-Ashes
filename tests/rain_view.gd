extends "res://tests/wind_view_smoke.gd"
## Films the rain over a ready village as numbered pictures.
## godot --path . --fixed-fps 30 --resolution 1280x720 -s tests/rain_view.gd -- --out=/folder [--frames=1] [--from=0] [--zoom=9] [--second=150] [--warm=14]

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://rain-view-%d.json" % Time.get_ticks_usec())
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "high"), false, "E")
	Overhaul.apply(view, true)
	var step := 1.0 / float(options.get("fps", "30"))
	var second := 2.0 * Calendar.DAY_SECONDS + float(options.get("second", "150"))
	var zoom := float(options.get("zoom", "9"))
	var warm := float(options.get("warm", "14"))
	var first := int(options.get("from", "0"))
	var frames := int(options.get("frames", "1"))
	var focus := sim.position(sim.data.settlements.values()[0]) + Vector2(0.0, 2.0)
	_calendar(second - warm)
	DirAccess.make_dir_recursive_absolute(options.out)
	var skipped := ceili(warm / step) + first
	for index in skipped + frames:
		sim.clock += step
		sim.wind = Wind.at(sim.calendar_time(), sim.weather_seed())
		if index % 3 == 0:
			sim.refresh_spatial()
			view.set_snapshot(sim.snapshot(hero).duplicate(true), "")
		view._zoom = zoom
		view.camera.size = zoom
		view.snap_focus(focus)
		# Drawing is slow without a video card, and only the filmed frames matter.
		RenderingServer.render_loop_enabled = index >= skipped - 3
		await process_frame
		if index >= skipped:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(str(options.out).path_join("%05d.jpg" % (index - skipped + first)), 0.95)
	print("RAIN_VIEW_OK %s, rain %.2f, screen %.2f, wind %.2f" % [view.weather.kind, view.weather.rain.amount, view.weather.rain.glass, view.weather.wind.length()])
	quit()
