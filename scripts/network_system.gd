extends Node

signal welcomed(id: String, seed: int)
signal snapshot_received(frame: Dictionary)
signal feedback(message: String)
signal disconnected(reason: String)
signal servers_changed(servers: Array)
signal lobby_updated(state: Dictionary)

const Simulation = preload("res://scripts/simulation.gd")
const LanDiscovery = preload("res://scripts/lan_discovery.gd")
const SnapshotStream = preload("res://scripts/snapshot_stream.gd")
const WIRE_VERSION := 89
const DEFAULT_PORT := 24680
const CHANNEL_COUNT := 3
const RATE := 42.0
const BURST := 60.0
# Longer than any command of the simulation. raid_rewards_smoke checks that they all fit.
const MAX_ACTION_LENGTH := 32
const SNAPSHOT_SECONDS := 0.16
# Guests get their snapshots one after another within this many physics steps. All of them in one step made the host stutter.
const TURN_STEPS := 8
# Every update goes out twice. Packets are often lost in a row, so the copy waits for a moment.
const REPEAT_MS := 45
const MAX_GUESTS := 8
# ENet drops a silent peer after 5 seconds by default. A slow computer can stop for longer while it loads the world.
const SILENCE_LIMIT_MS := 30000
# Extra connections let the server explain a refusal and take back a guest whose old connection still counts as alive.
const SPARE_CONNECTIONS := 4
const REPLACED_GRACE_MS := 1000

var simulation: RefCounted
var budgets := {}
var login_deadlines := {}
var replaced_peers := {}
var guest_limit := MAX_GUESTS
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
var _profile_resolver: Callable
var _waiting_world := false
var login_sent := false
var snapshot_elapsed := 0.0
## Guests who still wait for a snapshot of this turn, how many get one in a step, and what their snapshots have in common.
var _waiting_guests: Array[int] = []
var _guests_per_step := 1
# What the host sees goes to the picture one step after it was collected, so that both do not fall on one frame.
var _host_frame := {}
var _shared_views := {}
var senders := {}
var repeats: Array[Dictionary] = []
var receiver := SnapshotStream.Receiver.new()
var move_serial := 0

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
	var result := peer.create_server(port, max_players + SPARE_CONNECTIONS, CHANNEL_COUNT)
	if result != OK:
		return "ENet error %s on UDP %s" % [result, port]
	_activate_host(candidate, peer, "")
	guest_limit = max_players
	print("Crown of Ashes ready | UDP %s | seed %s | slots %s" % [port, simulation.data.seed, max_players])
	return ""

func host_local(port: int, display_name: String, token: String, appearance: Dictionary = {},
		save_path: String = "", seed: int = 1848) -> String:
	var path := "user://local-%d.json" % port if save_path.is_empty() else save_path
	return host_named("Crown of Ashes", "", port, display_name, token, appearance, path, seed)

func host_solo(display_name: String, token: String, appearance: Dictionary, save_path: String, seed: int = 1848) -> String:
	return _host_with_peer(OfflineMultiplayerPeer.new(), seed, save_path, display_name, token, appearance)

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
	if peer.create_server(port, MAX_GUESTS + SPARE_CONNECTIONS, CHANNEL_COUNT) != OK:
		return "local_port_in_use"
	var reason := _host_with_peer(peer, seed, save_path, display_name, token, appearance, true, server_name)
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
		local_player_id = simulation.login(1, entry.token, entry.name, entry.appearance)
		if local_player_id.is_empty():
			return false
	_pending_host_entry = false
	_waiting_players.erase(1)
	lobby_state = {}
	for peer: int in _waiting_players.keys():
		if is_connected_peer(peer):
			_admit_guest(peer)
	_announce_host.call_deferred(multiplayer.multiplayer_peer, local_player_id, int(simulation.data.seed))
	return true

func _host_with_peer(peer: MultiplayerPeer, seed: int, save_path: String, display_name: String, token: String,
		appearance: Dictionary = {}, defer_entry: bool = false,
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
	var wait_for_start := defer_entry and int(candidate.data.layout) == Simulation.World.LARGE_LAYOUT
	var id := candidate.player_id_for_token(token) if wait_for_start else candidate.login(1, token, display_name, appearance)
	if not wait_for_start and id.is_empty():
		return "already_online"
	_pending_host_entry = defer_entry
	_lobby_title = title
	_activate_host(candidate, peer, "" if wait_for_start else id)
	if defer_entry:
		var player: Dictionary = candidate.data.players.get(id, {})
		_waiting_players[1] = {
			"name": player.get("name", display_name),
			"token": token, "appearance": appearance.duplicate(true),
		}
		_publish_lobby.call_deferred()
	else:
		_announce_host.call_deferred(peer, id, int(candidate.data.seed))
	return ""

func _activate_host(candidate: RefCounted, peer: MultiplayerPeer, id: String) -> void:
	server_mode = true
	simulation = candidate
	simulation.yards.in_background = true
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
	_profile_resolver = Callable()
	_waiting_world = false
	world_id = ""
	login_sent = false
	snapshot_elapsed = 0.0
	_waiting_guests.clear()
	_host_frame = {}
	_shared_views = {}
	senders.clear()
	repeats.clear()
	receiver = SnapshotStream.Receiver.new()
	move_serial = 0
	budgets.clear()
	login_deadlines.clear()
	replaced_peers.clear()
	guest_limit = MAX_GUESTS

## Returns the number of this input, which comes back in the snapshots once the host has applied it.
func send_move(direction: Vector2, sprint: bool, blocking: bool, crouch := false) -> int:
	move_serial += 1
	if not local_player_id.is_empty():
		_apply_move(1, direction, sprint, blocking, move_serial, crouch)
	elif not server_mode and _is_connected():
		receive_move.rpc_id(1, direction, sprint, blocking, move_serial, crouch)
	return move_serial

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
	_send_repeats()
	snapshot_elapsed += delta
	if snapshot_elapsed < SNAPSHOT_SECONDS:
		if _host_frame.is_empty():
			_serve_guests()
		else:
			_show_host_frame()
		return
	snapshot_elapsed = 0.0
	var now := Time.get_ticks_msec()
	for peer in login_deadlines.keys():
		if now >= int(login_deadlines[peer]):
			login_deadlines.erase(peer)
			multiplayer.multiplayer_peer.disconnect_peer(peer)
	for peer: int in replaced_peers.keys():
		if now >= int(replaced_peers[peer]):
			replaced_peers.erase(peer)
			if is_connected_peer(peer):
				# A crashed guest never answers, so do not hold the connection open for a reply.
				multiplayer.multiplayer_peer.get_peer(peer).peer_disconnect_now()
	if _pending_host_entry or simulation.sessions.is_empty():
		return
	simulation.refresh_spatial()
	_shared_views = {"moving": {"people": simulation.shown_people}}
	_waiting_guests.clear()
	for peer: int in simulation.sessions:
		if peer != 1:
			_waiting_guests.append(peer)
	_guests_per_step = ceili(float(_waiting_guests.size()) / TURN_STEPS)
	if local_player_id.is_empty():
		_serve_guests()
	else:
		var frame: Dictionary = simulation.snapshot(local_player_id, _shared_views)
		_host_frame = frame.duplicate(true)

func _show_host_frame() -> void:
	var frame := _host_frame
	_host_frame = {}
	snapshot_received.emit(frame)

func _serve_guests() -> void:
	if _waiting_guests.is_empty():
		return
	# Everyone gets the places of people and animals at this very moment, not at the start of the turn.
	simulation.refresh_moving()
	_shared_views.moving = {"people": simulation.shown_people}
	for _index in mini(_guests_per_step, _waiting_guests.size()):
		var peer: int = _waiting_guests.pop_front()
		if simulation.sessions.has(peer) and is_connected_peer(peer):
			send_snapshot(peer, simulation.snapshot(simulation.sessions[peer], _shared_views))

## The guest's ping to the host, or the worst ping among the guests on the host. Without a network it is -1.
func ping_ms() -> int:
	var transport := multiplayer.multiplayer_peer
	if not transport is ENetMultiplayerPeer:
		return -1
	var worst := -1
	for id in multiplayer.get_peers():
		if is_connected_peer(id):
			var link: ENetPacketPeer = transport.get_peer(id)
			worst = maxi(worst, int(link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
	return worst

func is_connected_peer(id: int) -> bool:
	var transport := multiplayer.multiplayer_peer
	if transport is ENetMultiplayerPeer:
		var peer: ENetPacketPeer = transport.get_peer(id)
		return peer != null and peer.get_state() == ENetPacketPeer.STATE_CONNECTED
	return transport != null and multiplayer.get_peers().has(id)

func send_snapshot(peer: int, frame: Dictionary) -> void:
	var sender: SnapshotStream.Sender = senders.get_or_add(peer, SnapshotStream.Sender.new())
	var update := sender.pack(frame)
	if update.reliable:
		receive_snapshot_whole.rpc_id(peer, update.serial, update.bytes)
		return
	_send_parts(peer, update)
	repeats.append({"peer": peer, "at": Time.get_ticks_msec() + REPEAT_MS, "update": update})

func _send_repeats() -> void:
	var now := Time.get_ticks_msec()
	while not repeats.is_empty() and now >= int(repeats[0].at):
		var entry: Dictionary = repeats.pop_front()
		# A guest who has left also leaves the senders.
		if senders.has(entry.peer) and is_connected_peer(entry.peer):
			_send_parts(entry.peer, entry.update)

func _send_parts(peer: int, update: Dictionary) -> void:
	var bytes: PackedByteArray = update.bytes
	var total := ceili(float(bytes.size()) / SnapshotStream.PAYLOAD)
	for index in total:
		var start := index * SnapshotStream.PAYLOAD
		receive_snapshot_part.rpc_id(peer, update.serial, index, total, bytes.slice(start, start + SnapshotStream.PAYLOAD))

func _connected() -> void:
	_tune_link(1)
	_login_connected_peer(multiplayer.multiplayer_peer)

func _tune_link(peer: int) -> void:
	var transport := multiplayer.multiplayer_peer
	if transport is ENetMultiplayerPeer:
		var link: ENetPacketPeer = transport.get_peer(peer)
		link.set_timeout(0, SILENCE_LIMIT_MS, SILENCE_LIMIT_MS)
		# When the ping rises, ENet starts to throw away unreliable packets itself. Through a relay the ping
		# always wavers, so that only added losses. Zero deceleration keeps the sending share at its maximum.
		link.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)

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
		_tune_link(peer)
		login_deadlines[peer] = Time.get_ticks_msec() + 8000

func _peer_disconnected(peer: int) -> void:
	if server_mode:
		var had_session: bool = simulation.sessions.has(peer)
		var was_waiting := _waiting_players.erase(peer)
		simulation.logout(peer)
		budgets.erase(peer)
		senders.erase(peer)
		login_deadlines.erase(peer)
		replaced_peers.erase(peer)
		if had_session and not _pending_host_entry:
			simulation.save_soon()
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

# Protocol 35 and older also sent a team. The parameter stays so that those clients still hear about the version.
@rpc("any_peer", "call_remote", "reliable", 0)
func receive_login(version: int, display_name: String, token: String, appearance: Dictionary, _former_team := 0) -> void:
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
	var previous := _peer_of(token, saved_id)
	if previous == 1:
		receive_feedback.rpc_id(peer, "already_online")
		return
	if previous == 0 and _guest_count() >= guest_limit:
		receive_feedback.rpc_id(peer, "server_full")
		return
	if previous != 0:
		_replace_peer(previous)
	var saved: Dictionary = simulation.data.players.get(saved_id, {})
	_waiting_players[peer] = {
		"name": saved.get("name", display_name), "token": token, "appearance": appearance,
	}
	login_deadlines.erase(peer)
	_publish_lobby()

func _peer_of(token: String, player_id: String) -> int:
	for peer: int in _waiting_players:
		if _waiting_players[peer].token == token:
			return peer
	for peer: int in simulation.sessions:
		if simulation.sessions[peer] == player_id:
			return peer
	return 0

func _guest_count() -> int:
	return (simulation.sessions.keys() + _waiting_players.keys()).filter(func(peer: int) -> bool: return peer != 1).size()

# The same profile came back, usually after a crash that the old connection has not noticed yet.
func _replace_peer(peer: int) -> void:
	_waiting_players.erase(peer)
	if simulation.sessions.has(peer):
		simulation.logout(peer)
		simulation.save_soon()
	if is_connected_peer(peer):
		receive_feedback.rpc_id(peer, "replaced")
		replaced_peers[peer] = Time.get_ticks_msec() + REPLACED_GRACE_MS

func enter_running_world() -> void:
	if not server_mode and lobby_state.get("started", false) and _is_connected():
		submit_lobby_enter.rpc_id(1)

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
	var id: String = simulation.login(peer, entry.token, entry.name, entry.appearance)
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
		rows.append({"peer": peer, "name": entry.name, "playing": false})
	for peer: int in simulation.sessions:
		if not _waiting_players.has(peer):
			var player: Dictionary = simulation.data.players[simulation.sessions[peer]]
			rows.append({"peer": peer, "name": player.name, "playing": true})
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
	if display_name.is_empty() or display_name.length() > 28 or token.length() != 48 or appearance.size() > 16:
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
func receive_move(direction: Vector2, sprint: bool, blocking: bool, serial: int, crouch: bool) -> void:
	if server_mode:
		_apply_move(multiplayer.get_remote_sender_id(), direction, sprint, blocking, serial, crouch)

func _apply_move(peer: int, direction: Vector2, sprint: bool, blocking: bool, serial: int, crouch: bool) -> void:
	if not _pending_host_entry and direction.is_finite() and simulation.sessions.has(peer) and allow(peer, 1.0):
		simulation.input_for(peer, direction.clamp(Vector2(-1, -1), Vector2.ONE), sprint, blocking, serial, crouch)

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
	var valid_size := args.size() == 5 if action == "resident_item_move" else action.length() <= MAX_ACTION_LENGTH and args.size() <= 3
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
func receive_snapshot_part(serial: int, index: int, total: int, bytes: PackedByteArray) -> void:
	_accept_update(serial, receiver.gather(serial, index, total, bytes))

@rpc("authority", "call_remote", "reliable", 2)
func receive_snapshot_whole(serial: int, bytes: PackedByteArray) -> void:
	_accept_update(serial, bytes)

func _accept_update(serial: int, bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	var frame := receiver.restore(serial, bytes)
	if frame.is_empty():
		return
	confirm_snapshot.rpc_id(1, serial)
	snapshot_received.emit(frame)

@rpc("any_peer", "call_remote", "unreliable", 1)
func confirm_snapshot(serial: int) -> void:
	var sender: SnapshotStream.Sender = senders.get(multiplayer.get_remote_sender_id())
	if sender != null:
		sender.confirm(serial)

@rpc("authority", "call_remote", "reliable", 0)
func receive_feedback(message: String) -> void:
	feedback.emit(message)
