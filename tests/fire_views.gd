extends SceneTree
## Draws every fire of the game into PNG files: campfire, bonfire, standing torch and the braziers of a shrine.
## The fires on the left stood before the player came, the ones on the right were built before the player's eyes.
## godot --path . -s tests/fire_views.gd -- --out=/some/folder [--only=noon,evening,night] [--quality=high] [--shrine] [--kinds=floor_torch]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Winter = preload("res://tests/winter_worlds.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Places = preload("res://scripts/rare_places.gd")
const KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const DAY := Calendar.DAY_SECONDS
const HOURS := {"noon": DAY * 2.0 + 40.0, "evening": DAY * 2.0 + 175.0, "night": DAY * 2.0 + 290.0}
const FIRES := ["campfire", "bonfire", "floor_torch"]
const ZOOM := 3.6

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := ""
	var only := PackedStringArray(HOURS.keys())
	var quality := "high"
	var shrine := false
	var kinds := PackedStringArray(FIRES)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--quality="):
			quality = argument.trim_prefix("--quality=")
		elif argument.begins_with("--kinds="):
			kinds = argument.trim_prefix("--kinds=").split(",")
		shrine = shrine or argument == "--shrine"
	if out.is_empty():
		printerr("FIRE_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var sim := Sim.new()
	sim.open(Worlds.SEED, out.path_join("world.json"))
	var hero: String = sim.login(1, KEY, "Мирон")
	Winter.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	var pattern := {}
	var middle := Vector2.ZERO
	for building: Dictionary in frame.buildings.values():
		if building.type == "campfire":
			pattern = building
			middle = Vector2(building.x, building.y)
	frame.buildings = {}
	frame.npcs = {}
	frame.camps = {}
	if shrine:
		var camp := {"x": middle.x, "y": middle.y, "place": "shrine", "captives": [], "guards": []}
		frame.camps.shrine = camp
		var spots := Places.braziers(camp)
		var lit := []
		lit.resize(spots.size())
		lit.fill(true)
		var kindling := []
		kindling.resize(spots.size())
		kindling.fill(1.0)
		frame.shrines = {"shrine": {"lit": lit, "kindling": kindling, "spirits": {}}}
		middle = spots[0]
	else:
		for index in FIRES.size():
			if FIRES[index] not in kinds:
				continue
			for side in 2:
				var fire := pattern.duplicate(true)
				fire.type = FIRES[index]
				# One column of the picture for each kind, the older fire behind the new one.
				var along := index * 1.0 - 1.0
				var across := side * 1.4 - 0.7
				fire.x = roundi(middle.x + along * 1.0 + across)
				fire.y = roundi(middle.y - along * 1.0 + across)
				fire.progress = 100.0 if side == 0 else 40.0
				frame.buildings["%s%d" % [FIRES[index], side]] = fire
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(quality, false, "E")
	view._detail.render_scale = 100
	frame.calendar_time = HOURS[only[0]]
	view.reset_zoom()
	view.zoom_by(view._zoom / ZOOM)
	view._zoom = ZOOM
	view.camera.size = ZOOM
	view.snap_focus(middle)
	view.set_snapshot(frame.duplicate(true), "")
	for _index in 3:
		await process_frame
	for building: Dictionary in frame.buildings.values():
		building.progress = 100.0
	for id in only:
		frame.calendar_time = HOURS[id]
		view.set_snapshot(frame.duplicate(true), "")
		for _index in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s%s_%s.png" % ["shrine_" if shrine else "", id, quality]))
		print("view %s %.0f s" % [id, Time.get_ticks_msec() * 0.001])
	for id: String in view._entities:
		var entity: Dictionary = view._entities[id]
		if entity.has("flame"):
			print("%s flame at %.3f, model at %.3f" % [id, entity.flame.position.y, entity.visual.position.y])
	print("FIRE_VIEWS_OK ", out)
	quit(0)
