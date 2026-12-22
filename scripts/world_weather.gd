extends Node3D

const Calendar = preload("res://scripts/game_calendar.gd")
const RAIN_AUDIO := "res://art/ash/rain.wav"
const THUNDER_AUDIO := "res://art/ash/thunder.wav"
const MAX_CONTINUOUS_STEP := 1.0

var kind := "clear"
var wet := 0.0
var snow := 0.0
var flash := 0.0
var rain: CPUParticles3D
var flakes: CPUParticles3D
var _shower: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _last_thunder := -1
var _strike_serial := -1
var _last_clock := -INF
var _seed := 0
var _low := false
var _reduced_motion := false

func setup(seed_value: int) -> void:
	_seed = seed_value
	rain = _precipitation(false)
	flakes = _precipitation(true)
	if DisplayServer.get_name() == "headless":
		return
	_shower = _audio_player(RAIN_AUDIO)
	_thunder = _audio_player(THUNDER_AUDIO)
	var loop := _shower.stream as AudioStreamWAV
	if loop != null:
		_shower.stream = loop.duplicate()
		loop = _shower.stream as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	_thunder.volume_db = -10.0

func preferences(low: bool, reduce_motion: bool) -> void:
	if _low != low:
		_low = low
		rain.amount = 580 if low else 1900
		flakes.amount = 360 if low else 1100
	if _reduced_motion != reduce_motion:
		_reduced_motion = reduce_motion
		rain.visible = not reduce_motion
		flakes.visible = not reduce_motion
		flash = 0.0
		_update_precipitation()

func phase_shift(day: int) -> float:
	return float(posmod(hash([_seed, day]), 31))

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
	var storm := phase >= 129.0 and phase < 178.0
	var raining := phase >= 73.0 and phase < 210.0
	var snowing := phase >= 300.0 and phase < 392.0
	kind = "snow" if snowing else ("storm" if storm else ("rain" if raining else "clear"))
	wet = smoothstep(68.0, 96.0, phase) * (1.0 - smoothstep(207.0, 257.0, phase))
	snow = smoothstep(300.0, 345.0, phase) * (1.0 - smoothstep(392.0, 443.0, phase))
	_update_precipitation()
	_update_audio(phase, storm)
	flash = 0.0
	if not storm:
		return
	# The shared clock places one flash per interval and the rumble follows it.
	var index := floori((phase - 129.0) / 11.0)
	var elapsed := phase - 130.0 - index * 11.0 - posmod(hash([day, _seed, index]), 4)
	var serial := day * 10 + index
	if continuous and elapsed >= 0.0 and elapsed < step:
		_strike_serial = serial
	if serial != _strike_serial:
		return
	if elapsed >= 0.0 and elapsed < 0.75 and not _reduced_motion:
		flash = (1.0 - smoothstep(0.06, 0.75, elapsed)) * 0.73
	if elapsed >= 0.68 and elapsed < 1.5 and _last_thunder != serial:
		_last_thunder = serial
		if _thunder != null:
			_thunder.play()

func _update_precipitation() -> void:
	rain.emitting = not _reduced_motion and kind in ["rain", "storm"]
	flakes.emitting = not _reduced_motion and kind == "snow"

func _update_audio(phase: float, storm: bool) -> void:
	if _shower == null or _shower.stream == null:
		return
	var gain := smoothstep(72.0, 78.0, phase) * (1.0 - smoothstep(209.0, 216.0, phase))
	_shower.volume_db = linear_to_db(maxf(0.0001, gain * (0.36 if storm else 0.22)))
	if gain > 0.001 and not _shower.playing:
		_shower.play()
	elif gain <= 0.001 and _shower.playing:
		_shower.stop()

func _audio_player(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	player.stream = load(path) as AudioStream
	add_child(player)
	return player

func _precipitation(winter: bool) -> CPUParticles3D:
	var system := CPUParticles3D.new()
	system.name = "Snow" if winter else "Rain"
	system.emitting = false
	system.amount = 1100 if winter else 1900
	system.lifetime = 4.9 if winter else 0.66
	system.preprocess = 0.5
	system.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	system.emission_box_extents = Vector3(21.0, 0.25, 21.0)
	system.direction = Vector3(0.27, -1.0, 0.09)
	system.spread = 14.0 if winter else 2.5
	system.initial_velocity_min = 1.9 if winter else 11.6
	system.initial_velocity_max = 2.7 if winter else 13.4
	system.gravity = Vector3(0.0, -0.22 if winter else -2.1, 0.0)
	system.scale_amount_min = 0.58
	system.scale_amount_max = 1.2
	system.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	system.particle_flag_align_y = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.034, 0.032, 0.031) if winter else Vector3(0.009, 0.36, 0.009)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color("e0e8f5df") if winter else Color("b0d4e77e")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	system.mesh = mesh
	add_child(system)
	return system
