extends RefCounted
## A straight bay, including its parapet, has one surface. Joints reuse the
## same square core and short end pieces, which can pitch independently.

const Line = preload("res://scripts/fence_line.gd")
const BASE := Line.HALF_WIDTH * 2.0
const DEPTH := preload("res://scripts/fort_ladder_path.gd").HALF_WIDTH * 2.0
const PARAPET := 0.26
const NORTH := 1
const SOUTH := 2
const WEST := 4
const EAST := 8
const STONE := preload("res://GraphicsOverhaul/Materials/textures/masonry_grain.jpg")
const STONE_NORMAL := preload("res://GraphicsOverhaul/Materials/textures/masonry_normal.jpg")
const OAK := preload("res://GraphicsOverhaul/Materials/textures/timber_grain.jpg")
const OAK_NORMAL := preload("res://GraphicsOverhaul/Materials/textures/timber_normal.jpg")

static var _materials := {}
static var _sections := {}
static var _cube := BoxMesh.new().get_mesh_arrays()

static func section(stone: bool, height: float, length: float, edges: int, alternate := false) -> ArrayMesh:
	var key := [stone, height, length, edges, alternate]
	if _sections.has(key):
		return _sections[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Adjacent faces share a full repeat instead of restarting at every seam.
	var uv_shift := Vector2(0.5 if alternate else 0.0, 0.0)
	var straight := is_equal_approx(length, 1.0)
	var width := DEPTH if straight else BASE
	if stone:
		_masonry(st, height, length, width, uv_shift)
	else:
		_timbers(st, height, length, width, uv_shift)
	for edge: int in [NORTH, SOUTH, WEST, EAST]:
		if edges & edge:
			var turn := Basis(Vector3.UP, {NORTH: 0.0, SOUTH: PI, WEST: PI * 0.5, EAST: -PI * 0.5}[edge])
			if not straight:
				# A return has an overhang on the exposed sides only.
				var lip := (DEPTH - BASE) * 0.5
				var tint := Color("aba490") if stone else Color("845638")
				var end := turn * Vector3(0, height - 0.056, -(BASE + lip) * 0.5)
				block(st, end, Vector3(1.0, 0.112, lip), tint, turn)
			_parapet(st, stone, height, length, turn)
	st.set_material(material(stone))
	st.index()
	st.generate_tangents()
	var mesh := st.commit()
	_sections[key] = mesh
	return mesh

static func material(stone: bool) -> StandardMaterial3D:
	if not _materials.has(stone):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = STONE if stone else OAK
		mat.normal_enabled = true
		mat.normal_texture = STONE_NORMAL if stone else OAK_NORMAL
		mat.normal_scale = 0.85
		mat.roughness = 0.94
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_materials[stone] = mat
	return _materials[stone]

static func _masonry(st: SurfaceTool, h: float, length: float, width: float, uv_shift: Vector2) -> void:
	# Recessed wall face, projecting string course, dressed flagstones.
	block(st, Vector3(0, (h - 0.22) * 0.5, 0), Vector3(length, h + 0.02, BASE - 0.036), Color("85837e"), Basis.IDENTITY, 0.5, false, uv_shift)
	block(st, Vector3(0, h - 0.085, 0), Vector3(length, 0.052, width - 0.012), Color("aba699"))
	block(st, Vector3(0, h - 0.030, 0), Vector3(length, 0.058, width - 0.004), Color("8c8375"))
	if width > BASE:
		block(st, Vector3(0, h - 0.148, 0), Vector3(length, 0.075, width - 0.14), Color("959285"))
	# Sample the light interior of a single stone for the flagstones above.
	var count := maxi(1, roundi(length * 3.0))
	var step := length / count
	for i in count:
		var x := (i + 0.5) * step - length * 0.5
		block(st, Vector3(x, h - 0.03, 0), Vector3(step - 0.005, 0.06, width),
			Color("aba490") if i % 2 == 0 else Color("a7a18f"), Basis.IDENTITY, 0.033, false, Vector2(0.332 + uv_shift.x * 0.04, 0.674))

static func _timbers(st: SurfaceTool, h: float, length: float, width: float, uv_shift: Vector2) -> void:
	# Squared oak posts sit against a dark backing so the seams stay closed.
	var count := maxi(1, roundi(length * 6.0))
	var step := length / count
	block(st, Vector3(0, h * 0.5 - 0.10, 0), Vector3(length, h + 0.04, BASE - 0.12), Color("573217"))
	block(st, Vector3(0, h - 0.042, 0), Vector3(length, 0.082, width - 0.002), Color("492c18"))
	var shades := [Color("835734"), Color("68452c"), Color("765033"), Color("805536")]
	for i in count:
		var x := (i + 0.5) * step - length * 0.5
		block(st, Vector3(x, h * 0.5 - 0.10, 0), Vector3(step - 0.009, h + 0.04, BASE - 0.076 - (i % 3) * 0.006), shades[i % 4], Basis.IDENTITY, 0.5, false, uv_shift)
		block(st, Vector3(x, h - 0.041, 0), Vector3(step - 0.006, 0.082, width),
			Color("8f623e") if i % 2 == 0 else Color("805636"), Basis.IDENTITY, 0.75, false, uv_shift)
	if width > BASE:
		for x: float in [-0.32, 0.32]:
			block(st, Vector3(x, h - 0.134, 0), Vector3(0.112, 0.104, width - 0.04), Color("663e22"))
	for side: float in [-1.0, 1.0]:
		var z := side * (Line.HALF_WIDTH - 0.036)
		for y: float in [0.28, h - 0.19]:
			block(st, Vector3(0, y, z), Vector3(length, 0.112, 0.052), Color("633f26"), Basis.IDENTITY, 0.68, true)
			if length > 0.5:
				for x: float in [-length * 0.36, length * 0.36]:
					block(st, Vector3(x, y, z + side * 0.029), Vector3(0.034, 0.034, 0.014), Color("503c2a"))

static func _parapet(st: SurfaceTool, stone: bool, h: float, length: float, turn: Basis) -> void:
	var z := -DEPTH * 0.5 + 0.081
	var sill := Color("ada393") if stone else Color("573a26")
	block(st, turn * Vector3(0, h + (0.03 if absf(turn.z.z) > 0.5 else 0.029), z), Vector3(length, 0.062, 0.146), sill, turn, 0.4, true)
	# The two merlons are set back from the ends to leave room at a bend.
	for side: float in [-1.0, 1.0]:
		var x := length * side * 0.23
		var width := length * 0.235
		var body := Color("b7ae9c") if stone else Color("70482d")
		var cap := Color("c1b5a1") if stone else Color("946746")
		block(st, turn * Vector3(x, h + 0.142, z), Vector3(width, 0.168, 0.13), body, turn)
		block(st, turn * Vector3(x, h + PARAPET - 0.018, z), Vector3(width + 0.017, 0.036, 0.162), cap, turn, 0.3)

## Local UVs run vertically on posts, along beams and across the walking deck.
static func block(st: SurfaceTool, at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, scale := 0.52, beam := false, shift := Vector2.ZERO) -> void:
	var corners: PackedVector3Array = _cube[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _cube[Mesh.ARRAY_NORMAL]
	var origin := turn.transposed() * at
	st.set_color(tint.srgb_to_linear())
	for index: int in _cube[Mesh.ARRAY_INDEX]:
		var local := corners[index] * size
		var p := local + origin
		var n := normals[index]
		var uv := Vector2(p.x, -p.y)
		if absf(n.y) > 0.5:
			uv = Vector2(p.x, p.z)
		elif absf(n.x) > 0.5:
			uv = Vector2(p.z, -p.y)
		st.set_uv((Vector2(uv.y, uv.x) if beam else uv) * scale + shift)
		st.set_normal(turn * n)
		st.add_vertex(at + turn * local)
