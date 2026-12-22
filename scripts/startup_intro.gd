extends Control

signal completed

const VIDEO_PATH := "res://art/cinematics/prologue.ogv"
const PROGRESS_PATH := "user://prologue.cfg"
const Settings := preload("res://scripts/settings_system.gd")
const Royal := preload("res://art/royal/royal.gd")

@onready var video: VideoStreamPlayer = $Frame/Video
@onready var skip_button: Button = $Skip

var _progress := ConfigFile.new()
var _can_skip := false
var _leaving := false

func _ready() -> void:
	var settings := Settings.new()
	add_child(settings)
	settings.load_settings()
	skip_button.text = "Пропустить  ·  Esc" if settings.values.language == "ru" else "Skip  ·  Esc"
	Royal.button(skip_button, true)
	skip_button.pressed.connect(_skip)
	_progress.load(PROGRESS_PATH)
	_can_skip = _progress.get_value("prologue", "completed", false) == true
	skip_button.visible = _can_skip

	if ResourceLoader.exists(VIDEO_PATH, "VideoStream"):
		video.stream = load(VIDEO_PATH) as VideoStream
	if video.stream == null:
		push_warning("Startup prologue could not be loaded.")
		_leave()
		return
	video.finished.connect(_on_finished)
	video.play()
	if not video.is_playing():
		push_warning("Startup prologue could not start.")
		_leave()

func _unhandled_input(event: InputEvent) -> void:
	if _can_skip and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_skip()

func _skip() -> void:
	if _can_skip:
		_leave()

func _on_finished() -> void:
	if _leaving:
		return
	if not _can_skip:
		_progress.set_value("prologue", "completed", true)
		var failure := _progress.save(PROGRESS_PATH)
		if failure != OK:
			push_warning("Could not save prologue progress (%s)" % error_string(failure))
	_leave()

func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	video.stop()
	completed.emit.call_deferred()
