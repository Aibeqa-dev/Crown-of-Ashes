extends SceneTree
## The game shader must come back when the experimental ground goes, and the copy must follow the original.
## godot --path . -s GraphicsOverhaul/DemoScenes/ground_overhaul_smoke.gd   (needs a window and Forward+)

const World = preload("res://scripts/world_system.gd")
const GroundOverhaul = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const ORIGINAL := "res://art/terrain_fog.gdshader"
## The original from which overhaul_ground.gdshader was copied. Carry its changes over before updating this.
const ORIGINAL_MD5 := "fa8e4a1cc4af61fd36957e91a0c5c89d"
const DAY := Calendar.DAY_SECONDS

var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(FileAccess.get_file_as_string(ORIGINAL).replace("\r", "").md5_text() == ORIGINAL_MD5,
		"art/terrain_fog.gdshader has changed, bring the change into overhaul_ground.gdshader")
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	var material: ShaderMaterial = view._terrain._ground_material
	var own := material.shader
	var ground := GroundOverhaul.attach(view)
	if ground == null:
		printerr("GROUND_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	view._calendar = DAY * 2.0 + 170.0
	await _wait()
	_check(material.shader == GroundOverhaul.GROUND_SHADER, "the ground keeps the shader of the game")
	_check(is_equal_approx(material.get_shader_parameter("soaked"), 1.0), "a long rain does not soak the ground")
	for uniform: Dictionary in own.get_shader_uniform_list():
		_check(GroundOverhaul.GROUND_SHADER.get_shader_uniform_list().any(func(other: Dictionary) -> bool:
			return other.name == uniform.name and other.type == uniform.type), "the copy lacks %s" % uniform.name)
	ground.enabled = false
	_check(material.shader == own, "switched off, the new shader stays")
	ground.enabled = true
	ground.queue_free()
	await _wait()
	_check(material.shader == own, "removed, the new shader stays")
	_check(GroundOverhaul.soaked(DAY * 2.0 + 20.0, 1848) == 0.0, "the ground is wet before the rain")
	_check(GroundOverhaul.soaked(DAY * 2.0 + 290.0, 1848) > 0.0, "the puddles go with the last drop")
	_check(GroundOverhaul.soaked(DAY * 2.0 + 400.0, 1848) == 0.0, "the puddles never dry")
	_check(GroundOverhaul.soaked(DAY * 7.0 + 150.0, 1848) == 0.0, "puddles stand in winter")
	view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("GROUND_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("GROUND_OVERHAUL_OK swapped, soaked, dried, switched off, removed, in step with the original")
	quit(0 if _problems.is_empty() else 1)

func _wait() -> void:
	for _index in 4:
		await process_frame

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_problems.append(problem)
