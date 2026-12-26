extends Node

enum Track { MENU, WORLD, BATTLE }

const AUDIO_PATH := "res://art/audio/"
const MUSIC_TRACKS := ["menu-theme", "world-theme"]
const MUSIC_LEVELS := [-10.0, -12.0, -20.0]
const COMBAT_MUSIC_HOLD := 10.0
const CUES := ["ui", "gather", "craft", "drop", "pickup", "hit", "build"]
const WORLD_CUES := ["wood-chop", "tree-fall", "stone-hit", "stone-break", "construction-work", "construction-complete", "war-horn", "fire-burst", "level-up", "gust", "ice-crack", "ice-break", "ram-hit", "catapult-shot", "arrow-shot", "shield-block"]
const BREAK_IMPACTS := {"tree-fall": "wood-chop", "stone-break": "stone-hit"}
const VARIABLE_PITCH_CUES := ["arrow-shot", "shield-block", "ram-hit", "catapult-shot", "ice-crack", "wood-chop", "stone-hit", "construction-work"]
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
var _combat_music_until := -INF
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
	var battle_theme := load(AUDIO_PATH + "battle-theme.mp3") as AudioStreamMP3
	if battle_theme != null:
		battle_theme.loop = true
	_music.append(_add_player(battle_theme, &"Music", SILENT_DB))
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
			var impact: String = BREAK_IMPACTS.get(event.cue, "")
			if not impact.is_empty():
				nearest[impact] = minf(distance, float(nearest.get(impact, INF)))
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
		_combat_music_until = -INF
		for cue: String in WORLD_CUES:
			var player: AudioStreamPlayer = _cues.get(cue)
			if player != null:
				player.stop()
	_select_music(Track.WORLD if active else Track.MENU)


func observe_attack(raid_active: bool, took_hit: bool, world_time: float) -> void:
	if not _in_world:
		return
	if took_hit:
		_combat_music_until = world_time + COMBAT_MUSIC_HOLD
	_select_music(Track.BATTLE if raid_active or world_time < _combat_music_until else Track.WORLD)


func _select_music(index: Track) -> void:
	if _music.is_empty():
		return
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
	_music_fade = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_music_fade.tween_property(next_track, "volume_db", MUSIC_LEVELS[index], FADE_SECONDS)
	for player in _music:
		if player != next_track and player.playing:
			_music_fade.tween_property(player, "volume_db", SILENT_DB, FADE_SECONDS)
			_music_fade.finished.connect(player.stop)


func _add_player(stream: AudioStream, channel: StringName, level: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = channel if AudioServer.get_bus_index(channel) >= 0 else &"Master"
	player.volume_db = level
	add_child(player)
	return player
