extends Node

signal servers_changed(servers: Array)

const PORT := 47529
const MAGIC := "CrownOfAshes-LAN-1"
const INTERVAL := 1.0
const EXPIRE_MSEC := 5000
const MAX_PACKET_BYTES := 512
const MAX_SERVERS := 64

var _listener: PacketPeerUDP
var _sender: PacketPeerUDP
var _loopback_sender: PacketPeerUDP
var _published := {}
var _fixed_address := false
var _elapsed := 0.0
var _seen := {}
var _last_rows: Array = []

func _ready() -> void:
	set_process(false)

func browse() -> void:
	if _listener == null:
		var socket := PacketPeerUDP.new()
		if socket.bind(PORT, "0.0.0.0") == OK:
			_listener = socket
	servers_changed.emit(rows())
	_update_processing()

func stop_browsing() -> void:
	if _listener != null:
		_listener.close()
		_listener = null
	_seen.clear()
	_last_rows.clear()
	_update_processing()

func advertise(server: Dictionary, bind_ip: String) -> void:
	stop_advertising()
	_published = server.duplicate()
	_fixed_address = not bind_ip.is_empty()
	_sender = PacketPeerUDP.new()
	_sender.set_broadcast_enabled(true)
	if _fixed_address and not bind_ip.begins_with("127."):
		if _sender.bind(0, bind_ip) != OK:
			# A socket bound to this interface cannot advertise a different address.
			_sender = null
	_loopback_sender = PacketPeerUDP.new()
	_send_beacon()
	_update_processing()

func stop_advertising() -> void:
	if _sender != null:
		_sender.close()
		_sender = null
	if _loopback_sender != null:
		_loopback_sender.close()
		_loopback_sender = null
	_published.clear()
	_elapsed = 0.0
	_update_processing()

func _exit_tree() -> void:
	stop_browsing()
	stop_advertising()

func _process(delta: float) -> void:
	if not _published.is_empty():
		_elapsed += delta
		if _elapsed >= INTERVAL:
			_elapsed = 0.0
			_send_beacon()
	if _listener == null:
		return
	var now := Time.get_ticks_msec()
	for index in mini(_listener.get_available_packet_count(), MAX_SERVERS):
		var payload := _listener.get_packet()
		var sender_ip := _listener.get_packet_ip()
		_receive(payload, sender_ip, now)
	for endpoint in _seen.keys():
		if int(_seen[endpoint].expires) <= now:
			_seen.erase(endpoint)
	var visible := rows()
	if visible != _last_rows:
		_last_rows = visible
		servers_changed.emit(visible.duplicate(true))

func _send_beacon() -> void:
	var packet := _published.duplicate()
	packet.magic = MAGIC
	packet.fixed = _fixed_address
	var payload := JSON.stringify(packet).to_utf8_buffer()
	# Also send one hop to loopback so a second local game can find this host.
	if _loopback_sender != null and _loopback_sender.set_dest_address("127.0.0.1", PORT) == OK:
		_loopback_sender.put_packet(payload)
	if _sender != null and not str(_published.address).begins_with("127."):
		if _sender.set_dest_address("255.255.255.255", PORT) == OK:
			_sender.put_packet(payload)

func _receive(payload: PackedByteArray, sender_ip: String, now: int) -> void:
	if payload.is_empty() or payload.size() > MAX_PACKET_BYTES or not is_ipv4(sender_ip):
		return
	var packet: Variant = JSON.parse_string(payload.get_string_from_utf8())
	if not packet is Dictionary or packet.get("magic") != MAGIC:
		return
	var name: Variant = packet.get("name")
	var world_id: Variant = packet.get("world_id")
	var packed_port: Variant = packet.get("port")
	var address: Variant = packet.get("address")
	if not name is String or not valid_title(name) or not world_id is String or not valid_world_id(world_id):
		return
	if not (packed_port is int or packed_port is float):
		return
	var port := int(packed_port)
	if packed_port != port or port < 1 or port > 65535 or port == PORT:
		return
	if not address is String or not is_ipv4(address):
		return
	if not sender_ip.begins_with("127."):
		if packet.get("fixed", false) == true and sender_ip != address:
			return
		address = sender_ip
	var key := "%s:%d" % [address, port]
	if _seen.size() >= MAX_SERVERS and not _seen.has(key):
		return
	_seen[key] = {"row": {"name": name, "address": address, "port": port, "world_id": world_id},
		"expires": now + EXPIRE_MSEC}

func rows() -> Array:
	var found := []
	for entry in _seen.values():
		found.append(entry.row.duplicate())
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order := str(a.name).naturalnocasecmp_to(str(b.name))
		if order != 0:
			return order < 0
		if a.address != b.address:
			return str(a.address) < str(b.address)
		return int(a.port) < int(b.port))
	return found

func _update_processing() -> void:
	set_process(_listener != null or not _published.is_empty())

static func valid_title(value: String) -> bool:
	if value.strip_edges().is_empty() or value.length() > 48:
		return false
	for character in value:
		var codepoint := character.unicode_at(0)
		if codepoint < 32 or (codepoint >= 127 and codepoint < 160):
			return false
	return true

static func valid_world_id(value: String) -> bool:
	if value.length() != 32:
		return false
	for character in value:
		if not character in "0123456789abcdef":
			return false
	return true

static func is_ipv4(address: String) -> bool:
	if not address.is_valid_ip_address() or address.contains(":") or address == "0.0.0.0":
		return false
	var first := address.get_slice(".", 0).to_int()
	return first > 0 and first < 224

static func local_ipv4_addresses() -> PackedStringArray:
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		if is_ipv4(address) and not addresses.has(address):
			addresses.append(address)
	if not addresses.has("127.0.0.1"):
		addresses.append("127.0.0.1")
	addresses.sort()
	return addresses

static func preferred_address() -> String:
	var addresses := local_ipv4_addresses()
	for prefix in ["192.168.", "10.", "172."]:
		for address in addresses:
			if address.begins_with(prefix):
				return address
	for address in addresses:
		if not address.begins_with("127."):
			return address
	return "127.0.0.1"
