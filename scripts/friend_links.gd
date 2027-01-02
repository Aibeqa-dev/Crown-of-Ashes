extends RefCounted
## The way to a friend's game besides a plain address: Steam.

const SteamLink = preload("res://scripts/steam_link.gd")
const FriendCode = preload("res://scripts/friend_code.gd")
const Profiles = preload("res://scripts/character_profiles.gd")

var steam := SteamLink.new()
var steam_status := ""
var _client: Node

func _init(client: Node) -> void:
	_client = client

func _reserve_server(title: String, bind_ip: String, port: int, id: String) -> void:
	if _client.joining or not _client.pending_host.is_empty():
		return
	var character: Dictionary = _client.profiles.preferred_character("network")
	if id.is_empty() and character.is_empty():
		_client._edit_character("network", _reserve_server.bind(title, bind_ip, port, id))
		return
	var record: Dictionary = _client.profiles.make_world("network", title.strip_edges(), character) if id.is_empty() else _client.profiles.saved_world(id)
	if record.is_empty() or record.mode != "network":
		_client.menu.set_status(_client.message("world_missing"), false)
		return
	record.title = title.strip_edges()
	record.bind_ip = bind_ip
	record.port = port
	var details := Profiles.login_details(record.character, record.token)
	_client.stop_discovery()
	var error_text: String = _client.session.host_named(record.title, bind_ip, port, details.name, details.token, details.appearance,
		Profiles.world_path(record), int(record.seed))
	if not error_text.is_empty():
		_client.menu.set_status(_client.message(error_text), false)
		_client._refresh_discovery()
		return
	_client.pending_host = record
	if steam.active():
		steam_status = "steam_opening"
		steam.start_host(record.title, bind_ip, port)
	_update_steam_menu()

func _update_steam_menu() -> void:
	_client.pause_view.set_friend_code(steam.code)
	if not is_instance_valid(_client.menu):
		return
	_client.menu.set_steam_worlds(steam.worlds())
	_client.menu.set_steam_note("" if steam.problem.is_empty() else _client.message(steam.problem))
	var open: bool = steam.role == "host" and steam.lobby != 0
	if open and steam_status == "steam_opening":
		steam_status = "steam_open"
	var status: String = steam_status if not steam_status.is_empty() else steam.problem
	_client.menu.set_friend_code(steam.code if open else "")
	_client.menu.set_steam_friends(steam.friends(), open, "" if status.is_empty() else _client.message(status))

func _invite_steam_friend(friend: int) -> void:
	_client.menu.set_status(_client.message("steam_invited" if steam.invite(friend) else "steam_lobby_failed"), false)

## Joins by the number of a lobby or by a friend's code.
func _join_steam(id: String) -> void:
	if _client.joining:
		return
	if not steam.start():
		_client.rejoining = false
		_update_steam_menu()
		_client.menu.set_status(_client.message(steam.problem), false)
		return
	var code := FriendCode.tidy(id)
	if code.is_empty() and not SteamLink.valid_lobby(id):
		_client.menu.set_status(_client.message("steam_no_worlds" if id.is_empty() else "steam_lobby_closed"), false)
		return
	_client.joining = true
	_client.stop_discovery()
	_client.guest_target = {"steam": id}
	_client.menu.set_status(_client.message("steam_connecting"), true)
	if code.is_empty():
		steam.start_join(id.to_int())
	else:
		steam.start_code(code)

func _steam_guest_ready(port: int) -> void:
	if steam.role != "guest":
		return
	_client.joining = false
	_client._join_from_creator(SteamLink.LOCAL_ADDRESS, port, steam.destination)

func _steam_failed(reason: String) -> void:
	if _client.quitting:
		return
	if _client.session.server_mode:
		steam_status = reason
		_update_steam_menu()
	else:
		_client.session.close(false)
		_client._disconnected(reason)

func _steam_invited(friend: String, id: int) -> void:
	if is_instance_valid(_client.menu) and _client.menu.page == "network" and not _client.joining:
		_client.menu.address.text = SteamLink.INVITE_PREFIX + str(id)
		_client.menu.set_status(_client.loc("%s зовёт вас в свой мир. Нажмите «Подключиться».", "%s invites you to their world. Press Connect.") % friend, false)
	elif is_instance_valid(_client.hud):
		_client.hud.notify(_client.loc("%s зовёт вас в свой мир через Steam.", "%s invites you to their world on Steam.") % friend)

# The player has already agreed in the Steam window.
func _steam_join_asked(id: int) -> void:
	if is_instance_valid(_client.menu) and _client.menu.page != "lobby" and not _client.joining:
		_client.menu.show_network_page()
		_join_steam(str(id))
	elif is_instance_valid(_client.hud):
		_client.hud.notify(_client.loc("Выйдите в главное меню, чтобы войти в мир друга.", "Leave to the main menu to join your friend's world."))

func _stop_steam() -> void:
	steam.stop()
	steam_status = ""
	_client.pause_view.set_friend_code("")

func _lobby_updated(state: Dictionary) -> void:
	if not is_instance_valid(_client.menu):
		return
	if _client.menu.page != "lobby":
		_client.join_timeout.stop()
		_client.joining = false
	var endpoint := ""
	if bool(state.host) and not _client.session.hosted_server.is_empty():
		var server: Dictionary = _client.session.hosted_server
		endpoint = "%s:%d" % [server.address, server.port]
	_client.menu.show_lobby(state, endpoint)
	if _client.rejoining:
		_client.rejoining = false
		if bool(state.started):
			_enter_lobby_world()

func _enter_lobby_world() -> void:
	if _client.joining or _client.session.lobby_state.is_empty():
		return
	if not _client.session.server_mode and not _client.session.lobby_state.started:
		return
	_client.joining = true
	_client.menu.set_status(_client.loc("Открываем сетевой мир…", "Opening the multiplayer world…"), true)
	if not await _client.cover_opening():
		return
	if _client.session.server_mode:
		if not _client.pending_host.is_empty() and not _client.save_new_world(_client.pending_host):
			_client.stop_opening()
			return
		if not _client.session.confirm_host_start():
			_client._disconnected("unreachable")
			return
		_client.pending_host = {}
	elif _client.session.lobby_state.started:
		_client.session.enter_running_world()
	else:
		_client.stop_opening()
		return
	_client.join_timeout.start(10.0)

func _leave_lobby() -> void:
	_stop_steam()
	_client.session.close(false)
	_client.join_timeout.stop()
	_client.pending_host = {}
	_client.retry_guest = Callable()
	_client.guest_target = {}
	_client.rejoining = false
	_client.joining = false
	_client._refresh_discovery()
