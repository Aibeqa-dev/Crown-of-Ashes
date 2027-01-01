extends Node3D
## The pieces of a split shield. They fly off, land, lie for a while and sink into the ground. Only this client sees them.

const MODEL := "res://art/ash/tools/raid_shield.glb"
## Where the boards part, across the front of the shield. The last piece is the first one to break off.
const SEEDS: Array[Vector2] = [Vector2(-0.24, -0.06), Vector2(-0.06, 0.20), Vector2(0.00, -0.20), Vector2(0.15, 0.02), Vector2(0.25, -0.24), Vector2(0.24, 0.24)]
# Shields split along the grain, so the pieces are longer than wide.
const GRAIN := Vector2(1.5, 1.0)
const GRAVITY := 7.5
const LIE_SECONDS := 9.0
const SINK_SECONDS := 1.5
const MAX_SHARDS := 40
const THICKNESS := 0.03
## Thin chips of wood that fly along with the pieces.
const CHIPS := 9
const CHIPS_OF_CRACK := 4

static var _pieces: Array[Dictionary] = []
static var _chip: BoxMesh
static var _flying: Array[Node3D] = []

var _ground: Callable
var _landed: Callable
var _speed := Vector3.ZERO
var _spin := Vector3.ZERO
var _age := 0.0
var _resting := false

## Throws the pieces off. `chip` breaks off only the corner that goes first.
static func scatter(holder: Node3D, at: Transform3D, push: Vector3, chip: bool, ground: Callable, landed: Callable) -> void:
	var pieces := pieces_of()
	for index in pieces.size():
		if chip != (index == pieces.size() - 1):
			continue
		var shard := _throw(holder, at, pieces[index].middle, push, 1.0, ground, landed)
		shard.add_child(_part(pieces[index], Vector3.ZERO))
	for _index in CHIPS_OF_CRACK if chip else CHIPS:
		var from := Vector3(randf_range(-0.28, 0.28), randf_range(-0.28, 0.28), 0.02)
		var shard := _throw(holder, at, from, push, 1.5, ground, func(_at: Vector3) -> void: pass)
		var sliver := MeshInstance3D.new()
		sliver.mesh = _chip_mesh()
		sliver.scale = Vector3(randf_range(0.6, 1.4), randf_range(0.5, 1.5), 1.0)
		shard.add_child(sliver)
	_flying = _flying.filter(func(node: Variant) -> bool: return is_instance_valid(node))
	while _flying.size() > MAX_SHARDS:
		_flying.pop_front().queue_free()

static func _throw(holder: Node3D, at: Transform3D, from: Vector3, push: Vector3, force: float, ground: Callable, landed: Callable) -> Node3D:
	var shard := new()
	shard.name = "ShieldShard"
	shard._ground = ground
	shard._landed = landed
	shard.transform = at.translated_local(from)
	var out := (at.basis * from).normalized()
	shard._speed = push * randf_range(0.5, 1.0) + (out * randf_range(0.8, 1.7) + Vector3.UP * randf_range(1.3, 2.6)) * force
	shard._spin = Vector3(randf_range(-9, 9), randf_range(-5, 5), randf_range(-9, 9))
	holder.add_child(shard)
	_flying.append(shard)
	return shard

static func _chip_mesh() -> BoxMesh:
	if _chip == null:
		_chip = BoxMesh.new()
		_chip.size = Vector3(0.022, 0.13, 0.012)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color("9c7a50")
		wood.roughness = 0.95
		_chip.material = wood
	return _chip

## The shield without the corner that has broken off.
static func cracked() -> Node3D:
	var shield := Node3D.new()
	for piece in pieces_of().slice(0, -1):
		shield.add_child(_part(piece, piece.middle))
	return shield

static func _part(piece: Dictionary, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = piece.mesh
	part.position = at
	return part

## The model cut once for everybody.
static func pieces_of() -> Array[Dictionary]:
	if not _pieces.is_empty():
		return _pieces
	var model := (load(MODEL) as PackedScene).instantiate()
	for index in SEEDS.size():
		_pieces.append({"mesh": ArrayMesh.new(), "middle": Vector3(SEEDS[index].x, SEEDS[index].y, 0.02)})
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in node.mesh.get_surface_count():
			_cut(node, surface)
	model.free()
	return _pieces

static func _cut(node: MeshInstance3D, surface: int) -> void:
	var arrays := node.mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var paint := node.mesh.surface_get_material(surface).duplicate() as BaseMaterial3D
	# The broken edge is open, so the inside shows.
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shares: Array[PackedInt32Array] = []
	for _index in SEEDS.size():
		shares.append(PackedInt32Array())
	for corner in range(0, corners.size(), 3):
		var middle := (points[corners[corner]] + points[corners[corner + 1]] + points[corners[corner + 2]]) / 3.0
		shares[_nearest(Vector2(middle.x, middle.y))].append_array(corners.slice(corner, corner + 3))
	for index in SEEDS.size():
		if shares[index].is_empty():
			continue
		var mesh: ArrayMesh = _pieces[index].mesh
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _share_of(arrays, shares[index], _pieces[index].middle))
		mesh.surface_set_material(mesh.get_surface_count() - 1, paint)

static func _nearest(point: Vector2) -> int:
	# Splinters: the line of the break is not straight.
	point.x += 0.022 * sin(point.y * 71.0) + 0.012 * sin(point.y * 163.0)
	var best := 0
	for index in SEEDS.size():
		if ((point - SEEDS[index]) * GRAIN).length_squared() < ((point - SEEDS[best]) * GRAIN).length_squared():
			best = index
	return best

static func _share_of(arrays: Array, corners: PackedInt32Array, middle: Vector3) -> Array:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	for corner in corners:
		tool.set_normal(arrays[Mesh.ARRAY_NORMAL][corner])
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			tool.set_uv(arrays[Mesh.ARRAY_TEX_UV][corner])
		if tangents != null:
			tool.set_tangent(Plane(tangents[corner * 4], tangents[corner * 4 + 1], tangents[corner * 4 + 2], tangents[corner * 4 + 3]))
		if arrays[Mesh.ARRAY_COLOR] != null:
			tool.set_color(arrays[Mesh.ARRAY_COLOR][corner])
		tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][corner] - middle)
	tool.index()
	return tool.commit_to_arrays()

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_age += delta
	if _resting:
		if _age > LIE_SECONDS:
			position.y -= delta * 0.12
		if _age > LIE_SECONDS + SINK_SECONDS:
			queue_free()
		return
	_speed.y -= GRAVITY * delta
	position += _speed * delta
	if _spin.length_squared() > 0.01:
		basis = Basis(_spin.normalized(), _spin.length() * delta) * basis
	var floor_y: float = _ground.call(Vector2(position.x, position.z)).y + THICKNESS
	if position.y > floor_y:
		return
	position.y = floor_y
	if _speed.y < -1.2:
		_landed.call(position)
	_speed = Vector3(_speed.x * 0.5, -_speed.y * 0.28, _speed.z * 0.5)
	_spin *= 0.45
	_lie_flat(0.45)
	if _speed.length_squared() < 0.12:
		_lie_flat(1.0)
		_resting = true

# Turns the nearer side of the boards to the ground.
func _lie_flat(share: float) -> void:
	var face := basis.z.normalized()
	var wanted := Vector3.UP if face.y >= 0.0 else Vector3.DOWN
	var axis := face.cross(wanted)
	if axis.length_squared() > 0.0001:
		basis = Basis(axis.normalized(), face.angle_to(wanted) * share) * basis
