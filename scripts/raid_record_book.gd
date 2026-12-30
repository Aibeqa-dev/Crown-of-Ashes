extends RefCounted
## Keeps a local record for each world. Rejoining a world can only update its counters.

const PATH := "user://td_records.cfg"
const FIELDS := ["wave", "days", "kills", "bosses", "best_kills", "best_bosses"]

var _book := ConfigFile.new()

func load_records() -> void:
	_book.load(PATH)

func has_records() -> bool:
	return not _book.get_sections().is_empty()

func observe(report: Dictionary) -> void:
	var world := str(report.get("world", ""))
	if world.is_empty() or world.length() > 64:
		return
	var section := "world_" + world.validate_filename()
	var record: Dictionary = report.get("records", {})
	var changed := false
	for key: String in FIELDS:
		var previous := int(_book.get_value(section, key, 0))
		var current := maxi(previous, int(record.get(key, 0)))
		if current != previous:
			_book.set_value(section, key, current)
			changed = true
	if changed:
		_book.save(PATH)

func totals() -> Dictionary:
	var result := {}
	for key: String in FIELDS:
		result[key] = 0
	for section: String in _book.get_sections():
		for key: String in FIELDS:
			var value := int(_book.get_value(section, key, 0))
			result[key] = int(result[key]) + value if key in ["kills", "bosses"] else maxi(int(result[key]), value)
	return result
