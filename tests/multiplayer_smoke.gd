extends SceneTree

const Session = preload("res://scripts/network_system.gd")
const World = preload("res://scripts/world_system.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const BUILD_SITES := {"settlement_center": Vector2i.ZERO, "house": Vector2i(0, -2), "chest": Vector2i(0, 4)}
const NEIGHBORS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
const MINIMUM_STORED_STONE := 3
const SEED := 1848
const TEST_ACCOUNTS := [
	["Smoke Rowan", "00112233445566778899aabbccddeeff0123456789abcdef"],
	["Smoke Wren", "ffeeddccbbaa99887766554433221100fedcba9876543210"],
]


class Client:
	var session: Node
	var id := ""
	var seed := 0
	var frame: Dictionary = {}
	var feedback: Array[String] = []
	var error := ""

	func welcome(player_id: String, world_seed: int) -> void:
		id = player_id
		seed = world_seed

	func receive_snapshot(data: Dictionary) -> void:
		frame = data

	func receive_feedback(message: String) -> void:
		feedback.append(message)

	func disconnected(reason: String) -> void:
		error = reason

	func player(player_id: String = "") -> Dictionary:
		return frame.get("players", {}).get(id if player_id.is_empty() else player_id, {})

	func position() -> Vector2:
		var record := player()
		return Vector2(float(record.get("x", INF)), float(record.get("y", INF)))

	func amount(kind: String) -> int:
		return int(frame.get("inventory", {}).get(kind, -1))

	func item_slot(item: String) -> int:
		var bag: Array = frame.get("bag", [])
		for index in range(bag.size()):
			if bag[index].get("item") == item:
				return index
		return -1

	func drop_at(item: String, cell: Vector2i) -> String:
		var drops: Dictionary = frame.get("drops", {})
		for drop_id: String in drops:
			var drop: Dictionary = drops[drop_id]
			if drop.item == item and Vector2(drop.x, drop.y) == Vector2(cell):
				return drop_id
		return ""


var port := 0
var phase := ""
var receipt_path := ""
var failed := false
var terrain: RefCounted


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
		elif argument.begins_with("--phase="):
			phase = argument.get_slice("=", 1)
		elif argument.begins_with("--receipt="):
			receipt_path = argument.trim_prefix("--receipt=")
	call_deferred("_run")


func _run() -> void:
	create_timer(240.0).timeout.connect(func() -> void: _check(false, "test watchdog timed out"))
	if not _check(port > 0 and phase in ["populate", "restore"] and not receipt_path.is_empty(),
			"Expected --port, --phase and --receipt arguments"):
		return
	terrain = World.new(SEED)
	var first := await _connect_client("First", 0)
	if first == null:
		return
	var second := await _connect_client("Second", 1)
	if second == null:
		return
	if not await _wait_for(
		func() -> bool: return not first.player(second.id).is_empty() and not second.player(first.id).is_empty(),
		"both clients can see each other"
	):
		return
	if phase == "populate":
		await _populate(first, second)
	else:
		_restore(first, second)
		if not failed and await _disconnect_client(first, second):
			second.session.close()
	if not failed:
		await create_timer(0.25).timeout
		print("SMOKE_OK ", phase)
		quit(0)


func _connect_client(branch_name: String, account: int) -> Client:
	var branch := Node.new()
	branch.name = branch_name
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var main := Node.new()
	main.name = "Main"
	branch.add_child(main)
	var client := Client.new()
	client.session = Session.new()
	client.session.name = "Session"
	main.add_child(client.session)
	client.session.welcomed.connect(client.welcome)
	client.session.snapshot_received.connect(client.receive_snapshot)
	client.session.feedback.connect(client.receive_feedback)
	client.session.disconnected.connect(client.disconnected)
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client.session.enter_running_world(), CONNECT_ONE_SHOT)
	client.session.connect_to("127.0.0.1", port, TEST_ACCOUNTS[account][0], TEST_ACCOUNTS[account][1])
	if not await _wait_for(
		func() -> bool: return not client.id.is_empty() and not client.player().is_empty(),
		"connection and first snapshot for " + branch_name
	):
		printerr("Connection status: ", client.error, "; feedback: ", client.feedback)
		return null
	if not _check(client.seed == SEED, "world seed for " + branch_name):
		return null
	return client


func _populate(first: Client, second: Client) -> void:
	var clients: Array[Client] = [first, second]
	var sites: Array[Vector2i] = [Vector2i(first.position()), Vector2i(second.position())]
	if not _check(sites == [Vector2i.ZERO, Vector2i(22, 0)] and first.id != second.id,
			"distinct players and neighboring starting clearings"):
		return
	for client in clients:
		if not _check(client.frame.bag.all(func(slot: Dictionary) -> bool: return slot.is_empty()),
				"players start without weapons or materials in the bag"):
			return
		if not _check(client.frame.drops.get("starter_branch", {}).get("qty") == 3
				and client.frame.drops.get("starter_stone", {}).get("qty") == 7,
				"starter materials for the axe and pickaxe are on the ground within reach"):
			return

	if not await _action(first, "gather", ["wood"], "denied"):
		return
	await create_timer(0.35).timeout
	if not await _action(first, "gather", [sites[1] + World.START_WOOD[0]], "too_far"):
		return
	if not _check(first.amount("wood") == 0, "invalid and remote commands leave inventory unchanged"):
		return
	await create_timer(0.35).timeout
	if not await _paired(clients, "gather", [
		[sites[0] + World.START_WOOD[0]], [sites[1] + World.START_WOOD[0]],
	], "axe_required"):
		return
	if not await _paired(clients, "mine", [
		[sites[0] + World.START_STONE[0]], [sites[1] + World.START_STONE[0]],
	], "pickaxe_required"):
		return
	if not _check(_has_amount(clients, "stone", 0), "bare hands cannot mine stone"):
		return
	for index in range(clients.size()):
		var site := sites[index]
		var entrance: Vector2i = site + Economy.BUILDINGS.settlement_center.entrance
		if not await _walk_route(clients[index], _route_to(clients[index], entrance)):
			return
		if not await _action(clients[index], "build", ["settlement_center", site], "cost"):
			return
		if not await _walk_route(clients[index], _route_to(clients[index], site)):
			return
	if not await _craft_starter_axes(clients):
		return
	var prepared := {}
	for index in range(clients.size()):
		_prepare_colony.call_deferred(clients[index], sites[index], index == 0, prepared)
	if not await _wait_for(func() -> bool: return prepared.size() == clients.size(), "both clients gathered supplies", 170.0):
		return
	if failed:
		return
	print("SMOKE_STEP crafted axes and pickaxes, processed logs, mined stone and crafted both weapons")
	if not await _build_pair(clients, sites, "settlement_center"):
		return
	if not await _wait_for(
		func() -> bool: return first.frame.known_settlements.size() == 2 and second.frame.known_settlements.size() == 2,
		"two separate settlements synchronized to both clients"
	):
		return
	for client in clients:
		if not _check(client.frame.own_settlement.owner == client.id, "settlement belongs to " + client.id):
			return
	if not await _action(first, "build", ["house", sites[1] + BUILD_SITES.house], "too_far"):
		return
	print("SMOKE_STEP validated commands and founded both settlements")
	await create_timer(0.33).timeout

	if not await _build_pair(clients, sites, "house", true):
		return
	if not await _build_pair(clients, sites, "chest"):
		return
	if not await _wait_for(_completed.bind(first, clients), "six completed buildings"):
		return
	if not _check(not _owned_building(first, second.id, "chest").has("stock"), "enemy chest stock is private"):
		return
	var first_stone := first.amount("stone")
	var second_stone := second.amount("stone")
	if not _check(first_stone in range(MINIMUM_STORED_STONE, 11) and second_stone in range(MINIMUM_STORED_STONE, 11),
			"mining left enough stone for one chest transfer"):
		return
	if not await _action(first, "transfer", ["stone", true], "stored:%d" % first_stone):
		return
	if not await _action(second, "transfer", ["stone", true], "stored:%d" % second_stone):
		return
	if not await _wait_for(
		func() -> bool: return (_has_amount(clients, "stone", 0)
			and int(first.frame.stock.stone) == first_stone and int(second.frame.stock.stone) == second_stone),
		"chest transfer conserves stone"
	):
		return
	await create_timer(0.18).timeout
	if not await _action(first, "transfer", ["stone", false], "withdrawn:%d" % first_stone):
		return
	if not await _wait_for(
		func() -> bool: return first.amount("stone") == first_stone and int(first.frame.stock.stone) == 0,
		"withdrawal exchanges stock for the same amount in inventory"
	):
		return
	if not _check(second.amount("stone") == 0 and int(second.frame.stock.stone) == second_stone,
			"withdrawing from the first chest cannot affect the second"):
		return
	await create_timer(0.18).timeout
	if not await _action(first, "transfer", ["stone", true], "stored:%d" % first_stone):
		return
	var visited_camps := {}
	for client in clients:
		if not await _rescue_resident(client, visited_camps):
			return
	if not await _wait_for(func() -> bool: return first.frame.residents.size() == 1 and second.frame.residents.size() == 1,
			"both rescued residents arrive at their settlements", 24.0):
		return
	var first_resident: String = first.frame.residents.keys()[0]
	var second_resident: String = second.frame.residents.keys()[0]
	if not await _paired(clients, "job", [[first_resident, "lumberjack"], [second_resident, "lumberjack"]], "job_assigned"):
		return
	if not await _wait_for(
		func() -> bool: return (
			int(first.frame.population) == 1 and int(second.frame.population) == 1
			and int(first.frame.delivered) > 0 and int(second.frame.delivered) > 0
			and int(first.frame.stock.log) > 0 and int(second.frame.stock.log) > 0
		),
		"both lumberjacks harvested, hauled and deposited logs", 28
	):
		return
	print("SMOKE_STEP completed six buildings, transferred supplies and verified both workers")

	if not await _walk_route(first, _route_to_resource(first, Vector2i(second.position().round()))):
		return
	if not await _wait_for(
		func() -> bool: return absf(float(second.player(first.id).x) - first.position().x) < 0.25,
		"movement visible on the other client"
	):
		return
	var heading := first.position().direction_to(second.position())
	if not await _action(first, "transfer", ["stone", false], "near_warehouse"):
		return
	if not await _equip(first, "stone_sword"):
		return
	var experience_before := int(first.player().xp)
	var health_before := float(second.player().health)
	second.session.send_move(Vector2.ZERO, false, true)
	if not await _wait_for(func() -> bool: return second.player().block, "defender raised a block"):
		return
	if not await _action(first, "attack", [heading], "blocked"):
		return
	if not await _wait_for(
		func() -> bool: return float(second.player().health) == health_before - 6.0 and int(first.player().xp) == experience_before,
		"blocking reduced sword damage from 26 to 6"
	):
		return
	second.session.send_move(Vector2.ZERO, false, false)
	await create_timer(0.67).timeout
	if not await _action(first, "attack", [heading], "hit"):
		return
	if not await _wait_for(
		func() -> bool: return float(second.player().health) == health_before - 32.0 and int(first.player().xp) == experience_before,
		"server-authoritative damage without character experience"
	):
		return
	print("SMOKE_STEP moved across the shared world and hit the second player")
	var first_id := first.id
	var position_before := first.position()
	if not await _disconnect_client(first, second):
		return
	var resumed := await _connect_client("Resumed", 0)
	if resumed == null:
		return
	if not _check(first_id == resumed.id and position_before.distance_to(resumed.position()) < 0.25
			and int(resumed.player().xp) == experience_before and int(resumed.frame.population) == 1,
			"same account restored on reconnect"):
		return
	print("SMOKE_STEP reconnected with the original identity and settlement")

	var first_delivered_before := int(resumed.frame.delivered)
	var second_delivered_before := int(second.frame.delivered)
	var time_before := float(second.frame.game_time)
	if not await _disconnect_client(resumed, second):
		return
	second.session.close()
	await create_timer(16.0).timeout
	var returned_first := await _connect_client("ReturnedFirst", 0)
	if returned_first == null:
		return
	var returned_second := await _connect_client("ReturnedSecond", 1)
	if returned_second == null:
		return
	if not _check(returned_first.id == first_id and returned_second.id == second.id
			and int(returned_first.frame.delivered) > first_delivered_before
			and int(returned_second.frame.delivered) > second_delivered_before
			and float(returned_first.frame.game_time) - time_before >= 15.0,
			"both lumberjacks delivered logs while no players were connected"):
		return
	print("SMOKE_STEP both lumberjacks kept delivering while both players were offline")
	var data := {
		"seed": SEED, "clock": returned_first.frame.game_time,
		"first": returned_first.id, "second": returned_second.id,
		"first_x": returned_first.position().x, "first_y": returned_first.position().y,
		"first_wood": returned_first.amount("wood"), "second_wood": returned_second.amount("wood"),
		"first_logs": returned_first.amount("log"), "second_logs": returned_second.amount("log"),
		"first_bag": returned_first.frame.bag.duplicate(true), "second_bag": returned_second.frame.bag.duplicate(true),
		"first_stored_stone": first_stone, "second_stored_stone": second_stone,
		"first_delivered": returned_first.frame.delivered, "second_delivered": returned_second.frame.delivered,
		"second_health": returned_second.player().health, "first_xp": returned_first.player().xp,
		"buildings": returned_first.frame.buildings.keys(),
		"wood_deposit": _wood_remaining(returned_first),
	}
	if not _check(int(data.wood_deposit) == 0, "depleted deposit recorded"):
		return
	var receipt := FileAccess.open(receipt_path, FileAccess.WRITE)
	if not _check(receipt != null, "write phase receipt"):
		return
	receipt.store_string(JSON.stringify(data))
	receipt.close()
	if await _disconnect_client(returned_first, returned_second):
		returned_second.session.close()


func _craft_starter_axes(clients: Array[Client]) -> bool:
	if not await _paired(clients, "pickup", [["starter_branch"], ["starter_branch"]], "picked_up:3"):
		return false
	await create_timer(0.22).timeout
	if not await _paired(clients, "pickup", [["starter_stone"], ["starter_stone"]], "picked_up:7"):
		return false
	if not await _paired(clients, "craft", [["axe"], ["axe"]], "crafted:axe"):
		return false
	for client in clients:
		if not await _equip(client, "axe"):
			return false
	return true


func _prepare_colony(client: Client, site: Vector2i, check_throttle: bool, prepared: Dictionary) -> void:
	if not await _gather_building_supplies(client, site, check_throttle):
		return
	if not await _walk_route(client, _route_to(client, site)):
		return
	prepared[client.id] = true


func _build_pair(clients: Array[Client], sites: Array[Vector2i], kind: String, check_retry := false) -> bool:
	var requests: Array = []
	for index in range(clients.size()):
		var cell: Vector2i = sites[index] + BUILD_SITES[kind]
		var entrance: Vector2i = cell + Economy.BUILDINGS[kind].entrance
		if not await _walk_route(clients[index], _route_to(clients[index], entrance)):
			return false
		requests.append([kind, cell])
	var before: Dictionary = clients[0].frame.inventory.duplicate()
	if not await _paired(clients, "build", requests, "placed"):
		return false
	if not await _wait_for(
		func() -> bool: return (
			not _owned_building_id(clients[0], clients[0].id, kind).is_empty()
			and not _owned_building_id(clients[1], clients[1].id, kind).is_empty()
		),
		"both construction sites are visible for " + kind
	):
		return false
	var cost: Dictionary = Economy.BUILDINGS[kind].cost()
	if not _check(_owned_building(clients[0], clients[0].id, kind).get("paid") == cost,
			"the construction site records the materials already paid"):
		return false
	for item in cost:
		if not _check(int(before[item]) - clients[0].amount(item) == int(cost[item]), "%s paid once for %s" % [kind, item]):
			return false
	if check_retry:
		await create_timer(0.45).timeout
		if not await _action(clients[0], "build", requests[0], "overlap_building"):
			return false
		for item in cost:
			if not _check(int(before[item]) - clients[0].amount(item) == int(cost[item]), "overlap consumes no second payment"):
				return false
	var work := [[_owned_building_id(clients[0], clients[0].id, kind)], [_owned_building_id(clients[1], clients[1].id, kind)]]
	if not await _paired(clients, "work", work, "working"):
		return false
	return await _wait_for(
		func() -> bool: return (
			float(_owned_building(clients[0], clients[0].id, kind).get("progress", 0.0)) >= 100.0
			and float(_owned_building(clients[1], clients[1].id, kind).get("progress", 0.0)) >= 100.0
		),
		"manual work completed both " + kind,
		18.0
	)


func _gather_building_supplies(client: Client, site: Vector2i, check_throttle: bool) -> bool:
	var needs := {"wood": 8, "stone": MINIMUM_STORED_STONE}
	for kind in BUILD_SITES:
		var cost: Dictionary = Economy.BUILDINGS[kind].cost()
		for item in cost:
			needs[item] = int(needs.get(item, 0)) + int(cost[item])
	for item in ["pickaxe", "stone_knife", "stone_sword"]:
		needs.wood += int(Pack.RECIPES[item].get("wood", 0))
		if item != "pickaxe":
			needs.stone += int(Pack.RECIPES[item].get("stone", 0))
	var logs_to_saw := ceili(float(needs.wood) / Pack.output_amount("wood"))
	var logs_needed := logs_to_saw + int(needs.get("log", 0)) + 1
	var logs_received := 0
	var trees := _candidates(site, "wood")
	var first_tree := site + World.START_WOOD[0]
	trees.erase(first_tree)
	trees.push_front(first_tree)
	for tree in trees:
		var quantity := _resource_left(client, tree, "wood")
		var route := _route_to_resource(client, tree)
		if route.is_empty() or quantity <= 0:
			continue
		if not await _walk_route(client, route):
			return false
		if not await _fell_and_collect(client, tree, quantity, check_throttle and logs_received == 0):
			return false
		logs_received += quantity
		if logs_received >= logs_needed:
			break
	if not _check(logs_received >= logs_needed, "reachable trees supply firewood, tools and buildings"):
		return false
	if not await _wait_for(func() -> bool: return client.amount("log") == logs_received,
			"the collected logs reached the backpack"):
		return false
	if not _check(client.amount("wood") == 0 and client.amount("firewood") == 0,
			"picking up logs never grants processed wood or firewood"):
		return false
	if not await _action(client, "craft", ["firewood"], "crafted:firewood"):
		return false
	if not await _wait_for(
		func() -> bool: return client.amount("firewood") == 3 and client.amount("log") == logs_received - 1 and client.amount("wood") == 0,
		"firewood recipe spends exactly one log"
	):
		return false
	for logs_used in range(1, logs_to_saw + 1):
		await create_timer(0.27).timeout
		if not await _action(client, "craft", ["wood"], "crafted:wood"):
			return false
		var timber := logs_used * Pack.output_amount("wood")
		if not await _wait_for(
			func() -> bool: return (
				client.amount("wood") == timber and client.amount("log") == logs_received - 1 - logs_used
				and client.amount("firewood") == 3
			),
			"sawing consumes one log and grants only timber, total %d" % timber
		):
			return false
	if not await _mine_building_stone(client, site, needs.stone):
		return false
	if not await _collect_hand(client, site, "fiber", int(needs.rope) * int(Pack.RECIPES.rope.fiber)):
		return false
	if not await _collect_hand(client, site, "reed", needs.reed):
		return false
	for _index in range(needs.rope):
		await create_timer(0.27).timeout
		if not await _action(client, "craft", ["rope"], "crafted:rope"):
			return false
	await create_timer(0.27).timeout
	if not await _action(client, "craft", ["stone_knife"], "crafted:stone_knife"):
		return false
	await create_timer(0.27).timeout
	return await _action(client, "craft", ["stone_sword"], "crafted:stone_sword")


func _candidates(site: Vector2i, kind: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy in range(-14, 15):
		for dx in range(-14, 15):
			var cell := site + Vector2i(dx, dy)
			if terrain.resource_at(cell) == kind:
				cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(site) < b.distance_squared_to(site)
	)
	return cells


func _collect_hand(client: Client, site: Vector2i, kind: String, needed: int) -> bool:
	var collected := 0
	for cell in _candidates(site, kind):
		if collected >= needed:
			break
		var quantity := _resource_left(client, cell, kind)
		var route := _route_to_resource(client, cell)
		if quantity <= 0 or route.is_empty():
			continue
		if not await _walk_route(client, route):
			return false
		await create_timer(0.32).timeout
		if not await _action(client, "gather", [cell], "harvested:%s:%d" % [kind, quantity]):
			return false
		collected += quantity
	return _check(collected >= needed, "reachable %s supplies the building recipes" % kind)


func _mine_building_stone(client: Client, site: Vector2i, needed: int) -> bool:
	var first_deposit := site + World.START_STONE[0]
	if not await _walk_route(client, _route_to_resource(client, first_deposit)):
		return false
	if not await _action(client, "mine", [first_deposit], "pickaxe_required"):
		return false
	if not _check(client.amount("stone") == 5, "the axe cannot mine stone"):
		return false
	if not await _action(client, "craft", ["pickaxe"], "crafted:pickaxe") or not await _equip(client, "pickaxe"):
		return false
	if not await _action(client, "gather", [first_deposit], "no_resource"):
		return false
	if not _check(client.amount("stone") == 0, "hand gathering cannot mine stone even with a pickaxe"):
		return false
	var mined := 0
	var deposits := _candidates(site, "stone")
	deposits.erase(first_deposit)
	deposits.push_front(first_deposit)
	for cell in deposits:
		var amount := _resource_left(client, cell, "stone")
		var route := _route_to_resource(client, cell)
		if route.is_empty() or amount <= 0:
			continue
		if not await _walk_route(client, route):
			return false
		if not await _mine_and_collect(client, cell, amount):
			return false
		mined += amount
		if not await _wait_for(func() -> bool: return client.amount("stone") == mined, "mined stone count"):
			return false
		if mined >= needed:
			break
	return _check(mined >= needed, "accessible deposits supply the buildings, weapons and chest test")


func _mine_and_collect(client: Client, cell: Vector2i, quantity: int) -> bool:
	var next_hit := float(client.frame.game_time) + 0.72
	if not await _wait_for(func() -> bool: return float(client.frame.game_time) >= next_hit, "server mine cooldown"):
		return false
	var feedback_index := client.feedback.size()
	var carried := client.amount("stone")
	client.session.send_action("mine", [cell])
	if not await _wait_for(func() -> bool: return client.feedback.size() > feedback_index, "first pickaxe strike"):
		return false
	var first := client.feedback[feedback_index]
	if not _check(first in ["rock_hit:3", "rock_hit:4"], "stone takes four or five pickaxe strikes"):
		return false
	for remaining in range(first.get_slice(":", 1).to_int() - 1, -1, -1):
		next_hit = float(client.frame.game_time) + 0.72
		if not await _wait_for(func() -> bool: return float(client.frame.game_time) >= next_hit, "server mine cooldown"):
			return false
		var expected := "rock_hit:%d" % remaining if remaining > 0 else "rock_broken:stone:%d" % quantity
		if not await _action(client, "mine", [cell], expected):
			return false
	if not await _wait_for(func() -> bool: return not client.drop_at("stone", cell).is_empty(), "broken deposit spawns physical rocks"):
		return false
	return _check(client.amount("stone") == carried, "mining does not put rocks into the inventory") \
		and await _action(client, "pickup", [client.drop_at("stone", cell)], "picked_up:%d" % quantity)


func _resource_left(client: Client, cell: Vector2i, kind: String) -> int:
	var key := "%d,%d" % [cell.x, cell.y]
	return int(client.frame.deposits.get(key, {}).get("left", terrain.resource_amount(cell, kind)))


func _fell_and_collect(client: Client, tree: Vector2i, amount: int, check_throttle: bool) -> bool:
	await create_timer(0.53).timeout
	var before := client.feedback.size()
	client.session.send_action("gather", [tree])
	if check_throttle:
		client.session.send_action("gather", [tree])
	if not await _wait_for(func() -> bool: return client.feedback.size() > before, "first axe strike"):
		return false
	var first := client.feedback[before]
	if not _check(first in ["chopped:3", "chopped:4"], "tree takes four or five strikes"):
		return false
	var hits_left := first.get_slice(":", 1).to_int()
	for remaining in range(hits_left - 1, -1, -1):
		await create_timer(0.54).timeout
		if check_throttle and remaining == hits_left - 1:
			if not _check(client.feedback.size() == before + 1, "duplicate axe commands count as one strike"):
				return false
		var expected := "chopped:%d" % remaining if remaining > 0 else "tree_felled:%d" % amount
		if not await _action(client, "gather", [tree], expected):
			return false
	if not await _wait_for(func() -> bool: return not client.drop_at("log", tree).is_empty(), "felled tree drops logs"):
		return false
	return await _action(client, "pickup", [client.drop_at("log", tree)], "picked_up:%d" % amount)

func _equip(client: Client, item: String) -> bool:
	if not await _wait_for(func() -> bool: return client.item_slot(item) >= 0, "crafted %s in the bag" % item):
		return false
	if client.item_slot(item) >= Pack.HOTBAR_COUNT:
		if not await _action(client, "slot_move", [client.item_slot(item), Pack.HOTBAR_COUNT - 1], "moved"):
			return false
		if not await _wait_for(func() -> bool: return client.item_slot(item) < Pack.HOTBAR_COUNT, "moved %s to the hotbar" % item):
			return false
	client.session.send_action("equip", [client.item_slot(item)])
	return await _wait_for(func() -> bool: return client.player().get("held_item") == item, "equipped " + item)


func _rescue_resident(client: Client, visited_camps: Dictionary) -> bool:
	if not await _equip(client, "stone_sword"):
		return false
	var home := Vector2i(client.position().round())
	var camp_id := ""
	var best: Array[Vector2i] = []
	var camps: Dictionary = client.frame.get("camps", {})
	for id: String in camps:
		if visited_camps.has(id) or int(camps[id].get("captives", 0)) == 0:
			continue
		var route := _route_to(client, Vector2i(_record_point(camps[id])))
		if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
			camp_id = id
			best = route
	if not _check(not camp_id.is_empty(), "find a reachable camp for " + client.id):
		return false
	visited_camps[camp_id] = true
	if not await _walk_route(client, best) or not await _defeat_camp_guards(client, camp_id):
		return false
	var captives: Dictionary = client.frame.get("captives", {})
	for id: String in captives:
		var captive: Dictionary = captives[id]
		if captive.camp_id != camp_id or not str(captive.owner).is_empty():
			continue
		if not await _walk_route(client, _route_to(client, Vector2i(_record_point(captive)))):
			return false
		if not await _action(client, "rescue", [id], "rescued"):
			return false
		return await _walk_route(client, _route_to(client, home))
	return _check(false, "find an unclaimed captive in " + camp_id)


func _defeat_camp_guards(client: Client, camp_id: String) -> bool:
	for attempt in range(8):
		var camp: Dictionary = client.frame.get("camps", {}).get(camp_id, {})
		if int(camp.get("remaining", -1)) == 0:
			return true
		var guard_id := ""
		var nearest := INF
		var bandits: Dictionary = client.frame.get("bandits", {})
		for id: String in bandits:
			var guard: Dictionary = bandits[id]
			if guard.get("camp_id") != camp_id:
				continue
			var distance := client.position().distance_to(_record_point(guard))
			if distance < nearest:
				guard_id = id
				nearest = distance
		if not _check(not guard_id.is_empty(), "see the remaining camp bandit"):
			return false
		if nearest > 1.5:
			if not await _walk_route(client, _route_to_resource(client, Vector2i(_record_point(bandits[guard_id]).round()))):
				return false
		if not await _wait_for(func() -> bool: return float(client.player().stamina) >= 14.0, "recover stamina for another swing"):
			return false
		var guard: Dictionary = client.frame.bandits[guard_id]
		var heading := client.position().direction_to(_record_point(guard))
		var expected := "bandit_defeated" if float(guard.health) <= 26.0 else "bandit_hit"
		if not await _action(client, "attack", [heading if not heading.is_zero_approx() else Vector2.RIGHT, guard_id], expected):
			return false
		await create_timer(0.67).timeout
	return _check(false, "defeat all bandits at " + camp_id)


func _record_point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))


func _route_to(client: Client, goal: Vector2i) -> Array[Vector2i]:
	var start := Vector2i(client.position().round())
	if start == goal:
		return [goal]
	var blocked := {}
	for building: Dictionary in client.frame.buildings.values():
		if float(building.progress) >= 100.0 and Economy.BUILDINGS[building.type].blocking:
			var anchor := Vector2i(int(building.x), int(building.y))
			var size: Vector2i = Economy.BUILDINGS[building.type].footprint
			for y in range(size.y):
				for x in range(size.x):
					blocked[anchor + Vector2i(x, y)] = true
	return terrain.find_path(start, goal, blocked)


func _route_to_resource(client: Client, cell: Vector2i) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for dir: Vector2i in NEIGHBORS:
		var route := _route_to(client, cell + dir)
		if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
			best = route
	return best


func _walk_route(client: Client, route: Array[Vector2i]) -> bool:
	if not _check(not route.is_empty(), "walkable route for " + client.id):
		return false
	var previous := Vector2i(client.position().round())
	for index in range(route.size()):
		var cell := route[index]
		var is_turn := index == route.size() - 1 or cell - previous != route[index + 1] - cell
		if is_turn and not await _move_near(client, Vector2(cell), 0.25, 0.43):
			return false
		previous = cell
	return true


func _move_near(client: Client, target: Vector2, stop_distance: float, max_distance: float) -> bool:
	var deadline := Time.get_ticks_msec() + 12000
	while client.position().distance_to(target) > stop_distance and Time.get_ticks_msec() < deadline:
		var offset := target - client.position()
		client.session.send_move(offset.limit_length(), offset.length() > 3.0, false)
		await create_timer(0.08).timeout
	client.session.send_move(Vector2.ZERO, false, false)
	await create_timer(0.22).timeout
	return _check(client.position().distance_to(target) <= max_distance, "%s reached %s" % [client.id, target])


func _inventory_state(bag: Array) -> Array:
	var state := []
	for slot: Dictionary in bag:
		if slot.is_empty():
			state.append({})
			continue
		var durabilities: Array[int] = []
		for remaining in slot.get("durabilities", []):
			durabilities.append(int(remaining))
		state.append({"item": str(slot.item), "qty": int(slot.qty), "durabilities": durabilities})
	return state


func _restore(first: Client, second: Client) -> void:
	var receipt = JSON.parse_string(FileAccess.get_file_as_string(receipt_path))
	if not _check(receipt is Dictionary, "read phase receipt"):
		return
	if not _check(first.id == receipt.first and second.id == receipt.second, "both accounts retained their IDs"):
		return
	if not _check(first.position().distance_to(Vector2(receipt.first_x, receipt.first_y)) < 0.25,
			"player position survived restart"):
		return
	if not _check(float(second.player().health) == float(receipt.second_health)
			and int(first.player().xp) == int(receipt.first_xp),
			"health and experience survived restart"):
		return
	if not _check(first.amount("wood") == int(receipt.first_wood) and second.amount("wood") == int(receipt.second_wood),
			"inventories survived restart"):
		return
	if not _check(first.amount("log") == int(receipt.first_logs) and second.amount("log") == int(receipt.second_logs),
			"raw logs survived restart"):
		return
	if not _check(_inventory_state(first.frame.bag) == _inventory_state(receipt.first_bag)
			and _inventory_state(second.frame.bag) == _inventory_state(receipt.second_bag),
			"all inventory slots and surviving weapon durability match the state before restart"):
		return
	if not _check(first.frame.own_settlement.owner == first.id and second.frame.own_settlement.owner == second.id
			and first.frame.known_settlements.size() == 2 and _completed(first, [first, second]),
			"both settlements and all completed buildings survived restart"):
		return
	for building_id in receipt.buildings:
		if not _check(first.frame.buildings.has(building_id), "preserved building " + str(building_id)):
			return
	if not _check(int(first.frame.population) == 1 and int(second.frame.population) == 1
			and int(first.frame.delivered) >= int(receipt.first_delivered)
			and int(second.frame.delivered) >= int(receipt.second_delivered)
			and int(first.frame.stock.stone) == int(receipt.first_stored_stone)
			and int(second.frame.stock.stone) == int(receipt.second_stored_stone),
			"workers, deliveries and stored goods survived restart"):
		return
	var wood_remaining := _wood_remaining(first)
	if not _check(wood_remaining >= 0 and wood_remaining <= int(receipt.wood_deposit)
			and float(first.frame.game_time) >= float(receipt.clock), "deposits and world clock survived restart"):
		return
	print("SMOKE_STEP restored world on the restarted dedicated server")


func _disconnect_client(client: Client, observer: Client) -> bool:
	client.session.close()
	return await _wait_for(func() -> bool: return observer.player(client.id).is_empty(),
		"disconnection replicated for " + client.id, 9)


func _wood_remaining(client: Client) -> int:
	return int(client.frame.deposits.get("-2,-1", {}).get("left", -1))


func _paired(clients: Array[Client], action: String, args: Array, expected: String) -> bool:
	var before := [clients[0].feedback.size(), clients[1].feedback.size()]
	for index in range(clients.size()):
		clients[index].session.send_action(action, args[index])
	for index in range(clients.size()):
		if not await _expect_feedback(clients[index], before[index], action, expected):
			return false
	return true


func _action(client: Client, action: String, args: Array, expected: String) -> bool:
	var before := client.feedback.size()
	client.session.send_action(action, args)
	return await _expect_feedback(client, before, action, expected)


func _expect_feedback(client: Client, before: int, action: String, expected: String) -> bool:
	if not await _wait_for(
		func() -> bool: return client.feedback.size() > before,
		"%s feedback for %s" % [action, client.id]
	):
		return false
	return _check(client.feedback[before] == expected,
		"%s feedback expected %s, received %s" % [action, expected, client.feedback[before]])


func _has_amount(clients: Array[Client], kind: String, amount: int) -> bool:
	return clients[0].amount(kind) == amount and clients[1].amount(kind) == amount


func _completed(observer: Client, owners: Array[Client]) -> bool:
	for owner in owners:
		for kind in BUILD_SITES:
			var building := _owned_building(observer, owner.id, kind)
			if float(building.get("progress", 0.0)) < 100.0:
				return false
	return true


func _owned_building(observer: Client, owner: String, kind: String) -> Dictionary:
	return observer.frame.get("buildings", {}).get(_owned_building_id(observer, owner, kind), {})


func _owned_building_id(observer: Client, owner: String, kind: String) -> String:
	var buildings: Dictionary = observer.frame.get("buildings", {})
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if building.owner == owner and building.type == kind:
			return id
	return ""


func _wait_for(condition: Callable, description: String, timeout: float = 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await create_timer(0.025).timeout
	return _check(condition.call(), description)


func _check(condition: bool, description: String) -> bool:
	if not condition:
		failed = true
		push_error("SMOKE_FAILED " + description)
		quit(1)
	return condition
