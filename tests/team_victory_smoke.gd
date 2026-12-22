extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

class ClearWorld extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

var path := "user://team-victory-%d.json" % Time.get_ticks_usec()
var host: Node
var guest: Node
var sim: RefCounted
var host_frame := {}
var guest_frame := {}
var failure := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var probe := PacketPeerUDP.new()
	if probe.bind(0, "127.0.0.1") != OK:
		_finish("Could not reserve a test port.")
		return
	var port := probe.get_local_port()
	probe.close()
	host = _peer("Host")
	guest = _peer("Guest")
	host.snapshot_received.connect(func(frame: Dictionary) -> void: host_frame = frame)
	guest.snapshot_received.connect(func(frame: Dictionary) -> void: guest_frame = frame)
	if (not host.host_named("Victory test", "127.0.0.1", port, "Red", "a".repeat(48), {}, path, 1848, 1).is_empty()
			or guest.connect_to("127.0.0.1", port, "Blue", "b".repeat(48), {}, Callable(), 2) != OK
			or not await _wait_for(func() -> bool: return host.lobby_state.get("rows", []).size() == 2)):
		_finish("Could not start the match lobby.")
		return
	sim = host.simulation
	sim.world = ClearWorld.new(1848)
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return not host_frame.is_empty() and not guest_frame.is_empty()):
		_finish("Clients did not receive their initial world.")
		return
	if not _check(host_frame.match_winner_team == 0 and guest_frame.match_winner_team == 0, "No victory without rival structures."):
		_finish(failure)
		return
	if not _fight():
		_finish(failure)
		return
	if not await _wait_for(func() -> bool: return host_frame.match_winner_team == 1 and guest_frame.match_winner_team == 1):
		_finish("Both ENet peers must receive the winner.")
		return
	var loaded := Sim.new()
	if not _check(loaded.open(1848, path).is_empty() and loaded.data.match_winner_team == 1,
			"The winning blow must immediately save the outcome."):
		_finish(failure)
		return
	var red: Dictionary = sim.data.players[host.local_player_id]
	var position_before := Sim.position(red)
	var before_time: float = sim.clock
	sim.input_for(1, Vector2.RIGHT, true, false)
	sim.advance(0.3)
	if not _check(sim.command(1, "found", []) == "match_over" and Sim.position(red) == position_before
			and sim.clock > before_time, "Finished gameplay is frozen while snapshots continue."):
		_finish(failure)
		return
	_finish("")

func _peer(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var peer := Network.new()
	peer.name = "Session"
	branch.add_child(peer)
	return peer

func _fight() -> bool:
	var fence: String = sim.place_building("team_2", "wood_fence", Vector2i(4, 0), {})
	var gate: String = sim.place_building("team_2", "stone_fence", Vector2i(8, 0), {})
	sim.data.buildings[gate].gate_axis = "z"
	var neutral_target: String = sim.place_building("team_2", "campfire", Vector2i(12, 0), {})
	if not _check(sim.npc_attack_building(Vector2(11, 0), neutral_target, 1000.0) == "building_destroyed"
			and sim.data.match_winner_team == 0, "A neutral raid destroying the last structure must not award victory."):
		return false
	if not _check(_strike(fence) and sim.data.match_winner_team == 0, "Destroying a fence cannot award victory."):
		return false
	var red_house: String = sim.place_building("team_1", "house", Vector2i(16, 0), {})
	var blue_house: String = sim.place_building("team_2", "house", Vector2i(20, 0), {})
	var green_foundation: String = sim.place_building("team_3", "settlement_center", Vector2i(24, 0), {})
	if not _check(_strike(blue_house) and sim.data.match_winner_team == 0,
			"A third team's unfinished structure prevents premature victory."):
		return false
	return _check(_strike(green_foundation) and sim.data.match_winner_team == 1
			and sim.data.buildings.has(red_house) and sim.data.buildings.has(gate),
			"Destroying the final enemy structure wins even with a surviving enemy gate.")

func _strike(id: String) -> bool:
	var target: Dictionary = sim.data.buildings[id]
	target.hp = 1.0
	var red: Dictionary = sim.data.players[host.local_player_id]
	red.stamina = 100.0
	red.morale = 100.0
	red.equipped = 0
	red.bag[0] = {"item": "stone_sword", "qty": 1}
	red.x = float(target.x) - 1.0
	red.y = target.y
	sim.intents[host.local_player_id].erase("attack")
	host.send_action("attack", [Vector2.RIGHT, id])
	return not sim.data.buildings.has(id)

func _wait_for(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()

func _check(condition: bool, message: String) -> bool:
	if not condition:
		failure = message
	return condition

func _finish(problem: String) -> void:
	if is_instance_valid(guest):
		guest.close(false)
	if is_instance_valid(host):
		host.close(false)
	for suffix in ["", ".bak"]:
		var target := ProjectSettings.globalize_path(path + suffix)
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
	if problem.is_empty():
		print("TEAM_VICTORY_OK final destruction, rivals, gates, saved outcome, ENet snapshots")
	else:
		printerr(problem)
	quit(0 if problem.is_empty() else 1)
