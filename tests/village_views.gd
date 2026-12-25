extends SceneTree
## Draws a village by day, at night and in winter into PNG files, to look at it and to compare two versions.
## godot --path . --resolution 800x450 -s tests/village_views.gd -- --out=/some/folder [--only=day,night,winter,close,fire] [--quality=high]
## Without a video card a picture takes minutes. Add --time to print the length of a frame instead.

const Sim = preload("res://scripts/simulation.gd")
const Winter = preload("res://tests/winter_worlds.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const DAY := Calendar.DAY_SECONDS
## Second of the calendar, size of the picture in cells and the building in its middle.
const VIEWS := {
	"day": [DAY * 2.0 + 12.0, 13.0, "house"],
	"close": [DAY * 2.0 + 12.0, 6.5, "house"],
	"night": [DAY * 2.0 + 290.0, 13.0, "house"],
	"fire": [DAY * 2.0 + 290.0, 6.5, "campfire"],
	"winter": [DAY * 7.0 + 12.0, 13.0, "house"],
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := ""
	var only := PackedStringArray()
	var quality := "high"
	var timed := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--quality="):
			quality = argument.trim_prefix("--quality=")
		timed = timed or argument == "--time"
	if out.is_empty():
		printerr("VILLAGE_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var sim := Sim.new()
	sim.open(Worlds.SEED, out.path_join("world.json"))
	var hero: String = sim.login(1, KEY, "Мирон")
	Winter.settle(sim, hero, 0.0, {"log": 6})
	# File the new buildings under the places where a snapshot looks for them.
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	print("village of %d buildings" % frame.buildings.size())
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(quality, false, "E")
	for id: String in VIEWS:
		if not only.is_empty() and id not in only:
			continue
		frame.calendar_time = VIEWS[id][0]
		var middle := Vector2.ZERO
		for building: Dictionary in frame.buildings.values():
			if building.type == VIEWS[id][2]:
				middle = Vector2(building.x, building.y)
		view.reset_zoom()
		view.zoom_by(view._zoom / VIEWS[id][1])
		view.camera.size = view._zoom
		view.snap_focus(middle)
		view.set_snapshot(frame.duplicate(true), "")
		for _index in 10:
			await process_frame
		if timed:
			RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
			var began := Time.get_ticks_usec()
			for _index in 12:
				await process_frame
			print("time %s %s %.1f ms" % [quality, id, (Time.get_ticks_usec() - began) / 12000.0])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [id, quality]))
		print("view %s %.0f s" % [id, Time.get_ticks_msec() * 0.001])
	print("VILLAGE_VIEWS_OK ", out)
	quit(0)
