extends Node3D

## Chunks around new buildings have taken their shape. What stands on them has to be placed again.
signal renewed

const World = preload("res://scripts/world_system.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const EdgeHills = preload("res://scripts/edge_hills.gd")
const TERRAIN_SHADER = preload("res://GraphicsOverhaul/Terrain/overhaul_ground.gdshader")
const WATER_SHADER = preload("res://GraphicsOverhaul/Terrain/overhaul_water.gdshader")
const GRASS_SHADER = preload("res://GraphicsOverhaul/Vegetation/overhaul_grass.gdshader")
const MATTER_SHADER = preload("res://art/nature/matter.gdshader")
const GROUND_COLOR = preload("res://art/nature/ground_color.jpg")
const GROUND_NORMAL = preload("res://art/nature/ground_normal.jpg")
const WAVES = preload("res://art/nature/water_waves.png")
## About the time a running hero needs for one cell.
const FOG_SECONDS := 0.2
const CHUNK_SIZE := World.CHUNK_SIZE
const WATER_LEVEL := World.WATER_SURFACE_Y
const SUB := 4
const STEP := 1.0 / SUB
const N := CHUNK_SIZE * SUB + 1
const PAD := N + 2
const MARGIN := 3
## Share of the usual depth that a puddle keeps. Clear shallow water shows the legs of those who stand in it.
const PUDDLE_BED := 0.5
const SIDE := CHUNK_SIZE + 2 * MARGIN + 1
const HALF := Vector2(0.5, 0.5)
const MAX_RELIEF_HEIGHT := 4.0
const GRASS_PER_CELL := 14
## Steps between the passes over a cell. They fill it evenly after any number of passes.
const GRASS_STEP := Vector2(0.754878, 0.569840)
const BENT_BLADES := 7
const SHORT_BLADES := 9
# Keep in step with ICE_SIDE in overhaul_water.gdshader.
const ICE_SIDE := 64
const UNDERGROWTH := ["fern", "bush", "shrub", "nettle", "sapling", "flowers", "tall_grass", "pebbles", "old_stump", "fallen_log", "old_log",
	"cattails", "river_stones"]
## Undergrowth that is tall or heavy enough for its shadow to show.
const SHADED := ["bush", "shrub", "sapling", "old_stump", "fallen_log", "old_log", "cattails"]
## Heights over the water where washed stones lie and where cattail grows. It stands in the shallows and on the wet edge.
const STONY_EDGE := Vector2(-0.07, 0.06)
const REEDY_EDGE := Vector2(-0.13, 0.03)
## Half the length of a fallen trunk in cells, and how far the ground under it may bulge.
const LOG_HALF := 0.85
const LOG_BULGE := 0.06
## Directions that a trunk tries before it gives the place up.
const LOG_ATTEMPTS := 5
## Open pits. The rows of points around the middle of the cell go down, and the model of the pit lines the hole.
const PIT_DEPTH := 0.80
## How deep somebody in the pit stands, and how far from the middle its walls begin and end.
const PIT_FLOOR := 0.50
const PIT_WALL := Vector2(0.30, 0.46)
const GRASS_SHARE := {"high": 1.0, "medium": 0.5, "off": 0.0}
## The meadow of a chunk is cut into squares of this many cells, so the processor drops the squares outside the picture.
const GRASS_PATCH := 8
## Height of the picture in cells where the grass starts to thin out, where it stops, and the share that is left.
const THINNING := Vector2(14.0, 26.0)
const THINNED_SHARE := 0.6

var _beds: Dictionary[Vector2i, PackedFloat32Array] = {}
var _bed_versions: Dictionary[Vector2i, int] = {}
var _bed_serial := 0
var _pads: Dictionary = {}
var _leaning: Dictionary[Vector2i, bool] = {}
var _dug: Dictionary[Vector2i, bool] = {}
var _relief := FastNoiseLite.new()
var _warp := FastNoiseLite.new()
var _crag := FastNoiseLite.new()
var _indices := PackedInt32Array()
# The same square with fewer triangles, by the ring of chunks behind the border.
var _coarse: Dictionary[int, PackedInt32Array] = {}

var _world: RefCounted
var _noise := FastNoiseLite.new()
var _ground_material: ShaderMaterial
var _water_material: ShaderMaterial
var _cover_material: ShaderMaterial
var _grass_material: ShaderMaterial
var _grass_mesh: ArrayMesh
# Materials of other nodes that follow the fog of war and the weather.
var _surfaces: Array[ShaderMaterial] = []
# Mesh and material of every decorative plant.
var _plants: Dictionary[String, Array] = {}
var _grass_share := 1.0
# Share of the tufts that a wide view still draws. The camera has no perspective, so zoom counts here and not distance.
var _zoom_share := 1.0
var _grass_queue: Array[Vector2i] = []
var _weather_amount := Vector3.ZERO
var _reduced_motion := false
var _ice_amount := 0.0
var _ice_damage := {}
var _ice_marks: ImageTexture
var _low_detail := false
var _chunks: Dictionary[Vector2i, MeshInstance3D] = {}
var _visible_chunks := Rect2i()
# Land just outside the view, shaped one chunk at a time on a worker thread.
var _ahead: Array[Vector2i] = []
var _job: Dictionary = {}
# Shown chunks that wait for the same worker, because something was built on them or taken down.
var _stale: Array[Vector2i] = []
# The worker generates cells in its own copy of the world, because the world caches what it reads.
var _scout: RefCounted
var _job_id := -1
# Extra relief from GraphicsOverhaul/Terrain/hills.gd. Null keeps the land as it is.
var _hills: RefCounted
# Hills behind the border. Null for the old worlds without one.
var _edge: EdgeHills
# Mesh of every tree and boulder that stands on them.
var _edge_meshes: Dictionary[String, Mesh] = {}
## No ground in the view is higher than this.
var _ceiling := MAX_RELIEF_HEIGHT
var _models: RefCounted
var _fog_mask: Texture2D
var _fog_next: Texture2D
var _fog_area := Rect2()
var _fog_turn := 1.0


func setup(world: RefCounted) -> void:
	_finish_job(false)
	_ahead.clear()
	_world = world
	_scout = world.get_script().new(int(world.get("_world_seed")), int(world.layout_revision))
	_scout.follow(world)
	for chunk: MeshInstance3D in _chunks.values():
		remove_child(chunk)
		chunk.queue_free()
	_chunks.clear()
	_beds.clear()
	_bed_versions.clear()
	_pads = {}
	_stale.clear()
	_grass_queue.clear()
	if _indices.is_empty():
		for z in N - 1:
			for x in N - 1:
				var i := z * N + x
				_indices.append_array(PackedInt32Array([i, i + 1, i + N, i + N, i + 1, i + N + 1]))
		_coarse = {1: _thinned(2), 2: _thinned(4)}
	_visible_chunks = Rect2i()
	_noise.seed = int(world.get("_world_seed"))
	_noise.frequency = 0.31
	_noise.fractal_octaves = 2
	_relief.seed = _noise.seed ^ 931
	_relief.frequency = 0.066
	_relief.fractal_octaves = 3
	_warp.seed = _noise.seed ^ 257
	_warp.frequency = 0.56
	_warp.fractal_octaves = 2
	_crag.seed = _noise.seed ^ 613
	_crag.frequency = 0.19
	_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_crag.fractal_octaves = 3
	_edge = null
	var bounds: Rect2i = world.map_bounds()
	if bounds.has_area():
		_edge = EdgeHills.new()
		_edge.setup(world)
	_ground_material = _material(0.94)
	_water_material = _landscape(WATER_SHADER)
	_water_material.set_shader_parameter("waves", WAVES)
	# Selection rings and previews are transparent too and must stay on top of the water.
	_water_material.render_priority = -1
	_grass_material = _landscape(GRASS_SHADER)
	_grass_mesh = null
	_cover_material = _material(0.9)
	_cover_material.set_shader_parameter("ground_cover", true)
	_fog_mask = null
	_fog_next = null
	_fog_turn = 1.0
	_weather_amount = Vector3.ZERO
	_ice_amount = 0.0
	_ice_damage = {}
	_reduced_motion = false
	_low_detail = false

func _materials() -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = [_ground_material, _water_material, _cover_material, _grass_material]
	materials.append_array(_surfaces)
	for plant: Array in _plants.values():
		if plant[1].shader != MATTER_SHADER:
			materials.append(plant[1])
	return materials

func add_surface(material: ShaderMaterial) -> void:
	material.set_shader_parameter("fields", preload("res://art/valley_fields.png"))
	_surfaces.append(material)

func set_undergrowth(models: RefCounted) -> void:
	_models = models
	for id: String in UNDERGROWTH:
		_plants[id] = models.undergrowth(id)
	for id: String in EdgeHills.TREES + EdgeHills.BOULDERS:
		_edge_meshes[id] = models.scenery_mesh(id)

func set_quality(grass: String, reflections: bool) -> void:
	_water_material.set_shader_parameter(&"reflections", reflections)
	_grass_share = GRASS_SHARE.get(grass, 1.0)
	for coordinate: Vector2i in _chunks:
		var fields := _meadow(_chunks[coordinate])
		if not fields.is_empty():
			for field in fields:
				_show_grass(field, _zoom_share)
			for plants in _chunks[coordinate].find_children("Plants_*", "MultiMeshInstance3D", false, false):
				_show_grass(plants)
		elif _grass_share > 0.0 and coordinate not in _grass_queue:
			_grass_queue.append(coordinate)

## Tufts become smaller than a few pixels in a wide view, and fewer of them cover the ground as well.
func set_zoom(extent: float) -> void:
	# Whole passes over the meadow, so the grass does not change with every frame of a zoom.
	var share := lerpf(1.0, THINNED_SHARE, clampf(inverse_lerp(THINNING.x, THINNING.y, extent), 0.0, 1.0))
	share = ceilf(share * GRASS_PER_CELL) / GRASS_PER_CELL
	if share == _zoom_share:
		return
	_zoom_share = share
	for chunk: MeshInstance3D in _chunks.values():
		for field in _meadow(chunk):
			_show_grass(field, _zoom_share)

static func _meadow(chunk: MeshInstance3D) -> Array[MultiMeshInstance3D]:
	var fields: Array[MultiMeshInstance3D] = []
	fields.assign(chunk.find_children("Grass*", "MultiMeshInstance3D", false, false))
	return fields

func _exit_tree() -> void:
	_finish_job(false)

func _process(delta: float) -> void:
	_fade_fog(delta)
	_shape_ahead()
	# One chunk per frame keeps scrolling smooth.
	while not _grass_queue.is_empty():
		var coordinate: Vector2i = _grass_queue.pop_front()
		if _chunks.has(coordinate) and _grass_share > 0.0:
			_plant_grass(coordinate)
			return

func set_climate(wet: float, snow: float, reduced: bool, low: bool, autumn := 0.0) -> void:
	var amount := Vector3(wet, snow, autumn)
	if amount.is_equal_approx(_weather_amount) and reduced == _reduced_motion and low == _low_detail:
		return
	_weather_amount = amount
	_reduced_motion = reduced
	_low_detail = low
	for material: ShaderMaterial in _materials():
		material.set_shader_parameter("rain", wet)
		material.set_shader_parameter("snow", snow)
		material.set_shader_parameter("autumn", autumn)
		material.set_shader_parameter("wind", 0.0 if reduced else 1.0)
		material.set_shader_parameter("detail", not low)

func set_wake(rings: PackedVector4Array) -> void:
	var live := 0
	for index in rings.size():
		if rings[index].w > 0.0:
			live = index + 1
	_water_material.set_shader_parameter("wake", rings)
	_water_material.set_shader_parameter("wake_count", live)

## Shows where people have trodden the grass down. The mask covers a square with its corner in the given cell.
func set_trodden(mask: Texture2D, origin: Vector2, size: float) -> void:
	for material: ShaderMaterial in _materials():
		material.set_shader_parameter("trodden_mask", mask)
		material.set_shader_parameter("trodden_origin", origin)
		material.set_shader_parameter("trodden_size", size)

## Thickness of the ice and the damage of its cells, both from 0 to 1.
func set_ice(amount: float, damage: Dictionary, center: Vector2) -> void:
	if amount != _ice_amount:
		_ice_amount = amount
		_water_material.set_shader_parameter("ice", amount)
	if damage == _ice_damage:
		return
	_ice_damage = damage.duplicate()
	_water_material.set_shader_parameter("has_ice_damage", not damage.is_empty())
	if damage.is_empty():
		return
	var origin := Vector2i(center.round()) - Vector2i.ONE * (ICE_SIDE >> 1)
	var marks := Image.create_empty(ICE_SIDE, ICE_SIDE, false, Image.FORMAT_RG8)
	for cell: Vector2i in damage:
		var at := cell - origin
		if at.x >= 0 and at.y >= 0 and at.x < ICE_SIDE and at.y < ICE_SIDE:
			marks.set_pixelv(at, Color(minf(1.0, damage[cell]), float(damage[cell] >= 1.0), 0.0))
	if _ice_marks == null:
		_ice_marks = ImageTexture.create_from_image(marks)
	else:
		_ice_marks.update(marks)
	_water_material.set_shader_parameter("ice_marks", _ice_marks)
	_water_material.set_shader_parameter("ice_origin", Vector2(origin))

## The land brightens and darkens over a moment, so the edge glides along with the hero and does not jump by cells.
func set_visibility(fog: Fog) -> void:
	var area := Rect2(fog.bounds)
	if fog.texture == null or _fog_mask == null or area != _fog_area:
		_fog_next = null
		_fog_mask = fog.texture
		_fog_area = area
		_fog_turn = 1.0
		_show_fog({&"fog_enabled": fog.texture != null, &"visibility_mask": fog.texture, &"visibility_before": fog.texture,
			&"fog_turn": 1.0, &"fog_origin": area.position, &"fog_size": area.size if area.has_area() else Vector2.ONE})
	elif _fog_turn < 1.0:
		# The running change ends first. The newest mask replaces any that is still waiting.
		_fog_next = fog.texture
	else:
		_turn_fog(fog.texture)

func _turn_fog(mask: Texture2D) -> void:
	_show_fog({&"visibility_before": _fog_mask, &"visibility_mask": mask, &"fog_turn": 0.0})
	_fog_mask = mask
	_fog_next = null
	_fog_turn = 0.0

func _fade_fog(delta: float) -> void:
	if _fog_turn >= 1.0:
		return
	_fog_turn = minf(1.0, _fog_turn + delta / FOG_SECONDS)
	if _fog_turn >= 1.0 and _fog_next != null:
		_turn_fog(_fog_next)
	else:
		_show_fog({&"fog_turn": _fog_turn})

func _show_fog(values: Dictionary) -> void:
	for material: ShaderMaterial in _materials():
		for key: StringName in values:
			material.set_shader_parameter(key, values[key])
	if _models != null:
		_models.set_fog(values)

## lean: how far the picture of the ground moves for every meter of its height.
func recenter(minimum: Vector2, maximum: Vector2, lean := Vector2.ZERO) -> bool:
	if _world == null or not minimum.is_finite() or not maximum.is_finite():
		return false
	_ceiling = MAX_RELIEF_HEIGHT
	if _edge != null:
		# High ground shows from farther away, but only on the side of the camera.
		var extra := lean * (EdgeHills.CEILING - MAX_RELIEF_HEIGHT)
		var farthest := maximum + extra.max(Vector2.ZERO)
		var nearest := minimum + extra.min(Vector2.ZERO)
		if _edge.beyond(nearest) > 0.0 or _edge.beyond(farthest) > 0.0:
			_ceiling = EdgeHills.CEILING
			minimum = nearest
			maximum = farthest
	var first := _chunk_at(minimum)
	var last := _chunk_at(maximum)
	var visible := Rect2i(first, last - first + Vector2i.ONE)
	if visible == _visible_chunks:
		return false
	_visible_chunks = visible
	# Keep the previous row just outside the view so crossing a chunk edge does not rebuild it.
	var retained := visible.grow(1)
	for coordinate: Vector2i in _chunks.keys():
		var existing: MeshInstance3D = _chunks[coordinate]
		if retained.has_point(coordinate):
			existing.visible = visible.has_point(coordinate)
		else:
			remove_child(existing)
			existing.queue_free()
			_chunks.erase(coordinate)
			_beds.erase(coordinate)
			_bed_versions.erase(coordinate)
	_ahead.clear()
	for z in range(retained.position.y, retained.end.y):
		for x in range(retained.position.x, retained.end.x):
			var coordinate := Vector2i(x, z)
			if _chunks.has(coordinate):
				continue
			if not visible.has_point(coordinate):
				_ahead.append(coordinate)
				continue
			if _job_id >= 0 and _job.at == coordinate:
				_finish_job()
			if not _chunks.has(coordinate):
				_chunks[coordinate] = _create_chunk(coordinate)
	return true

# Shaping a chunk takes longer than a frame, so the next row is prepared before the player reaches it.
func _shape_ahead() -> void:
	if _job_id >= 0:
		if WorkerThreadPool.is_task_completed(_job_id):
			_finish_job()
		return
	while not _stale.is_empty():
		var coordinate: Vector2i = _stale.pop_front()
		if _chunks.has(coordinate):
			_job = _chunk_job(coordinate, _scout)
			_job_id = WorkerThreadPool.add_task(_shape_chunk.bind(_job, _grass_share > 0.0), false, "Shape terrain")
			return
	while not _ahead.is_empty():
		var coordinate: Vector2i = _ahead.pop_front()
		if _chunks.has(coordinate):
			continue
		_job = _chunk_job(coordinate, _scout)
		_job_id = WorkerThreadPool.add_task(_shape_chunk.bind(_job, _grass_share > 0.0), false, "Shape terrain")
		return

func _finish_job(keep := true) -> void:
	if _job_id < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_job_id)
	_job_id = -1
	var job := _job
	_job = {}
	for chunk: Vector2i in job.records:
		_world.adopt_chunk(chunk, job.records[chunk])
	var coordinate: Vector2i = job.at
	if keep and _chunks.has(coordinate) and coordinate not in _stale:
		var previous := _chunks[coordinate]
		var shown := previous.visible
		remove_child(previous)
		previous.queue_free()
		_grass_queue.erase(coordinate)
		_chunks[coordinate] = _place_chunk(job)
		_chunks[coordinate].visible = shown
		renewed.emit()
	elif keep and not _chunks.has(coordinate) and _visible_chunks.grow(1).has_point(coordinate):
		_chunks[coordinate] = _place_chunk(job)
		_chunks[coordinate].visible = _visible_chunks.has_point(coordinate)


func _material(roughness: float) -> ShaderMaterial:
	var material := _landscape(TERRAIN_SHADER)
	material.set_shader_parameter("surface_roughness", roughness)
	material.set_shader_parameter("layer_color", GROUND_COLOR)
	material.set_shader_parameter("layer_shape", GROUND_NORMAL)
	return material

func _landscape(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("fields", preload("res://art/valley_fields.png"))
	return material


# Terrain records include a halo so adjoining chunks evaluate equal heights and normals.
func _fields(origin: Vector2i, world: RefCounted, records: Dictionary) -> Array[PackedColorArray]:
	var fields := PackedColorArray()
	var details := PackedColorArray()
	fields.resize(SIDE * SIDE)
	details.resize(SIDE * SIDE)
	for z in SIDE:
		for x in SIDE:
			var cell := origin + Vector2i(x - MARGIN, z - MARGIN)
			var chunk: Vector2i = world.chunk_coord(cell)
			if not records.has(chunk):
				records[chunk] = world.get_chunk(chunk)
			var record: Dictionary = records[chunk]
			var index := posmod(cell.y, CHUNK_SIZE) * CHUNK_SIZE + posmod(cell.x, CHUNK_SIZE)
			var tile := int(record.terrain[index])
			var deposit := int(record.resources[index])
			var road: bool = tile == World.Tile.PLAIN and world._is_road(cell)
			var horizontal: bool = road and world._is_road(cell + Vector2i.RIGHT) and world._is_road(cell + Vector2i.LEFT)
			var vertical: bool = road and world._is_road(cell + Vector2i.UP) and world._is_road(cell + Vector2i.DOWN)
			var sample := z * SIDE + x
			if _edge != null and not world.contains_cell(cell):
				# The rules call all of this the sea. People see other land there.
				fields[sample] = Color(float(_edge.is_river(cell)), 0.0, 1.0, 0.8 * _edge.wood(Vector2(cell)))
				continue
			fields[sample] = Color(float(tile in [World.Tile.WATER, World.Tile.RIVER]),
				float(tile == World.Tile.MOUNTAIN), float(tile == World.Tile.HILL),
				float(tile == World.Tile.FOREST) + 0.58 * float(tile == World.Tile.SWAMP))
			details[sample] = Color(float(horizontal), float(vertical), float(deposit == World.Deposit.WOOD),
				float(deposit != World.Deposit.EMPTY))
	var filtered := fields.duplicate()
	for z in range(1, SIDE - 1):
		for x in range(1, SIDE - 1):
			var i := z * SIDE + x
			var sides := fields[i - 1] + fields[i + 1] + fields[i - SIDE] + fields[i + SIDE]
			var corners := fields[i - SIDE - 1] + fields[i - SIDE + 1] + fields[i + SIDE - 1] + fields[i + SIDE + 1]
			var value := 0.32 * fields[i] + 0.115 * sides + 0.055 * corners
			value.r = 0.66 * fields[i].r + 0.065 * sides.r + 0.020 * corners.r
			filtered[i] = value
	return [filtered, details]

static func _blend(data: PackedColorArray, point: Vector2) -> Color:
	var cell := Vector2i(point.floor())
	var fraction := point - Vector2(cell)
	var i := cell.y * SIDE + cell.x
	return data[i].lerp(data[i + 1], fraction.x).lerp(data[i + SIDE].lerp(data[i + SIDE + 1], fraction.x), fraction.y)

## With `later` a worker thread shapes the ground around new buildings, and `renewed` tells when it is there.
## Otherwise it is ready at once, which stops the game for a moment.
## leaning: cells of the fences, which follow a hill, while everything else gets a level terrace on it.
func set_footprints(occupied: Dictionary, later := false, leaning: Dictionary[Vector2i, bool] = {}) -> bool:
	if _pads == occupied:
		return false
	var dirty := {}
	for cells: Dictionary in [_pads, occupied]:
		for cell: Vector2i in cells:
			if _pads.has(cell) == occupied.has(cell):
				continue
			# The transition reaches 0.75 cells beyond the center, plus the normal halo.
			for dx in [-1, 1]:
				for dz in [-1, 1]:
					dirty[_chunk_at(Vector2(cell + Vector2i(dx, dz)))] = true
	# The worker may still read the previous dictionary, so replace it instead of clearing it.
	_pads = occupied.duplicate()
	_leaning = leaning.duplicate()
	if dirty.is_empty():
		return false
	if later:
		for coordinate: Vector2i in dirty:
			if coordinate not in _stale and (_chunks.has(coordinate) or (_job_id >= 0 and _job.at == coordinate)):
				_stale.append(coordinate)
		return false
	for coordinate: Vector2i in dirty:
		_stale.erase(coordinate)
	if _job_id >= 0 and dirty.has(_job.at):
		_ahead.push_front(_job.at)
		_finish_job(false)
	_reshape(dirty.keys())
	return true

static func _terraced(pads: Dictionary, leaning: Dictionary[Vector2i, bool]) -> Dictionary:
	var plots := {}
	for cell: Vector2i in pads:
		if not leaning.has(cell):
			plots[cell] = pads[cell]
	return plots

## Lays the extra relief over the land or takes it away with null. The caller puts everything on the ground again.
func set_hills(hills: RefCounted) -> void:
	_hills = hills
	if _job_id >= 0:
		_ahead.push_front(_job.at)
		_finish_job(false)
	_reshape(_chunks.keys())

## Lets water into the trenches in these cells and takes it out of all others. Returns the cells that changed.
## `channels` and `shallows` are the water under the bridges and the beds of the fords, see river_sites.gd.
## With `later` a worker thread shapes the new banks, see set_footprints.
func flood(cells: Array[Vector2i], later := false, channels: Dictionary[Vector2i, bool] = _world.channels(),
		shallows: Dictionary[Vector2i, bool] = _world.shallows()) -> Array[Vector2i]:
	# The worker reads its own copy of the world, so it has to stop first. Its records would be out of date too.
	if _job_id >= 0:
		(_stale if _chunks.has(_job.at) else _ahead).push_front(_job.at)
		WorkerThreadPool.wait_for_task_completion(_job_id)
		_job_id = -1
		_job = {}
	var changed: Array[Vector2i] = _world.set_trenches(cells)
	changed.append_array(_world.set_river(channels, shallows))
	_scout.follow(_world)
	if changed.is_empty():
		return changed
	var dirty := {}
	# Banks and hills look at the cells around them.
	var plots := {}
	for cell in changed:
		_soil_around(dirty, cell, MARGIN + 1)
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if _pads.has(cell + Vector2i(dx, dz)):
					plots[_pads[cell + Vector2i(dx, dz)]] = true
	if _hills != null:
		# The terrace of a building beside the new bank sinks or rises as a whole.
		for cell: Vector2i in _pads:
			if plots.has(_pads[cell]):
				_soil_around(dirty, cell, 1)
	for coordinate: Vector2i in dirty:
		_stale.erase(coordinate)
		if later and _chunks.has(coordinate):
			_stale.append(coordinate)
	if not later:
		_reshape(dirty.keys())
	return changed

static func _soil_around(chunks: Dictionary, cell: Vector2i, reach: int) -> void:
	for dx in [-reach, reach]:
		for dz in [-reach, reach]:
			chunks[_chunk_at(Vector2(cell + Vector2i(dx, dz)))] = true

## Opens the pits in these cells and fills in the others. Only a few points of the mesh move.
func dig(cells: Array[Vector2i]) -> bool:
	if cells.size() == _dug.size() and cells.all(func(cell: Vector2i) -> bool: return _dug.has(cell)):
		return false
	var before := _dug.duplicate()
	_dug.clear()
	for cell in cells:
		_dug[cell] = true
		if not before.erase(cell):
			_carve(cell, PIT_DEPTH)
	for cell in before:
		_carve(cell, 0.0)
	return true

func depth_at(point: Vector2) -> float:
	var cell := Vector2i(point.round())
	if not _dug.has(cell):
		return 0.0
	var away := (point - Vector2(cell)).abs()
	return PIT_FLOOR * (1.0 - smoothstep(PIT_WALL.x, PIT_WALL.y, maxf(away.x, away.y)))

func _carve(cell: Vector2i, depth: float) -> void:
	var coordinate := _chunk_at(Vector2(cell))
	if not _chunks.has(coordinate):
		return
	_lower(_chunks[coordinate].mesh, coordinate, cell, depth)

func _lower(mesh: ArrayMesh, coordinate: Vector2i, cell: Vector2i, depth: float) -> void:
	for i: int in _pit_points(cell, coordinate):
		var place := Vector3((i % N) * STEP - HALF.x, _beds[coordinate][(i / N + 1) * PAD + i % N + 1] - depth, (i / N) * STEP - HALF.y)
		mesh.surface_update_vertex_region(0, i * 12, PackedFloat32Array([place.x, place.y, place.z]).to_byte_array())

## The points stay clear of the border of the cell, so they always belong to one chunk.
static func _pit_points(cell: Vector2i, coordinate: Vector2i) -> PackedInt32Array:
	var middle := (cell - coordinate * CHUNK_SIZE) * SUB + Vector2i.ONE * (SUB >> 1)
	var points := PackedInt32Array()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			points.append((middle.y + dz) * N + middle.x + dx)
	return points

func _reshape(coordinates: Array) -> void:
	for coordinate: Vector2i in coordinates:
		if not _chunks.has(coordinate):
			continue
		var previous := _chunks[coordinate]
		var shown := previous.visible
		remove_child(previous)
		previous.queue_free()
		_chunks[coordinate] = _create_chunk(coordinate)
		_chunks[coordinate].visible = shown
		# Rebuild at once so the meadow around a new building does not blink.
		if _grass_share > 0.0:
			_grass_queue.erase(coordinate)
			_plant_grass(coordinate)

static func _chunk_at(point: Vector2) -> Vector2i:
	return Vector2i(((point + HALF) / float(CHUNK_SIZE)).floor())

# Height queries follow the same diagonal as the mesh index buffer.
static func _sample(bed: PackedFloat32Array, local: Vector2) -> float:
	var s := (local + HALF) * SUB
	var x := clampi(floori(s.x), 0, N - 2)
	var z := clampi(floori(s.y), 0, N - 2)
	var i := (z + 1) * PAD + x + 1
	return _sample_triangles(bed, i, s.x - x, s.y - z)

static func _sample_triangles(bed: PackedFloat32Array, i: int, dx: float, dz: float) -> float:
	if dx + dz <= 1.0:
		return bed[i] + (bed[i + 1] - bed[i]) * dx + (bed[i + PAD] - bed[i]) * dz
	var d := bed[i + PAD + 1]
	return d + (bed[i + PAD] - d) * (1.0 - dx) + (bed[i + 1] - d) * (1.0 - dz)

func has_ground(point: Vector2) -> bool:
	return _beds.has(_chunk_at(point))

## A fence joint samples at most 1.5 tiles to its own edge plus three tiles
## into a neighbouring gate. A square of that size touches at most four beds.
func fence_ground(cell: Vector2i) -> Vector4i:
	var first := _chunk_at(Vector2(cell) - Vector2.ONE * 4.5)
	var last := _chunk_at(Vector2(cell) + Vector2.ONE * 4.5)
	return Vector4i(_bed_versions.get(first, 0), _bed_versions.get(Vector2i(last.x, first.y), 0),
		_bed_versions.get(Vector2i(first.x, last.y), 0), _bed_versions.get(last, 0))

func height_at(point: Vector2) -> float:
	var coordinate := _chunk_at(point)
	if not _beds.has(coordinate):
		return 0.0
	return maxf(WATER_LEVEL, _sample(_beds[coordinate], point - Vector2(coordinate * CHUNK_SIZE)))

## The bottom under shallow water, or the ground where it is dry.
func bed_at(point: Vector2) -> float:
	var coordinate := _chunk_at(point)
	return _sample(_beds[coordinate], point - Vector2(coordinate * CHUNK_SIZE)) if _beds.has(coordinate) else 0.0

func intersect_ray(origin: Vector3, direction: Vector3) -> Variant:
	if not origin.is_finite() or not direction.is_finite() or direction.y >= -0.0001:
		return null
	var first := maxf(0.0, (_ceiling - origin.y) / direction.y)
	var last := (WATER_LEVEL - origin.y) / direction.y
	if last < first:
		return null
	var start := origin + direction * first
	var finish := origin + direction * last
	var cell := Vector2i((Vector2(start.x, start.z) * SUB).floor())
	var step := Vector2i(signf(direction.x), signf(direction.z))
	var next_boundary := Vector2(cell + Vector2i(maxi(step.x, 0), maxi(step.y, 0))) * STEP
	var crossing_x := (next_boundary.x - origin.x) / direction.x if step.x != 0 else INF
	var crossing_z := (next_boundary.y - origin.z) / direction.z if step.y != 0 else INF
	var advance_x := STEP / absf(direction.x) if step.x != 0 else INF
	var advance_z := STEP / absf(direction.z) if step.y != 0 else INF
	# Walk the mesh lattice in ray order, testing both triangles inside each cell.
	# This also catches a ridge that rises in front of the point under the cursor.
	while first <= last:
		var next_crossing := minf(crossing_x, crossing_z)
		var hit: Variant = _intersect_cell(cell, origin, direction, first, minf(next_crossing, last))
		if hit != null:
			return hit
		first = next_crossing
		if crossing_x <= next_crossing:
			cell.x += step.x
			crossing_x += advance_x
		if crossing_z <= next_crossing:
			cell.y += step.y
			crossing_z += advance_z
	var point := Vector2(finish.x, finish.z)
	var coordinate := _chunk_at(point)
	if _visible_chunks.has_point(coordinate) and _beds.has(coordinate) \
			and _sample(_beds[coordinate], point - Vector2(coordinate * CHUNK_SIZE)) <= WATER_LEVEL + 0.00001:
		return finish
	return null

func _intersect_cell(cell: Vector2i, origin: Vector3, direction: Vector3, first: float, last: float) -> Variant:
	var corner := Vector2(cell) * STEP
	var coordinate := _chunk_at(corner)
	if not _visible_chunks.has_point(coordinate) or not _beds.has(coordinate):
		return null
	var local := cell - coordinate * (CHUNK_SIZE * SUB) + Vector2i.ONE * ((SUB >> 1) + 1)
	var bed := _beds[coordinate]
	var i := local.y * PAD + local.x
	var start := origin + direction * first
	var finish := origin + direction * last
	var uv_start := ((Vector2(start.x, start.z) - corner) * SUB).clamp(Vector2.ZERO, Vector2.ONE)
	var uv_finish := ((Vector2(finish.x, finish.z) - corner) * SUB).clamp(Vector2.ZERO, Vector2.ONE)
	var gap_start := start.y - _sample_triangles(bed, i, uv_start.x, uv_start.y)
	var gap_finish := finish.y - _sample_triangles(bed, i, uv_finish.x, uv_finish.y)
	var sum_start := uv_start.x + uv_start.y
	var sum_finish := uv_finish.x + uv_finish.y
	if (sum_start < 1.0 and sum_finish > 1.0) or (sum_start > 1.0 and sum_finish < 1.0):
		# Split at the shared diagonal, where the mesh slope may change.
		var fraction := (1.0 - sum_start) / (sum_finish - sum_start)
		var middle := start.lerp(finish, fraction)
		var uv_middle := uv_start.lerp(uv_finish, fraction)
		var gap_middle := middle.y - _sample_triangles(bed, i, uv_middle.x, uv_middle.y)
		var near_hit: Variant = _intersect_interval(start, middle, gap_start, gap_middle)
		if near_hit != null:
			return near_hit
		return _intersect_interval(middle, finish, gap_middle, gap_finish)
	return _intersect_interval(start, finish, gap_start, gap_finish)

static func _intersect_interval(start: Vector3, finish: Vector3, gap_start: float, gap_finish: float) -> Variant:
	const EPSILON := 0.00001
	if absf(gap_start) <= EPSILON:
		return start
	if absf(gap_finish) <= EPSILON:
		return finish
	if gap_start > 0.0 and gap_finish < 0.0:
		return start.lerp(finish, gap_start / (gap_start - gap_finish))
	return null

func _create_chunk(coordinate: Vector2i) -> MeshInstance3D:
	var job := _chunk_job(coordinate, _world)
	_shape_chunk(job, false)
	return _place_chunk(job)

# Everything a worker needs from data that may change while it runs.
func _chunk_job(coordinate: Vector2i, world: RefCounted) -> Dictionary:
	return {"at": coordinate, "world": world, "records": {}, "pads": _pads, "leaning": _leaning,
		"hills": _hills.outline() if _hills != null else null}

# Runs on a worker thread. It must not touch the scene, the materials or the caches of the shown world.
func _shape_chunk(job: Dictionary, with_grass: bool) -> void:
	var ring := _edge.ring(job.at, CHUNK_SIZE) if _edge != null else 0
	if ring >= EdgeHills.FLAT_RING:
		_flatten(job)
		return
	var origin: Vector2i = job.at * CHUNK_SIZE
	var fields := _fields(origin, job.world, job.records)
	var nearby := _pads_near(origin, job.pads)
	var weights := _weigh_pads(nearby)
	var hills: RefCounted = job.hills
	if hills != null:
		hills.settle(_terraced(nearby, job.leaning), job.world)
		hills.survey(fields[0], SIDE)
	var puddles := _puddles_near(origin, job.world)
	var shape := fields[0]
	var details := fields[1]
	var bed := PackedFloat32Array()
	bed.resize(PAD * PAD)
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var count := N * N
	colors.resize(count)
	uv.resize(count)
	uv2.resize(count)
	vertices.resize(count)
	normals.resize(count)
	var has_water := false
	for z in PAD:
		for x in PAD:
			var local := Vector2(x - 1, z - 1) * STEP - HALF
			var point := Vector2(origin) + local
			var nx := _noise.get_noise_2dv(point)
			var nz := _warp.get_noise_2dv(point)
			var broad := _relief.get_noise_2dv(point)
			var index_point := local + Vector2.ONE * MARGIN
			var biome := _blend(shape, index_point + Vector2(nx, nz) * 0.245)
			var detail := _blend(details, index_point)
			var wet := _water_influence(point, index_point, biome.r, shape, nx, nz)
			var relief := broad * 0.31 + nx * 0.036 + nz * 0.018 + biome.b * 0.22
			relief = maxf(-0.084, relief) * (1.0 - 0.66 * maxf(detail.r, detail.g))
			var mountain := smoothstep(0.06, 0.96, biome.g) * (1.54 + 0.42 * nx + 0.22 * nz + 0.64 * broad)
			if biome.g > 0.1:
				# Spurs only add height, so a mountain hides at least as much as its smooth dome.
				mountain += smoothstep(0.1, 0.9, biome.g) * 0.5 * maxf(0.0, _crag.get_noise_2dv(point) + 0.2) / 1.2
			var inland := 1.0 - smoothstep(0.025, 0.41, wet)
			var height := inland * (relief + mountain) + 2.0 * WATER_LEVEL * smoothstep(0.038, 0.962, wet)
			if not weights.is_empty():
				var weight := float(weights.get(Vector2i(point * SUB), 1.0))
				height *= weight
				wet *= weight
			var away := _edge.beyond(point) if _edge != null else 0.0
			var rise: float = hills.lift(point, index_point) if hills != null else 0.0
			if away > 0.0:
				height *= 1.0 - smoothstep(EdgeHills.FLAT.x, EdgeHills.FLAT.y, away)
				rise = rise * (1.0 - smoothstep(0.0, EdgeHills.FOOT, away)) + _edge.lift(point, away)
			height += rise
			if height < WATER_LEVEL and puddles.has(Vector2i(point.round())):
				height = lerpf(WATER_LEVEL, height, PUDDLE_BED)
			bed[z * PAD + x] = height
			if x == 0 or x > N or z == 0 or z > N:
				continue
			var i := (z - 1) * N + x - 1
			vertices[i] = Vector3(local.x, height, local.y)
			uv[i] = Vector2(detail.r, detail.g)
			uv2[i] = Vector2(wet, detail.b * 0.67 + detail.a * 0.33)
			var cliff := maxf(biome.g, _edge.rock(point, away)) if away > 0.0 else biome.g
			colors[i] = Color(biome.a, biome.b, cliff, clampf(broad * 0.7 + 0.5, 0.0, 1.0))
			# A chasm goes below the water too, but stays dry.
			has_water = has_water or (height < WATER_LEVEL and (ring == 0 or wet > 0.1))
	for z in N:
		for x in N:
			var i := (z + 1) * PAD + x + 1
			normals[z * N + x] = Vector3(bed[i - 1] - bed[i + 1], 2.0 * STEP, bed[i - PAD] - bed[i + PAD]).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = _coarse.get(ring, _indices)
	job.bed = bed
	job.land = arrays
	job.water = _water_arrays(arrays, ring > 0) if has_water else []
	job.cover = _scatter(origin, bed, fields, job.pads)
	job.scenery = _scenery(origin, bed)
	if with_grass:
		job.grass = _grass_buffer(origin, bed, fields, job.pads)
		job.plants = _plant_buffers(origin, bed, fields, job.pads, job.world)

## The square of a chunk in larger steps. Its sides keep every point, so no gap opens beside a finer neighbor.
static func _thinned(step: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for z in range(0, N - 1, step):
		for x in range(0, N - 1, step):
			var i := z * N + x
			if x > 0 and z > 0 and x + step < N - 1 and z + step < N - 1:
				indices.append_array(PackedInt32Array([i, i + step, i + step * N, i + step * N, i + step, i + step * N + step]))
				continue
			var ring := PackedInt32Array()
			for side: Array in [[i, 1, z == 0], [i + step, N, x + step == N - 1],
					[i + step * N + step, -1, z + step == N - 1], [i + step * N, -N, x == 0]]:
				for part in range(0, step, 1 if side[2] else step):
					ring.append(side[0] + side[1] * part)
			var middle := i + (step >> 1) * (N + 1)
			for index in ring.size():
				indices.append_array(PackedInt32Array([middle, ring[index], ring[(index + 1) % ring.size()]]))
	return indices

# Deep in the mist two triangles are enough.
static func _flatten(job: Dictionary) -> void:
	var bed := PackedFloat32Array()
	bed.resize(PAD * PAD)
	bed.fill(EdgeHills.PLATEAU)
	job.bed = bed
	var low := -HALF.x
	var high := low + CHUNK_SIZE
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(low, bed[0], low), Vector3(high, bed[0], low),
		Vector3(low, bed[0], high), Vector3(high, bed[0], high)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	job.land = arrays
	job.water = []
	job.cover = []
	job.scenery = {}
	job.grass = []
	job.plants = {}

## Cells of the puddles that reach this chunk, with their banks, where the water ends.
static func _puddles_near(origin: Vector2i, world: RefCounted) -> Dictionary[Vector2i, bool]:
	var found: Dictionary[Vector2i, bool] = {}
	for z in range(-MARGIN, SIDE - MARGIN):
		for x in range(-MARGIN, SIDE - MARGIN):
			var cell := origin + Vector2i(x, z)
			if world.is_puddle(cell) or world.is_shallow(cell):
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var bank := cell + Vector2i(dx, dz)
						if world.is_puddle(bank) or world.is_shallow(bank) or world.is_walkable(bank):
							found[bank] = true
	return found

## Cells of the buildings that reach this chunk. Each building keeps all its cells, because they share one level.
static func _pads_near(origin: Vector2i, pads: Dictionary) -> Dictionary:
	var area := Rect2i(origin, Vector2i.ONE * CHUNK_SIZE).grow(2)
	var owners := {}
	for cell: Vector2i in pads:
		if area.has_point(cell):
			owners[pads[cell]] = true
	var near := {}
	if not owners.is_empty():
		for cell: Vector2i in pads:
			if owners.has(pads[cell]):
				near[cell] = pads[cell]
	return near

static func _weigh_pads(pads: Dictionary) -> Dictionary[Vector2i, float]:
	var weights: Dictionary[Vector2i, float] = {}
	for cell: Vector2i in pads:
		for dz in range(1 - SUB, SUB):
			for dx in range(1 - SUB, SUB):
				var sample := cell * SUB + Vector2i(dx, dz)
				var weight := smoothstep(0.5, 1.0, maxi(absi(dx), absi(dz)) * STEP)
				weights[sample] = minf(weight, weights.get(sample, 1.0))
	return weights

func _place_chunk(job: Dictionary) -> MeshInstance3D:
	var coordinate: Vector2i = job.at
	var origin := coordinate * CHUNK_SIZE
	_beds[coordinate] = job.bed
	_bed_serial += 1
	_bed_versions[coordinate] = _bed_serial
	var mesh := ArrayMesh.new()
	for part: Array in [[job.land, _ground_material], [job.water, _water_material], [job.cover, _cover_material]]:
		if part[0].is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part[0])
		mesh.surface_set_material(mesh.get_surface_count() - 1, part[1])
	var instance := MeshInstance3D.new()
	instance.name = "Terrain_%d_%d" % [coordinate.x, coordinate.y]
	instance.position = Vector3(origin.x, 0.0, origin.y)
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	for cell in _dug:
		if _chunk_at(Vector2(cell)) == coordinate:
			_lower(mesh, coordinate, cell, PIT_DEPTH)
	_add_scenery(instance, job.scenery, _edge != null and _edge.ring(coordinate, CHUNK_SIZE) > 1)
	if job.has("grass"):
		_add_grass(instance, job.grass)
		_add_plants(instance, job.plants)
	elif _grass_share > 0.0:
		_grass_queue.append(coordinate)
	return instance

func _plant_grass(coordinate: Vector2i) -> void:
	var chunk := _chunks[coordinate]
	if not _meadow(chunk).is_empty():
		return
	var origin := coordinate * CHUNK_SIZE
	var fields := _fields(origin, _world, {})
	_add_grass(chunk, _grass_buffer(origin, _beds[coordinate], fields, _pads))
	_add_plants(chunk, _plant_buffers(origin, _beds[coordinate], fields, _pads, _world))

# Ferns, bushes and tall grass gather in the woods and around trunks and rocks. They never block the way.
func _plant_buffers(origin: Vector2i, bed: PackedFloat32Array, fields: Array[PackedColorArray], pads: Dictionary,
		world: RefCounted) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_noise.seed, origin / CHUNK_SIZE, "undergrowth"])
	var buffers := {}
	for id: String in UNDERGROWTH:
		buffers[id] = PackedFloat32Array()
	for z in CHUNK_SIZE:
		for x in CHUNK_SIZE:
			var i := (z + MARGIN) * SIDE + x + MARGIN
			var layer := fields[0][i]
			var details := fields[1][i]
			var tree := details.b > 0.0
			var find := details.a > 0.0 and not tree
			if layer.r > 0.03 and not find and not tree and maxf(details.r, details.g) == 0.0 and not pads.has(origin + Vector2i(x, z)) \
					and _has_turf(origin + Vector2i(x, z)) and not _is_crossed(origin + Vector2i(x, z), world):
				_plant_bank(buffers, bed, Vector2(x, z), Vector2(origin), rng)
			if layer.r > 0.20 or maxf(details.r, details.g) > 0.0 or find or pads.has(origin + Vector2i(x, z)) \
					or not _has_turf(origin + Vector2i(x, z)):
				continue
			var cell := Vector2(x, z)
			var patch := _noise.get_noise_2dv((Vector2(origin) + cell) * 0.42)
			var bloom := _warp.get_noise_2dv((Vector2(origin) + cell) * 0.16)
			var wood := layer.a
			if layer.g > 0.12:
				_plant(buffers.pebbles, bed, cell, rng, 2, 0.55, 0.45, 0.9, 1.9)
				continue
			if tree:
				_plant(buffers.tall_grass, bed, cell, rng, 3, 0.60, 0.42, 0.7, 1.15, 0.30)
				_plant(buffers.fern, bed, cell, rng, 2, 0.30 + 0.45 * wood, 0.46, 0.7, 1.1, 0.34)
				continue
			_plant(buffers.fern, bed, cell, rng, 2, 0.42 * wood, 0.45, 0.65, 1.15)
			_plant(buffers.bush, bed, cell, rng, 1, 0.17 * wood + 0.08 * smoothstep(0.12, 0.40, patch), 0.35, 0.60, 1.0)
			_plant(buffers.shrub, bed, cell, rng, 1, 0.16 * wood + 0.05 * smoothstep(0.12, 0.40, -patch), 0.35, 0.65, 1.15)
			_plant(buffers.nettle, bed, cell, rng, 2, 0.45 * wood * smoothstep(0.05, 0.35, -bloom), 0.45, 0.65, 1.1)
			_plant(buffers.sapling, bed, cell, rng, 1, 0.14 * wood * wood, 0.40, 0.55, 1.25)
			_plant(buffers.old_stump, bed, cell, rng, 1, 0.08 * wood * wood, 0.30, 0.75, 1.15)
			if rng.randf() < 0.17 * wood * wood:
				var log_buffer: PackedFloat32Array = buffers.fallen_log if rng.randf() < 0.55 else buffers.old_log
				for attempt in LOG_ATTEMPTS:
					if _lay_log(log_buffer, origin, bed, fields, pads, cell, rng):
						break
			_plant(buffers.tall_grass, bed, cell, rng, 3, 0.85 * smoothstep(0.02, 0.34, patch) + 0.04, 0.48, 0.6, 1.1)
			_plant(buffers.flowers, bed, cell, rng, 3, 0.75 * smoothstep(0.24, 0.42, bloom) * (1.0 - wood), 0.48, 0.6, 1.0)
			_plant(buffers.pebbles, bed, cell, rng, 1, 0.05, 0.45, 0.7, 1.4)
	return buffers

# Cattail grows in belts and washed stones lie between them, so a shore is never the same all the way round.
func _plant_bank(buffers: Dictionary, bed: PackedFloat32Array, cell: Vector2, origin: Vector2, rng: RandomNumberGenerator) -> void:
	var belt := _warp.get_noise_2dv((origin + cell) * 0.55 + Vector2(37.0, 11.0))
	var reedy := smoothstep(0.02, 0.22, belt)
	_plant(buffers.cattails, bed, cell, rng, 6, 0.85 * reedy, 0.49, 0.55, 1.05, 0.0, REEDY_EDGE)
	_plant(buffers.river_stones, bed, cell, rng, 4, 0.75 - 0.60 * reedy, 0.49, 0.45, 1.25, 0.0, STONY_EDGE)

## The water at bridges and fords stays clear.
static func _is_crossed(cell: Vector2i, world: RefCounted) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var near := cell + Vector2i(dx, dz)
			if world.channels().has(near) or world.is_shallow(near):
				return true
	return false

func _plant(buffer: PackedFloat32Array, bed: PackedFloat32Array, cell: Vector2, rng: RandomNumberGenerator, count: int,
		chance: float, reach: float, least: float, most: float, inner := 0.0, over_water := Vector2(0.09, INF)) -> void:
	for attempt in count:
		if rng.randf() > chance:
			continue
		var at := cell + Vector2.from_angle(rng.randf() * TAU) * lerpf(inner, reach, sqrt(rng.randf()))
		var height := _sample(bed, at)
		if height < WATER_LEVEL + over_water.x or height > WATER_LEVEL + over_water.y:
			continue
		var size := rng.randf_range(least, most)
		var turn := Vector2.from_angle(rng.randf() * TAU) * size
		buffer.append_array(PackedFloat32Array([
			turn.x, 0.0, turn.y, at.x,
			0.0, size, 0.0, height - 0.012,
			-turn.y, 0.0, turn.x, at.y]))

# A fallen trunk needs free ground under its whole length: no road, water, building, find or standing tree.
func _lay_log(buffer: PackedFloat32Array, origin: Vector2i, bed: PackedFloat32Array, fields: Array[PackedColorArray], pads: Dictionary,
		cell: Vector2, rng: RandomNumberGenerator) -> bool:
	var along := Vector2.from_angle(rng.randf() * TAU)
	var size := rng.randf_range(0.8, 1.15)
	var heights := PackedFloat32Array()
	for step: float in [-1.0, 0.0, 1.0]:
		var at := cell + along * LOG_HALF * size * step
		var place := Vector2i(at.round())
		var i := (place.y + MARGIN) * SIDE + place.x + MARGIN
		if fields[0][i].r > 0.20 or fields[1][i] != Color(0.0, 0.0, 0.0, 0.0) or pads.has(origin + place) \
				or not _has_turf(origin + place):
			return false
		heights.append(_sample(bed, at))
	var rise := (heights[2] - heights[0]) * 0.5
	if minf(heights[0], heights[2]) < WATER_LEVEL + 0.09 or absf((heights[0] + heights[2]) * 0.5 - heights[1]) > LOG_BULGE:
		return false
	var lie := Basis(Vector3(along.x, rise / (LOG_HALF * size), along.y).normalized(), Vector3.UP, Vector3.ZERO)
	lie.z = lie.x.cross(Vector3.UP).normalized()
	lie.y = lie.z.cross(lie.x)
	lie = lie.scaled(Vector3.ONE * size)
	buffer.append_array(PackedFloat32Array([
		lie.x.x, lie.y.x, lie.z.x, cell.x,
		lie.x.y, lie.y.y, lie.z.y, heights[1] - 0.012,
		lie.x.z, lie.y.z, lie.z.z, cell.y]))
	return true

func _add_plants(chunk: MeshInstance3D, buffers: Dictionary) -> void:
	for id: String in buffers:
		if buffers[id].is_empty() or not _plants.has(id):
			continue
		var plants := MultiMesh.new()
		plants.transform_format = MultiMesh.TRANSFORM_3D
		plants.mesh = _plants[id][0]
		plants.instance_count = buffers[id].size() / 12
		plants.buffer = buffers[id]
		var field := MultiMeshInstance3D.new()
		field.name = "Plants_" + id
		field.multimesh = plants
		field.material_override = _plants[id][1]
		if id not in SHADED:
			field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_show_grass(field)
		chunk.add_child(field)

# One buffer for every square of GRASS_PATCH cells.
func _grass_buffer(origin: Vector2i, bed: PackedFloat32Array, fields: Array[PackedColorArray], pads: Dictionary) -> Array[PackedFloat32Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_noise.seed, origin / CHUNK_SIZE, "meadow"])
	var meadow: Array[Vector2i] = []
	var shifts := PackedVector2Array()
	for z in CHUNK_SIZE:
		for x in CHUNK_SIZE:
			var i := (z + MARGIN) * SIDE + x + MARGIN
			var layer := fields[0][i]
			var details := fields[1][i]
			# Finds lying on the ground stay in the open. Trees may stand in grass.
			if layer.r > 0.30 or layer.g > 0.16 \
					or (details.a > 0.0 and details.b == 0.0) or pads.has(origin + Vector2i(x, z)) \
					or not _has_turf(origin + Vector2i(x, z)):
				continue
			meadow.append(Vector2i(x, z))
			shifts.append(Vector2(rng.randf(), rng.randf()))
	var across := CHUNK_SIZE / GRASS_PATCH
	var buffers: Array[PackedFloat32Array] = []
	for patch in across * across:
		buffers.append(PackedFloat32Array())
	# Each pass covers the whole chunk, so a lower quality can draw only the first passes.
	for layer_index in GRASS_PER_CELL:
		for index in meadow.size():
			var cell := meadow[index]
			var at := Vector2(cell) + (shifts[index] + GRASS_STEP * layer_index).posmod(1.0) - HALF
			var density := 0.92 + 0.6 * _noise.get_noise_2dv((Vector2(origin) + at) * 0.6)
			if rng.randf() > density:
				continue
			var height := _sample(bed, at)
			if height < WATER_LEVEL + 0.09:
				continue
			var shade := fields[0][(cell.y + MARGIN) * SIDE + cell.x + MARGIN]
			# Both shares of the cart tracks in one number: whole fifteenths of one and nine tenths of the other.
			var road := _blend(fields[1], at + Vector2.ONE * MARGIN)
			var size := rng.randf_range(0.11, 0.21) * (0.60 + 0.5 * density)
			var turn := Vector2.from_angle(rng.randf() * TAU) * size
			buffers[cell.y / GRASS_PATCH * across + cell.x / GRASS_PATCH].append_array(PackedFloat32Array([
				turn.x, 0.0, turn.y, at.x,
				0.0, size, 0.0, height - 0.008,
				-turn.y, 0.0, turn.x, at.y,
				shade.a, shade.b, rng.randf(), roundf(road.r * 15.0) + 0.9 * road.g]))
	return buffers

func _has_turf(cell: Vector2i) -> bool:
	return _edge == null or _edge.has_turf(Vector2(cell))

# Trees and boulders behind the border. One draw for each kind, because nobody can fell or pick them.
func _scenery(origin: Vector2i, bed: PackedFloat32Array) -> Dictionary:
	var buffers := {}
	if _edge == null:
		return buffers
	var stand := _edge.stand(origin, CHUNK_SIZE)
	for id: String in stand:
		var buffer := PackedFloat32Array()
		for entry: Array in stand[id]:
			var at: Vector2 = entry[0]
			var turn := Vector2.from_angle(entry[2]) * float(entry[1])
			# Boulders sink into the slope.
			var sunk := 0.22 * float(entry[1]) if id in EdgeHills.BOULDERS else 0.08
			buffer.append_array(PackedFloat32Array([
				turn.x, 0.0, turn.y, at.x,
				0.0, entry[1], 0.0, maxf(_sample(bed, at), WATER_LEVEL) - sunk,
				-turn.y, 0.0, turn.x, at.y]))
		buffers[id] = buffer
	return buffers

func _add_scenery(chunk: MeshInstance3D, buffers: Dictionary, far: bool) -> void:
	for id: String in buffers:
		if not _edge_meshes.has(id):
			continue
		var things := MultiMesh.new()
		things.transform_format = MultiMesh.TRANSFORM_3D
		things.mesh = _edge_meshes[id]
		things.instance_count = buffers[id].size() / 12
		things.buffer = buffers[id]
		var field := MultiMeshInstance3D.new()
		field.name = "Edge_" + id
		field.multimesh = things
		# Nobody comes close, so simpler shapes will do, and the mist swallows the far shadows.
		field.lod_bias = 0.6
		if far:
			field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(field)

func _add_grass(chunk: MeshInstance3D, buffers: Array) -> void:
	for index in buffers.size():
		var buffer: PackedFloat32Array = buffers[index]
		if buffer.is_empty():
			continue
		var tufts := MultiMesh.new()
		tufts.transform_format = MultiMesh.TRANSFORM_3D
		tufts.use_colors = true
		tufts.mesh = _tuft()
		tufts.instance_count = buffer.size() >> 4
		tufts.buffer = buffer
		var field := MultiMeshInstance3D.new()
		field.name = "Grass_%d" % index
		field.multimesh = tufts
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_show_grass(field, _zoom_share)
		chunk.add_child(field)

func _show_grass(field: MultiMeshInstance3D, thinned := 1.0) -> void:
	field.visible = _grass_share > 0.0
	field.multimesh.visible_instance_count = ceili(field.multimesh.instance_count * _grass_share * thinned)

## UV.x runs from the root to the tip, UV.y differs from blade to blade.
func _tuft() -> ArrayMesh:
	if _grass_mesh != null:
		return _grass_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for blade in BENT_BLADES + SHORT_BLADES:
		var bent := blade < BENT_BLADES
		var angle := blade * 2.399963 + rng.randf_range(-0.3, 0.3)
		var lean := Vector3(cos(angle), 0.0, sin(angle))
		# Short blades fill the gaps to the next tuft.
		var foot := lean * (rng.randf_range(0.05, 0.75) if bent else rng.randf_range(0.6, 1.5))
		var turn := angle + rng.randf_range(-0.9, 0.9)
		var side := Vector3(-sin(turn), 0.0, cos(turn)) * (0.072 if bent else 0.085)
		var rise := rng.randf_range(0.95, 1.55) if bent else rng.randf_range(0.5, 0.95)
		var out := lean * rng.randf_range(0.35, 0.95) * rise * 0.7
		var tone := rng.randf()
		if not bent:
			_blade(surface, [foot - side, foot + side, foot + out + Vector3.UP * rise], [0.0, 0.0, 1.0], tone)
			continue
		var middle := foot + out * 0.32 + Vector3.UP * rise * 0.62
		var tip := foot + out + Vector3.UP * rise
		_blade(surface, [foot - side, foot + side, middle + side * 0.7], [0.0, 0.0, 0.6], tone)
		_blade(surface, [foot - side, middle + side * 0.7, middle - side * 0.7], [0.0, 0.6, 0.6], tone)
		_blade(surface, [middle - side * 0.7, middle + side * 0.7, tip], [0.6, 0.6, 1.0], tone)
	# Adjacent triangles of each bent blade share positions, normals and UVs.
	surface.index()
	surface.set_material(_grass_material)
	_grass_mesh = surface.commit()
	return _grass_mesh

static func _blade(surface: SurfaceTool, points: Array, heights: Array, tone: float) -> void:
	for index in 3:
		surface.set_uv(Vector2(heights[index], tone))
		surface.add_vertex(points[index])

func _water_influence(point: Vector2, coord: Vector2, wet: float, shape: PackedColorArray, nx: float, nz: float) -> float:
	var slot := (point / World.SPAWN_SPACING).round()
	var offset := point - slot * World.SPAWN_SPACING
	# Give starter ponds rounded banks while keeping their original swim cells.
	if _world.layout_revision >= World.SETTLEMENT_LAYOUT and slot.x >= 0.0 and slot.y >= 0.0 \
			and offset.x >= 1.5 and offset.x <= 8.5 and offset.y >= -8.5 and offset.y <= -3.5 \
			and _world.contains_cell(Vector2i(slot * World.SPAWN_SPACING + Vector2(5.0, -6.0))):
		var c := (offset - Vector2(5.0, -6.0)) / Vector2(2.6, 1.61)
		var r := pow(pow(absf(c.x), 2.42) + pow(absf(c.y), 2.42), 1.0 / 2.42)
		var oval := clampf(0.5 + (1.0 - r) * 1.31 + 0.12 * nx + 0.079 * nz, 0.0, 1.0)
		wet = lerpf(wet, oval, 1.0 - smoothstep(1.12, 1.37, r))
	var nearest := Vector2i(coord.round())
	var index := nearest.y * SIDE + nearest.x
	var hold := 1.0 - smoothstep(0.075, 0.41, coord.distance_to(Vector2(nearest)))
	var anchored := maxf(0.655, wet) if shape[index].r > 0.5 else minf(0.225, wet)
	return lerpf(wet, anchored, hold)

func _water_arrays(land: Array, only_wet: bool) -> Array:
	# Packed arrays are shared by reference, and the land surface keeps its own.
	var arrays := land.duplicate(true)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var depth: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	# Only triangles that touch submerged ground can contribute to the water plane.
	var indices := PackedInt32Array()
	for i in range(0, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i + 1]
		var c := _indices[i + 2]
		if minf(vertices[a].y, minf(vertices[b].y, vertices[c].y)) < WATER_LEVEL \
				and (not only_wet or maxf(depth[a].x, maxf(depth[b].x, depth[c].x)) > 0.1):
			indices.append(a)
			indices.append(b)
			indices.append(c)
	for i in vertices.size():
		depth[i].y = WATER_LEVEL - vertices[i].y
		vertices[i].y = WATER_LEVEL
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = depth
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays

func _scatter(origin: Vector2i, bed: PackedFloat32Array, fields: Array[PackedColorArray], pads: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := false
	for z in CHUNK_SIZE:
		for x in CHUNK_SIZE:
			var cell := origin + Vector2i(x, z)
			var i := (z + MARGIN) * SIDE + x + MARGIN
			var layer := fields[0][i]
			var details := fields[1][i]
			if pads.has(cell) or layer.r > 0.5 or layer.g > 0.22 or details.a > 0.0 or not _has_turf(cell):
				continue
			var track := maxf(details.r, details.g)
			var shore := layer.r > 0.025
			var density := _noise.get_noise_2dv(Vector2(cell) * 0.46) + 0.33 * layer.a
			rng.seed = hash([_noise.seed, cell, "bank"])
			for candidate in (5 if shore else (1 if track > 0.0 else 2)):
				var at := Vector2(x + rng.randf_range(-0.40, 0.40), z + rng.randf_range(-0.40, 0.40))
				var h := _sample(bed, at)
				if h < WATER_LEVEL + 0.012:
					continue
				var point := Vector3(at.x, h - 0.009, at.y)
				if (shore and rng.randf() < 0.30) or rng.randf() < (0.22 if track > 0.1 else 0.035):
					_shingle(surface, point, rng, shore)
					made = true
				elif track < 0.1 and (shore or rng.randf() < 0.45 + density):
					_grass(surface, point, rng, density, shore)
					made = true
	return surface.commit_to_arrays() if made else []

func _grass(surface: SurfaceTool, point: Vector3, rng: RandomNumberGenerator, density: float, shore: bool) -> void:
	var size := rng.randf_range(0.058, 0.146) * (1.66 if shore else 1.0)
	var green := clampf(rng.randf() + density * 0.34, 0.02, 1.0)
	var tint := Color(0.44, 0.37, 0.205).lerp(Color(0.222, 0.282, 0.152), green)
	surface.set_normal(Vector3.UP)
	for blade in 6:
		var angle := rng.randf() * TAU
		var lean := Vector3(cos(angle), 0.0, sin(angle))
		var foot := point + lean * size * rng.randf_range(0.08, 0.57)
		var side := Vector3(-lean.z, 0.0, lean.x) * size * 0.119
		surface.set_uv(Vector2.ZERO)
		surface.set_color(tint * 0.51)
		surface.add_vertex(foot - side)
		surface.add_vertex(foot + side)
		surface.set_uv(Vector2.RIGHT)
		surface.set_color(tint * rng.randf_range(1.12, 1.42))
		surface.add_vertex(foot + (lean * rng.randf_range(0.21, 0.69) + Vector3.UP * rng.randf_range(0.52, 1.18)) * size)

func _shingle(surface: SurfaceTool, point: Vector3, rng: RandomNumberGenerator, shore: bool) -> void:
	surface.set_uv(Vector2.ZERO)
	var radius := rng.randf_range(0.039, 0.112 if shore else 0.063)
	var top := point + Vector3(0.1, 0.64, 0.14) * radius
	var tint := Color(0.22, 0.205, 0.172).lerp(Color(0.41, 0.392, 0.334), rng.randf())
	var a := Vector3.RIGHT * radius
	for index in range(1, 7):
		var b := Vector3(cos(index * TAU / 6.0), 0.0, sin(index * TAU / 6.0) * 0.71) * radius
		surface.set_color(tint * 0.74)
		surface.set_normal((a.normalized() + Vector3.UP * 0.74).normalized())
		surface.add_vertex(point + a)
		surface.set_normal((b.normalized() + Vector3.UP * 0.74).normalized())
		surface.add_vertex(point + b)
		surface.set_normal(Vector3.UP)
		surface.set_color(tint * 1.25)
		surface.add_vertex(top)
		a = b
