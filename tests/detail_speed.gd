extends "res://tests/storm_speed.gd"
## Measures what every single part of the picture costs: first the whole level, then the level without one part at a time.
## Every state runs in real time, so do not pass --fixed-fps.
## godot --path . --disable-vsync --resolution 1920x1080 -s tests/detail_speed.gd -- [--quality=high] [--weather=clear,storm] [--only=shadows,haze,smooth_edges:medium]

const Detail = preload("res://scripts/graphics_detail.gd")

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var quality: String = options.get("quality", "high")
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://detail-speed-%d.json" % Time.get_ticks_usec())
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	Overhaul.apply(view)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("%s, %s, %s" % [RenderingServer.get_video_adapter_name(), root.size, quality])
	var parts := Array((options.only as String).split(",")) if options.has("only") else Detail.LEVELS.high.keys()
	for weather: String in options.get("weather", "clear,storm").split(","):
		for option: String in ["whole"] + parts + ["everything"]:
			var detail := Detail.level("low" if option == "everything" else quality)
			if ":" in option:
				detail[option.get_slice(":", 0)] = option.get_slice(":", 1)
			elif Detail.CHOICES.has(option):
				detail[option] = 67 if option == "render_scale" else "off"
			elif detail.has(option):
				detail[option] = false
			view.set_display_preferences(quality, false, "E", detail)
			await _time("%s %s" % [weather, "whole" if option == "whole" else ("with " if ":" in option else "without ") + option], _windiest(2, weather))
	print("DETAIL_SPEED_OK")
	quit()
