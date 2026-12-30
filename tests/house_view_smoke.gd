extends SceneTree
## Presses E at the own house, at a friend's house and at the warehouse in the real client.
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
	sim.data.players["friend"] = player.duplicate(true)
	sim.data.players.friend.name = "Мирон"
	sim.data.players.friend.credential = "friend"
	building("settlement_center", Vector2i(-1, -4))
	var own := building("player_house", Vector2i(-4, 0), client.own_id)
	var foreign := building("player_house", Vector2i(3, 0), "friend")
	var store := building("warehouse", Vector2i(0, 3))
	sim.data.buildings[own].stock = {"iron_sword": 1, "bow": 1, "arrow": 40, "bandage": 6, "roast_venison": 3, "leather": 4}
	sim.data.buildings[own].stock["bow@9"] = 1
	sim.data.buildings[foreign].stock = {"iron_ore": 9}
	sim.data.buildings[store].stock = {"log": 60, "firewood": 120, "stone": 85, "raw_venison": 12, "eggs": 7, "raw_meat": 5}
	Pack.add(player.bag, "stone", 12)
	Pack.add(player.bag, "wood", 30)
	Pack.add(player.bag, "bandage", 94)
	if not await use(own, "own") or not check(client.panel == "storage" and client.active_storage_id == own
			and client.chest_view._rest.visible and client.chest_view._title.text == client.hud.building_name("player_house")
			and client.chest_view._home_actions.visible and not client.chest_view._top_up.disabled
			and not client.chest_view._store_all.disabled, "E opens the belongings in the own house"):
		return
	if not check(client.chest_view._stock_slots.any(func(slot: Button) -> bool:
			return slot.entry.get("item") == "bow" and slot.entry.get("durability") == 9),
			"the house previews the next worn bow before the pristine one"):
		return
	await picture("dom")
	client.chest_view._selected = client.chest_view._stock_slots[0].entry
	client._stock_move(["arrow", -1], 40)
	await settle()
	if not check(int(Pack.summary(player.bag).get("arrow", 0)) == 40, "take arrows from the house (%s)" % feedback):
		return
	client.chest_view._top_up.pressed.emit()
	await settle()
	var stock: Dictionary = sim.data.buildings[own].stock
	if not check(stock.bandage == 99 and int(Pack.summary(player.bag).get("bandage", 0)) == 1
			and client.chest_view._top_up.disabled and not client.chest_view._store_all.disabled, "top up existing stacks (%s)" % feedback):
		return
	client.chest_view._store_all.pressed.emit()
	await settle()
	if not check(stock.bandage == 100 and stock.stone == 12 and stock.wood == 30 and stock.arrow == 40
			and client.chest_view._store_all.disabled, "store the rest in one click (%s)" % feedback):
		return
	client.chest_view._rest.pressed.emit()
	await settle()
	if not check(player.get("home_building") == own, "rest from the same window (%s)" % feedback):
		return
	client.toggle_panel("")
	if not await use(foreign, "foreign") or not check(client.panel == "building_use" and not client.frame.storages.has(foreign)
			and client.hud.interaction_title.text == "Дом хранителя · Мирон", "a friend's house stays closed"):
		return
	await picture("chuzhoy-dom")
	client.toggle_panel("")
	if not await use(store, "store") or not check(client.panel == "storage" and client.active_storage_id == store
			and not client.chest_view._rest.visible and not client.chest_view._home_actions.visible, "E opens the warehouse"):
		return
	await picture("sklad")
	client.toggle_panel("")
	client.toggle_panel("build")
	await settle()
	if not check(client.hud.build_rows.warehouse.visible and not client.hud.build_rows.has("chest"), "the warehouse is offered from the start"):
		return
	await picture("stroyka")
	print("HOUSE_VIEW_OK own house, friend's house and warehouse on E")
	client._quit_client()

func use(id: String, label: String) -> bool:
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[id])
	player.x = entrance.x
	player.y = entrance.y
	await settle()
	# At a friend's house the pointer rests on the walls. Elsewhere the nearest door decides.
	client.pointer_position = Vector2(4, 4)
	if label == "foreign":
		var middle := Vector2(entrance) - Vector2(0.0, 1.2)
		client.pointer_position = client.view.camera.unproject_position(client.view._ground(middle))
	client._update_interaction_hint()
	print(label, " hint: ", client.hud.interaction_hint)
	if label == "own":
		await picture("podskazka")
	for state in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.keycode = KEY_E
		event.pressed = state
		root.push_input(event, true)
	await settle()
	return true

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
		printerr("HOUSE_VIEW_FAILED ", label, " panel=", client.panel if client != null else "")
		quit(1)
	return condition
