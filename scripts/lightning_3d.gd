extends Node3D
## A bolt between the clouds and the place it strikes. It flickers twice and is gone.

const SECONDS := 0.42
const HEIGHT := 15.0
const REACH := 13.0

var _age := 0.0
var _paint := StandardMaterial3D.new()
var _light := OmniLight3D.new()

## toward: from the ground to the camera, so that the flat bolt faces it.
func strike(serial: int, toward: Vector3) -> void:
	name = "Lightning"
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo = true
	_paint.disable_fog = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([serial, "bolt"])
	var side := Vector3(toward.z, 0.0, -toward.x).normalized()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := _path(rng, Vector3(rng.randf_range(-2.5, 2.5), HEIGHT, rng.randf_range(-2.5, 2.5)), Vector3.ZERO, 18, 0.42)
	_ribbon(surface, trunk, side, 0.16, Color(0.30, 0.42, 1.0, 0.22))
	_ribbon(surface, trunk, side, 0.035, Color(0.92, 0.95, 1.0, 1.0))
	for _index in 5:
		var fork := trunk[rng.randi_range(3, 14)]
		var end := fork + Vector3(rng.randf_range(-3.2, 3.2), rng.randf_range(-4.5, -1.5), rng.randf_range(-3.2, 3.2))
		_ribbon(surface, _path(rng, fork, end.max(Vector3(-INF, 0.4, -INF)), 7, 0.25), side, 0.016, Color(0.70, 0.78, 1.0, 0.75))
	var bolt := MeshInstance3D.new()
	bolt.mesh = surface.commit()
	bolt.material_override = _paint
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bolt)
	_light.light_color = Color("cfdcff")
	_light.omni_range = REACH
	_light.position = Vector3(0.0, 2.6, 0.0)
	add_child(_light)
	_show()

func _process(delta: float) -> void:
	_age += delta
	if _age >= SECONDS:
		queue_free()
		return
	_show()

func _show() -> void:
	var life := _age / SECONDS
	var glow := (1.0 - life) * (0.35 if life > 0.28 and life < 0.42 else 1.0)
	_paint.albedo_color = Color(2.4, 2.4, 2.4, 1.0) * glow
	_light.light_energy = 9.0 * glow

static func _path(rng: RandomNumberGenerator, from: Vector3, to: Vector3, count: int, jitter: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for index in count + 1:
		var share := float(index) / count
		var loose := jitter * minf(1.0, 4.0 * minf(share, 1.0 - share))
		points.append(from.lerp(to, share) + Vector3(rng.randf_range(-loose, loose), 0.0, rng.randf_range(-loose, loose)))
	return points

static func _ribbon(surface: SurfaceTool, points: PackedVector3Array, side: Vector3, width: float, tone: Color) -> void:
	for index in points.size() - 1:
		var a := points[index]
		var b := points[index + 1]
		for corner: Vector3 in [a - side * width * 0.5, a + side * width * 0.5, b + side * width * 0.5,
				a - side * width * 0.5, b + side * width * 0.5, b - side * width * 0.5]:
			surface.set_color(tone)
			surface.add_vertex(corner)
