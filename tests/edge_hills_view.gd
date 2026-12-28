extends SceneTree
## Pictures of the hills behind the border of the map, from every side and at both ends of the zoom.
## godot --path . --resolution 960x540 -s tests/edge_hills_view.gd -- --out=/folder [--quality=high] [--only=north]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const TOKEN := "cccccccccccccccccccccccccccccccccccccccccccccccc"
## Side of the map, steps along it, steps in from it, and what else the picture needs:
## kind: walk along the side to this land behind it, zoom, turn, pan: cells that the camera moves out over the border, clock in game days.
const SHOTS := {
	"north": [Vector2i.UP, 60, 5, {}], "west": [Vector2i.LEFT, 40, 5, {}],
	"south": [Vector2i.DOWN, 90, 3, {}], "east": [Vector2i.RIGHT, 80, 3, {}],
	"wood": [Vector2i.UP, 8, 5, {"kind": "wood"}], "cliff": [Vector2i.UP, 8, 5, {"kind": "cliff"}],
	"chasm": [Vector2i.UP, 8, 5, {"kind": "chasm"}], "river": [Vector2i.UP, 8, 5, {"kind": "river"}],
	"corner": [Vector2i.UP, 4, 4, {"zoom": 0.1}], "south-corner": [Vector2i.DOWN, 219, 4, {"zoom": 0.1}],
	"pan-north": [Vector2i.UP, 100, 0, {"zoom": 0.1, "pan": 18}], "pan-south": [Vector2i.DOWN, 40, 0, {"zoom": 0.1, "pan": 18}],
	"turned": [Vector2i.RIGHT, 30, 0, {"zoom": 0.1, "pan": 18, "turn": 2.4}],
	"night": [Vector2i.LEFT, 40, 5, {"clock": 0.62}], "winter": [Vector2i.LEFT, 40, 5, {"clock": 7.1}],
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
	var edge: RefCounted = view._terrain._edge
	for id: String in SHOTS:
		if not only.is_empty() and id not in only.split(","):
			continue
		var side: Vector2i = SHOTS[id][0]
		var along := Vector2i(absi(side.y), absi(side.x))
		var needs: Dictionary = SHOTS[id][3]
		var cell := land.position + along * int(SHOTS[id][1])
		if side.x + side.y > 0:
			cell += side * ((land.size.x if side.x != 0 else land.size.y) - 1)
		var border := cell
		cell -= side * int(SHOTS[id][2])
		for step in 180:
			if sim.world.is_walkable(cell) and (not needs.has("kind") or _lies(edge, border + side * 4, needs.kind)):
				break
			cell += along
			border += along
		sim.clock = float(needs.get("clock", 0.0)) * Worlds.Calendar.DAY_SECONDS
		sim.data.players[hero].merge({"x": float(cell.x), "y": float(cell.y)}, true)
		sim.refresh_spatial()
		view.reset_zoom()
		view.zoom_by(float(needs.get("zoom", 1.0)))
		view.camera.size = view._zoom
		view._turn = float(needs.get("turn", 0.0))
		view._yaw = view._turn
		view.set_snapshot(sim.snapshot(hero), hero)
		view.snap_focus(Vector2(cell))
		# Once more, now that the camera has turned.
		view.snap_focus(Vector2(cell))
		if needs.has("pan"):
			view.snap_focus(Vector2(cell + side * int(needs.pan)))
			view.set_focus(Vector2(cell + side * int(needs.pan)))
		else:
			view.follow_player()
		await create_timer(0.5).timeout
		for _index in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		picture.save_jpg(out.path_join(id + ".jpg"), 0.92)
		var dark := 0
		for y in range(0, picture.get_height(), 8):
			for x in range(0, picture.get_width(), 8):
				dark += int(picture.get_pixel(x, y).get_luminance() < 0.12)
		print(id, " ", cell, " drawn: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" triangles, ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " calls, dark: ",
			100 * dark / (picture.get_width() * picture.get_height() / 64), "%")
	print("EDGE_HILLS_VIEW_OK")
	quit()

static func _lies(edge: RefCounted, cell: Vector2i, kind: String) -> bool:
	var land: Vector3 = edge.kind(Vector2(cell))
	match kind:
		"wood":
			return land.x > 0.9
		"cliff":
			return land.z > 0.9
		"chasm":
			return edge.lift(Vector2(cell), 4.0) < -3.5
	return edge.is_river(cell)
