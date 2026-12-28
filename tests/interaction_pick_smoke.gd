extends SceneTree
## Chooses between a campfire and a log beside it with the pointer, the key and a click in the real client.
## Run with -- --local. With a window and --out=folder it also saves pictures.

const Main = preload("res://Game3D.tscn")
const Pack = preload("res://scripts/pack_inventory.gd")

var client: Node
var sim: RefCounted
var player: Dictionary
var spawn: Vector2i
var out := ""
var feedback := ""

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	# Frames are drawn only for the pictures: without a video card each one takes a second.
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--local"):
		check(false, "run with -- --local")
		return
	var main := Main.instantiate()
	root.add_child(main)
	var intro := main.find_children("*", "Control", false, false).filter(func(node: Node) -> bool: return node.has_signal(&"completed"))
	if not intro.is_empty():
		intro[0].emit_signal(&"completed")
	client = main.get_node("Client")
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client._enter_lobby_world(), CONNECT_ONE_SHOT)
	var deadline := Time.get_ticks_msec() + 60000
	while client.frame.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not check(not client.frame.is_empty(), "a local world opens"):
		return
	client.clan_view.close_requested.emit()
	client.session.feedback.connect(func(code: String) -> void: feedback = code)
	sim = client.session.simulation
	player = sim.data.players[client.own_id]
	spawn = Vector2i(player.spawn_x, player.spawn_y)
	building("settlement_center", Vector2i(-1, -9))
	var camp := building("campfire", Vector2i(0, 0))
	var entrance := Vector2(sim.entrance_of(sim.data.buildings[camp]))
	var fire := Vector2(sim.data.buildings[camp].x, sim.data.buildings[camp].y)
	player.x = entrance.x
	player.y = entrance.y
	var beside := entrance + Vector2(1.2, 0.9)
	sim.data.drops["log"] = {"item": "log", "qty": 2, "x": beside.x, "y": beside.y, "expires": 1e9}
	await settle()
	client.view.close_up(9.0)
	client.view.snap_focus(entrance)
	aim(fire)
	if not check(client._interaction_target() == {"action": "building", "id": camp}, "the campfire under the pointer wins over a log beside the hero"):
		return
	await picture("koster")
	await press()
	if not check(client.panel == "building_use" and client.active_building == camp and sim.data.drops.has("log"), "E opens the campfire and leaves the log"):
		return
	client.toggle_panel("")
	aim(beside)
	if not check(client._interaction_target() == {"action": "pickup", "id": "log"}, "the log under the pointer is picked up"):
		return
	await picture("brevno")
	# The pointer rests on bare ground: the closer of the two answers.
	aim(fire + (fire - beside).normalized() * 4.0)
	if not check(client._interaction_target().get("id") == camp, "bare ground on the side of the campfire"):
		return
	aim(beside + Vector2(3.0, 0.0))
	if not check(client._interaction_target().get("id") == "log", "bare ground on the side of the log"):
		return
	aim(fire)
	client.primary()
	if not check(client.panel == "building_use" and client.active_building == camp, "a click opens the campfire"):
		return
	client._building_action("recipes")
	if not check(client.panel == "inventory", "and its recipes"):
		return
	client.toggle_panel("")
	client.frame["bandits"] = {"foe": {"x": fire.x + 3.0, "y": fire.y, "health": 100.0}}
	client.primary()
	if not check(client.panel.is_empty(), "a click strikes while a foe is near"):
		return
	client.frame["bandits"] = {}
	aim(beside)
	client.primary()
	await settle()
	if not check(not sim.data.drops.has("log") and int(Pack.summary(player.bag).get("log", 0)) == 2, "a click picks up the log (%s)" % feedback):
		return
	var forge := building("smith", Vector2i(-6, 4))
	entrance = Vector2(sim.entrance_of(sim.data.buildings[forge]))
	player.x = entrance.x
	player.y = entrance.y
	sim.data.drops["stone"] = {"item": "stone", "qty": 5, "x": entrance.x + 1.0, "y": entrance.y + 0.6, "expires": 1e9}
	await settle()
	client.view.close_up(9.0)
	client.view.snap_focus(entrance)
	aim(Vector2(sim.data.buildings[forge].x, sim.data.buildings[forge].y))
	if not check(client._interaction_target() == {"action": "building", "id": forge}, "the forge under the pointer wins over stones"):
		return
	await picture("verstak")
	print("INTERACTION_PICK_OK campfire and log by pointer, key and click")
	client._quit_client()

func aim(place: Vector2) -> void:
	client.pointer_position = client.view.camera.unproject_position(client.view._ground(place))
	client._update_interaction_hint()
	print("hint: ", client.hud.interaction_hint, " | ", client.view._hint.text if client.view._hint.visible else "")

func press() -> void:
	for state in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.keycode = KEY_E
		event.pressed = state
		root.push_input(event, true)
	await settle()

func settle() -> void:
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(client.own_id).duplicate(true))
	await create_timer(0.5).timeout
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(client.own_id).duplicate(true))
	await process_frame

func picture(name: String) -> void:
	if out.is_empty():
		return
	RenderingServer.render_loop_enabled = true
	for index in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	RenderingServer.render_loop_enabled = false

func building(kind: String, offset: Vector2i, builder := "") -> String:
	var id: String = sim.place_building(sim.settlement_owner(client.own_id), kind, spawn + offset, {}, 0, builder)
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("INTERACTION_PICK_FAILED ", label, " panel=", client.panel if client != null else "")
		quit(1)
	return condition
