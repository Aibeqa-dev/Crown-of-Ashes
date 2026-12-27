extends SceneTree
## Rain must soak the ground, and the puddles must dry.
## godot --path . -s GraphicsOverhaul/DemoScenes/ground_overhaul_smoke.gd   (needs a window and Forward+)

const World = preload("res://scripts/world_system.gd")
const GroundOverhaul = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const DAY := Calendar.DAY_SECONDS

var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	var material: ShaderMaterial = view._terrain._ground_material
	var ground := GroundOverhaul.attach(view)
	if ground == null:
		printerr("GROUND_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	view._calendar = DAY * 2.0 + 170.0
	await _wait()
	_check(is_equal_approx(material.get_shader_parameter("soaked"), 1.0), "a long rain does not soak the ground")
	_check(GroundOverhaul.soaked(DAY * 2.0 + 20.0, 1848) == 0.0, "the ground is wet before the rain")
	_check(GroundOverhaul.soaked(DAY * 2.0 + 290.0, 1848) > 0.0, "the puddles go with the last drop")
	_check(GroundOverhaul.soaked(DAY * 2.0 + 400.0, 1848) == 0.0, "the puddles never dry")
	_check(GroundOverhaul.soaked(DAY * 7.0 + 150.0, 1848) == 0.0, "puddles stand in winter")
	view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("GROUND_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("GROUND_OVERHAUL_OK soaked, dried, no puddles in winter")
	quit(0 if _problems.is_empty() else 1)

func _wait() -> void:
	for _index in 4:
		await process_frame

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_problems.append(problem)
