extends RefCounted
## The wall walk crosses the lintel. Two independently hinged leaves swing
## toward local +Z, so the whole model can turn away from a moat.

const Placement = preload("res://scripts/building_placement.gd")
const Rampart = preload("res://scripts/rampart_mesh_3d.gd")
const DEPTH := Rampart.DEPTH
const EXTRA_HEIGHT := 1.25
const HINGE := 1.26
const OAK := Color("694831")
const END_GRAIN := Color("503622")
const STRAP := Color("48433e")
const RIVET := Color("857663")

static var _frames := {}
static var _leaves := {}
static var _timber: StandardMaterial3D
static var _metal: StandardMaterial3D

static func create(height: float) -> Node3D:
	if not _frames.has(height):
		_timber = Rampart.material(false).duplicate() as StandardMaterial3D
		_timber.resource_name = "timber"
		_metal = StandardMaterial3D.new()
		_metal.resource_name = "metal"
		_metal.vertex_color_use_as_albedo = true
		_metal.metallic = 0.42
		_metal.roughness = 0.64
		_frames[height] = _gallery(height)
		_leaves[height] = _door(height - 0.205)
	var model := Node3D.new()
	model.name = "Gatehouse"
	var gallery := MeshInstance3D.new()
	gallery.name = "Gallery"
	gallery.mesh = _frames[height]
	model.add_child(gallery)
	var clip := Animation.new()
	clip.length = 0.85
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "Left" if side < 0 else "Right"
		hinge.position.x = side * HINGE
		model.add_child(hinge)
		var door := MeshInstance3D.new()
		door.name = "Door"
		door.mesh = _leaves[height]
		door.rotation.y = 0.0 if side < 0 else PI
		hinge.add_child(door)
		var track := clip.add_track(Animation.TYPE_VALUE)
		clip.track_set_path(track, NodePath(str(hinge.name) + ":rotation:y"))
		clip.track_insert_key(track, 0.0, 0.0, -2.0)
		clip.track_insert_key(track, clip.length, side * PI * 0.5)
	var library := AnimationLibrary.new()
	library.add_animation(&"Open", clip)
	var player := AnimationPlayer.new()
	player.add_animation_library(&"", library)
	model.add_child(player)
	return model

static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _finish(mesh: ArrayMesh, st: SurfaceTool, material: Material) -> void:
	st.set_material(material)
	st.index()
	st.generate_tangents()
	st.commit(mesh)

static func _gallery(h: float) -> ArrayMesh:
	var frame := ArrayMesh.new()
	var stone := _surface()
	var oak := _surface()
	var iron := _surface()
	for side: float in [-1.0, 1.0]:
		var x := side * Placement.PIER_X
		# The two piers stay outside all three travel lanes.
		Rampart.block(stone, Vector3(x, h * 0.5 - 0.13, 0), Vector3(0.184, h, 0.72), Color("90897b"))
		for y: float in [0.095, h - 0.225]:
			Rampart.block(stone, Vector3(x, y, 0), Vector3(Placement.PIER_WIDTH, 0.17, Placement.PIER_DEPTH), Color("a39c8d"))
		Rampart.block(oak, Vector3(side * 1.286, h * 0.5 - 0.09, 0), Vector3(0.084, h - 0.16, 0.16), END_GRAIN)
		for face: float in [-1.0, 1.0]:
			Rampart.block(oak, Vector3(x, h * 0.5 - 0.09, face * 0.399), Vector3(0.101, h - 0.16, 0.08), OAK)
			for y: float in [0.31, h - 0.42]:
				Rampart.block(iron, Vector3(x, y, face * 0.404), Vector3(0.111, 0.062, 0.095), STRAP)
	# The dark subfloor closes the cracks between the planks.
	Rampart.block(oak, Vector3(0, h - 0.075, 0), Vector3(3, 0.046, DEPTH - 0.04), END_GRAIN)
	var shades := [Color("907054"), Color("887054"), Color("805d41"), Color("896545"), Color("987351")]
	for i in 18:
		var x := (i + 0.5) / 6.0 - 1.5
		Rampart.block(oak, Vector3(x, h - 0.028, 0), Vector3(1.0 / 6.0 - 0.005, 0.056, DEPTH),
			shades[i % shades.size()], Basis.IDENTITY, 0.69, false, Vector2(0.18 * i, 0.0))
	for z: float in [-0.52, 0.0, 0.52]:
		Rampart.block(oak, Vector3(0, h - 0.139, z), Vector3(3, 0.106, 0.134), END_GRAIN, Basis.IDENTITY, 0.52, true)
	for face: float in [-1.0, 1.0]:
		var z := face * 0.46
		Rampart.block(oak, Vector3(0, h + 0.988, z), Vector3(3, 0.092, 0.1), END_GRAIN, Basis.IDENTITY, 0.6, true)
		for x: float in [-1.42, -0.73, 0.73, 1.42]:
			Rampart.block(oak, Vector3(x, h + 0.5, z), Vector3(0.079, 1.0, 0.079), OAK)
			Rampart.block(iron, Vector3(x, h + 0.066, z), Vector3(0.095, 0.132, 0.095), STRAP)
			Rampart.block(iron, Vector3(x, h + 0.077, z + face * 0.048), Vector3(0.024, 0.024, 0.012), RIVET)
			var inward := -signf(x)
			Rampart.block(oak, Vector3(x + inward * 0.133, h + 0.824, z), Vector3(0.367, 0.052, 0.064),
				OAK, Basis(Vector3.BACK, inward * PI * 0.25), 0.65, true)
	# A stone breastwork along the rear of the gallery leaves both ends open.
	Rampart.block(stone, Vector3(0, h + 0.103, -0.562), Vector3(2.988, 0.206, 0.11), Color("8d8679"))
	Rampart.block(stone, Vector3(0, h + 0.232, -0.56), Vector3(3, 0.052, 0.12), Color("a99d85"))
	_roof(oak, stone, h + EXTRA_HEIGHT)
	_finish(frame, stone, Rampart.material(true))
	_finish(frame, oak, _timber)
	_finish(frame, iron, _metal)
	return frame

## Shallow pitched roof. Alternating half tiles at the verges break up the rows.
static func _roof(oak: SurfaceTool, stone: SurfaceTool, top: float) -> void:
	var shades := [Color("474e55"), Color("50575d"), Color("53585c"), Color("444b51"), Color("555c60")]
	var ridge := Vector3(0, top - 0.044, 0)
	for face: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.RIGHT, face * 0.235)
		Rampart.block(oak, ridge + tilt * Vector3(0, -0.034, face * 0.299),
			Vector3(3, 0.058, 0.607), END_GRAIN, tilt, 0.54, true)
		# The exposed lip sits 0.012 above the centre, the hidden edge 0.012 below.
		var fall := tilt * Basis(Vector3.UP, PI if face < 0 else 0.0)
		var pitch := fall * Basis(Vector3.RIGHT, -atan2(0.024, 0.15))
		for row in 5:
			var stagger := row % 2
			for tile in 22 + stagger:
				var start := maxf(0.0, tile - stagger * 0.5)
				var end := minf(22.0, tile + 1.0 - stagger * 0.5)
				var at := Vector3((start + end) * 1.5 / 22.0 - 1.5, 0.012, row * 0.12 + 0.047)
				_slate(stone, ridge + fall * at, pitch, (end - start) * 1.5 / 22.0 - 0.003,
					shades[(tile * 3 + row + tile / 4) % shades.size()])
		for side: float in [-1.0, 1.0]:
			Rampart.block(oak, ridge + tilt * Vector3(side * 1.485, 0.0, face * 0.296),
				Vector3(0.033, 0.059, 0.61), OAK, tilt)
	Rampart.block(oak, Vector3(0, top - 0.026, 0), Vector3(3, 0.052, 0.072), Color("605442"), Basis.IDENTITY, 0.6, true)

## Clipped corners and a shaded front edge keep the overlapping courses legible
## at game scale. The top samples a clean patch of the gallery's stone texture.
static func _slate(st: SurfaceTool, at: Vector3, turn: Basis, half: float, tint: Color) -> void:
	var rim := PackedVector3Array([Vector3(-half, 0, -0.076), Vector3(half, 0, -0.076),
		Vector3(half, 0, 0.054), Vector3(half - 0.022, 0, 0.076),
		Vector3(-half + 0.022, 0, 0.076), Vector3(-half, 0, 0.054)])
	var uv := Vector2(0.332, 0.674)
	st.set_normal(turn.y)
	st.set_color(tint.srgb_to_linear())
	for i: int in [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5]:
		st.set_uv(uv + Vector2(rim[i].x, rim[i].z) * 0.16)
		st.add_vertex(at + turn * rim[i])
	st.set_color(tint.darkened(0.5).srgb_to_linear())
	var down := Vector3.DOWN * 0.021
	for i in range(1, 6):
		var a := rim[i]
		var b := rim[(i + 1) % 6]
		var along := (b - a).normalized()
		st.set_normal(turn * Vector3.UP.cross(along))
		for point: Vector3 in [a, a + down, b, b, a + down, b + down]:
			st.set_uv(uv + Vector2(point.dot(along), -point.y) * 0.16)
			st.add_vertex(at + turn * point)

static func _door(top: float) -> ArrayMesh:
	var door := ArrayMesh.new()
	var oak := _surface()
	var iron := _surface()
	var width := HINGE - 0.007
	var shades := [Color("674028"), Color("704b2f"), Color("5f3e27"), Color("805235")]
	Rampart.block(oak, Vector3(width * 0.5, top * 0.5 + 0.034, 0), Vector3(width, top - 0.078, 0.047), END_GRAIN)
	for plank in 9:
		var x := (plank + 0.5) * width / 9.0
		Rampart.block(oak, Vector3(x, top * 0.5 + 0.031, 0), Vector3(width / 9.0 - 0.005, top - 0.062, 0.073),
			shades[plank % 4], Basis.IDENTITY, 0.65, false, Vector2(0.12 * plank, 0.0))
	for face: float in [-1.0, 1.0]:
		for share: float in [0.17, 0.5, 0.86]:
			var y := top * share
			Rampart.block(iron, Vector3(width * 0.5, y, face * 0.042), Vector3(width, 0.058, 0.017), STRAP)
			for stud: float in [0.075, 0.36, 0.78, 1.18]:
				Rampart.block(iron, Vector3(stud, y, face * 0.052), Vector3(0.026, 0.026, 0.018), RIVET, Basis(Vector3.BACK, PI / 4))
		Rampart.block(iron, Vector3(width - 0.039, top * 0.5 + 0.04, face * 0.04), Vector3(0.052, top - 0.09, 0.012), STRAP)
		Rampart.block(iron, Vector3(width - 0.135, top * 0.48, face * 0.054), Vector3(0.077, 0.16, 0.021), STRAP)
		Rampart.block(iron, Vector3(width - 0.135, top * 0.49, face * 0.072), Vector3(0.027, 0.086, 0.026), RIVET)
	for y: float in [0.17, 0.5, 0.86]:
		Rampart.block(iron, Vector3(0, y * top, 0), Vector3(0.058, 0.125, 0.113), STRAP)
	_finish(door, oak, _timber)
	_finish(door, iron, _metal)
	return door
