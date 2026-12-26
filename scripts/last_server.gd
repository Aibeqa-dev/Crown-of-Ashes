extends RefCounted

# The server a guest was playing on. It is forgotten when the guest leaves on
# purpose, so a record means that the game was cut off or crashed.
const Porthole = preload("res://scripts/porthole_tunnel.gd")
const SteamLink = preload("res://scripts/steam_link.gd")
const PATH := "user://last_server.json"
const MAX_AGE_SECONDS := 24 * 60 * 60

static func remember(target: Dictionary) -> void:
	var record := target.duplicate()
	record.at = Time.get_unix_time_from_system()
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(record))
		file.close()

static func forget() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

static func recall() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var record: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not record is Dictionary or not record.get("at") is float \
			or absf(Time.get_unix_time_from_system() - record.at) > MAX_AGE_SECONDS:
		return {}
	var invite: Variant = record.get("invite")
	if invite is String and Porthole.valid_invite(invite):
		return {"invite": invite}
	var lobby: Variant = record.get("steam")
	if lobby is String and SteamLink.valid_lobby(lobby):
		return {"steam": lobby}
	var address: Variant = record.get("address")
	var port: Variant = record.get("port")
	if address is String and not address.is_empty() and port is float and port >= 1.0 and port <= 65535.0:
		return {"address": address, "port": int(port)}
	return {}
