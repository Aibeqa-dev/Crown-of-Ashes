extends RefCounted
## Recorded sounds of the game. A cue has several takes, art/sounds/<cue>-1.ogg and on, and never repeats the last one.
## A loop is art/sounds/<name>-loop.ogg. Where every recording comes from is listed in art/sounds/SOURCES.md.

const PATH := "res://art/sounds/"
const VOICES := "voice/"
## How far a take may stray from its pitch. The number is a factor, so 1.06 is about one semitone.
const PITCH := {
	"ui": 1.02, "page": 1.03, "bell": 1.0, "level-up": 1.0, "war-horn": 1.015, "rooster": 1.04, "owl": 1.03,
	"thunder-near": 1.08, "thunder-far": 1.10, "wolf-howl": 1.05,
}
const USUAL_PITCH := 1.06
const VOICE_PITCH := 1.02
## How much louder or quieter than its neighbor one take may sound, in decibels.
const UNEVEN_DB := 1.2

static var _shelf: Dictionary[String, AudioStream] = {}

## All takes of a cue as one stream, or null when there is no recording.
static func cue(name: String) -> AudioStream:
	if _shelf.has(name):
		return _shelf[name]
	if name == "raid-drum":
		_shelf[name] = _drum_strike()
		return _shelf[name]
	var takes := AudioStreamRandomizer.new()
	takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	var voice := name.begins_with(VOICES)
	takes.random_pitch = VOICE_PITCH if voice else float(PITCH.get(name, USUAL_PITCH))
	takes.random_volume_offset_db = 0.0 if voice or name == "ui" else UNEVEN_DB
	while ResourceLoader.exists(_take(name, takes.streams_count + 1)):
		takes.add_stream(-1, load(_take(name, takes.streams_count + 1)))
	_shelf[name] = takes if takes.streams_count > 0 else null
	return _shelf[name]

## Loads every cue ahead of time, about seven megabytes, so that the first cry of a battle does not wait for the disk.
static func prepare() -> void:
	for name in recorded():
		cue(name)

## The names of all cues that have a recording.
static func recorded() -> PackedStringArray:
	var names := PackedStringArray()
	for folder: String in ["", VOICES]:
		for file in ResourceLoader.list_directory(PATH + folder):
			if file.ends_with("-1.ogg"):
				names.append(folder + file.trim_suffix("-1.ogg"))
	return names

static func has_cue(name: String) -> bool:
	return name == "raid-drum" or ResourceLoader.exists(_take(name, 1))

## One short, original percussion sound for the enemy drummer.
static func _drum_strike() -> AudioStreamWAV:
	var drum := AudioStreamWAV.new()
	drum.format = AudioStreamWAV.FORMAT_16_BITS
	drum.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(12000)
	for index in 6000:
		var t := float(index) / drum.mix_rate
		var air := sin(TAU * (63.0 * t + 1.6 * (1.0 - exp(-50.0 * t)))) * exp(-20.0 * t)
		var skin := sin(TAU * 156.0 * t) * exp(-48.0 * t)
		var attack := minf(1.0, t * 800.0)
		samples.encode_s16(index * 2, roundi(28000.0 * attack * (0.68 * air + 0.18 * skin)))
	drum.data = samples
	return drum

## A recording that goes on without a seam.
static func loop(name: String) -> AudioStream:
	var key := name + "-loop"
	if not _shelf.has(key):
		var stream := load(PATH + key + ".ogg") as AudioStreamOggVorbis
		if stream != null:
			stream = stream.duplicate() as AudioStreamOggVorbis
			stream.loop = true
		_shelf[key] = stream
	return _shelf[key]

## Lets go of every recording, so that nothing is left in memory when the game closes.
static func clear() -> void:
	_shelf.clear()

static func _take(name: String, number: int) -> String:
	return "%s%s-%d.ogg" % [PATH, name, number]
