extends Node3D
## Rain: falling drops, splashes on everything under the open sky and water on the screen.
## The shaders do the work, see art/nature/rain*.gdshader.

const FALL_SHADER = preload("res://art/nature/rain.gdshader")
const SPLASH_SHADER = preload("res://art/nature/rain_splash.gdshader")
const GLASS_SHADER = preload("res://art/nature/rain_glass.gdshader")
const DROPS := 16000
const DROPS_LOW := 4000
const SPEED := 15.5
## How far a full storm drives the drops sideways, in cells per second.
const DRIFT := 7.5
const HEIGHT := 14.0
const SHOWER := 0.5
## Seconds until the screen is wet and until it is dry again.
const WETTING := 9.0
const DRYING := 14.0
## Behind the interface, in front of the world.
const GLASS_LAYER := -1

## Whether it rains now. The last drops still fall for a moment after that.
var emitting := false
var storm := false
## How hard it rains and how wet the screen is, from 0 to 1.
var amount := 0.0
var glass := 0.0
var _travelled := Vector3.ZERO
var _clock := 0.0
var _shower := 0
var _low := false
var _wet_screen := true
var _reduced_motion := false
var _drops := MultiMeshInstance3D.new()
var _splashes := MeshInstance3D.new()
var _screen := CanvasLayer.new()
var _pane := ColorRect.new()
var _fall := ShaderMaterial.new()
var _burst := ShaderMaterial.new()
var _lens := ShaderMaterial.new()

func _init() -> void:
	name = "Rain"
	top_level = true
	_fall.shader = FALL_SHADER
	_burst.shader = SPLASH_SHADER
	_lens.shader = GLASS_SHADER
	_drops.name = "Drops"
	_drops.multimesh = _drop_cards()
	_drops.material_override = _fall
	_splashes.name = "Splashes"
	_splashes.mesh = QuadMesh.new()
	_splashes.material_override = _burst
	# Splashes belong to the ground, so smoke and falling drops come over them.
	_burst.render_priority = -100
	for part: GeometryInstance3D in [_drops, _splashes]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
		add_child(part)
	_screen.name = "Glass"
	_screen.layer = GLASS_LAYER
	add_child(_screen)
	_pane.material = _lens
	_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(_pane)
	_show_parts()

func preferences(low: bool, reduce_motion: bool, wet_screen := true) -> void:
	_low = low
	_wet_screen = wet_screen
	_reduced_motion = reduce_motion
	_drops.multimesh.visible_instance_count = DROPS_LOW if low else DROPS
	if reduce_motion:
		amount = 0.0
		glass = 0.0
	_show_parts()

func advance(delta: float, wind: Vector2) -> void:
	var wanted := (1.0 if storm else SHOWER) if emitting and not _reduced_motion else 0.0
	if amount == 0.0 and glass == 0.0:
		if wanted == 0.0:
			return
		# Small numbers keep the drops exact, so every shower starts from the beginning.
		_travelled = Vector3.ZERO
		_clock = 0.0
		_shower = (_shower + 1) % 64
	amount = move_toward(amount, wanted, delta / 5.0)
	glass = move_toward(glass, 1.0 if wanted > 0.0 else 0.0, delta / (WETTING if wanted > 0.0 else DRYING))
	_clock += delta
	var fall := Vector3(wind.x * DRIFT, -SPEED, wind.y * DRIFT)
	_travelled += fall * delta
	_fall.set_shader_parameter(&"fall", fall)
	_fall.set_shader_parameter(&"travelled", _travelled)
	_fall.set_shader_parameter(&"amount", amount)
	_fall.set_shader_parameter(&"gusts", clampf(wind.length(), 0.0, 1.0))
	_burst.set_shader_parameter(&"amount", amount)
	_burst.set_shader_parameter(&"clock", _clock)
	_lens.set_shader_parameter(&"amount", glass * (1.0 if storm else 0.8))
	_lens.set_shader_parameter(&"clock", _clock)
	_lens.set_shader_parameter(&"shower", float(_shower))
	_show_parts()

## Fits the rain to the picture.
func frame(camera: Camera3D, focus: Vector3) -> void:
	if not _drops.visible and not _pane.visible:
		return
	var size := camera.get_viewport().get_visible_rect().size
	var pixel := camera.size / maxf(1.0, size.y)
	# Steps, so that the drops keep their places while the camera zooms a little.
	var width := 20.0 * pow(1.5, ceilf(log(maxf(1.0, camera.size * maxf(1.5, size.aspect()) * 1.25 / 20.0)) / log(1.5)))
	_fall.set_shader_parameter(&"focus", focus)
	_fall.set_shader_parameter(&"box", Vector3(width, HEIGHT, width))
	_fall.set_shader_parameter(&"pixel", pixel)
	_burst.set_shader_parameter(&"pixel", pixel)
	_lens.set_shader_parameter(&"aspect", Vector2(size.aspect(), 1.0))

func _show_parts() -> void:
	_drops.visible = amount > 0.0
	_splashes.visible = amount > 0.0 and not _low
	_pane.visible = glass > 0.0 and _wet_screen

static func _drop_cards() -> MultiMesh:
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	var cards := MultiMesh.new()
	cards.transform_format = MultiMesh.TRANSFORM_3D
	cards.use_custom_data = true
	cards.mesh = card
	cards.instance_count = DROPS
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for index in DROPS:
		cards.set_instance_transform(index, Transform3D.IDENTITY)
		cards.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	return cards
