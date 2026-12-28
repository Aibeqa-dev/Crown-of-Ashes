extends SceneTree

const ClientScene = preload("res://Client.tscn")
const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Placement = preload("res://scripts/building_placement.gd")
const ResidentFixture = preload("res://tests/resident_fixture.gd")
const OWNER_KEY := "babababababababababababababababababababababababa"
const STEP := 0.25

var session: Node
var client: Node
var sim: RefCounted
var owner := ""
var altar := ""
var chest := ""
var workers: Array[String] = []
var guard := ""
var save_path := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	session = Network.new()
	root.add_child(session)
	client = ClientScene.instantiate()
	client.bind(session, {"lang": "ru", "skip-prologue": true})
	root.add_child(client)
	save_path = "user://resident-priorities-%s.json" % Time.get_ticks_usec()
	if not open_world():
		return
	await process_frame
	if not setup_village() or not check_tree_claims() or not check_replacement() or not check_raid() or not check_bandages():
		return
	session.close(false)
	for extension in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + extension))
	print("RESIDENT_PRIORITIES_OK distinct trees, depleted target, spare and crafted axes, raid shelter and recovery after save, guard combat, bandages, critical health and resuming work")
	quit(0)

func open_world() -> bool:
	if not check(session.host_solo("Алёна", OWNER_KEY, {}, save_path).is_empty(), "open the local world"):
		return false
	session.set_physics_process(false)
	sim = session.simulation
	owner = session.local_player_id
	return true

func setup_village() -> bool:
	altar = build_fixture("settlement_center")
	chest = build_fixture("warehouse")
	if not check(not "" in [altar, chest, build_fixture("house"), build_fixture("house"), build_fixture("house"), build_fixture("watchtower")],
			"find reachable sites for the altar, stock, homes and guard post"):
		return false
	stand_at_altar()
	for index in 3:
		if not check(ResidentFixture.arriving(sim, sim.settlement_owner(owner), "Житель %d" % (index + 1)) == "rescued", "send rescued resident %d to their home" % (index + 1)):
			return false
	var residents: Array = sim.data.npcs.keys()
	if not until(func() -> bool: return sim.data.npcs.values().all(func(npc: Dictionary) -> bool: return npc.get("arrived", true)),
			24, "residents reach the village"):
		return false
	workers.assign(residents.slice(0, 2))
	guard = residents[2]
	stock().axe = 2
	show_world()
	client._play_key(client.settings.key("settlement"))
	return check(client.panel == "resident_book" and client.resident_book.data.residents.size() == 3, "open the ordinary book at the altar")

func check_tree_claims() -> bool:
	var book: Control = client.resident_book
	for id in workers:
		pick(book.resident_picker, id)
		pick(book.job_picker, "gather")
		pick(book.item_picker, "log")
		book.amount.value = 100
		book.submit.pressed.emit()
		sim.advance(0.30)
		show_world()
		if not check(sim.data.npcs[id].task.get("kind") == "gather", "assign both residents from the book"):
			return false
	if not until(func() -> bool: return not tree_claim(workers[0]).is_empty() and not tree_claim(workers[1]).is_empty(),
			32, "both woodcutters find a tree"):
		return false
	var first := tree_claim(workers[0])
	var other := tree_claim(workers[1])
	if not check(first != other, "two residents reserve different trees"):
		return false
	var parts := first.split(":")
	var cut := Vector2i(int(parts[1]), int(parts[2]))
	sim.take_resource(cut, "wood", sim.resource_left(cut, "wood"))
	return until(func() -> bool: return not tree_claim(workers[0]).is_empty() and tree_claim(workers[0]) != first,
			24, "a resident abandons a depleted tree and finds the next reachable one")

func check_replacement() -> bool:
	var npc: Dictionary = sim.data.npcs[workers[0]]
	if not check(npc.auto_gear and command("resident_gear", [workers[0], false]) == "gear_disabled",
			"new residents enable self-equipment and respect the explicit off switch"):
		return false
	stock().axe = 1
	var collected := timber_collected(npc)
	put_axe_at_last_hit(npc)
	if not until(func() -> bool: return npc.get("tool", "").is_empty(), 20, "the equipped axe breaks after one more real swing"):
		return false
	if not until(func() -> bool: return npc.tool == "axe" and int(stock().get("axe", 0)) == 0 and timber_collected(npc) > collected,
			45, "the resident fetches a spare axe and resumes collecting logs"):
		return false
	put_axe_at_last_hit(npc)
	if not until(func() -> bool: return npc.tool.is_empty(), 32, "the fetched spare also wears out"):
		return false
	stock().branch = 3
	stock().stone = 2
	for step in 16:
		sim.advance(STEP)
	if not check(npc.tool.is_empty() and int(stock().branch) == 3 and int(stock().stone) == 2,
			"disabled self-equipment leaves the replacement ingredients in storage"):
		return false
	if not check(command("resident_gear", [workers[0], true]) == "gear_enabled", "enable self-equipment again"):
		return false
	stock().branch = 0
	stock().stone = 0
	if not until(func() -> bool: return npc.get("gear_request") == "axe" and npc.tool.is_empty(),
			32, "missing ingredients leave a replacement axe request"):
		return false
	show_world()
	pick(client.resident_book.resident_picker, workers[0])
	if not check(client.resident_book.details.text.contains("Запрошено"), "the book shows the requested tool during the blockage"):
		return false
	collected = timber_collected(npc)
	stock().branch = 3
	stock().stone = 2
	return until(func() -> bool: return npc.tool == "axe" and not npc.has("gear_request") and timber_collected(npc) > collected,
			55, "after ingredients arrive, the resident crafts an axe and resumes work") \
		and check(int(stock().get("branch", 0)) == 0 and int(stock().get("stone", 0)) == 0, "replacement consumes the actual recipe once")

func check_raid() -> bool:
	if not check(command("resident_task", [guard, {"kind": "guard"}]) == "task_assigned", "assign the third resident to guard duty"):
		return false
	if not check(command("resident_gear", [workers[1], false]) == "gear_disabled", "keep one resident's auto-equipment disabled"):
		return false
	var worker: Dictionary = sim.data.npcs[workers[0]]
	if not until(func() -> bool: return int(worker.cargo.get("log", 0)) > 0, 32, "a resident is carrying logs when the raid starts"):
		return false
	var done := int(worker.task.done)
	var carried := int(worker.cargo.log)
	sim.clock = float(sim.data.first_raid.due_at) - STEP
	sim.advance(STEP)
	if not until(civilians_sheltered, 30, "both workers take cover in reachable homes during a real raid"):
		return false
	if not check(int(worker.task.done) == done and int(worker.cargo.get("log", 0)) == carried,
			"sheltering preserves both job progress and undelivered logs"):
		return false
	show_world()
	if not check(client.frame.resident_book.residents.has(workers[0]) and not client.frame.npcs.has(workers[0]),
			"a resident in shelter is in the book and indoors on the map"):
		return false
	if not until(func() -> bool: return sim.data.npcs[guard].get("job_status") == "defending" and bandits_took_damage(),
			34, "the guard leaves the post to fight the attackers"):
		return false
	if not check(sim.save() == OK, "save while the workers are sheltered"):
		return false
	session.close(false)
	if not open_world():
		return false
	if not until(civilians_sheltered, 16, "sheltering continues after reload while the raid is active"):
		return false
	worker = sim.data.npcs[workers[0]]
	if not check(int(worker.task.done) == done and int(worker.cargo.get("log", 0)) == carried and not sim.data.npcs[workers[1]].auto_gear,
			"recover prior progress, cargo and the explicit auto-equipment setting from the save"):
		return false
	worker.health = 25.0
	stock().remedy = 2
	Pack.add(worker.bag, "bandage", 1)
	sim.advance(STEP)
	if not check(float(worker.health) == 25.0 and int(Pack.summary(worker.bag).get("bandage", 0)) == 1,
			"the bandage is held until the worker is safe from the raid"):
		return false
	if not finish_raid():
		return false
	if not until(func() -> bool: return str(worker.get("job_status", "")) in ["seeking_care", "recovering_care"],
			12, "an injured resident treats their health after the threat ends"):
		return false
	return until(func() -> bool: return float(worker.health) >= 70.0 and timber_collected(worker) > done + carried,
			140, "treatment finishes and the resident returns to collecting for the original task") \
		and check(int(Pack.summary(worker.bag).get("bandage", 0)) == 0 and int(stock().remedy) < 2,
			"the worker used the carried bandage and fell back to the stocked remedy")

func heal_others() -> void:
	for id: String in sim.data.npcs:
		if id != workers[0]:
			var other: Dictionary = sim.data.npcs[id]
			other.health = other.get("max_health", 100.0)

func check_bandages() -> bool:
	var npc: Dictionary = sim.data.npcs[workers[0]]
	# Test one patient's supplies after the raid without competing injured residents.
	heal_others()
	npc.health = 55.0
	Pack.add(npc.bag, "fiber", 2)
	Pack.add(npc.bag, "herbs", 1)
	if not until(func() -> bool: return float(npc.health) == 70.0, 5, "craft and use a bandage from the resident's bag"):
		return false
	var bag := Pack.summary(npc.bag)
	if not check(int(bag.get("fiber", 0)) == 0 and int(bag.get("herbs", 0)) == 0 and int(bag.get("bandage", 0)) == 0,
			"one bandage consumes two fibers and one herb and is itself consumed"):
		return false
	var extra_chest := build_fixture("warehouse")
	if not check(not extra_chest.is_empty(), "find an accessible supply chest for the herb"):
		return false
	Pack.add(npc.bag, "fiber", 1)
	stock().fiber = 1
	var herbs: Dictionary = sim.data.buildings[extra_chest].stock
	herbs.herbs = 1
	npc.health = 55.0
	if not until(func() -> bool: return float(npc.health) == 70.0, 35, "fetch split supplies and use a bandage for a moderate wound"):
		return false
	bag = Pack.summary(npc.bag)
	if not check(int(stock().fiber) == 0 and int(herbs.herbs) == 0 and int(bag.get("fiber", 0)) == 0 \
			and int(bag.get("herbs", 0)) == 0 and int(bag.get("bandage", 0)) == 0,
			"crafting charged the bag and both local chests exactly once"):
		return false
	# A felled tree may have hit somebody meanwhile.
	heal_others()
	stock().bandage = 1
	npc.health = 55.0
	if not until(func() -> bool: return float(npc.health) == 70.0, 25, "fetch and use a ready bandage from storage"):
		return false
	if not check(int(stock().bandage) == 0 and int(Pack.summary(npc.bag).get("bandage", 0)) == 0,
			"a bandage from stock is spent on the wound"):
		return false
	stock().remedy = 0
	for building: Dictionary in sim.data.buildings.values():
		if building.type in ["shelter", "house", "player_house"]:
			building.progress = 99.0
	npc.health = 25.0
	var collected := timber_collected(npc)
	return until(func() -> bool: return timber_collected(npc) > collected, 75,
			"keep working when no bandage, remedy or resting place is reachable")

func finish_raid() -> bool:
	var player: Dictionary = sim.data.players[owner]
	var slot := -1
	Pack.add(player.bag, "stone_sword", 1)
	for index in player.bag.size():
		if player.bag[index].get("item") == "stone_sword":
			slot = index
			break
	if not check(slot >= 0 and slot < Pack.HOTBAR_COUNT, "arm the test player"):
		return false
	player.equipped = slot
	for id: String in sim.data.bandits.keys():
		if sim.data.bandits[id].get("raid_id") != sim.data.first_raid.id:
			continue
		for _swing in 8:
			if not sim.data.bandits.has(id):
				break
			player.x = sim.data.bandits[id].x
			player.y = sim.data.bandits[id].y
			player.stamina = 100.0
			sim.clock += 0.6
			sim.command(1, "attack", [Vector2.DOWN, id])
	stand_at_altar()
	return check(sim.raid.summary().state == "completed", "defeat the wave with the ordinary attack action")

func civilians_sheltered() -> bool:
	return workers.all(func(id: String) -> bool: return sim.data.npcs[id].get("job_status") == "sheltered")

func bandits_took_damage() -> bool:
	return int(sim.raid.summary().remaining) < int(sim.data.first_raid.size) or sim.data.bandits.values().any(
		func(bandit: Dictionary) -> bool: return bandit.get("raid_id") == sim.data.first_raid.id and float(bandit.health) < float(bandit.max_health))

func tree_claim(id: String) -> String:
	var claims: Dictionary = sim.worker_system.jobs.claims
	for key: String in claims:
		if key.begins_with("resource:") and claims[key] == id:
			return key
	return ""

func timber_collected(npc: Dictionary) -> int:
	var order: Dictionary = npc.get("task", {})
	if order.is_empty():
		order = npc.get("last_task", {})
	return int(order.get("done", 0)) + int(npc.get("cargo", {}).get("log", 0))

func put_axe_at_last_hit(npc: Dictionary) -> void:
	npc.erase("tool_durability")
	npc.tool_wear = {"axe": Jobs.TOOL_SWINGS.axe - 1}

func stock() -> Dictionary:
	return sim.data.buildings[chest].stock

func stand_at_altar() -> void:
	var entry: Vector2i = sim.entrance_of(sim.data.buildings[altar])
	sim.data.players[owner].x = entry.x
	sim.data.players[owner].y = entry.y

func command(action: String, args: Array) -> String:
	sim.advance(0.40)
	return sim.command(1, action, args)

func show_world() -> void:
	sim.refresh_spatial()
	session.snapshot_received.emit(sim.snapshot(owner).duplicate(true))

func pick(picker: OptionButton, value: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return

func build_fixture(kind: String) -> String:
	var design: Resource = sim.BUILDINGS[kind]
	for radius in range(0, 12):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := Vector2i(x, y)
				var entrance := anchor + Vector2i(design.entrance)
				if not sim.can_move(Vector2(entrance)) or sim.footprint.has(entrance):
					continue
				var cells := Placement.cells(anchor, design.footprint)
				if cells.any(func(cell: Vector2i) -> bool: return not sim.can_build_at(cell, false)):
					continue
				if sim.data.buildings.values().any(func(building: Dictionary) -> bool: return sim.entrance_of(building) in cells):
					continue
				if kind != "settlement_center":
					var blocked: Dictionary = sim.footprint.duplicate()
					for cell in cells:
						blocked[cell] = true
					var entry: Vector2i = sim.entrance_of(sim.data.buildings[altar])
					if sim.world.find_path(entry, entrance, blocked, 650).is_empty():
						continue
				var id: String = sim.place_building(sim.settlement_owner(owner), kind, anchor, {})
				sim.data.buildings[id].progress = 100.0
				sim.building_finished(sim.data.buildings[id])
				return id
	return ""

func until(predicate: Callable, seconds: int, label: String) -> bool:
	for step in seconds * 4:
		if predicate.call():
			return true
		sim.advance(STEP)
	if not predicate.call():
		for npc in sim.data.npcs.values():
			printerr(npc.name, " ", npc.get("job_status"), " ", npc.get("job_detail"), " ", npc.get("tool"), " ", npc.get("cargo"), " ", npc.get("task"))
	return check(predicate.call(), label)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("RESIDENT_PRIORITIES_FAILED ", label)
		quit(1)
	return condition
