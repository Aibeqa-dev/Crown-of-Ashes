extends RefCounted
## Small, shared meshes for the equipment that identifies raid specialists.

const WallLadder = preload("res://scripts/fort_ladder_path.gd")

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

static func wall_ladder(rise: float) -> Node3D:
	var ladder_node := Node3D.new()
	ladder_node.name = "PlayerWallLadder"
	var rail_height := rise + WallLadder.RAIL_EXTENSION
	for side in [-1.0, 1.0]:
		var x: float = side * 0.18
		_box(ladder_node, Vector3(0.058, rail_height, 0.065), Vector3(x, rail_height * 0.5, 0.0), Color("67482c"))
		for y: float in [rise * 0.29, rise - 0.13]:
			_box(ladder_node, Vector3(0.067, 0.065, 0.26), Vector3(x, y, -0.139), Color("554b42"))
	var rungs := 1 + floori((rise + 0.04 - WallLadder.FIRST_RUNG) / WallLadder.RUNG_SPACING)
	for step in rungs:
		var rung_y := WallLadder.FIRST_RUNG + step * WallLadder.RUNG_SPACING
		_box(ladder_node, Vector3(0.36, 0.036, 0.053), Vector3(0.0, rung_y, 0.0), Color("937049"))
	return ladder_node

static func log_rig(loaded: bool) -> Node3D:
	var rig := Node3D.new()
	var oak := Color("795237")
	for side: float in [-1.0, 1.0]:
		_box(rig, Vector3(0.085, 1.15, 0.08), Vector3(side * 0.39, 0.575, 0.26), oak)
		_box(rig, Vector3(0.085, 0.11, 0.65), Vector3(side * 0.39, 0.07, -0.07), oak)
	_box(rig, Vector3(0.86, 0.09, 0.10), Vector3(0, 1.08, 0.26), oak)
	if loaded:
		for slot in range(3):
			_box(rig, Vector3(0.70, 0.105, 0.105), Vector3(0, 0.85 + slot * 0.07, slot * -0.10), oak.lightened(0.10))
	return rig

static func cauldron() -> Node3D:
	var pot := MeshInstance3D.new()
	if not _parts.has("cauldron"):
		var shape := CylinderMesh.new()
		shape.top_radius = 0.28
		shape.bottom_radius = 0.17
		shape.height = 0.28
		shape.radial_segments = 12
		shape.rings = 1
		shape.material = _material(Color("423b37"))
		_parts.cauldron = shape
	pot.mesh = _parts.cauldron
	return pot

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
