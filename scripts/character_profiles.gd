extends RefCounted

const Saves = preload("res://scripts/save_system.gd")
const Appearance = preload("res://art/character_sprites.gd")
const WorldSummary = preload("res://scripts/world_summary.gd")
const PROFILES_DIR := "user://character_profiles/"
const HOSTED_DIR := PROFILES_DIR + "worlds/"
const GUEST_DIR := PROFILES_DIR + "guests/"
const DELETED_DIR := "user://deleted_worlds/"

func remember_draft(mode: String, appearance: Dictionary) -> bool:
	var character := profile(appearance)
	if character.is_empty() or mode not in ["solo", "network"]:
		return false
	return write_profile(PROFILES_DIR + "draft-" + mode + ".json", character)

func draft(mode: String) -> Dictionary:
	return profile(read_profile(PROFILES_DIR + "draft-" + mode + ".json")) if mode in ["solo", "network"] else {}

func preferred_character(mode: String) -> Dictionary:
	var saved := draft(mode)
	if saved.is_empty():
		saved = draft("network" if mode == "solo" else "solo")
	return saved

func make_world(mode: String, title: String, character: Dictionary) -> Dictionary:
	return {
		"id": new_id(), "mode": mode, "title": title, "character": character.duplicate(true),
		"token": new_token(), "seed": randi_range(1, 2147483646),
	}

func remember_world(record: Dictionary) -> bool:
	if not valid_record(record):
		return false
	return write_profile(HOSTED_DIR + record.id + ".json", record)

func guest_for(world_id: String, title: String, character: Dictionary) -> Dictionary:
	if not valid_id(world_id):
		return {}
	var details := saved_guest(world_id)
	if not details.is_empty():
		return details
	var chosen := profile(character)
	if chosen.is_empty():
		return {}
	var path := GUEST_DIR + world_id + ".json"
	var token := new_token()
	var record := {"title": title, "character": chosen, "token": token}
	return login_details(chosen, token) if write_profile(path, record) else {}

func saved_guest(world_id: String) -> Dictionary:
	if not valid_id(world_id):
		return {}
	var path := GUEST_DIR + world_id + ".json"
	var saved := read_profile(path)
	if saved.get("character") is Dictionary and valid_token(saved.get("token", "")):
		var original := profile(saved.character)
		if not original.is_empty():
			return login_details(original, saved.token)
	return {}

func delete_world(id: String) -> Error:
	var record := saved_world(id)
	if record.is_empty():
		return ERR_FILE_NOT_FOUND
	var destination := ProjectSettings.globalize_path(DELETED_DIR + id + "-" + new_id())
	var result := DirAccess.make_dir_recursive_absolute(destination)
	if result != OK:
		return result
	var moved := {}
	var paths := {world_path(record): "world.json"}
	if not record.has("legacy_port"):
		paths[HOSTED_DIR + id + ".json"] = "profile.json"
	for path: String in paths:
		for suffix: String in ["", ".bak", ".tmp"]:
			var source := ProjectSettings.globalize_path(path + suffix)
			if not FileAccess.file_exists(source):
				continue
			var target := destination.path_join(str(paths[path]) + suffix)
			result = DirAccess.rename_absolute(source, target)
			if result != OK:
				for restore: String in moved.keys():
					var restored := DirAccess.rename_absolute(moved[restore], restore)
					if restored != OK:
						push_warning("Could not restore a world file from " + destination)
				return result
			moved[source] = target
	return OK

func saved_world(id: String) -> Dictionary:
	if valid_id(id):
		var record := read_profile(HOSTED_DIR + id + ".json")
		if valid_record(record) and str(record.id) == id and world_exists(record):
			return record
	if id.begins_with("legacy-"):
		for record in legacy_worlds():
			if record.id == id:
				return record
	return {}

## The last played world comes first.
func list_worlds(mode: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var ids := {}
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(HOSTED_DIR)):
		for filename in DirAccess.get_files_at(HOSTED_DIR):
			if filename.ends_with(".json") or filename.ends_with(".json.bak"):
				ids[filename.trim_suffix(".bak").trim_suffix(".json")] = true
	for id in ids:
		if not valid_id(id):
			continue
		var record := saved_world(id)
		if not record.is_empty() and (mode == "continue" or record.mode == mode):
			rows.append(world_row(record))
	if mode in ["solo", "continue"]:
		for record in legacy_worlds():
			rows.append(world_row(record))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.saved_at > b.saved_at if a.saved_at != b.saved_at else str(a.title).naturalnocasecmp_to(str(b.title)) < 0)
	return rows

func legacy_worlds() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var local_keys := {}
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://profiles")):
		return records
	for filename in DirAccess.get_files_at("user://profiles"):
		if not filename.ends_with(".key"):
			continue
		var token := FileAccess.get_file_as_string("user://profiles/" + filename).strip_edges()
		if valid_token(token):
			local_keys[token.sha256_text()] = token
	if local_keys.is_empty():
		return records
	for filename in DirAccess.get_files_at("user://"):
		if not filename.begins_with("local-") or not filename.ends_with(".json"):
			continue
		var port_label := filename.trim_prefix("local-").trim_suffix(".json")
		if not port_label.is_valid_int() or int(port_label) < 1 or int(port_label) > 65535:
			continue
		var loaded := Saves.load_world("user://" + filename)
		var world: Dictionary = loaded.get("data", {})
		for actor in world.get("players", {}).values():
			var credential: String = actor.get("credential", "")
			if not local_keys.has(credential):
				continue
			var appearance: Dictionary = actor.get("appearance", {}).duplicate()
			appearance.name = actor.get("name", "")
			var character := profile(appearance)
			if not character.is_empty():
				records.append({"id": "legacy-%s-%s" % [port_label, credential.substr(0, 12)],
					"title": "Local %s" % port_label, "mode": "solo", "character": character,
					"token": local_keys[credential], "seed": int(world.seed), "legacy_port": int(port_label)})
	return records

func world_row(record: Dictionary) -> Dictionary:
	var row := {"id": record.id, "title": record.title, "name": record.character.name,
		"mode": record.mode, "bind_ip": str(record.get("bind_ip", "")),
		"path": world_path(record), "saved_at": WorldSummary.saved_at(world_path(record))}
	if record.has("port"):
		row.port = int(record.port)
	return row

func read_profile(path: String) -> Dictionary:
	var saved := read_profile_file(path)
	return read_profile_file(path + ".bak") if saved.is_empty() else saved

func read_profile_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if saved is Dictionary and int(saved.get("version", 0)) == 1 and saved.get("profile") is Dictionary:
		return saved.profile
	return {}

func write_profile(path: String, info: Dictionary) -> bool:
	var recovered := FileAccess.file_exists(path + ".bak") and read_profile_file(path).is_empty()
	return Saves.write_world(path, {"version": 1, "profile": info}, recovered) == OK

static func world_path(record: Dictionary) -> String:
	var legacy_port := int(record.get("legacy_port", 0))
	if legacy_port >= 1 and legacy_port <= 65535:
		return "user://local-%d.json" % legacy_port
	return "user://worlds/%s.json" % str(record.id)

static func world_exists(record: Dictionary) -> bool:
	var path := world_path(record)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")

static func valid_record(record: Dictionary) -> bool:
	return valid_id(record.get("id", "")) and record.get("mode", "") in ["solo", "network"] \
		and record.get("title") is String and (record.get("seed") is int or record.get("seed") is float) \
		and valid_token(record.get("token", "")) \
		and record.get("character") is Dictionary and not profile(record.character).is_empty()

static func valid_id(value: Variant) -> bool:
	return is_hex(value, 32)

static func valid_token(value: Variant) -> bool:
	return is_hex(value, 48)

static func is_hex(value: Variant, size: int) -> bool:
	if not value is String or value.length() != size:
		return false
	for symbol in value:
		if not symbol in "0123456789abcdef":
			return false
	return true

static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func new_token() -> String:
	return Crypto.new().generate_random_bytes(24).hex_encode()

static func login_details(character: Dictionary, token: String) -> Dictionary:
	return {"name": character.name, "token": token, "appearance": Appearance.normalized(character)}

static func profile(value: Dictionary) -> Dictionary:
	var name := clean_name(value.get("name", ""))
	if name.is_empty():
		return {}
	var result := Appearance.normalized(value)
	result.name = name
	return result

static func clean_name(value: Variant) -> String:
	if not value is String:
		return ""
	var first := 0
	var end: int = value.length()
	while first < end and is_name_space(value.unicode_at(first)):
		first += 1
	while end > first and is_name_space(value.unicode_at(end - 1)):
		end -= 1
	if end - first > 28:
		return ""
	for i in range(first, end):
		var code: int = value.unicode_at(i)
		if code < 32 or code == 127 or code in [0x2028, 0x2029]:
			return ""
	return value.substr(first, end - first)

static func is_name_space(code: int) -> bool:
	return code <= 32 or code in [0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] \
		or (code >= 0x2000 and code <= 0x200a)
