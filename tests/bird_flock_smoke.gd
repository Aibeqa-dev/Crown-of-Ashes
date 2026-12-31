extends "res://tests/checks.gd"
## One flock a day, in clear daylight, and birds are heard only while it passes.

const Flock = preload("res://scripts/bird_flock_3d.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Scene = preload("res://World3D.tscn")
const World = preload("res://scripts/world_system.gd")
const STEP := 0.1

var _caws := 0

func _run() -> void:
	for world_seed: int in [1, 1848, 70707]:
		_check_year(world_seed)
	_check_jumps()
	await _check_view()
	_finish()

func _flock(world_seed: int) -> Flock:
	var flock := Flock.new()
	root.add_child(flock)
	flock.setup(world_seed)
	flock.caw = func(_cue: String, _place: Vector2, _gain: float, _kind: int) -> void: _caws += 1
	return flock

func _check_year(world_seed: int) -> void:
	var flock := _flock(world_seed)
	for day in Calendar.YEAR_DAYS:
		var flights := 0
		var was := false
		_caws = 0
		for index in int(Calendar.DAY_SECONDS / STEP):
			var clock := day * Calendar.DAY_SECONDS + index * STEP
			var heard := _caws
			flock.advance(STEP, clock, Vector3.ZERO, Vector3.BACK)
			_check(_caws == heard or flock.is_flying(), "no bird is heard without the flock")
			if flock.is_flying():
				_check(not Calendar.is_night(clock) and Calendar.weather(clock, world_seed) == "clear", "it flies in clear daylight, day %d at %.0f" % [day, clock])
			flights += int(flock.is_flying() and not was)
			was = flock.is_flying()
		_check(flights == 1, "one flock on day %d, not %d" % [day, flights])
		_check(_caws >= 4, "the flock caws: %d" % _caws)
	flock.free()

func _check_jumps() -> void:
	var flock := _flock(5)
	var due := Flock.moment(3, 5) + 3.0 * Calendar.DAY_SECONDS
	flock.advance(STEP, due + 1.0, Vector3.ZERO, Vector3.BACK)
	flock.advance(STEP, due + 1.1, Vector3.ZERO, Vector3.BACK)
	_check(not flock.is_flying(), "a world opened later in the morning does not get another flock")
	flock.advance(STEP, due - 60.0, Vector3.ZERO, Vector3.BACK)
	flock.advance(STEP, due + 60.0, Vector3.ZERO, Vector3.BACK)
	_check(not flock.is_flying(), "skipped time brings no flock")
	flock.free()

func _check_view() -> void:
	var view: Node3D = Scene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	view.snap_focus(Vector2.ZERO)
	view.set_process(false)
	var heard: Array[String] = []
	view.sounds.heard.connect(func(cue: String, _place: Vector2) -> void: heard.append(cue))
	var due := Flock.moment(0, 1848)
	for clock: float in [due - 0.1, due + 0.1]:
		view._calendar = clock
		view._process(STEP)
	_check(view._flock.is_flying(), "the flock comes in the world")
	for _index in 100:
		view._process(STEP)
	_check(heard.count("crow") >= 4, "it is heard in the world: %s" % [heard])
	view.queue_free()
	await process_frame
