extends Node3D

const World = preload("res://scripts/world_system.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const TERRAIN_SHADER = preload("res://art/terrain_fog.gdshader")
const CHUNK_SIZE := World.CHUNK_SIZE
const BORDER_SIZE := CHUNK_SIZE + 2
const WATER_LEVEL := World.WATER_SURFACE_Y
const CORNERS: Array[Vector2] = [
	Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5),
]
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const PALETTE: Array[Color] = [
	Color("87965e"), Color("738651"), Color("4c7885"), Color("52838e"),
	Color("6f8863"), Color("979475"), Color("7d847b"),
]
const SHALLOWS := Color("689590")
const BANK := Color("79785b")
const ROAD := Color("a69067")

var _world: RefCounted
var _noise := FastNoiseLite.new()
var _ground_material: ShaderMaterial
var _water_material: ShaderMaterial
var _chunks: Dictionary[Vector2i, MeshInstance3D] = {}
var _visible_chunks := Rect2i()


func setup(world: RefCounted) -> void:
	_world = world
	for chunk: MeshInstance3D in _chunks.values():
		remove_child(chunk)
		chunk.queue_free()
	_chunks.clear()
	_visible_chunks = Rect2i()
	_noise.seed = int(world.get("_world_seed"))
	_noise.frequency = 0.31
	_noise.fractal_octaves = 2
	_ground_material = _material(0.94)
	_water_material = _material(0.48)

func set_visibility(fog: Fog) -> void:
	for material: ShaderMaterial in [_ground_material, _water_material]:
		material.set_shader_parameter("fog_enabled", fog.texture != null)
		if fog.texture != null:
			material.set_shader_parameter("visibility_mask", fog.texture)
			material.set_shader_parameter("fog_origin", Vector2(fog.bounds.position))
			material.set_shader_parameter("fog_size", Vector2(fog.bounds.size))

func recenter(focus: Vector2, radius: int) -> void:
	if _world == null or not focus.is_finite():
		return
	var extent := Vector2.ONE * float(clampi(radius, 4, 36))
	var first: Vector2i = _world.chunk_coord(Vector2i((focus - extent).floor()))
	var last: Vector2i = _world.chunk_coord(Vector2i((focus + extent).ceil()))
	var visible := Rect2i(first, last - first + Vector2i.ONE)
	if visible == _visible_chunks:
		return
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
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coordinate := Vector2i(x, z)
			if not _chunks.has(coordinate):
				_chunks[coordinate] = _create_chunk(coordinate)


func _material(roughness: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter("surface_roughness", roughness)
	return material


func _create_chunk(coordinate: Vector2i) -> MeshInstance3D:
	var origin := coordinate * CHUNK_SIZE
	var resources: PackedByteArray = _world.get_chunk(coordinate).resources
	var bordered := _surrounding_terrain(coordinate)
	var land_colors := _land_colors(bordered, origin)
	var ground := SurfaceTool.new()
	var water := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	ground.set_material(_ground_material)
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	water.set_material(_water_material)
	var has_ground := false
	var has_water := false
	for z in CHUNK_SIZE:
		for x in CHUNK_SIZE:
			var local := Vector2i(x, z)
			var cell := origin + local
			var tile := _tile(bordered, local)
			if _wet(tile):
				_add_water_cell(water, local, cell, tile, bordered)
				has_water = true
			else:
				_add_land_cell(ground, local, cell, tile, bordered, land_colors, resources[z * CHUNK_SIZE + x] == 0)
				has_ground = true

	var mesh := ArrayMesh.new()
	if has_ground:
		ground.index()
		ground.commit(mesh)
	if has_water:
		water.index()
		water.commit(mesh)
	var instance := MeshInstance3D.new()
	instance.name = "Terrain_%d_%d" % [coordinate.x, coordinate.y]
	instance.position = Vector3(origin.x, 0.0, origin.y)
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _surrounding_terrain(coordinate: Vector2i) -> PackedByteArray:
	# The one-cell border keeps shared corners and coast edges consistent across chunks.
	var sources: Dictionary[Vector2i, PackedByteArray] = {}
	for offset_z in range(-1, 2):
		for offset_x in range(-1, 2):
			var offset := Vector2i(offset_x, offset_z)
			sources[offset] = _world.get_chunk(coordinate + offset).terrain
	var result := PackedByteArray()
	result.resize(BORDER_SIZE * BORDER_SIZE)
	for z in range(-1, CHUNK_SIZE + 1):
		for x in range(-1, CHUNK_SIZE + 1):
			var offset := Vector2i(floori(float(x) / CHUNK_SIZE), floori(float(z) / CHUNK_SIZE))
			var data: PackedByteArray = sources[offset]
			result[(z + 1) * BORDER_SIZE + x + 1] = data[posmod(z, CHUNK_SIZE) * CHUNK_SIZE + posmod(x, CHUNK_SIZE)]
	return result


func _tile(bordered: PackedByteArray, local: Vector2i) -> int:
	return bordered[(local.y + 1) * BORDER_SIZE + local.x + 1]


func _wet(tile: int) -> bool:
	return tile == World.Tile.WATER or tile == World.Tile.RIVER


func _add_land_cell(surface: SurfaceTool, local: Vector2i, cell: Vector2i, tile: int,
		bordered: PackedByteArray, land_colors: PackedColorArray, can_decorate: bool) -> void:
	var mottling := _noise.get_noise_2dv(Vector2(cell))
	var pattern := _pattern(cell)
	var tint := land_colors[(local.y + 1) * BORDER_SIZE + local.x + 1]
	var height := 0.0
	var outline := PackedVector3Array()
	var outline_colors := PackedColorArray()
	for index in CORNERS.size():
		var corner := CORNERS[index]
		var dx := Vector2i(signi(int(corner.x * 2.0)), 0)
		var dz := Vector2i(0, signi(int(corner.y * 2.0)))
		var elevation := 0.0
		if tile == World.Tile.MOUNTAIN and _tile(bordered, local + dx) == tile \
				and _tile(bordered, local + dz) == tile and _tile(bordered, local + dx + dz) == tile:
			elevation = 0.73 + _noise.get_noise_2dv(Vector2(cell) + corner) * 0.55
		outline.append(Vector3(local.x + corner.x, elevation, local.y + corner.y))
		outline_colors.append(_corner_color(bordered, land_colors, local, dx, dz))
	if tile == World.Tile.MOUNTAIN:
		height = 0.48 + (1.0 + mottling) * 0.36
	var center := Vector3(local.x, height, local.y)
	var on_shore := false
	for side in SIDES.size():
		var a := outline[side]
		var next := (side + 1) % outline.size()
		var b := outline[next]
		if _wet(_tile(bordered, local + SIDES[side])):
			var wall := BANK.darkened(0.12)
			_triangle(surface, center, a, b, tint, BANK.lerp(outline_colors[side], 0.52),
				BANK.lerp(outline_colors[next], 0.52))
			_quad(surface, a, a + Vector3(0.0, WATER_LEVEL, 0.0),
				b + Vector3(0.0, WATER_LEVEL, 0.0), b, wall)
			on_shore = true
		else:
			_triangle(surface, center, a, b, tint, outline_colors[side], outline_colors[next])

	if can_decorate and tile != World.Tile.MOUNTAIN and not (tile == World.Tile.PLAIN and _world._is_road(cell)):
		if on_shore and pattern % 3 == 0:
			_add_pebble(surface, center, pattern)
		elif pattern % (3 if tile == World.Tile.SWAMP else 7) == 0:
			_add_grass(surface, center, tint, pattern)


func _land_colors(bordered: PackedByteArray, origin: Vector2i) -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(BORDER_SIZE * BORDER_SIZE)
	for z in range(-1, CHUNK_SIZE + 1):
		for x in range(-1, CHUNK_SIZE + 1):
			var local := Vector2i(x, z)
			var tile := _tile(bordered, local)
			if not _wet(tile):
				var cell := origin + local
				var tint: Color = ROAD if tile == World.Tile.PLAIN and _world._is_road(cell) else PALETTE[tile]
				var mottling := _noise.get_noise_2dv(Vector2(cell))
				colors[(z + 1) * BORDER_SIZE + x + 1] = tint.lightened(0.075 * maxf(mottling, 0.0)) \
					.darkened(0.11 * maxf(-mottling, 0.0))
	return colors


func _corner_color(bordered: PackedByteArray, colors: PackedColorArray, local: Vector2i,
		dx: Vector2i, dz: Vector2i) -> Color:
	var tint := Color(0.0, 0.0, 0.0, 0.0)
	var count := 0
	for sample: Vector2i in [local, local + dx, local + dz, local + dx + dz]:
		if not _wet(_tile(bordered, sample)):
			tint += colors[(sample.y + 1) * BORDER_SIZE + sample.x + 1]
			count += 1
	return tint / count


func _add_water_cell(surface: SurfaceTool, local: Vector2i, cell: Vector2i, tile: int,
		bordered: PackedByteArray) -> void:
	var center := Vector3(local.x, WATER_LEVEL, local.y)
	var pattern := _pattern(cell)
	var deep := PALETTE[tile].lightened(float(pattern % 9) * 0.008)
	var light := SHALLOWS
	for index in CORNERS.size():
		var a := CORNERS[index]
		var b := CORNERS[(index + 1) % CORNERS.size()]
		var first_color := light if _land_at_corner(bordered, local, a) else deep
		var last_color := light if _land_at_corner(bordered, local, b) else deep
		_triangle(surface, center, center + Vector3(a.x, 0.0, a.y), center + Vector3(b.x, 0.0, b.y),
			deep, first_color, last_color)
	if pattern % 7 == 0:
		var start := center + Vector3(float(pattern % 11 - 5) * 0.035, 0.005, float(pattern % 17 - 8) * 0.031)
		var foam := Color("91aeaa")
		_triangle(surface, start + Vector3(-0.22, 0.0, 0.015), start + Vector3(0.24, 0.0, 0.0),
			start + Vector3(0.06, 0.0, 0.034), foam, foam, foam)


func _land_at_corner(bordered: PackedByteArray, local: Vector2i, corner: Vector2) -> bool:
	var x := Vector2i(signi(int(corner.x * 2.0)), 0)
	var z := Vector2i(0, signi(int(corner.y * 2.0)))
	return not (_wet(_tile(bordered, local + x)) and _wet(_tile(bordered, local + z)))


func _pattern(cell: Vector2i) -> int:
	var mixed := (cell.x * 92837111) ^ (cell.y * 689287499) ^ _noise.seed
	return absi(mixed ^ (mixed >> 19))


func _add_grass(surface: SurfaceTool, center: Vector3, base: Color, pattern: int) -> void:
	var root := center + Vector3(float(pattern % 17 - 8) * 0.034, 0.008, float(pattern % 13 - 6) * 0.042)
	var tip := base.lerp(Color("b0ad6b"), 0.53)
	var leaf := base.darkened(0.10)
	for index in 3:
		var lean := Vector3(cos(index * 2.3 + pattern * 0.13), 0.0, sin(index * 2.3 + pattern * 0.13))
		var offset := lean * (0.052 + float(index) * 0.018)
		_triangle(surface, root + lean.cross(Vector3.UP) * 0.019, root + offset,
			root + offset * 1.4 + Vector3.UP * (0.115 + float((pattern + index) % 7) * 0.011), leaf, leaf, tip)


func _add_pebble(surface: SurfaceTool, center: Vector3, pattern: int) -> void:
	var base := center + Vector3(float(pattern % 17 - 8) * 0.037, 0.008, float(pattern % 13 - 6) * 0.046)
	var radius := 0.055 + float(pattern % 8) * 0.009
	var top := base + Vector3(-0.015, radius * 0.58, 0.0)
	var light := Color("9a9d8f")
	for index in 5:
		var angle := float(index) * TAU / 5.0 + float(pattern % 16)
		var next := angle + TAU / 5.0
		var a := base + Vector3(cos(angle), 0.0, sin(angle)) * radius
		var b := base + Vector3(cos(next), 0.0, sin(next)) * radius
		var shade := light.darkened(0.11 + index * 0.025)
		_triangle(surface, a, b, top, shade, shade, light)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_triangle(surface, a, b, c, tint, tint, tint)
	_triangle(surface, a, c, d, tint, tint, tint)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, first: Color, middle: Color, last: Color) -> void:
	surface.set_normal((c - a).cross(b - a).normalized())
	surface.set_color(first)
	surface.add_vertex(a)
	surface.set_color(middle)
	surface.add_vertex(b)
	surface.set_color(last)
	surface.add_vertex(c)
