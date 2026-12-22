extends RefCounted
## Builds one colored mesh per animated body part, in the bone's local space.

const SIDES := 12

static var _sphere: SphereMesh
static var _box: BoxMesh
static var _paint: StandardMaterial3D

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func oval(center: Vector3, radii: Vector3, color: Color, tilt := 0.0) -> void:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radial_segments = SIDES
		_sphere.rings = 6
	var pose := Basis(Vector3.RIGHT, tilt).scaled_local(radii * 2.0)
	_append(_sphere, Transform3D(pose, center), color)


func block(center: Vector3, size: Vector3, color: Color, tilt := 0.0) -> void:
	if _box == null:
		_box = BoxMesh.new()
	var pose := Basis(Vector3.BACK, tilt).scaled_local(size)
	_append(_box, Transform3D(pose, center), color)


func sleeve(first: Vector3, last: Vector3, upper: float, lower: float, depth: float, color: Color) -> void:
	var axis := last - first
	var length := axis.length()
	var rotation := Quaternion(Vector3.UP, axis / length)
	var pose := Transform3D(Basis(rotation), first)
	loft([
		Vector4(-0.025, upper * 0.76, upper * depth * 0.76, 0.0),
		Vector4(length * 0.16, upper, upper * depth, 0.0),
		Vector4(length * 0.65, lerpf(upper, lower, 0.55), lerpf(upper, lower, 0.55) * depth, 0.0),
		Vector4(length + 0.022, lower, lower * depth, 0.0),
	], color, pose)


## Each ring contains height, half-width, half-depth and forward offset.
func loft(rings: Array[Vector4], color: Color, pose := Transform3D.IDENTITY) -> void:
	var start := _vertices.size()
	var last := rings.size() - 1
	for index in rings.size():
		var ring := rings[index]
		var previous := rings[maxi(0, index - 1)]
		var next := rings[mini(last, index + 1)]
		for side in SIDES:
			var angle := TAU * float(side) / float(SIDES)
			var x := cos(angle)
			var z := sin(angle)
			var tangent := Vector3(-ring.y * z, 0, ring.z * x)
			var rise := Vector3((next.y - previous.y) * x, next.x - previous.x,
				(next.z - previous.z) * z + next.w - previous.w)
			var vertex := Vector3(ring.y * x, ring.x, ring.w + ring.z * z)
			_vertices.append(pose * vertex)
			_normals.append(pose.basis * rise.cross(tangent).normalized())
			_colors.append(color)
			if index == 0:
				continue
			var bottom := start + (index - 1) * SIDES
			var top := bottom + SIDES
			var neighbor := (side + 1) % SIDES
			_indices.append_array(PackedInt32Array([
				bottom + side, bottom + neighbor, top + neighbor,
				bottom + side, top + neighbor, top + side,
			]))
	_cap(rings[0], start, Vector3.DOWN, color, pose)
	_cap(rings[last], start + last * SIDES, Vector3.UP, color, pose)


func _cap(ring: Vector4, edge: int, normal: Vector3, color: Color, pose: Transform3D) -> void:
	var start := _vertices.size()
	_vertices.append(pose * Vector3(0, ring.x, ring.w))
	_normals.append(pose.basis * normal)
	_colors.append(color)
	for index in SIDES:
		_vertices.append(_vertices[edge + index])
		_normals.append(pose.basis * normal)
		_colors.append(color)
		var a := start + 1 + index
		var b := start + 1 + (index + 1) % SIDES
		_indices.append_array(PackedInt32Array([start, a, b] if normal.y > 0 else [start, b, a]))


func _append(source: PrimitiveMesh, pose: Transform3D, color: Color) -> void:
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var start := _vertices.size()
	var normal_basis := pose.basis.inverse().transposed()
	for index in vertices.size():
		_vertices.append(pose * vertices[index])
		_normals.append((normal_basis * normals[index]).normalized())
		_colors.append(color)
	for index in indices:
		_indices.append(start + index)


func build_mesh() -> ArrayMesh:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.93
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint)
	return mesh


func attach_to(parent: Node3D) -> void:
	var visual := MeshInstance3D.new()
	visual.name = "BodyMesh"
	visual.mesh = build_mesh()
	parent.add_child(visual)
