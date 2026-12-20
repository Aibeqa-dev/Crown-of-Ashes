extends Node

signal welcomed(id: String, seed: int)
signal snapshot_received(frame: Dictionary)
signal feedback(message: String)
signal disconnected(reason: String)
signal servers_changed(servers: Array)

const Simulation = preload("res://scripts/simulation.gd")
const LanDiscovery = preload("res://scripts/lan_discovery.gd")
const WIRE_VERSION := 20
const DEFAULT_PORT := 24680
const CHANNEL_COUNT := 3
const RATE := 42.0
const BURST := 60.0
const SNAPSHOT_PAYLOAD := 1050
const SNAPSHOT_PARTS_LIMIT := 96
const SNAPSHOT_DECODE_LIMIT := 2 * 1024 * 1024

var simulation: RefCounted
var budgets := {}
var login_deadlines := {}
var server_mode := false
var local_player_id := ""
var world_layout := Simulation.World.CURRENT_LAYOUT
var world_id := ""
var hosted_server := {}
var _host_bind_ip := ""
var _pending_host_entry := false
var _discovery: Node
var verify_peer_identity: Callable
var profile_name := ""
var profile_token := ""
var profile_appearance := {}
var _profile_resolver: Callable
var _waiting_world := false
var login_sent := false
var snapshot_elapsed := 0.0
var last_frame_time := -1.0
var partial_time := -1.0
var partial_total := 0
var partial_parts := {}

func _ready() -> void:
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_disconnected)
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	_discovery = LanDiscovery.new()
	add_child(_discovery)
	_discovery.servers_changed.connect(func(servers: Array) -> void: servers_changed.emit(servers))

static func default_port() -> int:
	var port := int(ProjectSettings.get_setting("crown/network/default_port", DEFAULT_PORT))
	return port if port > 0 and port <= 65535 and port != LanDiscovery.PORT else DEFAULT_PORT

static func local_ipv4_addresses() -> PackedStringArray:
	return LanDiscovery.local_ipv4_addresses()

func start_discovery() -> void:
	_discovery.browse()

func stop_discovery() -> void:
	_discovery.stop_browsing()

func listen(port: int, seed: int, save_path: String, max_players: int) -> String:
	close()
	var candidate := Simulation.new()
	var error := candidate.open(seed, save_path)
	if not error.is_empty():
		return error
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, max_players, CHANNEL_COUNT)
	if result != OK:
		return "ENet error %s on UDP %s" % [result, port]
	_activate_host(candidate, peer, "")
	print("Crown of Ashes ready | UDP %s | seed %s | slots %s" % [port, simulation.data.seed, max_players])
	return ""

func host_local(port: int, display_name: String, token: String, appearance: Dictionary = {},
		save_path: String = "", seed: int = 1848) -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, 8, CHANNEL_COUNT) != OK:
		return "local_port_in_use"
	var path := "user://local-%d.json" % port if save_path.is_empty() else save_path
	var reason := host_with_peer(peer, seed, path, display_name, token, Callable(), appearance)
	if reason.is_empty():
		return ""
	peer.close()
	if reason in ["bad_profile", "already_online"]:
		return reason
	push_warning(reason)
	return "local_save_error"

func host_solo(display_name: String, token: String, appearance: Dictionary, save_path: String, seed: int = 1848) -> String:
	return host_with_peer(OfflineMultiplayerPeer.new(), seed, save_path, display_name, token, Callable(), appearance)

func host_named(server_name: String, bind_ip: String, port: int, display_name: String, token: String,
		appearance: Dictionary, save_path: String, seed: int = 1848) -> String:
	server_name = server_name.strip_edges()
	bind_ip = bind_ip.strip_edges()
	if not LanDiscovery.valid_title(server_name):
		return "bad_server_name"
	if port < 1 or port > 65535 or port == LanDiscovery.PORT:
		return "bad_server_port"
	if not bind_ip.is_empty() and not local_ipv4_addresses().has(bind_ip):
		return "invalid_bind_address"
	var peer := ENetMultiplayerPeer.new()
	if not bind_ip.is_empty():
		peer.set_bind_ip(bind_ip)
	if peer.create_server(port, 8, CHANNEL_COUNT) != OK:
		return "local_port_in_use"
	var reason := host_with_peer(peer, seed, save_path, display_name, token, Callable(), appearance, true)
	if not reason.is_empty():
		peer.close()
		if reason in ["bad_profile", "already_online"]:
			return reason
		push_warning(reason)
		return "local_save_error"
	_host_bind_ip = bind_ip
	var address := LanDiscovery.preferred_address() if bind_ip.is_empty() else bind_ip
	hosted_server = {"name": server_name, "address": address, "port": port, "world_id": world_id}
	return ""

func confirm_host_start() -> bool:
	if not server_mode or not _pending_host_entry or hosted_server.is_empty():
		return false
	_pending_host_entry = false
	_discovery.advertise(hosted_server, _host_bind_ip)
	_announce_host.call_deferred(multiplayer.multiplayer_peer, local_player_id, int(simulation.data.seed))
	return true

func host_with_peer(peer: MultiplayerPeer, seed: int, save_path: String, display_name: String, token: String,
		peer_identity: Callable = Callable(), appearance: Dictionary = {}, defer_entry: bool = false) -> String:
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or peer.get_unique_id() != 1:
		return "unreachable"
	if not peer_identity.is_null() and not peer_identity.is_valid():
		return "steam_membership"
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		return "bad_profile"
	close()
	var candidate := Simulation.new()
	var error := candidate.open(seed, save_path)
	if not error.is_empty():
		return error
	var id := candidate.login(1, token, display_name, appearance)
	if id.is_empty():
		return "already_online"
	verify_peer_identity = peer_identity
	_pending_host_entry = defer_entry
	_activate_host(candidate, peer, id)
	if not defer_entry:
		_announce_host.call_deferred(peer, id, int(candidate.data.seed))
	return ""

func _activate_host(candidate: RefCounted, peer: MultiplayerPeer, id: String) -> void:
	server_mode = true
	simulation = candidate
	world_layout = int(candidate.data.layout)
	world_id = str(candidate.data.get("world_id", ""))
	local_player_id = id
	if multiplayer is SceneMultiplayer:
		multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer

func _announce_host(peer: MultiplayerPeer, id: String, seed: int) -> void:
	if multiplayer.multiplayer_peer == peer and local_player_id == id:
		welcomed.emit(id, seed)

func connect_to(address: String, port: int, display_name: String, token: String,
		appearance: Dictionary = {}, resolver: Callable = Callable()) -> Error:
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		return ERR_INVALID_PARAMETER
	close()
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port, CHANNEL_COUNT)
	if result == OK:
		_activate_client(peer, display_name, token, appearance, resolver)
	return result

func join_with_peer(peer: MultiplayerPeer, display_name: String, token: String,
		appearance: Dictionary = {}, resolver: Callable = Callable()) -> Error:
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return ERR_UNAVAILABLE
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		return ERR_INVALID_PARAMETER
	close()
	_activate_client(peer, display_name, token, appearance, resolver)
	return OK

func _activate_client(peer: MultiplayerPeer, display_name: String, token: String, appearance: Dictionary, resolver: Callable) -> void:
	profile_name = display_name
	profile_token = token
	profile_appearance = appearance.duplicate(true)
	_profile_resolver = resolver
	multiplayer.multiplayer_peer = peer
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_login_connected_peer.call_deferred(peer)

func close(save_host := true) -> void:
	if save_host and not _pending_host_entry and not local_player_id.is_empty():
		simulation.save()
	if is_instance_valid(_discovery):
		_discovery.stop_advertising()
	hosted_server.clear()
	_host_bind_ip = ""
	_pending_host_entry = false
	local_player_id = ""
	verify_peer_identity = Callable()
	server_mode = false
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		multiplayer.multiplayer_peer = null
		peer.close()
	simulation = null
	profile_name = ""
	profile_token = ""
	profile_appearance.clear()
	_profile_resolver = Callable()
	_waiting_world = false
	world_id = ""
	login_sent = false
	snapshot_elapsed = 0.0
	last_frame_time = -1.0
	partial_time = -1.0
	partial_parts.clear()
	budgets.clear()
	login_deadlines.clear()

func send_move(direction: Vector2, sprint: bool, blocking: bool) -> void:
	if not local_player_id.is_empty():
		_apply_move(1, direction, sprint, blocking)
	elif not server_mode and _is_connected():
		receive_move.rpc_id(1, direction, sprint, blocking)

func send_action(action: String, args: Array = []) -> void:
	if not local_player_id.is_empty():
		var result := _apply_action(1, action, args)
		if not result.is_empty():
			feedback.emit(result)
	elif not server_mode and _is_connected():
		receive_action.rpc_id(1, action, args)

func _is_connected() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _physics_process(delta: float) -> void:
	if not server_mode or _pending_host_entry:
		return
	simulation.advance(delta)
	snapshot_elapsed += delta
	if snapshot_elapsed < 0.16:
		return
	snapshot_elapsed = 0.0
	for peer in login_deadlines.keys():
		if simulation.clock >= float(login_deadlines[peer]):
			login_deadlines.erase(peer)
			multiplayer.multiplayer_peer.disconnect_peer(peer)
	if simulation.sessions.is_empty():
		return
	simulation.refresh_spatial()
	for peer in simulation.sessions:
		if peer != 1 and is_connected_peer(peer):
			send_snapshot(peer, simulation.snapshot(simulation.sessions[peer]))
	if not local_player_id.is_empty():
		var frame: Dictionary = simulation.snapshot(local_player_id)
		snapshot_received.emit(frame.duplicate(true))

func is_connected_peer(id: int) -> bool:
	var transport := multiplayer.multiplayer_peer
	if transport is ENetMultiplayerPeer:
		var peer: ENetPacketPeer = transport.get_peer(id)
		return peer != null and peer.get_state() == ENetPacketPeer.STATE_CONNECTED
	return transport != null and multiplayer.get_peers().has(id)

func send_snapshot(peer: int, frame: Dictionary) -> void:
	var bytes := var_to_bytes(frame).compress(FileAccess.COMPRESSION_DEFLATE)
	var total := ceili(float(bytes.size()) / SNAPSHOT_PAYLOAD)
	if total > SNAPSHOT_PARTS_LIMIT:
		return
	for index in range(total):
		var start := index * SNAPSHOT_PAYLOAD
		receive_snapshot_part.rpc_id(peer, float(frame.game_time), index, total, bytes.slice(start, start + SNAPSHOT_PAYLOAD))

func _connected() -> void:
	_login_connected_peer(multiplayer.multiplayer_peer)

func _login_connected_peer(peer: MultiplayerPeer) -> void:
	if server_mode or login_sent or _waiting_world or multiplayer.multiplayer_peer != peer or not _is_connected():
		return
	if _profile_resolver.is_valid():
		_waiting_world = true
		receive_world_query.rpc_id(1, WIRE_VERSION)
	else:
		_send_login()

func _send_login() -> void:
	login_sent = true
	receive_login.rpc_id(1, WIRE_VERSION, profile_name, profile_token, profile_appearance)

func _connection_failed() -> void:
	close()
	disconnected.emit("unreachable")

func _server_disconnected() -> void:
	close()
	disconnected.emit("connection_lost")

func _peer_connected(peer: int) -> void:
	if server_mode:
		login_deadlines[peer] = simulation.clock + 8.0

func _peer_disconnected(peer: int) -> void:
	if server_mode:
		var had_session: bool = simulation.sessions.has(peer)
		simulation.logout(peer)
		budgets.erase(peer)
		login_deadlines.erase(peer)
		if had_session:
			simulation.save()

func allow(peer: int, cost: float) -> bool:
	var entry: Vector2 = budgets.get(peer, Vector2(BURST, simulation.clock))
	var tokens := minf(BURST, entry.x + maxf(0.0, simulation.clock - entry.y) * RATE)
	budgets[peer] = Vector2(maxf(0.0, tokens - cost), simulation.clock)
	return tokens >= cost

@rpc("any_peer", "call_remote", "reliable", 0)
func receive_world_query(version: int) -> void:
	if not server_mode:
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer <= 1 or not is_connected_peer(peer) or not login_deadlines.has(peer) or not allow(peer, 4.0):
		return
	if version != WIRE_VERSION:
		receive_feedback.rpc_id(peer, "version")
	elif _pending_host_entry:
		receive_feedback.rpc_id(peer, "host_not_ready")
	else:
		receive_server_info.rpc_id(peer, world_id, str(hosted_server.get("name", "Crown of Ashes")))

@rpc("authority", "call_remote", "reliable", 0)
func receive_server_info(id: String, title: String) -> void:
	if not _waiting_world or login_sent:
		return
	if not LanDiscovery.valid_world_id(id) or not LanDiscovery.valid_title(title) or not _profile_resolver.is_valid():
		_reject_server_info()
		return
	var profile: Variant = _profile_resolver.call(id, title)
	if not profile is Dictionary:
		_reject_server_info()
		return
	var chosen_name := str(profile.get("name", "")).strip_edges()
	var chosen_token := str(profile.get("token", ""))
	var chosen_appearance: Variant = profile.get("appearance", {})
	if not chosen_appearance is Dictionary or not _valid_profile(chosen_name, chosen_token, chosen_appearance):
		_reject_server_info()
		return
	world_id = id
	profile_name = chosen_name
	profile_token = chosen_token
	profile_appearance = chosen_appearance.duplicate(true)
	_waiting_world = false
	_send_login()

func _reject_server_info() -> void:
	close()
	disconnected.emit("bad_profile")

@rpc("any_peer", "call_remote", "reliable", 0)
func receive_login(version: int, display_name: String, token: String, appearance: Dictionary) -> void:
	if not server_mode:
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer <= 1 or not is_connected_peer(peer) or not login_deadlines.has(peer) or not allow(peer, 8.0):
		return
	if version != WIRE_VERSION:
		receive_feedback.rpc_id(peer, "version")
		return
	if _pending_host_entry:
		receive_feedback.rpc_id(peer, "host_not_ready")
		return
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		receive_feedback.rpc_id(peer, "bad_profile")
		return
	if not verify_peer_identity.is_null():
		var identity := int(verify_peer_identity.call(peer)) if verify_peer_identity.is_valid() else 0
		if identity <= 0:
			receive_feedback.rpc_id(peer, "steam_membership")
			return
		token = ("steam:%d:%s" % [identity, token]).sha256_text().substr(0, 48)
	var id: String = simulation.login(peer, token, display_name, appearance)
	if id.is_empty():
		receive_feedback.rpc_id(peer, "already_online")
		return
	login_deadlines.erase(peer)
	receive_welcome.rpc_id(peer, id, int(simulation.data.seed), world_layout, world_id)

func _valid_profile(display_name: String, token: String, appearance: Dictionary) -> bool:
	if display_name.is_empty() or display_name.length() > 28 or token.length() != 48 or appearance.size() > 8:
		return false
	for character in token:
		if not character in "0123456789abcdef":
			return false
	for character in display_name:
		var codepoint := character.unicode_at(0)
		if codepoint < 32 or (codepoint >= 127 and codepoint < 160):
			return false
	for key in appearance:
		if not key is String or key.length() > 24:
			return false
		var field: Variant = appearance[key]
		if field is String:
			if field.length() > 24:
				return false
		elif not (field is int or field is bool or (field is float and is_finite(field))):
			return false
	return true

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func receive_move(direction: Vector2, sprint: bool, blocking: bool) -> void:
	if server_mode:
		_apply_move(multiplayer.get_remote_sender_id(), direction, sprint, blocking)

func _apply_move(peer: int, direction: Vector2, sprint: bool, blocking: bool) -> void:
	if direction.is_finite() and simulation.sessions.has(peer) and allow(peer, 1.0):
		simulation.input_for(peer, direction.clamp(Vector2(-1, -1), Vector2.ONE), sprint, blocking)

@rpc("any_peer", "call_remote", "reliable", 0)
func receive_action(action: String, args: Array) -> void:
	if not server_mode:
		return
	var peer := multiplayer.get_remote_sender_id()
	if not is_connected_peer(peer):
		return
	var result := _apply_action(peer, action, args)
	if not result.is_empty():
		receive_feedback.rpc_id(peer, result)

func _apply_action(peer: int, action: String, args: Array) -> String:
	if not simulation.sessions.has(peer) or not allow(peer, 3.0) or action.length() > 16 or args.size() > 3:
		return ""
	return simulation.command(peer, action, args)

@rpc("authority", "call_remote", "reliable", 0)
func receive_welcome(id: String, seed: int, layout: int, remote_world_id: String) -> void:
	if LanDiscovery.valid_world_id(remote_world_id):
		world_id = remote_world_id
	world_layout = layout
	welcomed.emit(id, seed)

@rpc("authority", "call_remote", "unreliable", 2)
func receive_snapshot_part(time: float, index: int, total: int, bytes: PackedByteArray) -> void:
	if not is_finite(time) or time <= last_frame_time or time < partial_time:
		return
	if total < 1 or total > SNAPSHOT_PARTS_LIMIT or index < 0 or index >= total:
		return
	if bytes.is_empty() or bytes.size() > SNAPSHOT_PAYLOAD:
		return
	if time > partial_time:
		partial_time = time
		partial_total = total
		partial_parts.clear()
	if partial_total != total:
		return
	partial_parts[index] = bytes
	if partial_parts.size() != total:
		return
	var compressed := PackedByteArray()
	for part in range(total):
		compressed.append_array(partial_parts[part])
	partial_parts.clear()
	var decoded := compressed.decompress_dynamic(SNAPSHOT_DECODE_LIMIT, FileAccess.COMPRESSION_DEFLATE)
	if decoded.is_empty():
		return
	var frame: Variant = bytes_to_var(decoded)
	if frame is Dictionary and frame.get("game_time") == time:
		last_frame_time = time
		snapshot_received.emit(frame)

@rpc("authority", "call_remote", "reliable", 0)
func receive_feedback(message: String) -> void:
	feedback.emit(message)
