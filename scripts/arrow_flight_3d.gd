extends Node3D
## Shows an arrow for a shot the server has already resolved. It never decides whether the shot hits.

const SPEED := 17.0
const GRAVITY := 9.8
const STUCK_SECONDS := 3.2

static var _mesh: ArrayMesh
static var _tow: SphereMesh

var _velocity := Vector3.ZERO
var _finish := Vector3.ZERO
var _left := 0.0
var _stuck := -1.0
var _target: Node3D
var _landed: Callable
var _sparks: Node
var _spark_in := 0.0
var _lamp: OmniLight3D

static func flight_time(distance: float) -> float:
	return maxf(0.05, distance / SPEED)

func setup(start: Vector3, finish: Vector3, target: Node3D, landed: Callable) -> void:
	name = "Arrow"
	_left = flight_time(start.distance_to(finish))
	_finish = finish
	_target = target
	_landed = landed
	position = start
	_velocity = (finish - start) / _left + Vector3.UP * GRAVITY * _left * 0.5
	var shaft := MeshInstance3D.new()
	shaft.mesh = arrow_mesh()
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	_aim()

## Wraps the head in burning tow.
func kindle(effects: Node) -> void:
	_sparks = effects
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("ff9440")
	_lamp.light_energy = 1.6
	_lamp.omni_range = 2.4
	add_child(_lamp)
	var ember := MeshInstance3D.new()
	ember.mesh = _tow_mesh()
	ember.rotation.x = PI * 0.5
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ember)

func _process(delta: float) -> void:
	if is_instance_valid(_sparks) and _stuck < 0.5:
		_spark_in -= delta
		if _spark_in <= 0.0:
			_spark_in = 0.016
			# The tail stays even when a frame takes long.
			for share: float in [0.0, 0.33, 0.66]:
				_sparks.puff(&"spark", global_position - (_velocity * delta * share if _stuck < 0.0 else Vector3.ZERO), 1, Color("ff9a3c"), 0.02)
	if _stuck >= 0.0:
		_stuck += delta
		if _stuck >= STUCK_SECONDS:
			queue_free()
		return
	var step := minf(delta, _left)
	position += _velocity * step - Vector3.UP * GRAVITY * step * step * 0.5
	_velocity.y -= GRAVITY * step
	_aim()
	_left -= step
	if _left <= 0.0001:
		_stick()

func _stick() -> void:
	_stuck = 0.0
	position = _finish
	if is_instance_valid(_target) and _target.is_inside_tree():
		# Follow the body that was hit, including while it falls.
		reparent(_target)
	_landed.call(_finish)

func _aim() -> void:
	if _velocity.length_squared() > 0.001:
		var side := Vector3.UP if absf(_velocity.normalized().y) < 0.98 else Vector3.RIGHT
		basis = Basis.looking_at(_velocity, side, true)

# All burning arrows share the tow, so that its shader is built only once.
static func _tow_mesh() -> SphereMesh:
	if _tow == null:
		_tow = SphereMesh.new()
		_tow.radius = 0.038
		_tow.height = 0.11
		_tow.radial_segments = 8
		_tow.rings = 4
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color(2.6, 1.15, 0.30)
		_tow.material = glow
	return _tow

static func arrow_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [
		[Vector3(0.018, 0.018, 0.46), Vector3(0, 0, -0.23), Color("9a744b")],
		[Vector3(0.036, 0.036, 0.07), Vector3(0, 0, 0.0), Color("8d9497")],
		[Vector3(0.075, 0.008, 0.10), Vector3(0, 0, -0.42), Color("ded8c6")],
		[Vector3(0.008, 0.075, 0.10), Vector3(0, 0, -0.42), Color("ded8c6")],
	]:
		var box := BoxMesh.new()
		box.size = part[0]
		var arrays := box.get_mesh_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			tool.set_color(part[2])
			tool.set_normal(normals[index])
			tool.add_vertex(vertices[index] + part[1])
	_mesh = tool.commit()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.85
	_mesh.surface_set_material(0, paint)
	return _mesh
