extends SceneTree
## The light must follow the hour: a bright day, a dark night and shadows that reach over the whole picture.
## godot --path . -s GraphicsOverhaul/DemoScenes/lighting_overhaul_smoke.gd   (needs a window and Forward+)

const World = preload("res://scripts/world_system.gd")
const LightingOverhaul = preload("res://GraphicsOverhaul/Lighting/lighting_overhaul.gd")
const NOON := 480.0 * 2.0 + 40.0
const NIGHT := 480.0 * 2.0 + 290.0

var _view: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(World.new(1848))
	# Without motion the light depends on the clock alone and can be compared.
	_view.set_display_preferences("low", true, "E")
	var problems := PackedStringArray()
	var environment: Environment = _view._environment
	var sun: DirectionalLight3D = _view.get_node("Sun")
	if LightingOverhaul.attach(_view) == null:
		printerr("LIGHTING_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	var energy := {}
	for moment: float in [NOON, NIGHT]:
		_view._calendar = moment
		await _wait()
		energy[moment] = sun.light_energy
		if environment.sky == null or environment.ambient_light_source != Environment.AMBIENT_SOURCE_SKY:
			problems.append("the sky gives no light")
		if sun.directional_shadow_max_distance < _view.CAMERA_OFFSET.length():
			problems.append("the shadows end before the ground")
	if energy[NOON] < energy[NIGHT] * 2.0:
		problems.append("noon is not brighter than night")
	_view.queue_free()
	await process_frame
	for problem in problems:
		printerr("LIGHTING_OVERHAUL_FAILED ", problem)
	if problems.is_empty():
		print("LIGHTING_OVERHAUL_OK day, night, shadows")
	quit(0 if problems.is_empty() else 1)

func _wait() -> void:
	for _index in 3:
		await process_frame
