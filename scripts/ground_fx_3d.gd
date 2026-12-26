extends MultiMeshInstance3D
## One pool draws all dust, splashes and leaves, so the number of draw calls stays constant.

const CAPACITY := 160
const DUST := &"dust"
const WATER := &"water"
const SNOW := &"snow"
const LEAF := &"leaf"
const FLAME := &"flame"
const SPARK := &"spark"
# rise, spread, gravity, seconds, start size, end size
const KINDS := {
	DUST: [0.38, 0.34, 0.4, 0.75, 0.07, 0.24],
	WATER: [1.7, 0.75, 8.5, 0.46, 0.045, 0.028],
	SNOW: [0.8, 0.5, 3.4, 0.5, 0.05, 0.08],
	LEAF: [1.8, 1.6, 2.2, 1.25, 0.06, 0.045],
	FLAME: [1.5, 0.25, -0.6, 0.85, 0.20, 0.05],
	SPARK: [1.9, 0.5, -0.4, 1.1, 0.045, 0.012],
}

var _next := 0
var _live := 0
var _ages := PackedFloat32Array()
var _spots := PackedVector3Array()
var _speeds := PackedVector3Array()
var _tints := PackedColorArray()
var _kinds: Array[StringName] = []
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	name = "GroundEffects"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.62), Color(1, 1, 1, 0)])
	var spot := GradientTexture2D.new()
	spot.width = 32
	spot.height = 32
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.gradient = fade
	var card := QuadMesh.new()
	card.size = Vector2.ONE * 2.0
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = spot
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.billboard_keep_scale = true
	paint.roughness = 1.0
	paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	card.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = card
	multimesh.instance_count = CAPACITY
	_ages.resize(CAPACITY)
	_ages.fill(INF)
	_spots.resize(CAPACITY)
	_speeds.resize(CAPACITY)
	_tints.resize(CAPACITY)
	_kinds.resize(CAPACITY)
	_kinds.fill(DUST)
	for index in CAPACITY:
		multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	set_process(false)

func puff(kind: StringName, at: Vector3, count: int, tint: Color, spread := 0.05, push := Vector3.ZERO) -> void:
	var rule: Array = KINDS[kind]
	for _index in count:
		var angle := _rng.randf_range(0.0, TAU)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		_ages[_next] = 0.0
		_spots[_next] = at + out * _rng.randf_range(0.0, spread)
		_speeds[_next] = push + out * float(rule[1]) * _rng.randf_range(0.3, 1.0) + Vector3.UP * float(rule[0]) * _rng.randf_range(0.5, 1.0)
		_tints[_next] = tint.lightened(_rng.randf_range(0.0, 0.14))
		_kinds[_next] = kind
		_next = (_next + 1) % CAPACITY
	set_process(true)

func clear() -> void:
	for index in CAPACITY:
		if _ages[index] < INF:
			_hide_particle(index)
	set_process(false)

func live_count() -> int:
	var live := 0
	for age in _ages:
		live += int(age < INF)
	return live

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var live := false
	for index in CAPACITY:
		if _ages[index] == INF:
			continue
		var rule: Array = KINDS[_kinds[index]]
		_ages[index] += delta
		var life := _ages[index] / float(rule[3])
		if life >= 1.0:
			_hide_particle(index)
			continue
		live = true
		var speed := _speeds[index]
		speed.y -= float(rule[2]) * delta
		speed *= 1.0 - 1.6 * delta
		_speeds[index] = speed
		_spots[index] += speed * delta
		var tint := _tints[index]
		tint.a *= 1.0 - life
		var size := lerpf(rule[4], rule[5], life)
		var flat := Vector3(size, size * (0.3 if _kinds[index] == LEAF else 1.0), size)
		multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(flat), _spots[index]))
		multimesh.set_instance_color(index, tint)
	set_process(live)

func _hide_particle(index: int) -> void:
	_ages[index] = INF
	multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
