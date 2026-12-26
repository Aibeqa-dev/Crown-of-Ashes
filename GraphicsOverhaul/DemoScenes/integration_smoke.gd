extends SceneTree
## Opens a world through the real client and turns the "New graphics" setting on and off.
## Use an empty user folder (XDG_DATA_HOME), because the test saves settings. Fill it with tests/winter_worlds.gd, then:
## godot --path . -s GraphicsOverhaul/DemoScenes/integration_smoke.gd -- [--out=/folder]   (needs a window and Forward+)

const Network = preload("res://scripts/network_system.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const GroundOverhaul = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const DAY := preload("res://scripts/game_calendar.gd").DAY_SECONDS
const PATIENCE := 1200
const KEYS := ["sky", "ambient_light_source", "ambient_light_sky_contribution", "reflected_light_source",
	"ssao_radius", "ssao_intensity", "ssil_radius", "volumetric_fog_ambient_inject",
	"adjustment_color_correction", "fog_enabled", "fog_mode", "fog_density", "fog_depth_begin", "fog_depth_end"]

var _client: Node
var _out := ""
var _problems := PackedStringArray()

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()

func _run() -> void:
	var session := Network.new()
	session.name = "Session"
	root.add_child(session)
	_client = load("res://Client.tscn").instantiate()
	_client.bind(session, {})
	root.add_child(_client)
	_check(_client.settings.defaults().new_graphics, "the setting is off by default")
	_check(_client.settings._normalize({"new_graphics": "yes"}).new_graphics == true, "a broken value gets through")
	_client.settings.apply({"new_graphics": false}, false)
	if not await _enter():
		printerr("INTEGRATION_FAILED no world opened")
		quit(1)
		return
	var view: Node3D = _client.view
	# The third day at the height of the rain, when the ground differs most.
	session.simulation.clock += DAY * 2.0 + 170.0 - session.simulation.calendar_time()
	await create_timer(1.5).timeout
	_check(_parts(view).is_empty(), "switched off, the parts are still created")
	var own := _look(view)
	await _shot("off")
	for quality: String in ["high", "medium", "low"]:
		_client.settings.apply({"new_graphics": true, "effects": quality}, false)
		await _wait()
		_check(_parts(view).size() == Overhaul.PARTS.size(), "not every part is there at %s" % quality)
		_check(view._terrain._ground_material.shader == GroundOverhaul.GROUND_SHADER, "the old ground stays at %s" % quality)
		await _shot("on_" + quality)
	_client.settings.apply({"new_graphics": false, "effects": "high"}, false)
	await _wait()
	_check(_look(view) == own, "switched off, the look of the game does not come back")
	_check(not _client.settings.defaults().grim_look, "the grim look is on by default")
	for fresh: bool in [false, true]:
		_client.settings.apply({"new_graphics": fresh, "grim_look": false}, false)
		await _morning(session)
		var plain := _look(view)
		_client.settings.apply({"grim_look": true}, false)
		await _wait()
		_check(view.has_node(^"MoodOverhaul") and view.get_node(^"MoodOverhaul").enabled and _look(view) != plain, "the grim look does not come")
		await _shot("grim_%s" % ("new" if fresh else "old"))
		_client.settings.load_settings()
		_check(_client.settings.values.grim_look, "the grim look is not saved")
		_client.settings.apply({"grim_look": false}, false)
		await _morning(session)
		var after := _look(view)
		_check(plain.size() == after.size(), "the grim look changes the buildings")
		for index in mini(plain.size(), after.size()):
			_check(_close(plain[index], after[index]), "the grim look leaves something behind: %s, %s became %s" % [
				KEYS[index] if index < KEYS.size() else "value %d" % index, plain[index], after[index]])
	_client.settings.apply({"new_graphics": false}, false)
	_client.settings.load_settings()
	_check(not _client.settings.values.new_graphics, "the choice is not saved")
	_client.settings.apply({"new_graphics": true}, false)
	_client._open_settings()
	_client.settings_view._switch_tab("graphics")
	await _shot("settings")
	_client.settings_view.dismiss()
	_client.show_menu()
	await _wait()
	for problem in _problems:
		printerr("INTEGRATION_FAILED ", problem)
	if _problems.is_empty():
		print("INTEGRATION_OK default, off, on at every quality, off again, saved, left the world")
	quit(0 if _problems.is_empty() else 1)

func _enter() -> bool:
	var worlds: Array = _client.profiles.list_worlds("solo")
	if worlds.is_empty():
		return false
	worlds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.title) < str(b.title))
	_client._world_requested("solo", worlds[0].id, worlds[0].title)
	for _index in PATIENCE:
		await process_frame
		if is_instance_valid(_client.hud) and not _client.frame.is_empty():
			await _wait()
			return true
	return false

func _parts(view: Node3D) -> Array:
	return Overhaul.PARTS.keys().filter(func(part: String) -> bool: return view.has_node(NodePath(part)))

func _look(view: Node3D) -> Array:
	var values: Array = KEYS.map(func(key: String) -> Variant: return view._environment.get(key))
	values.append_array([view.camera.near, view._terrain._ground_material.shader, view._terrain._grass_material.shader])
	for entity: Dictionary in view._entities.values():
		if entity.group == "buildings":
			for mesh: MeshInstance3D in entity.visual.find_children("*", "MeshInstance3D", true, false):
				values.append(mesh.material_override)
				for surface in mesh.get_surface_override_material_count():
					values.append(mesh.get_surface_override_material(surface))
	return values

## The same clear hour for both looks: rain, clouds and the sun change the light by themselves.
func _morning(session: Node) -> void:
	session.simulation.clock += DAY * 4.0 + 60.0 - session.simulation.calendar_time()
	await _wait()

func _close(one: Variant, other: Variant) -> bool:
	return absf(one - other) < 0.02 * maxf(1.0, absf(one)) if one is float and other is float else one == other

func _wait() -> void:
	for _index in 8:
		await process_frame

func _shot(id: String) -> void:
	if _out.is_empty():
		return
	await _wait()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(id + ".png"))

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_problems.append(problem)
