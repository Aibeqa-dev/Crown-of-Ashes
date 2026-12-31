extends "res://tests/checks_strict.gd"

## Plays through a stand-in for Steam: two accounts in one process with a late and lossy connection.
## The real Steam client and the GodotSteam library are not involved.

const Network = preload("res://scripts/network_system.gd")
const SteamLink = preload("res://scripts/steam_link.gd")
const FriendCode = preload("res://scripts/friend_code.gd")
const LastServer = preload("res://scripts/last_server.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const ClientScene = preload("res://Client.tscn")
const HOST := 76561198000000001
const GUEST := 76561198000000002
const STRANGER := 76561198000000003
const FRIEND := 76561198000000004
const LOBBY := 109775240000000001

## All players of this check share one folder, so the third one keeps the profile in memory.
class OwnProfiles extends Profiles:
	var guest := {}

	func saved_guest(_world_id: String) -> Dictionary:
		return guest

	func guest_for(_world_id: String, _title: String, character: Dictionary) -> Dictionary:
		if guest.is_empty():
			guest = login_details(profile(character), new_token())
		return guest

class Account extends RefCounted:
	signal lobby_created(connect: int, lobby_id: int)
	signal lobby_joined(lobby: int, permissions: int, locked: bool, response: int)
	signal lobby_chat_update(lobby_id: int, changed_id: int, making_change_id: int, chat_state: int)
	signal lobby_invite(inviter: int, lobby: int, game: int)
	signal join_requested(lobby_id: int, steam_id: int)
	signal network_messages_session_request(remote_steam_id: int)

	var id := 0
	var world: Dictionary
	var status := 0
	var events: Array[Callable] = []
	var inbox: Array[Dictionary] = []
	var accepted := {}

	func _init(own_id: int, shared: Dictionary) -> void:
		id = own_id
		world = shared
		world.accounts[id] = self

	func steamInitEx(app: int, _embed: bool) -> Dictionary:
		world.app = app
		return {"status": status, "verbal": "stand-in"}

	func initRelayNetworkAccess() -> void:
		pass

	func getSteamID() -> int:
		return id

	func run_callbacks() -> void:
		var due := events
		events = []
		for event in due:
			event.call()

	func createLobby(_type: int, limit: int) -> void:
		world.lobbies[LOBBY] = {"members": [id], "data": {}, "limit": limit}
		events.append(func() -> void: lobby_created.emit(1, LOBBY))
		events.append(func() -> void: lobby_joined.emit(LOBBY, 0, false, 1))

	func joinLobby(lobby: int) -> void:
		var room: Dictionary = world.lobbies.get(lobby, {})
		var answer := 2 if room.is_empty() else 4 if room.members.size() >= room.limit else 1
		if answer == 1:
			room.members.append(id)
			for member: int in room.members:
				if member != id:
					world.accounts[member].events.append(world.accounts[member].lobby_chat_update.emit.bind(lobby, id, id, 1))
		events.append(func() -> void: lobby_joined.emit(lobby, 0, false, answer))

	func leaveLobby(lobby: int) -> void:
		var room: Dictionary = world.lobbies.get(lobby, {})
		if room.is_empty():
			return
		room.members.erase(id)
		if room.members.is_empty():
			world.lobbies.erase(lobby)

	func setLobbyData(lobby: int, key: String, value: String) -> bool:
		world.lobbies[lobby].data[key] = value
		return true

	func getLobbyData(lobby: int, key: String) -> String:
		return world.lobbies.get(lobby, {"data": {}}).data.get(key, "")

	func requestLobbyData(_lobby: int) -> bool:
		return true

	func getNumLobbyMembers(lobby: int) -> int:
		return world.lobbies.get(lobby, {"members": []}).members.size()

	func getLobbyMemberByIndex(lobby: int, index: int) -> int:
		return world.lobbies[lobby].members[index]

	func inviteUserToLobby(lobby: int, friend: int) -> bool:
		world.accounts[friend].events.append(world.accounts[friend].lobby_invite.emit.bind(id, lobby, world.app))
		return true

	func getFriendCount(_flags: int) -> int:
		return world.accounts.size() - 1

	func getFriendByIndex(index: int, _flags: int) -> int:
		return world.accounts.keys().filter(func(other: int) -> bool: return other != id)[index]

	func getFriendPersonaState(_friend: int) -> int:
		return 1

	func getFriendPersonaName(friend: int) -> String:
		return "Friend %d" % (friend % 10)

	func getFriendGamePlayed(friend: int) -> Dictionary:
		for lobby: int in world.lobbies:
			if friend in world.lobbies[lobby].members:
				return {"id": world.app, "lobby": lobby}
		return {}

	func acceptSessionWithUser(other: int) -> bool:
		accepted[other] = true
		return true

	func closeSessionWithUser(other: int) -> bool:
		accepted.erase(other)
		return true

	func sendMessageToUser(other: int, data: PackedByteArray, _flags: int, _channel: int) -> int:
		accepted[other] = true
		var target: Account = world.accounts[other]
		if not target.accepted.has(id):
			target.events.append(target.network_messages_session_request.emit.bind(id))
		world.sent += 1
		if world.random.randf() >= world.loss:
			target.inbox.append({"payload": data, "identity": "steamid:%d" % id, "from": id,
				"at": Time.get_ticks_msec() + 40 + world.random.randi() % 30})
		return 1

	func receiveMessagesOnChannel(_channel: int, limit: int) -> Array:
		var ready: Array = []
		for message in inbox.duplicate():
			if ready.size() < limit and message.at <= Time.get_ticks_msec() and accepted.has(message.from):
				ready.append(message)
				inbox.erase(message)
		return ready

var shared := {"accounts": {}, "lobbies": {}, "app": 0, "sent": 0, "loss": 0.05, "random": RandomNumberGenerator.new()}
var host: Node
var guest: Node

func _run() -> void:
	shared.random.seed = 5
	if not _free_names() or not _codes() or not _records() or not await _missing_steam():
		return
	host = _player("Host", HOST)
	guest = _player("Guest", GUEST)
	if not await _open() or not await _join() or not await _stranger() or not await _guesser() or not await _friend_with_code() or not await _crash_and_return() or not await _closed():
		return
	print("STEAM_LINK_OK lobby, friends list, invitation, entry through a lossy link, stranger, entry and return by a friend code, return after a crash and a closed world")
	quit(0)

## The library exists only on Windows. A constant or variable named like one of its classes stops the script there, and the game closes after the opening film.
func _free_names() -> bool:
	var taken := RegEx.create_from_string("(?m)^\\s*(?:@\\w+(?:\\(.*?\\))?\\s+)*(?:static\\s+)?(?:const|var|class|enum|signal|class_name|func)\\s+(?:Steam|SteamProjectSettings)\\b")
	if not _check(taken.search("\tconst Steam = 1") != null and taken.search("const SteamLink = 1") == null, "notice a taken name"):
		return false
	for folder in ["res://scripts", "res://GraphicsOverhaul"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and not _check(taken.search(FileAccess.get_file_as_string(folder.path_join(file))) == null, "%s keeps the names of the Steam library free" % file):
				return false
	return true

func _codes() -> bool:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	for _index in 300:
		var id := FriendCode.PERSON + maxi(1, random.randi())
		var secret := random.randi_range(0, FriendCode.SECRETS - 1)
		var code := FriendCode.make(id, secret)
		if not _check(code.length() == 11 and FriendCode.read(code) == {"steam_id": id, "secret": secret}, "read back the code %s" % code):
			return false
		var spot := random.randi_range(0, 10)
		if spot == FriendCode.GROUP:
			continue
		var typo := code
		typo[spot] = FriendCode.SIGNS[(FriendCode.SIGNS.find(code[spot]) + random.randi_range(1, 31)) % 32]
		if not _check(FriendCode.resembles(typo) and FriendCode.read(typo).is_empty(), "notice the mistake in %s, typed as %s" % [code, typo]):
			return false
	var sample := FriendCode.make(HOST, 1)
	var sloppy := " %s " % sample.replace("-", "").to_lower().replace("0", "o").replace("1", "l")
	if not _check(FriendCode.tidy(sloppy) == sample, "forgive small letters, look-alikes and a missing dash"):
		return false
	for address in ["", "192.168.0.12", "10.0.0.1", "10.0.0.1:5", "localhost", "my-server.net", "gaming-pc10", str(LOBBY)]:
		if not _check(not FriendCode.resembles(address), "'%s' is not a code" % address):
			return false
	return _check(FriendCode.make(0, 1).is_empty() and FriendCode.make(HOST, FriendCode.SECRETS).is_empty(), "no code without an account")

func _records() -> bool:
	var code := FriendCode.make(HOST, 7)
	LastServer.remember({"steam": code})
	if not _check(LastServer.recall() == {"steam": code}, "remember the friend code"):
		return false
	LastServer.remember({"steam": str(LOBBY)})
	if not _check(LastServer.recall() == {"steam": str(LOBBY)}, "remember the lobby without losing digits"):
		return false
	LastServer.forget()
	for value in ["", "12", "109775240000000001x", "-109775240000000001", "99999999999999999999"]:
		if not _check(not SteamLink.valid_lobby(value), "refuse the lobby number '%s'" % value):
			return false
	return true

func _missing_steam() -> bool:
	var link := SteamLink.new()
	root.add_child(link)
	link.api = Account.new(1, shared)
	link.api.status = 2
	var okay := _check(not link.start() and link.problem == "steam_not_running", "explain that Steam is not running")
	link.free()
	shared.accounts.clear()
	return okay

func _open() -> bool:
	var probe := PacketPeerUDP.new()
	probe.bind(0, "127.0.0.1")
	var port := probe.get_local_port()
	probe.close()
	host.links.steam.start()
	guest.links.steam.start()
	guest.menu.show_network_page()
	host.links._reserve_server("Steam world", "", port, "")
	if not await _until(func() -> bool: return host.links.steam.lobby == LOBBY, "the host opens a lobby"):
		return false
	if not _check(shared.app == 480 and shared.lobbies[LOBBY].limit == 9, "Spacewar with room for the host and 8 guests"):
		return false
	if not await _until(func() -> bool: return host.menu.lobby_steam_row.visible and guest.menu.steam_worlds.size() == 1, "both see each other"):
		return false
	host.menu.lobby_steam_friends.select(0)
	host.links._invite_steam_friend(int(host.menu.lobby_steam_friends.get_selected_metadata()))
	return await _until(func() -> bool: return guest.menu.address.text == "steam:%d" % LOBBY, "the invitation arrives")

func _join() -> bool:
	guest.menu._submit_direct()
	if not await _until(func() -> bool: return host.session.lobby_state.get("rows", []).size() == 2 and guest.menu.page == "lobby", "the guest reaches the lobby"):
		return false
	host.links._enter_lobby_world()
	return await _until(func() -> bool: return not guest.frame.is_empty() and not host.frame.is_empty(), "both enter the world")

func _stranger() -> bool:
	var intruder := Account.new(STRANGER, shared)
	intruder.sendMessageToUser(HOST, PackedByteArray([1, 2, 3, 4, 5]), 0, 0)
	await create_timer(0.5).timeout
	if not _check(not host.links.steam._guests.has(STRANGER) and not host.links.steam.api.accepted.has(STRANGER), "ignore whoever is not in the lobby"):
		return false
	shared.accounts.erase(STRANGER)
	return true

## Guessing the secret is cut off after a few tries.
func _guesser() -> bool:
	var secret: int = FriendCode.read(host.links.steam.code).secret
	var intruder := Account.new(STRANGER, shared)
	var link: Node = host.links.steam
	shared.loss = 0.0
	for guess in SteamLink.WRONG_PASSES + 3:
		var wrong := PackedByteArray([9, 9, 9, guess]) + SteamLink._pass_of((secret + 1 + guess) % FriendCode.SECRETS)
		intruder.sendMessageToUser(HOST, wrong, 0, 0)
		await create_timer(0.2).timeout
	var tried: int = link._wrong_passes.get(STRANGER, {}).size()
	intruder.sendMessageToUser(HOST, PackedByteArray([8, 8, 8, 8]) + SteamLink._pass_of(secret), 0, 0)
	await create_timer(0.3).timeout
	shared.loss = 0.05
	var okay := _check(tried == SteamLink.WRONG_PASSES and not link._guests.has(STRANGER) and not link.api.accepted.has(STRANGER),
		"stop listening after %d wrong codes, heard %d" % [SteamLink.WRONG_PASSES, tried])
	shared.accounts.erase(STRANGER)
	return okay

## The friend is not in the Steam lobby. Typing the code into the address field is enough.
func _friend_with_code() -> bool:
	var code: String = host.links.steam.code
	if not _check(host.pause_view.friend_code == code and guest.pause_view.friend_code.is_empty(), "only the host finds the code in the game menu"):
		return false
	var friend := _player("Friend", FRIEND)
	var own := OwnProfiles.new()
	friend.profiles = own
	friend.menu.show_network_page()
	var typo := code.left(-1) + ("0" if code[-1] != "0" else "2")
	friend.menu.address.text = typo
	friend.menu._submit_direct()
	if not _check(not friend.joining and friend.menu.status.text == friend.message("steam_bad_code"), "point out a mistyped code at once"):
		return false
	friend.menu.address.text = code.to_lower()
	friend.menu._submit_direct()
	if not await _until(func() -> bool: return friend.menu.page == "lobby" and friend.menu.lobby_enter.visible, "the code leads into the lobby of the running world"):
		return false
	friend.links._enter_lobby_world()
	if not await _until(func() -> bool: return not friend.frame.is_empty(), "the friend enters the world"):
		return false
	if not _check(not FRIEND in shared.lobbies[LOBBY].members and LastServer.recall() == {"steam": code}, "come in without the Steam lobby and remember the code") \
			or not _check(friend.own_id != guest.own_id and host.session.simulation.sessions.size() == 3, "three people play together"):
		return false
	var hero: String = friend.own_id
	# The game was cut off and starts again.
	friend.session.close(false)
	friend.links._stop_steam()
	friend.get_parent().free()
	friend = _player("Friend again", FRIEND)
	friend.profiles = own
	friend._rejoin()
	if not await _until(func() -> bool: return not friend.frame.is_empty(), "return by the same code") \
			or not _check(friend.own_id == hero, "the same hero returns by the code"):
		return false
	# The goodbye has to get through, or the host waits for the friend for half a minute.
	shared.loss = 0.0
	friend.session.close(false)
	await create_timer(0.5).timeout
	shared.loss = 0.05
	friend.links._stop_steam()
	friend.get_parent().free()
	LastServer.remember({"steam": str(LOBBY)})
	return await _until(func() -> bool: return host.session.simulation.sessions.size() == 2, "the host notices that the friend has left")

func _crash_and_return() -> bool:
	var hero: String = guest.own_id
	if not _check(LastServer.recall() == {"steam": str(LOBBY)}, "remember where the guest played"):
		return false
	# A crash says no goodbye: the program and its sockets just stop.
	var crashed := guest.get_parent()
	crashed.process_mode = Node.PROCESS_MODE_DISABLED
	guest.links.steam.process_mode = Node.PROCESS_MODE_DISABLED
	shared.accounts[GUEST].inbox.clear()
	set_multiplayer(null, crashed.get_path())
	guest = _player("Returned", GUEST)
	guest._rejoin()
	return await _until(func() -> bool: return not guest.frame.is_empty(), "the guest returns") \
		and _check(guest.own_id == hero and host.session.simulation.sessions.size() == 2, "the same hero continues")

func _closed() -> bool:
	var code: String = host.links.steam.code
	guest.session.close()
	guest.show_menu()
	host.session.close(false)
	host.show_menu()
	if not _check(host.links.steam.code.is_empty() and host.pause_view.friend_code.is_empty() and not code.is_empty(), "the code ends with the world"):
		return false
	if not _check(shared.lobbies.is_empty() or not HOST in shared.lobbies[LOBBY].members, "the host leaves the lobby"):
		return false
	shared.lobbies.clear()
	guest.menu.show_network_page()
	guest.links._join_steam(str(LOBBY))
	return await _until(func() -> bool: return not guest.joining and guest.menu.status.text == guest.message("steam_lobby_closed"), "explain that the world is closed")

func _player(label: String, id: int) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	var client := ClientScene.instantiate()
	client.links.steam.api = Account.new(id, shared)
	client.bind(session, {"lang": "en"})
	branch.add_child(client)
	client.profiles.remember_draft("network", Profiles.profile({"name": "Rowan"}))
	return client

func _until(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)
