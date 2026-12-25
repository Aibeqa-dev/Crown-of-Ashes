extends Node

signal ready_to_host(invitation: String)
signal ready_to_join(port: int)
signal failed(reason: String)

const INVITE_PREFIX := "porthole:"
const LOCAL_ADDRESS := "127.0.0.1"
const EXECUTABLE_NAME := "porthole.exe"
const START_TIMEOUT_MS := 25000
const READ_CHUNK := 8192
const MAX_PENDING_BYTES := 16384
# Porthole reports each connection every few seconds. A connection without news is gone.
const LINK_REPORT_MS := 15000

## Whether anyone in this tunnel is reached through a Steam relay instead of directly.
var relayed: bool:
	get:
		var now := Time.get_ticks_msec()
		return _relayed.values().any(func(seen_at: int) -> bool: return now - seen_at < LINK_REPORT_MS)

var _relayed := {}
var _pid := -1
var _stdout: FileAccess
var _stderr: FileAccess
var _pending := PackedByteArray()
var _hosting := false
var _ready_reported := false
var _game_port := 0
var _deadline := 0

func _ready() -> void:
	set_process(_pid > 0)

func _exit_tree() -> void:
	stop()

func available() -> bool:
	return not _find_executable().is_empty()

static func supported() -> bool:
	return OS.get_name() == "Windows" and Engine.get_architecture_name() == "x86_64"

static func valid_invite(invitation: String) -> bool:
	var parts := invitation.strip_edges().split(":")
	return parts.size() == 2 and _valid_code(parts[0]) and _numeric_port(parts[1])

func start_host(bind_ip: String, port: int) -> void:
	stop()
	var address := bind_ip.strip_edges()
	if address in ["", "*", "0.0.0.0"]:
		address = LOCAL_ADDRESS
	if not _valid_port(port) or not address.is_valid_ip_address() or address.contains(":") \
			or (address != LOCAL_ADDRESS and not IP.get_local_addresses().has(address)):
		failed.emit("porthole_start_failed")
		return
	_spawn(["expose", "udp/%s:%d" % [address, port]], true, port)

func start_join(invitation: String) -> void:
	stop()
	if not valid_invite(invitation):
		failed.emit("porthole_invalid_invite")
		return
	var parts := invitation.strip_edges().split(":")
	var port := parts[1].to_int()
	_spawn(["connect", parts[0].to_upper(), "--auto-approve-ports", "udp/%d" % port,
		"--remap", "%d:0" % port], false, port)

func stop() -> void:
	set_process(false)
	if _pid > 0:
		OS.kill(_pid)
	_pid = -1
	_stdout = null
	_stderr = null
	_pending.clear()
	_relayed.clear()
	_ready_reported = false
	_game_port = 0
	_deadline = 0

func _spawn(command: PackedStringArray, hosting: bool, port: int) -> void:
	var executable := _find_executable()
	if executable.is_empty():
		failed.emit("porthole_unavailable")
		return
	var arguments := PackedStringArray(["--anonymous", "--json", "--config",
		ProjectSettings.globalize_path("user://porthole-config.toml")])
	arguments.append_array(command)
	var process := OS.execute_with_pipe(executable, arguments, false)
	if process.is_empty():
		failed.emit("porthole_start_failed")
		return
	_pid = int(process.pid)
	_stdout = process.stdio
	_stderr = process.stderr
	_hosting = hosting
	_game_port = port
	_deadline = Time.get_ticks_msec() + START_TIMEOUT_MS
	set_process(true)

func _process(_delta: float) -> void:
	var pid := _pid
	if not OS.is_process_running(pid):
		_fail_active("porthole_closed" if _ready_reported else "porthole_start_failed")
		return
	# A blocked stderr pipe would also prevent Porthole from sending its next event.
	_stderr.get_buffer(READ_CHUNK)
	_collect_events(_stdout.get_buffer(READ_CHUNK), pid)
	if _pid == pid and not _ready_reported and Time.get_ticks_msec() >= _deadline:
		_fail_active("porthole_timeout")

func _collect_events(chunk: PackedByteArray, pid: int) -> void:
	if chunk.is_empty():
		return
	_pending.append_array(chunk)
	var start := 0
	var newline := _pending.find(10)
	while newline >= 0:
		var line := _pending.slice(start, newline).get_string_from_utf8().strip_edges()
		_handle_event(line)
		if _pid != pid:
			return
		start = newline + 1
		newline = _pending.find(10, start)
	_pending = _pending.slice(start)
	if _pending.size() > MAX_PENDING_BYTES:
		_fail_active("porthole_closed" if _ready_reported else "porthole_start_failed")

func _handle_event(line: String) -> void:
	if not line.begins_with("{"):
		return
	var json := JSON.new()
	if json.parse(line) != OK or not json.data is Dictionary:
		return
	var event: Dictionary = json.data
	var name: String = str(event.get("event", ""))
	if name == "error" or (not _hosting and name in ["denied", "password_required"]):
		_fail_active("porthole_closed" if _ready_reported else "porthole_start_failed")
		return
	if name == "link":
		var peer := str(event.get("steam_id", ""))
		if event.get("relayed") == true and event.get("connecting") != true:
			_relayed[peer] = Time.get_ticks_msec()
		else:
			_relayed.erase(peer)
	if _ready_reported:
		return
	if _hosting and name == "server_ready":
		var code := str(event.get("code", ""))
		if _valid_code(code):
			_ready_reported = true
			ready_to_host.emit("%s%s:%d" % [INVITE_PREFIX, code, _game_port])
	elif not _hosting and event.get("proto") == "udp" and event.get("port") == _game_port:
		if name == "port_bind_failed":
			_fail_active("porthole_start_failed")
		elif name == "port_ready":
			var endpoint := str(event.get("local", "")).split(":")
			if endpoint.size() != 2 or endpoint[0] != LOCAL_ADDRESS or not _numeric_port(endpoint[1]):
				_fail_active("porthole_start_failed")
				return
			_ready_reported = true
			ready_to_join.emit(endpoint[1].to_int())

func _fail_active(reason: String) -> void:
	stop()
	failed.emit(reason)

static func _valid_code(code: String) -> bool:
	if code.is_empty() or code.length() > 27:
		return false
	var parts := code.to_upper().split("-")
	if parts.size() > 2:
		return false
	for part in parts:
		if part.is_empty():
			return false
		for character in part:
			if not "0123456789ABCDEFGHIJKLMNOPQRSTVWXYZ".contains(character):
				return false
	return true

static func _valid_port(port: int) -> bool:
	return port >= 1 and port <= 65535

static func _numeric_port(value: String) -> bool:
	return value.length() <= 5 and value.is_valid_int() and _valid_port(value.to_int()) \
		and str(value.to_int()) == value

static func _find_executable() -> String:
	if not supported():
		return ""
	var override := OS.get_environment("CROWN_PORTHOLE_EXECUTABLE").strip_edges()
	if not override.is_empty():
		return override if _is_executable(override) else ""
	var candidates := PackedStringArray([
		OS.get_executable_path().get_base_dir().path_join("porthole").path_join(EXECUTABLE_NAME),
		ProjectSettings.globalize_path("res://porthole/porthole.exe"),
		ProjectSettings.globalize_path("user://porthole/porthole.exe"),
	])
	for candidate in candidates:
		if _is_executable(candidate):
			return candidate
	return ""

static func _is_executable(path: String) -> bool:
	return path.is_absolute_path() and path.get_extension().to_lower() == "exe" and FileAccess.file_exists(path)
