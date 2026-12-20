extends Node

signal transport_ready(peer: MultiplayerPeer, hosting: bool, owner_id: int)
signal operation_failed(reason: String)
signal invited(lobby_id: int)

const NATIVE_PEER := &"SteamMultiplayerPeer"
const FRIENDS_ONLY := 1
const LOBBY_LIMIT := 4
const NETWORK_PORT := 0
const STEAM_OK := 1
const SAMPLE_APP_ID := 480
const GAME_TAG := "crown-of-ashes"
const LOBBY_VERSION := "10"

var api: Object
var available := false
var availability_reason := "app_id_required"
var app_id := 0
var own_steam_id := 0
var lobby_id := 0
var host_steam_id := 0

var native_peer: MultiplayerPeer
var hosting := false
var pending_create := false
var creating := false
var pending_join := 0

func initialize(requested_app_id: int) -> void:
	if requested_app_id < 1 or requested_app_id > 4294967295 or requested_app_id == SAMPLE_APP_ID:
		return
	app_id = requested_app_id
	if not Engine.has_singleton("Steam") or not ClassDB.class_exists(NATIVE_PEER):
		availability_reason = "steam_sdk_missing"
		return
	api = Engine.get_singleton("Steam")
	if not bool(api.call("isSteamRunning")):
		availability_reason = "steam_not_running"
		return
	var result: Dictionary = api.call("steamInitEx", app_id, false)
	if int(result.get("status", -1)) != 0:
		availability_reason = "steam_unavailable"
		return
	if int(api.call("getAppID")) != app_id or not bool(api.call("isSubscribedApp", app_id)):
		availability_reason = "steam_unavailable"
		return
	own_steam_id = int(api.call("getSteamID"))
	if own_steam_id == 0:
		availability_reason = "steam_unavailable"
		return
	api.call("initRelayNetworkAccess")
	api.connect("lobby_created", _lobby_created)
	api.connect("lobby_joined", _lobby_joined)
	api.connect("join_requested", _join_requested)
	available = true
	availability_reason = ""

func _process(_delta: float) -> void:
	if available:
		api.call("run_callbacks")

func _exit_tree() -> void:
	leave()

func request_host() -> bool:
	if not available or pending_create or pending_join != 0 or lobby_id != 0:
		return false
	pending_create = true
	creating = true
	api.call("createLobby", FRIENDS_ONLY, LOBBY_LIMIT)
	return true

func request_join(requested_lobby: int) -> bool:
	if not available or requested_lobby <= 0 or pending_create or pending_join != 0 or lobby_id != 0:
		return false
	pending_join = requested_lobby
	api.call("joinLobby", requested_lobby)
	return true

func publish_host() -> bool:
	if not hosting or lobby_id <= 0:
		return false
	if not bool(api.call("setLobbyData", lobby_id, "game", GAME_TAG)):
		return false
	if not bool(api.call("setLobbyData", lobby_id, "crown_protocol", LOBBY_VERSION)):
		return false
	return bool(api.call("setLobbyJoinable", lobby_id, true))

func leave() -> void:
	creating = false
	pending_join = 0
	if lobby_id > 0 and is_instance_valid(api):
		if hosting:
			api.call("setLobbyJoinable", lobby_id, false)
		api.call("leaveLobby", lobby_id)
	lobby_id = 0
	host_steam_id = 0
	hosting = false
	native_peer = null

func invite_friends() -> bool:
	if not available or lobby_id <= 0 or not bool(api.call("isOverlayEnabled")):
		return false
	api.call("activateGameOverlayInviteDialog", lobby_id)
	return true

func member_identity(peer_id: int) -> int:
	if not hosting or lobby_id <= 0 or native_peer == null:
		return 0
	if not native_peer.has_method("get_steam_id_for_peer_id"):
		return 0
	var steam_id := int(native_peer.call("get_steam_id_for_peer_id", peer_id))
	if steam_id <= 0 or steam_id == own_steam_id:
		return 0
	var count := mini(int(api.call("getNumLobbyMembers", lobby_id)), LOBBY_LIMIT)
	for member_index in range(count):
		if int(api.call("getLobbyMemberByIndex", lobby_id, member_index)) == steam_id:
			return steam_id
	return 0

func startup_invite(arguments: PackedStringArray) -> int:
	var values := arguments
	if available and api.has_method("getLaunchCommandLine"):
		values.append_array(str(api.call("getLaunchCommandLine")).split(" ", false))
	for index in range(values.size() - 1):
		if values[index] == "+connect_lobby":
			return parse_lobby_id(values[index + 1].strip_edges().trim_prefix('"').trim_suffix('"'))
	return 0

static func parse_lobby_id(value: String) -> int:
	var id := value.strip_edges()
	if id.length() < 16 or id.length() > 19 or not id.is_valid_int():
		return 0
	var integer := id.to_int()
	return integer if integer > 0 and str(integer) == id else 0

func _lobby_created(result: int, new_lobby: int) -> void:
	pending_create = false
	if not creating:
		if result == STEAM_OK and new_lobby > 0 and new_lobby != lobby_id:
			api.call("leaveLobby", new_lobby)
		return
	creating = false
	if result != STEAM_OK or new_lobby <= 0:
		operation_failed.emit("steam_create_failed")
		return
	lobby_id = new_lobby
	hosting = true
	host_steam_id = own_steam_id
	api.call("setLobbyJoinable", lobby_id, false)
	native_peer = ClassDB.instantiate(NATIVE_PEER) as MultiplayerPeer
	if native_peer == null or int(native_peer.call("create_host", NETWORK_PORT)) != OK:
		leave()
		operation_failed.emit("steam_transport_failed")
		return
	transport_ready.emit(native_peer, true, host_steam_id)

func _lobby_joined(joined_lobby: int, _permissions: int, _locked: bool, response: int) -> void:
	if joined_lobby == lobby_id or creating:
		return
	if joined_lobby != pending_join:
		if response == STEAM_OK and joined_lobby > 0:
			api.call("leaveLobby", joined_lobby)
		return
	pending_join = 0
	if response != STEAM_OK:
		operation_failed.emit("steam_join_failed")
		return
	lobby_id = joined_lobby
	if str(api.call("getLobbyData", lobby_id, "game")) != GAME_TAG or \
			str(api.call("getLobbyData", lobby_id, "crown_protocol")) != LOBBY_VERSION:
		leave()
		operation_failed.emit("steam_wrong_lobby")
		return
	host_steam_id = int(api.call("getLobbyOwner", lobby_id))
	if host_steam_id <= 0 or host_steam_id == own_steam_id:
		leave()
		operation_failed.emit("steam_join_failed")
		return
	native_peer = ClassDB.instantiate(NATIVE_PEER) as MultiplayerPeer
	if native_peer == null or int(native_peer.call("create_client", host_steam_id, NETWORK_PORT)) != OK:
		leave()
		operation_failed.emit("steam_transport_failed")
		return
	transport_ready.emit(native_peer, false, host_steam_id)

func _join_requested(target_lobby: int, _friend: int) -> void:
	if target_lobby > 0 and target_lobby != lobby_id:
		invited.emit(target_lobby)
