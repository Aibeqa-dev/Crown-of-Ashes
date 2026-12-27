extends SceneTree
## Draws a felled tree that breaks on a house, one that leans on a wall and one on a hillside, moment by moment.
## godot --path . --resolution 800x500 --fixed-fps 30 -s tests/tree_fall_views.gd -- --out=/some/folder [--only=break,lean,slope] [--moments=0.8,1.2]

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/resource_rules.gd")
const MOMENTS := [0.8, 1.0, 1.2, 1.4, 1.7, 2.2, 5.0]
const STEP := 1.0 / 30.0

var sim: Sim
var id: String
var player: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "user://"
	var only := PackedStringArray(["break", "lean", "slope"])
	var moments: Array = MOMENTS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--moments="):
			moments = Array(argument.trim_prefix("--moments=").split_floats(","))
	DirAccess.make_dir_recursive_absolute(out)
	for scene in only:
		await _film(scene, out, moments)
	print("TREE_FALL_VIEWS_OK ", out)
	quit(0)

func _film(scene: String, out: String, moments: Array) -> void:
	sim = Sim.new()
	sim.open(1848, "user://tree-views-%d.json" % Time.get_ticks_usec())
	id = sim.login(1, "tree-views", "Лесоруб")
	player = sim.data.players[id]
	sim.calendar_offset = 60.0 - sim.clock
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences("high", false, "E")
	root.disable_3d = true
	var cell: Vector2i = await _tree(view, scene == "slope")
	player.merge({"x": cell.x - 1.0, "y": float(cell.y), "health": 100.0}, true)
	if scene != "slope":
		var at := cell + Vector2i(2 if scene == "break" else 1, -1)
		sim.data.buildings.target = {"type": "house", "x": at.x, "y": at.y, "owner": sim.settlement_owner(id), "progress": 100.0,
			"hp": 120.0, "paid": {}, "stock": {}, "turns": 0, "entry_dx": 0, "entry_dy": 2, "width": 2, "height": 2}
		sim.index_building("target")
	view.camera.size = 5.0
	view._zoom = 5.0
	view.snap_focus(Vector2(cell) + Vector2(1.5, 0.0))
	for _index in 20:
		_show(view)
		await process_frame
	if scene == "slope":
		var down := Vector2(view._terrain.height_at(Vector2(cell) - Vector2(0.4, 0.0)) - view._terrain.height_at(Vector2(cell) + Vector2(0.4, 0.0)),
			view._terrain.height_at(Vector2(cell) - Vector2(0.0, 0.4)) - view._terrain.height_at(Vector2(cell) + Vector2(0.0, 0.4)))
		sim.storms.topple_tree(sim, cell, down.angle() + PI * 0.5)
	while scene != "slope" and not sim.strike_deposit(player, cell, "wood", Rules.RULES.wood, true).begins_with("tree_felled:"):
		player.stamina = 100.0
	print(scene, " ", cell, " ", sim.data.deposits[Sim.cell_key(cell)])
	var began: float = sim.clock
	for moment: float in moments:
		while sim.clock - began < moment:
			sim.advance(STEP)
			_show(view)
			await process_frame
		root.disable_3d = false
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%05.2f.png" % [scene, moment]))
		root.disable_3d = true
	view.queue_free()
	await process_frame

func _show(view: Node3D) -> void:
	sim.refresh_spatial()
	view.set_snapshot(sim.snapshot(id).duplicate(true), id)

## A tree with open land beside it, on a hillside or on level ground.
func _tree(view: Node3D, steep: bool) -> Vector2i:
	var middle := Vector2i(int(player.spawn_x), int(player.spawn_y))
	for ring in range(3, 60):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var cell := middle + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != ring or not sim.storms._stands(sim, cell) or not (steep or _is_open(cell)):
					continue
				if steep:
					view.snap_focus(Vector2(cell))
					# The land that was left behind is freed between the frames.
					await process_frame
					var drop: float = view._terrain.height_at(Vector2(cell) - Vector2(0.0, 0.5)) - view._terrain.height_at(Vector2(cell) + Vector2(0.0, 0.5))
					if absf(drop) < 0.22:
						continue
				for down in range(-3, 4):
					for right in range(-2, 6):
						var spot := cell + Vector2i(right, down)
						var kind: String = sim.world.resource_at(spot)
						if spot != cell and not kind.is_empty():
							sim.data.deposits[Sim.cell_key(spot)] = {"x": spot.x, "y": spot.y, "kind": kind, "left": 0, "regrow_at": sim.clock + 9999.0}
				return cell
	printerr("TREE_FALL_VIEWS_FAILED no tree")
	return middle

func _is_open(cell: Vector2i) -> bool:
	for y in range(-3, 4):
		for x in range(-2, 6):
			if not sim.world.is_walkable(cell + Vector2i(x, y)):
				return false
	return true
