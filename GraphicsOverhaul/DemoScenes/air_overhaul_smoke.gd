extends SceneTree
## Haze and sunbeams must follow the hour and the weather, and the air of the game must come back.
## godot --path . -s GraphicsOverhaul/DemoScenes/air_overhaul_smoke.gd   (needs a window and Forward+)

const World = preload("res://scripts/world_system.gd")
const AirOverhaul = preload("res://GraphicsOverhaul/Air/air_overhaul.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const DAY := Calendar.DAY_SECONDS

var _view: Node3D
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for step in 11:
		var grey := AirOverhaul.grade(Color.WHITE * (step / 10.0))
		_check(maxf(absf(grey.r - grey.g), absf(grey.b - grey.g)) < 0.035, "the palette tints grey")
	var grass := AirOverhaul.grade(Color(0.25, 0.60, 0.15))
	_check(grass.r > 0.30 and grass.g < 0.60, "the green stays as it was")
	_check(AirOverhaul.grade(Color(0.8, 0.5, 0.3)).is_equal_approx(Color(0.8, 0.5, 0.3)) or absf(AirOverhaul.grade(Color(0.8, 0.5, 0.3)).r - 0.8) < 0.03, "skin changes its color")
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(World.new(1848))
	_view.set_display_preferences("high", false, "E")
	var environment: Environment = _view._environment
	await _show(DAY * 2.0 + 12.0)
	var own := _air(environment)
	var air := AirOverhaul.attach(_view)
	if air == null:
		printerr("AIR_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	await _show(DAY * 2.0 + 12.0)
	_check(environment.fog_enabled and environment.adjustment_color_correction != null, "no haze or palette")
	_check(environment.fog_density > 0.05 and environment.fog_depth_end > environment.fog_depth_begin, "the haze of the day is missing")
	_check(not air._beams.visible, "sunbeams shine at noon")
	await _show(DAY * 2.0 + 452.0)
	_check(air._beams.visible, "no sunbeams in the morning")
	# The empty view has no trees yet, so a wood is planted for the test.
	for x in 4:
		_view._resources[Vector2i(x, 40)] = {"node": Node3D.new(), "source": "wood", "available": true}
	await create_timer(0.7).timeout
	_check(air._beams.multimesh.instance_count >= 8, "the wood has no sunbeams")
	for x in 4:
		_view._resources[Vector2i(x, 40)].node.free()
		_view._resources.erase(Vector2i(x, 40))
	await _show(DAY * 2.0 + 290.0)
	_check(not air._beams.visible, "sunbeams shine at night")
	await _show(DAY * 2.0 + 12.0)
	air.enabled = false
	await _show(DAY * 2.0 + 12.0)
	_check(_air(environment) == own and not air._beams.visible, "switched off, the air of the game does not come back")
	air.enabled = true
	await _show(DAY * 2.0 + 12.0)
	_check(environment.fog_enabled, "switched on again, there is no haze")
	air.queue_free()
	await _show(DAY * 2.0 + 12.0)
	_check(_air(environment) == own, "removed, the air of the game does not come back")
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("AIR_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("AIR_OVERHAUL_OK palette, haze, sunbeams by the hour, switched off, on, removed")
	quit(0 if _problems.is_empty() else 1)

func _show(clock: float) -> void:
	_view.set_snapshot({"calendar_time": clock, "game_time": 0.0}, "")
	await create_timer(0.3).timeout

func _air(environment: Environment) -> Array:
	return AirOverhaul.KEYS.map(func(key: String) -> Variant: return environment.get(key))

func _check(passed: bool, problem: String) -> void:
	if not passed and problem not in _problems:
		_problems.append(problem)
