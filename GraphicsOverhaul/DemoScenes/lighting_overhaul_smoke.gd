extends SceneTree
## Switching the experimental light off must give the game its own values back.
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
	for moment: float in [NOON, NIGHT]:
		_view._calendar = moment
		await _wait()
		var before := _values()
		var lighting := LightingOverhaul.attach(_view)
		if lighting == null:
			printerr("LIGHTING_OVERHAUL_FAILED needs Forward+")
			quit(1)
			return
		await _wait()
		if _values() == before:
			problems.append("the new light changes nothing")
		lighting.enabled = false
		await _wait()
		_compare(before, "switched off", problems)
		lighting.enabled = true
		await _wait()
		lighting.queue_free()
		await _wait()
		_compare(before, "removed", problems)
	_view.queue_free()
	await process_frame
	for problem in problems:
		printerr("LIGHTING_OVERHAUL_FAILED ", problem)
	if problems.is_empty():
		print("LIGHTING_OVERHAUL_OK day, night, switched off, removed")
	quit(0 if problems.is_empty() else 1)

func _wait() -> void:
	for _index in 3:
		await process_frame

func _compare(before: Dictionary, state: String, problems: PackedStringArray) -> void:
	var now := _values()
	for key: String in before:
		if now[key] != before[key]:
			problems.append("%s: %s is %s instead of %s" % [state, key, now[key], before[key]])

func _values() -> Dictionary:
	var result := {}
	for source: Object in [_view._environment, _view.get_node("Sun"), _view.camera]:
		for property: Dictionary in source.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.type != TYPE_NIL:
				result["%s.%s" % [source.get_class(), property.name]] = source.get(property.name)
	return result
