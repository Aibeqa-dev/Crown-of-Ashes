extends SceneTree
## What every check of the game starts from. `_run` of the check looks at things with `_check` and quits with 0 only if all of them held.

var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	quit()

func _check(okay: bool, what: String) -> bool:
	if not okay:
		printerr(_title(), "_FAILED ", what)
		_passed = false
	return okay

## The last line of a check that went to the end, whatever it found.
func _finish() -> void:
	print(_title(), "_OK" if _passed else "_FAILED")
	quit(0 if _passed else 1)

func _title() -> String:
	return get_script().resource_path.get_file().get_basename().to_upper()
