extends Control
## The painting behind the menu. Sparks rise from the fires and smoke drifts from the chimneys of the village.

const PANORAMA = preload("res://art/royal/citadel.png")
## Where the picture has a fire or a chimney, as a share of its size, with the width of the source there.
const FIRES := [Vector3(0.154, 0.58, 0.012), Vector3(0.17, 0.43, 0.004), Vector3(0.198, 0.43, 0.004)]
const CHIMNEYS := [Vector2(0.045, 0.405), Vector2(0.144, 0.305), Vector2(0.366, 0.435)]
const HEIGHT := 900.0

var _frame := Rect2()
var _shade := 0.0
var _fires: Array[CPUParticles2D] = []
var _smokes: Array[CPUParticles2D] = []
var _drift: CPUParticles2D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for source: Vector3 in FIRES:
		var sparks := _sparks(12 if source.z > 0.01 else 4, 3.2)
		sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		_fires.append(sparks)
	for _index in CHIMNEYS.size():
		_smokes.append(_smoke())
	_drift = _sparks(26, 11.0)
	_drift.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_drift.initial_velocity_min = 34.0
	_drift.initial_velocity_max = 78.0
	_drift.preprocess = 11.0
	resized.connect(_place)
	_place()

## Nothing moves for a player who asked for less motion.
func set_motion(moving: bool) -> void:
	for part: CPUParticles2D in [_drift] + _fires + _smokes:
		part.visible = moving
		part.emitting = moving

## Pages with text need a darker left side than the title, where the village stays in sight.
func set_shade(strength: float) -> void:
	_shade = strength
	queue_redraw()

func _place() -> void:
	var image := PANORAMA.get_size()
	var extent := image * maxf(size.x / image.x, size.y / image.y)
	var origin := (size - extent) * Vector2(.74, .4)
	origin.y = maxf(origin.y, -extent.y * .025)
	_frame = Rect2(origin, extent)
	var zoom := extent.y / HEIGHT
	for index in FIRES.size():
		_fires[index].position = origin + extent * Vector2(FIRES[index].x, FIRES[index].y)
		_fires[index].emission_rect_extents = Vector2(extent.x * FIRES[index].z / zoom, 3.0)
		_fires[index].scale = Vector2(zoom, zoom)
	for index in CHIMNEYS.size():
		_smokes[index].position = origin + extent * CHIMNEYS[index]
		_smokes[index].scale = Vector2(zoom, zoom)
	_drift.position = Vector2(size.x * 0.5, size.y + 12.0)
	_drift.emission_rect_extents = Vector2(size.x * 0.5, 6.0)
	queue_redraw()

func _sparks(amount: int, seconds: float) -> CPUParticles2D:
	var made := _particles(amount, seconds, _dot(8, 0.5))
	made.direction = Vector2(0.35, -1.0)
	made.spread = 24.0
	made.gravity = Vector2(5.0, -9.0)
	made.initial_velocity_min = 14.0
	made.initial_velocity_max = 34.0
	made.scale_amount_min = 0.4
	made.scale_amount_max = 0.95
	made.color_ramp = _ramp([Color("ffd08a00"), Color("ffc173f2"), Color("ff7a30c0"), Color("a8321400")], [0.0, 0.12, 0.6, 1.0])
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	made.material = glow
	return made

func _smoke() -> CPUParticles2D:
	var made := _particles(14, 9.0, _dot(64, 0.0))
	made.direction = Vector2(-0.35, -1.0)
	made.spread = 9.0
	made.gravity = Vector2(-1.6, 0.0)
	made.initial_velocity_min = 7.0
	made.initial_velocity_max = 12.0
	made.scale_amount_min = 0.5
	made.scale_amount_max = 0.8
	var growth := Curve.new()
	growth.max_value = 2.0
	growth.add_point(Vector2(0.0, 0.25))
	growth.add_point(Vector2(1.0, 1.7))
	made.scale_amount_curve = growth
	made.color_ramp = _ramp([Color("a9a39c00"), Color("a9a39c2e"), Color("8f8c8a00")], [0.0, 0.2, 1.0])
	return made

func _particles(amount: int, seconds: float, texture: Texture2D) -> CPUParticles2D:
	var made := CPUParticles2D.new()
	made.amount = amount
	made.lifetime = seconds
	made.preprocess = seconds
	made.texture = texture
	add_child(made)
	return made

static func _dot(extent: int, core: float) -> GradientTexture2D:
	var made := GradientTexture2D.new()
	made.gradient = _ramp([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, core, 1.0])
	made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(0.5, 0.5)
	made.fill_to = Vector2(1.0, 0.5)
	made.width = extent
	made.height = extent
	return made

static func _ramp(colors: Array, offsets: Array) -> Gradient:
	var made := Gradient.new()
	made.offsets = PackedFloat32Array(offsets)
	made.colors = PackedColorArray(colors)
	return made

func _draw() -> void:
	draw_texture_rect(PANORAMA, _frame, false)
	var night := Color("0b0908")
	var far := lerpf(0.5, 0.76, _shade)
	_shadow(0.0, 400.0, Color(night, lerpf(0.7, 0.94, _shade)), Color(night, far))
	_shadow(400.0, lerpf(720.0, 900.0, _shade), Color(night, far), Color(night, 0.0))
	var edge := Color("080908ba")
	var clear := Color("08090800")
	draw_polygon(PackedVector2Array([Vector2(0,size.y*.78),Vector2(size.x,size.y*.78),size,Vector2(0,size.y)]),PackedColorArray([clear,clear,edge,edge]))

func _shadow(from: float, to: float, left: Color, right: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(from, 0), Vector2(to, 0), Vector2(to, size.y), Vector2(from, size.y)]), PackedColorArray([left, right, right, left]))
