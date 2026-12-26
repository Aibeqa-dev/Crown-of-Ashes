extends SceneTree
## The grim look must change the picture and leave nothing behind when it is switched off or removed.
## godot --path . --fixed-fps 30 --resolution 320x180 -s GraphicsOverhaul/DemoScenes/mood_overhaul_smoke.gd   (needs a window and Forward+)

const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Mood = preload("res://GraphicsOverhaul/Mood/mood_overhaul.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const DAY := Calendar.DAY_SECONDS
const NIGHT := DAY * 2.0 + 290.0
const NOON := DAY * 2.0 + 12.0

var _view: Node3D
var _frame: Dictionary
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var fire := Mood.grade(Color(0.95, 0.50, 0.15))
	var grass := Mood.grade(Color(0.25, 0.60, 0.15))
	_check(fire.s > 0.6, "the fire loses its color")
	_check(grass.s < 0.55, "the grass stays bright")
	var sim := Sim.new()
	sim.open(Worlds.SEED, "user://mood-smoke-%d.json" % Time.get_ticks_usec())
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_frame = sim.snapshot(hero).duplicate(true)
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(sim.world)
	# The flicker of the fires would hide a value that is left behind.
	_view.set_display_preferences("high", true, "E")
	Overhaul.apply(_view, true)
	# The values are checked and not the picture, so nothing has to be drawn.
	RenderingServer.render_loop_enabled = false
	var own := {NIGHT: await _look(NIGHT), NOON: await _look(NOON)}
	_check(own[NIGHT].fires.size() > 0, "the village has no fire")
	var mood := Mood.attach(_view)
	if mood == null:
		printerr("MOOD_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	for moment: float in own:
		_check(await _look(moment) != own[moment], "the grim look changes nothing at %.0f" % moment)
	var sparks := _view.find_children("Embers3D", "", true, false).size() + _view.find_children("@CPUParticles3D*", "", true, false).size()
	_check(sparks > 0, "the fires have no sparks")
	var settled := await _look(NIGHT)
	await _look(NOON)
	_check(_same(await _look(NIGHT), settled), "the values pile up from frame to frame")
	mood.enabled = false
	for moment: float in own:
		_check(_same(await _look(moment), own[moment]), "switched off, the look of the game does not come back at %.0f" % moment)
	_check(_view.find_children("Embers3D", "", true, false).is_empty(), "sparks stay after the switch")
	mood.enabled = true
	_check(_same(await _look(NIGHT), settled), "switched on again, the look differs")
	# The two settings of the player change in any order.
	Overhaul.apply(_view, false, true)
	await _look(NIGHT)
	Overhaul.apply(_view, true, true)
	_check(_same(await _look(NIGHT), settled), "after the old graphics the grim look differs")
	Overhaul.apply(_view, true, false)
	for moment: float in own:
		_check(_same(await _look(moment), own[moment]), "the setting does not bring back the look of the game at %.0f" % moment)
	mood.enabled = true
	mood.queue_free()
	for moment: float in own:
		_check(_same(await _look(moment), own[moment]), "removed, the look of the game does not come back at %.0f" % moment)
	RenderingServer.render_loop_enabled = true
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("MOOD_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("MOOD_OVERHAUL_OK night, noon, no piling up, switched off, on, removed")
	quit(0 if _problems.is_empty() else 1)

func _look(moment: float) -> Dictionary:
	_frame.calendar_time = moment
	_view.set_snapshot(_frame.duplicate(true), "")
	for _index in 90:
		await process_frame
	var environment: Environment = _view._environment
	var sun: DirectionalLight3D = _view.get_node("Sun")
	var numbers := {"near": _view.camera.near}
	# Everything else that the environment holds must stay as it is too.
	for property: Dictionary in environment.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE:
			numbers[property.name] = environment.get(property.name)
	for key: String in Mood.KEYS:
		numbers[key] = environment.get(key)
	for key: String in ["light_energy", "light_color", "light_volumetric_fog_energy"]:
		numbers["sun_" + key] = sun.get(key)
	numbers.mist = (_view._look._mist.material as ShaderMaterial).get_shader_parameter(&"amount")
	var fires := []
	for entity: Dictionary in _view._entities.values():
		for part: String in ["fire", "lamp"]:
			var light: OmniLight3D = entity.get(part)
			if is_instance_valid(light) and light.visible:
				fires.append([light.light_energy, light.omni_range, light.light_color, light.light_volumetric_fog_energy])
	numbers.fires = fires
	return numbers

func _same(one: Dictionary, other: Dictionary) -> bool:
	for key: String in one:
		if not _close(one[key], other[key]):
			print("differs: %s %s and %s" % [key, one[key], other[key]])
			return false
	return true

func _close(one: Variant, other: Variant) -> bool:
	if one is float:
		return absf(one - other) < 0.002 * maxf(1.0, absf(one))
	if one is Color:
		return one.is_equal_approx(other)
	if one is Array:
		if one.size() != other.size():
			return false
		for index in one.size():
			if not _close(one[index], other[index]):
				return false
		return true
	return one == other

func _check(passed: bool, problem: String) -> void:
	if not passed and problem not in _problems:
		_problems.append(problem)
