extends Node
## Gets the models, the sounds and the shaders of the world ready while the player is still in the menu.
## The sounds are read by other threads. The rest is cut into small steps, so that the menu stays smooth.
## Models must stay on the main thread: in Godot 4.6 a material that is made on another thread while shaders are
## being built can crash the game (fixed in 4.7, godotengine/godot#116203).
## When the player opens a world before the end, `hurry` lets the steps take the whole frame under the loading screen.

const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Looks = preload("res://art/character_sprites.gd")
const Rehearsal = preload("res://scripts/view_rehearsal.gd")
const Sounds = preload("res://scripts/sound_library.gd")
const Stage = preload("res://scripts/warmup_stage_3d.gd")

const FOLDERS := ["res://art/ash/people", "res://art/ash/looks", "res://art/ash/tools", "res://art/ash/nature",
	"res://art/ash/places", "res://art/ash/siege", "res://art/ash/animals", "res://art/sounds", "res://art/sounds/voice"]
# The menu appears first and is drawn a few times.
const PAUSE := 0.5
## Files that are being read at the same time.
const READERS := 8
## Milliseconds that the steps may take in one frame under the loading screen.
const HURRY_MS := 40
## Milliseconds in one frame of the menu for reading models. Small files go together.
const MENU_MS := 6
## Cues of the sound library in one step.
const CUES := 12

var hurry := false
var done := false

var _waited := 0.0
var _sounds: Array[String] = []
var _reading: Array[String] = []
var _models: Array[String] = []
var _files := 0
# Keeps what was loaded, or it would leave the memory again before the world asks for it.
var _kept: Array[Resource] = []
var _steps: Array[Callable] = []
var _planned := 0
var _stage: Stage
var _rest := false

## settings: the values of settings_system.gd. share: the resolution of the world against the one of the display.
func setup(settings: Dictionary, share: float) -> void:
	_stage = Stage.new()
	_stage.setup(settings, share)
	add_child(_stage)
	for folder: String in FOLDERS:
		for file in ResourceLoader.list_directory(folder):
			match file.get_extension():
				"ogg":
					_sounds.append(folder.path_join(file))
				"glb":
					_models.append(folder.path_join(file))
	_files = _sounds.size() + _models.size()
	_plan()
	_planned = _steps.size()

## From 0 to 1.
func progress() -> float:
	if done:
		return 1.0
	var read := 1.0 - float(_sounds.size() + _reading.size() + _models.size()) / maxf(1.0, _files)
	return (read + 1.0 - float(_steps.size()) / maxf(1.0, _planned)) * 0.5

func _process(delta: float) -> void:
	_waited += delta
	if done or (_waited < PAUSE and not hurry):
		return
	_read_sounds()
	_read_models()
	if not _sounds.is_empty() or not _reading.is_empty() or not _models.is_empty():
		return
	# The menu gets a free frame after every step.
	_rest = not _rest
	if _rest and not hurry:
		return
	var until := Time.get_ticks_msec() + (HURRY_MS if hurry else 0)
	while not _steps.is_empty():
		_steps.pop_front().call()
		if Time.get_ticks_msec() >= until:
			return
	_stage.rest()
	done = true
	set_process(false)

func _read_models() -> void:
	var until := Time.get_ticks_msec() + (HURRY_MS if hurry else MENU_MS)
	while not _models.is_empty() and Time.get_ticks_msec() < until:
		var loaded := load(_models.pop_front())
		if loaded != null:
			_kept.append(loaded)

func _read_sounds() -> void:
	for path in _reading.duplicate():
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_reading.erase(path)
		var loaded := ResourceLoader.load_threaded_get(path)
		if loaded != null:
			_kept.append(loaded)
	while _reading.size() < READERS and not _sounds.is_empty():
		var path: String = _sounds.pop_front()
		if ResourceLoader.load_threaded_request(path) == OK:
			_reading.append(path)

func _plan() -> void:
	var cues := Sounds.recorded()
	for first in range(0, cues.size(), CUES):
		_steps.append(func() -> void:
			for cue in cues.slice(first, first + CUES):
				Sounds.cue(cue))
	_steps.append_array(_stage.scenery())
	var cast := Rehearsal.cast()
	for tool: String in cast.tools:
		_steps.append(Avatar.prepare.bind([], [tool]))
	for body: String in cast.bodies:
		_steps.append(Avatar.prepare.bind([body], []))
		_steps.append(_stage.show_fighter.bind(body))
	for sex: String in Avatar.SEXES:
		_steps.append(func() -> void: Avatar.prepare_bare(sex))
		for style in Looks.HAIR_STYLES:
			_steps.append(func() -> void: Avatar.prepare_hero(sex, style, _stage.skeleton()))
	_steps.append_array(_stage.nature())
	# The last ones need a moment to be drawn.
	for _index in 2:
		_steps.append(func() -> void: pass)

func _exit_tree() -> void:
	# A file that is still being read must be taken, or the engine complains about it at the end.
	for path in _reading:
		ResourceLoader.load_threaded_get(path)
	_reading.clear()
