extends "res://tests/checks.gd"
## Draws the dread before a raid, the traces after it, the graves, the ash and the morning mist into PNG files.
## godot --path . --resolution 960x540 -s tests/atmosphere_views.gd -- --out=/some/folder [--only=dread,field,graves,mist,ash] [--quality=high]
## With --time it prints the length of a frame of every view instead.

const Sim = preload("res://scripts/simulation.gd")
const Winter = preload("res://tests/winter_worlds.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const DAY := Calendar.DAY_SECONDS
const SEED := 1848
## Second of the calendar and the size of the picture in cells.
const VIEWS := {
	"dread": [DAY * 2.0 + 288.0, 19.0], "field": [DAY * 2.0 + 60.0, 13.0], "graves": [DAY * 2.0 + 60.0, 8.0],
	"mist": [DAY * 3.0 - 18.0, 19.0], "ash": [DAY * 2.0 + 60.0, 11.0], "plain": [DAY * 2.0 + 60.0, 13.0],
}
const NAMES := ["Мирон", "Лада", "Савва", "Вера", "Тихон", "Огнея", "Радим"]

func _run() -> void:
	var options := {"out": "", "only": "", "quality": "high", "frames": "24"}
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=")
		options[pair[0]] = pair[1] if pair.size() > 1 else "yes"
	if options.out.is_empty():
		printerr("ATMOSPHERE_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(options.out)
	var sim := Sim.new()
	sim.open(SEED, options.out.path_join("world.json"))
	var hero: String = sim.login(1, KEY, "Мирон")
	Winter.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	var middle: Vector2 = Sim.position(sim.data.settlements.values()[0])
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.quality, false, "E")
	for id: String in VIEWS:
		if not options.only.is_empty() and id not in options.only.split(","):
			continue
		var shown := frame.duplicate(true)
		shown.calendar_time = VIEWS[id][0]
		var focus := middle
		shown.raid = {"id": "raid-1", "state": "completed"}
		match id:
			"dread":
				shown.raid = {"id": "raid-1", "state": "scheduled", "due_at": shown.calendar_time + 40.0, "side": [0.6, -0.8, middle.x, middle.y]}
				focus += Vector2(0.6, -0.8) * 9.0
			"field":
				shown.traces = _traces(sim, middle)
			"graves":
				focus = middle + Vector2(16.0, 0.0)
				shown.graves = []
				for index in NAMES.size():
					shown.graves.append({"name": NAMES[index], "x": roundf(focus.x) + index % 5 - 2, "y": roundf(focus.y) + index / 5 * 2, "at": 0.0})
				shown.players[hero].x = focus.x
				shown.players[hero].y = focus.y + 1.0
			"mist":
				focus = _bank(sim, middle)
			"ash":
				for building: Dictionary in shown.buildings.values():
					if building.type == "house":
						building.burning = shown.game_time - 20.0
						focus = Sim.position(building)
		view.reset_zoom()
		view.zoom_by(view._zoom / VIEWS[id][1])
		view.camera.size = view._zoom
		view.snap_focus(focus)
		view.set_snapshot(shown, hero)
		view.snap_focus(focus)
		if id == "dread":
			for torch in 60:
				view._omens.advance(0.1, focus)
		for _index in int(options.frames):
			await process_frame
		if options.has("time"):
			var began := Time.get_ticks_usec()
			for _index in 12:
				await process_frame
			print("time %s %s %.1f ms" % [options.quality, id, (Time.get_ticks_usec() - began) / 12000.0])
			continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(options.out.path_join("%s_%s.png" % [id, options.quality]))
		print("view %s %.0f s" % [id, Time.get_ticks_msec() * 0.001])
	print("ATMOSPHERE_VIEWS_OK ", options.out)
	quit(0)

func _traces(sim: RefCounted, middle: Vector2) -> PackedInt32Array:
	sim.data.traces = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for index in 70:
		Traces.leave(sim, index % 3, middle + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 8.0))
	return Traces.seen(sim, middle, func(_cell: Vector2i) -> bool: return true)

## The river nearest to the village.
func _bank(sim: RefCounted, middle: Vector2) -> Vector2:
	for reach in range(4, 60):
		for turn in 32:
			var cell := Vector2i((middle + Vector2.from_angle(TAU * turn / 32.0) * reach).round())
			if sim.world.terrain(cell) == "river":
				return Vector2(cell)
	return middle
