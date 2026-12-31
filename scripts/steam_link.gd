extends Node

## Carries the game's UDP packets between Steam friends.
## ENet keeps talking to an address on this computer, so guests from Steam and the local network share one lobby.

signal ready_to_join(port: int)
signal failed(reason: String)
signal invited(friend: String, lobby: int)
signal join_asked(lobby: int)
signal friends_changed

const Network = preload("res://scripts/network_system.gd")
const FriendCode = preload("res://scripts/friend_code.gd")
const INVITE_PREFIX := "steam:"
const LOCAL_ADDRESS := "127.0.0.1"
# Spacewar, Valve's public test game. A released game needs its own number.
const TEST_APP := 480
const GAME_KEY := "game"
const GAME_NAME := "crown-of-ashes"
const TITLE_KEY := "title"
const HOST_KEY := "host_steam_id"
const LOBBY_FRIENDS_ONLY := 1
const FRIENDS := 4
const RESULT_OK := 1
const ROOM_ENTERED := 1
const ROOM_FULL := 4
# Unreliable without batching, because ENet repeats what matters. A broken session starts again by itself.
const SEND_FLAGS := 1 | 32
const CHANNEL := 0
const BATCH := 64
const BATCHES_PER_FRAME := 16
const MAX_PACKET := 4096
const TAG_BYTES := 4
const HELLO_MS := 400
const JOIN_TIMEOUT_MS := 25000
const FRIENDS_MS := 3000
# A guest with a code shows this and the secret of the code before the host lets them in.
const PASS_PREFIX := "crown-code:"
# Whoever tries more secrets than this is only guessing.
const WRONG_PASSES := 5

## The GodotSteam singleton. Tests put a stand-in here.
var api: Object
var role := ""
var lobby := 0
var problem := ""
## The code that lets a friend into the world that is open here.
var code := ""
## The lobby or the code that the guest is joining with.
var destination := ""

var _started := false
var _title := ""
var _address := LOCAL_ADDRESS
var _port := 0
var _guests := {}
var _strangers := {}
var _pass := PackedByteArray()
# Guests who came with the right code, and the wrong secrets of the others.
var _welcome := {}
var _wrong_passes := {}
var _host_id := 0
var _tag := PackedByteArray()
var _socket: PacketPeerUDP
var _game_port := 0
var _answered := false
var _deadline := 0
var _next_hello := 0
var _next_friends := 0
var _friends: Array[Dictionary] = []
var _worlds: Array[Dictionary] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(_started)

func _exit_tree() -> void:
	stop()

static func valid_lobby(value: String) -> bool:
	return value.length() >= 10 and value.length() <= 19 and value.is_valid_int() and value.to_int() > 0 \
		and str(value.to_int()) == value

static func app_id() -> int:
	return int(ProjectSettings.get_setting("crown/steam/app_id", TEST_APP))

## Connects to the running Steam client. The friends list shows the player in the game from this moment on.
func start() -> bool:
	if _started:
		return true
	if api == null and Engine.has_singleton("Steam"):
		api = Engine.get_singleton("Steam")
	if api == null:
		problem = "steam_unsupported"
		return false
	var result: Dictionary = api.steamInitEx(app_id(), false)
	if int(result.get("status", 1)) != 0:
		problem = "steam_not_running" if int(result.get("status", 1)) == 2 else "steam_start_failed"
		push_warning("Steam: %s" % result.get("verbal", result))
		return false
	problem = ""
	_started = true
	api.lobby_created.connect(_lobby_created)
	api.lobby_joined.connect(_lobby_joined)
	api.lobby_chat_update.connect(_lobby_members_changed)
	api.lobby_invite.connect(_lobby_invite)
	api.join_requested.connect(func(id: int, _friend: int) -> void: join_asked.emit(id))
	api.network_messages_session_request.connect(_session_request)
	api.initRelayNetworkAccess()
	set_process(true)
	return true

func active() -> bool:
	return _started

func start_host(title: String, bind_ip: String, port: int) -> void:
	stop()
	if not start():
		failed.emit(problem)
		return
	role = "host"
	_title = title
	_address = LOCAL_ADDRESS if bind_ip.strip_edges() in ["", "0.0.0.0"] else bind_ip.strip_edges()
	_port = port
	var secret := Crypto.new().generate_random_bytes(2).decode_u16(0) % FriendCode.SECRETS
	code = FriendCode.make(api.getSteamID(), secret)
	_pass = _pass_of(secret)
	api.createLobby(LOBBY_FRIENDS_ONLY, Network.MAX_GUESTS + 1)

func start_join(id: int) -> void:
	stop()
	if not start():
		failed.emit(problem)
		return
	role = "guest"
	lobby = id
	destination = str(id)
	_deadline = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
	api.joinLobby(id)

## Goes straight to the host. The two need not be friends on Steam.
func start_code(typed: String) -> void:
	stop()
	if not start():
		failed.emit(problem)
		return
	var target := FriendCode.read(typed)
	if target.is_empty():
		failed.emit("steam_bad_code")
		return
	if target.steam_id == api.getSteamID():
		failed.emit("steam_own_code")
		return
	role = "guest"
	destination = FriendCode.tidy(typed)
	_deadline = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
	_pass = _pass_of(target.secret)
	_call_host(target.steam_id)

func stop() -> void:
	if role.is_empty():
		return
	if lobby != 0:
		api.leaveLobby(lobby)
	for id: int in _guests:
		_guests[id].socket.close()
		api.closeSessionWithUser(id)
	if _host_id != 0:
		api.closeSessionWithUser(_host_id)
	if _socket != null:
		_socket.close()
	role = ""
	lobby = 0
	code = ""
	destination = ""
	_guests.clear()
	_strangers.clear()
	_pass = PackedByteArray()
	_welcome.clear()
	_wrong_passes.clear()
	_host_id = 0
	_socket = null
	_game_port = 0
	_answered = false

## Online friends, those already in the game first.
func friends() -> Array[Dictionary]:
	return _friends

## Worlds that friends have open right now.
func worlds() -> Array[Dictionary]:
	return _worlds

func invite(friend: int) -> bool:
	return role == "host" and lobby != 0 and api.inviteUserToLobby(lobby, friend)

func _process(_delta: float) -> void:
	api.run_callbacks()
	_receive()
	if role == "host":
		_forward_from_game()
	elif role == "guest":
		_serve_guest()
	if Time.get_ticks_msec() >= _next_friends:
		_next_friends = Time.get_ticks_msec() + FRIENDS_MS
		_list_friends()

func _receive() -> void:
	for _turn in BATCHES_PER_FRAME:
		var messages: Array = api.receiveMessagesOnChannel(CHANNEL, BATCH)
		for message: Dictionary in messages:
			var data: PackedByteArray = message.payload
			var sender := str(message.identity).trim_prefix("steamid:").to_int()
			if data.size() < TAG_BYTES or data.size() > MAX_PACKET or sender == 0:
				continue
			if role == "host":
				_from_guest(sender, data)
			elif role == "guest":
				_from_host(sender, data)
		if messages.size() < BATCH:
			return

# The guest marks each attempt with a new tag. Packets of an attempt that crashed must not reach the next one.
func _from_guest(sender: int, data: PackedByteArray) -> void:
	var tag := data.slice(0, TAG_BYTES)
	var body := data.slice(TAG_BYTES)
	var greeting := body.is_empty() or body == _pass
	var guest: Dictionary = _guests.get(sender, {})
	if guest.is_empty() or guest.tag != tag:
		var retired: Array = guest.get("retired", [])
		if tag in retired:
			return
		if body == _pass:
			_welcome[sender] = true
		if not _is_member(sender) and not _welcome.has(sender):
			_turn_away(sender, body)
			return
		if not guest.is_empty():
			retired.append(guest.tag)
			guest.socket.close()
		var socket := PacketPeerUDP.new()
		if socket.connect_to_host(_address, _port) != OK:
			return
		guest = {"tag": tag, "socket": socket, "retired": retired}
		_guests[sender] = guest
	if greeting:
		api.sendMessageToUser(sender, tag, SEND_FLAGS, CHANNEL)
	else:
		guest.socket.put_packet(body)

func _turn_away(sender: int, body: PackedByteArray) -> void:
	# An empty greeting comes from a guest whose entry into the lobby is not known here yet.
	if body.is_empty():
		return
	if body.slice(0, PASS_PREFIX.length()) == PASS_PREFIX.to_ascii_buffer():
		_wrong_passes.get_or_add(sender, {})[body] = true
	api.closeSessionWithUser(sender)

static func _pass_of(secret: int) -> PackedByteArray:
	return (PASS_PREFIX + str(secret)).to_ascii_buffer()

func _forward_from_game() -> void:
	for id: int in _guests:
		var guest: Dictionary = _guests[id]
		while guest.socket.get_available_packet_count() > 0:
			var packet: PackedByteArray = guest.socket.get_packet()
			if not packet.is_empty():
				api.sendMessageToUser(id, guest.tag + packet, SEND_FLAGS, CHANNEL)

func _from_host(sender: int, data: PackedByteArray) -> void:
	if sender != _host_id or data.slice(0, TAG_BYTES) != _tag:
		return
	if not _answered:
		_answered = true
		ready_to_join.emit(_socket.get_local_port())
	elif data.size() > TAG_BYTES and _game_port != 0:
		_socket.put_packet(data.slice(TAG_BYTES))

func _serve_guest() -> void:
	var now := Time.get_ticks_msec()
	if not _answered:
		if now >= _deadline:
			_fail("steam_no_answer" if lobby != 0 else "steam_code_no_answer")
		elif _host_id != 0 and now >= _next_hello:
			_next_hello = now + HELLO_MS
			api.sendMessageToUser(_host_id, _tag + _pass, SEND_FLAGS, CHANNEL)
		return
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		if _game_port == 0:
			_game_port = _socket.get_packet_port()
			_socket.set_dest_address(LOCAL_ADDRESS, _game_port)
		if _socket.get_packet_port() == _game_port and not packet.is_empty():
			api.sendMessageToUser(_host_id, _tag + packet, SEND_FLAGS, CHANNEL)

func _lobby_created(result: int, id: int) -> void:
	if role != "host" or lobby != 0:
		if result == RESULT_OK and id != lobby:
			api.leaveLobby(id)
		return
	if result != RESULT_OK:
		_fail("steam_lobby_failed")
		return
	lobby = id
	api.setLobbyData(id, GAME_KEY, GAME_NAME)
	api.setLobbyData(id, TITLE_KEY, _title)
	api.setLobbyData(id, HOST_KEY, str(api.getSteamID()))
	_next_friends = 0
	friends_changed.emit()

func _lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if role != "guest" or id != lobby:
		# Opening a lobby also enters it. Any other one was left before Steam answered.
		if role != "host" and response == ROOM_ENTERED:
			api.leaveLobby(id)
		return
	if response != ROOM_ENTERED:
		lobby = 0
		_fail("server_full" if response == ROOM_FULL else "steam_lobby_closed")
		return
	var host := str(api.getLobbyData(id, HOST_KEY)).to_int()
	if api.getLobbyData(id, GAME_KEY) != GAME_NAME or host == 0 or host == api.getSteamID():
		_fail("steam_lobby_closed")
		return
	_call_host(host)

func _call_host(host: int) -> void:
	_socket = PacketPeerUDP.new()
	if _socket.bind(0, LOCAL_ADDRESS) != OK:
		_fail("steam_start_failed")
		return
	_tag = Crypto.new().generate_random_bytes(TAG_BYTES)
	_host_id = host
	_next_hello = 0

func _lobby_members_changed(id: int, changed: int, _by: int, _state: int) -> void:
	# Whoever drops out of the lobby keeps playing: Steam also empties it when only its own servers are down.
	if role == "host" and id == lobby and _is_member(changed) and _strangers.erase(changed):
		api.acceptSessionWithUser(changed)

func _session_request(id: int) -> void:
	if role == "guest" and id == _host_id or role == "host" and _is_member(id):
		api.acceptSessionWithUser(id)
	elif role == "host":
		# The packet can overtake the news that its sender has entered the lobby.
		_strangers[id] = true
		# Or the sender has a code, which can only be read once the session is accepted.
		if _wrong_passes.get(id, {}).size() < WRONG_PASSES:
			api.acceptSessionWithUser(id)

func _lobby_invite(friend: int, id: int, game: int) -> void:
	if game == app_id():
		invited.emit(str(api.getFriendPersonaName(friend)), id)

func _is_member(id: int) -> bool:
	if lobby != 0:
		for index in api.getNumLobbyMembers(lobby):
			if api.getLobbyMemberByIndex(lobby, index) == id:
				return true
	return false

func _list_friends() -> void:
	var online: Array[Dictionary] = []
	var open: Array[Dictionary] = []
	for index in api.getFriendCount(FRIENDS):
		var id: int = api.getFriendByIndex(index, FRIENDS)
		if api.getFriendPersonaState(id) == 0:
			continue
		var game: Dictionary = api.getFriendGamePlayed(id)
		var playing := int(game.get("id", 0)) == app_id()
		var friend := str(api.getFriendPersonaName(id))
		online.append({"id": id, "name": friend, "playing": playing})
		var room := int(game.get("lobby", 0)) if playing else 0
		if room == 0 or room == lobby or open.any(func(row: Dictionary) -> bool: return row.lobby == room):
			continue
		# Many games are tested under the same number, so ask whose lobby it is. The answer is there next time.
		if api.getLobbyData(room, GAME_KEY) == GAME_NAME:
			open.append({"lobby": room, "name": str(api.getLobbyData(room, TITLE_KEY)).left(48), "friend": friend})
		api.requestLobbyData(room)
	online.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.playing if a.playing != b.playing else a.name.naturalnocasecmp_to(b.name) < 0)
	if online != _friends or open != _worlds:
		_friends = online
		_worlds = open
		friends_changed.emit()

func _fail(reason: String) -> void:
	stop()
	failed.emit(reason)
