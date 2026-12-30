extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const CALENDAR_VERSION := 7
const STACK_VERSION := 8
const RAID_VERSION := 9
const TEAM_VERSION := 10
const COMBAT_VERSION := 11
const SMITH_VERSION := 12
const TEAM_SETTLEMENT_VERSION := 13
const QUICK_ACCESS_VERSION := 14
const DEATH_PACK_VERSION := 15
const TOWER_DEFENSE_VERSION := 16
const VERSION := TOWER_DEFENSE_VERSION
const RESIDENT_VERSION := 6
const CHARACTER_VERSION := 5
const CONSTRUCTION_VERSION := 4
const RESOURCE_VERSION := 3
const SLOT_VERSION := 2
const LEGACY_VERSION := 1

## One world on its way to the disk. It is packed at once and does not change with the game afterwards.
class Writing extends RefCounted:
	var packed: PackedByteArray
	var result := OK
	var job := -1

	func is_finished() -> bool:
		return job < 0 or WorkerThreadPool.is_task_completed(job)

	func finish() -> Error:
		if job >= 0:
			WorkerThreadPool.wait_for_task_completion(job)
			job = -1
		return result

## Like write_world, but on a worker thread.
static func write_soon(path: String, data: Dictionary, preserve_backup := false) -> Writing:
	var writing := Writing.new()
	# Packing takes a small part of the time that a deep copy or the text would take.
	writing.packed = var_to_bytes(data)
	writing.job = WorkerThreadPool.add_task(func() -> void:
		writing.result = write_world(path, bytes_to_var(writing.packed), preserve_backup), false, "Save the world")
	return writing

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
					RESIDENT_VERSION, CALENDAR_VERSION, STACK_VERSION, RAID_VERSION, TEAM_VERSION, COMBAT_VERSION,
					SMITH_VERSION, TEAM_SETTLEMENT_VERSION, QUICK_ACCESS_VERSION, DEATH_PACK_VERSION, VERSION]:
				return {"error": "Unsupported save version at " + candidate}
			var valid := true
			for key in ["players", "settlements", "buildings", "npcs", "deposits"]:
				if not parsed.get(key) is Dictionary:
					valid = false
			if valid:
				valid = valid_inventories(parsed, version)
			if valid and version >= RESOURCE_VERSION:
				valid = int(parsed.get("layout", 0)) in [1, 2, 3, 4, 5]
			if valid and parsed.has("seed") and parsed.has("next_id"):
				if candidate.ends_with(".bak"):
					push_warning("Recovered world from " + candidate)
				return {"data": parsed, "recovered": candidate.ends_with(".bak")}
	return {"error": "No readable save at " + path} if exists else {}

static func valid_inventories(data: Dictionary, version: int) -> bool:
	var slots := Pack.LEGACY_SLOT_COUNT if version < QUICK_ACCESS_VERSION else Pack.SLOT_COUNT
	if version >= SLOT_VERSION:
		if not data.get("drops") is Dictionary or not data.get("excavations") is Dictionary:
			return false
		for player: Variant in data.players.values():
			if not player is Dictionary or not Pack.valid(player.get("bag"), slots):
				return false
			var equipped: Variant = player.get("equipped")
			if not (equipped is int or equipped is float) or int(equipped) != equipped or equipped < 0 or equipped >= Pack.HOTBAR_COUNT:
				return false
	for resident: Variant in data.npcs.values():
		if not resident is Dictionary or (resident.has("bag") and not Pack.valid(resident.bag, slots)):
			return false
	if version >= DEATH_PACK_VERSION:
		if not data.get("death_packs") is Dictionary:
			return false
		for pack: Variant in data.death_packs.values():
			if not pack is Dictionary or not Pack.valid(pack.get("bag")) or not pack.get("clothing") is String:
				return false
			if not pack.clothing.is_empty() and pack.clothing not in Pack.GARMENTS:
				return false
			if not Gear.valid(pack.get("gear", {})):
				return false
			if not pack.get("owner", "") is String:
				return false
			for key: String in ["x", "y"]:
				var coordinate: Variant = pack.get(key)
				if not (coordinate is int or coordinate is float) or not is_finite(float(coordinate)):
					return false
	return true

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
