extends SceneTree

const Client = preload("res://Client.tscn")
const Network = preload("res://scripts/network_system.gd")
const World = preload("res://scripts/world_system.gd")
const Clans = preload("res://scripts/clans.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const KEY := "abababababababababababababababababababababababab"
const CAMP := Vector2i(3, 4)
const BRANCH := Vector2i(-1, 4)

class FlatWorld extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(cell: Vector2i) -> String:
		return "branch" if cell == BRANCH else ""

	func resource_amount(cell: Vector2i, kind: String) -> int:
		return 1 if cell == BRANCH and kind == "branch" else 0

var session: Node
var client: Node
var sim: RefCounted
var owner: String
var player: Dictionary
var resident_id: String
var feedback := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	session = Network.new()
	root.add_child(session)
	client = Client.instantiate()
	client.bind(session, {"lang": "ru", "skip-prologue": true})
	root.add_child(client)
	var world_path := "user://ledger-reach-%d.json" % Time.get_ticks_usec()
	if not _expect(session.host_solo("Builder", KEY, {}, world_path).is_empty(), "open isolated solo fixture"):
		return
	session.set_physics_process(false)
	session.feedback.connect(func(code: String) -> void: feedback = code)
	sim = session.simulation
	sim.last_save = INF
	var terrain := FlatWorld.new(1848)
	sim.world = terrain
	await process_frame
	client.world = terrain
	client.view._world = terrain
	owner = session.local_player_id
	player = sim.data.players[owner]
	player.spawn_x = 20
	player.spawn_y = 20
	var center := _place("settlement_center", Vector2i.ZERO)
	var camp := _place("campfire", CAMP)
	var entry: Vector2i = sim.entrance_of(sim.data.buildings[center])
	var spawn := Vector2i(1, 6)
	sim.send_rescued_resident(sim.settlement_owner(owner), {"name": "Resident"}, "", spawn, spawn)
	sim.advance(0.25)
	resident_id = sim.data.npcs.keys()[0]
	_position(Vector2(entry))
	var stand: Vector3 = client.view._book.global_position
	var book_position := Vector2(stand.x, stand.z)
	if not _check_building_priority(book_position, camp) or not _check_book(book_position) or not _check_fighter(book_position) or not _check_resource_priority(book_position):
		return
	session.close(false)
	print("LEDGER_REACH_SMOKE_OK book reach, aimed building and resource, server commands, panel closing, choosing a clan and calling a fighter")
	quit(0)

func _check_building_priority(book_position: Vector2, camp: String) -> bool:
	var far := book_position + Vector2(1.35, 0.0)
	_position(far)
	if not _expect(not bool(client.frame.resident_book.available)
			and sim.resident_command(sim.settlement_owner(owner), player, "resident_gear", [resident_id, false]) == "near_altar",
			"reject the book and resident commands from across the path"):
		return false
	_interact_at(Vector2(CAMP))
	if not _expect(client.panel == "building_use" and client.active_building == camp, "E opens the building outside book reach"):
		return false
	client.toggle_panel("")
	_position(book_position)
	_interact_at(Vector2(CAMP))
	var pointed_building: bool = client.panel == "building_use" and client.active_building == camp
	client.toggle_panel("")
	return _expect(pointed_building, "aimed building wins while standing at the book")

func _check_book(book_position: Vector2) -> bool:
	_position(book_position)
	_interact_at(book_position)
	if not _expect(client.panel == "resident_book"
			and sim.resident_command(sim.settlement_owner(owner), player, "resident_gear", [resident_id, true]) == "gear_enabled",
			"E opens the book and resident commands work at its stand"):
		return false
	_position(book_position + Vector2(1.35, 0.0))
	return _expect(client.panel != "resident_book", "the book closes after moving out of reach")

## A village without a clan gets one from the ledger and calls its fighter there; the settlement menu does not offer it.
func _check_fighter(book_position: Vector2) -> bool:
	_position(book_position)
	client._play_key(client.settings.key("settlement"))
	var book: Control = client.resident_book
	if not _expect(client.panel == "resident_book" and book.fighter_button.text == "Выбрать клан" and not book.fighter_button.disabled,
			"the ledger offers to choose a clan first"):
		return false
	book.fighter_button.pressed.emit()
	if not _expect(client.panel == "clan", "the ledger opens the clan choice"):
		return false
	client.clan_view.close_requested.emit()
	if not _expect(client.panel == "resident_book", "choosing later returns to the ledger"):
		return false
	book.fighter_button.pressed.emit()
	client.clan_view.join_buttons.emberforge.pressed.emit()
	_position(book_position)
	if not _expect(client.panel == "resident_book" and sim.clan_of(sim.settlement_owner(owner)) == "emberforge",
			"joining returns to the ledger (%s, %s)" % [client.panel, feedback]):
		return false
	if not _expect(book.fighter_button.text == "Призвать бойца" and book.fighter_button.disabled, "no materials, no fighter"):
		return false
	for item: String in Clans.FIGHTER_COST:
		Pack.add(player.bag, item, Clans.FIGHTER_COST[item])
	_position(book_position)
	if not _expect(not book.fighter_button.disabled, "materials unlock the call"):
		return false
	book.fighter_button.pressed.emit()
	_position(book_position)
	if not _expect(feedback == "fighter_hired" and sim.fighter_ids(sim.settlement_owner(owner)).size() == 1 and book.fighter_button.disabled
			and book.fighter_status.text.contains("после 2 отбитых набегов"), "the ledger calls one fighter (%s)" % feedback):
		return false
	client.toggle_panel("")
	client._ui_action("panel", "clan")
	var offers: Array = client.clan_view.find_children("*", "Button", true, false).filter(func(button: Button) -> bool: return button.text.contains("Призвать"))
	client.clan_view.close_requested.emit()
	return _expect(offers.is_empty() and client.panel.is_empty(), "the clan window opened from the settlement menu only informs")

func _check_resource_priority(book_position: Vector2) -> bool:
	_position(book_position)
	feedback = ""
	_interact_at(Vector2(BRANCH))
	return _expect(feedback.begins_with("harvested:branch") and sim.resource_left(BRANCH, "branch") == 0,
		"E gathers the aimed branch instead of defaulting to the book (%s)" % feedback)

func _place(kind: String, cell: Vector2i) -> String:
	var id: String = sim.place_building(sim.settlement_owner(owner), kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func _position(point: Vector2) -> void:
	player.x = point.x
	player.y = point.y
	sim.refresh_spatial()
	session.snapshot_received.emit(sim.snapshot(owner).duplicate(true))

func _interact_at(point: Vector2) -> void:
	client.pointer_position = client.view.camera.unproject_position(client.view._ground(point))
	client._play_key(client.settings.key("interact"))

func _expect(ok: bool, message: String) -> bool:
	if not ok:
		printerr("LEDGER_REACH_SMOKE_FAILED ", message)
		quit(1)
	return ok
