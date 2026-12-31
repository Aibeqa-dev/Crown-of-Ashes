extends "res://tests/checks.gd"

const World = preload("res://scripts/world_system.gd")
const ViewScene = preload("res://World3D.tscn")
const Land = preload("res://scripts/world_terrain_3d.gd")
const Detail = preload("res://scripts/graphics_detail.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const SURFACE_MASK := 1 << 5
## What grows and lies at the water, with its heights over it.
const EDGES := {"Plants_cattails": Land.REEDY_EDGE, "Plants_river_stones": Land.STONY_EDGE}

class RidgeWorld extends World:
	func _generate_chunk(chunk: Vector2i) -> Dictionary:
		var tiles := PackedByteArray()
		var deposits := PackedByteArray()
		tiles.resize(CHUNK_SIZE * CHUNK_SIZE)
		deposits.resize(tiles.size())
		var origin := chunk * CHUNK_SIZE
		for z in CHUNK_SIZE:
			for x in CHUNK_SIZE:
				var position := origin + Vector2i(x, z)
				var diagonal := position.x + position.y
				tiles[z * CHUNK_SIZE + x] = Tile.MOUNTAIN if diagonal >= 0 and diagonal < 8 else Tile.PLAIN
		return {"terrain": tiles, "resources": deposits}

func _run() -> void:
	var world := World.new(1848)
	var view := ViewScene.instantiate()
	root.add_child(view)
	view.setup(world)
	view.set_process(false)
	view._zoom = 8.0
	view.snap_focus(Vector2(4, -5))
	var terrain: Land = view._terrain
	_verify_seams(terrain)
	_verify_water_cells(world, terrain)

	var point := Vector2(1.21, -2.1)
	var frame := {"game_time": 0.0, "players": {"p": {"x": point.x, "y": point.y, "appearance": {}}}}
	view.set_snapshot(frame, "p")
	view._process(0.016)
	var actor: Node3D = view._entities["players:p"].node
	_check(actor.position.is_equal_approx(view._ground(point)), "Actor follows the rendered ground")
	_check(not view._resources.is_empty(), "The view loads ground resources")
	for cell: Vector2i in view._resources:
		var node: Node3D = view._resources[cell].node
		_check(node.position.is_equal_approx(view._ground(Vector2(cell))), "Resource base at %s" % cell)

	_verify_grass(world, view, terrain)
	_verify_foundation(terrain)
	await _verify_mesh_queries(view, terrain)
	terrain.set_climate(0.54, 0.71, true, false)
	for material: ShaderMaterial in [terrain._ground_material, terrain._water_material, terrain._cover_material, terrain._grass_material]:
		_check(is_zero_approx(material.get_shader_parameter("wind")), "Reduced motion stops terrain animation")
		_check(is_equal_approx(material.get_shader_parameter("rain"), 0.54)
			and is_equal_approx(material.get_shader_parameter("snow"), 0.71), "Reduced motion keeps precipitation on surfaces")
	view.queue_free()
	await process_frame
	await _verify_shaping_ahead()
	_verify_ridge_targets()
	await process_frame
	_verify_wide_viewport(world)
	await process_frame
	if _passed:
		print("TERRAIN_RELIEF_OK seamless chunks, shore depth, mesh projection, grounded and occluded objects, reversible foundations, ultrawide camera")
	quit(0 if _passed else 1)

func _verify_shaping_ahead() -> void:
	var world := World.new(1848)
	var view := ViewScene.instantiate()
	root.add_child(view)
	view.setup(world)
	view.set_process(false)
	view._zoom = 8.0
	# Far enough from the border, because nobody builds on the hills behind it.
	view.snap_focus(Vector2(4, 24))
	var terrain: Land = view._terrain
	var ring: Rect2i = terrain._visible_chunks.grow(1)
	# A foundation laid while the worker runs must not leave a stale chunk behind.
	terrain._process(0.0)
	var busy: Vector2i = terrain._job.at
	var plot := busy * World.CHUNK_SIZE + Vector2i.ONE * (World.CHUNK_SIZE >> 1)
	_check(world.contains_cell(plot), "The busy chunk lies on the map")
	terrain.set_footprints({plot: "test"})
	for attempt in 2000:
		if terrain._chunks.size() == ring.get_area():
			break
		await process_frame
	_check(terrain._chunks.size() == ring.get_area(), "Land around the view is prepared in advance")
	_check(is_zero_approx(terrain.height_at(Vector2(plot))), "Prepared land includes the new foundation")
	var reference := World.new(1848)
	for key: Vector2i in terrain._chunks:
		_check(terrain._chunks[key].visible == terrain._visible_chunks.has_point(key), "Prepared land stays hidden until needed")
		var record: Dictionary = world.get_chunk(key)
		var expected: Dictionary = reference.get_chunk(key)
		_check(record.terrain == expected.terrain and record.resources == expected.resources,
			"The worker and the world agree on chunk %s" % key)
		var bed: PackedFloat32Array = terrain._beds[key]
		var prepared: Mesh = terrain._chunks[key].mesh
		var again: MeshInstance3D = terrain._create_chunk(key)
		var same: bool = terrain._beds[key] == bed and again.mesh.get_surface_count() == prepared.get_surface_count()
		for index in (prepared.get_surface_count() if same else 0):
			same = same and prepared.surface_get_arrays(index)[Mesh.ARRAY_VERTEX] == again.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
		_check(same, "Prepared chunk %s matches one built at once" % key)
		terrain.remove_child(again)
		again.free()
	_verify_seams(terrain)
	terrain.set_footprints({})
	# Leaving the world while the worker runs must not crash.
	view.snap_focus(Vector2(40, -5))
	terrain._process(0.0)
	view.queue_free()
	await process_frame

func _verify_wide_viewport(world: RefCounted) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(3840, 1080)
	root.add_child(viewport)
	var view := ViewScene.instantiate()
	viewport.add_child(view)
	view.setup(world)
	view.set_process(false)
	view._zoom = 26.0
	view.camera.size = view._zoom
	var terrain: Land = view._terrain
	for focus: Vector2 in [Vector2(32, 8), Vector2(36, 8), Vector2(56, 8)]:
		view.snap_focus(focus)
		var covered := true
		for x in 32:
			for y in 16:
				var screen := Vector2(x + 0.5, y + 0.5) / Vector2(32, 16) * Vector2(viewport.size)
				var hit: Variant = terrain.intersect_ray(view.camera.project_ray_origin(screen), view.camera.project_ray_normal(screen))
				covered = covered and hit is Vector3 and terrain._visible_chunks.has_point(
					terrain._chunk_at(Vector2(hit.x, hit.z)))
		_check(covered, "The ultrawide viewport is covered by visible terrain at %s" % focus)
	var cached_hidden := 0
	for chunk: Vector2i in terrain._beds:
		if terrain._visible_chunks.has_point(chunk):
			continue
		cached_hidden += 1
		var point := Vector2(chunk * World.CHUNK_SIZE + Vector2i.ONE * (World.CHUNK_SIZE >> 1))
		_check(terrain.intersect_ray(Vector3(point.x, 10.0, point.y), Vector3.DOWN) == null,
			"Hidden cached terrain is excluded from picking")
	_check(cached_hidden > 0, "Scrolling retains hidden terrain for reuse")
	viewport.queue_free()

func _verify_seams(terrain: Land) -> void:
	var edge_count := 0
	for key: Vector2i in terrain._beds:
		var bed: PackedFloat32Array = terrain._beds[key]
		for offset: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if not terrain._beds.has(key + offset):
				continue
			var neighbor: PackedFloat32Array = terrain._beds[key + offset]
			var across := 1 if offset == Vector2i.RIGHT else Land.PAD
			var along := Land.PAD if offset == Vector2i.RIGHT else 1
			for index in Land.N:
				for padding in 3:
					var sample := (index + 1) * along + padding * across
					if not is_equal_approx(bed[sample + (Land.N - 1) * across], neighbor[sample]):
						_check(false, "Chunk edge heights and normal samples differ at %s" % key)
						return
			edge_count += 1
	_check(edge_count > 2, "At least three chunk edges were checked")

func _verify_water_cells(world: RefCounted, terrain: Land) -> void:
	var pond := 0
	var peak := 0.0
	for key: Vector2i in terrain._beds:
		for z in Land.CHUNK_SIZE:
			for x in Land.CHUNK_SIZE:
				var cell := key * Land.CHUNK_SIZE + Vector2i(x, z)
				if not world.contains_cell(cell):
					continue
				var height := terrain.height_at(Vector2(cell))
				var water := is_equal_approx(height, World.WATER_SURFACE_Y)
				if water != world.is_swimmable(cell):
					_check(false, "Visible water height at cell %s disagrees with the original grid" % cell)
					return
				if water and world.starter_pond(cell):
					pond += 1
				elif world.is_walkable(cell):
					peak = maxf(peak, height)
	_check(pond == 15 and peak > 0.12, "Starter pond and hills remain distinguishable")

func _verify_grass(world: RefCounted, view: Node3D, terrain: Land) -> void:
	var trees := {}
	for cell: Vector2i in view._resources:
		if view._resources[cell].source == "wood":
			trees[snappedf(view._resources[cell].node.scale.x, 0.01)] = true
	_check(trees.size() > 3, "Trees differ in size")
	view.set_display_preferences("high", false, "E")
	while not terrain._grass_queue.is_empty():
		terrain._process(0.0)
	var tufts := 0
	for key: Vector2i in terrain._chunks:
		for field in Land._meadow(terrain._chunks[key]):
			var buffer := field.multimesh.buffer
			tufts += field.multimesh.instance_count
			for index in range(0, buffer.size(), 16):
				var local := Vector2(buffer[index + 3], buffer[index + 11])
				var point := local + Vector2(key * Land.CHUNK_SIZE)
				var source: String = world.resource_at(Vector2i(point.round()))
				if world.is_swimmable(Vector2i(point.round())) or source not in ["", "wood"] \
						or absf(terrain.height_at(point) - buffer[index + 7]) > 0.02:
					_check(false, "Misplaced grass at %s" % point)
					return
	_check(tufts > 500, "Meadows have grass")
	_verify_undergrowth(world, terrain)
	_verify_crossing(terrain)
	_verify_boulders(terrain._models)
	for quality: String in ["medium", "low"]:
		view.set_display_preferences(quality, false, "E")
		var share: float = Land.GRASS_SHARE[Detail.LEVELS[quality].grass]
		for zoom: float in [30.0, 10.0]:
			terrain.set_zoom(zoom)
			var left := share * (Land.THINNED_SHARE if zoom > Land.THINNING.y else 1.0)
			for chunk: MeshInstance3D in terrain._chunks.values():
				for field in Land._meadow(chunk):
					_check(field.visible == (share > 0.0) and absf(field.multimesh.visible_instance_count
						- field.multimesh.instance_count * left) <= 1.0 + share * field.multimesh.instance_count / Land.GRASS_PER_CELL,
						"Grass amount follows quality and zoom: " + quality)
	view.set_display_preferences("high", false, "E")

# A lone road cell is not drawn as a track, so plants may grow there.
func _is_track(world: RefCounted, cell: Vector2i) -> bool:
	return world.terrain(cell) == "plain" and world._is_road(cell) \
		and (world._is_road(cell + Vector2i.RIGHT) and world._is_road(cell + Vector2i.LEFT)
			or world._is_road(cell + Vector2i.UP) and world._is_road(cell + Vector2i.DOWN))

func _verify_undergrowth(world: RefCounted, terrain: Land) -> void:
	var kinds := {}
	for key: Vector2i in terrain._chunks:
		for field: MultiMeshInstance3D in terrain._chunks[key].find_children("Plants_*", "MultiMeshInstance3D", false, false):
			kinds[str(field.name)] = true
			var buffer := field.multimesh.buffer
			for index in range(0, buffer.size(), 12):
				var point := Vector2(buffer[index + 3], buffer[index + 11]) + Vector2(key * Land.CHUNK_SIZE)
				var cell := Vector2i(point.round())
				if EDGES.has(str(field.name)):
					var over := buffer[index + 7] + 0.012 - Land.WATER_LEVEL
					var edge: Vector2 = EDGES[str(field.name)]
					if over < edge.x - 0.001 or over > edge.y + 0.001 or _is_track(world, cell) or not world.resource_at(cell).is_empty():
						_check(false, "%s grows off the edge of the water at %s" % [field.name, point])
						return
					continue
				if world.is_swimmable(cell) or _is_track(world, cell) \
						or world.resource_at(cell) not in ["", "wood"] or absf(terrain.height_at(point) - buffer[index + 7]) > 0.02:
					_check(false, "Misplaced undergrowth at %s" % point)
					return
				if str(field.name) not in ["Plants_fallen_log", "Plants_old_log"]:
					continue
				var along := Vector3(buffer[index], buffer[index + 4], buffer[index + 8]) * Land.LOG_HALF
				for side: float in [-1.0, 1.0]:
					var end := point + Vector2(along.x, along.z) * side
					var under := Vector2i(end.round())
					if world.is_swimmable(under) or _is_track(world, under) or not world.resource_at(under).is_empty() \
							or absf(terrain.height_at(end) - buffer[index + 7] - along.y * side) > 0.15:
						_check(false, "A fallen trunk lies badly at %s" % end)
						return
	_check(kinds.size() == Land.UNDERGROWTH.size(), "Every kind of undergrowth grows somewhere")

func _verify_boulders(models: RefCounted) -> void:
	var shapes := {}
	for id: String in Models.VARIANTS.rock:
		var size: Vector3 = models.scenery_mesh(id).get_aabb().size
		shapes[size.snappedf(0.01)] = true
		_check(maxf(size.x, size.z) <= 1.3 and size.y >= 0.4 and size.y <= 1.05, "%s fills its cell and no more: %s" % [id, size])
	_check(shapes.size() == Models.VARIANTS.rock.size(), "Every boulder has a shape of its own")

## A new ford or bridge clears the plants out of its water.
func _verify_crossing(terrain: Land) -> void:
	var world := World.new(1848)
	var origin := Vector2i.ZERO
	var fields := terrain._fields(origin, world, {})
	var bed: PackedFloat32Array = terrain._beds[Vector2i.ZERO]
	var shallows: Dictionary[Vector2i, bool] = {}
	var found := false
	for open: bool in [true, false]:
		var buffers := terrain._plant_buffers(origin, bed, fields, {}, world)
		for id: String in ["cattails", "river_stones"]:
			for index in range(0, buffers[id].size(), 12):
				var cell := Vector2i(Vector2(buffers[id][index + 3], buffers[id][index + 11]).round())
				if open:
					found = true
					shallows[cell] = true
				elif shallows.has(cell):
					_check(false, "Plants stand in a ford at %s" % cell)
					return
		if open:
			world.set_river(world.channels(), shallows)
	_check(found, "The first chunk has a shore")

func _verify_foundation(terrain: Land) -> void:
	var footprint := {Vector2i(15, 2): "test", Vector2i(16, 2): "test"}
	var points := [Vector2(14.55, 1.79), Vector2(15, 2), Vector2(15.50, 2.25), Vector2(16.42, 2.45),
		Vector2(14.1, 2.0), Vector2(17.4, 2.0)]
	var natural_heights: Array[float] = []
	for point: Vector2 in points:
		natural_heights.append(terrain.height_at(point))
	_check(terrain.set_footprints(footprint), "First structural footprint updates the terrain")
	for index in range(4):
		_check(is_zero_approx(terrain.height_at(points[index])), "Continuous flat foundation at %s" % points[index])
	_verify_seams(terrain)
	_check(not terrain.set_footprints(footprint), "Unchanged footprints reuse the existing meshes")
	_check(terrain.set_footprints({}), "Removing the footprint rebuilds affected meshes")
	_verify_seams(terrain)
	for index in points.size():
		_check(is_equal_approx(terrain.height_at(points[index]), natural_heights[index]),
			"Removing a foundation restores land at %s" % points[index])

func _verify_mesh_queries(view: Node3D, terrain: Land) -> void:
	# Build test-only physics shapes from the rendered meshes, excluding grass.
	var fixture := Node3D.new()
	root.add_child(fixture)
	for key: Vector2i in [Vector2i(0, -1), Vector2i.ZERO, Vector2i(1, 0), Vector2i(1, -1)]:
		var chunk: MeshInstance3D = terrain._chunks.get(key)
		if chunk == null:
			_check(false, "Rendered chunk missing at %s" % key)
			continue
		var source: ArrayMesh = chunk.mesh
		var mesh := ArrayMesh.new()
		for index in source.get_surface_count():
			var material := source.surface_get_material(index) as ShaderMaterial
			if material != null and not material.get_shader_parameter("ground_cover"):
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(index))
		var body := StaticBody3D.new()
		body.collision_layer = SURFACE_MASK
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		var shape := mesh.create_trimesh_shape()
		shape.backface_collision = true
		collision.shape = shape
		body.add_child(collision)
		fixture.add_child(body)
		body.global_transform = chunk.global_transform
	await physics_frame
	await physics_frame
	var space := fixture.get_world_3d().direct_space_state
	var water_samples := 0
	var land_samples := 0
	for y in range(-12, 4):
		for x in range(0, 11):
			var point := Vector2(float(x) + 0.37, float(y) + 0.18)
			var base := Vector3(point.x, terrain.height_at(point), point.y)
			var top := Vector3(point.x, 6.0, point.y)
			var vertical_hit: Variant = _physics_hit(space, top, Vector3.DOWN)
			_check(vertical_hit is Vector3 and vertical_hit.distance_to(base) < 0.002, "Mesh and height disagree at %s" % point)
			if is_equal_approx(base.y, World.WATER_SURFACE_Y):
				water_samples += 1
			else:
				land_samples += 1
			var screen: Vector2 = view.camera.unproject_position(base)
			var origin: Vector3 = view.camera.project_ray_origin(screen)
			var direction: Vector3 = view.camera.project_ray_normal(screen)
			var actual: Variant = _physics_hit(space, origin, direction)
			if actual is Vector3:
				_check(view.pick_map(screen).distance_to(Vector2(actual.x, actual.z)) < 0.01,
					"Cursor did not hit the first rendered triangle at %s" % point)
	_check(water_samples > 10 and land_samples > 10, "The projection fixture includes both land and water")
	for x: float in [15.48, 15.52, 16.02]:
		var point := Vector2(x, 2.13)
		var origin := Vector3(point.x, 4.0, point.y)
		var hit: Variant = _physics_hit(space, origin, Vector3.DOWN)
		_check(hit is Vector3 and hit.distance_to(view._ground(point)) < 0.002,
			"Rendered neighbor disagrees with seam height at %s" % point)
	# Exact grid and diagonal edges need the same cursor result as nearby points.
	for point: Vector2 in [Vector2(-2.87, -2.63), Vector2(-1.47, -7.53), Vector2(10.43, -12.43),
			Vector2(15.5, 2.13), Vector2(15.5, -0.5), Vector2(0.5, -0.5)]:
		var ground: Vector3 = view._ground(point)
		var vertical: Variant = terrain.intersect_ray(ground + Vector3.UP * 4.0, Vector3.DOWN)
		_check(vertical is Vector3 and vertical.distance_to(ground) < 0.002, "Vertical ray missed a triangle edge at %s" % point)
		var screen: Vector2 = view.camera.unproject_position(ground)
		_check(view.pick_map(screen).distance_to(point) < 0.01, "Cursor ray missed a triangle edge at %s" % point)
	fixture.queue_free()

func _verify_ridge_targets() -> void:
	var view := ViewScene.instantiate()
	root.add_child(view)
	view.setup(RidgeWorld.new(1848))
	view.set_process(false)
	view._zoom = 15.0
	view.snap_focus(Vector2.ZERO)
	var camera: Camera3D = view.camera
	var point := Vector2(3.0, -5.0)
	var ground: Vector3 = view._ground(point)
	var screen := camera.unproject_position(ground + Vector3.UP * 0.51)
	var front: Vector2 = view.pick_map(screen)
	_check(front.distance_to(point) > 1.0, "The ridge is between the camera and fixture actor")
	var frame := {"settlement_owner": "p", "players": {"p": {"x": 7.0, "y": 6.0}},
		"bandits": {"raider": {"x": point.x, "y": point.y}}}
	view.set_snapshot(frame, "p")
	_check(view._entities.has("bandits:raider") and view.picks.bandit_at_point(front).is_empty(),
		"Ridge occludes the raider's target")
	frame.bandits = {}
	frame.npcs = {"worker": {"x": point.x, "y": point.y, "owner": "p", "role": "idle"}}
	frame.resident_book = {"altar": Vector2i(point), "available": true}
	view.set_snapshot(frame, "p")
	_check(view._entities.has("npcs:worker") and view.picks.resident_under_cursor(screen, {"worker": {}}).is_empty(),
		"Ridge occludes the resident's target")
	var book: Node3D = view._book
	var book_screen := camera.unproject_position(book.global_position + Vector3.UP * 0.30)
	_check(book.is_visible_in_tree() and not view.book_at_screen_point(book_screen),
		"Ridge occludes the ledger click target")
	view.queue_free()

func _physics_hit(space: PhysicsDirectSpaceState3D, origin: Vector3, direction: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 100.0, SURFACE_MASK)
	query.hit_back_faces = true
	return space.intersect_ray(query).get("position")
