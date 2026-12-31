extends "res://tests/checks.gd"
## Pictures of the ground, the plants, the shores and the rocks as a player sees them, to compare two versions.
## godot --path . --resolution 1920x1080 -s tests/nature_views.gd -- --out=/folder [--only=yard,wood] [--quality=high] [--rain]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Winter = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const DAY := Worlds.Calendar.DAY_SECONDS
const TOKEN := "dddddddddddddddddddddddddddddddddddddddddddddddd"
## Cells from the altar of the village, height of the picture in cells, second of the calendar.
const SHOTS := {
	"yard": [Vector2(-7, 7), 13.0, DAY * 2.0 + 60.0],
	"usual": [Vector2(0, 4), 19.2, DAY * 2.0 + 60.0],
	"close": [Vector2(-7, 9), 7.0, DAY * 2.0 + 60.0],
	"wood": [Vector2(-22, 6), 13.0, DAY * 2.0 + 60.0],
	"autumn": [Vector2(-7, 7), 13.0, DAY * 4.0 + 60.0],
	"wood_autumn": [Vector2(-22, 6), 13.0, DAY * 4.0 + 60.0],
	"wood_winter": [Vector2(-22, 6), 13.0, DAY * 7.0 + 60.0],
	"deep_wood": [Vector2(-28, 3), 9.0, DAY * 2.0 + 60.0],
	"winter": [Vector2(-7, 7), 13.0, DAY * 7.0 + 60.0],
	"pond": [Vector2(5, -4), 9.0, DAY * 2.0 + 60.0],
	"lake": [Vector2(12, 8), 13.0, DAY * 2.0 + 60.0],
	"shore": [Vector2(9, 5), 6.0, DAY * 2.0 + 60.0],
	"lake_winter": [Vector2(12, 8), 13.0, DAY * 7.0 + 60.0],
	"hill": [Vector2(-12, -10), 13.0, DAY * 2.0 + 60.0],
	"evening": [Vector2(-7, 7), 13.0, DAY * 2.0 + 218.0],
	"night": [Vector2(-7, 7), 13.0, DAY * 2.0 + 330.0],
	"rain": [Vector2(-7, 7), 13.0, DAY * 2.0 + 125.0],
	"late_autumn": [Vector2(-22, 6), 13.0, DAY * 5.0 + 60.0],
}

func _run() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var out: String = options.get("out", "user://nature")
	DirAccess.make_dir_recursive_absolute(out)
	var sim := Sim.new()
	sim.open(Worlds.SEED, "user://nature-%d.json" % Time.get_ticks_usec())
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Winter.settle(sim, hero, 0.0, {"log": 6})
	var altar := sim.position(sim.data.settlements.values()[0])
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "high"), false, "E")
	Overhaul.apply(view)
	for id: String in SHOTS:
		if options.has("only") and id not in options.only.split(","):
			continue
		var middle: Vector2 = altar + SHOTS[id][0]
		sim.clock = SHOTS[id][2]
		sim.data.players[hero].merge({"x": middle.x, "y": middle.y}, true)
		sim.refresh_spatial()
		view.reset_zoom()
		view.zoom_by(view._zoom / float(SHOTS[id][1]))
		view.camera.size = view._zoom
		view.set_snapshot(sim.snapshot(hero).duplicate(true), "")
		view.snap_focus(middle)
		# The game plants the meadow of one chunk per frame.
		while not view._terrain._grass_queue.is_empty():
			view._terrain._process(0.0)
		for _index in int(options.get("frames", "3")):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(id + ".png"))
		print("%s: %d thousand triangles, %.0f s" % [id, RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000,
			Time.get_ticks_msec() * 0.001])
	print("NATURE_VIEWS_OK ", out)
	quit()
