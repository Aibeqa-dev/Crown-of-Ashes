extends "res://tests/checks.gd"
## Tells about everything it looked at, also when it held.

func _check(okay: bool, what: String) -> bool:
	if okay:
		print("  ok   ", what)
	return super(okay, what)
