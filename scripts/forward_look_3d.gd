extends RefCounted

# Picture settings for the Forward+ renderer. The Compatibility renderer never uses this script.

const MIST_SHADER = preload("res://art/nature/mist.gdshader")
const FIELDS = preload("res://art/valley_fields.png")
const DampGround = preload("res://scripts/damp_ground.gd")
const MIST_SIZE := Vector3(90.0, 7.0, 90.0)
## The turn of the sun at about eight o'clock and at half past nine, when the morning mist thins and is gone.
const MORNING := Vector2(-0.68, -0.42)
const NOON_PITCH := -0.925025
const DUSK_PITCH := -0.50
const SUN_YAW := -0.628319
const SUN_SWING := 0.42
## Side of the shadow map of the sun, in pixels.
const FINE_SHADOW_MAP := 4096
const SHADOW_MAP := 2048
## The time of day, from 0 at night to 1 at noon, when the shadows of fires fade, and when they are gone.
const FIRE_SHADOWS := Vector2(0.6, 0.8)
## How much farther a fire lights at night than its own range.
const NIGHT_REACH := 1.85
## How much a fire dims beside another one.
const CROWDING := 0.9
## FSR 2 sharpens what it smoothed, less for a higher number. A picture that is not enlarged needs less of it.
const SHARPEN_ENLARGED := 0.2
const SHARPEN_FULL := 1.0

var _environment: Environment
var _light: DirectionalLight3D
var _fill: DirectionalLight3D
var _mist: FogVolume
var _damp := DampGround.new()
var _shadows := "high"
var _calm := false
var _time := 0.0
## The fires whose light was shared out last.
var _sharing: Array[OmniLight3D] = []

static func active() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus"

func setup(parent: Node3D, environment: Environment, light: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	_environment = environment
	_light = light
	_fill = fill
	_mist = FogVolume.new()
	_mist.name = "Mist"
	_mist.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_mist.size = MIST_SIZE
	var material := ShaderMaterial.new()
	material.shader = MIST_SHADER
	material.set_shader_parameter(&"fields", FIELDS)
	_mist.material = material
	parent.add_child(_mist)

	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.ssao_radius = 0.9
	environment.ssao_intensity = 2.6
	environment.ssao_power = 1.5
	environment.ssao_light_affect = 0.12
	environment.ssil_radius = 3.5
	environment.ssil_intensity = 1.5
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_intensity = 0.55
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.05
	environment.volumetric_fog_density = 0.0
	environment.volumetric_fog_length = 64.0
	# The camera stands far above the ground, so the layers are spread evenly.
	environment.volumetric_fog_detail_spread = 0.8
	environment.volumetric_fog_ambient_inject = 0.5
	environment.volumetric_fog_anisotropy = 0.0
	light.shadow_blur = 1.3
	fill.light_volumetric_fog_energy = 0.0
	fill.light_specular = 0.0

## detail: see graphics_detail.gd. share: the resolution that the player wants against the one of the display.
func apply(viewport: Viewport, quality: String, calm: bool, detail: Dictionary, share := 1.0) -> void:
	_shadows = detail.shadows
	_calm = calm
	var high := quality == "high"
	var scale: float = maxf(0.25, detail.render_scale / 100.0 * share)
	var full := scale >= 1.0
	var fine_shadows: bool = detail.shadows == "high"
	# The water reads scene depth, which multisampling does not deliver reliably. SMAA and FSR 2 smooth the edges.
	# FSR 2 gathers samples over several frames, also at full resolution. Only that takes the crawling dots off tiled
	# roofs and grass: SMAA sees single frames and smooths nothing but the outlines.
	var gathers: bool = detail.smooth_edges == "high"
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if detail.smooth_edges == "medium" else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if gathers \
		else (Viewport.SCALING_3D_MODE_BILINEAR if full else Viewport.SCALING_3D_MODE_FSR)
	viewport.fsr_sharpness = SHARPEN_FULL if gathers and full else SHARPEN_ENLARGED
	viewport.scaling_3d_scale = scale
	_environment.ssao_enabled = detail.corner_shading != "off"
	_environment.ssil_enabled = detail.corner_shading == "high"
	_environment.glow_enabled = detail.glow
	_environment.adjustment_enabled = true
	_environment.volumetric_fog_enabled = detail.haze
	_mist.visible = detail.haze
	# Every lit pixel pays for the filter of the sun. More samples than this look the same from the height of the camera.
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if fine_shadows else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.directional_shadow_atlas_set_size(FINE_SHADOW_MAP if fine_shadows else SHADOW_MAP, true)
	RenderingServer.environment_set_volumetric_fog_volume_size(96 if high else 64, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)

static func release(viewport: Viewport) -> void:
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.0

# day: 0 at night, 1 at noon. turn: -1 at sunrise, 0 at noon, 1 at sunset.
func daylight(day: float, turn: float, cloud: float, snow: float, flash: float, center: Vector3, delta: float, gale := 0.0) -> void:
	if not _calm:
		_time += delta
	# The sky glows orange only while the sun is close to the horizon.
	var low_sun := smoothstep(0.12, 0.42, day) * (1.0 - smoothstep(0.50, 0.92, day)) * (1.0 - cloud)
	var risen := smoothstep(0.10, 0.36, day)
	_light.light_energy = lerpf(0.42, 1.80, risen * lerpf(0.72, 1.0, day)) * (1.0 - 0.62 * cloud) + flash * 2.2
	_light.light_color = Color("8fabec").lerp(Color("fff0d8"), risen).lerp(Color("ffc894"), low_sun * 0.5) \
		.lerp(Color("c2d6ee"), cloud * 0.75)
	# Night keeps one moon direction. The sun crosses the sky and sinks at both ends of the day.
	var pitch := lerpf(NOON_PITCH, DUSK_PITCH, absf(turn) * absf(turn))
	_light.rotation = Vector3(lerpf(NOON_PITCH, pitch, risen), SUN_YAW + SUN_SWING * turn * risen, 0.0)
	# Morning haze catches the sun between the trees.
	_light.light_volumetric_fog_energy = lerpf(1.4, 2.6, low_sun)
	_light.shadow_blur = lerpf(1.3, 3.0, cloud)
	_light.shadow_opacity = lerpf(0.94, 0.72, cloud)
	_fill.light_energy = lerpf(0.02, 0.10, day)
	_environment.background_color = Color("141d2e").lerp(Color("34494f"), day)
	_environment.ambient_light_color = Color("7090d6").lerp(Color("a9cbec"), day).lerp(Color("a9bccb"), cloud * 0.5)
	_environment.ambient_light_energy = lerpf(0.40, 0.36, day) * (1.0 + 0.55 * cloud * day) + flash * 0.5
	_environment.tonemap_exposure = lerpf(1.18, 1.04, day) * (1.0 - 0.22 * snow)
	_environment.adjustment_contrast = lerpf(1.06, 1.08, day) + 0.05 * low_sun
	_environment.adjustment_saturation = lerpf(1.08, 1.06, day)
	# Mist gathers at night and burns off by noon.
	var mist := (1.0 - smoothstep(0.45, 0.85, day)) * risen * 0.13 + (1.0 - risen) * 0.16 + 0.006 + 0.10 * cloud + 0.42 * gale
	var material := _mist.material as ShaderMaterial
	material.set_shader_parameter(&"amount", mist)
	# Until nine in the morning a white bank lies on the rivers and in the woods. A gale blows it away.
	material.set_shader_parameter(&"bank", risen * (1.0 - smoothstep(MORNING.x, MORNING.y, turn)) * (1.0 - gale))
	material.set_shader_parameter(&"drift", 0.0 if _calm else 1.0)
	_mist.position = Vector3(center.x, MIST_SIZE.y * 0.5 - 0.6, center.z)
	_environment.volumetric_fog_density = 0.0004 + 0.005 * cloud + 0.026 * gale

## The mist lies where the land is damp, so it has to know the land around the camera.
func settle_mist(world: RefCounted, center: Vector2) -> void:
	if _mist.visible and _damp.follow(world, center):
		var material := _mist.material as ShaderMaterial
		material.set_shader_parameter(&"damp", _damp.texture)
		material.set_shader_parameter(&"damp_corner", _damp.origin)
		material.set_shader_parameter(&"damp_window", float(DampGround.WINDOW))

# Fires light the ground, cast moving shadows and glow in the mist.
func kindle(fire: OmniLight3D, visual: Node3D, power := 1.0) -> void:
	fire.set_meta(&"range", fire.omni_range)
	fire.set_meta(&"power", power)
	fire.set_meta(&"share", power)
	fire.omni_attenuation = 1.3
	fire.light_color = Color("ff9a4a")
	fire.shadow_blur = 1.4
	fire.position.y += 0.25
	for part in visual.find_children("*", "GeometryInstance3D", true, false):
		# The light sits inside the flames and must not be shut in by its own logs.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Fires that stand close together light the same ground, so each one gives less. Otherwise a few of them bleach the whole yard.
func share_light(fires: Array[OmniLight3D]) -> void:
	if fires == _sharing:
		return
	_sharing = fires
	for fire in fires:
		var others := 0.0
		for other in fires:
			if other != fire:
				var reach := float(other.get_meta(&"range")) * NIGHT_REACH
				others += float(other.get_meta(&"power")) * maxf(0.0, 1.0 - fire.global_position.distance_to(other.global_position) / reach)
		fire.set_meta(&"share", float(fire.get_meta(&"power")) / (1.0 + CROWDING * others))

func flicker(fire: OmniLight3D, day: float) -> void:
	var seed := float(fire.get_instance_id() % 997)
	var wave := 0.0 if _calm else 0.09 * sin(_time * 7.3 + seed) + 0.06 * sin(_time * 12.7 + seed * 1.7) + 0.04 * sin(_time * 23.1 + seed)
	fire.omni_range = float(fire.get_meta(&"range")) * lerpf(NIGHT_REACH, 1.2, day)
	fire.light_energy = lerpf(3.2, 0.9, day) * (1.0 + wave) * float(fire.get_meta(&"share"))
	fire.light_volumetric_fog_energy = lerpf(1.8, 0.3, day)
	# In the sun nobody sees the shadows of a fire, but the card draws the people around it six times for them.
	fire.shadow_opacity = 1.0 - smoothstep(FIRE_SHADOWS.x, FIRE_SHADOWS.y, day) if _shadows == "high" else 1.0
	fire.shadow_enabled = _shadows == "high" and day < FIRE_SHADOWS.y or _shadows == "medium" and day < FIRE_SHADOWS.x
