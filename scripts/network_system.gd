extends Node

signal welcomed(id: String, seed: int)
signal snapshot_received(frame: Dictionary)
signal feedback(message: String)
signal disconnected(reason: String)
signal servers_changed(servers: Array)
signal lobby_updated(state: Dictionary)

const Simulation = preload("res://scripts/simulation.gd")
const LanDiscovery = preload("res://scripts/lan_discovery.gd")
const Teams = preload("res://scripts/teams.gd")
const WIRE_VERSION := 34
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
var _pending_host_entry := false
var _lobby_title := ""
var _waiting_players := {}
var lobby_state := {}
var _discovery: Node
var profile_name := ""
var profile_token := ""
var profile_appearance := {}
var _profile_team := 0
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
	var path := "user://local-%d.json" % port if save_path.is_empty() else save_path
	return host_named("Crown of Ashes", "", port, display_name, token, appearance, path, seed)

func host_solo(display_name: String, token: String, appearance: Dictionary, save_path: String, seed: int = 1848) -> String:
	return _host_with_peer(OfflineMultiplayerPeer.new(), seed, save_path, display_name, token, appearance)

func host_named(server_name: String, bind_ip: String, port: int, display_name: String, token: String,
		appearance: Dictionary, save_path: String, seed: int = 1848, team: int = 0) -> String:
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
	var reason := _host_with_peer(peer, seed, save_path, display_name, token, appearance, true, team, server_name)
	if not reason.is_empty():
		peer.close()
		if reason in ["bad_profile", "already_online"]:
			return reason
		push_warning(reason)
		return "local_save_error"
	var address := LanDiscovery.preferred_address() if bind_ip.is_empty() else bind_ip
	hosted_server = {"name": server_name, "address": address, "port": port, "world_id": world_id}
	_discovery.advertise(hosted_server, bind_ip)
	return ""

func confirm_host_start() -> bool:
	if not server_mode or not _pending_host_entry:
		return false
	var entry: Dictionary = _waiting_players[1]
	if local_player_id.is_empty():
		local_player_id = simulation.login(1, entry.token, entry.name, entry.appearance, entry.team, true)
		if local_player_id.is_empty():
			return false
	else:
		simulation.data.players[local_player_id].team = entry.team
	_pending_host_entry = false
	_waiting_players.erase(1)
	lobby_state = {}
	for peer: int in _waiting_players.keys():
		if is_connected_peer(peer):
			_admit_guest(peer)
	_announce_host.call_deferred(multiplayer.multiplayer_peer, local_player_id, int(simulation.data.seed))
	return true

func _host_with_peer(peer: MultiplayerPeer, seed: int, save_path: String, display_name: String, token: String,
		appearance: Dictionary = {}, defer_entry: bool = false, team: int = 0,
		title: String = "Crown of Ashes") -> String:
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or peer.get_unique_id() != 1:
		return "unreachable"
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		return "bad_profile"
	close()
	var candidate := Simulation.new()
	var error := candidate.open(seed, save_path)
	if not error.is_empty():
		return error
	var wait_for_team := defer_entry and int(candidate.data.layout) == Simulation.World.LARGE_LAYOUT
	var id := candidate.player_id_for_token(token) if wait_for_team else candidate.login(1, token, display_name, appearance, team)
	if not wait_for_team and id.is_empty():
		return "already_online"
	_pending_host_entry = defer_entry
	_lobby_title = title
	_activate_host(candidate, peer, "" if wait_for_team else id)
	if defer_entry:
		var player: Dictionary = candidate.data.players.get(id, {})
		var saved_team := Teams.valid_id(int(player.get("team", 0)))
		_waiting_players[1] = {
			"name": player.get("name", display_name), "team": saved_team if saved_team > 0 else Teams.valid_id(team),
			"token": token, "appearance": appearance.duplicate(true),
		}
		_publish_lobby.call_deferred()
	else:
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
		appearance: Dictionary = {}, resolver: Callable = Callable(), team: int = 0) -> Error:
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		return ERR_INVALID_PARAMETER
	close()
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port, CHANNEL_COUNT)
	if result == OK:
		_activate_client(peer, display_name, token, appearance, resolver, team)
	return result

func _activate_client(peer: MultiplayerPeer, display_name: String, token: String, appearance: Dictionary, resolver: Callable, team: int) -> void:
	profile_name = display_name
	profile_token = token
	profile_appearance = appearance.duplicate(true)
	_profile_resolver = resolver
	_profile_team = team
	multiplayer.multiplayer_peer = peer
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_login_connected_peer.call_deferred(peer)

func close(save_host := true) -> void:
	if save_host and not _pending_host_entry and not local_player_id.is_empty():
		simulation.save()
	if is_instance_valid(_discovery):
		_discovery.stop_advertising()
	hosted_server.clear()
	_pending_host_entry = false
	_lobby_title = ""
	_waiting_players.clear()
	lobby_state = {}
	local_player_id = ""
	server_mode = false
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		multiplayer.multiplayer_peer = null
		peer.close()
	simulation = null
	profile_name = ""
	profile_token = ""
	profile_appearance.clear()
	_profile_team = 0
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
	if not server_mode:
		return
	if not _pending_host_entry:
		simulation.advance(delta)
	snapshot_elapsed += delta
	if snapshot_elapsed < 0.16:
		return
	snapshot_elapsed = 0.0
	var now := Time.get_ticks_msec()
	for peer in login_deadlines.keys():
		if now >= int(login_deadlines[peer]):
			login_deadlines.erase(peer)
			multiplayer.multiplayer_peer.disconnect_peer(peer)
	if _pending_host_entry or simulation.sessions.is_empty():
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
	receive_login.rpc_id(1, WIRE_VERSION, profile_name, profile_token, profile_appearance, _profile_team)

func _connection_failed() -> void:
	close()
	disconnected.emit("unreachable")

func _server_disconnected() -> void:
	close()
	disconnected.emit("connection_lost")

func _peer_connected(peer: int) -> void:
	if server_mode:
		login_deadlines[peer] = Time.get_ticks_msec() + 8000

func _peer_disconnected(peer: int) -> void:
	if server_mode:
		var had_session: bool = simulation.sessions.has(peer)
		var was_waiting := _waiting_players.erase(peer)
		simulation.logout(peer)
		budgets.erase(peer)
		login_deadlines.erase(peer)
		if had_session and not _pending_host_entry:
			simulation.save()
		if was_waiting or had_session:
			_publish_lobby()

func allow(peer: int, cost: float) -> bool:
	var now := Time.get_ticks_msec() * 0.001
	var entry: Vector2 = budgets.get(peer, Vector2(BURST, now))
	var tokens := minf(BURST, entry.x + maxf(0.0, now - entry.y) * RATE)
	budgets[peer] = Vector2(maxf(0.0, tokens - cost), now)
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
	else:
		receive_server_info.rpc_id(peer, world_id, _lobby_title if not _lobby_title.is_empty() else "Crown of Ashes")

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
func receive_login(version: int, display_name: String, token: String, appearance: Dictionary, team: int) -> void:
	if not server_mode:
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer <= 1 or not is_connected_peer(peer) or not login_deadlines.has(peer) or not allow(peer, 8.0):
		return
	if version != WIRE_VERSION:
		receive_feedback.rpc_id(peer, "version")
		return
	display_name = display_name.strip_edges()
	if not _valid_profile(display_name, token, appearance):
		receive_feedback.rpc_id(peer, "bad_profile")
		return
	var saved_id: String = simulation.player_id_for_token(token)
	if saved_id in simulation.sessions.values() or _waiting_players.values().any(func(entry: Dictionary) -> bool: return entry.get("token") == token):
		receive_feedback.rpc_id(peer, "already_online")
		return
	var saved: Dictionary = simulation.data.players.get(saved_id, {})
	_waiting_players[peer] = {
		"name": saved.get("name", display_name), "token": token, "appearance": appearance,
		"team": Teams.valid_id(int(saved.get("team", team))),
	}
	login_deadlines.erase(peer)
	_publish_lobby()

func select_lobby_team(team: int) -> void:
	if server_mode:
		_set_lobby_team(1, team)
	elif not lobby_state.is_empty() and _is_connected():
		submit_lobby_team.rpc_id(1, team)

func enter_running_world() -> void:
	if not server_mode and lobby_state.get("started", false) and _is_connected():
		submit_lobby_enter.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_lobby_team(team: int) -> void:
	if not server_mode:
		return
	var peer := multiplayer.get_remote_sender_id()
	if _waiting_players.has(peer) and allow(peer, 4.0):
		_set_lobby_team(peer, team)

func _set_lobby_team(peer: int, team: int) -> void:
	if not _waiting_players.has(peer) or team != Teams.valid_id(team) or int(_waiting_players[peer].team) == team:
		return
	_waiting_players[peer].team = team
	_publish_lobby()

@rpc("any_peer", "call_remote", "reliable", 0)
func submit_lobby_enter() -> void:
	if not server_mode or _pending_host_entry:
		return
	var peer := multiplayer.get_remote_sender_id()
	if _waiting_players.has(peer) and allow(peer, 8.0):
		_admit_guest(peer)
		_publish_lobby()

func _admit_guest(peer: int) -> void:
	var entry: Dictionary = _waiting_players[peer]
	_waiting_players.erase(peer)
	var id: String = simulation.login(peer, entry.token, entry.name, entry.appearance, entry.team, true)
	if id.is_empty():
		receive_feedback.rpc_id(peer, "already_online")
		return
	receive_welcome.rpc_id(peer, id, int(simulation.data.seed), world_layout, world_id)

func _publish_lobby() -> void:
	if not server_mode or _waiting_players.is_empty():
		return
	var rows: Array = []
	for peer: int in _waiting_players:
		var entry: Dictionary = _waiting_players[peer]
		rows.append({"peer": peer, "name": entry.name, "team": entry.team, "playing": false})
	for peer: int in simulation.sessions:
		if not _waiting_players.has(peer):
			var player: Dictionary = simulation.data.players[simulation.sessions[peer]]
			rows.append({"peer": peer, "name": player.name, "team": player.get("team", 0), "playing": true})
	var title := _lobby_title if not _lobby_title.is_empty() else "Crown of Ashes"
	for peer: int in _waiting_players:
		if peer == 1:
			sync_lobby_state(title, rows, not _pending_host_entry)
		elif is_connected_peer(peer):
			sync_lobby_state.rpc_id(peer, title, rows, not _pending_host_entry)

@rpc("authority", "call_remote", "reliable", 0)
func sync_lobby_state(title: String, rows: Array, started: bool) -> void:
	lobby_state = {"title": title, "rows": rows, "started": started, "self": multiplayer.get_unique_id(), "host": server_mode}
	lobby_updated.emit(lobby_state)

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
	if not _pending_host_entry and direction.is_finite() and simulation.sessions.has(peer) and allow(peer, 1.0):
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
	var valid_size := args.size() == 5 if action == "resident_item_move" else action.length() <= 16 and args.size() <= 3
	if _pending_host_entry or not simulation.sessions.has(peer) or not allow(peer, 3.0) or not valid_size:
		return ""
	return simulation.command(peer, action, args)

@rpc("authority", "call_remote", "reliable", 0)
func receive_welcome(id: String, seed: int, layout: int, remote_world_id: String) -> void:
	lobby_state = {}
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
