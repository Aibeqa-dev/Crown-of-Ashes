extends SceneTree
## The arrow beside a tree stays in sight on slopes and hilltops, whichever way the tree falls and however low its branches hang.
## Needs a window: godot --path . --resolution 480x360 -s tests/felling_arrow_smoke.gd [-- --out=/some/folder]

const WorldScene = preload("res://World3D.tscn")
const World = preload("res://scripts/world_system.gd")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")
const FallingTrunk = preload("res://scripts/falling_trunk.gd")
const WAYS := 6
const TREES := 4
const PROBE := Color(1.0, 0.0, 1.0)
## The share of the arrow that has to be seen.
const ENOUGH := 0.6

var view: Node3D
var world: RefCounted
var out := ""
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	world = World.new(1848)
	view = WorldScene.instantiate()
	root.add_child(view)
	view.setup(world)
	view.set_display_preferences("high", false, "E")
	# The same hills as in the game, which adds them only with a video card.
	var hills := Hills.new()
	hills.setup(1848)
	view._terrain.set_hills(hills)
	view._surface_revision += 1
	var trees := sloping_trees()
	check(trees.size() == TREES, "find trees on slopes")
	for tree: Array in trees:
		await look(tree[1], tree[0])
	print("FELLING_ARROW_SMOKE_OK" if _passed else "FELLING_ARROW_SMOKE_FAILED")
	quit(0 if _passed else 1)

func look(cell: Vector2i, slope: float) -> void:
	view.snap_focus(Vector2(cell))
	view.set_snapshot({"game_time": 0.0, "calendar_time": 100.0}, "")
	view.reset_zoom()
	view.zoom_by(view._zoom / 9.0)
	view.camera.size = view._zoom
	for _index in 6:
		await process_frame
	var arrow: MeshInstance3D = view.felling_arrow
	var length := FallingTrunk.length_at(world.terrain(cell), cell)
	for way in WAYS:
		var angle := TAU * way / WAYS
		arrow.point_from(cell, angle, length, Vector2(cell) - Vector2.from_angle(angle), view._surface_revision)
		await frames(2)
		if not out.is_empty():
			root.get_texture().get_image().save_png(out.path_join("%d_%d_%d.png" % [cell.x, cell.y, way]))
		var seen := await pixels(arrow, false)
		var whole := await pixels(arrow, true)
		var share := float(seen) / maxf(whole, 1.0)
		check(whole > 40 and share >= ENOUGH, "%s %s slope %.2f way %d: %d of %d pixels seen, %.2f" % [cell, FallingTrunk.kind_at(world.terrain(cell), cell), slope, way, seen, whole, share])

## Pixels of the arrow in its own paint, or painted over everything else.
func pixels(arrow: MeshInstance3D, over: bool) -> int:
	var paint: StandardMaterial3D = arrow.material_override
	var probe: StandardMaterial3D = paint.duplicate()
	probe.vertex_color_use_as_albedo = false
	probe.albedo_color = PROBE
	probe.no_depth_test = over
	if probe.next_pass != null:
		probe.next_pass = null if over else paint.next_pass.duplicate()
		if probe.next_pass != null:
			probe.next_pass.vertex_color_use_as_albedo = false
			probe.next_pass.albedo_color = Color(PROBE, probe.next_pass.albedo_color.a)
	arrow.material_override = probe
	await frames(1)
	var picture := root.get_texture().get_image()
	arrow.material_override = paint
	var count := 0
	for y in picture.get_height():
		for x in picture.get_width():
			var color := picture.get_pixel(x, y)
			if minf(color.r, color.b) - color.g > 0.25:
				count += 1
	return count

func frames(count: int) -> void:
	for _index in count:
		await process_frame
	await RenderingServer.frame_post_draw

## Trees on the steepest ground, one for each part of the land.
func sloping_trees() -> Array:
	var found := []
	for y in range(-3, 4):
		for x in range(-3, 4):
			var middle := Vector2i(x, y) * 16
			view._terrain.recenter(Vector2(middle) - Vector2.ONE * 12, Vector2(middle) + Vector2.ONE * 12)
			var best := []
			for dy in range(-7, 8):
				for dx in range(-7, 8):
					var cell := middle + Vector2i(dx, dy)
					if world.resource_at(cell) != "wood":
						continue
					var at := Vector2(cell)
					var slope := Vector2(view._terrain.height_at(at + Vector2.RIGHT) - view._terrain.height_at(at + Vector2.LEFT),
						view._terrain.height_at(at + Vector2.DOWN) - view._terrain.height_at(at + Vector2.UP)).length() * 0.5
					if best.is_empty() or slope > best[0]:
						best = [slope, cell]
			if not best.is_empty():
				found.append(best)
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return found.slice(0, TREES)

func check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	_passed = _passed and condition
