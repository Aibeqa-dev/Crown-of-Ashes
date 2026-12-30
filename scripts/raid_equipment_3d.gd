extends RefCounted
## Small, shared meshes for the equipment that identifies raid specialists.

static var _parts := {}

static func dress(body: Node3D, role: String) -> void:
	match role:
		"standard_bearer":
			_box(body, Vector3(0.055, 2.06, 0.055), Vector3(0.21, 1.21, 0.26), Color("3d2a21"))
			_box(body, Vector3(0.57, 0.58, 0.018), Vector3(-0.035, 1.84, 0.27), Color("8d332c"))
			_box(body, Vector3(0.41, 0.040, 0.022), Vector3(-0.041, 1.66, 0.27), Color("bf9a5d"))
		"drummer":
			var drum := MeshInstance3D.new()
			if not _parts.has("drum"):
				var shape := CylinderMesh.new()
				shape.top_radius = 0.24
				shape.bottom_radius = 0.22
				shape.height = 0.28
				shape.radial_segments = 12
				shape.rings = 1
				shape.material = _material(Color("814f31"))
				_parts.drum = shape
			drum.mesh = _parts.drum
			drum.position = Vector3(0.21, 0.76, -0.25)
			body.add_child(drum)
		"ladderman":
			var carried := ladder(1.65)
			carried.position = Vector3(0.0, 0.42, 0.29)
			carried.rotation.z = -0.23
			body.add_child(carried)

static func ladder(height: float) -> Node3D:
	var ladder_node := Node3D.new()
	var oak := Color("785435")
	for x in [-0.21, 0.21]:
		_box(ladder_node, Vector3(0.068, height, 0.07), Vector3(x, height * 0.5, 0), oak)
	for index in range(1, ceili(height / 0.24)):
		_box(ladder_node, Vector3(0.44, 0.045, 0.056), Vector3(0, index * 0.24, 0), oak)
	return ladder_node

static func _box(parent: Node3D, size: Vector3, offset: Vector3, color: Color) -> void:
	var key := str(size) + color.to_html()
	if not _parts.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = _material(color)
		_parts[key] = mesh
	var piece := MeshInstance3D.new()
	piece.mesh = _parts[key]
	piece.position = offset
	parent.add_child(piece)

static func _material(color: Color) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.89
	return surface
