extends Node

const GraphicsDetail = preload("res://scripts/graphics_detail.gd")

signal changed(values: Dictionary)
signal display_review(seconds: int)

const CONFIG_PATH := "user://client.cfg"
const SECTION := "client"
const REVIEW_SECONDS := 15
const DISPLAY_KEYS := ["window_mode", "resolution"]
const WINDOW_MODES := ["windowed", "borderless", "fullscreen"]
## 0 stands for no limit. Any whole number of the range is fine too.
const FPS_LIMITS := [0, 60, 120, 144]
const FPS_RANGE := Vector2i(30, 360)
const EFFECT_LEVELS := ["high", "medium", "low"]

const DEFAULT_KEYS := {
	"move_up": KEY_W, "move_down": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"sprint": KEY_SHIFT, "crouch": KEY_CTRL, "interact": KEY_E, "team": KEY_V, "inventory": KEY_I, "build": KEY_B,
	"settlement": KEY_O, "map": KEY_M, "mode": KEY_TAB,
	"hotbar_1": KEY_1, "hotbar_2": KEY_2, "hotbar_3": KEY_3, "hotbar_4": KEY_4,
	"hotbar_5": KEY_5, "hotbar_6": KEY_6, "hotbar_7": KEY_7, "hotbar_8": KEY_8,
	"reset_camera": KEY_R, "rotate_build": KEY_Q,
	"hero": KEY_H, "skill_dash": KEY_SPACE, "skill_whirl": KEY_F, "skill_rally": KEY_G,
	"demolish": KEY_X,
}

var values: Dictionary = {}
var _previous_display: Dictionary = {}
var _review_timer: Timer
var _last_reported := 0

func _ready() -> void:
	_review_timer = Timer.new()
	_review_timer.one_shot = true
	_review_timer.ignore_time_scale = true
	_review_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_review_timer.timeout.connect(confirm_display.bind(false))
	add_child(_review_timer)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func defaults() -> Dictionary:
	var result := {
		"window_mode": "windowed", "resolution": "1280x800", "world_resolution": "native", "vsync": true,
		"fps_limit": 0, "show_fps": false, "effects": "high", "reduce_motion": false, "finisher_camera": true,
		"master": 100, "music": 100, "sfx": 100, "language": "ru",
		"camera_speed": 100, "keys": DEFAULT_KEYS.duplicate(),
	}
	result.merge(GraphicsDetail.level(result.effects))
	return result

func key(action: String) -> int:
	var bindings: Dictionary = values.get("keys", DEFAULT_KEYS)
	return int(bindings.get(action, KEY_NONE))

func load_settings() -> void:
	var previous := values
	var review_was_open := not _previous_display.is_empty()
	_stop_review()
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	var stored := defaults()
	# Files of earlier versions know only the level, so the parts of the picture follow it.
	stored.merge(GraphicsDetail.level(str(config.get_value(SECTION, "effects", stored.effects))), true)
	for option in stored.keys():
		stored[option] = config.get_value(SECTION, option, stored[option])
	values = _normalize(stored)
	_apply_runtime(previous if review_was_open else {})
	changed.emit(values.duplicate(true))
	if review_was_open:
		display_review.emit(0)

func apply(candidate: Dictionary, preview: bool = true) -> bool:
	var previous := values if not values.is_empty() else defaults()
	var merged := previous.duplicate(true)
	# A new level brings its own values for everything that is not named next to it.
	if candidate.has("effects") and candidate.effects != previous.effects:
		merged.merge(GraphicsDetail.level(str(candidate.effects)), true)
	merged.merge(candidate, true)
	if candidate.get("keys") is Dictionary:
		var bindings: Dictionary = previous["keys"].duplicate()
		bindings.merge(candidate["keys"], true)
		merged["keys"] = bindings
	values = _normalize(merged)

	var display_changed := _display_values(previous) != _display_values(values)
	var review_was_open := not _previous_display.is_empty()
	if preview and _has_display() and display_changed and not review_was_open:
		_previous_display = _display_values(previous)
	if not preview or _previous_display == _display_values(values):
		_stop_review()
	var pending := not _previous_display.is_empty()
	if pending and display_changed:
		_last_reported = REVIEW_SECONDS
		_review_timer.start(REVIEW_SECONDS)
		set_process(true)
	_apply_runtime(previous)
	_save_committed()
	changed.emit(values.duplicate(true))
	if pending and display_changed:
		display_review.emit(REVIEW_SECONDS)
	elif review_was_open and not pending:
		display_review.emit(0)
	return pending

func confirm_display(keep: bool) -> void:
	if _previous_display.is_empty():
		return
	var previous := values.duplicate(true)
	if not keep:
		values.merge(_previous_display, true)
	_stop_review()
	_apply_runtime(previous)
	_save_committed()
	changed.emit(values.duplicate(true))
	display_review.emit(0)

func _process(_delta: float) -> void:
	if _previous_display.is_empty():
		return
	var seconds := maxi(1, ceili(_review_timer.time_left))
	if seconds != _last_reported:
		_last_reported = seconds
		display_review.emit(seconds)

func _stop_review() -> void:
	if is_instance_valid(_review_timer):
		_review_timer.stop()
	_previous_display.clear()
	_last_reported = 0
	set_process(false)

func _save_committed() -> void:
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	for option in values:
		config.set_value(SECTION, option, _previous_display.get(option, values[option]))
	var draft := "%s.%d.%d.tmp" % [CONFIG_PATH, OS.get_process_id(), get_instance_id()]
	var failure := config.save(draft)
	if failure == OK:
		failure = DirAccess.rename_absolute(ProjectSettings.globalize_path(draft), ProjectSettings.globalize_path(CONFIG_PATH))
	if failure != OK:
		push_warning("Could not save client settings (%s)" % error_string(failure))

func _apply_runtime(previous: Dictionary) -> void:
	Engine.max_fps = int(values.fps_limit)
	_apply_volume(&"Master", int(values.master))
	_apply_volume(&"Music", int(values.music))
	_apply_volume(&"SFX", int(values.sfx))
	if not _has_display():
		return
	if not previous.has("vsync") or previous.vsync != values.vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	if previous.is_empty() or _display_values(previous) != _display_values(values):
		_apply_window()

func _apply_volume(bus: StringName, percent: int) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(index, bus)
		if bus != &"Master":
			AudioServer.set_bus_send(index, &"Master")
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, percent / 100.0)))
	AudioServer.set_bus_mute(index, percent == 0)

func _apply_window() -> void:
	var window := get_tree().root
	var screen := window.current_screen
	match values.window_mode:
		"borderless":
			window.mode = Window.MODE_FULLSCREEN
		"fullscreen":
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			window.mode = Window.MODE_WINDOWED
			window.borderless = false
			var parts: PackedStringArray = values.resolution.split("x")
			var requested := Vector2i(parts[0].to_int(), parts[1].to_int())
			var area := DisplayServer.screen_get_usable_rect(screen)
			if area.size.x > 0 and area.size.y > 0:
				var frame := area.size - Vector2i(16, 48)
				requested = requested.min(frame.max(Vector2i(320, 240)))
			window.size = requested
			if area.size.x > 0 and area.size.y > 0:
				window.position = area.position + (area.size - window.size) / 2

## A full screen keeps the resolution of the display, which leaves text sharp and other windows alone.
## A lower resolution there means that the world is drawn with fewer pixels. Returns the share per side.
func world_share() -> float:
	if not _has_display() or values.window_mode == "windowed":
		return 1.0
	return share_of(values.world_resolution, DisplayServer.screen_get_size(get_tree().root.current_screen))

static func share_of(resolution: String, screen: Vector2i) -> float:
	var parts := resolution.split("x")
	if parts.size() != 2 or screen.x <= 0 or screen.y <= 0:
		return 1.0
	return clampf(minf(parts[0].to_float() / screen.x, parts[1].to_float() / screen.y), 0.25, 1.0)

func _has_display() -> bool:
	return is_inside_tree() and DisplayServer.get_name() != "headless"

func _display_values(source: Dictionary) -> Dictionary:
	var result := {}
	for option in DISPLAY_KEYS:
		result[option] = source.get(option)
	return result

func _normalize(candidate: Dictionary) -> Dictionary:
	var result := defaults()
	if candidate.get("window_mode") in WINDOW_MODES:
		result.window_mode = candidate.window_mode
	if candidate.get("effects") in EFFECT_LEVELS:
		result.effects = candidate.effects
	result.merge(GraphicsDetail.of(candidate, result.effects), true)
	if candidate.get("language") in ["ru", "en"]:
		result.language = candidate.language
	var limit: Variant = candidate.get("fps_limit")
	if limit is int and (limit == 0 or (limit >= FPS_RANGE.x and limit <= FPS_RANGE.y)):
		result.fps_limit = limit
	var resolution := _resolution(candidate.get("resolution"))
	if not resolution.is_empty():
		result.resolution = resolution
	# Apart from the size of the window, so that the small default window does not blur a full screen.
	var world_resolution := _resolution(candidate.get("world_resolution"))
	if not world_resolution.is_empty():
		result.world_resolution = world_resolution
	for option in ["vsync", "show_fps", "reduce_motion", "finisher_camera"]:
		if candidate.get(option) is bool:
			result[option] = candidate[option]
	for option in ["master", "music", "sfx", "camera_speed"]:
		var value: Variant = candidate.get(option)
		if (value is int or value is float) and is_finite(float(value)):
			result[option] = clampi(int(value), 50, 150) if option == "camera_speed" else clampi(int(value), 0, 100)
	var requested: Variant = candidate.get("keys")
	if requested is Dictionary:
		result["keys"] = _normalize_keys(requested)
	return result

func _resolution(value: Variant) -> String:
	if not value is String:
		return ""
	var parts: PackedStringArray = value.to_lower().strip_edges().split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return ""
	var width := parts[0].to_int()
	var height := parts[1].to_int()
	if width < 640 or width > 7680 or height < 480 or height > 4320:
		return ""
	return "%dx%d" % [width, height]

func _normalize_keys(requested: Dictionary) -> Dictionary:
	var bindings := {}
	var occupied := {}
	for action in DEFAULT_KEYS:
		var code: Variant = requested.get(action, DEFAULT_KEYS[action])
		if _valid_key(code) and not occupied.has(code):
			bindings[action] = code
			occupied[code] = true
	for action in DEFAULT_KEYS:
		if bindings.has(action):
			continue
		var fallback: int = DEFAULT_KEYS[action]
		if occupied.has(fallback):
			for available: int in DEFAULT_KEYS.values():
				if not occupied.has(available):
					fallback = available
					break
		bindings[action] = fallback
		occupied[fallback] = true
	return bindings

func _valid_key(value: Variant) -> bool:
	if not value is int or value < KEY_SPACE or value >= (1 << 23) or value == KEY_ESCAPE:
		return false
	var label := OS.get_keycode_string(value)
	return not label.is_empty() and label != "Unknown"
