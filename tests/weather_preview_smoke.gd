extends SceneTree

const Preview = preload("res://Wildlands.tscn")
const SKIES := ["clear", "rain", "storm", "snow"]

var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var preview := Preview.instantiate()
	root.add_child(preview)
	preview.view.set_display_preferences("high", false, "E")
	for shader: Shader in [preload("res://art/terrain_fog.gdshader"), preload("res://art/ash/canopy.gdshader")]:
		_check(not shader.get_shader_uniform_list().is_empty(), "Shader uniforms are missing: " + shader.resource_path)
	for mode in SKIES.size():
		preview.select(mode)
		await process_frame
		await process_frame
		_check(preview.view.weather.kind == SKIES[mode], "Wrong weather mode: " + SKIES[mode])
	for i in preview.PLACES.size():
		preview.select(6)
		var entity: Dictionary = preview.view._entities.get("sites:preview", {})
		var instance: Node3D = entity.get("visual")
		_check(instance != null and instance.scene_file_path.ends_with(preview.PLACES[preview.site] + ".glb"),
			"Preview is missing location: " + preview.PLACES[preview.site])
	var effects: Node3D = preview.view._effects
	for key in [4, 5]:
		preview.select(key)
		await create_timer(0.37).timeout
		_check(effects.get_child_count() == 1, "Expected one burst for preview action %d" % key)
		if effects.get_child_count() == 1:
			var bit: MeshInstance3D = effects.get_child(0)._bits[1]
			_check(bit.material_override.emission_enabled == (key == 4), "Wrong type of impact for preview action %d" % key)
		await create_timer(0.54).timeout
		_check(effects.get_child_count() == 0, "Expired particles stayed in the world")
	preview.select(2)
	preview.select(4)
	await create_timer(0.37).timeout
	preview.view.set_display_preferences("low", true, "E")
	await process_frame
	await process_frame
	_check(preview.view.weather.kind == "storm" and preview.view.weather.wet > 0.0,
		"Reduced motion changed the storm or its wet ground")
	_check(effects.get_child_count() == 0, "Reduced motion left active particles in the world")
	_check(not preview.view.weather.rain.emitting and is_zero_approx(preview.view.weather.flash),
		"Reduced motion left rain particles or a flash enabled")
	await create_timer(0.42).timeout
	preview.select(5)
	await create_timer(0.37).timeout
	_check(effects.get_child_count() == 0, "Reduced motion emitted new particles")
	await create_timer(0.42).timeout
	preview.queue_free()
	await process_frame
	if _passed:
		print("WEATHER_PREVIEW_OK four skies, three landmarks, both impacts and reduced motion")
	quit(0 if _passed else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_passed = false
		printerr(message)
