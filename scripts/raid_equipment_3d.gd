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

## One vertex-coloured mesh per stair height. A full staircase costs one draw
## per pass, including its handrails, braces, posts and the turning platform.
static func wall_ladder(rise: float) -> Node3D:
	var stairs := MeshInstance3D.new()
	stairs.name = "PlayerWallStairs"
	var key := "stairs:%d" % roundi(rise * 100.0)
	if not _parts.has(key):
		_parts[key] = _stair_mesh(rise)
	stairs.mesh = _parts[key]
	return stairs

static func _stair_mesh(rise: float) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("82552f")
	var post := Color("543820")
	var boards := [Color("a57744"), Color("967042"), Color("ac8052")]
	var iron := Color("4c4740")
	var x0 := WallLadder.START_X
	var x1 := WallLadder.END_X
	var outer := WallLadder.LOWER + 0.5 * WallLadder.WIDTH
	var inner := WallLadder.UPPER - 0.5 * WallLadder.WIDTH
	var back := x1 + 0.285
	var half := rise * 0.5
	var depth := WallLadder.TREAD
	for flight in 2:
		var lower := flight == 0
		var z := WallLadder.LOWER if lower else WallLadder.UPPER
		var a := x0 if lower else x1
		var b := x1 if lower else x0
		var base := half * flight
		for step in WallLadder.STEPS:
			var x := lerpf(a, b, (step + 0.5) / WallLadder.STEPS)
			var y := base + half * (step + 0.5) / WallLadder.STEPS
			_board(mesh, Vector3(x, y - 0.032, z), Vector3(depth + 0.012, 0.064, WallLadder.WIDTH), boards[(step + flight) % 3])
		for side: float in [-1.0, 1.0]:
			var edge := z + side * 0.176
			_beam(mesh, Vector3(a, base - 0.02, edge), Vector3(b, base + half - 0.02, edge), 0.067, post)
		# A single open side at the foot and the top lets the character enter and leave.
		var rail_z := outer - 0.018 if lower else WallLadder.UPPER + 0.20
		_beam(mesh, Vector3(a, base + 0.42, rail_z), Vector3(b, base + half + 0.42, rail_z), 0.041, wood)
		for tip: bool in [false, true]:
			var x := b if tip else a
			var y := base + (half if tip else 0.0)
			_beam(mesh, Vector3(x, y - 0.045, rail_z), Vector3(x, y + 0.46, rail_z), 0.049, post)
			_board(mesh, Vector3(x, y + 0.383, rail_z), Vector3(0.055, 0.028, 0.055), iron)
	# Planked half-landing and exit bridge to the wall.
	for i in 3:
		_board(mesh, Vector3(x1 + 0.095 * (i + 0.5), half - 0.032, (outer + inner) * 0.5),
			Vector3(0.093, 0.064, outer - inner), boards[i])
		_board(mesh, Vector3(x0 + 0.10, rise - 0.032, inner * (i + 0.5) / 3.0),
			Vector3(0.31, 0.063, inner / 3.0), boards[i])
	for z: float in [inner + 0.035, outer - 0.035]:
		_beam(mesh, Vector3(back - 0.04, -0.115, z), Vector3(back - 0.04, half + 0.46, z), 0.068, post)
		_beam(mesh, Vector3(x1, half - 0.10, z), Vector3(back, half - 0.10, z), 0.078, wood)
		_board(mesh, Vector3(back - 0.04, half + 0.36, z), Vector3(0.076, 0.042, 0.076), iron)
	_beam(mesh, Vector3(back - 0.04, half + 0.416, inner), Vector3(back - 0.04, half + 0.416, outer), 0.048, wood)
	_beam(mesh, Vector3(back - 0.04, 0.04, inner), Vector3(back - 0.04, half - 0.09, outer), 0.057, post)
	_beam(mesh, Vector3(x0, -0.12, WallLadder.UPPER), Vector3(x0, rise - 0.05, WallLadder.UPPER), 0.083, post)
	_beam(mesh, Vector3(x0, half * 0.55, WallLadder.UPPER), Vector3(x1, half - 0.05, WallLadder.UPPER), 0.062, wood)
	var timber := _material(Color.WHITE)
	timber.vertex_color_use_as_albedo = true
	mesh.set_material(timber)
	mesh.index()
	return mesh.commit()

static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, colour: Color) -> void:
	var axis := (b - a).normalized()
	var cross := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.99 else Vector3.UP).normalized()
	_board(st, (a + b) * 0.5, Vector3(width, a.distance_to(b), width), colour, Basis(cross, axis, cross.cross(axis)))

static func _board(st: SurfaceTool, at: Vector3, size: Vector3, colour: Color, basis := Basis.IDENTITY) -> void:
	if not _parts.has("cube"):
		_parts.cube = BoxMesh.new().get_mesh_arrays()
	var cube: Array = _parts.cube
	var corners: PackedVector3Array = cube[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = cube[Mesh.ARRAY_NORMAL]
	for index: int in cube[Mesh.ARRAY_INDEX]:
		st.set_color(colour.srgb_to_linear())
		st.set_normal(basis * normals[index])
		st.add_vertex(at + basis * (corners[index] * size))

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
