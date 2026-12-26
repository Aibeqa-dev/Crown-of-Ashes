extends Node
## Experimental color and air for World3D: one palette for the whole picture, haze over the far land and shafts of low sun.
## It runs after the light, changes only the environment and the sun, and puts everything back when it is switched off.
##
## var air := AirOverhaul.attach(view)

const AirOverhaul = preload("res://GraphicsOverhaul/Air/air_overhaul.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const KEYS := [
	"adjustment_color_correction", "fog_enabled", "fog_mode", "fog_light_color", "fog_light_energy", "fog_sun_scatter",
	"fog_density", "fog_sky_affect", "fog_depth_begin", "fog_depth_end", "fog_depth_curve", "fog_aerial_perspective",
]
const LUT_SIDE := 32
## Share of the far land that the haze covers beyond the upper edge of the picture.
const HAZE := 0.26
const BEAM_SHADER = preload("res://GraphicsOverhaul/Air/sunbeams.gdshader")
const BEAMS_PER_TREE := 2
const MOST_BEAMS := 160
const SEARCH_SECONDS := 0.5

static var _palette: ImageTexture3D

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if _view != null:
			if enabled:
				_take_over()
			else:
				_restore()

var _view: Node3D
var _environment: Environment
var _sun: DirectionalLight3D
var _camera: Camera3D
var _saved := {}
var _beams := MultiMeshInstance3D.new()
var _beam_material := ShaderMaterial.new()
var _grove: Array[Vector2i] = []
var _land := -1
var _until_search := 0.0

static func attach(view: Node3D) -> Node:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := AirOverhaul.new()
	node.name = "AirOverhaul"
	node._view = view
	node._environment = (view.get_node("WorldEnvironment") as WorldEnvironment).environment
	node._sun = view.get_node("Sun")
	node._camera = view.get_node("Camera3D")
	# The light overhaul writes the sun and the fog first.
	node.process_priority = view.process_priority + 110
	node._prepare_beams()
	node._take_over()
	view.add_child(node)
	return node

func _exit_tree() -> void:
	if enabled:
		_restore()

func _take_over() -> void:
	_saved.clear()
	for key: String in KEYS:
		_saved[key] = _environment.get(key)
	if _palette == null:
		_palette = _mix_palette()
	_environment.adjustment_color_correction = _palette
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_sky_affect = 0.0
	_environment.fog_aerial_perspective = 0.0
	_environment.fog_light_energy = 1.0
	_environment.fog_depth_curve = 1.4

func _restore() -> void:
	_beams.visible = false
	if _saved.is_empty() or not is_instance_valid(_sun):
		return
	for key: String in KEYS:
		_environment.set(key, _saved[key])
	_saved.clear()

func _process(delta: float) -> void:
	if not enabled:
		return
	var weather: Node3D = _view.weather
	var cloud: float = weather.cloud
	var day := clampf((Calendar.daylight(_view._calendar) + 0.35) / 1.1, 0.0, 1.0)
	var risen := smoothstep(0.10, 0.36, day)
	var low_sun := smoothstep(0.12, 0.42, day) * (1.0 - smoothstep(0.50, 0.92, day)) * (1.0 - cloud)

	# The camera looks down at one angle, so the upper part of the picture is the far part of the land.
	var tilt := asin(clampf(_camera.global_basis.z.y, 0.2, 1.0))
	var middle: float = _view.CAMERA_OFFSET.length()
	var reach := _camera.size * 0.5 / tan(tilt)
	_environment.fog_depth_begin = middle - reach * 0.1
	_environment.fog_depth_end = middle + reach * 1.25
	# A close view shows a yard and not a landscape.
	var wide := smoothstep(6.0, 16.0, _camera.size)
	var haze := Color(0.055, 0.075, 0.125).lerp(Color(0.46, 0.54, 0.60), risen).lerp(Color(0.62, 0.50, 0.40), low_sun * 0.75) \
		.lerp(Color(0.40, 0.45, 0.50), cloud * risen)
	_environment.fog_light_color = haze
	# Rain and storms already bring their own haze.
	_environment.fog_density = HAZE * wide * lerpf(0.4, 1.0, risen) * (1.0 - 0.6 * cloud) * (1.0 - 0.5 * weather.gale)
	_shine(delta, low_sun * (1.0 - weather.snow * 0.5))

func _prepare_beams() -> void:
	_beam_material.shader = BEAM_SHADER
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	card.material = _beam_material
	var beams := MultiMesh.new()
	beams.transform_format = MultiMesh.TRANSFORM_3D
	beams.use_colors = true
	beams.mesh = card
	_beams.name = "Sunbeams"
	_beams.multimesh = beams
	_beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves the cards beyond the box of the mesh.
	_beams.extra_cull_margin = 6.0
	_beams.visible = false
	add_child(_beams)

## Shafts of the low sun stand between the trees of a wood.
func _shine(delta: float, amount: float) -> void:
	_beams.visible = amount > 0.02 and _view._quality != "low"
	if not _beams.visible:
		return
	_beam_material.set_shader_parameter(&"heading", _sun.global_basis.z)
	_beam_material.set_shader_parameter(&"strength", 0.17 * amount)
	_beam_material.set_shader_parameter(&"pace", 0.0 if _view._reduced_motion else 1.0)
	_until_search -= delta
	if _until_search > 0.0:
		return
	_until_search = SEARCH_SECONDS
	var trees := {}
	for cell: Vector2i in _view._resources:
		var record: Dictionary = _view._resources[cell]
		if record.source == "wood" and record.available:
			trees[cell] = true
	var grove: Array[Vector2i] = []
	for cell: Vector2i in trees:
		var near := 0
		for x in range(-2, 3):
			for y in range(-2, 3):
				near += int(trees.has(cell + Vector2i(x, y)))
		if near >= 3:
			grove.append(cell)
	grove.sort()
	if grove != _grove or _land != _view._surface_revision:
		_grove = grove
		_land = _view._surface_revision
		_place_beams()

func _place_beams() -> void:
	var beams := _beams.multimesh
	beams.instance_count = mini(_grove.size() * BEAMS_PER_TREE, MOST_BEAMS)
	for index in beams.instance_count:
		# With too many trees the shafts are spread over the whole wood.
		var cell := _grove[index * _grove.size() / beams.instance_count]
		var seed_value := absi(hash([cell, index % BEAMS_PER_TREE, "beam"]))
		var at := Vector2(cell) + Vector2.from_angle(float(seed_value % 628) / 100.0) * (0.55 + 0.004 * float(seed_value / 700 % 100))
		beams.set_instance_transform(index, Transform3D(Basis.IDENTITY, _view._ground(at)))
		beams.set_instance_color(index, Color(float(seed_value / 90000 % 1000) / 1000.0, 0.0, 0.0))

## One palette: grass leans to olive, water to slate, shadows to blue and lights to straw.
static func _mix_palette() -> ImageTexture3D:
	var slices: Array[Image] = []
	for b in LUT_SIDE:
		var slice := Image.create_empty(LUT_SIDE, LUT_SIDE, false, Image.FORMAT_RGB8)
		for g in LUT_SIDE:
			for r in LUT_SIDE:
				slice.set_pixel(r, g, grade(Color(r, g, b) / float(LUT_SIDE - 1)))
		slices.append(slice)
	var texture := ImageTexture3D.new()
	texture.create(Image.FORMAT_RGB8, LUT_SIDE, LUT_SIDE, LUT_SIDE, false, slices)
	return texture

static func grade(color: Color) -> Color:
	var from := Vector3(color.r, color.g, color.b)
	var light := from.dot(Vector3(0.2126, 0.7152, 0.0722))
	var hue := color.h * 360.0
	var strength := smoothstep(0.05, 0.35, color.s)
	var green := strength * smoothstep(62.0, 90.0, hue) * (1.0 - smoothstep(150.0, 175.0, hue))
	var blue := strength * smoothstep(170.0, 195.0, hue) * (1.0 - smoothstep(235.0, 260.0, hue))
	var to := from
	# Poison green turns to olive and loses some of its strength.
	to = to.lerp(Vector3(to.x + 0.35 * (to.y - to.x), to.y * 0.96, to.z), 0.55 * green)
	to = to.lerp(Vector3.ONE * light, 0.16 * green + 0.14 * blue)
	# Shadows take the blue of the sky, lights the straw of the sun. Grey in the middle stays grey.
	var shade := 1.0 - smoothstep(0.0, 0.42, light)
	var glare := smoothstep(0.45, 1.0, light)
	to += Vector3(-0.008, 0.001, 0.014) * shade * smoothstep(0.0, 0.08, light)
	to += Vector3(0.016, 0.006, -0.022) * glare * (1.0 - smoothstep(0.92, 1.0, light))
	return Color(clampf(to.x, 0.0, 1.0), clampf(to.y, 0.0, 1.0), clampf(to.z, 0.0, 1.0))
