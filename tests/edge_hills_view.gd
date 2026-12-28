extends SceneTree
## Pictures of the hills behind the border of the map, from every side and at both ends of the zoom.
## godot --path . --resolution 960x540 -s tests/edge_hills_view.gd -- --out=/folder [--quality=high] [--only=north]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const TOKEN := "cccccccccccccccccccccccccccccccccccccccccccccccc"
## Place of the hero as steps in from the border: which side, how far along it and how deep.
const SPOTS := {
	"north": [Vector2i.UP, 60, 5], "west": [Vector2i.LEFT, 40, 5], "south": [Vector2i.DOWN, 90, 3], "east": [Vector2i.RIGHT, 80, 3],
	"corner": [Vector2i.UP, 4, 4],
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "user://edge-hills"
	var quality := "high"
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--quality="):
			quality = argument.trim_prefix("--quality=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out)
	var sim := Sim.new()
	sim.open(Worlds.SEED, "user://edge-hills-%d.json" % Time.get_ticks_usec())
	var hero: String = sim.login(1, TOKEN, "Мирон")
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(quality, false, "E")
	Overhaul.apply(view)
	var land: Rect2i = sim.world.map_bounds()
	for id: String in SPOTS:
		if not only.is_empty() and id not in only.split(","):
			continue
		var side: Vector2i = SPOTS[id][0]
		var along: int = SPOTS[id][1]
		var deep: int = SPOTS[id][2]
		var cell := Vector2i(land.position.x + along, land.position.y + deep if side.y < 0 else land.end.y - 1 - deep)
		if side.x != 0:
			cell = Vector2i(land.position.x + deep if side.x < 0 else land.end.x - 1 - deep, land.position.y + along)
		while not sim.world.is_walkable(cell):
			cell += Vector2i(absi(side.y), absi(side.x))
		sim.data.players[hero].merge({"x": float(cell.x), "y": float(cell.y)}, true)
		sim.refresh_spatial()
		view.reset_zoom()
		if id == "corner":
			view.zoom_by(0.1)
			view.camera.size = view._zoom
		view.set_snapshot(sim.snapshot(hero), hero)
		view.snap_focus(Vector2(cell))
		await create_timer(0.5).timeout
		for _index in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.92)
		print(id, " ", cell, " drawn: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" triangles, ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " calls")
	print("EDGE_HILLS_VIEW_OK")
	quit()
