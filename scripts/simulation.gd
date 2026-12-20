extends RefCounted

const World = preload("res://scripts/world_system.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Saves = preload("res://scripts/save_system.gd")
const Workers = preload("res://scripts/worker_system.gd")
const Wildlife = preload("res://scripts/wildlife_system.gd")
const Raids = preload("res://scripts/raid_system.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const StationWork = preload("res://scripts/station_work.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Appearance = preload("res://art/character_sprites.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const BUILDINGS := Economy.BUILDINGS
const REACH := 2.25
const TERRITORY := Placement.TERRITORY
const SNAPSHOT_RANGE := 50
const WORLD_SOUND_RADIUS := 14.0
const WORLD_SOUND_LIFETIME := 1.5
const MAX_WORLD_SOUNDS := 64
const SAVE_PERIOD := 5.0
const GAME_DAY_SECONDS := Calendar.DAY_SECONDS
const MAX_GROUND_PILES := 512
const CONSTRUCTION_STOCK := 80
const UNLIMITED_STORAGE_TYPES := ["chest", "warehouse", "player_house"]
const UNLIMITED_STOCK_CAPACITY := 1 << 40
const MAX_STOCK_MOVE := Pack.STACK_LIMIT
const STARTER_OFFSETS := {"branch": Vector2(-0.9, 0.8), "stone": Vector2(0.9, 0.5)}
const STARTER_STONE := Pack.RECIPES.axe.stone + Pack.RECIPES.pickaxe.stone
const STARTER_STONE_REFILL_TIME := 30.0
const MELEE_DAMAGE := {"axe": 18.0, "stone_knife": 14.0, "stone_sword": 26.0}
const MELEE_REACH := 1.85
const COMMAND_INTERVALS := {
	"gather": 0.30, "mine": 0.50, "attack": 0.64, "found": 0.40, "build": 0.30,
	"rescue": 0.35, "transfer": 0.16, "order": 0.22, "slot_move": 0.10,
	"stock_move": 0.10,
	"slot_split": 0.16, "slot_drop": 0.20, "craft": 0.25, "equip": 0.08,
	"pickup": 0.20, "dig": 0.35, "plant": 0.3, "harvest_crop": 0.3, "use_item": 0.3,
	"work": 0.30, "job": 0.25, "use_building": 0.25,
	"upgrade_fence": 0.30,
	"convert_gate": 0.30, "set_gate": 0.30,
	"wear": 0.2, "unwear": 0.2,
	"work_stop": 0.15, "resident_task": 0.25, "resident_cancel": 0.25, "resident_gear": 0.25,
}

var world: RefCounted
var worker_system: RefCounted
var wildlife: RefCounted
var raid: RefCounted
var rescue: RefCounted
var save_path: String
var data: Dictionary
var sessions := {}
var intents := {}
var footprint := {}
var open_gate_cells := {}
var _route_footprint := {}
var _route_footprint_dirty := true
var by_owner := {}
var spatial := {}
var _last_sight: Dictionary = {}
var world_sounds: Array[Dictionary] = []
var world_sound_serial := 0
var clock := 0.0
var calendar_offset := 0.0
var last_save := 0.0
var recovered := false
var services_elapsed := 0.0

func open(seed: int, path: String) -> String:
	save_path = path
	var loaded := Saves.load_world(path)
	if loaded.has("error"):
		return loaded.error
	world_sounds.clear()
	world_sound_serial = 0
	recovered = loaded.get("recovered", false)
	data = loaded.get("data", {
		"version": Saves.VERSION, "layout": World.CURRENT_LAYOUT, "seed": seed, "next_id": 1, "clock": 0.0,
		"players": {}, "settlements": {}, "buildings": {}, "npcs": {}, "deposits": {},
		"drops": {}, "excavations": {},
	})
	if not data.get("exploration") is Dictionary:
		data.exploration = {}
	_last_sight.clear()
	if int(data.version) == Saves.LEGACY_VERSION:
		migrate_inventory()
	var old_characters := int(data.version) < Saves.CHARACTER_VERSION
	if not Profiles.valid_id(data.get("world_id", "")):
		data.world_id = Profiles.new_id()
	for player in data.players.values():
		player.appearance = Appearance.normalized(player.get("appearance", {}))
		var garment := str(player.get("clothing", "clothing" if old_characters else ""))
		player.clothing = garment if garment in Pack.GARMENTS else ""
	data.layout = int(data.get("layout", 1))
	clock = float(data.get("clock", 0.0))
	calendar_offset = float(data.get("calendar_offset", 0.0))
	if int(data.version) < Saves.CALENDAR_VERSION:
		migrate_calendar()
	data.version = Saves.VERSION
	last_save = clock
	world = World.new(int(data.seed), int(data.layout))
	worker_system = Workers.new(self)
	footprint.clear()
	open_gate_cells.clear()
	by_owner.clear()
	for id in data.buildings:
		index_building(id)
	for id in data.buildings:
		var building: Dictionary = data.buildings[id]
		if not building.has("entry_dx"):
			set_legacy_entrance(building)
		if building.type == "settlement_center" and float(building.progress) >= 100.0:
			building_finished(building)
	for entry in data.deposits.values():
		if not entry.has("kind"):
			var cell := Vector2i(position(entry))
			entry.kind = world.resource_at(cell)
			if int(entry.left) == 0 and not entry.has("regrow_at") and Resources.RULES.has(entry.kind):
				entry.regrow_at = clock + GAME_DAY_SECONDS * world.resource_respawn_days(cell, entry.kind)
	wildlife = Wildlife.new(self)
	raid = Raids.new(self)
	rescue = Rescues.new(self)
	return ""

func migrate_inventory() -> void:
	for player in data.players.values():
		player.bag = Pack.from_legacy(player.get("inventory", {}))
		player.equipped = 0
		player.erase("inventory")
	data.drops = {}
	data.excavations = {}

func migrate_calendar() -> void:
	var scale := GAME_DAY_SECONDS / Calendar.PREVIOUS_DAY_SECONDS
	# Keep the same time of day while leaving the simulation clock and short cooldowns intact.
	calendar_offset = clock * (scale - 1.0)
	for entry: Dictionary in data.deposits.values():
		extend_day_deadline(entry, "regrow_at", scale)
	for animal: Dictionary in data.get("animals", {}).values():
		extend_day_deadline(animal, "respawn_at", scale)
	for building: Dictionary in data.buildings.values():
		extend_day_deadline(building.get("crop", {}), "ready_at", scale)
		if building.get("type") == "pen":
			extend_day_deadline(building, "fed_until", scale)
		elif building.get("type") == "church":
			extend_day_deadline(building, "service_ready_at", scale)

func extend_day_deadline(record: Dictionary, key: String, scale: float) -> void:
	var value: Variant = record.get(key)
	if (value is int or value is float) and float(value) > clock:
		record[key] = clock + (float(value) - clock) * scale

func calendar_time() -> float:
	return clock + calendar_offset

func save() -> Error:
	data.clock = clock
	data.calendar_offset = calendar_offset
	var result := Saves.write_world(save_path, data, recovered)
	if result == OK:
		recovered = false
	else:
		push_error("World save failed (%s): %s" % [result, save_path])
	return result

func next_id(prefix: String) -> String:
	var id := "%s%d" % [prefix, int(data.next_id)]
	data.next_id = int(data.next_id) + 1
	return id

func login(peer: int, token: String, display_name: String, appearance: Dictionary = {}) -> String:
	var name := Profiles.clean_name(display_name)
	if name.is_empty():
		return ""
	var digest := token.sha256_text()
	for id in data.players:
		if data.players[id].credential == digest:
			if id in sessions.values():
				return ""
			sessions[peer] = id
			intents[id] = {}
			var player: Dictionary = data.players[id]
			var fallback := Vector2i(int(player.spawn_x), int(player.spawn_y))
			var cell := Vector2i(position(player).round())
			var building: Dictionary = data.buildings.get(footprint.get(cell, ""), {})
			if Placement.is_gate(building) and not Placement.gate_open(building):
				var side := Vector2i.DOWN if building.gate_axis == "x" else Vector2i.RIGHT
				var exit_point := fallback
				for approach: Vector2i in [cell + side, cell - side]:
					if can_move(Vector2(approach)):
						exit_point = approach
						break
				player.x = exit_point.x
				player.y = exit_point.y
			var altar := altar_id(id)
			rescue.ensure_near(fallback if altar.is_empty() else entrance_of(data.buildings[altar]))
			return id
	var id := next_id("p")
	var spawn: Vector2i = world.find_spawn(data.players.size())
	data.players[id] = {
		"credential": digest, "name": name, "x": spawn.x, "y": spawn.y,
		"appearance": Appearance.normalized(appearance), "clothing": "",
		"spawn_x": spawn.x, "spawn_y": spawn.y, "health": 100.0, "stamina": 100.0,
		"bag": Pack.new_bag(), "equipped": 0, "xp": 0, "respawns": 0,
		"starter_stone": STARTER_STONE,
	}
	sessions[peer] = id
	intents[id] = {}
	rescue.ensure_near(spawn)
	return id

func logout(peer: int) -> void:
	intents.erase(sessions.get(peer, ""))
	sessions.erase(peer)

func input_for(peer: int, direction: Vector2, sprint: bool, block: bool) -> void:
	var id: String = sessions.get(peer, "")
	if id.is_empty():
		return
	intents[id].merge({
		"direction": direction.limit_length(), "sprint": sprint, "block": block,
		"input_until": clock + 0.45,
	}, true)

func advance(delta: float) -> void:
	var last_day := floori(calendar_time() / GAME_DAY_SECONDS)
	clock += delta
	for id in intents:
		var player: Dictionary = data.players[id]
		var intent: Dictionary = intents[id]
		var current := clock < float(intent.get("input_until", 0.0))
		var direction: Vector2 = intent.get("direction", Vector2.ZERO) if current else Vector2.ZERO
		var point := position(player)
		var swimming: bool = world.is_swimmable(Vector2i(point.round()))
		var blocking: bool = not swimming and current and intent.get("block", false) and player.stamina > 1.0
		var running: bool = not swimming and current and intent.get("sprint", false) and not blocking \
			and direction.length_squared() > 0.01 and player.stamina > 8.0
		var speed := World.SWIM_SPEED if swimming else (1.45 if blocking else (4.4 if running else 3.0))
		var step := direction * speed * delta
		if can_move(point + Vector2(step.x, 0.0), true):
			point.x += step.x
		if can_move(point + Vector2(0.0, step.y), true):
			point.y += step.y
		player.x = point.x
		player.y = point.y
		intent.running = running and not world.is_swimmable(Vector2i(point.round()))
		var recovery := 12.0 * Services.recovery_factor(player)
		player.stamina = clampf(player.stamina + (-18.0 if running else (-5.0 if blocking else recovery)) * delta, 0.0, 100.0)

	wildlife.advance(delta)
	raid.advance(delta)
	rescue.advance(delta)
	worker_system.advance(delta)
	services_elapsed += delta
	if services_elapsed >= 0.5:
		Services.advance(self, services_elapsed)
		services_elapsed = 0.0
	var days := floori(calendar_time() / GAME_DAY_SECONDS) - last_day
	if days > 0:
		for building in data.buildings.values():
			var design: Resource = BUILDINGS.get(building.type)
			if design != null and design.blocking and float(building.progress) >= 100.0:
				building.hp = maxf(design.hit_points * 0.5, float(building.hp) - 2.0 * days)
	if clock - last_save >= SAVE_PERIOD:
		last_save = clock
		save()

func active_block(id: String) -> bool:
	var intent: Dictionary = intents.get(id, {})
	var player: Dictionary = data.players[id]
	return intent.get("block", false) and clock < float(intent.get("input_until", 0.0)) \
		and player.stamina > 8.0 and not world.is_swimmable(Vector2i(position(player).round()))

func command(peer: int, action: String, args: Array) -> String:
	if not sessions.has(peer):
		return "denied"
	var id: String = sessions[peer]
	var player: Dictionary = data.players[id]
	var intent: Dictionary = intents[id]
	if not COMMAND_INTERVALS.has(action):
		return "denied"
	if clock < float(intent.get(action, -1.0)):
		return ""
	intent[action] = clock + COMMAND_INTERVALS[action]
	match action:
		"gather":
			if args.size() == 1 and args[0] is Vector2i and safe_cell(args[0]):
				return gather(id, player, args[0])
		"mine":
			if args.size() == 1 and args[0] is Vector2i and safe_cell(args[0]):
				return mine_stone(id, player, args[0])
		"found":
			if args.is_empty():
				return found(id, player)
		"build":
			if args.size() in [2, 3] and args[0] is String and args[1] is Vector2i:
				var turns: Variant = args[2] if args.size() == 3 else 0
				if turns is int and turns >= 0 and turns < 4:
					return build(id, player, args[0], args[1], turns)
		"work":
			if args.size() == 1 and args[0] is String:
				return work_at(id, player, args[0])
		"upgrade_fence":
			if args.size() == 1 and args[0] is String:
				return upgrade_fence(id, player, args[0])
		"convert_gate":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return convert_gate(id, player, args[0])
		"set_gate":
			if args.size() == 2 and args[0] is String and args[0].length() <= 24 and args[1] is bool:
				return set_gate(id, player, args[0], args[1])
		"work_stop":
			if args.is_empty():
				intent.erase("work_on")
				return "work_stopped"
		"resident_task", "resident_cancel", "resident_gear":
			return resident_command(id, player, action, args)
		"job":
			if args.size() == 2 and args[0] is String and args[1] is String:
				return worker_system.assign_job(id, args[0], args[1])
		"use_building":
			if args.size() == 2 and args[0] is String and args[1] is String:
				return use_building(id, player, args[0], args[1])
		"rescue":
			if args.size() == 1 and args[0] is String and args[0].length() <= 80:
				return rescue.release(id, player, args[0])
		"transfer":
			if args.size() == 2 and args[0] is String and args[1] is bool:
				return warehouse_transfer(id, player, args[0], args[1])
			if args.size() == 3 and args[0] is String and args[1] is bool and args[2] is String:
				return warehouse_transfer(id, player, args[0], args[1], args[2])
		"stock_move":
			if args.size() == 3 and args[0] is String and args[0].length() <= 24 and args[1] is Array and args[2] is int:
				return stock_move(id, player, args[0], args[1], args[2])
		"attack":
			if args.size() == 1 and args[0] is Vector2 and args[0].is_finite():
				return attack(id, player, args[0].limit_length())
			if args.size() == 2 and args[0] is Vector2 and args[0].is_finite() and args[1] is String and args[1].length() <= 48:
				return attack(id, player, args[0].limit_length(), args[1])
		"order":
			if args.size() == 2 and args[0] is String and args[1] is Vector2i and safe_cell(args[1]):
				return worker_system.order(id, args[0], args[1])
		"slot_move":
			if args.size() == 2 and Pack.valid_slot(args[0]) and Pack.valid_slot(args[1]):
				return Pack.move_slot(player.bag, args[0], args[1])
		"slot_split":
			if args.size() == 2 and Pack.valid_slot(args[0]) and args[1] is int:
				return Pack.split_slot(player.bag, args[0], args[1])
		"slot_drop":
			if args.size() == 2 and Pack.valid_slot(args[0]) and args[1] is int:
				return drop_item(player, args[0], args[1])
		"craft":
			if args.size() in [1, 2] and args[0] is String:
				if args.size() == 1:
					return craft_item(id, player, args[0])
				if args[1] is String and args[1].length() <= 24:
					return craft_item(id, player, args[0], args[1])
		"equip":
			if args.size() == 1 and Pack.valid_slot(args[0]) and int(args[0]) < Pack.HOTBAR_COUNT:
				player.equipped = args[0]
				return ""
		"wear":
			if args.size() == 1 and Pack.valid_slot(args[0]):
				return wear_clothing(player, args[0])
		"unwear":
			if args.is_empty():
				return remove_clothing(player)
		"pickup":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return pickup_item(player, args[0])
		"dig":
			if args.size() == 1 and args[0] is Vector2i and safe_cell(args[0]):
				return dig(id, player, args[0])
		"plant":
			if args.size() in [1, 2] and args[0] is String:
				if args.size() == 1:
					return StationWork.plant(self, id, player, args[0])
				if args[1] is String and args[1].length() <= 24:
					return StationWork.plant(self, id, player, args[0], args[1])
		"harvest_crop":
			if args.is_empty():
				return StationWork.harvest_crop(self, id, player)
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return StationWork.harvest_crop(self, id, player, args[0])
		"use_item":
			if args.size() == 1 and args[0] is String:
				return StationWork.use_item(player, args[0])
	return "denied"

func resident_command(owner: String, player: Dictionary, action: String, args: Array) -> String:
	var center := altar_id(owner)
	if center.is_empty() or not near_entrance(player, data.buildings[center]):
		return "near_altar"
	if args.is_empty() or not args[0] is String or args[0].length() > 24:
		return "denied"
	match action:
		"resident_task":
			if args.size() == 2 and args[1] is Dictionary and args[1].size() <= 12:
				return worker_system.assign_task(owner, args[0], args[1])
		"resident_cancel":
			if args.size() == 1:
				return worker_system.clear_task(owner, args[0])
		"resident_gear":
			if args.size() == 2 and args[1] is bool:
				return worker_system.set_auto_gear(owner, args[0], args[1])
	return "denied"

func gather(id: String, player: Dictionary, cell: Vector2i) -> String:
	var kind: String = world.resource_at(cell)
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.is_empty() or rule.tool == "pickaxe":
		return "no_resource" if can_reach_resource(player, cell) else "too_far"
	var result := harvest_at(player, cell, kind, equipped_item(player), true)
	if result.begins_with("chopped:") or result.begins_with("tree_felled:"):
		intents[id].gather = clock + 0.50
		intents[id].swing_until = clock + 0.38
	return result

func mine_stone(id: String, player: Dictionary, cell: Vector2i) -> String:
	if not can_reach_resource(player, cell):
		return "too_far"
	var kind: String = world.resource_at(cell)
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.get("tool") != "pickaxe":
		return "no_resource"
	if equipped_item(player) not in ["pickaxe", "iron_pickaxe"]:
		return "pickaxe_required"
	intents[id].swing_until = clock + 0.38
	return harvest_at(player, cell, kind, equipped_item(player), true)

func harvest_at(actor: Dictionary, cell: Vector2i, kind: String, tool: String, drop_on_ground := false) -> String:
	if not can_reach_resource(actor, cell):
		return "too_far"
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.is_empty() or world.resource_at(cell) != kind:
		return "no_resource"
	var required: String = rule.tool
	if not required.is_empty() and tool != required and not (required == "pickaxe" and tool == "iron_pickaxe"):
		return {"axe": "axe_required", "pickaxe": "pickaxe_required"}.get(required, "tool_required")
	if rule.has("break_hits"):
		return strike_deposit(actor, cell, kind, rule, drop_on_ground)
	return harvest_resource(actor, cell, kind, rule.item)

func can_reach_resource(player: Dictionary, cell: Vector2i) -> bool:
	var origin := position(player)
	var target := Vector2(cell)
	if origin.distance_to(target) > REACH:
		return false
	for fraction in [0.25, 0.5, 0.75]:
		var step := origin.lerp(target, fraction)
		if Vector2i(step.round()) != cell and not can_move(step):
			return false
	return true

func harvest_resource(player: Dictionary, cell: Vector2i, kind: String, item: String) -> String:
	var yield_count := mini(world.resource_amount(cell, kind), Pack.capacity(player.bag, item))
	if yield_count <= 0:
		return "bag_full"
	var amount := take_resource(cell, kind, yield_count)
	if amount <= 0:
		return "depleted"
	Pack.add(player.bag, item, amount)
	return "stone:%d" % amount if kind == "stone" else "harvested:%s:%d" % [item, amount]

func strike_deposit(actor: Dictionary, cell: Vector2i, kind: String, rule: Dictionary, drop_on_ground: bool) -> String:
	var left := resource_left(cell, kind)
	if left == 0:
		return "depleted"
	var key := cell_key(cell)
	var entry: Dictionary = data.deposits.get(key, {})
	var tree := kind == "wood"
	var hits_field := "chop_hits_left" if tree else "mine_hits_left"
	var hits: Vector2i = rule.break_hits
	var total_hits := hits.x + posmod(hash(cell), hits.y - hits.x + 1)
	var remaining := int(entry.get(hits_field, total_hits))
	if remaining <= 0:
		remaining = total_hits
	remaining -= 1
	var cycle := resource_cycle(entry)
	var updated := {"x": cell.x, "y": cell.y, "kind": kind, "left": left, hits_field: remaining, "cycle": cycle}
	if remaining > 0:
		data.deposits[key] = updated
		emit_world_sound("wood-chop" if tree else "stone-hit", Vector2(cell))
		return ("chopped:%d" if tree else "rock_hit:%d") % remaining
	var item: String = rule.item
	var quantity := mini(left, world.resource_amount(cell, kind))
	if drop_on_ground:
		if not drop_deposit_yield(cell, item, quantity):
			return "ground_full"
	else:
		if Pack.capacity(actor.bag, item) < quantity:
			return "full"
		Pack.add(actor.bag, item, quantity)
	updated.left = 0
	updated.regrow_at = clock + GAME_DAY_SECONDS * world.resource_respawn_days(cell, kind, cycle)
	if tree:
		updated.felled_at = clock
	data.deposits[key] = updated
	emit_world_sound("tree-fall" if tree else "stone-break", Vector2(cell))
	return "tree_felled:%d" % quantity if tree else "rock_broken:%s:%d" % [item, quantity]

func emit_world_sound(cue: String, point: Vector2, cooldown := 0.0) -> void:
	if cooldown > 0.0:
		for index in range(world_sounds.size() - 1, -1, -1):
			var previous: Dictionary = world_sounds[index]
			if clock - float(previous.at) >= cooldown:
				break
			if previous.cue == cue and previous.position == point:
				return
	world_sound_serial += 1
	world_sounds.append({"id": world_sound_serial, "cue": cue, "position": point, "at": clock})
	if world_sounds.size() > MAX_WORLD_SOUNDS:
		world_sounds.pop_front()

func nearby_world_sounds(point: Vector2) -> Array[Dictionary]:
	var nearby: Array[Dictionary] = []
	for event in world_sounds:
		if clock - float(event.at) < WORLD_SOUND_LIFETIME and point.distance_squared_to(event.position) <= WORLD_SOUND_RADIUS * WORLD_SOUND_RADIUS:
			nearby.append(event)
	return nearby

func drop_deposit_yield(cell: Vector2i, item: String, qty: int) -> bool:
	for drop in data.drops.values():
		if drop.item == item and position(drop) == Vector2(cell) and not drop.has("group"):
			drop.qty = int(drop.qty) + qty
			return true
	return drop_materials(Vector2(cell), {item: qty})

func drop_materials(point: Vector2, items: Dictionary, group := "") -> bool:
	var entries := {}
	for item in items:
		var quantity := int(items[item])
		if quantity > 0 and item in Items.STORABLE:
			entries[item] = quantity
	if data.drops.size() + entries.size() > MAX_GROUND_PILES:
		return false
	for item in entries:
		var drop := {"x": point.x, "y": point.y, "item": item, "qty": entries[item]}
		if not group.is_empty():
			drop.group = group
		data.drops[next_id("d")] = drop
	return true

func equipped_item(player: Dictionary) -> String:
	return player.bag[int(player.get("equipped", 0))].get("item", "")

func wear_clothing(player: Dictionary, slot: int) -> String:
	var garment: String = player.bag[slot].get("item", "")
	if garment not in Pack.GARMENTS:
		return "invalid_slot"
	var previous: String = player.get("clothing", "")
	if previous == garment:
		return "already_clothed"
	var bag: Array = player.bag.duplicate(true)
	Pack.take_from_slot(bag, slot, 1)
	if previous in Pack.GARMENTS and Pack.add(bag, previous, 1) != 1:
		return "bag_full"
	player.bag = bag
	player.clothing = garment
	return "clothing_on"

func remove_clothing(player: Dictionary) -> String:
	var garment: String = player.get("clothing", "")
	if garment not in Pack.GARMENTS:
		return "nothing_worn"
	if Pack.add(player.bag, garment, 1) != 1:
		return "bag_full"
	player.clothing = ""
	return "clothing_off"

func craft_item(owner: String, player: Dictionary, item: String, station_id := "") -> String:
	if not Pack.RECIPES.has(item):
		return "denied"
	var stations := Pack.recipe_stations(item)
	var local_stocks: Array[String] = []
	if not stations.is_empty():
		var station := reachable_station(owner, player, station_id)
		if str(station.get("type", "")) not in stations:
			return "station_required"
		local_stocks.append(station_id)
	var ingredients := Pack.ingredients_for(item, available_materials(owner, player, local_stocks))
	if ingredients.is_empty():
		return "cost"
	var payment := prepare_payment(owner, player, ingredients, local_stocks)
	var output := Pack.output_amount(item)
	if payment.is_empty():
		return "cost"
	if Pack.capacity(payment.bag, item) < output:
		return "bag_full"
	Pack.add(payment.bag, item, output)
	commit_payment(player, payment)
	return "crafted:" + item

func drop_item(player: Dictionary, from: int, qty: int) -> String:
	var slot: Dictionary = player.bag[from]
	if slot.is_empty():
		return "invalid_slot"
	if qty <= 0 or qty > int(slot.qty):
		return "invalid_amount"
	if data.drops.size() >= MAX_GROUND_PILES:
		return "ground_full"
	var point := position(player)
	data.drops[next_id("d")] = {"x": point.x, "y": point.y, "item": slot.item, "qty": qty}
	Pack.take_from_slot(player.bag, from, qty)
	return "dropped:%d" % qty

func pickup_item(player: Dictionary, drop_id: String, maximum := 2147483647) -> String:
	if drop_id.begins_with("starter_"):
		var item := drop_id.trim_prefix("starter_")
		return pickup_starter(player, item)
	var drop: Dictionary = data.drops.get(drop_id, {})
	if drop.is_empty():
		return "drop_missing"
	if position(player).distance_to(position(drop)) > REACH:
		return "too_far"
	var amount := Pack.add(player.bag, drop.item, mini(maximum, int(drop.qty)))
	if amount <= 0:
		return "bag_full"
	drop.qty = int(drop.qty) - amount
	if drop.qty == 0:
		data.drops.erase(drop_id)
	return "picked_up:%d" % amount

func starter_drop(player: Dictionary, item: String) -> Dictionary:
	if not STARTER_OFFSETS.has(item):
		return {}
	var qty := 0
	var has_axe: bool = player.bag.any(func(slot: Dictionary) -> bool: return slot.get("item") == "axe")
	var totals := Pack.summary(player.bag)
	if item == "stone":
		qty = int(player.get("starter_stone", 0))
		var has_pickaxe: bool = player.bag.any(func(slot: Dictionary) -> bool: return slot.get("item") == "pickaxe")
		# Leave enough loose stones to recover a lost pickaxe at the starting clearing.
		if not has_pickaxe and clock >= float(player.get("starter_stone_refill_at", 0.0)):
			var required := int(Pack.RECIPES.pickaxe.stone) if has_axe else STARTER_STONE
			qty = maxi(qty, required - int(totals.stone))
	elif not has_axe and int(totals.wood) < int(Pack.ALTERNATE_RECIPES.axe.wood):
		qty = int(Pack.RECIPES.axe.branch) - int(totals.branch)
	if qty <= 0:
		return {}
	var point := Vector2(player.spawn_x, player.spawn_y) + Vector2(STARTER_OFFSETS[item])
	return {"x": point.x, "y": point.y, "item": item, "qty": qty}

func pickup_starter(player: Dictionary, item: String) -> String:
	var drop := starter_drop(player, item)
	if drop.is_empty():
		return "drop_missing"
	if position(player).distance_to(position(drop)) > REACH:
		return "too_far"
	var amount := Pack.add(player.bag, item, int(drop.qty))
	if amount <= 0:
		return "bag_full"
	if item == "stone":
		player.starter_stone = int(drop.qty) - amount
		if int(player.starter_stone) == 0:
			player.starter_stone_refill_at = clock + STARTER_STONE_REFILL_TIME
	return "picked_up:%d" % amount

func dig(id: String, player: Dictionary, cell: Vector2i) -> String:
	if equipped_item(player) != "shovel":
		return "tool_required"
	if world.resource_at(cell) != "clay":
		return "dig_site"
	return gather(id, player, cell)

func resource_left(cell: Vector2i, kind: String) -> int:
	if footprint.has(cell):
		return 0
	var entry: Dictionary = data.deposits.get(cell_key(cell), {})
	if entry.is_empty() or resource_ready(cell, entry):
		return world.resource_amount(cell, kind)
	return int(entry.left)

func resource_ready(cell: Vector2i, entry: Dictionary) -> bool:
	if int(entry.left) != 0 or clock < float(entry.get("regrow_at", INF)) or footprint.has(cell):
		return false
	for direction in World.DIRECTIONS:
		var neighbor: Vector2i = cell + direction
		if world.is_walkable(neighbor) and not footprint.has(neighbor):
			return true
	return false

func resource_cycle(entry: Dictionary) -> int:
	return int(entry.get("cycle", 0)) + int(not entry.is_empty() and int(entry.left) == 0)

func take_resource(cell: Vector2i, kind: String, maximum: int) -> int:
	var left := resource_left(cell, kind)
	var amount := mini(left, maximum)
	if amount > 0:
		var key := cell_key(cell)
		var entry: Dictionary = data.deposits.get(key, {})
		var cycle := resource_cycle(entry)
		var updated := {"x": cell.x, "y": cell.y, "kind": kind, "left": left - amount, "cycle": cycle}
		if amount == left:
			updated.regrow_at = clock + GAME_DAY_SECONDS * world.resource_respawn_days(cell, kind, cycle)
		else:
			for hits_field in ["chop_hits_left", "mine_hits_left"]:
				if int(entry.get(hits_field, 0)) > 0:
					updated[hits_field] = entry[hits_field]
		data.deposits[key] = updated
	return amount

func found(id: String, player: Dictionary) -> String:
	return build(id, player, "settlement_center", Vector2i(position(player).round()) - BUILDINGS.settlement_center.entrance)

func build(id: String, player: Dictionary, kind: String, cell: Vector2i, turns: int = 0) -> String:
	var online_players := {}
	for online in sessions.values():
		online_players[online] = data.players[online]
	var status := building_counts(id)
	var frame := {"players": online_players, "npcs": data.npcs, "bandits": data.bandits, "captives": data.captives, "buildings": data.buildings,
		"known_settlements": data.settlements, "own_settlement": data.settlements.get(id, {}),
		"completed": status.completed, "build_counts": status.counts,
		"available_materials": available_materials(id, player)}
	var problem := Placement.preview(world, frame, id, kind, cell, resource_left, turns)
	if not problem.is_empty():
		return problem
	var price: Dictionary = BUILDINGS[kind].cost()
	var payment := prepare_payment(id, player, price)
	if payment.is_empty():
		return "cost"
	commit_payment(player, payment)
	place_building(id, kind, cell, price, turns)
	return "placed"

func can_build_at(cell: Vector2i) -> bool:
	if not world.is_buildable(cell) or footprint.has(cell):
		return false
	var kind: String = world.resource_at(cell)
	return kind.is_empty() or resource_left(cell, kind) == 0

func place_building(owner: String, kind: String, cell: Vector2i, paid: Dictionary, turns: int = 0) -> String:
	var building_id := next_id("b")
	var design: Resource = BUILDINGS[kind]
	var original_size: Vector2i = design.footprint
	var size := Placement.rotated_size(original_size, turns)
	var entrance := Placement.rotated_offset(design.entrance, original_size, turns)
	if Placement.is_fence(kind):
		var player: Dictionary = data.players.get(owner, {})
		var origin := Vector2i(position(player).round()) if not player.is_empty() else cell + entrance
		var blocked := footprint.duplicate()
		blocked[cell] = true
		var approaches := Placement.fence_neighbors(world, cell, blocked)
		approaches.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(origin) < b.distance_squared_to(origin))
		for side in approaches:
			if Placement.open_neighbor(world, side, blocked) and Placement.path_to(world, origin, side, blocked):
				entrance = side - cell
				break
	data.buildings[building_id] = {
		"owner": owner, "type": kind, "x": cell.x, "y": cell.y,
		"width": size.x, "height": size.y, "turns": turns,
		"entry_dx": entrance.x, "entry_dy": entrance.y,
		"hp": design.hit_points, "progress": 0.0, "paid": paid.duplicate(), "stock": {},
	}
	index_building(building_id)
	return building_id

func building_finished(building: Dictionary) -> void:
	if building.type != "settlement_center" or data.settlements.has(building.owner):
		return
	var owner: String = building.owner
	data.settlements[owner] = {"owner": owner, "name": data.players.get(owner, {}).get("name", "Village"),
		"x": building.x, "y": building.y, "founded_at": clock}

func building_counts(owner: String) -> Dictionary:
	var counts := {}
	var completed := {}
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		var kind: String = building.type
		counts[kind] = int(counts.get(kind, 0)) + 1
		if float(building.progress) >= 100.0:
			completed[kind] = int(completed.get(kind, 0)) + 1
	if data.settlements.has(owner):
		completed.settlement_center = 1
	return {"counts": counts, "completed": completed}

func has_completed_building(owner: String, kind: String) -> bool:
	if kind == "settlement_center":
		return data.settlements.has(owner)
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type == kind and float(building.progress) >= 100.0:
			return true
	return false

func station_near(owner: String, player: Dictionary, kind: String) -> String:
	var nearest := ""
	var distance := REACH * REACH
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type != kind or float(building.progress) < 100.0:
			continue
		var separation := position(player).distance_squared_to(Vector2(entrance_of(building)))
		if separation <= distance and near_entrance(player, building):
			nearest = id
			distance = separation
	return nearest

func reachable_station(owner: String, player: Dictionary, id: String) -> Dictionary:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or float(building.get("progress", 0.0)) < 100.0 or not near_entrance(player, building):
		return {}
	return building

func entrance_of(building: Dictionary) -> Vector2i:
	var preferred := Placement.entrance_of(building)
	if Placement.is_fence(building.type):
		var approaches := Placement.fence_neighbors(world, Vector2i(position(building)), footprint)
		if not approaches.is_empty() and preferred not in approaches:
			return approaches[0]
	return preferred

func near_entrance(player: Dictionary, building: Dictionary) -> bool:
	if Placement.is_fence(building.type):
		var anchor := Vector2i(position(building))
		if not can_reach_resource(player, anchor):
			return false
		for side in Placement.fence_neighbors(world, anchor, footprint):
			if can_reach_resource(player, side):
				return true
		return false
	var entrance := entrance_of(building)
	return position(player).distance_squared_to(Vector2(entrance)) <= REACH * REACH and can_reach_resource(player, entrance)

func altar_id(owner: String) -> String:
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type == "settlement_center" and float(building.progress) >= 100.0:
			return id
	return ""

func work_at(owner: String, player: Dictionary, id: String) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.is_empty() or building.owner != owner:
		return "denied"
	if not near_entrance(player, building):
		return "near_entrance"
	if not building.has("upgrade_to") and float(building.progress) >= 100.0 and float(building.hp) >= float(BUILDINGS[building.type].hit_points):
		return "healthy_building"
	intents[owner].work_on = id
	return "working"

func upgrade_fence(owner: String, player: Dictionary, id: String) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or building.get("type") != "wood_fence":
		return "denied"
	if float(building.progress) < 100.0 or building.has("upgrade_to"):
		return "build_in_progress"
	if not near_entrance(player, building):
		return "near_entrance"
	var design: Resource = BUILDINGS.stone_fence
	for requirement: String in design.requires:
		if not has_completed_building(owner, requirement):
			return "prerequisite"
	var payment := prepare_payment(owner, player, design.cost())
	if payment.is_empty():
		return "cost"
	commit_payment(player, payment)
	building.upgrade_to = design.kind
	building.upgrade_progress = 0.0
	return "fence_upgrade_started"

func convert_gate(owner: String, player: Dictionary, id: String) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or not Placement.is_fence(str(building.get("type", ""))) or Placement.is_gate(building):
		return "denied"
	if float(building.progress) < 100.0 or building.has("upgrade_to"):
		return "build_in_progress"
	if not near_entrance(player, building):
		return "near_entrance"
	var axis := Placement.gate_axis(building, data.buildings, footprint)
	if axis.is_empty():
		return "gate_straight_required"
	var payment := prepare_payment(owner, player, Placement.GATE_COSTS[building.type])
	if payment.is_empty():
		return "cost"
	commit_payment(player, payment)
	building.gate_axis = axis
	building.gate_open = false
	return "gate_converted"

func set_gate(owner: String, player: Dictionary, id: String, open: bool) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or not Placement.is_gate(building):
		return "denied"
	if not near_entrance(player, building):
		return "near_entrance"
	if Placement.gate_open(building) == open:
		return ""
	var cell := Vector2i(position(building))
	if not open and _gate_occupied(cell):
		return "gate_occupied"
	building.gate_open = open
	if open:
		open_gate_cells[cell] = true
	else:
		open_gate_cells.erase(cell)
	_route_footprint_dirty = true
	return "gate_opened" if open else "gate_closed"

func _gate_occupied(cell: Vector2i) -> bool:
	for id: String in sessions.values():
		if _actor_in_gate(data.players[id], cell):
			return true
	for group in ["npcs", "animals", "bandits", "captives"]:
		for actor: Dictionary in data.get(group, {}).values():
			if _actor_in_gate(actor, cell):
				return true
	return false

static func _actor_in_gate(actor: Dictionary, cell: Vector2i) -> bool:
	var offset := (position(actor) - Vector2(cell)).abs()
	return offset.x <= 0.56 and offset.y <= 0.56 and float(actor.get("health", actor.get("hp", 100.0))) > 0.0

func navigation_blockers() -> Dictionary:
	if open_gate_cells.is_empty():
		return footprint
	if _route_footprint_dirty:
		_route_footprint = footprint.duplicate()
		for tile: Vector2i in open_gate_cells:
			_route_footprint.erase(tile)
		_route_footprint_dirty = false
	return _route_footprint

func use_building(owner: String, player: Dictionary, id: String, verb: String) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.is_empty() or building.owner != owner:
		return "denied"
	if not near_entrance(player, building):
		return "near_entrance"
	if float(building.progress) < 100.0:
		return "building_incomplete"
	return Services.use(self, owner, player, id, verb)

func index_building(id: String) -> void:
	var building: Dictionary = data.buildings[id]
	building.width = int(building.get("width", 1))
	building.height = int(building.get("height", 1))
	building.stock = building.get("stock", {})
	for cell in Placement.cells(Vector2i(position(building)), Placement.size_of(building)):
		footprint[cell] = id
		if Placement.gate_open(building):
			open_gate_cells[cell] = true
		var key := cell_key(cell)
		var source: String = world.resource_at(cell)
		if not source.is_empty() and not data.deposits.has(key):
			data.deposits[key] = {"x": cell.x, "y": cell.y, "kind": source, "left": 0, "regrow_at": clock}
	if not by_owner.has(building.owner):
		by_owner[building.owner] = []
	by_owner[building.owner].append(id)
	_route_footprint_dirty = true

func set_legacy_entrance(building: Dictionary) -> void:
	var anchor := Vector2i(position(building))
	var offset := Vector2i.DOWN
	for candidate in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
		var entry: Vector2i = anchor + candidate
		if not footprint.has(entry) and world.is_walkable(entry):
			offset = candidate
			break
	building.entry_dx = offset.x
	building.entry_dy = offset.y

func can_move(point: Vector2, allow_swimming := false) -> bool:
	var cell := Vector2i(point.round())
	if not safe_cell(cell) or not (world.is_walkable(cell) or (allow_swimming and world.is_swimmable(cell))):
		return false
	if footprint.has(cell):
		var building: Dictionary = data.buildings[footprint[cell]]
		return open_gate_cells.has(cell) or float(building.progress) < 100.0 or not BUILDINGS[building.type].blocking
	return true

func accept_rescued_resident(owner: String, captive: Dictionary) -> String:
	if altar_id(owner).is_empty():
		return "found_first"
	var population := 0
	var occupied := {}
	for npc: Dictionary in data.npcs.values():
		if npc.owner != owner:
			continue
		population += 1
		var home_id := str(npc.get("home", ""))
		occupied[home_id] = int(occupied.get(home_id, 0)) + 1
	if population >= 8:
		return "beds"
	var homes: Array[String] = []
	for id: String in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type == "house" and float(building.progress) >= 100.0:
			homes.append(id)
	if homes.is_empty():
		return "needs_home"
	var start := Vector2i(position(captive).round())
	homes.sort_custom(func(a: String, b: String) -> bool:
		return start.distance_squared_to(entrance_of(data.buildings[a])) < start.distance_squared_to(entrance_of(data.buildings[b])))
	var status := "beds"
	for home in homes:
		if int(occupied.get(home, 0)) >= int(BUILDINGS.house.beds):
			continue
		var destination := entrance_of(data.buildings[home])
		if navigation_blockers().has(destination) or not can_move(Vector2(destination)):
			status = "no_path"
			continue
		if start != destination and world.find_path(start, destination, navigation_blockers()).is_empty():
			status = "no_path"
			continue
		return send_rescued_resident(owner, captive, home, start, destination)
	return status

func send_rescued_resident(owner: String, captive: Dictionary, home: String, start: Vector2i, destination: Vector2i) -> String:
	var npc_id := next_id("n")
	data.npcs[npc_id] = {
		"owner": owner, "name": captive.name,
		"x": start.x, "y": start.y, "health": 100.0, "role": "idle", "home": home,
		"state": "idle", "carried": 0, "worked": 0, "delivered": 0,
	}
	if start != destination and not worker_system.send_to(npc_id, destination):
		data.npcs.erase(npc_id)
		return "no_path"
	return "rescued"

func storage_for(id: String, point: Vector2, require_space: bool) -> String:
	var nearest := ""
	var distance := INF
	var shared := false
	for building_id in by_owner.get(id, []):
		var building: Dictionary = data.buildings[building_id]
		if building.type not in UNLIMITED_STORAGE_TYPES:
			continue
		var capacity := storage_capacity(building)
		if capacity <= 0:
			continue
		if require_space and (building.type == "player_house" or Items.count(building.stock) >= capacity):
			continue
		var separation := Vector2(entrance_of(building)).distance_squared_to(point)
		var warehouse: bool = require_space and building.type == "warehouse"
		if (warehouse and not shared) or (warehouse == shared and separation < distance):
			distance = separation
			nearest = building_id
			shared = warehouse
	return nearest

func storage_capacity(building: Dictionary) -> int:
	if building.is_empty() or float(building.progress) < 100.0:
		return 0
	if building.type in UNLIMITED_STORAGE_TYPES:
		return UNLIMITED_STOCK_CAPACITY
	return maxi(int(BUILDINGS[building.type].storage), Items.count(building.stock))

func resident_storage_capacity(building: Dictionary) -> int:
	if building.is_empty():
		return 0
	if float(building.progress) < 100.0:
		return maxi(CONSTRUCTION_STOCK, Items.count(building.stock))
	return storage_capacity(building)

func warehouse_transfer(id: String, player: Dictionary, kind: String, deposit: bool, selected := "") -> String:
	var target := selected if not selected.is_empty() else storage_for(id, position(player), false)
	if target.is_empty():
		return "needs_warehouse"
	var building: Dictionary = data.buildings.get(target, {})
	var capacity := resident_storage_capacity(building)
	if capacity <= 0 or building.owner != id:
		return "denied"
	if not near_entrance(player, building):
		return "near_warehouse"
	if kind not in Items.STORABLE:
		return "denied"
	if not deposit:
		return withdraw_stock(player.bag, building.stock, kind, 10)
	var carry: Dictionary = Pack.summary(player.bag)
	var moved := Items.transfer(carry, building.stock, kind, 10, capacity)
	Pack.remove(player.bag, kind, moved)
	return "stored:%d" % moved if moved > 0 else "nothing_moved"

func stock_move(owner: String, player: Dictionary, id: String, entry: Array, qty: int) -> String:
	if qty < 1 or qty > MAX_STOCK_MOVE:
		return "invalid_amount"
	if entry.size() != 2:
		return "denied"
	var building: Dictionary = data.buildings.get(id, {})
	var capacity := storage_capacity(building)
	if building.get("owner") != owner or capacity <= 0:
		return "denied"
	if not near_entrance(player, building):
		return "near_warehouse"
	if entry[0] is int and entry[1] is String and entry[1] in Items.STORABLE:
		return store_bag_slot(player.bag, building.stock, capacity, entry[0], entry[1], qty)
	if entry[0] is String and entry[0] in Items.STORABLE and entry[1] is int:
		return withdraw_stock(player.bag, building.stock, entry[0], qty, entry[1])
	return "denied"

func store_bag_slot(bag: Array, stock: Dictionary, capacity: int, index: int, expected_item: String, qty: int) -> String:
	if not Pack.valid_slot(index):
		return "invalid_slot"
	var slot: Dictionary = bag[index]
	if slot.get("item") != expected_item:
		return "invalid_slot"
	var moved := mini(mini(qty, int(slot.qty)), capacity - Items.count(stock))
	if moved <= 0:
		return "nothing_moved"
	Pack.take_from_slot(bag, index, moved)
	stock[expected_item] = int(stock.get(expected_item, 0)) + moved
	return "stored:%d" % moved

func withdraw_stock(bag: Array, stock: Dictionary, item: String, qty: int, target_slot := -1) -> String:
	if target_slot != -1:
		if not Pack.valid_slot(target_slot):
			return "invalid_slot"
		var slot: Dictionary = bag[target_slot]
		if not slot.is_empty() and slot.item != item:
			return "invalid_slot"
	var available := int(stock.get(item, 0))
	if available <= 0:
		return "nothing_moved"
	var requested := mini(qty, available)
	var moved := Pack.add(bag, item, requested) if target_slot == -1 else Pack.add_to_slot(bag, item, requested, target_slot)
	if moved <= 0:
		return "bag_full"
	stock[item] = available - moved
	return "withdrawn:%d" % moved

func shared_storage(owner: String) -> Array[String]:
	var ids: Array[String] = []
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type == "warehouse" and storage_capacity(building) > 0:
			ids.append(id)
	return ids

func available_materials(owner: String, player: Dictionary, nearby_stocks: Array[String] = []) -> Dictionary:
	var totals := Pack.summary(player.bag)
	for id in payment_stocks(owner, nearby_stocks):
		for item in data.buildings[id].stock:
			totals[item] = int(totals.get(item, 0)) + int(data.buildings[id].stock[item])
	return totals

func payment_stocks(owner: String, nearby_stocks: Array[String]) -> Array[String]:
	var ids := nearby_stocks.duplicate()
	for id in shared_storage(owner):
		if id not in ids:
			ids.append(id)
	return ids

func prepare_payment(owner: String, player: Dictionary, cost: Dictionary, nearby_stocks: Array[String] = []) -> Dictionary:
	var bag: Array = player.bag.duplicate(true)
	var carry := Pack.summary(bag)
	var stocks := {}
	var warehouses := payment_stocks(owner, nearby_stocks)
	for item in cost:
		var remaining := int(cost[item])
		var held := mini(int(carry.get(item, 0)), remaining)
		Pack.remove(bag, item, held)
		remaining -= held
		for id in warehouses:
			if remaining <= 0:
				break
			var stock: Dictionary = stocks.get(id, data.buildings[id].stock)
			var amount := mini(remaining, int(stock.get(item, 0)))
			if amount > 0:
				if not stocks.has(id):
					stock = stock.duplicate()
					stocks[id] = stock
				stock[item] = int(stock[item]) - amount
				remaining -= amount
		if remaining > 0:
			return {}
	return {"bag": bag, "stocks": stocks}

func commit_payment(player: Dictionary, payment: Dictionary) -> void:
	player.bag.assign(payment.bag)
	for id in payment.stocks:
		data.buildings[id].stock = payment.stocks[id]

func attack(id: String, player: Dictionary, direction: Vector2, target_id := "") -> String:
	if direction.length_squared() < 0.01 or player.stamina < 14.0:
		return "tired"
	player.stamina = maxf(0.0, float(player.stamina) - 14.0)
	intents[id].swing_until = clock + 0.38
	var tool := equipped_item(player)
	if not target_id.is_empty():
		if data.bandits.has(target_id):
			return attack_bandit(player, target_id, direction, tool)
		return attack_wildlife(player, target_id, direction, tool)
	var attacker := position(player)
	var closest := MELEE_REACH
	var target := ""
	for other in sessions.values():
		if other == id or clock < float(intents[other].get("grace_until", 0.0)):
			continue
		var distance := position(data.players[other]).distance_to(attacker)
		if distance <= closest and in_melee_range(attacker, position(data.players[other]), direction):
			closest = distance
			target = other
	var raider := ""
	for bandit_id: String in data.bandits:
		var bandit: Dictionary = data.bandits[bandit_id]
		if float(bandit.health) <= 0.0:
			continue
		var distance := attacker.distance_to(position(bandit))
		if distance <= closest and in_melee_range(attacker, position(bandit), direction):
			closest = distance
			raider = bandit_id
	if not raider.is_empty():
		return attack_bandit(player, raider, direction, tool)
	if target.is_empty():
		for animal in wildlife.nearby(attacker, MELEE_REACH):
			var record: Dictionary = data.animals[animal]
			var distance := position(record).distance_to(attacker)
			if distance <= closest and in_melee_range(attacker, position(record), direction):
				closest = distance
				target = animal
		return "miss" if target.is_empty() else attack_wildlife(player, target, direction, tool)
	var result := damage_player(target, float(MELEE_DAMAGE.get(tool, 6.0)))
	if result != "miss":
		player.xp = int(player.xp) + (1 if result == "blocked" else 3)
	return result

func damage_player(id: String, damage: float) -> String:
	if not intents.has(id) or clock < float(intents[id].get("grace_until", 0.0)):
		return "miss"
	var victim: Dictionary = data.players[id]
	var blocked := active_block(id)
	if blocked:
		damage = maxf(1.0, floorf(damage * 0.25))
		victim.stamina = maxf(0.0, float(victim.stamina) - 15.0)
	damage = Services.defended_damage(self, id, victim, damage)
	victim.health = maxf(0.0, float(victim.health) - damage)
	if float(victim.health) <= 0.0:
		respawn(id, victim)
		return "defeated"
	return "blocked" if blocked else "hit"

func in_melee_range(origin: Vector2, target: Vector2, direction: Vector2) -> bool:
	var offset := target - origin
	var distance := offset.length()
	return distance <= MELEE_REACH and (distance < 0.08 or direction.normalized().dot(offset.normalized()) > 0.40) \
		and can_move(origin + offset * 0.5)

func attack_wildlife(actor: Dictionary, animal_id: String, direction: Vector2, tool: String) -> String:
	var record: Dictionary = data.animals.get(animal_id, {})
	var origin := position(actor)
	if record.is_empty() or not wildlife.visible(record) or not in_melee_range(origin, position(record), direction):
		return "miss"
	var result: String = wildlife.hit(animal_id, float(MELEE_DAMAGE.get(tool, 6.0)), origin)
	if result == "animal_killed" and actor.has("xp"):
		actor.xp = int(actor.xp) + 3
	return result

func attack_bandit(actor: Dictionary, bandit_id: String, direction: Vector2, tool: String) -> String:
	var bandit: Dictionary = data.bandits.get(bandit_id, {})
	var origin := position(actor)
	if bandit.is_empty() or float(bandit.health) <= 0.0 or not in_melee_range(origin, position(bandit), direction):
		return "miss"
	var damage := float(MELEE_DAMAGE.get(tool, 6.0))
	var result: String = rescue.hit(bandit_id, damage, origin) if bandit.has("camp_id") else raid.hit(bandit_id, damage, origin)
	if result == "bandit_defeated" and actor.has("xp"):
		actor.xp = int(actor.xp) + 3
	return result

func respawn(id: String, player: Dictionary) -> void:
	var anchor: Dictionary = data.settlements.get(id, {"x": player.spawn_x, "y": player.spawn_y})
	var center := position(anchor)
	var home: Dictionary = data.buildings.get(player.get("home_building", ""), {})
	if not home.is_empty() and home.owner == id and home.type == "player_house" and float(home.progress) >= 100.0:
		center = Vector2(entrance_of(home))
	var point := center
	for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.ONE]:
		if can_move(center + offset):
			point = center + offset
			break
	player.x = point.x
	player.y = point.y
	player.health = 100.0
	player.stamina = 65.0
	player.respawns = int(player.respawns) + 1
	var carry := Pack.summary(player.bag)
	for kind in ["wood", "stone"]:
		var count := int(carry[kind])
		Pack.remove(player.bag, kind, count - floori(count * 0.75))
	intents[id].merge({"grace_until": clock + 5.0, "input_until": 0.0}, true)
	intents[id].erase("work_on")

func refresh_spatial() -> void:
	spatial.clear()
	for id in sessions.values():
		var player: Dictionary = data.players[id]
		var record := player.duplicate(false)
		record.erase("credential")
		record.erase("bag")
		record.erase("equipped")
		record.erase("starter_stone")
		record.erase("starter_stone_refill_at")
		var item := equipped_item(player)
		record.held_item = item if item in ["axe", "pickaxe", "iron_pickaxe", "shovel", "stone_knife", "stone_sword"] else ""
		record.working = intents[id].get("work_on", "")
		record.running = bool(intents[id].get("running", false))
		record.swimming = world.is_swimmable(Vector2i(position(player).round()))
		record.swing = clock < float(intents[id].get("swing_until", 0.0))
		record.block = active_block(id)
		index_snapshot("players", id, record)
	for kind in ["buildings", "npcs", "settlements", "deposits", "drops", "animals", "captives"]:
		for id in data[kind]:
			var record: Dictionary = data[kind][id]
			if kind == "deposits" and resource_ready(Vector2i(position(record)), record):
				continue
			if kind == "animals" and not Wildlife.visible(record):
				continue
			if kind == "npcs":
				if record.get("job_status") == "sheltered":
					continue
				record = spatial_npc(record)
			if kind == "captives":
				record = rescue.public_captive(record)
			index_snapshot(kind, id, record)
	for id: String in data.bandits:
		var bandit: Dictionary = data.bandits[id]
		if float(bandit.health) <= 0.0:
			continue
		index_snapshot("bandits", id, {"raid_id": bandit.get("raid_id", ""), "camp_id": bandit.get("camp_id", ""),
			"variant": bandit.get("variant", ""), "x": bandit.x, "y": bandit.y,
			"health": bandit.health, "max_health": bandit.max_health, "state": bandit.state,
			"facing_x": bandit.get("facing_x", 0.0), "facing_y": bandit.get("facing_y", 0.0),
			"held_item": bandit.get("held_item", "stone_knife"), "swing_until": bandit.get("swing_until", 0.0)})

func index_snapshot(kind: String, id: String, record: Dictionary) -> void:
	var chunk: Vector2i = world.chunk_coord(Vector2i(position(record)))
	if not spatial.has(chunk):
		spatial[chunk] = []
	spatial[chunk].append([kind, id, record])

func _survey_snapshot(id: String, player: Dictionary) -> Dictionary:
	var center := Vector2i(position(player).round())
	var sight: Array[Vector3i] = []
	if float(player.get("health", 0.0)) > 0.0:
		sight.append(Vector3i(center.x, center.y, Fog.PLAYER_RADIUS))
	for resident: Dictionary in data.npcs.values():
		if resident.owner != id or not resident.get("arrived", true) or resident.get("job_status") == "sheltered" \
				or float(resident.get("health", 100.0)) <= 0.0:
			continue
		var tile := Vector2i(position(resident).round())
		sight.append(Vector3i(tile.x, tile.y, Fog.RESIDENT_RADIUS))
	var history: Dictionary = data.exploration.get_or_add(id, {})
	var previous: Array = _last_sight.get(id, [])
	if previous != sight:
		var moved: Array = sight.filter(func(disc: Vector3i) -> bool: return disc not in previous)
		Fog.survey(history, moved, Fog.world_limits(world))
		_last_sight[id] = sight
	var bounds := Fog.snapshot_bounds(world, center)
	return {"bounds": bounds, "sight": sight, "explored": Fog.chunks_in(history, bounds)}

func snapshot(id: String) -> Dictionary:
	var player: Dictionary = data.players[id]
	var point := position(player)
	var start: Vector2i = world.chunk_coord(Vector2i(point) - Vector2i.ONE * SNAPSHOT_RANGE)
	var end: Vector2i = world.chunk_coord(Vector2i(point) + Vector2i.ONE * SNAPSHOT_RANGE)
	var fog := _survey_snapshot(id, player)
	var sight: Array = fog.sight
	var explored: Dictionary = fog.explored
	var settlements := {}
	for sid: String in data.settlements:
		var settlement: Dictionary = data.settlements[sid]
		if sid == id or Fog.has_explored(Vector2i(position(settlement).round()), explored):
			settlements[sid] = settlement
	var status := building_counts(id)
	var center := altar_id(id)
	var book := {"available": not center.is_empty() and near_entrance(player, data.buildings[center]),
		"clock": clock, "residents": {}, "sites": {}}
	if not center.is_empty():
		book.altar = entrance_of(data.buildings[center])
	var result := {
		"game_time": clock, "calendar_time": calendar_time(), "players": {}, "npcs": {}, "buildings": {}, "deposits": {}, "drops": {}, "animals": {},
		"bandits": {}, "raid": raid.summary(),
		"captives": {}, "camps": rescue.overview(point), "fog": fog,
		"sound_events": nearby_world_sounds(point),
		"settlements": {}, "known_settlements": settlements,
		"inventory": Pack.summary(player.bag), "bag": player.bag.duplicate(true), "equipped": int(player.equipped),
		"clothing": player.clothing,
		"stock": Items.empty_stock(), "stations": {}, "craft_stations": {}, "storages": {}, "residents": {}, "map_marks": {},
		"completed": status.completed, "build_counts": status.counts, "available_materials": available_materials(id, player),
		"delivered": 0, "population": 0, "own_settlement": data.settlements.get(id, {}),
		"resident_book": book, "manual_work": intents[id].get("work_on", ""),
	}
	for item: String in STARTER_OFFSETS:
		var drop := starter_drop(player, item)
		if not drop.is_empty() and Fog.is_in_sight(Vector2i(position(drop).round()), sight):
			result.drops["starter_" + item] = drop
	for x in range(start.x, end.x + 1):
		for y in range(start.y, end.y + 1):
			for entry in spatial.get(Vector2i(x, y), []):
				var kind: String = entry[0]
				var record: Dictionary = entry[2]
				var location := position(record)
				if location.distance_squared_to(point) > SNAPSHOT_RANGE * SNAPSHOT_RANGE:
					continue
				var cell := Vector2i(location.round())
				if kind in Fog.MOVING_GROUPS:
					if (kind != "players" or entry[1] != id) and not Fog.is_in_sight(cell, sight):
						continue
				elif (kind != "buildings" or record.owner != id) and not Fog.has_explored(cell, explored):
					continue
				if kind == "buildings" and record.owner != id:
					record = record.duplicate(false)
					record.erase("stock")
				result[kind][entry[1]] = record
	for bid in by_owner.get(id, []):
		var building: Dictionary = data.buildings[bid]
		if Pack.is_workstation(building.type) and not reachable_station(id, player, bid).is_empty():
			result.craft_stations[bid] = {"type": building.type, "stock": building.stock, "crop": building.get("crop", {})}
		if building.type == "warning_sign" and float(building.progress) >= 100.0 and building.get("marked", true):
			result.map_marks[bid] = {"x": building.x, "y": building.y, "type": building.type, "marked": true}
		var entry := entrance_of(building)
		var capacity := resident_storage_capacity(building)
		if book.available:
			book.sites[bid] = {"type": building.type, "x": building.x, "y": building.y, "progress": building.progress,
				"entry_x": entry.x, "entry_y": entry.y, "capacity": capacity, "stock": building.stock}
		if capacity > 0:
			result.storages[bid] = {"type": building.type, "stock": building.stock, "near": near_entrance(player, building),
				"capacity": capacity, "unlimited": capacity == UNLIMITED_STOCK_CAPACITY, "progress": building.progress}
			for kind in Items.STORABLE:
				result.stock[kind] += int(building.stock.get(kind, 0))
	for kind in ["carpenter", "smith", "garden", "herbalist", "trader", "campfire", "bonfire", "kitchen", "tailor"]:
		var station := station_near(id, player, kind)
		if not station.is_empty():
			result.stations[kind] = {"id": station, "crop": data.buildings[station].get("crop", {}), "stock": data.buildings[station].stock}
	for nid in data.npcs:
		var npc: Dictionary = data.npcs[nid]
		if npc.owner == id and npc.get("arrived", true):
			result.residents[nid] = spatial_npc(npc)
			if book.available:
				book.residents[nid] = npc
			result.population += 1
			result.delivered += int(npc.delivered)
	return result

func spatial_npc(npc: Dictionary) -> Dictionary:
	var public := {}
	for field in ["owner", "name", "x", "y", "health", "role", "state", "job_status", "carried", "worked", "delivered",
			"home", "tool", "clothing", "working", "swing"]:
		if npc.has(field):
			public[field] = npc[field]
	if npc.get("working", false) and npc.get("task", {}).get("kind") == "build_assist":
		public.building_work = true
	elif npc.get("state") in ["build", "repair"]:
		public.building_work = true
	return public

static func position(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))

static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]

static func safe_cell(cell: Vector2i) -> bool:
	return absi(cell.x) <= 20000 and absi(cell.y) <= 20000
