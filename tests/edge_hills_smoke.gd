extends SceneTree
## The hills behind the border close the view, hide nobody and change no rule.
## godot --headless --path . -s tests/edge_hills_smoke.gd

const World = preload("res://scripts/world_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Land = preload("res://scripts/world_terrain_3d.gd")
const EdgeHills = preload("res://scripts/edge_hills.gd")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")
const ViewScene = preload("res://World3D.tscn")
const SEED := 1848
## How far the camera looks down for every cell, see CAMERA_OFFSET in world_view_3d.gd.
const SIGHT_LINE := 0.69

var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_verify_shape()
	_verify_rules()
	await _verify_view()
	if not _failed:
		print("EDGE_HILLS_OK steep foot on every side, heroes in sight, same land and rules inside, trees and picking on the slope")
	quit(1 if _failed else 0)

func _verify_shape() -> void:
	for world_seed: int in [SEED, 7, 742190]:
		var world := World.new(world_seed)
		var bounds := world.map_bounds()
		var edge := EdgeHills.new()
		edge.setup(world)
		_check(edge.beyond(Vector2(bounds.position)) == 0.0 and edge.beyond(Vector2(bounds.end - Vector2i.ONE)) == 0.0, "Corner cells lie inside")
		var highest := 0.0
		var foot := 0
		var steps := 0
		var kinds := {}
		for step in range(0, 2 * (bounds.size.x + bounds.size.y), 3):
			for away: float in [0.25, 0.5, 1.0, 2.0, 4.0, 8.0, 16.0, 30.0]:
				var point := _outside(bounds, step, away)
				var height := edge.lift(point, away)
				_check(is_equal_approx(edge.beyond(point), away), "Distance to the border at %s" % point)
				_check(height < SIGHT_LINE * away, "The slope at %s hides what stands before it" % point)
				highest = maxf(highest, height)
				if away == 4.0:
					# A slope, a chasm or a river: the way out looks closed.
					steps += 1
					foot += int(height > 1.2 or height < -1.0 or edge.is_river(Vector2i(point.round())))
					var land := edge.kind(point)
					var found := {"wood": land.x > 0.6, "cliff": land.z > 0.6, "chasm": height < -3.0,
						"mountain": land.length() < 0.3, "river": edge.is_river(Vector2i(point.round()))}
					for id: String in found:
						kinds[id] = int(kinds.get(id, 0)) + int(found[id])
			_check(edge.lift(_outside(bounds, step, 31.5), 31.5) == EdgeHills.PLATEAU, "The land under the mist is flat")
		print("seed %d: closed %d of %d, %s" % [world_seed, foot, steps, kinds])
		_check(foot > steps * 0.9 and highest > 5.0 and highest + 0.6 < EdgeHills.CEILING, "Land up to %.1f" % highest)
		_check(kinds.values().min() > 0, "Every kind of land lies somewhere behind the border: %s" % kinds)

static func _outside(bounds: Rect2i, step: int, away: float) -> Vector2:
	var low := Vector2(bounds.position) - Vector2(0.5, 0.5)
	var size := Vector2(bounds.size)
	if step < bounds.size.x:
		return low + Vector2(step, -away)
	step -= bounds.size.x
	if step < bounds.size.x:
		return low + Vector2(step, size.y + away)
	step -= bounds.size.x
	if step < bounds.size.y:
		return low + Vector2(-away, step)
	return low + Vector2(size.x + away, step - bounds.size.y)

func _verify_rules() -> void:
	var sim := Sim.new()
	sim.open(SEED, "user://edge-hills-%d.json" % Time.get_ticks_usec())
	var bounds: Rect2i = sim.world.map_bounds()
	var open_cells := 0
	for step in 2 * (bounds.size.x + bounds.size.y):
		var out := Vector2i(_outside(bounds, step, 0.5).round())
		if step % 5 == 0:
			_check(not sim.can_move(Vector2(out)) and not sim.world.is_walkable(out), "Nobody walks out at %s" % out)
	for x in range(bounds.position.x, bounds.end.x):
		open_cells += int(sim.world.is_walkable(Vector2i(x, bounds.position.y)))
	_check(open_cells > 50, "The last cells before the hills stay open")

func _verify_view() -> void:
	var world := World.new(SEED)
	var bounds := world.map_bounds()
	var view := ViewScene.instantiate()
	root.add_child(view)
	view.setup(world)
	view.set_process(false)
	var terrain: Land = view._terrain
	view.snap_focus(Vector2(40, 40))
	_check(terrain._ceiling == Land.MAX_RELIEF_HEIGHT, "The middle of the map draws no more land than before")
	var hills := Hills.new()
	hills.setup(SEED)
	terrain.set_hills(hills)
	var trees := 0
	for focus: Vector2i in [Vector2i(20, bounds.position.y + 2), Vector2i(bounds.position.x + 2, 40),
			Vector2i(60, bounds.end.y - 3), Vector2i(bounds.end.x - 3, 60), bounds.position + Vector2i(2, 2)]:
		view.snap_focus(Vector2(focus))
		_check(terrain._ceiling == EdgeHills.CEILING, "The view at %s knows about the hills" % focus)
		var peak := -INF
		for key: Vector2i in terrain._beds:
			for height in terrain._beds[key]:
				peak = maxf(peak, height)
			trees += terrain._chunks[key].find_children("Edge_*", "MultiMeshInstance3D", false, false).size()
			var origin := key * Land.CHUNK_SIZE
			for z in Land.CHUNK_SIZE:
				for x in Land.CHUNK_SIZE:
					var cell := origin + Vector2i(x, z)
					var wet := terrain.height_at(Vector2(cell)) <= World.WATER_SURFACE_Y + 0.0001
					_check(wet == (world.is_swimmable(cell) if world.contains_cell(cell) else terrain.bed_at(Vector2(cell)) <= World.WATER_SURFACE_Y), "Water at %s" % cell)
		_check(peak < EdgeHills.CEILING and peak > 2.5, "The highest point at %s is %.1f" % [focus, peak])
		# The cursor finds ground everywhere in the picture, so no hole shows at its edge.
		var size: Vector2 = root.get_visible_rect().size
		for x in 12:
			for y in 8:
				var screen := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(12, 8) * size
				_check(terrain.intersect_ray(view.camera.project_ray_origin(screen), view.camera.project_ray_normal(screen)) is Vector3,
					"No land at %s in the view at %s" % [screen, focus])
		var hero := Vector3(focus.x, terrain.height_at(Vector2(focus)) + 0.5, focus.y)
		var seen: Vector2 = view.camera.unproject_position(hero)
		var hit: Variant = terrain.intersect_ray(view.camera.project_ray_origin(seen), view.camera.project_ray_normal(seen))
		_check(hit is Vector3 and view.camera.global_position.distance_to(hero) < view.camera.global_position.distance_to(hit), "A hill hides the hero at %s" % focus)
	_check(trees > 10, "Trees and boulders stand on the hills")
	_verify_inside(world, terrain)
	view.queue_free()
	await process_frame

## A few cells inside the border the land must be the same as without the hills.
func _verify_inside(world: World, terrain: Land) -> void:
	var before := {}
	for key: Vector2i in terrain._beds:
		before[key] = terrain._beds[key]
	var edge := terrain._edge
	terrain._edge = null
	for key: Vector2i in before:
		terrain._create_chunk(key).free()
		for z in Land.CHUNK_SIZE:
			for x in Land.CHUNK_SIZE:
				var cell := key * Land.CHUNK_SIZE + Vector2i(x, z)
				if world.map_bounds().grow(-4).has_point(cell):
					_check(is_equal_approx(Land._sample(before[key], Vector2(x, z)), terrain.bed_at(Vector2(cell))), "The land moved at %s" % cell)
	terrain._edge = edge

func _check(condition: bool, label: String) -> void:
	if not condition and not _failed:
		_failed = true
		printerr("EDGE_HILLS_FAILED ", label)
