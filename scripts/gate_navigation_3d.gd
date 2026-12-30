extends NavigationRegion3D

var _center := Vector2i.MAX
var _radius := -1
var _occupied: Dictionary = {}
var _walkable := PackedByteArray()
var _vertices := PackedVector3Array()
var _polygons: Array[PackedInt32Array] = []
var _offsets: Array[Vector2i] = []
var _stride := 0

# Corners and polygon indices depend only on the radius. Shift the region
# with the camera and reuse terrain samples where the two disks overlap.
func _make_grid(radius: int) -> void:
	_stride = 2 * radius + 1
	var width := _stride + 1
	_vertices.resize(width * width)
	_polygons.clear()
	_offsets.clear()
	for y in width:
		for x in width:
			var i := y * width + x
			var offset := Vector2i(x - radius, y - radius)
			_vertices[i] = Vector3(offset.x - 0.5, 0.0, offset.y - 0.5)
			if offset.length_squared() <= radius * radius:
				_offsets.append(offset)
				_polygons.append(PackedInt32Array([i, i + 1, i + width + 1, i + width]))

func invalidate_ground() -> void:
	_walkable.clear()

func update_tiles(world, center: Vector2i, radius: int, occupied: Dictionary) -> void:
	if _stride != 2 * radius + 1:
		_make_grid(radius)
		invalidate_ground()
	var reuse := not _walkable.is_empty()
	if reuse and _center == center and _occupied == occupied:
		return
	var mesh := NavigationMesh.new()
	mesh.vertices = _vertices
	var ground := PackedByteArray()
	ground.resize(_stride * _stride)
	var middle := radius * (_stride + 1)
	for i in _offsets.size():
		var offset := _offsets[i]
		var tile := center + offset
		var index := middle + offset.y * _stride + offset.x
		if reuse and tile.distance_squared_to(_center) <= _radius * _radius:
			var old := tile - _center
			ground[index] = _walkable[middle + old.y * _stride + old.x]
		else:
			ground[index] = int(world.is_walkable(tile))
		if ground[index] != 0 and not occupied.has(tile):
			mesh.add_polygon(_polygons[i])
	_center = center
	_radius = radius
	_walkable = ground
	_occupied = occupied.duplicate()
	position = Vector3(center.x, 0.0, center.y)
	navigation_mesh = mesh

func clear_tiles() -> void:
	if navigation_mesh != null:
		navigation_mesh = null
		_radius = -1
		_occupied.clear()
		invalidate_ground()
