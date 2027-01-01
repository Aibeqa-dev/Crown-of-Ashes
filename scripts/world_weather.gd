extends Node3D

const Calendar = preload("res://scripts/game_calendar.gd")
const Wind = preload("res://scripts/wind.gd")
const Rain = preload("res://scripts/rain_3d.gd")
const Whiteout = preload("res://scripts/whiteout_3d.gd")
const Library = preload("res://scripts/sound_library.gd")
## Loudness of the endless sounds at their strongest.
const RAIN_GAIN := 0.55
const DOWNPOUR_GAIN := 0.65
const BLIZZARD_GAIN := 0.8
const WIND_GAIN := 0.75
const CRICKETS_GAIN := 0.7
## How many crickets there are in every season.
const CRICKETS := {"spring": 0.4, "summer": 1.0, "autumn": 0.45, "winter": 0.0}
## A bolt this close cracks instead of rumbling.
const CRACK_REACH := 18.0
const MAX_CONTINUOUS_STEP := 1.0
const THUNDER_DB := -10.0
const NEAR_THUNDER_DB := -2.0
## The pattern of gusts repeats after this many turns, so the way they have travelled can start again.
const GUST_LOOP := 25.0
## How fast the grass rustles in still air and what a full storm adds, in radians a second.
const RUSTLE_PACE := 3.1
const RUSTLE_GALE := 4.0
# How solid a flake of an ordinary blizzard and of the black winter looks.
const FLAKE := 0.78
const BLACK_FLAKE := 0.5

var kind := "clear"
var wet := 0.0
var snow := 0.0
## Thickness of the ice on the water, from 0 to 1.
var ice := 0.0
var flash := 0.0
## Strength of the blizzard and how much the sky is overcast, from 0 to 1.
var gale := 0.0
var cloud := 0.0
## Strength of the long blizzard of the black winter, from 0 to 1.
var black := 0.0
## The state of the leaves: how yellow they are and how many have fallen.
var autumn := 0.0
var bare := 0.0
## Where the wind blows, as long as it is strong. Map axes.
var wind := Vector2.ZERO
var _travelled := Vector2.ZERO
var _rustle := 0.0
var _bolt := 0.0
var rain := Rain.new()
var whiteout := Whiteout.new()
var flakes: CPUParticles3D
var blizzard: CPUParticles3D
var _shower: AudioStreamPlayer
var _downpour: AudioStreamPlayer
var _howl: AudioStreamPlayer
var _breeze: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _last_thunder := -1
var _strike_serial := -1
var _last_clock := -INF
var _seed := 0
var _low := false
var _reduced_motion := false

func setup(seed_value: int) -> void:
	_seed = seed_value
	add_child(rain)
	add_child(whiteout)
	flakes = _snowfall()
	blizzard = _snowfall()
	_drive_by_wind(blizzard)
	if DisplayServer.get_name() == "headless":
		return
	_shower = _audio_player(Library.loop("rain"))
	_downpour = _audio_player(Library.loop("storm-rain"))
	_howl = _audio_player(Library.loop("blizzard"))
	_breeze = _audio_player(Library.loop("wind"))
	_crickets = _audio_player(Library.loop("crickets"))
	_thunder = _audio_player(Library.cue("thunder-far"))
	_thunder.max_polyphony = 2
	_thunder.volume_db = THUNDER_DB

func preferences(low: bool, reduce_motion: bool, wet_screen := true) -> void:
	if _low != low:
		_low = low
		flakes.amount = 360 if low else 1100
		blizzard.amount = 900 if low else 3600
	if _reduced_motion != reduce_motion:
		_reduced_motion = reduce_motion
		flakes.visible = not reduce_motion
		blizzard.visible = not reduce_motion
		flash = 0.0
		_update_precipitation()
	rain.preferences(low, reduce_motion, wet_screen)
	whiteout.calm = reduce_motion

func phase_shift(day: int) -> float:
	return Calendar.weather_shift(day, _seed)

## The wind without its gusts: a felled tree falls this way.
func steady_wind(clock: float) -> Vector2:
	return Wind.steady(clock, _seed)

## Follows the wind and tells the plants, flames and smoke about it.
func blow(clock: float, delta: float) -> void:
	var now := Wind.at(clock, _seed)
	wind = wind.lerp(now, 1.0 - exp(-3.0 * delta)) if wind != Vector2.ZERO and wind.distance_to(now) < 0.5 else now
	_bolt = maxf(0.0, _bolt - delta)
	var power := wind.length()
	_travelled += wind.normalized() * (0.018 + 0.11 * power) * delta
	_travelled = Vector2(fposmod(_travelled.x, GUST_LOOP), fposmod(_travelled.y, GUST_LOOP))
	RenderingServer.global_shader_parameter_set(&"wind_flow", Vector4(wind.x, wind.y, _travelled.x, _travelled.y))
	_rustle = fposmod(_rustle + (RUSTLE_PACE + RUSTLE_GALE * power) * delta, TAU)
	RenderingServer.global_shader_parameter_set(&"wind_rustle", _rustle)
	rain.advance(delta, wind)
	# Flakes start against the wind, so that they still come down around the player.
	flakes.direction = Vector3(wind.x * 2.0, -1.0, wind.y * 2.0)
	flakes.position = Vector3(wind.x, 0.0, wind.y) * -7.0 + Vector3(1.6, 0.0, 1.2)
	var way := wind.normalized()
	blizzard.direction = Vector3(way.x, -0.31, way.y)
	blizzard.position = Vector3(way.x, 0.0, way.y) * -6.5 + Vector3(1.6, -3.0, 1.2)

## Lightning has struck nearby: a brighter flash, and thunder without a pause.
func crash(distance: float) -> void:
	if not _reduced_motion:
		_bolt = 0.45
	if _thunder != null:
		_last_thunder = _strike_serial
		_roll_thunder("thunder-near" if distance < CRACK_REACH else "thunder-far",
			lerpf(NEAR_THUNDER_DB, THUNDER_DB, clampf(distance / 30.0, 0.0, 1.0)))

func _roll_thunder(cue: String, level: float) -> void:
	var stream := Library.cue(cue)
	# Another stream cuts off the roll that still goes on, so it changes only between a rumble and a crack.
	if _thunder.stream != stream:
		_thunder.stream = stream
	_thunder.volume_db = level
	_thunder.play()

func restart_thunder() -> void:
	_last_thunder = -1
	_strike_serial = -1
	_last_clock = -INF
	if _thunder != null:
		_thunder.stop()

func update_weather(clock: float, focus: Vector2) -> void:
	position = Vector3(focus.x - 1.6, 8.2, focus.y - 1.2)
	if clock == _last_clock:
		return
	var step := clock - _last_clock
	_last_clock = clock
	var continuous := step > 0.0 and step <= MAX_CONTINUOUS_STEP
	if not continuous:
		_strike_serial = -1
		if _thunder != null:
			_thunder.stop()
	var day := floori(clock / Calendar.DAY_SECONDS)
	var phase := fposmod(clock, Calendar.DAY_SECONDS) - phase_shift(day)
	kind = Calendar.weather(clock, _seed)
	var storm := kind == "storm"
	var winter := Calendar.is_winter(clock)
	var shower := smoothstep(68.0, 96.0, phase) * (1.0 - smoothstep(207.0, 257.0, phase))
	wet = 0.0 if winter else shower
	snow = Calendar.snow_cover(clock, _seed)
	ice = Calendar.ice(clock)
	gale = Calendar.blizzard(clock, _seed)
	black = Calendar.black(clock)
	# Bright flakes would hide the eyes of the wolves in the dark.
	((blizzard.mesh as BoxMesh).material as StandardMaterial3D).albedo_color.a = lerpf(FLAKE, BLACK_FLAKE * lerpf(0.7, 1.0, Calendar.daylight(clock)), black)
	autumn = Calendar.autumn_tint(clock)
	bare = Calendar.bareness(clock)
	# Winter snow lies under a clear sky too, so there only falling snow darkens it.
	cloud = maxf(wet, snow)
	if winter:
		cloud = maxf(shower * lerpf(0.55, 1.0, gale), smoothstep(300.0, 345.0, phase) * (1.0 - smoothstep(392.0, 443.0, phase)))
		cloud = maxf(cloud, black)
	_update_precipitation()
	_update_audio(clock, phase, winter)
	flash = 0.9 * _bolt / 0.45
	if not storm:
		return
	# The shared clock places one flash per interval and the rumble follows it.
	var strike := Wind.flash(clock, _seed)
	var serial := int(strike.x)
	var elapsed := strike.y
	if continuous and elapsed >= 0.0 and elapsed < step:
		_strike_serial = serial
	if serial != _strike_serial:
		return
	if elapsed >= 0.0 and elapsed < 0.75 and not _reduced_motion:
		flash = maxf(flash, (1.0 - smoothstep(0.06, 0.75, elapsed)) * 0.73)
	if elapsed >= 0.68 and elapsed < 1.5 and _last_thunder != serial:
		_last_thunder = serial
		if _thunder != null:
			_roll_thunder("thunder-far", THUNDER_DB)

func _update_precipitation() -> void:
	rain.storm = kind == "storm"
	rain.emitting = not _reduced_motion and kind in ["rain", "storm"]
	flakes.emitting = not _reduced_motion and kind in ["snow", "blizzard"]
	blizzard.emitting = not _reduced_motion and gale > 0.35

func _update_audio(clock: float, phase: float, winter: bool) -> void:
	var fall := 0.0 if winter else smoothstep(72.0, 78.0, phase) * (1.0 - smoothstep(209.0, 216.0, phase))
	var pour := smoothstep(Calendar.STORM.x - 10.0, Calendar.STORM.x + 4.0, phase) * (1.0 - smoothstep(Calendar.STORM.y, Calendar.STORM.y + 16.0, phase))
	var power := wind.length()
	var season := Calendar.season(clock)
	var sun := Calendar.daylight(clock)
	# Crickets fall silent in the rain and in a strong wind.
	var calm := (1.0 - 0.9 * fall) * (1.0 - smoothstep(0.35, 0.8, power)) * (1.0 - snow)
	_play_loop(_shower, RAIN_GAIN * fall * (1.0 - 0.7 * pour))
	_play_loop(_downpour, DOWNPOUR_GAIN * fall * pour)
	_play_loop(_howl, BLIZZARD_GAIN * gale)
	_play_loop(_breeze, WIND_GAIN * smoothstep(0.08, 0.8, power) * (1.0 - 0.6 * gale))
	_play_loop(_crickets, CRICKETS_GAIN * float(CRICKETS[season]) * smoothstep(0.05, -0.25, sun) * calm)

func _play_loop(player: AudioStreamPlayer, gain: float) -> void:
	if player == null or player.stream == null:
		return
	player.volume_db = linear_to_db(maxf(0.0001, gain))
	if gain > 0.001 and not player.playing:
		# Another place in the recording every time.
		player.play(randf() * player.stream.get_length())
	elif gain <= 0.001 and player.playing:
		player.stop()

func _audio_player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	player.stream = stream
	add_child(player)
	return player

## Snow that the wind carries almost level with the ground, stretched along its flight.
func _drive_by_wind(system: CPUParticles3D) -> void:
	system.name = "Blizzard"
	system.amount = 3600
	system.lifetime = 1.5
	system.emission_box_extents = Vector3(26.0, 4.5, 24.0)
	system.position = Vector3(-6.0, -3.0, -2.0)
	system.direction = Vector3(1.0, -0.34, 0.42)
	system.spread = 5.0
	system.initial_velocity_min = 9.0
	system.initial_velocity_max = 15.0
	system.scale_amount_min = 0.35
	system.scale_amount_max = 1.3
	(system.mesh as BoxMesh).size = Vector3(0.036, 0.46, 0.036)
	((system.mesh as BoxMesh).material as StandardMaterial3D).albedo_color = Color("eef4fb", FLAKE)

func _snowfall() -> CPUParticles3D:
	var system := CPUParticles3D.new()
	system.name = "Snow"
	system.emitting = false
	system.amount = 1100
	system.lifetime = 4.9
	system.preprocess = 0.5
	system.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	system.emission_box_extents = Vector3(21.0, 0.25, 21.0)
	system.direction = Vector3(0.27, -1.0, 0.09)
	system.spread = 14.0
	system.initial_velocity_min = 1.9
	system.initial_velocity_max = 2.7
	system.gravity = Vector3(0.0, -0.22, 0.0)
	system.scale_amount_min = 0.58
	system.scale_amount_max = 1.2
	system.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	system.particle_flag_align_y = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.034, 0.032, 0.031)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color("e0e8f5df")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# The flakes fly in front of the white of the black winter.
	material.render_priority = Whiteout.PRIORITY + 1
	mesh.material = material
	system.mesh = mesh
	add_child(system)
	return system
