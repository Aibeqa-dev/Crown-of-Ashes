extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Animals = preload("res://scripts/wildlife_catalog.gd")
const ClientScene = preload("res://Client.tscn")
const Network = preload("res://scripts/network_system.gd")
const ResidentFixture = preload("res://tests/resident_fixture.gd")
const NONE := Vector2i(1000000, 1000000)
const OWNER_KEY := "abababababababababababababababababababababababab"
const HOST_KEY := "babababababababababababababababababababababababa"

var sim: RefCounted
var client: Node
var player: Dictionary
var owner := ""
var altar := ""
var chest := ""
var kitchen := ""
var tailor := ""
var garden := ""
var origin: Vector2i
var save_path: String

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var session := Network.new()
	root.add_child(session)
	client = ClientScene.instantiate()
	client.bind(session, {"lang": "ru"})
	root.add_child(client)
	save_path = "user://resident-work-qa-%s.json" % Time.get_ticks_usec()
	if not check(session.host_solo("Лада", OWNER_KEY, {}, save_path).is_empty(), "open an isolated world"):
		return
	session.set_physics_process(false)
	await process_frame
	owner = client.own_id
	sim = session.simulation
	player = sim.data.players[owner]
	origin = Vector2i(player.spawn_x, player.spawn_y)
	altar = placed("settlement_center")
	chest = placed("chest")
	kitchen = placed("kitchen")
	tailor = placed("tailor")
	garden = placed("garden")
	if not check(not "" in [altar, chest, kitchen, tailor, garden, placed("house"), placed("house"), placed("builder_hut")], "place the settlement fixtures on reachable map tiles"):
		return
	var stock: Dictionary = sim.data.buildings[chest].stock
	stock.merge({"stone_sword": 1, "water": 1, "herbs": 3, "rope": 1, "leather": 1, "seeds": 2, "wood": 6})
	stand(altar)
	if not check(ResidentFixture.arriving(sim, owner, "Мира") == "rescued", "send the first rescued resident to their home"):
		return
	var hunter: String = sim.data.npcs.keys()[0]
	report_frame()
	if not check(not client.frame.resident_book.residents.has(hunter), "the new resident is still on the way"):
		return
	if not check(ResidentFixture.arriving(sim, owner, "Вера") == "rescued", "send the second rescued resident to their home"):
		return
	var worker: String = sim.data.npcs.keys()[1]
	if not until(func() -> bool: return sim.data.npcs[worker].get("arrived", true) and sim.data.npcs[hunter].get("arrived", true), 30, "both residents arrive at the altar"):
		return
	report_frame()
	client._play_key(client.settings.key("settlement"))
	if not check(client.panel == "resident_book" and client.resident_book.data.residents.has(hunter), "open the interactive book with the normal binding"):
		return
	var animal := nearby_pig()
	if not check(animal != NONE, "a real seed-generated pig is reachable"):
		return
	var book: Control = client.resident_book
	choose(book.resident_picker, hunter)
	choose(book.job_picker, "hunt")
	choose(book.item_picker, "raw_meat")
	choose(book.source_picker, "pig")
	choose(book.destination_picker, chest)
	book.set_zone(animal)
	book.radius.value = 17
	book.amount.value = 2
	book.submit.pressed.emit()
	if not check(sim.data.npcs[hunter].get("task", {}).get("kind") == "hunt", "assign the hunter from the book"):
		return
	client.toggle_panel("")
	if not until(func() -> bool: return int(stock.get("raw_meat", 0)) >= 2 and int(stock.get("pig_hide", 0)) >= 1,
			125, "the hunter takes a weapon, kills a wild pig and delivers meat and hide"):
		return
	if not check(sim.data.npcs[hunter].tool == "stone_sword", "the hunter equipped a weapon drawn from stock"):
		return
	if not check(task(worker, {"kind": "transfer", "item": "raw_meat", "source": chest, "destination": kitchen, "amount": 2}) == "task_assigned", "assign a supply transfer"):
		return
	if not until(func() -> bool: return int(sim.data.buildings[kitchen].stock.get("raw_meat", 0)) == 2, 35, "deliver exactly two meat to the kitchen"):
		return
	stand(kitchen)
	Pack.add(player.bag, "herbs", 1)
	if not check(action("craft", ["roast_meat", kitchen]) == "crafted:roast_meat" and int(sim.data.buildings[kitchen].stock.raw_meat) == 0,
			"use delivered meat from kitchen stock with the player recipe"):
		return
	stand(altar)
	if not check(task(worker, {"kind": "craft", "item": "leather", "source": tailor, "destination": chest}) == "task_assigned", "order the processing of hunted hide"):
		return
	if not test_production_save(worker):
		return
	if not until(func() -> bool: return int(stock.get("leather", 0)) == 2, 40, "process the pig hide into leather at the tailor"):
		return
	if not check(task(worker, {"kind": "craft", "item": "leather_clothing", "source": tailor, "destination": hunter}) == "task_assigned", "order clothing for the hunter"):
		return
	if not until(func() -> bool: return sim.data.npcs[hunter].get("clothing") == "leather_clothing", 50, "deliver and equip the crafted clothing"):
		return
	report_frame()
	if not check(client.frame.npcs.get(hunter, {}).get("clothing") == "leather_clothing", "publish worn clothing to the world renderer"):
		return
	if not check(task(worker, {"kind": "farm", "item": "herbs", "target": garden, "destination": chest, "mode": "cycle"}) == "task_assigned", "assign the garden cycle"):
		return
	if not until(func() -> bool: return not sim.data.buildings[garden].get("crop", {}).is_empty(), 35, "the farmer plants using supplied seeds"):
		return
	sim.data.buildings[garden].crop.ready_at = sim.clock
	if not until(func() -> bool: return int(stock.get("herbs", 0)) >= 5, 35, "the farmer harvests and delivers the crop"):
		return
	if not test_construction(hunter):
		return
	stand(altar)
	if not test_reload():
		return
	session.close(false)
	if not await test_network_job(session, worker):
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("RESIDENT_WORK_OK book, hunt, workshop transfer, cooking, tanning, clothing, farming, helpers, saved loot and ENet job authority")
	quit(0)

func test_construction(helper: String) -> bool:
	var site := placed("player_house", false)
	if not check(not site.is_empty() and task(helper, {"kind": "build_assist", "target": site}) == "task_assigned", "assign a construction helper"):
		return false
	var building: Dictionary = sim.data.buildings[site]
	stand(site)
	if not check(action("work", [site]) == "working", "start the paid construction at its entrance"):
		return false
	if not until(func() -> bool: return sim.data.npcs[helper].get("working", false), 20, "the resident reaches an active construction point"):
		return false
	var before_help: float = building.progress
	sim.advance(0.25)
	if not check(float(building.progress) - before_help > 25.0 / sim.BUILDINGS[building.type].build_seconds,
			"an arrived helper adds more work than the player's solo rate"):
		return false
	if not check(action("work_stop") == "work_stopped", "stop manual construction"):
		return false
	var paused: float = building.progress
	for step in 8:
		sim.advance(0.25)
	if not check(float(building.progress) == paused, "the helper cannot advance the paused construction"):
		return false
	if not check(action("work", [site]) == "working", "resume the same construction"):
		return false
	return until(func() -> bool: return float(building.progress) == 100.0, 10, "finish the same site with the shared construction operation")

func test_production_save(id: String) -> bool:
	if not until(func() -> bool: return not sim.data.npcs[id].get("production", {}).is_empty(), 30, "the resident reserves supplies and starts work at the tailor"):
		return false
	if not check(sim.save() == OK, "save the ongoing production"):
		return false
	var restored := Sim.new()
	if not check(restored.open(0, save_path).is_empty() and restored.data.npcs[id].production.item == "leather"
			and float(restored.data.npcs[id].production.ready_at) > restored.clock, "restore the ongoing production and its remaining time"):
		return false
	restored.last_save = INF
	for step in 80:
		restored.advance(0.25)
	return check(int(restored.data.buildings[chest].stock.get("leather", 0)) == 2,
		"resume the reserved batch and deliver exactly one new leather after reloading")

func test_reload() -> bool:
	var dead := ""
	for id: String in sim.data.animals:
		if sim.data.animals[id].state == "dead":
			dead = id
			break
	if not check(not dead.is_empty() and sim.save() == OK, "persist the hunted animal and world state"):
		return false
	var restored := Sim.new()
	if not check(restored.open(0, save_path).is_empty(), "reload the saved simulation"):
		return false
	var drops: Dictionary = restored.data.drops.duplicate(true)
	var animal: Dictionary = restored.data.animals[dead]
	var position := Vector2(animal.x, animal.y)
	if not check(restored.wildlife.hit(dead, 100.0, position) == "miss" and drops == restored.data.drops,
			"never issue a second set of loot for an already dead animal"):
		return false
	return check(float(animal.respawn_at) > restored.clock and restored.data.npcs.size() == 2, "save the replenishment timer and residents")

func test_network_job(host: Node, resident: String) -> bool:
	var socket := PacketPeerUDP.new()
	if not check(socket.bind(0, "127.0.0.1") == OK, "reserve a local ENet test port"):
		return false
	var port := socket.get_local_port()
	socket.close()
	var reason: String = host.host_named("Поселение", "127.0.0.1", port, "Хост", HOST_KEY, {}, save_path)
	if not check(reason.is_empty() and host.confirm_host_start(), "reopen the saved settlement through ENet"):
		return false
	var branch := Node.new()
	branch.name = "RemoteSettlement"
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	host.name = "Session"
	var guest := Network.new()
	guest.name = "Session"
	branch.add_child(guest)
	var feedback: Array[String] = []
	var snapshots: Array[Dictionary] = []
	guest.feedback.connect(func(result: String) -> void: feedback.append(result))
	guest.snapshot_received.connect(func(frame: Dictionary) -> void: snapshots.assign([frame]))
	if not check(guest.connect_to("127.0.0.1", port, "Лада", OWNER_KEY) == OK, "connect remotely as the saved village owner"):
		return false
	host.set_physics_process(true)
	if not await wait_frames(func() -> bool: return not snapshots.is_empty() and snapshots[0].get("resident_book", {}).get("available", false), "remote owner receives the book at the altar"):
		return false
	var order := {"kind": "pickup", "item": "wood", "destination": chest, "amount": 1, "cell": [origin.x, origin.y]}
	guest.send_action("resident_task", [resident, order])
	if not await wait_frames(func() -> bool: return "task_assigned" in feedback, "host validates a remote resident order"):
		return false
	if not check(host.simulation.data.npcs[resident].task.kind == "pickup", "confirmed remote order belongs to the host simulation"):
		return false
	guest.close()
	host.close(false)
	return true

func nearby_pig() -> Vector2i:
	for animal_id in sim.wildlife.nearby(Vector2(origin), 45.0):
		var animal: Dictionary = sim.data.animals[animal_id]
		var cell := Vector2i(Vector2(animal.x, animal.y).round())
		if animal.species == "pig" and not sim.world.find_path(sim.entrance_of(sim.data.buildings[altar]), cell, sim.footprint, 3200).is_empty():
			return cell
	return NONE

func placed(kind: String, complete := true) -> String:
	var design: Resource = sim.BUILDINGS[kind]
	for radius in range(1, 9):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := origin + Vector2i(x, y)
				if not fixture_fits(anchor, design):
					continue
				var id: String = sim.place_building(owner, kind, anchor, design.cost())
				if complete:
					sim.data.buildings[id].progress = 100.0
					sim.building_finished(sim.data.buildings[id])
				return id
	return ""

func fixture_fits(anchor: Vector2i, design: Resource) -> bool:
	var entrance: Vector2i = anchor + design.entrance
	if not sim.can_move(Vector2(entrance)) or sim.footprint.has(entrance):
		return false
	var blocked: Dictionary = sim.footprint.duplicate()
	for cell in Placement.cells(anchor, design.footprint):
		if cell == origin or not sim.can_build_at(cell):
			return false
		for building in sim.data.buildings.values():
			if sim.entrance_of(building) == cell:
				return false
		blocked[cell] = true
	for building in sim.data.buildings.values():
		var old_entrance: Vector2i = sim.entrance_of(building)
		if old_entrance != origin and sim.world.find_path(origin, old_entrance, blocked, 650).is_empty():
			return false
	return entrance == origin or not sim.world.find_path(origin, entrance, blocked, 650).is_empty()

func stand(building_id: String) -> void:
	var entry: Vector2i = sim.entrance_of(sim.data.buildings[building_id])
	player.x = entry.x
	player.y = entry.y

func action(verb: String, args: Array = []) -> String:
	sim.advance(0.40)
	return sim.command(1, verb, args)

func task(id: String, data: Dictionary) -> String:
	return action("resident_task", [id, data])

func report_frame() -> void:
	sim.refresh_spatial()
	client.session.snapshot_received.emit(sim.snapshot(owner).duplicate(true))

func choose(picker: OptionButton, value: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return

func until(predicate: Callable, seconds: int, label: String) -> bool:
	for step in seconds * 4:
		if predicate.call():
			return true
		sim.advance(0.25)
	for npc in sim.data.npcs.values():
		printerr("resident ", npc.name, " ", npc.get("job_status"), " ", npc.get("job_detail"), " ", npc.get("task"), " ", npc.get("cargo"))
	return check(predicate.call(), label)

func wait_frames(predicate: Callable, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return check(predicate.call(), label)

func check(condition: bool, message: String) -> bool:
	if not condition:
		printerr("RESIDENT_WORK_FAILED ", message)
		quit(1)
	return condition
