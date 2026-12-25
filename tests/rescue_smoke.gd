extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const World = preload("res://scripts/world_system.gd")
const Saves = preload("res://scripts/save_system.gd")
const Session = preload("res://scripts/network_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Services = preload("res://scripts/settlement_services.gd")
const WorldScene = preload("res://World3D.tscn")
const HOST_TOKEN := "010101010101010101010101010101010101010101010101"
const GUEST_TOKEN := "020202020202020202020202020202020202020202020202"

var host_frame := {}
var guest_frame := {}
var guest_feedback := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var base := "user://rescue-test-%d" % Time.get_ticks_usec()
	if not check_rescue(base + ".json") \
			or not check_old_world(base + "-legacy.json", World.SETTLEMENT_LAYOUT, Saves.RAID_VERSION) \
			or not check_old_world(base + "-compact.json", World.COMPACT_LAYOUT, Saves.TEAM_SETTLEMENT_VERSION) \
			or not await check_campfire(base + "-fire.json") or not await check_network(base + "-net.json"):
		return
	for suffix in [".json", "-legacy.json", "-compact.json", "-fire.json", "-net.json"]:
		for backup in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(base + suffix + backup))
	print("RESCUE_SMOKE_OK large world, reachable camps, guard loot, rescue, saved claim, ledger, campfire, old map boundaries and ENet")
	quit(0)

func check_rescue(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, path).is_empty() and int(sim.data.layout) == World.LARGE_LAYOUT
			and sim.world.map_bounds() == Rect2i(-48, -32, 224, 176), "a new world uses the large layout"):
		return false
	var owner := sim.login(1, HOST_TOKEN, "Алёна")
	var player: Dictionary = sim.data.players[owner]
	var spawn := Vector2i(Sim.position(player))
	var bounds: Rect2i = sim.world.map_bounds()
	if not check(sim.world.contains_cell(spawn) and sim.world.contains_cell(World.COMPACT_BOUNDS.end)
			and not sim.world.contains_cell(bounds.end) and not sim.can_move(Vector2(bounds.end)),
			"the larger island extends beyond the old boundary and has a blocked outer edge"):
		return false
	if not check(sim.command(1, "hire", []) == "denied" and sim.data.rescue_camps.size() >= 2, "camps are available before the raid and the hire command is gone"):
		return false
	var camp_id := closest_camp(sim, spawn)
	var camp: Dictionary = sim.data.rescue_camps[camp_id]
	var captive_id: String = camp.captives[0]
	var captive: Dictionary = sim.data.captives[captive_id]
	var rescued_name: String = captive.name
	var camp_crews: Array = sim.data.bandits.values()
	if not check(camp_crews.any(func(enemy: Dictionary) -> bool: return enemy.get("variant") == "sentry")
			and camp_crews.any(func(enemy: Dictionary) -> bool: return enemy.get("variant") == "enforcer"), "the map has both enemy types"):
		return false
	var where := Sim.position(captive)
	var route: Array[Vector2i] = sim.world.find_path(spawn, Vector2i(where), sim.footprint)
	if not check(not route.is_empty() and route.size() <= 36 and sim.snapshot(owner).camps.has(camp_id), "a marked captive camp is within reach of the starting area"):
		return false
	if not check(sim.command(1, "rescue", [captive_id]) == "too_far", "reject remote release"):
		return false
	move(player, where)
	sim.advance(0.4)
	if not check(sim.command(1, "rescue", [captive_id]) == "captive_guarded" and captive.owner.is_empty(), "the captive stays guarded until the last enemy falls"):
		return false
	var health := float(player.health)
	for _step in 12:
		sim.advance(0.125)
		if float(player.health) < health:
			break
	if not check(float(player.health) < health, "camp enemies fight outside of the scheduled raid"):
		return false
	Pack.add(player.bag, "axe", 1)
	player.equipped = 0
	var defenders: Array = camp.guards.duplicate()
	for guard_id: String in defenders:
		if not beat_enemy(sim, player, guard_id):
			return false
	if not check(camp.guards.is_empty() and sim.data.drops.size() >= defenders.size() and sim.raid.summary().state == "scheduled",
			"camp victory drops loot and leaves the scheduled raid alone"):
		return false
	move(player, where)
	var supplies := Pack.summary(player.bag)
	if not check(sim.command(1, "rescue", [captive_id]) == "rescue_found_first" and captive.owner == sim.settlement_owner(owner) and Pack.summary(player.bag) == supplies
			and sim.data.npcs.is_empty(), "free the captive without paying even before founding a settlement"):
		return false
	var camps_before: int = sim.data.rescue_camps.size()
	if not check(sim.save() == OK, "save the rescued person who is waiting for a home"):
		return false
	sim = Sim.new()
	if not check(sim.open(0, path).is_empty() and int(sim.data.layout) == World.LARGE_LAYOUT
			and sim.world.map_bounds() == bounds, "reload the large world with the same boundaries"):
		return false
	owner = sim.login(1, HOST_TOKEN, "Алёна")
	player = sim.data.players[owner]
	if not check(sim.data.captives[captive_id].owner == sim.settlement_owner(owner) and sim.data.rescue_camps.size() == camps_before
			and sim.data.rescue_camps[camp_id].guards.is_empty(), "reload keeps the rescued person and the defeated guards without duplicating camps"):
		return false
	var guest := sim.login(2, GUEST_TOKEN, "Богдан")
	move(sim.data.players[guest], where)
	if not check(sim.command(2, "rescue", [captive_id]) == "rescue_found_first"
			and sim.data.captives[captive_id].owner == sim.settlement_owner(owner), "a second player keeps the rescued person in the same settlement"):
		return false
	sim.logout(2)
	var altar := finish_building(sim, owner, "settlement_center", spawn)
	if not check(sim.command(1, "rescue", [captive_id]) == "rescue_needs_home", "the liberated person waits for a finished home"):
		return false
	var bed := finish_building(sim, owner, "house", spawn + Vector2i(3, 2))
	move(player, Vector2(sim.entrance_of(sim.data.buildings[altar])))
	sim.advance(1.1)
	if not check(sim.data.npcs.size() == 1 and not sim.data.captives.has(captive_id), "the rescued person leaves for the village when housing is ready"):
		return false
	var resident_id: String = sim.data.npcs.keys()[0]
	var resident: Dictionary = sim.data.npcs[resident_id]
	if not check(not sim.snapshot(owner).resident_book.residents.has(resident_id) and resident.name == rescued_name and resident.home == bed,
			"the named person stays out of the book while travelling"):
		return false
	for _step in 160:
		sim.advance(0.25)
		if resident.get("arrived", true):
			break
	return check(sim.snapshot(owner).resident_book.residents.has(resident_id), "arrival adds the rescued resident to the altar book") \
		and check(Pack.summary(player.bag) == supplies, "releasing the captive and settling their home charges no materials")

func check_old_world(path: String, layout: int, version: int) -> bool:
	var legacy := Sim.new()
	if not check(legacy.open(1848, path).is_empty(), "make a legacy-format fixture"):
		return false
	legacy.data.version = version
	legacy.data.layout = layout
	legacy.data.erase("rescue_camps")
	legacy.data.erase("captives")
	legacy.data.erase("rescue_origins")
	if not check(legacy.save() == OK, "write the legacy-format world"):
		return false
	var loaded := Sim.new()
	var compact := layout == World.COMPACT_LAYOUT
	var bounds := World.COMPACT_BOUNDS if compact else Rect2i()
	if not check(loaded.open(0, path).is_empty() and int(loaded.data.layout) == layout
			and loaded.world.map_bounds() == bounds
			and loaded.world.contains_cell(World.COMPACT_BOUNDS.end - Vector2i.ONE)
			and loaded.world.contains_cell(World.COMPACT_BOUNDS.end) == (not compact),
			"layout %d retains its original map boundaries" % layout):
		return false
	loaded.login(1, HOST_TOKEN, "Алёна")
	return check(not loaded.data.rescue_camps.is_empty(), "an old world also receives camps")

func check_campfire(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, path).is_empty(), "open a world with a bandit camp"):
		return false
	var owner := sim.login(1, HOST_TOKEN, "Алёна")
	var player: Dictionary = sim.data.players[owner]
	var camp_id := closest_camp(sim, Vector2i(Sim.position(player)))
	var camp: Dictionary = sim.data.rescue_camps[camp_id]
	var center := Sim.position(camp)
	move(player, center)
	var frame := sim.snapshot(owner)
	var fire: Vector2 = frame.camps[camp_id].fire_position
	var view := WorldScene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.snap_focus(center)
	view.set_snapshot(frame, owner)
	var visual: Dictionary = view._entities.get("camps:" + camp_id, {})
	var fixture: Node3D = visual.get("node")
	var light: OmniLight3D = visual.get("fire")
	var drawn := fixture != null and light != null and light.visible \
		and Vector2(fixture.position.x, fixture.position.z).is_equal_approx(fire)
	view.queue_free()
	await process_frame
	if not check(drawn, "clients show a lit campfire at the authoritative position"):
		return false
	if not check(Services.has_nearby_heat(sim, fire + Vector2(3.0, 0.0))
			and not Services.has_nearby_heat(sim, fire + Vector2(3.1, 0.0)), "campfire heat uses the normal three-tile radius"):
		return false
	move(player, fire)
	player.warmth = 5.0
	var health := float(player.health)
	sim.intents[owner].grace_until = sim.clock + 10.0
	sim.calendar_offset = (20 * 60 - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / float(Calendar.MINUTES_PER_DAY) - sim.clock
	sim.advance(1.0)
	if not check(is_equal_approx(float(player.warmth), 9.0) and is_equal_approx(float(player.health), health),
			"a guarded campfire warms players and prevents cold damage at night"):
		return false
	camp.captives.clear()
	return check(not sim.rescue.overview(center).has(camp_id) and not Services.has_nearby_heat(sim, fire),
		"an expired camp provides neither a marker nor phantom heat")

func check_network(path: String) -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, path).is_empty(), "make the network fixture"):
		return false
	var owner := sim.login(1, HOST_TOKEN, "Алёна")
	var guest := sim.login(2, GUEST_TOKEN, "Богдан")
	var camp_id := closest_camp(sim, Vector2i(Sim.position(sim.data.players[owner])))
	var captive_id: String = sim.data.rescue_camps[camp_id].captives[0]
	var where := Sim.position(sim.data.captives[captive_id])
	move(sim.data.players[owner], where)
	move(sim.data.players[guest], where)
	if not check(sim.save() == OK, "save the camp for two peers"):
		return false
	var probe := PacketPeerUDP.new()
	if not check(probe.bind(0, "127.0.0.1") == OK, "get a free local UDP port"):
		return false
	var port := probe.get_local_port()
	probe.close()
	var host := session_for("RescueHost")
	var observer := session_for("RescueObserver")
	host.snapshot_received.connect(func(frame: Dictionary) -> void: host_frame = frame)
	observer.snapshot_received.connect(func(frame: Dictionary) -> void: guest_frame = frame)
	observer.feedback.connect(func(code: String) -> void: guest_feedback = code)
	observer.lobby_updated.connect(func(_state: Dictionary) -> void: observer.enter_running_world(), CONNECT_ONE_SHOT)
	if not check(host.host_named("Лагерь", "127.0.0.1", port, "Алёна", HOST_TOKEN, {}, path, 1848).is_empty()
			and host.confirm_host_start() and observer.connect_to("127.0.0.1", port, "Богдан", GUEST_TOKEN) == OK, "connect a second client to the same world"):
		return false
	var deadline := Time.get_ticks_msec() + 4500
	while Time.get_ticks_msec() < deadline and not (host_frame.get("captives", {}).has(captive_id) and guest_frame.get("captives", {}).has(captive_id)):
		await process_frame
	if not check(host_frame.get("captives", {}).has(captive_id) and guest_frame.get("captives", {}).has(captive_id)
			and host_frame.camps[camp_id] == guest_frame.camps[camp_id], "both clients see the same guarded camp and captives"):
		return false
	observer.send_action("rescue", [captive_id])
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and guest_feedback.is_empty():
		await process_frame
	var confirmed := check(guest_feedback == "captive_guarded", "the host rejects a remote premature release")
	observer.close()
	host.close(false)
	return confirmed

func closest_camp(sim: RefCounted, origin: Vector2i) -> String:
	var selected := ""
	var nearest := INF
	for id: String in sim.data.rescue_camps:
		var distance := Vector2(origin).distance_squared_to(Sim.position(sim.data.rescue_camps[id]))
		if distance < nearest:
			selected = id
			nearest = distance
	return selected

func beat_enemy(sim: RefCounted, player: Dictionary, id: String) -> bool:
	for _attempt in 6:
		if not sim.data.bandits.has(id):
			return true
		sim.clock += 0.7
		move(player, Sim.position(sim.data.bandits[id]))
		player.stamina = 100.0
		if not check(sim.command(1, "attack", [Vector2.DOWN, id]) in ["bandit_hit", "bandit_defeated"], "strike a camp enemy with the regular attack action"):
			return false
	return check(not sim.data.bandits.has(id), "the camp enemy can be defeated")

func finish_building(sim: RefCounted, owner: String, kind: String, cell: Vector2i) -> String:
	var id: String = sim.place_building(sim.settlement_owner(owner), kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	sim.building_finished(sim.data.buildings[id])
	return id

func move(player: Dictionary, point: Vector2) -> void:
	player.x = point.x
	player.y = point.y

func session_for(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var connection := Session.new()
	connection.name = "Session"
	branch.add_child(connection)
	return connection

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("RESCUE_SMOKE_FAILED ", label)
		quit(1)
	return condition
