extends SceneTree

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const Tracks = preload("res://scripts/snow_tracks_3d.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const CLEAR := 38.0
const SNOWY := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS + 360.0
const STEP := 0.05

var view: Node3D
var tracks: Tracks
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for look: Array in [["high", false], ["low", true]]:
		_open(look[0], look[1])
		_walk(CLEAR)
		_check(tracks.count() == 0, "Bare ground keeps no prints")
		_walk(SNOWY)
		var kinds := {}
		for slot in tracks.count():
			kinds[tracks._kinds[slot]] = int(kinds.get(tracks._kinds[slot], 0)) + 1
		for kind in [Tracks.BOOT, Tracks.HOOF, Tracks.CLAW]:
			_check(int(kinds.get(kind, 0)) >= 4, "Prints of kind %d are missing with %s effects: %s" % [kind, look[0], kinds])
		_check(tracks.visible, "Prints are shown")
		_check(_on_both_sides(), "Left and right boots press beside the path")
		var standing := tracks.count()
		for step in 20:
			_advance(SNOWY)
		_check(tracks.count() == standing, "Standing actors leave no prints")
		_check_surface()
		tracks.advance(Tracks.SECONDS + 1.0, 1.0)
		_check(tracks.count() == 0 and not tracks.visible, "Fresh snow fills old prints")
		tracks.press(Vector2.ZERO, 0.0, Tracks.BOOT)
		tracks.advance(STEP, 0.0)
		_check(tracks.count() == 0, "Prints melt with the snow")
		for index in Tracks.CAPACITY + 5:
			tracks.press(Vector2.ZERO, 0.0, Tracks.BOOT)
		_check(tracks.count() == Tracks.CAPACITY, "The pool replaces its oldest prints")
		tracks.clear()
		tracks.press(_water(), 0.0, Tracks.BOOT)
		_check(tracks.count() == 0, "Water keeps no prints")
		view.free()
	if _passed:
		print("SNOW_TRACKS_OK boots, hooves and claws on snow only, both feet, fading, water, low effects"
			+ ("" if DisplayServer.get_name() == "headless" else ", slopes and foundations"))
	quit(0 if _passed else 1)

func _open(quality: String, reduced: bool) -> void:
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	view.set_process(false)
	view.set_display_preferences(quality, reduced, "E")
	view.snap_focus(Vector2(2, 1))
	tracks = view.motion.tracks

func _walk(phase: float) -> void:
	var frame := {
		"calendar_time": phase + view.weather.phase_shift(floori(phase / Calendar.DAY_SECONDS)),
		"players": {"hero": {"x": 0.0, "y": 0.0, "appearance": {}}},
		"animals": {
			"chicken": {"x": 0.0, "y": 2.0, "species": "chicken", "hp": 22.0},
			"pig": {"x": 0.0, "y": 3.0, "species": "pig", "hp": 46.0},
		},
	}
	for step in 60:
		frame.game_time = view._frame.get("game_time", 0.0) + STEP
		frame.players.hero.x = step * STEP * 1.5
		for animal: String in frame.animals:
			frame.animals[animal].x = step * STEP
		view.set_snapshot(frame.duplicate(true), "hero")
		_advance(phase)
	for step in 40:
		_advance(phase)

func _advance(phase: float) -> void:
	view._calendar = phase + view.weather.phase_shift(floori(phase / Calendar.DAY_SECONDS))
	for entity: Dictionary in view._entities.values():
		if entity.group in ["players", "animals"]:
			entity.animation.advance(STEP)
	view._process(STEP)

func _on_both_sides() -> bool:
	var left := 0
	var right := 0
	for slot in tracks.count():
		if tracks._kinds[slot] == Tracks.BOOT:
			left += int(tracks._spots[slot].y < -0.01)
			right += int(tracks._spots[slot].y > 0.01)
	return left > 1 and right > 1

func _check_surface() -> void:
	if DisplayServer.get_name() == "headless":
		# Without a renderer the engine does not store instance transforms.
		return
	var cell := Vector2i(tracks._spots[0].round())
	view._terrain.set_footprints({cell: "test"})
	tracks.resurface()
	for slot in tracks.count():
		var at: Vector3 = tracks.multimesh.get_instance_transform(slot).origin
		_check(absf(at.y - view._terrain.height_at(tracks._spots[slot])) <= Tracks.LIFT + 0.001, "A print lies on the surface")
	view._terrain.set_footprints({})
	tracks.resurface()

func _water() -> Vector2:
	for z in range(-14, 14):
		for x in range(-14, 14):
			var at := Vector2(x, z)
			if view._terrain.has_ground(at) and view._terrain.height_at(at) <= World.WATER_SURFACE_Y:
				return at
	_check(false, "No water near the start")
	return Vector2.ZERO

func _check(condition: bool, message: String) -> void:
	if not condition:
		_passed = false
		printerr("SNOW_TRACKS_FAILED " + message)
