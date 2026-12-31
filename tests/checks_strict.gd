extends "res://tests/checks.gd"
## Ends at the first mistake, for a check whose every step needs the one before.

func _check(okay: bool, what: String) -> bool:
	if not super(okay, what):
		quit(1)
	return okay
