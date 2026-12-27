extends Node3D

const CUES := ["wood-chop", "tree-fall", "stone-hit", "stone-break", "construction-work", "construction-complete"]

# Every burst shares these. When the last material of a kind goes, its shader goes too,
# and the graphics driver has to build it again for the next blow.
static var _cube: BoxMesh
static var _chips: StandardMaterial3D
static var _grit: StandardMaterial3D
static var _ember: StandardMaterial3D

var _age := 0.0
var _life := 0.0
var _speeds: Array[Vector3] = []
var _bits: Array[MeshInstance3D] = []
var _ground: Callable

## `ground` returns the surface point below a position, so debris bounces on slopes too.
func burst(cue: String, serial: int, low: bool, ground := Callable()) -> void:
	_ground = ground
	var hot := cue in ["stone-hit", "stone-break", "construction-work"]
	var heavy := cue in ["stone-break", "tree-fall", "construction-complete"]
	var rng := RandomNumberGenerator.new()
	rng.seed = serial * 17713
	name = "Impact_%d" % serial
	_life = 0.80 if heavy else 0.50
	_mix_paints()
	var debris := _grit if hot else _chips
	for i in range(5 if low else (20 if heavy else 12)):
		var spark := hot and i % 4 != 0
		var bit := MeshInstance3D.new()
		bit.mesh = _cube
		bit.material_override = _ember if spark else debris
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := rng.randf_range(0.0, TAU)
		var speed := rng.randf_range(1.0, 3.0) * (1.26 if heavy else 1.0)
		_speeds.append(Vector3(cos(angle) * speed, rng.randf_range(1.0, 3.2), sin(angle) * speed))
		bit.scale = Vector3(0.019, 0.019, 0.16) if spark else Vector3(0.047, 0.034, 0.082)
		_bits.append(bit)
		add_child(bit)
		if spark:
			bit.look_at(global_position + _speeds[-1])
	if hot and not low:
		var pulse := OmniLight3D.new()
		pulse.light_color = Color("ffaf51")
		pulse.light_energy = 1.6
		pulse.omni_range = 1.18
		add_child(pulse)
		create_tween().tween_property(pulse, "light_energy", 0.0, 0.17)

static func _mix_paints() -> void:
	if _cube != null:
		return
	_cube = BoxMesh.new()
	_cube.size = Vector3.ONE
	_chips = StandardMaterial3D.new()
	_chips.albedo_color = Color("ce9357")
	_grit = StandardMaterial3D.new()
	_grit.albedo_color = Color("89847c")
	_ember = StandardMaterial3D.new()
	_ember.albedo_color = Color("ffc462")
	_ember.emission_enabled = true
	_ember.emission = Color("ffb243")
	_ember.emission_energy_multiplier = 3.0

func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		return
	for i in _bits.size():
		var piece := _bits[i]
		_speeds[i].y -= 13.0 * delta
		piece.position += _speeds[i] * delta
		var at := piece.global_position
		var floor_y: float = _ground.call(Vector2(at.x, at.z)).y + 0.02 if _ground.is_valid() else 0.02
		if at.y < floor_y and _speeds[i].y < 0.0:
			piece.global_position.y = floor_y
			_speeds[i] = Vector3(_speeds[i].x * 0.55, -_speeds[i].y * 0.38, _speeds[i].z * 0.55)
		if piece.material_override.emission_enabled:
			if _speeds[i].length_squared() > 0.01:
				piece.look_at(piece.global_position + _speeds[i])
		else:
			piece.rotate_x(9.0 * delta)
		piece.scale *= (_life - _age) / (_life - _age + delta)
