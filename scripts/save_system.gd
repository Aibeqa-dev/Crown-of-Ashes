extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const CALENDAR_VERSION := 7
const STACK_VERSION := 8
const RAID_VERSION := 9
const VERSION := 10
const RESIDENT_VERSION := 6
const CHARACTER_VERSION := 5
const CONSTRUCTION_VERSION := 4
const RESOURCE_VERSION := 3
const SLOT_VERSION := 2
const LEGACY_VERSION := 1

static func load_world(path: String) -> Dictionary:
	var exists := false
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		exists = true
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if parsed is Dictionary:
			var version := int(parsed.get("version", -1))
			if version not in [LEGACY_VERSION, SLOT_VERSION, RESOURCE_VERSION, CONSTRUCTION_VERSION, CHARACTER_VERSION,
					RESIDENT_VERSION, CALENDAR_VERSION, STACK_VERSION, RAID_VERSION, VERSION]:
				return {"error": "Unsupported save version at " + candidate}
			var valid := true
			for key in ["players", "settlements", "buildings", "npcs", "deposits"]:
				if not parsed.get(key) is Dictionary:
					valid = false
			if valid and version >= SLOT_VERSION:
				valid = parsed.get("drops") is Dictionary and parsed.get("excavations") is Dictionary
				for player in parsed.players.values():
					if not player is Dictionary or not Pack.valid(player.get("bag")):
						valid = false
						break
					var equipped: Variant = player.get("equipped")
					if not (equipped is int or equipped is float) or int(equipped) != equipped or equipped < 0 or equipped >= Pack.HOTBAR_COUNT:
						valid = false
						break
			if valid and version >= RESOURCE_VERSION:
				valid = int(parsed.get("layout", 0)) in [1, 2, 3, 4]
			if valid and parsed.has("seed") and parsed.has("next_id"):
				if candidate.ends_with(".bak"):
					push_warning("Recovered world from " + candidate)
				return {"data": parsed, "recovered": candidate.ends_with(".bak")}
	return {"error": "No readable save at " + path} if exists else {}

static func write_world(path: String, data: Dictionary, preserve_backup := false) -> Error:
	var target := ProjectSettings.globalize_path(path)
	var directory_error := DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if directory_error != OK:
		return directory_error
	var temp := FileAccess.open(target + ".tmp", FileAccess.WRITE)
	if temp == null:
		return FileAccess.get_open_error()
	temp.store_string(JSON.stringify(data))
	temp.flush()
	var error := temp.get_error()
	temp.close()
	if error != OK:
		return error
	if FileAccess.file_exists(target):
		if preserve_backup:
			error = DirAccess.remove_absolute(target)
		else:
			if FileAccess.file_exists(target + ".bak"):
				error = DirAccess.remove_absolute(target + ".bak")
				if error != OK:
					return error
			error = DirAccess.rename_absolute(target, target + ".bak")
		if error != OK:
			return error
	return DirAccess.rename_absolute(target + ".tmp", target)
