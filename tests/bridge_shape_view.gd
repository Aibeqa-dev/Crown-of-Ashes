extends SceneTree
## The bridges over the rivers lie level on both banks, and nothing of the land sticks out of their planks.
## godot --headless --path . -s tests/bridge_shape_view.gd [-- --seed=1848]
## Pictures: godot --path . --resolution 960x600 -s tests/bridge_shape_view.gd -- --out=/folder [--only=0,3] [--turn=0.6] [--size=14] [--quality=high]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Sites = preload("res://scripts/river_sites.gd")
const World = preload("res://scripts/world_system.gd")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")
const Bridge3D = preload("res://scripts/drawbridge_3d.gd")
const TOKEN := "cccccccccccccccccccccccccccccccccccccccccccccccc"
## How far one bank may lie above the other, and the step from the grass onto the planks.
const LEVEL := 0.01
const STEP := 0.12

var options := {}
var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var world_seed := int(options.get("seed", "1848"))
	var path := "user://bridge-shape-%d.json" % Time.get_ticks_usec()
	var sim := Sim.new()
	sim.open(world_seed, path)
	var hero: String = sim.login(1, TOKEN, "Мирон")
	sim.calendar_offset = 40.0 - sim.clock
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "high"), false, "E")
	view.set_process(false)
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
		load("res://GraphicsOverhaul/graphics_overhaul.gd").apply(view)
	else:
		var hills := Hills.new()
		hills.setup(world_seed)
		view._terrain.set_hills(hills)
	var ids: Array = sim.river.plan.keys().filter(func(id: String) -> bool: return sim.river.plan[id].kind == Sites.BRIDGE)
	_check(not ids.is_empty(), "there are bridges")
	for index in ids.size():
		if options.has("only") and str(index) not in options.only.split(","):
			continue
		var site: Dictionary = sim.river.plan[ids[index]]
		sim.data.players[hero].merge({"x": float(site.near.x), "y": float(site.near.y)}, true)
		sim.refresh_spatial()
		view._turn = float(options.get("turn", "0.0"))
		view._yaw = view._turn
		if options.has("size"):
			view._zoom = float(options.size)
			view.camera.size = view._zoom
		view.set_snapshot(sim.snapshot(hero), hero)
		var middle := Vector2(site.near + site.far) * 0.5
		view.snap_focus(middle)
		view.snap_focus(middle)
		_measure(view, ids[index], site)
		if options.has("out"):
			view.set_process(true)
			view.set_focus(middle)
			await create_timer(0.5).timeout
			for _index in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(options.out.path_join("%d.jpg" % index), 0.92)
			view.set_process(false)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("BRIDGE_SHAPE_VIEW_FAILED" if _failed else "BRIDGE_SHAPE_VIEW_OK %d bridges" % ids.size())
	quit(int(_failed))

func _measure(view: Node3D, id: String, site: Dictionary) -> void:
	var along := Vector2(site.along)
	var across := Vector2(site.along.y, site.along.x)
	var reach := Bridge3D.reach_of(site.length)
	var heights: Array[float] = []
	var buried := -INF
	var step := 0.0
	for share in 41:
		var place := Vector2(site.near) + along * (Bridge3D.HINGE + reach * clampf(share / 40.0, 0.001, 0.999))
		var deck: float = view._bridge_height(place)
		heights.append(deck)
		for side in range(-7, 8):
			var spot := place + across * side * 0.2
			var ground: float = view._terrain.height_at(spot)
			buried = maxf(buried, ground - deck)
			if share in [0, 40] and absi(side) <= 5 and not view._world.is_water(Vector2i(spot.round())):
				step = maxf(step, absf(deck - ground))
	print("%s length %d tilt %.3f, ground over the planks %.3f, step at the ends %.3f" % [id, site.length, heights[-1] - heights[0], buried, step])
	_check(absf(heights[-1] - heights[0]) <= LEVEL, "%s is level" % id)
	_check(buried < 0.0, "%s lies above the land" % id)
	_check(step <= STEP, "%s ends on the grass" % id)

func _check(value: bool, what: String) -> void:
	if not value:
		_failed = true
		printerr("  FAIL ", what)
