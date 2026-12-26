extends Node3D
## Leaves that the wind tears off the trees in sight. A breeze carries a few of them in autumn, a storm carries many.

const LOOSE := 90
const TORN := 260
const LOW_SHARE := 0.35
const GREEN := Color("6f8a3a")
const GOLD := Color("d8902f")
## Height of the crowns that the leaves come from.
const CROWN := Vector2(0.9, 2.1)
const POINTS := 96

var _loose: CPUParticles3D
var _torn: CPUParticles3D
var _paint := StandardMaterial3D.new()
var _calm := false

func _init() -> void:
	name = "FlyingLeaves"
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_paint.billboard_keep_scale = true
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.roughness = 0.9
	var leaf := _leaf()
	_loose = _swarm(leaf, LOOSE, 3.4)
	_torn = _swarm(leaf, TORN, 2.6)

func preferences(low: bool, calm: bool) -> void:
	_calm = calm
	visible = not calm
	_loose.amount = roundi(LOOSE * (LOW_SHARE if low else 1.0))
	_torn.amount = roundi(TORN * (LOW_SHARE if low else 1.0))

## The trees that still have leaves, as places on the ground.
func grow_on(trees: PackedVector3Array) -> void:
	var crowns := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	if not trees.is_empty():
		for index in POINTS:
			crowns.append(trees[index % trees.size()] + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(CROWN.x, CROWN.y), rng.randf_range(-0.5, 0.5)))
	for swarm: CPUParticles3D in [_loose, _torn]:
		swarm.set_meta(&"wooded", not crowns.is_empty())
		if not crowns.is_empty():
			swarm.emission_points = crowns

## autumn and bare: how far the leaves have turned and how many have fallen, from 0 to 1.
func advance(wind: Vector2, autumn: float, bare: float) -> void:
	var power := wind.length()
	var leafy: bool = not _calm and bare < 0.85 and _loose.get_meta(&"wooded", false)
	_loose.emitting = leafy and power > lerpf(0.3, 0.06, autumn)
	_torn.emitting = leafy and power > lerpf(0.6, 0.42, autumn)
	if not _loose.emitting and not _torn.emitting:
		return
	_paint.albedo_color = GREEN.lerp(GOLD, autumn)
	var way := wind / maxf(power, 0.001)
	for swarm: CPUParticles3D in [_loose, _torn]:
		swarm.direction = Vector3(way.x, 0.10, way.y)
		swarm.initial_velocity_min = 0.3 + 3.2 * power
		swarm.initial_velocity_max = 0.8 + 7.5 * power
		swarm.gravity = Vector3(way.x * power * 1.5, lerpf(-0.55, -0.8, power), way.y * power * 1.5)

func _swarm(leaf: Mesh, count: int, seconds: float) -> CPUParticles3D:
	var swarm := CPUParticles3D.new()
	swarm.emitting = false
	swarm.amount = count
	swarm.lifetime = seconds
	swarm.lifetime_randomness = 0.4
	swarm.randomness = 0.6
	swarm.mesh = leaf
	swarm.material_override = _paint
	swarm.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	swarm.emission_points = PackedVector3Array([Vector3.ZERO])
	swarm.spread = 16.0
	swarm.damping_min = 0.1
	swarm.damping_max = 0.8
	swarm.angle_max = 360.0
	swarm.angular_velocity_min = -420.0
	swarm.angular_velocity_max = 420.0
	swarm.scale_amount_min = 1.0
	swarm.scale_amount_max = 1.8
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tones := Gradient.new()
	tones.offsets = PackedFloat32Array([0.0, 1.0])
	tones.colors = PackedColorArray([Color(0.62, 0.62, 0.55), Color(1.15, 1.05, 0.85)])
	swarm.color_initial_ramp = tones
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.2))
	fade.add_point(Vector2(0.08, 1.0))
	fade.add_point(Vector2(0.85, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	swarm.scale_amount_curve = fade
	add_child(swarm)
	return swarm

static func _leaf() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.BACK)
	var rim: Array[Vector3] = [Vector3(0, -0.055, 0), Vector3(0.026, -0.012, 0), Vector3(0.018, 0.028, 0), Vector3(0, 0.055, 0),
		Vector3(-0.018, 0.028, 0), Vector3(-0.026, -0.012, 0)]
	for index in range(1, rim.size() - 1):
		for corner: Vector3 in [rim[0], rim[index], rim[index + 1]]:
			surface.set_color(Color.WHITE)
			surface.add_vertex(corner)
	return surface.commit()
