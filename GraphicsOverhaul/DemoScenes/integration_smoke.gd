extends SceneTree
## Opens a world through the real client, as a player whose old settings still turn the graphics off, at every quality.
## Use an empty user folder (XDG_DATA_HOME), because the test saves settings. Fill it with tests/winter_worlds.gd, then:
## godot --path . -s GraphicsOverhaul/DemoScenes/integration_smoke.gd -- [--out=/folder]   (needs a window and Forward+)

const Network = preload("res://scripts/network_system.gd")
const Settings = preload("res://scripts/settings_system.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const DAY := preload("res://scripts/game_calendar.gd").DAY_SECONDS
const PATIENCE := 1200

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
	# Older versions could switch these graphics off and wrote it down.
	var config := ConfigFile.new()
	config.load(Settings.CONFIG_PATH)
	config.set_value(Settings.SECTION, "new_graphics", false)
	config.save(Settings.CONFIG_PATH)
	_client.settings.load_settings()
	_check(not _client.settings.values.has("new_graphics"), "the old switch is still read")
	if not await _enter():
		printerr("INTEGRATION_FAILED no world opened")
		quit(1)
		return
	var view: Node3D = _client.view
	# The third day at the height of the rain, when the ground differs most.
	session.simulation.clock += DAY * 2.0 + 170.0 - session.simulation.calendar_time()
	await create_timer(1.5).timeout
	for quality: String in ["high", "medium", "low"]:
		_client.settings.apply({"effects": quality}, false)
		await _wait()
		_check(_parts(view).size() == Overhaul.PARTS.size(), "not every part is there at %s" % quality)
		await _shot(quality)
	_client._open_settings()
	_client.settings_view._switch_tab("graphics")
	await _shot("settings")
	_client.settings_view.dismiss()
	_client.show_menu()
	await _wait()
	for problem in _problems:
		printerr("INTEGRATION_FAILED ", problem)
	if _problems.is_empty():
		print("INTEGRATION_OK old settings ignored, every quality, left the world")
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
