extends Node
## Experimental grim look for World3D: weak cold sky, strong fires, faded colors, mist, ash in the air and dark edges.
## It runs after the light and the air of the overhaul, changes nothing in the rules of the game
## and puts everything back when it is switched off. The setting "Grim look" turns it on.
##
## var mood := MoodOverhaul.attach(view)
## mood.enabled = false

const MoodOverhaul = preload("res://GraphicsOverhaul/Mood/mood_overhaul.gd")
const AirOverhaul = preload("res://GraphicsOverhaul/Air/air_overhaul.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const EDGE_SHADER = preload("res://GraphicsOverhaul/Mood/grim_edges.gdshader")
# The light and the air write the other values every frame, so only these need to be remembered.
const KEYS := [
	"adjustment_color_correction", "glow_intensity", "glow_hdr_threshold", "ssao_intensity", "ssao_power",
	"volumetric_fog_ambient_inject", "volumetric_fog_albedo", "fog_density", "fog_light_color",
	"tonemap_exposure", "adjustment_contrast", "adjustment_saturation", "ambient_light_energy", "volumetric_fog_density",
]
const LUT_SIDE := 32
const FIRE_COLOR := Color("ff8636")
const ASH_REACH := Vector3(13.0, 3.5, 13.0)
const HERO_GLOW := 1.7
const HERO_REACH := 4.6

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
var _saved := {}
var _edges := CanvasLayer.new()
var _edge_material := ShaderMaterial.new()
var _ash: CPUParticles3D
var _hero_light := OmniLight3D.new()
## Sparks of every burning fire and the own color of its light.
var _sparks: Dictionary[OmniLight3D, CPUParticles3D] = {}
var _colors: Dictionary[OmniLight3D, Color] = {}

## Returns null where Forward+ is missing: there the game keeps its own look.
static func attach(view: Node3D) -> Node:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := MoodOverhaul.new()
	node.name = "MoodOverhaul"
	node._view = view
	node._environment = (view.get_node("WorldEnvironment") as WorldEnvironment).environment
	node._sun = view.get_node("Sun")
	node.process_priority = view.process_priority + 120
	node._prepare()
	node._take_over()
	view.add_child(node)
	return node

func _exit_tree() -> void:
	if enabled:
		_restore()

func _prepare() -> void:
	_edge_material.shader = EDGE_SHADER
	var sheet := ColorRect.new()
	sheet.material = _edge_material
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edges.add_child(sheet)
	# Over the land and under the whole interface.
	_edges.layer = -10
	add_child(_edges)
	_hero_light.name = "HeroLight"
	_hero_light.light_color = Color("ffd2a0")
	_hero_light.omni_range = HERO_REACH
	_hero_light.omni_attenuation = 1.2
	_hero_light.light_specular = 0.25
	_hero_light.light_volumetric_fog_energy = 0.15
	_hero_light.shadow_enabled = false
	add_child(_hero_light)
	_ash = _drift(150, 9.0, Vector2(0.012, 0.030), Color(0.42, 0.41, 0.40, 0.55), false)
	_ash.name = "Ash"
	_ash.emission_box_extents = ASH_REACH
	_ash.direction = Vector3(0.6, -0.5, 0.3)
	_ash.spread = 40.0
	_ash.initial_velocity_min = 0.10
	_ash.initial_velocity_max = 0.35
	_ash.gravity = Vector3(0.0, -0.02, 0.0)
	add_child(_ash)

func _take_over() -> void:
	_saved.clear()
	for key: String in KEYS:
		_saved[key] = _environment.get(key)
	if _palette == null:
		_palette = _mix_palette()
	_environment.adjustment_color_correction = _palette
	_environment.glow_intensity = 0.85
	_environment.glow_hdr_threshold = 0.95
	_environment.ssao_intensity = float(_saved.ssao_intensity) * 1.35
	_environment.ssao_power = float(_saved.ssao_power) * 1.15
	_environment.volumetric_fog_albedo = Color(0.80, 0.86, 0.95)
	_edges.visible = true
	_ash.visible = true
	_hero_light.visible = true

func _restore() -> void:
	_edges.visible = false
	_ash.visible = false
	_hero_light.visible = false
	for fire in _sparks:
		if is_instance_valid(fire):
			fire.light_color = _colors[fire]
			_sparks[fire].queue_free()
	_sparks.clear()
	_colors.clear()
	if _saved.is_empty() or not is_instance_valid(_sun):
		return
	for key: String in KEYS:
		_environment.set(key, _saved[key])
	_saved.clear()

func _process(_delta: float) -> void:
	if not enabled:
		return
	var weather: Node3D = _view.weather
	var cloud: float = weather.cloud
	var day := clampf((Calendar.daylight(_view._calendar) + 0.35) / 1.1, 0.0, 1.0)
	var risen := smoothstep(0.10, 0.36, day)
	_dim(weather, cloud, risen)
	_feed_fires(risen)
	var low: bool = _view._quality == "low"
	var calm: bool = _view._reduced_motion
	_ash.visible = not low and not calm
	_ash.position = _view._ground(_view._camera_center) + Vector3.UP * 2.6
	_edge_material.set_shader_parameter(&"strength", lerpf(0.60, 0.66, risen))
	var hero: Dictionary = _view._entities.get("players:" + _view._own_id, {})
	_hero_light.visible = not low and not hero.is_empty()
	if _hero_light.visible:
		_hero_light.position = hero.node.position + Vector3.UP * 1.5 + _view._camera_side() * 0.5
		_hero_light.light_energy = HERO_GLOW * lerpf(1.0, 0.0, risen)

## The sky gives little and cold light, so the fires decide what is seen at night.
func _dim(weather: Node3D, cloud: float, risen: float) -> void:
	var flash: float = weather.flash
	_sun.light_energy = (_sun.light_energy - flash * 2.2) * lerpf(0.95, 0.62, risen) + flash * 2.2
	_sun.light_color = _sun.light_color.lerp(Color("7f9ac4").lerp(Color("c3cfdb"), risen), 0.75)
	_sun.light_volumetric_fog_energy *= lerpf(0.7, 1.3, risen)
	# The old graphics measure this light on another scale, so it is a share and not a value.
	_environment.ambient_light_energy *= lerpf(1.75, 0.50, risen)
	_environment.tonemap_exposure *= lerpf(1.0, 0.86, risen)
	_environment.adjustment_contrast *= lerpf(1.06, 1.18, risen)
	_environment.adjustment_saturation *= 0.94
	# Mist lies in the hollows all day long. A storm already brings enough of it.
	var calm_air: float = 1.0 - weather.gale
	var mist := (_view._look._mist.material as ShaderMaterial) if _view._look != null else null
	if mist != null:
		var own: float = mist.get_shader_parameter(&"amount")
		mist.set_shader_parameter(&"amount", (own + lerpf(0.10, 0.22, risen) * calm_air * (1.0 - 0.4 * cloud)) * _air_share())
	_environment.volumetric_fog_ambient_inject = lerpf(0.20, 0.34, risen) * lerpf(1.0, 0.25, weather.gale)
	_environment.fog_light_color = Color(0.020, 0.028, 0.045).lerp(Color(0.20, 0.23, 0.26), risen)
	_environment.fog_density = lerpf(0.30, 0.52, risen) * smoothstep(5.0, 14.0, _view.camera.size)

## A close view looks through less air, or the mist would lie over the fighters like milk.
func _air_share() -> float:
	return lerpf(0.25, 1.0, smoothstep(3.5, 9.0, _view.camera.size))

func _feed_fires(risen: float) -> void:
	for fire in _sparks.keys():
		if not is_instance_valid(fire):
			_sparks.erase(fire)
			_colors.erase(fire)
	for entity: Dictionary in _view._entities.values():
		var lamp: OmniLight3D = entity.get("lamp")
		if is_instance_valid(lamp):
			lamp.light_energy *= 1.25
		var fire: OmniLight3D = entity.get("fire")
		if not is_instance_valid(fire):
			continue
		if not _sparks.has(fire):
			_colors[fire] = fire.light_color
			fire.light_color = FIRE_COLOR
			var sparks := _embers(entity.get("spec", "") == "torch")
			sparks.position = fire.position
			fire.get_parent().add_child(sparks)
			_sparks[fire] = sparks
		# The game writes the strength and the range every frame.
		fire.light_energy *= lerpf(1.35, 1.6, risen)
		fire.omni_range *= lerpf(1.25, 1.1, risen)
		# A stronger fire would paint the whole mist red.
		fire.light_volumetric_fog_energy *= 0.55 * _air_share()
		_sparks[fire].visible = fire.visible and not _view._reduced_motion

func _embers(small: bool) -> CPUParticles3D:
	var sparks := _drift(8 if small else 26, 2.2, Vector2(0.010, 0.022), Color(1.0, 0.50, 0.16), true)
	sparks.name = "Embers3D"
	sparks.emission_box_extents = Vector3.ONE * (0.05 if small else 0.16)
	sparks.direction = Vector3.UP
	sparks.spread = 24.0
	sparks.initial_velocity_min = 0.45
	sparks.initial_velocity_max = 1.25
	sparks.gravity = Vector3(0.12, 0.10, 0.05)
	return sparks

## Small cards that face the camera. Glowing ones are brighter than white, so the glow of the picture catches them.
func _drift(amount: int, life: float, size: Vector2, color: Color, glowing: bool) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glowing else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(color.r * 4.0, color.g * 4.0, color.b * 4.0) if glowing else color
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = material
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.65, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var cloud := CPUParticles3D.new()
	cloud.amount = amount
	cloud.lifetime = life
	cloud.preprocess = life
	cloud.mesh = card
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cloud.scale_amount_min = size.x
	cloud.scale_amount_max = size.y
	cloud.angle_max = 180.0
	cloud.color_ramp = fade
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return cloud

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

## Greens and blues fade to moss and steel. Fire, blood and skin keep their color, so they draw the eye.
static func grade(color: Color) -> Color:
	var base := AirOverhaul.grade(color)
	var from := Vector3(base.r, base.g, base.b)
	var light := from.dot(Vector3(0.2126, 0.7152, 0.0722))
	var hue := base.h * 360.0
	var warm := maxf(1.0 - smoothstep(32.0, 58.0, hue), smoothstep(325.0, 345.0, hue))
	var green := smoothstep(0.08, 0.30, base.s) * smoothstep(48.0, 75.0, hue) * (1.0 - smoothstep(150.0, 175.0, hue))
	# Grass withers: it turns to brown moss and not to plain grey.
	from = from.lerp(Vector3(1.10, 1.00, 0.74) * light, 0.62 * green)
	var to := (Vector3.ONE * light).lerp(from, lerpf(lerpf(0.52, 0.62, green), 0.92, warm))
	var shade := 1.0 - smoothstep(0.0, 0.45, light)
	to += Vector3(-0.012, -0.002, 0.012) * shade * smoothstep(0.0, 0.10, light) * (1.0 - warm * smoothstep(0.1, 0.4, base.s))
	# A soft toe: what is dark sinks, the middle and the lights stay.
	for axis in 3:
		to[axis] = clampf(to[axis], 0.0, 1.0)
		to[axis] = lerpf(to[axis] * smoothstep(-0.10, 0.30, to[axis]), to[axis], smoothstep(0.0, 0.5, to[axis]))
	return Color(to.x, to.y, to.z)
