extends "res://tests/checks_strict.gd"

const Network = preload("res://scripts/network_system.gd")
const ClientScene = preload("res://Client.tscn")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Foes = preload("res://tests/foe_fixture.gd")

class ClearWorld extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

var path := "user://bow-aim-%d.json" % Time.get_ticks_usec()
var host: Node
var guest: Node
var client: Node
var sim: RefCounted
var archer: Dictionary
var host_id := ""
var port := 0
var raider := ""
var feedback: Array[String] = []
var neutral_pointer: Vector2

func _run() -> void:
	if not await _connect_world() or not await _verify_old_protocol():
		return
	if not await _verify_server_early_release() or not await _verify_input() or not await _verify_hit():
		return
	guest.close(false)
	host.close(false)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("BOW_AIM_OK ENet and refusal of protocol 26, server minimum and single-use draw, cursor reticle, early release, GUI/Esc/RMB/equip/focus/respawn cancellations, raider hits and safe companions")
	quit(0)

func _connect_world() -> bool:
	var probe := PacketPeerUDP.new()
	if not _check(probe.bind(0, "127.0.0.1") == OK, "find a test port"):
		return false
	port = probe.get_local_port()
	probe.close()
	host = _network_peer("Host")
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest = _network_peer("Guest")
	guest.feedback.connect(func(result: String) -> void: feedback.append(result))
	client = ClientScene.instantiate()
	client.bind(guest, {"lang": "en", "skip-prologue": true})
	guest.get_parent().add_child(client)
	guest.lobby_updated.connect(func(_state: Dictionary) -> void: guest.enter_running_world(), CONNECT_ONE_SHOT)
	if not _check(host.host_named("Bow check", "127.0.0.1", port, "Host", "a".repeat(48), {}, path).is_empty()
			and guest.connect_to("127.0.0.1", port, "Archer", "b".repeat(48)) == OK,
			"open a host and a remote graphical client"):
		return false
	if not await _wait_for(func() -> bool: return host.lobby_state.get("rows", []).size() == 2, "enter the lobby"):
		return false
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return not host_id.is_empty() and not client.frame.is_empty(), "receive the first game snapshot"):
		return false
	client.toggle_panel("")
	sim = host.simulation
	sim.world = ClearWorld.new(1848)
	sim.last_save = INF
	archer = sim.data.players[client.own_id]
	archer.x = 0.0
	archer.y = 0.0
	archer.morale = 100.0
	Pack.add_to_slot(archer.bag, "bow", 1, 0)
	Pack.add_to_slot(archer.bag, "stone_sword", 1, 1)
	Pack.add(archer.bag, "arrow", 7)
	var companion: Dictionary = sim.data.players[host_id]
	companion.x = -5.0
	companion.y = 0.0
	raider = Foes.post(sim, Vector2(5, 0))
	client.view._world = sim.world
	client.view.snap_focus(Vector2.ZERO)
	if not await _wait_for(func() -> bool:
			return (client.equipped_item() == "bow" and client.frame.get("bandits", {}).has(raider)
				and client.player_position().is_equal_approx(Vector2.ZERO)), "receive the bow and the raider"):
		return false
	neutral_pointer = root.get_visible_rect().size * 0.5 + Vector2(55, 52)
	return true

func _verify_old_protocol() -> bool:
	var old := _network_peer("Previous")
	var connection := ENetMultiplayerPeer.new()
	if not _check(connection.create_client("127.0.0.1", port, Network.CHANNEL_COUNT) == OK, "connect a protocol 26 probe"):
		return false
	var replies: Array[String] = []
	old.feedback.connect(func(result: String) -> void: replies.append(result))
	old.login_sent = true
	old.multiplayer.multiplayer_peer = connection
	if not await _wait_for(func() -> bool: return connection.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED,
			"establish the old transport"):
		return false
	old.receive_login.rpc_id(1, 26, "Old client", "c".repeat(48), {}, 0)
	var rejected := await _wait_for(func() -> bool: return "version" in replies, "reject protocol 26 at login")
	old.close(false)
	return rejected

func _verify_server_early_release() -> bool:
	feedback.clear()
	guest.send_action("bow_draw", [101])
	guest.send_action("bow_release", [Vector2.RIGHT, raider, 101])
	if not await _wait_for(func() -> bool: return "bow_not_ready" in feedback,
			"reject an immediate release sent directly over ENet"):
		return false
	feedback.clear()
	guest.send_action("bow_release", [Vector2.RIGHT, raider, 101])
	if not await _wait_for(func() -> bool: return "bow_not_ready" in feedback, "a premature release consumes its draw token"):
		return false
	feedback.clear()
	guest.send_action("attack", [Vector2.RIGHT, raider])
	if not await _wait_for(func() -> bool: return "bow_not_ready" in feedback, "reject the obsolete instant bow attack"):
		return false
	return _unchanged("server-side rejections spend no arrows or durability")

func _verify_input() -> bool:
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, true)
	if not _check(client.bow_reticle.visible and not client._bow_ready(), "show the drawing reticle on press"):
		return false
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("release before readiness"):
		return false
	if not await _begin_ready():
		return false
	_key(KEY_ESCAPE)
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	if not _check(not client.pause_view.visible, "Esc cancels without opening the pause menu") or not await _cancelled("Esc cancellation"):
		return false
	if not await _begin_ready():
		return false
	_mouse(neutral_pointer, MOUSE_BUTTON_RIGHT, true)
	if not _check(client.bow_cancelled_right, "RMB holds block suppression until release"):
		return false
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	_mouse(neutral_pointer, MOUSE_BUTTON_RIGHT, false)
	if not _check(not client.bow_cancelled_right, "release RMB to restore the normal block input") or not await _cancelled("RMB cancellation"):
		return false
	if not await _begin_ready():
		return false
	var menu_button: BaseButton = client.hud.find_child("Menu", true, false)
	var menu_point := menu_button.get_global_rect().get_center()
	_move_pointer(menu_point, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	_mouse(menu_point, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("release over the Menu button that never received the press"):
		return false
	if not await _begin_ready():
		return false
	var map_point: Vector2 = client.hud.mini_map.get_global_rect().get_center()
	_move_pointer(map_point, MOUSE_BUTTON_MASK_LEFT)
	_mouse(map_point, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("release over the visible minimap"):
		return false
	if not await _begin_ready():
		return false
	var health_point: Vector2 = client.hud.health_bar.get_global_rect().get_center()
	_move_pointer(health_point, MOUSE_BUTTON_MASK_LEFT)
	_mouse(health_point, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("release over the health bar"):
		return false
	if not await _begin_ready():
		return false
	var blockers := CanvasLayer.new()
	blockers.layer = 20
	root.add_child(blockers)
	var area := Control.new()
	area.position = Vector2(180, 140)
	area.size = Vector2(90, 60)
	area.mouse_filter = Control.MOUSE_FILTER_STOP
	blockers.add_child(area)
	var over_ui := area.get_global_rect().get_center()
	_move_pointer(over_ui, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	_mouse(over_ui, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("release over a GUI control"):
		return false
	blockers.queue_free()
	if not await _begin_ready():
		return false
	client.toggle_panel("inventory")
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("opening inventory while drawing"):
		return false
	client.toggle_panel("")
	if not await _begin_ready():
		return false
	_key(client.settings.key("hotbar_2"))
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("switching the equipped slot"):
		return false
	if not await _wait_for(func() -> bool: return client.equipped_item() == "stone_sword", "equip the sword"):
		return false
	_key(client.settings.key("hotbar_1"))
	if not await _wait_for(func() -> bool: return client.equipped_item() == "bow", "equip the bow again"):
		return false
	if not await _begin_ready():
		return false
	client.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	if not await _cancelled("losing focus"):
		return false
	if not await _begin_ready():
		return false
	var old_respawns := int(archer.respawns)
	sim.damage_player(client.own_id, 1000.0)
	# The host plays too, so the hero falls first and only then dies.
	if not await _wait_for(func() -> bool:
			return client.news._is_down() and client.fallen_view.is_down() and not client.bow_reticle.visible,
			"falling cancels the draw"):
		return false
	client.fallen_view.gave_up.emit()
	if not await _wait_for(func() -> bool: return client.death_screen.is_open, "the death screen opens"):
		return false
	var fell_at: Vector2 = client.player_position()
	_key(KEY_ESCAPE)
	_key(KEY_ENTER)
	if not _check(client.death_screen.title.text == "WASTED" and client.death_screen.recovery.visible and not client.pause_view.visible
			and client.death_screen.return_button.disabled, "death screen reports the backpack and blocks input at first"):
		return false
	if not await _wait_for(func() -> bool: return not client.death_screen.return_button.disabled, "the button comes"):
		return false
	if not _check(int(archer.respawns) == old_respawns and client.player_position() == fell_at and client.camera_anchor == fell_at,
			"the hero and the camera stay where it happened"):
		return false
	_key(KEY_ENTER)
	if not await _wait_for(func() -> bool: return int(client.player_record().get("respawns", 0)) > old_respawns and not client.death_screen.is_open,
			"the button returns the hero"):
		return false
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, false)
	if not await _wait_for(func() -> bool:
			return not client.bow_reticle.visible and not sim.intents[client.own_id].has("bow_draw"),
			"dying cancels the draw"):
		return false
	if not _check(archer.bag.all(func(slot: Dictionary) -> bool: return slot.is_empty()), "respawn without held gear"):
		return false
	archer.x = 0.0
	archer.y = 0.0
	archer.morale = 100.0
	archer.stamina = 100.0
	if not await _wait_for(func() -> bool:
			return client.player_position().is_equal_approx(Vector2.ZERO) and not client.death_screen.visible,
			"reveal the respawned player before allowing input"):
		return false
	var bag_id := ""
	for id: String in client.frame.get("drops", {}):
		if client.frame.drops[id].get("item") == "death_backpack":
			bag_id = id
			break
	if not _check(not bag_id.is_empty(), "the client receives the backpack at the death site"):
		return false
	guest.send_action("pickup", [bag_id])
	if not await _wait_for(func() -> bool:
			return Pack.summary(archer.bag).arrow == 7 and Pack.remaining_durability(archer.bag[0]) == 75,
			"recover the bow and arrows without spending the cancelled shot"):
		return false
	_key(client.settings.key("hotbar_1"))
	return await _wait_for(func() -> bool: return client.equipped_item() == "bow", "equip the recovered bow")

func _verify_hit() -> bool:
	if not await _begin_ready():
		return false
	var record: Dictionary = sim.data.bandits[raider]
	var health := float(record.health)
	var screen: Vector2 = client.view.camera.unproject_position(client.view._ground(Vector2(5.0, 0.0)) + Vector3.UP * 0.9)
	_move_pointer(screen, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	if not _check(client.bow_reticle.position.distance_to(screen - Vector2(28, 28)) < 0.1, "follow the current aim point"):
		return false
	_mouse(screen, MOUSE_BUTTON_LEFT, false)
	if not await _wait_for(func() -> bool: return float(record.health) == health - Items.BOW_DAMAGE, "hit the raider chosen at release"):
		return false
	if not _check(Pack.summary(archer.bag).arrow == 6 and Pack.remaining_durability(archer.bag[0]) == 74,
			"spend exactly one arrow and one use"):
		return false
	var companion: Dictionary = sim.data.players[host_id]
	var health_before := float(companion.health)
	guest.send_action("bow_draw", [102])
	if not await _wait_for(func() -> bool:
			var draw: Dictionary = client.frame.get("bow_draw", {})
			return draw.get("id") == 102 and float(client.frame.game_time) >= float(draw.ready_at), "receive readiness for the next shot"):
		return false
	feedback.clear()
	guest.send_action("bow_release", [Vector2.LEFT, host_id, 102])
	return await _wait_for(func() -> bool: return "miss" in feedback, "answer a shot aimed at another player") \
		and _check(float(companion.health) == health_before, "an arrow never wounds another player")

func _begin_ready() -> bool:
	_move_pointer(neutral_pointer)
	_mouse(neutral_pointer, MOUSE_BUTTON_LEFT, true)
	return await _wait_for(func() -> bool: return client.bow_reticle.visible and client.bow_reticle.tension == 1.0,
		"show server-confirmed draw readiness")

func _cancelled(description: String) -> bool:
	if not await _wait_for(func() -> bool: return not client.bow_reticle.visible and not sim.intents[client.own_id].has("bow_draw"), description):
		return false
	return _unchanged(description + " spends nothing")

func _unchanged(description: String) -> bool:
	return _check(Pack.summary(archer.bag).arrow == 7 and Pack.remaining_durability(archer.bag[0]) == 75, description)

func _network_peer(label: String) -> Node:
	var node := Node.new()
	node.name = label
	root.add_child(node)
	set_multiplayer(SceneMultiplayer.new(), node.get_path())
	var peer := Network.new()
	peer.name = "Session"
	node.add_child(peer)
	return peer

func _move_pointer(position: Vector2, buttons := 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.button_mask = buttons
	root.push_input(motion, true)

func _mouse(position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)

func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)
