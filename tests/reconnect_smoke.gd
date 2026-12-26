extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const ClientScene = preload("res://Client.tscn")
const LastServer = preload("res://scripts/last_server.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Sim = preload("res://scripts/simulation.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const SILENCE_SECONDS := 9.0

var path := "user://reconnect-%d.json" % Time.get_ticks_usec()
var port := 0
var host: Dictionary

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var probe := PacketPeerUDP.new()
	if not _check(probe.bind(0, "127.0.0.1") == OK, "find a test port"):
		return
	port = probe.get_local_port()
	probe.close()
	if not _records():
		return
	host = _peer("Host")
	if not await _open_world() or not await _crash_and_return() or not await _silence() \
			or not await _full_server() or not await _client_button():
		return
	host.session.close(false)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("RECONNECT_OK immediate return after a crash, replaced connection, 9 seconds of silence, full server and the reconnect button")
	quit(0)

func _records() -> bool:
	LastServer.forget()
	LastServer.remember({"address": "127.0.0.1", "port": port})
	if not _check(LastServer.recall() == {"address": "127.0.0.1", "port": port}, "remember an address"):
		return false
	_write_record({"address": "127.0.0.1", "port": port, "at": 5.0})
	if not _check(LastServer.recall().is_empty(), "ignore a server from another day"):
		return false
	_write_record({"invite": "not an invite", "at": Time.get_unix_time_from_system()})
	if not _check(LastServer.recall().is_empty(), "ignore a damaged record"):
		return false
	LastServer.forget()
	return _check(LastServer.recall().is_empty(), "forget the server")

func _write_record(record: Dictionary) -> void:
	var file := FileAccess.open(LastServer.PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(record))
	file.close()

func _open_world() -> bool:
	if not _check(host.session.host_named("Reconnect", "127.0.0.1", port, "Host", HOST_KEY, {}, path).is_empty()
			and host.session.confirm_host_start(), "open the world"):
		return false
	return await _wait_for(func() -> bool: return not host.id.is_empty(), "the host enters the world")

func _crash_and_return() -> bool:
	var guest := _join("Guest", 1)
	if not await _wait_for(func() -> bool: return not guest.frame.is_empty(), "the guest enters the world"):
		return false
	var player: Dictionary = host.session.simulation.data.players[guest.id]
	player.x = float(player.x) + 1.0
	var place := Sim.position(player)
	_poll(guest, false)
	var started := Time.get_ticks_msec()
	var returned := _join("Returned", 1)
	if not await _wait_for(func() -> bool: return not returned.frame.is_empty(), "the guest returns while the old connection still counts as alive"):
		return false
	if not _check(Time.get_ticks_msec() - started < 3000 and returned.id == guest.id and Sim.position(player) == place
			and host.session.simulation.sessions.size() == 2, "the same character continues at the same place within three seconds"):
		return false
	await create_timer(1.5).timeout
	_poll(guest, true)
	if not await _wait_for(func() -> bool: return not guest.lost.is_empty(), "the old window stops when it wakes up"):
		return false
	returned.frame = {}
	if not await _wait_for(func() -> bool: return not returned.frame.is_empty(), "the new connection keeps playing"):
		return false
	var other := _join("OtherWindow", 1)
	if not await _wait_for(func() -> bool: return "replaced" in returned.feedback and not returned.lost.is_empty() and not other.frame.is_empty(),
			"a working window learns that another one took its place"):
		return false
	var twin := _join("Twin", 0)
	if not await _wait_for(func() -> bool: return "already_online" in twin.feedback, "nobody can take over the host's own character"):
		return false
	twin.session.close()
	other.session.close()
	return await _wait_for(func() -> bool: return host.session.simulation.sessions.size() == 1, "a clean exit frees the place at once")

func _silence() -> bool:
	var guest := _join("Frozen", 1)
	if not await _wait_for(func() -> bool: return not guest.frame.is_empty(), "enter before the freeze"):
		return false
	_poll(guest, false)
	await create_timer(SILENCE_SECONDS).timeout
	guest.frame = {}
	_poll(guest, true)
	if not await _wait_for(func() -> bool: return not guest.frame.is_empty(), "snapshots continue after nine seconds of silence"):
		return false
	await create_timer(1.0).timeout
	if not _check(guest.lost.is_empty() and host.session.simulation.sessions.size() == 2, "a silent guest stays in the world"):
		return false
	guest.session.close()
	return await _wait_for(func() -> bool: return host.session.simulation.sessions.size() == 1, "the guest leaves")

func _full_server() -> bool:
	var guests: Array[Dictionary] = []
	for index in range(1, Network.MAX_GUESTS + 1):
		guests.append(_join("Crowd%d" % index, index))
	if not await _wait_for(func() -> bool: return guests.all(func(guest: Dictionary) -> bool: return not guest.frame.is_empty()),
			"fill the server"):
		return false
	var extra := _join("Extra", 20)
	if not await _wait_for(func() -> bool: return "server_full" in extra.feedback, "tell the extra guest that the server is full"):
		return false
	extra.session.close()
	_poll(guests[0], false)
	var returned := _join("CrowdReturned", 1)
	if not await _wait_for(func() -> bool: return not returned.frame.is_empty(), "a crashed guest returns to a full server"):
		return false
	_poll(guests[0], true)
	for guest: Dictionary in guests + [returned]:
		guest.session.close()
	return await _wait_for(func() -> bool: return host.session.simulation.sessions.size() == 1, "empty the server")

func _client_button() -> bool:
	var guest := _peer("Player")
	var client := ClientScene.instantiate()
	client.bind(guest.session, {"lang": "en", "skip-prologue": true})
	guest.session.get_parent().add_child(client)
	if not _check(not client.menu.rejoin_button.visible, "no button without an interrupted game"):
		return false
	if not _check(client.profiles.remember_draft("network", Profiles.profile({"name": "Rowan"})), "prepare a character"):
		return false
	client._join_from_creator("127.0.0.1", port)
	if not await _wait_for(func() -> bool: return client.menu.page == "lobby", "the first visit stops in the lobby"):
		return false
	client._enter_lobby_world()
	if not await _wait_for(func() -> bool: return not client.frame.is_empty(), "enter through the lobby"):
		return false
	var id: String = client.own_id
	client._watch_link(client.QUIET_LINK_SECONDS)
	if not _check("not responding" in client.hud.toast_label.text, "warn about a silent host"):
		return false
	if not await _wait_for(func() -> bool: return "connection is back" in client.hud.toast_label.text, "report the restored connection"):
		return false
	host.session.close()
	if not await _wait_for(func() -> bool: return is_instance_valid(client.menu), "return to the menu when the host disappears"):
		return false
	if not _check(client.menu.page == "title" and client.menu.rejoin_button.is_visible_in_tree()
			and client.menu.rejoin_button.text == "Reconnect", "offer to reconnect"):
		return false
	var restarted := ClientScene.instantiate()
	restarted.bind(_peer("Restarted").session, {"lang": "en", "skip-prologue": true})
	root.get_node("Restarted").add_child(restarted)
	if not _check(restarted.menu.rejoin_button.visible, "offer to reconnect after the game itself was restarted"):
		return false
	restarted.queue_free()
	host.id = ""
	if not await _open_world():
		return false
	client.menu.rejoin_button.pressed.emit()
	if not await _wait_for(func() -> bool: return not client.frame.is_empty(), "one press returns to the running world"):
		return false
	if not _check(client.own_id == id, "return as the same character"):
		return false
	client._pause_action("menu")
	return _check(not client.menu.rejoin_button.visible and LastServer.recall().is_empty(), "leaving on purpose removes the button")

func _join(label: String, index: int) -> Dictionary:
	var guest := _peer(label)
	guest.session.lobby_updated.connect(func(state: Dictionary) -> void:
		if state.started:
			guest.session.enter_running_world())
	var token := HOST_KEY if index == 0 else ("%02x" % index).repeat(24)
	guest.session.connect_to("127.0.0.1", port, label, token)
	return guest

func _peer(label: String) -> Dictionary:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	var peer := {"session": session, "api": api, "id": "", "frame": {}, "feedback": [], "lost": ""}
	session.welcomed.connect(func(id: String, _seed: int) -> void: peer.id = id)
	session.snapshot_received.connect(func(frame: Dictionary) -> void: peer.frame = frame)
	session.feedback.connect(func(code: String) -> void: peer.feedback.append(code))
	session.disconnected.connect(func(reason: String) -> void: peer.lost = reason)
	return peer

# A branch without its own multiplayer API is never polled, just like a frozen or crashed game.
func _poll(peer: Dictionary, enabled: bool) -> void:
	set_multiplayer(peer.api if enabled else null, peer.session.get_parent().get_path())

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 9000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("RECONNECT_FAILED ", description)
		quit(1)
	return okay
