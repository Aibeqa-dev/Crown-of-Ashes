extends Node
## Experimental light for World3D: a sky that lights and reflects, and shadows fitted to the picture.
## It runs after the view, changes only the environment, the sun and the near plane of the camera,
## and puts everything back when it is switched off.
##
## var lighting := LightingOverhaul.attach(view)
## lighting.enabled = false
## lighting.queue_free()

const LightingOverhaul = preload("res://GraphicsOverhaul/Lighting/lighting_overhaul.gd")
const SKY_SHADER = preload("res://GraphicsOverhaul/Environment/overhaul_sky.gdshader")
const Calendar = preload("res://scripts/game_calendar.gd")
# Room for roofs and crowns that rise above the ground towards the camera, and for valleys behind it.
const NEAR_ROOM := 9.0
const FAR_ROOM := 6.0
# Share of the light of the sky that the haze soaks up, in still air and in a storm. The haze of a storm is five times
# as thick and would lie over the village like milk.
const HAZE_GLOW := 0.28
const STORM_GLOW := 0.06
# The sky is filtered again only after a visible change of its colors.
const SKY_STEP := 0.012

# Values that the game sets once and would not restore by itself.
const ENVIRONMENT_KEYS := [
	"sky", "ambient_light_source", "ambient_light_sky_contribution", "reflected_light_source",
	"ssao_radius", "ssao_intensity", "ssao_power", "ssao_light_affect", "ssil_radius", "ssil_intensity",
	"volumetric_fog_ambient_inject",
]
const SUN_KEYS := ["directional_shadow_max_distance", "directional_shadow_fade_start"]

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
var _material := ShaderMaterial.new()
var _sky := Sky.new()
var _saved := {}
var _painted: Array[Vector3] = []

static func supported() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus"

## Returns null where Forward+ is missing: there the game keeps its own light.
static func attach(view: Node3D) -> Node:
	if not supported():
		return null
	var node := LightingOverhaul.new()
	node.name = "LightingOverhaul"
	node._bind(view)
	view.add_child(node)
	return node

func _bind(view: Node3D) -> void:
	_view = view
	_environment = (view.get_node("WorldEnvironment") as WorldEnvironment).environment
	_sun = view.get_node("Sun")
	_camera = view.get_node("Camera3D")
	# The view writes its own light every frame. This node corrects it afterwards.
	process_priority = view.process_priority + 100
	_material.shader = SKY_SHADER
	_sky.sky_material = _material
	_sky.process_mode = Sky.PROCESS_MODE_REALTIME
	_sky.radiance_size = Sky.RADIANCE_SIZE_256
	_take_over()

func _exit_tree() -> void:
	if enabled:
		_restore()

func _take_over() -> void:
	_saved.clear()
	for key: String in ENVIRONMENT_KEYS:
		_saved[key] = _environment.get(key)
	for key: String in SUN_KEYS:
		_saved[key] = _sun.get(key)
	_saved.near = _camera.near
	_environment.sky = _sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_sky_contribution = 1.0
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# The sky already darkens what faces the ground, so the corners need less extra paint.
	_environment.ssao_radius = 1.1
	_environment.ssao_intensity = 2.2
	_environment.ssao_power = 1.4
	_environment.ssao_light_affect = 0.05
	_environment.ssil_radius = 4.0
	_environment.ssil_intensity = 1.7
	# The haze would soak up the bright sky of a rainy day and hide the village.
	_environment.volumetric_fog_ambient_inject = HAZE_GLOW
	# The shadow range now ends right behind the picture and must not fade inside it.
	_sun.directional_shadow_fade_start = 1.0

func _restore() -> void:
	if _saved.is_empty() or not is_instance_valid(_sun):
		return
	for key: String in ENVIRONMENT_KEYS:
		_environment.set(key, _saved[key])
	for key: String in SUN_KEYS:
		_sun.set(key, _saved[key])
	_camera.near = _saved.near
	_saved.clear()

func _process(_delta: float) -> void:
	if enabled:
		_fit_shadows()
		_light()

## The game always shadows 51 metres of depth. A close view needs far less, so its shadows get more texels.
func _fit_shadows() -> void:
	var tilt := asin(clampf(_camera.global_basis.z.y, 0.2, 1.0))
	var middle: float = _view.CAMERA_OFFSET.length()
	var reach := _camera.size * 0.5 / tan(tilt)
	# The volumetric fog starts at the near plane too, and at night the glow of the fires would spill sideways.
	_camera.near = lerpf(_saved.near, maxf(_saved.near, middle - reach - NEAR_ROOM), smoothstep(0.10, 0.36, _day()))
	_sun.directional_shadow_max_distance = middle + reach + FAR_ROOM

## Close views have smaller texels, so there the edge needs less blur.
func _blur_scale() -> float:
	return lerpf(0.7, 1.0, clampf(_camera.size / 13.0, 0.0, 1.0))

func _light() -> void:
	var weather: Node3D = _view.weather
	var cloud: float = weather.cloud
	var day := _day()
	var risen := smoothstep(0.10, 0.36, day)
	var low_sun := smoothstep(0.12, 0.42, day) * (1.0 - smoothstep(0.50, 0.92, day)) * (1.0 - cloud)

	_sun.light_color = Color("8fabec").lerp(Color("ffe9c9"), risen).lerp(Color("ffb676"), low_sun * 0.6) \
		.lerp(Color("c9d7e8"), cloud * 0.75)
	_sun.light_energy = lerpf(0.42, 2.05, risen * lerpf(0.72, 1.0, day)) * (1.0 - 0.68 * cloud) + weather.flash * 2.2
	# An angular size of the sun would speckle the thin shadows of people, so the blur stays even.
	_sun.shadow_blur = lerpf(1.0, 3.2, cloud) * _blur_scale()
	# The game lets the haze of the morning glow so much that the picture loses its shadows.
	_sun.light_volumetric_fog_energy = lerpf(1.2, 0.9, low_sun)
	_sun.shadow_opacity = lerpf(1.0, 0.80, cloud)

	var zenith := _mix(Vector3(0.036, 0.062, 0.150), Vector3(0.130, 0.225, 0.410), risen)
	var horizon := _mix(Vector3(0.066, 0.096, 0.180), Vector3(0.330, 0.385, 0.440), risen)
	horizon = _mix(horizon, Vector3(0.400, 0.270, 0.190), low_sun * 0.7)
	var bounce := _mix(Vector3(0.022, 0.026, 0.034), Vector3(0.150, 0.115, 0.068), risen * lerpf(0.5, 1.0, day))
	bounce = _mix(bounce, _mix(Vector3(0.05, 0.06, 0.10), Vector3(0.24, 0.27, 0.31), risen), weather.snow * 0.8)
	# Under clouds light comes evenly from the whole sky.
	var grey := _mix(Vector3(0.034, 0.042, 0.066), Vector3(0.325, 0.375, 0.425), risen)
	zenith = _mix(zenith, grey * 1.15, cloud * 0.85)
	horizon = _mix(horizon, grey, cloud * 0.85)
	var glow := _mix(Vector3(0.05, 0.07, 0.12), Vector3(0.30, 0.24, 0.16), risen)
	glow = _mix(glow, Vector3(0.75, 0.36, 0.14), low_sun * 0.7) * (1.0 - cloud)
	_paint_sky([zenith, horizon, bounce, glow, _sun.global_basis.z])
	_environment.ambient_light_energy = 1.0 + weather.flash * 3.0
	_environment.ambient_light_color = Color.WHITE

	_environment.volumetric_fog_ambient_inject = lerpf(HAZE_GLOW, STORM_GLOW, weather.gale)

	_environment.tonemap_exposure = lerpf(1.22, 1.03, day) * (1.0 - 0.22 * weather.snow)
	_environment.adjustment_contrast = lerpf(1.05, 1.10, day) + 0.03 * low_sun
	_environment.adjustment_saturation = lerpf(1.08, 1.13, day)

func _paint_sky(colors: Array[Vector3]) -> void:
	var fresh := _painted.is_empty()
	for index in _painted.size():
		fresh = fresh or (colors[index] - _painted[index]).abs()[(colors[index] - _painted[index]).abs().max_axis_index()] > SKY_STEP
	if not fresh:
		return
	_painted = colors
	_material.set_shader_parameter(&"zenith", colors[0])
	_material.set_shader_parameter(&"horizon", colors[1])
	_material.set_shader_parameter(&"ground", colors[2])
	_material.set_shader_parameter(&"aureole", colors[3])
	_material.set_shader_parameter(&"sun_heading", colors[4])

## The same measure as in the view: 0 at night, 1 at noon.
func _day() -> float:
	return clampf((Calendar.daylight(_view._calendar) + 0.35) / 1.1, 0.0, 1.0)

static func _mix(from: Vector3, to: Vector3, weight: float) -> Vector3:
	return from.lerp(to, weight)
