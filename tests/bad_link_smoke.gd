extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Network = preload("res://scripts/network_system.gd")
const SnapshotStream = preload("res://scripts/snapshot_stream.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Tunnel = preload("res://scripts/porthole_tunnel.gd")
const ClientScene = preload("res://Client.tscn")
const Profiles = preload("res://scripts/character_profiles.gd")
const Trail = preload("res://scripts/actor_trail_3d.gd")
const World = preload("res://scripts/world_system.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const WATCH_SECONDS := 8.0

## Passes packets between the guest and the host like a distant relay: late, uneven and with losses.
class Relay extends RefCounted:
	var server := UDPServer.new()
	var guest: PacketPeerUDP
	var host := PacketPeerUDP.new()
	var random := RandomNumberGenerator.new()
	var delay := 60.0
	var jitter := 30.0
	var loss := 0.05
	var waiting: Array[Dictionary] = []
	var bytes_down := 0

	func open(host_port: int) -> int:
		random.seed = 7
		server.listen(0, "127.0.0.1")
		host.connect_to_host("127.0.0.1", host_port)
		return server.get_local_port()

	func poll() -> void:
		server.poll()
		if server.is_connection_available():
			guest = server.take_connection()
		if guest == null:
			return
		while guest.get_available_packet_count() > 0:
			_take(host, guest.get_packet())
		while host.get_available_packet_count() > 0:
			var packet := host.get_packet()
			bytes_down += packet.size()
			_take(guest, packet)
		var now := Time.get_ticks_msec()
		for entry in waiting.duplicate():
			if entry.at <= now:
				entry.to.put_packet(entry.packet)
				waiting.erase(entry)

	func _take(to: PacketPeerUDP, packet: PackedByteArray) -> void:
		if random.randf() >= loss:
			waiting.append({"to": to, "packet": packet, "at": Time.get_ticks_msec() + delay + random.randf() * jitter})

var path := "user://bad-link-%d.json" % Time.get_ticks_usec()
var relay := Relay.new()
var host: Dictionary
var guest: Dictionary

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not _stream() or not _lost_updates() or not _hostile_updates() or not _tunnel_route() or not _led_trail():
		return
	if not await _connect() or not await _steady_frames() or not await _own_hero():
		return
	guest.session.close()
	if not await _client_hero():
		return
	host.session.close(false)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("BAD_LINK_OK changes, lost and damaged updates, steady snapshots with losses, own hero without delay in the session and the client, Porthole route")
	quit(0)

func _stream() -> bool:
	var before := {"a": {"x": 1.0, "y": 2, "list": [1, 2]}, "b": {"x": 1}, "same": {"deep": {"n": 5}}, "type": 1}
	var after := {"a": {"x": 1.5, "y": 2, "list": [1, 3], "new": {}}, "c": {"x": 9}, "same": {"deep": {"n": 5}}, "type": 1.0}
	var copy := before.duplicate(true)
	var patch := SnapshotStream.Patch.between(before, after)
	if not _check(not "same" in str(patch), "leave out what did not change"):
		return false
	var restored := SnapshotStream.Patch.apply(before, bytes_to_var(var_to_bytes(patch)))
	if not _check(restored == after and typeof(restored.type) == TYPE_FLOAT and before == copy, "restore the changes"):
		return false
	return _check(SnapshotStream.Patch.between(after, after.duplicate(true)).is_empty(), "no changes")

func _lost_updates() -> bool:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var sender := SnapshotStream.Sender.new()
	var receiver := SnapshotStream.Receiver.new()
	var live := {"actors": {}, "clock": 0.0}
	for index in 60:
		live.actors["n%d" % index] = {"x": random.randf(), "y": random.randf(), "name": "Actor %d" % index}
	var late: Array[Dictionary] = []
	var received := 0
	for turn in 400:
		live.clock += 0.16
		live.actors["n%d" % random.randi_range(0, 59)] = {"x": random.randf(), "name": "Changed"}
		live.actors.erase("n%d" % random.randi_range(0, 59))
		if turn % 100 == 50:
			for index in 60:
				live.actors["n%d" % index] = {"noise": random.randi(), "more": random.randf(), "text": str(random.randi()).sha256_text()}
		var update := sender.pack(live)
		update.expected = live.duplicate(true)
		late.append(update)
		# Reliable updates always arrive. The rest are lost or overtake each other.
		while late.size() > 3 or (late.size() > 0 and random.randf() < 0.4):
			var next: Dictionary = late.pop_at(random.randi_range(0, late.size() - 1))
			if not next.reliable and random.randf() < 0.3:
				continue
			var frame := receiver.restore(next.serial, next.bytes)
			if frame.is_empty():
				continue
			received += 1
			if not _check(frame == next.expected, "restore update %d" % next.serial):
				return false
			if random.randf() < 0.7:
				sender.confirm(next.serial)
	return _check(received > 150 and receiver.frames.size() < 60 and sender.pending.size() <= SnapshotStream.HISTORY,
		"keep going through losses: %d updates" % received)

func _hostile_updates() -> bool:
	var receiver := SnapshotStream.Receiver.new()
	var orphan := var_to_bytes([3, {}]).compress(FileAccess.COMPRESSION_DEFLATE)
	var odd := var_to_bytes(["x"]).compress(FileAccess.COMPRESSION_DEFLATE)
	for bytes: PackedByteArray in [PackedByteArray(), PackedByteArray([1, 2, 3]), orphan, odd]:
		if not _check(receiver.restore(5, bytes).is_empty() and receiver.latest == 0, "ignore a damaged update"):
			return false
	for part: Array in [[1, -1, 2], [1, 2, 2], [1, 0, 0], [1, 0, 1000]]:
		if not _check(receiver.gather(part[0], part[1], part[2], PackedByteArray([1])).is_empty(), "ignore a wrong part"):
			return false
	receiver.gather(2, 0, 2, PackedByteArray([1]))
	receiver.gather(1, 0, 2, PackedByteArray([8]))
	return _check(receiver.gather(2, 1, 2, PackedByteArray([2])) == PackedByteArray([1, 2]), "gather parts that overtake each other")

func _tunnel_route() -> bool:
	var tunnel := Tunnel.new()
	tunnel._handle_event('{"event":"link","steam_id":"1","connecting":false,"relayed":true}')
	if not _check(tunnel.relayed, "notice a relay"):
		return false
	tunnel._handle_event('{"event":"link","steam_id":"1","connecting":false,"relayed":false}')
	var direct := not tunnel.relayed
	tunnel.free()
	return _check(direct, "notice a direct connection")

func _led_trail() -> bool:
	var trail := Trail.new()
	trail.reset(Vector2.ZERO)
	var at := Vector2.ZERO
	for tick in 60:
		trail.lead(Vector2(tick + 1, 0.0) * Sim.RUN_SPEED / 60.0)
		if tick % 10 == 0:
			trail.push(at - Vector2.ONE)
		at = trail.advance(at, 1.0 / 60.0, 0.2)
	if not _check(at.x > Sim.RUN_SPEED - 0.3 and at.y == 0.0 and trail.moving() and absf(trail.pace - Sim.RUN_SPEED) < 0.2, "the avatar keeps to the led point: %s" % at):
		return false
	for _tick in 60:
		at = trail.advance(at, 1.0 / 60.0, 0.2)
	return _check(not trail.moving() and at.distance_to(Vector2(Sim.RUN_SPEED, 0.0)) < 0.01, "the avatar stops")

func _connect() -> bool:
	var probe := PacketPeerUDP.new()
	if not _check(probe.bind(0, "127.0.0.1") == OK, "find a test port"):
		return false
	var port := probe.get_local_port()
	probe.close()
	host = _peer("Host")
	guest = _peer("Guest")
	process_frame.connect(relay.poll)
	if not _check(host.session.host_named("Bad link", "127.0.0.1", port, "Host", HOST_KEY, {}, path).is_empty()
			and host.session.confirm_host_start(), "open the world"):
		return false
	guest.session.lobby_updated.connect(func(state: Dictionary) -> void:
		if state.started:
			guest.session.enter_running_world())
	guest.session.connect_to("127.0.0.1", relay.open(port), "Guest", GUEST_KEY)
	return await _wait_for(func() -> bool: return not guest.frame.is_empty(), "enter through a poor connection")

func _steady_frames() -> bool:
	await create_timer(1.0).timeout
	guest.times.clear()
	relay.bytes_down = 0
	await create_timer(WATCH_SECONDS).timeout
	var worst := 0
	for index in range(1, guest.times.size()):
		worst = maxi(worst, guest.times[index] - guest.times[index - 1])
	var rate: float = guest.times.size() / WATCH_SECONDS
	print("snapshots/s %.2f, worst pause %d ms, %.1f KB/s, ping %d ms" % [rate, worst, relay.bytes_down / 1024.0 / WATCH_SECONDS, guest.session.ping_ms()])
	return _check(rate > 5.0 and worst < 700 and guest.session.ping_ms() > 90, "steady snapshots with 5 % of packets lost")

func _own_hero() -> bool:
	var sim: RefCounted = host.session.simulation
	var record: Dictionary = sim.data.players[guest.id]
	var prediction := Prediction.new()
	prediction.setup(World.new(int(sim.data.seed), int(sim.data.layout)))
	guest.session.snapshot_received.connect(func(frame: Dictionary) -> void: prediction.observe(frame, frame.players[guest.id]))
	if not await _wait_for(func() -> bool: return prediction.active, "learn the hero's position"):
		return false
	var direction := Vector2.ZERO
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var clear := true
		for step in range(0, 32):
			var place: Vector2 = sim.position(record) + way * step * Obstacles.STEP
			var next := place + way * Obstacles.STEP
			clear = clear and sim.can_move(next, true) and Obstacles.around(place, next, sim._obstacle_radius, [] as Array[Vector3]) == next
		if clear:
			direction = way
			break
	if not _check(direction != Vector2.ZERO, "find open ground"):
		return false
	var origin := prediction.position
	var largest := 0.0
	var early := 0.0
	var gap := 0.0
	for tick in 90:
		await physics_frame
		if tick % 4 == 0:
			prediction.sent(guest.session.send_move(direction, false, false), direction, false, false)
		var previous := prediction.position
		prediction.advance(1.0 / Engine.physics_ticks_per_second)
		largest = maxf(largest, previous.distance_to(prediction.position))
		if tick == 5:
			early = origin.distance_to(prediction.position)
			gap = origin.distance_to(sim.position(record))
	print("after 6 ticks: guest sees %.2f, host has %.2f; largest step %.2f" % [early, gap, largest])
	if not _check(early > 0.15 and gap < 0.05, "the hero starts before the host answers"):
		return false
	for tick in 90:
		await physics_frame
		if tick % 4 == 0:
			prediction.sent(guest.session.send_move(Vector2.ZERO, false, false), Vector2.ZERO, false, false)
		prediction.advance(1.0 / Engine.physics_ticks_per_second)
	var stopped := Prediction.new()
	stopped.setup(World.new(int(sim.data.seed), int(sim.data.layout)))
	stopped.observe(guest.frame, guest.frame.players[guest.id])
	stopped.sent(1, direction * -1.0, false, false)
	var left := stopped.position
	for _tick in 300:
		stopped.advance(1.0 / 60.0)
	if not _check(left.distance_to(stopped.position) < 3.5, "the hero stops when the host is silent"):
		return false
	var miss: float = prediction.position.distance_to(sim.position(record))
	return _check(miss < 0.02 and origin.distance_to(prediction.position) > 2.0, "the guest and the host agree: %.3f apart" % miss)

# The same through the real client: a pressed key moves the avatar at once, and it never jumps back.
func _client_hero() -> bool:
	process_frame.disconnect(relay.poll)
	relay = Relay.new()
	process_frame.connect(relay.poll)
	var player := _peer("Player")
	var client := ClientScene.instantiate()
	client.bind(player.session, {"lang": "en", "skip-prologue": true})
	player.session.get_parent().add_child(client)
	if not _check(client.profiles.remember_draft("network", Profiles.profile({"name": "Rowan"})), "prepare a character"):
		return false
	client._join_from_creator("127.0.0.1", relay.open(int(host.session.hosted_server.port)))
	if not await _wait_for(func() -> bool: return is_instance_valid(client.menu) and client.menu.page == "lobby", "reach the lobby"):
		return false
	client._enter_lobby_world()
	if not await _wait_for(func() -> bool: return not client.frame.is_empty(), "the client enters"):
		return false
	await create_timer(1.0).timeout
	if not client.panel.is_empty():
		client.toggle_panel(client.panel)
	var sim: RefCounted = host.session.simulation
	var record: Dictionary = sim.data.players[client.own_id]
	var avatar: Node3D = client.view._entities["players:" + client.own_id].node
	var start := Vector2(avatar.position.x, avatar.position.z)
	var hosted: Vector2 = sim.position(record)
	var answered := 0
	var began := Time.get_ticks_msec()
	var keys: Array[Key] = [KEY_RIGHT, KEY_LEFT, KEY_DOWN, KEY_UP]
	for key in keys:
		_press(key, true)
		began = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 600 and start.distance_to(Vector2(avatar.position.x, avatar.position.z)) < 0.05:
			await process_frame
		answered = Time.get_ticks_msec() - began
		if answered < 600:
			break
		_press(key, false)
	var ahead := start.distance_to(Vector2(avatar.position.x, avatar.position.z))
	var host_moved := hosted.distance_to(sim.position(record))
	var previous := Vector2(avatar.position.x, avatar.position.z)
	var way := (previous - start).normalized()
	var back := 0.0
	began = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 1200:
		await process_frame
		var at := Vector2(avatar.position.x, avatar.position.z)
		back = maxf(back, (previous - at).dot(way))
		previous = at
	for key in keys:
		_press(key, false)
	await create_timer(1.0).timeout
	var miss := Vector2(avatar.position.x, avatar.position.z).distance_to(sim.position(record))
	print("client: avatar moved after %d ms, host had moved %.2f of %.2f; largest step back %.3f; %.3f apart at rest" % [answered, host_moved, ahead, back, miss])
	if not _check(answered < 100 and host_moved < ahead, "the avatar follows the key at once"):
		return false
	if not _check(back < 0.05 and miss < 0.05, "the avatar walks smoothly to the host's position"):
		return false
	if not _check("ping" in client._link_summary(), "show the ping"):
		return false
	client.session.close()
	client.queue_free()
	return true

func _press(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)

func _peer(label: String) -> Dictionary:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	var peer := {"session": session, "id": "", "frame": {}, "times": []}
	session.welcomed.connect(func(id: String, _seed: int) -> void: peer.id = id)
	session.snapshot_received.connect(func(frame: Dictionary) -> void:
		peer.frame = frame
		peer.times.append(Time.get_ticks_msec()))
	return peer

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 9000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("BAD_LINK_FAILED ", description)
		quit(1)
	return okay
