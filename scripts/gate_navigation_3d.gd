extends NavigationRegion3D

var _center := Vector2i.MAX
var _radius := -1
var _occupied: Dictionary = {}

func update_tiles(world, center: Vector2i, radius: int, occupied: Dictionary) -> void:
	if _center == center and _radius == radius and _occupied == occupied:
		return
	_center = center
	_radius = radius
	_occupied = occupied.duplicate()
	var mesh := NavigationMesh.new()
	var vertices := PackedVector3Array()
	var corners: Dictionary = {}
	var polygons: Array[PackedInt32Array] = []
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x * x + y * y > radius * radius:
				continue
			var tile := center + Vector2i(x, y)
			if occupied.has(tile) or not world.is_walkable(tile):
				continue
			var polygon := PackedInt32Array()
			# Doubled coordinates keep the shared half-tile corners exact.
			for offset: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var key := tile * 2 + offset
				if not corners.has(key):
					corners[key] = vertices.size()
					vertices.append(Vector3(key.x * 0.5, 0.0, key.y * 0.5))
				polygon.append(corners[key])
			polygons.append(polygon)
	mesh.vertices = vertices
	for polygon in polygons:
		mesh.add_polygon(polygon)
	navigation_mesh = mesh

func clear_tiles() -> void:
	if navigation_mesh != null:
		navigation_mesh = null
		_radius = -1
		_occupied.clear()
