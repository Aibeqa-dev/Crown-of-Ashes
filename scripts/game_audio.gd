extends Node

const AUDIO_PATH := "res://art/audio/"
const MUSIC_TRACKS := ["menu-theme", "world-theme"]
const MUSIC_LEVELS := [-10.0, -12.0]
const CUES := ["ui", "gather", "craft", "drop", "pickup", "hit", "build"]
const WORLD_CUES := ["wood-chop", "tree-fall", "stone-hit", "stone-break", "construction-work", "construction-complete"]
const VARIABLE_PITCH_CUES := ["wood-chop", "stone-hit", "construction-work"]
const DEFAULT_CUE_DB := -6.0
const SILENT_DB := -60.0
const FADE_SECONDS := 0.45
const CUE_COOLDOWN_MS := 75

var _music: Array[AudioStreamPlayer] = []
var _cues := {}
var _last_cue := {}
var _last_world_sound := 0
var _track := -1
var _in_world := false
var _music_fade: Tween


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for track_name: String in MUSIC_TRACKS:
		var stream := load(AUDIO_PATH + track_name + ".wav") as AudioStreamWAV
		if stream != null:
			stream = stream.duplicate() as AudioStreamWAV
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		_music.append(_add_player(stream, &"Music", SILENT_DB))
	for cue: String in CUES + WORLD_CUES:
		var stream := load(AUDIO_PATH + cue + ".wav") as AudioStream
		if stream != null:
			var player := _add_player(stream, &"SFX", DEFAULT_CUE_DB)
			if cue in WORLD_CUES:
				player.max_polyphony = 2
			_cues[cue] = player
	set_in_world(_in_world)


func play_cue(cue: String, gain_db := 0.0) -> void:
	var player: AudioStreamPlayer = _cues.get(cue)
	if player == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_cue.get(cue, -CUE_COOLDOWN_MS)) < CUE_COOLDOWN_MS:
		return
	_last_cue[cue] = now
	player.volume_db = DEFAULT_CUE_DB + gain_db
	if cue in VARIABLE_PITCH_CUES:
		player.pitch_scale = randf_range(0.94, 1.06)
	player.play()

func observe_world_sounds(events: Array, listener: Vector2, initial: bool) -> void:
	if initial:
		_last_world_sound = 0
	var nearest := {}
	for event: Dictionary in events:
		var id := int(event.id)
		if id <= _last_world_sound:
			continue
		_last_world_sound = id
		if not initial and event.cue in WORLD_CUES:
			var distance := listener.distance_to(event.position)
			nearest[event.cue] = minf(distance, float(nearest.get(event.cue, INF)))
	for cue: String in nearest:
		play_cue(cue, -1.65 * float(nearest[cue]))


func stop_playback() -> void:
	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	for player in _music:
		player.stop()
		player.stream = null
	for player: AudioStreamPlayer in _cues.values():
		player.stop()
		player.stream = null
	_music.clear()
	_cues.clear()


func _exit_tree() -> void:
	stop_playback()


func set_in_world(active: bool) -> void:
	_in_world = active
	if not active:
		for cue: String in WORLD_CUES:
			var player: AudioStreamPlayer = _cues.get(cue)
			if player != null:
				player.stop()
	if _music.is_empty():
		return
	var index := 1 if active else 0
	var next_track := _music[index]
	if index == _track or next_track.stream == null:
		return
	var previous := _track
	_track = index
	if _music_fade != null:
		_music_fade.kill()
	if not next_track.playing:
		next_track.volume_db = SILENT_DB
		next_track.play()
	if previous == -1:
		next_track.volume_db = MUSIC_LEVELS[index]
		return
	var old_track := _music[previous]
	_music_fade = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_music_fade.tween_property(next_track, "volume_db", MUSIC_LEVELS[index], FADE_SECONDS)
	_music_fade.tween_property(old_track, "volume_db", SILENT_DB, FADE_SECONDS)
	_music_fade.finished.connect(old_track.stop)


func _add_player(stream: AudioStream, channel: StringName, level: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = channel if AudioServer.get_bus_index(channel) >= 0 else &"Master"
	player.volume_db = level
	add_child(player)
	return player
