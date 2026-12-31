extends "res://tests/checks_strict.gd"
## The real client in a local world, for the checks that press its keys and buttons.
## Run with -- --local. With a window and --out=folder it also saves pictures.

const Main = preload("res://Game3D.tscn")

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

## Opens the world and puts the hero into it. False after a mistake.
func _open_client() -> bool:
	if not OS.get_cmdline_user_args().has("--local"):
		_check(false, "run with -- --local")
		return false
	var main := Main.instantiate()
	root.add_child(main)
	var intro := main.find_children("*", "Control", false, false).filter(func(node: Node) -> bool: return node.has_signal(&"completed"))
	if not intro.is_empty():
		intro[0].emit_signal(&"completed")
	client = main.get_node("Client")
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client.links._enter_lobby_world(), CONNECT_ONE_SHOT)
	var deadline := Time.get_ticks_msec() + 60000
	while client.frame.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(not client.frame.is_empty(), "a local world opens"):
		return false
	client.clan_view.close_requested.emit()
	client.session.feedback.connect(func(code: String) -> void: feedback = code)
	sim = client.session.simulation
	player = sim.data.players[client.own_id]
	spawn = Vector2i(player.spawn_x, player.spawn_y)
	return true

func picture(name: String) -> void:
	if out.is_empty():
		return
	RenderingServer.render_loop_enabled = true
	for index in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	RenderingServer.render_loop_enabled = false

func settle() -> void:
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(client.own_id).duplicate(true))
	await create_timer(0.5).timeout
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(client.own_id).duplicate(true))
	await process_frame

func building(kind: String, offset: Vector2i, builder := "") -> String:
	var id: String = sim.place_building(sim.settlement_owner(client.own_id), kind, spawn + offset, {}, 0, builder)
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func _check(okay: bool, what: String) -> bool:
	return super(okay, what if okay or client == null else "%s, panel %s" % [what, client.panel])
