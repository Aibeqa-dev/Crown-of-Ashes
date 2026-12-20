extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const Discovery = preload("res://scripts/lan_discovery.gd")
const Appearance = preload("res://art/character_sprites.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const HOST_LOOK := {"gender": 1, "build": 82, "skin": 3, "hair_style": 2, "hair_color": 5}
const GUEST_LOOK := {"gender": 0, "build": 16, "skin": 4, "hair_style": 4, "hair_color": 3}

var host: Node
var guest: Node
var host_id := ""
var guest_id := ""
var host_frame := {}
var guest_frame := {}
var discovered: Array = []
var guest_feedback := ""
var resolved_id := ""
var resolved_title := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var port := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
	if not _check(port > 0 and port <= 65535 and port != Discovery.PORT, "provide a free UDP port with -- --port=N"):
		return
	var save_file := "user://character-network-qa-%d.json" % Time.get_ticks_usec()
	host = _session("Host")
	guest = _session("Guest")
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest.welcomed.connect(func(id: String, _seed: int) -> void: guest_id = id)
	host.snapshot_received.connect(func(frame: Dictionary) -> void: host_frame = frame)
	guest.snapshot_received.connect(func(frame: Dictionary) -> void: guest_frame = frame)
	guest.servers_changed.connect(func(servers: Array) -> void: discovered = servers)
	guest.feedback.connect(func(message: String) -> void: guest_feedback = message)
	if not _check(host.host_named("Мир друзей", "0.0.0.1", port, "Алёна", HOST_KEY, HOST_LOOK, save_file) == "invalid_bind_address",
			"reject an address outside the local interface list"):
		return
	if not _check(host.host_named("Мир друзей", "127.0.0.1", port, "Алёна", HOST_KEY, HOST_LOOK, save_file).is_empty(),
			"create a named host on the chosen IPv4 address"):
		return
	if not _check(guest.host_named("Занятый порт", "127.0.0.1", port, "Виктор", GUEST_KEY, GUEST_LOOK, save_file) == "local_port_in_use",
			"report an occupied ENet port"):
		return
	guest.start_discovery()
	await create_timer(0.18).timeout
	var server: Dictionary = host.hosted_server
	if not _check(host_id.is_empty() and host_frame.is_empty() and discovered.is_empty(), "hold the world and announcements until host confirmation"):
		return
	if not _check(server.name == "Мир друзей" and server.address == "127.0.0.1" and server.port == port,
			"offer a copyable named host endpoint"):
		return
	if not _check(guest.connect_to(server.address, server.port, "Ярослав", GUEST_KEY, GUEST_LOOK) == OK,
			"contact the named endpoint before host confirmation"):
		return
	if not await _wait_for(func() -> bool: return guest_feedback == "host_not_ready", "refuse player admission before host confirmation"):
		return
	guest.close()
	guest_feedback = ""
	if not _check(host.confirm_host_start() and not host.confirm_host_start(), "confirm the hosted world once"):
		return
	if not await _wait_for(func() -> bool: return not discovered.is_empty() and not host_id.is_empty(), "discover the started game"):
		return
	if not _check(discovered[0] == server, "publish identical title, endpoint and world ID"):
		return
	var resolver := func(world_id: String, title: String) -> Dictionary:
		resolved_id = world_id
		resolved_title = title
		return {"name": "Ярослав", "token": GUEST_KEY, "appearance": GUEST_LOOK}
	if not _check(guest.connect_to(server.address, server.port, "Черновик", GUEST_KEY, {}, resolver) == OK, "connect a second client by advertised address"):
		return
	if not await _wait_for(func() -> bool:
			return not guest_id.is_empty() and host_frame.get("players", {}).has(guest_id) and guest_frame.get("players", {}).has(host_id),
			"exchange both characters through ENet (%s)" % guest_feedback):
		return
	if not _check(resolved_id == server.world_id and resolved_title == server.name and guest.world_id == host.world_id,
			"resolve the saved character against the server world ID before login"):
		return
	for frame in [host_frame, guest_frame]:
		if not _check(_character_matches(frame, host_id, "Алёна", HOST_LOOK) and _character_matches(frame, guest_id, "Ярослав", GUEST_LOOK),
				"both clients receive both chosen appearances and entered names"):
			return
	var saved_id := host_id
	var world_id: String = server.world_id
	guest.close()
	guest.stop_discovery()
	host.close()
	host_id = ""
	host_frame.clear()
	if not _check(host.host_solo("Другой ввод", HOST_KEY, GUEST_LOOK, save_file).is_empty(), "reopen the saved world offline"):
		return
	if not await _wait_for(func() -> bool: return not host_id.is_empty() and host_frame.get("players", {}).has(host_id), "reload the local player's snapshot"):
		return
	if not _check(host.hosted_server.is_empty() and host.world_id == world_id and host_id == saved_id
			and _character_matches(host_frame, host_id, "Алёна", HOST_LOOK), "persist profile appearance and ID when reopening offline"):
		return
	host.close()
	host_id = ""
	guest_id = ""
	if not _check(host.host_named("Автоматический адрес", "", port, "Алёна", HOST_KEY, HOST_LOOK, save_file).is_empty(),
			"open the host with automatic bind selection"):
		return
	var automatic: Dictionary = host.hosted_server
	if not _check(host.local_ipv4_addresses().has(automatic.address) and host.confirm_host_start(),
			"announce a usable local IPv4 address for automatic binding"):
		return
	if not _check(guest.connect_to(automatic.address, automatic.port, "Ярослав", GUEST_KEY, GUEST_LOOK) == OK,
			"connect directly using the automatically selected IPv4 address"):
		return
	if not await _wait_for(func() -> bool: return not guest_id.is_empty(), "log in on the automatic bind endpoint"):
		return
	guest.close()
	host.close()
	print("CHARACTER_NETWORK_OK confirmation, LAN listing, occupied port, Cyrillic, appearance, per-world resolver, reload and automatic IPv4")
	quit(0)

func _session(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	return session

func _character_matches(frame: Dictionary, id: String, name: String, look: Dictionary) -> bool:
	var model: Dictionary = frame.get("players", {}).get(id, {})
	return model.get("name") == name and model.get("appearance") == Appearance.normalized(look) and model.get("clothing") == ""

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("CHARACTER_NETWORK_FAILED ", description)
		quit(1)
	return okay
