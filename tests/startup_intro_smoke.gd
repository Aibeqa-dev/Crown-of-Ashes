extends SceneTree
## The film before the main menu. Run with a window (xvfb-run) and an empty profile.
## With --shots=DIR it also saves frames as the player sees them.

const Intro := preload("res://StartupIntro.tscn")
const PROGRESS_PATH := "user://prologue.cfg"

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("FAIL: ", what)

func _press_escape() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.physical_keycode = KEY_ESCAPE
		event.pressed = pressed
		Input.parse_input_event(event)
	await process_frame
	await process_frame

func _run() -> void:
	var shots := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			shots = argument.trim_prefix("--shots=")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS_PATH))

	# The first showing runs to the end and cannot be skipped.
	var first := Intro.instantiate()
	var state := {"first": false, "second": false}
	first.completed.connect(func() -> void: state.first = true)
	root.add_child(first)
	await process_frame
	var video: VideoStreamPlayer = first.get_node("Frame/Video")
	_check(video.is_playing(), "the film starts")
	var length := video.get_stream_length()
	_check(length > 29.0 and length < 31.0, "the film lasts 30 s, not %.1f" % length)
	_check(not first.get_node("Skip").visible, "no skip button on the first showing")
	await _press_escape()
	_check(not state.first, "Esc does not skip the first showing")
	var marks: Array[float] = [1.0, 5.0, 13.0, 24.0, 28.0]
	var limit := Time.get_ticks_msec() + 60000
	while not state.first and Time.get_ticks_msec() < limit:
		await process_frame
		if not marks.is_empty() and video.is_playing() and video.stream_position >= marks[0]:
			var mark: float = marks.pop_front()
			var frame := video.get_video_texture().get_size()
			_check(frame == Vector2(1920, 1080), "the frame is 1920x1080, not %s" % frame)
			if not shots.is_empty():
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/intro_%02d.png" % [shots, int(mark)])
	_check(state.first, "the film ends by itself")
	_check(marks.is_empty(), "the film played through all its scenes")
	first.queue_free()

	# Every later showing can be skipped at once.
	var second := Intro.instantiate()
	second.completed.connect(func() -> void: state.second = true)
	root.add_child(second)
	await process_frame
	_check(second.get_node("Skip").visible, "the skip button is there on the second showing")
	_check(not state.second, "the second showing waits for the player")
	await _press_escape()
	_check(state.second, "Esc skips the second showing")
	second.queue_free()
	await process_frame
	print("startup_intro_smoke: ", "OK" if _failures == 0 else "%d failures" % _failures)
	quit(0 if _failures == 0 else 1)
