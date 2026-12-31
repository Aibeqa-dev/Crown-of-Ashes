extends Node

const Library = preload("res://scripts/sound_library.gd")
const Elshibek = preload("res://scripts/elshibek.gd")

## A fight has no music: only its own sounds and voices are heard.
enum Track { SILENCE = -1, MENU, WORLD, ALARM, FAREWELL }

const AUDIO_PATH := "res://art/audio/"
const MUSIC_TRACKS := ["menu-theme", "world-theme"]
const ALARM_TRACK := "alarm-theme.ogg"
const FAREWELL_TRACK := "farewell-theme.ogg"
const MUSIC_LEVELS := [-10.0, -12.0, -12.0, -7.0]
## Seconds without a blow before the music comes back.
const FIGHT_HOLD := 10.0
const CUES := ["ui", "page", "gather", "craft", "anvil", "drop", "pickup", "hit", "build", "eat"]
const WORLD_CUES := ["wood-chop", "tree-fall", "stone-hit", "stone-break", "construction-work", "construction-complete", "war-horn", "raid-drum", "fire-burst", "level-up", "gust", "ice-crack", "ice-break", "ram-hit", "catapult-shot", "arrow-shot", "shield-block", "jaws-snap", "pit-fall", "trap-set", "gate-open", "flood",
	"voice/elshibek-greet", "voice/elshibek-fight", "voice/elshibek-beaten", "voice/elshibek-sitting", "voice/elshibek-again"]
const BREAK_IMPACTS := {"tree-fall": "wood-chop", "stone-break": "stone-hit"}
const DEFAULT_CUE_DB := -6.0
## The sum of a big battle stays below this level instead of crackling.
const CEILING_DB := -1.0
const SILENT_DB := -60.0
const FADE_SECONDS := 1.0
const CUE_COOLDOWN_MS := 75
## One moment of a big fight plays this many places of one cue at most, the nearest first.
const PLACES_PER_CUE := 3

var _music: Array[AudioStreamPlayer] = []
var _cues := {}
var _last_cue := {}
var _last_world_sound := 0
## Plays sounds at their place in the world. Without it they only get quieter with the distance.
var field: Node3D
var _track := Track.SILENCE
var _in_world := false
var _mourning := false
var _fight_until := -INF
var _music_fade: Tween


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_guard_ceiling()
	for track_name: String in MUSIC_TRACKS:
		var stream := load(AUDIO_PATH + track_name + ".wav") as AudioStreamWAV
		if stream != null:
			stream = stream.duplicate() as AudioStreamWAV
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		_music.append(_add_player(stream, &"Music", SILENT_DB))
	var alarm := load(AUDIO_PATH + ALARM_TRACK) as AudioStreamOggVorbis
	if alarm != null:
		alarm.loop = true
	_music.append(_add_player(alarm, &"Music", SILENT_DB))
	_music.append(_add_player(load(AUDIO_PATH + FAREWELL_TRACK), &"Music", SILENT_DB))
	for cue: String in CUES + WORLD_CUES:
		var stream := Library.cue(cue)
		if stream != null:
			var player := _add_player(stream, &"SFX", DEFAULT_CUE_DB)
			if cue in WORLD_CUES:
				player.max_polyphony = 2
			_cues[cue] = player
	set_in_world(_in_world)


func _guard_ceiling() -> void:
	for index in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, index) is AudioEffectHardLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING_DB
	AudioServer.add_bus_effect(0, limiter)

func play_cue(cue: String, gain_db := 0.0) -> void:
	var player: AudioStreamPlayer = _cues.get(cue)
	if player == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_cue.get(cue, -CUE_COOLDOWN_MS)) < CUE_COOLDOWN_MS:
		return
	_last_cue[cue] = now
	player.volume_db = DEFAULT_CUE_DB + gain_db
	player.play()

func observe_world_sounds(events: Array, listener: Vector2, initial: bool) -> void:
	if initial:
		_last_world_sound = 0
	var nearest := {}
	var places := {}
	for event: Dictionary in events:
		var id := int(event.id)
		if id <= _last_world_sound:
			continue
		_last_world_sound = id
		if not initial and event.cue in WORLD_CUES:
			var distance := listener.distance_to(event.position)
			for cue: String in [event.cue, BREAK_IMPACTS.get(event.cue, "")]:
				if not cue.is_empty():
					nearest[cue] = minf(distance, float(nearest.get(cue, INF)))
					places.get_or_add(cue, []).append(event.position)
	for cue: String in nearest:
		if is_instance_valid(field):
			_play_in_field(cue, places[cue], listener)
		else:
			play_cue(cue, -1.65 * float(nearest[cue]))

func _play_in_field(cue: String, places: Array, listener: Vector2) -> void:
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(listener) < b.distance_squared_to(listener))
	_last_cue[cue] = Time.get_ticks_msec()
	for place: Vector2 in places.slice(0, PLACES_PER_CUE):
		var voice := cue.begins_with(Library.VOICES)
		field.play_at(cue, place, Elshibek.VOICE_DB if voice else 0.0, field.VOICE if voice else field.WORK)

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
	Library.clear()


func _exit_tree() -> void:
	stop_playback()


func set_in_world(active: bool) -> void:
	_in_world = active
	if not active:
		field = null
		_fight_until = -INF
		for cue: String in WORLD_CUES:
			var player: AudioStreamPlayer = _cues.get(cue)
			if player != null:
				player.stop()
	_mourning = false
	_select_music(Track.WORLD if active else Track.MENU)


## The alarm plays while raiders draw near. It stops with the first blow, and any fight goes on without music.
func observe_danger(approaching: bool, fighting: bool, took_hit: bool, world_time: float) -> void:
	if not _in_world or _mourning:
		return
	if took_hit:
		_fight_until = world_time + FIGHT_HOLD
	if fighting or world_time < _fight_until:
		_select_music(Track.SILENCE)
	else:
		_select_music(Track.ALARM if approaching else Track.WORLD)


## The farewell after a raid has a melody of its own.
func mourn(active: bool) -> void:
	_mourning = active
	if _in_world:
		_select_music(Track.FAREWELL if active else Track.WORLD)


func _select_music(index: Track) -> void:
	if _music.is_empty() or index == _track:
		return
	var next_track: AudioStreamPlayer = null if index == Track.SILENCE else _music[index]
	if next_track != null and next_track.stream == null:
		return
	_track = index
	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	if next_track == null and not _music.any(func(player: AudioStreamPlayer) -> bool: return player.playing):
		return
	_music_fade = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	if next_track != null:
		if not next_track.playing:
			next_track.volume_db = SILENT_DB
			next_track.play()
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
