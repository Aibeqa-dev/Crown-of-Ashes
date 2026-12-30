extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const Discovery = preload("res://scripts/lan_discovery.gd")
const Appearance = preload("res://art/character_sprites.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const THIRD_KEY := "cccccccccccccccccccccccccccccccccccccccccccccccc"
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Foes = preload("res://tests/foe_fixture.gd")
const HOST_LOOK := {"gender": 1, "build": 82, "skin": 3, "hair_style": 2, "hair_color": 5}
const GUEST_LOOK := {"gender": 0, "build": 16, "skin": 4, "hair_style": 4, "hair_color": 3}

var host: Node
var guest: Node
var host_id := ""
var guest_id := ""
var host_frame := {}
var guest_frame := {}
var discovered: Array = []
var guest_feedback := ""
var resolved_id := ""
var resolved_title := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var port := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
	if not _check(port > 0 and port <= 65535 and port != Discovery.PORT, "provide a free UDP port with -- --port=N"):
		return
	var save_file := "user://character-network-qa-%d.json" % Time.get_ticks_usec()
	host = _session("Host")
	guest = _session("Guest")
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest.welcomed.connect(func(id: String, _seed: int) -> void: guest_id = id)
	host.snapshot_received.connect(func(frame: Dictionary) -> void: host_frame = frame)
	guest.snapshot_received.connect(func(frame: Dictionary) -> void: guest_frame = frame)
	guest.servers_changed.connect(func(servers: Array) -> void: discovered = servers)
	guest.feedback.connect(func(message: String) -> void: guest_feedback = message)
	if not _check(host.host_named("Мир друзей", "0.0.0.1", port, "Алёна", HOST_KEY, HOST_LOOK, save_file) == "invalid_bind_address",
			"reject an address outside the local interface list"):
		return
	if not _check(host.host_named("Мир друзей", "127.0.0.1", port, "Алёна", HOST_KEY, HOST_LOOK, save_file).is_empty(),
			"create a named host on the chosen IPv4 address"):
		return
	if not _check(guest.host_named("Занятый порт", "127.0.0.1", port, "Виктор", GUEST_KEY, GUEST_LOOK, save_file) == "local_port_in_use",
			"report an occupied ENet port"):
		return
	guest.start_discovery()
	var server: Dictionary = host.hosted_server
	if not await _wait_for(func() -> bool: return server in discovered and not host.lobby_state.is_empty(),
			"advertise the lobby before the host enters the world"):
		return
	if not _check(host_id.is_empty() and host_frame.is_empty()
			and host.simulation.data.players.is_empty()
			and server.name == "Мир друзей" and server.address == "127.0.0.1" and server.port == port,
			"publish the copyable endpoint while the world remains paused"):
		return
	var resolver := func(world_id: String, title: String) -> Dictionary:
		resolved_id = world_id
		resolved_title = title
		return {"name": "Ярослав", "token": GUEST_KEY, "appearance": GUEST_LOOK}
	if not _check(guest.connect_to(server.address, server.port, "Черновик", GUEST_KEY, {}, resolver) == OK, "connect a second client by advertised address"):
		return
	var third := _session("Third")
	var third_ids: Array[String] = []
	third.welcomed.connect(func(id: String, _seed: int) -> void: third_ids.append(id))
	if not _check(third.connect_to(server.address, server.port, "Мирон", THIRD_KEY) == OK, "invite a third player to the lobby"):
		return
	if not await _wait_for(func() -> bool:
		var rows: Array = host.lobby_state.get("rows", [])
		return rows.size() == 3 and guest.lobby_state.get("rows", []) == rows and third.lobby_state.get("rows", []) == rows,
		"all three clients see the same pregame roster"):
		return
	if not _check(host_id.is_empty() and guest_id.is_empty() and third_ids.is_empty() and host_frame.is_empty()
			and guest_frame.is_empty() and not _lobby_member(host, "Алёна").has("team")
			and not _lobby_member(guest, "Мирон").has("token"), "show names in one shared roster without entering the world or exposing credentials"):
		return
	third.close()
	if not await _wait_for(func() -> bool:
		return _lobby_member(host, "Мирон").is_empty() and _lobby_member(guest, "Мирон").is_empty(),
		"leaving updates both remaining rosters"):
		return
	if not _check(third.connect_to(server.address, server.port, "Мирон", THIRD_KEY) == OK, "rejoin the room before the world starts"):
		return
	if not await _wait_for(func() -> bool: return not third.lobby_state.is_empty(), "re-enter the waiting room"):
		return
	if not _check(host.confirm_host_start() and not host.confirm_host_start(), "start the host and guests in one step"):
		return
	if not await _wait_for(func() -> bool:
			return (not guest_id.is_empty() and not third_ids.is_empty() and host_frame.get("players", {}).has(guest_id)
				and guest_frame.get("players", {}).has(host_id)),
			"exchange both characters through ENet (%s)" % guest_feedback):
		return
	if not _check(resolved_id == server.world_id and resolved_title == server.name and guest.world_id == host.world_id,
			"resolve the saved character against the server world ID before login"):
		return
	for frame in [host_frame, guest_frame]:
		if not _check(_character_matches(frame, host_id, "Алёна", HOST_LOOK) and _character_matches(frame, guest_id, "Ярослав", GUEST_LOOK),
				"both clients receive both chosen appearances and entered names"):
			return
	var third_id := third_ids[0]
	var sim: RefCounted = host.simulation
	var player: Dictionary = sim.data.players[host_id]
	var ally: Dictionary = sim.data.players[guest_id]
	var companion: Dictionary = sim.data.players[third_id]
	var start: Vector2i = sim.world.find_spawn(0)
	if not _check(host.world_layout == Sim.World.LARGE_LAYOUT and guest.world_layout == Sim.World.LARGE_LAYOUT
			and [player, ally, companion].all(func(record: Dictionary) -> bool:
				return Vector2i(record.spawn_x, record.spawn_y) == start and Sim.position(record).distance_to(Vector2(start)) <= 3.0)
			and not Sim.position(player).is_equal_approx(Sim.position(ally))
			and not Sim.position(companion).is_equal_approx(Sim.position(ally))
			and sim.settlement_owner(host_id) == sim.settlement_owner(guest_id)
			and sim.settlement_owner(host_id) == sim.settlement_owner(third_id),
			"spawn all three players side by side with one settlement"):
		return
	if not await _wait_for(func() -> bool: return guest_frame.get("players", {}).has(third_id), "see every nearby player over ENet"):
		return
	if not await _friendly_combat(sim, third, third_id):
		return
	if not _iron_combat(sim, third_id):
		return
	if not await _wait_for(func() -> bool:
		return guest_frame.get("players", {}).get(host_id, {}).get("held_item") == "iron_shield",
		"the remote snapshot identifies the equipped iron shield"):
		return
	if not _morale_combat(sim):
		return
	if not _last_weapon_strike(sim) or not await _resident_exchange(sim, third, third_id):
		return
	third.close()
	if not await _reject_old_client(server.address, server.port):
		return
	var saved_id := host_id
	var saved_host_position := Sim.position(player)
	var saved_ally_position := Sim.position(ally)
	var world_id: String = server.world_id
	guest.close()
	guest.stop_discovery()
	host.close()
	host_id = ""
	host_frame.clear()
	if not _check(host.host_solo("Другой ввод", HOST_KEY, GUEST_LOOK, save_file).is_empty(), "reopen the saved world offline"):
		return
	if not await _wait_for(func() -> bool: return not host_id.is_empty() and host_frame.get("players", {}).has(host_id), "reload the local player's snapshot"):
		return
	if not _check(host.hosted_server.is_empty() and host.world_id == world_id and host_id == saved_id
			and _character_matches(host_frame, host_id, "Алёна", HOST_LOOK), "persist profile appearance and ID when reopening offline"):
		return
	if not _check(host_frame.bag[1].get("item") == "iron_shield"
			and Pack.remaining_durability(host_frame.bag[1]) == Items.weapon_max_uses("iron_shield") - 1,
			"load the shield and its remaining uses with the same profile"):
		return
	host.close()
	host_id = ""
	guest_id = ""
	if not _check(host.host_named("Автоматический адрес", "", port, "Алёна", HOST_KEY, HOST_LOOK, save_file).is_empty(),
			"open the host with automatic bind selection"):
		return
	var automatic: Dictionary = host.hosted_server
	if not _check(host.local_ipv4_addresses().has(automatic.address) and host.confirm_host_start(),
			"announce a usable local IPv4 address for automatic binding"):
		return
	var returning_host: Dictionary = host.simulation.data.players[saved_id]
	if not _check(Sim.position(returning_host).is_equal_approx(saved_host_position)
			and Vector2i(returning_host.spawn_x, returning_host.spawn_y) == start,
			"the returning host keeps the position and spawn anchor"):
		return
	if not _check(guest.connect_to(automatic.address, automatic.port, "Ярослав", GUEST_KEY, GUEST_LOOK) == OK,
			"connect directly using the automatically selected IPv4 address"):
		return
	if not await _wait_for(func() -> bool: return (guest.lobby_state.get("started", false)
			and not _lobby_member(guest, "Ярослав").is_empty() and _lobby_member(guest, "Алёна").get("playing", false)),
			"a late guest sees the active host"):
		return
	if not _check(guest_id.is_empty(), "wait for the late guest to confirm"):
		return
	guest.enter_running_world()
	if not await _wait_for(func() -> bool: return not guest_id.is_empty(), "log in on the automatic bind endpoint"):
		return
	var rejoined: Dictionary = host.simulation.data.players[guest_id]
	if not _check(Sim.position(rejoined).is_equal_approx(saved_ally_position)
			and Vector2i(rejoined.spawn_x, rejoined.spawn_y) == start,
			"enter beside the host with the saved position and spawn anchor"):
		return
	guest.close()
	host.close()
	print("CHARACTER_NETWORK_OK lobby, one shared start, returning positions, protocol 27 refusal, harmless friendly fire, combat and shared resident exchange over ENet")
	quit(0)

func _lobby_member(session: Node, display_name: String) -> Dictionary:
	for row: Dictionary in session.lobby_state.get("rows", []):
		if row.name == display_name:
			return row
	return {}

func _friendly_combat(sim: RefCounted, third: Node, third_id: String) -> bool:
	var player: Dictionary = sim.data.players[host_id]
	var ally: Dictionary = sim.data.players[guest_id]
	var companion: Dictionary = sim.data.players[third_id]
	ally.x = float(player.x) + 0.15
	ally.y = player.y
	companion.x = float(player.x) + 0.35
	companion.y = player.y
	var health := [float(player.health), float(ally.health), float(companion.health)]
	var unharmed := func() -> bool:
		return [float(player.health), float(ally.health), float(companion.health)] == health
	if not _check(sim.attack(host_id, player, Vector2.RIGHT, guest_id) == "miss" and unharmed.call(),
			"the server rejects a direct hit against another player"):
		return false
	if not _check(sim.attack(host_id, player, Vector2.RIGHT) == "miss" and unharmed.call(),
			"an untargeted swing passes through other players"):
		return false
	var raider := Foes.post(sim, Sim.position(player) + Vector2(0.6, 0.0))
	if not _check(not raider.is_empty() and sim.attack(host_id, player, Vector2.RIGHT) == "bandit_hit"
			and float(sim.data.bandits[raider].health) == 98.0 and unharmed.call(),
			"a fist hit deals 2 damage to a raider standing behind two companions"):
		return false
	var feedback: Array[String] = []
	third.feedback.connect(func(message: String) -> void: feedback.append(message))
	Pack.add_to_slot(companion.bag, "stone_sword", 1, int(companion.equipped))
	Pack.add(companion.bag, "stone", 4)
	third.send_action("upgrade_weapon", [int(companion.equipped), "stone_sword"])
	if not await _wait_for(func() -> bool: return "weapon_upgraded:2" in feedback, "a remote player can pay for a weapon upgrade"):
		return false
	feedback.clear()
	third.send_action("attack", [Vector2.LEFT, host_id])
	if not await _wait_for(func() -> bool: return "miss" in feedback, "answer a remote strike at another player"):
		return false
	if not _check(unharmed.call() and Pack.remaining_durability(companion.bag[int(companion.equipped)]) == Items.weapon_max_uses("stone_sword"),
			"a remote strike neither wounds the host nor wears the weapon"):
		return false
	raider = Foes.post(sim, Sim.position(companion) + Vector2(0.4, 0.0))
	if not await _wait_for(func() -> bool: return sim.clock >= float(sim.intents[third_id].get("attack", 0.0)), "reopen the attack cooldown"):
		return false
	third.send_action("attack", [Vector2.RIGHT, raider])
	return await _wait_for(func() -> bool:
			var fighter: Dictionary = guest_frame.get("players", {}).get(third_id, {})
			return float(guest_frame.get("bandits", {}).get(raider, {}).get("health", 0.0)) == 67.5 \
				and float(fighter.get("combat_until", 0.0)) > float(guest_frame.game_time),
			"an observer sees the upgraded hit on a raider")

func _iron_combat(sim: RefCounted, third_id: String) -> bool:
	var player: Dictionary = sim.data.players[host_id]
	var companion: Dictionary = sim.data.players[third_id]
	if not _check(Pack.add_to_slot(companion.bag, "iron_knife", 1, 1) == 1
			and Pack.add_to_slot(companion.bag, "iron_sword", 1, 2) == 1
			and Pack.add_to_slot(player.bag, "iron_shield", 1, 1) == 1, "put the new gear on both hotbars"):
		return false
	if not _check(Items.weapon_upgrade_cost("iron_sword") == 0 and Items.weapon_upgrade_cost("iron_knife") == 0,
			"iron blades have no undefined upgrade"):
		return false
	var raider := Foes.post(sim, Sim.position(companion) + Vector2(0.4, 0.0))
	var target: Dictionary = sim.data.bandits[raider]
	companion.stamina = 100.0
	companion.equipped = 1
	if not _check(sim.attack(third_id, companion, Vector2.RIGHT, raider) == "bandit_hit" and target.health == 82.0,
			"the iron knife deals 18 damage"):
		return false
	companion.equipped = 2
	if not _check(sim.attack(third_id, companion, Vector2.RIGHT, raider) == "bandit_hit" and target.health == 50.0
			and Pack.remaining_durability(companion.bag[2]) == Items.weapon_max_uses("iron_sword") - 1,
			"the iron sword deals 32 damage and wears once"):
		return false
	player.health = 100.0
	host.send_move(Vector2.ZERO, false, true)
	var shield_uses := Items.weapon_max_uses("iron_shield")
	if not _check(sim.damage_player(host_id, 32.0) == "blocked" and player.health == 92.0
			and Pack.remaining_durability(player.bag[1]) == shield_uses,
			"a shield in an unselected slot does not strengthen a block"):
		return false
	player.equipped = 1
	host.send_move(Vector2.ZERO, false, true)
	if not _check(sim.damage_player(host_id, 32.0) == "blocked" and player.health == 88.0
			and Pack.remaining_durability(player.bag[1]) == shield_uses - 1,
			"a selected shield strengthens the active block and wears once"):
		return false
	host.send_move(Vector2.ZERO, false, false)
	return _check(sim.damage_player(host_id, 32.0) == "hit" and player.health == 56.0
		and Pack.remaining_durability(player.bag[1]) == shield_uses - 1, "a shield provides no passive protection and takes no passive wear")

func _morale_combat(sim: RefCounted) -> bool:
	var attacker: Dictionary = sim.data.players[host_id]
	var raider := Foes.post(sim, Sim.position(attacker) + Vector2(0.5, 0.0), 10.0)
	var target: Dictionary = sim.data.bandits[raider]
	attacker.stamina = 100.0
	attacker.morale = 0.0
	var probe := RandomNumberGenerator.new()
	var miss_seed := 0
	probe.seed = miss_seed
	while probe.randf() >= 0.45:
		miss_seed += 1
		probe.seed = miss_seed
	sim._combat_rng.seed = miss_seed
	if not _check(sim.attack(host_id, attacker, Vector2.RIGHT, raider) == "miss" and float(target.health) == 10.0
			and float(attacker.morale) == 0.0, "low morale can turn a valid swing into a miss without a morale reward"):
		return false
	attacker.morale = 50.0
	sim._combat_rng.seed = miss_seed
	if not _check(sim.attack(host_id, attacker, Vector2.RIGHT, raider) == "bandit_hit" and float(target.health) == 8.0
			and float(attacker.morale) == 55.0, "a hit at normal morale rewards the attacker"):
		return false
	target.health = 1.0
	if not _check(sim.attack(host_id, attacker, Vector2.RIGHT, raider) == "bandit_defeated" and float(attacker.morale) == 70.0,
			"defeating a raider rewards more morale than a normal hit"):
		return false

	var victim: Dictionary = sim.data.players[guest_id]
	victim.morale = 70.0
	victim.health = 100.0
	sim.refresh_spatial()
	var hits_before := int(sim.snapshot(guest_id).players[guest_id].get("combat_hits", -1))
	if not _check(hits_before >= 0 and sim.damage_player(guest_id, 2.0) == "hit" and is_equal_approx(float(victim.morale), 69.2),
			"incoming damage lowers the victim's morale"):
		return false
	sim.refresh_spatial()
	if not _check(int(sim.snapshot(guest_id).players[guest_id].combat_hits) == hits_before + 1, "replicate the landed hit"):
		return false
	var respawns_before := int(victim.respawns)
	victim.health = 1.0
	if not _check(sim.damage_player(guest_id, 2.0) == "fallen" and int(victim.respawns) == respawns_before
			and sim.command(sim.sessions.find_key(guest_id), "give_up", []) == "" and int(victim.respawns) == respawns_before + 1,
			"a lethal hit fells the player, and giving up returns them to the start"):
		return false
	sim.refresh_spatial()
	return _check(int(sim.snapshot(guest_id).players[guest_id].combat_hits) == hits_before + 2,
		"replicate the lethal hit even after respawn")

func _last_weapon_strike(sim: RefCounted) -> bool:
	var attacker: Dictionary = sim.data.players[host_id]
	var selected := int(attacker.equipped)
	var slot := 7
	attacker.equipped = slot
	attacker.stamina = 100.0
	attacker.bag[slot] = {"item": "stone_sword", "qty": 2, "durabilities": [1]}
	var raider := Foes.post(sim, Sim.position(attacker) + Vector2(0.5, 0.0), 5.0)
	if not _check(sim.attack(host_id, attacker, Vector2.LEFT, raider) == "miss"
			and Pack.remaining_durability(attacker.bag[slot]) == 1, "a miss preserves the final use"):
		return false
	if not _check(sim.attack(host_id, attacker, Vector2.RIGHT, raider) == "bandit_defeated"
			and int(attacker.bag[slot].qty) == 1
			and Pack.remaining_durability(attacker.bag[slot]) == Items.weapon_max_uses("stone_sword"),
			"the final hit lands and breaks one sword, leaving the pristine copy"):
		return false
	attacker.equipped = selected
	return true

func _resident_exchange(sim: RefCounted, third: Node, third_id: String) -> bool:
	var ally: Dictionary = sim.data.players[guest_id]
	var visitor: Dictionary = sim.data.players[third_id]
	var owner: String = sim.settlement_owner(guest_id)
	var spot := Vector2i(Sim.position(ally).round())
	ally.x = spot.x
	ally.y = spot.y
	visitor.x = spot.x
	visitor.y = spot.y
	if not _check(sim.send_rescued_resident(sim.settlement_owner(owner), {"name": "Мира"}, "", spot, spot) == "rescued",
			"create an arrived resident without opening the altar ledger"):
		return false
	var id: String = sim.data.npcs.keys().back()
	var npc: Dictionary = sim.data.npcs[id]
	var third_frames: Array[Dictionary] = []
	third.snapshot_received.connect(func(frame: Dictionary) -> void: third_frames.assign([frame]))
	npc.tool = "iron_sword"
	npc.clothing = "clothing"
	if not await _wait_for(func() -> bool:
			var inventory: Dictionary = guest_frame.get("resident_inventories", {}).get(id, {})
			return (not third_frames.is_empty() and third_frames[0].get("npcs", {}).has(id) and not inventory.is_empty()
				and Pack.valid(inventory.bag) and inventory.tool_durability == Items.weapon_max_uses("iron_sword")),
			"publish 32 slots, equipment and default durability to the nearby ally"):
		return false
	if not _check(third_frames[0].resident_inventories.has(id) and not third_frames[0].npcs[id].has("bag"),
			"every nearby player shares access to the resident's inventory"):
		return false
	npc.x = spot.x + 20
	if not await _resident_action(guest, [id, false, -1, "iron_sword", 1], "near_resident"):
		return false
	if not await _wait_for(func() -> bool: return not guest_frame.resident_inventories.has(id), "hide an allied inventory outside reach"):
		return false
	var barrier_cell := spot + Vector2i.RIGHT
	var barrier: String = sim.place_building(sim.settlement_owner(owner), "shelter", barrier_cell, {})
	sim.data.buildings[barrier].progress = 100.0
	npc.x = spot.x + 2
	if not await _resident_action(guest, [id, false, -1, "iron_sword", 1], "near_resident"):
		return false
	sim.data.buildings.erase(barrier)
	sim.footprint.erase(barrier_cell)
	sim.by_owner[sim.settlement_owner(owner)].erase(barrier)
	npc.x = spot.x
	npc.tool_durability = 27
	var worn := {"item": "stone_knife", "qty": 1, "durabilities": [19]}
	var last := Pack.SLOT_COUNT - 1
	Pack.add_stack(ally.bag, worn, 1, last)
	if not await _resident_action(guest, [id, true, last, "stone_sword", 1], "invalid_slot"):
		return false
	if not await _resident_action(guest, [id, true, last, "stone_knife", 1], "stored:1"):
		return false
	if not await _wait_for(func() -> bool:
			var inventory: Dictionary = guest_frame.resident_inventories.get(id, {})
			return not inventory.is_empty() and Pack.remaining_durability(inventory.bag[0]) == 19,
			"replicate the exact remaining durability after giving the item"):
		return false
	if not await _resident_action(guest, [id, false, 0, "stone_knife", 1], "withdrawn:1"):
		return false
	if not await _resident_action(guest, [id, false, -1, "iron_sword", 2], "invalid_amount"):
		return false
	if not await _resident_action(guest, [id, false, -1, "iron_sword", 1], "withdrawn:1"):
		return false
	if not await _resident_action(guest, [id, false, -2, "clothing", 1], "withdrawn:1"):
		return false
	if not _check(npc.tool.is_empty() and npc.clothing.is_empty() and not npc.has("tool_durability")
			and ally.bag.any(func(entry: Dictionary) -> bool: return entry.get("item") == "iron_sword" and Pack.remaining_durability(entry) == 27)
			and ally.bag.any(func(entry: Dictionary) -> bool: return entry.get("item") == "stone_knife" and Pack.remaining_durability(entry) == 19),
			"restore the worn items to the player and clear removed equipment"):
		return false
	for index in Pack.SLOT_COUNT:
		npc.bag[index] = {"item": "stone", "qty": 99}
	npc.bag[0] = {"item": "wood", "qty": 98}
	Pack.add_to_slot(ally.bag, "wood", 5, 6)
	if not await _resident_action(guest, [id, true, 6, "wood", 5], "stored:1"):
		return false
	if not await _resident_action(guest, [id, true, 6, "wood", 4], "bag_full"):
		return false
	return _check(int(ally.bag[6].qty) == 4 and int(npc.bag[0].qty) == 99,
		"retain the exact untransferred remainder when the resident bag fills up")

func _resident_action(session: Node, args: Array, expected: String) -> bool:
	await create_timer(0.15).timeout
	var replies: Array[String] = []
	var collect := func(result: String) -> void: replies.append(result)
	session.feedback.connect(collect)
	session.send_action("resident_item_move", args)
	var received := await _wait_for(func() -> bool: return not replies.is_empty(), "receive an ENet resident exchange reply")
	session.feedback.disconnect(collect)
	return received and _check(replies[0] == expected, "resident exchange expected %s, received %s" % [expected, replies[0]])

func _reject_old_client(address: String, port: int) -> bool:
	var previous := _session("PreviousProtocol")
	var peer := ENetMultiplayerPeer.new()
	if not _check(peer.create_client(address, port, Network.CHANNEL_COUNT) == OK, "create a protocol 27 peer"):
		return false
	var replies: Array[String] = []
	previous.feedback.connect(func(message: String) -> void: replies.append(message))
	previous.login_sent = true
	previous.multiplayer.multiplayer_peer = peer
	if not await _wait_for(func() -> bool: return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED,
			"connect the protocol 27 peer"):
		return false
	previous.receive_login.rpc_id(1, 27, "Previous client", THIRD_KEY, {}, 0)
	var denied := await _wait_for(func() -> bool: return "version" in replies, "reject protocol 27 before admission")
	previous.close()
	return denied

func _session(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	return session

func _character_matches(frame: Dictionary, id: String, name: String, look: Dictionary) -> bool:
	var model: Dictionary = frame.get("players", {}).get(id, {})
	return model.get("name") == name and model.get("appearance") == Appearance.normalized(look) and model.get("clothing") == ""

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("CHARACTER_NETWORK_FAILED ", description)
		quit(1)
	return okay
