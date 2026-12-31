extends "res://tests/checks_aloud.gd"
## Two players over ENet without any picture, for the checks of what both hear from the host.

const Network = preload("res://scripts/network_system.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var host: Node
var guest: Node
var host_id := ""
var guest_id := ""
var host_frame := {}
var guest_frame := {}
## The file of the world.
var path := ""

## Opens a world and lets the guest in. `note` is called with every snapshot and with the name of its reader.
func _start(world: String, file: String, port: int, note := Callable()) -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
	path = "user://%s-%d.json" % [file, Time.get_ticks_usec()]
	host = _session("Host")
	guest = _session("Guest")
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest.welcomed.connect(func(id: String, _seed: int) -> void: guest_id = id)
	host.snapshot_received.connect(func(frame: Dictionary) -> void:
		host_frame = frame
		if note.is_valid():
			note.call("host", frame))
	guest.snapshot_received.connect(func(frame: Dictionary) -> void:
		guest_frame = frame
		if note.is_valid():
			note.call("guest", frame))
	_check(host.host_named(world, "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty(), "A host")
	_check(guest.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "A guest")
	await _wait_for(func() -> bool: return not guest.lobby_state.is_empty(), "The guest waits in the room")
	host.confirm_host_start()
	return await _wait_for(func() -> bool: return not guest_frame.is_empty() and not host_frame.is_empty(), "Both are in the world")

func _session(title: String) -> Node:
	var branch := Node.new()
	branch.name = title
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	return session

func _wait_for(done: Callable, message: String, steps := 160) -> bool:
	for _index in steps:
		if done.call():
			return _check(true, message)
		await create_timer(0.05).timeout
	return _check(false, message)
