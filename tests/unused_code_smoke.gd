extends SceneTree
## No script of the game keeps a variable, a constant, a parameter or a signal that nothing reads.
## Godot only tells about them inside the editor, so here its warnings count as errors.

const FOLDERS := ["res://scripts", "res://art", "res://data", "res://GraphicsOverhaul"]
const WARNINGS := ["unused_variable", "unused_local_constant", "unused_private_class_variable", "unused_parameter", "unused_signal",
	"unreachable_code", "unreachable_pattern", "standalone_expression"]
const ERROR := 2

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for warning: String in WARNINGS:
		ProjectSettings.set_setting("debug/gdscript/warnings/" + warning, ERROR)
	# Godot takes the new settings over at the next frame.
	await process_frame
	var paths: Array[String] = []
	for folder: String in FOLDERS:
		_collect(folder, paths)
	var bad := paths.filter(func(path: String) -> bool: return not _compiles(path))
	if bad.is_empty() and paths.size() > 150:
		print("UNUSED_CODE_OK %d scripts" % paths.size())
	else:
		printerr("UNUSED_CODE_FAILED %d of %d scripts: %s" % [bad.size(), paths.size(), ", ".join(bad)])
	quit(0 if bad.is_empty() and paths.size() > 150 else 1)

func _compiles(path: String) -> bool:
	var script: GDScript = load(path)
	return script != null and script.can_instantiate()

func _collect(folder: String, paths: Array[String]) -> void:
	for name in DirAccess.get_directories_at(folder):
		_collect(folder.path_join(name), paths)
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"):
			paths.append(folder.path_join(name))
