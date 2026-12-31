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
const Demolition = preload("res://scripts/demolition.gd")
const RepairCost = preload("res://scripts/repair_cost.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Appearance = preload("res://art/character_sprites.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const MapEvents = preload("res://scripts/map_events.gd")
const Newcomers = preload("res://scripts/newcomers.gd")
const Clans = preload("res://scripts/clans.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const RiverIce = preload("res://scripts/river_ice.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Yards = preload("res://scripts/yards.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const Winter = preload("res://scripts/winter.gd")
const Wind = preload("res://scripts/wind.gd")
const Storms = preload("res://scripts/storm_system.gd")
const TreeFalls = preload("res://scripts/tree_falls.gd")
const GameOver = preload("res://scripts/game_over.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const Traps = preload("res://scripts/trap_system.gd")
const Homes = preload("res://scripts/homes.gd")
const Growth = preload("res://scripts/village_growth.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const Drawbridge = preload("res://scripts/drawbridge.gd")
const RiverWorks = preload("res://scripts/river_works.gd")
const Prologue = preload("res://scripts/prologue.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const Ballistas = preload("res://scripts/ballista_system.gd")
const Fortifications = preload("res://scripts/fortifications.gd")
const GateDefenses = preload("res://scripts/gate_defenses.gd")
const RaidRewards = preload("res://scripts/raid_rewards.gd")
const RaidStats = preload("res://scripts/raid_statistics.gd")
const BUILDINGS := Economy.BUILDINGS
const REACH := 2.25
const TERRITORY := Placement.TERRITORY
const JOIN_SEARCH_RADIUS := 8
# The names of the first team in earlier versions, so their JSON v15 saves stay valid both ways.
const SHARED_TEAM := 1
const SHARED_OWNER := "team_1"
const RUN_SPEED := 3.75
const BLOCK_SPEED := 1.45
const CROUCH_SPEED := 1.6
# A crouching hero has to come this much closer before a camp guard or an animal notices.
const CROUCH_NOTICE := 0.5
const SNAPSHOT_RANGE := 50
const WORLD_SOUND_RADIUS := 14.0
const WORLD_SOUND_LIFETIME := 1.5
# Long enough for a guest to hear of a death even when a few snapshots are lost.
const SLAIN_LIFETIME := 2.0
const MAX_WORLD_SOUNDS := 64
const SAVE_PERIOD := 5.0
const GAME_DAY_SECONDS := Calendar.DAY_SECONDS
const MAX_GROUND_PILES := 512
# The entrance of a building lies at its walls, so a hero in reach of it stands no farther than this from the corner.
const STATION_SEARCH := 8.0
const STATION_KINDS := ["carpenter", "smith", "garden", "herbalist", "trader", "campfire", "bonfire", "kitchen", "tailor"]
const UNLIMITED_STORAGE_TYPES := ["warehouse", "player_house"]
const UNLIMITED_STOCK_CAPACITY := 1 << 40
const MAX_STOCK_MOVE := Pack.STACK_LIMIT
const STARTER_OFFSETS := {"branch": Vector2(-0.9, 0.8), "stone": Vector2(0.9, 0.5)}
const STARTER_STONE := Pack.RECIPES.axe.stone + Pack.RECIPES.pickaxe.stone
const STARTER_STONE_REFILL_TIME := 30.0
const HARVEST_STRIKE_STAMINA := 8.0
const MELEE_DAMAGE := Items.WEAPON_DAMAGE
const MELEE_REACH := 1.85
const POCKET_CELLS := 48
const BOW_DRAW_SECONDS := 0.45
const MELEE_AIM_DOT := 0.40
const BOW_TARGET_AIM_DOT := 0.90
const BOW_UNTARGETED_WIDTH := 0.45
const COMBAT_DISPLAY_TIME := 5.0
const SATIETY_DECAY := StationWork.MAX_SATIETY / GAME_DAY_SECONDS
const DEPLETED_NEED_DAMAGE := 1.0
const LOW_SATIETY := 30.0
const LOW_HYGIENE := 30.0
const LOW_WARMTH := 35.0
const LOW_MORALE := 35.0
const MAX_MORALE_MISS_CHANCE := 0.45
const MORALE_PER_DAMAGE := 0.4
const HIT_MORALE := 5.0
const VICTORY_MORALE := 15.0
const COMMAND_INTERVALS := {
	"choose_raid_reward": 0.25,
	"gather": 0.30, "mine": 0.50, "attack": 0.64, "found": 0.40, "build": 0.30,
	"rescue": 0.35, "open_chest": 0.35, "light_brazier": 0.35, "tend": 0.35, "welcome": 0.35, "talk": 0.35, "transfer": 0.16, "order": 0.22, "slot_move": 0.10,
	"stock_move": 0.10, "home_store": 0.16, "resident_item_move": 0.10,
	"slot_split": 0.16, "slot_drop": 0.20, "craft": 0.25, "equip": 0.08,
	"pickup": 0.20, "dig": 0.35, "dig_line": 0.40, "dig_cancel": 0.3, "river": 0.35, "plant": 0.3, "harvest_crop": 0.3, "use_item": 0.3,
	"work": 0.30, "job": 0.25, "use_building": 0.25, "fence_line": 0.40,
	"upgrade_fence": 0.30, "upgrade_weapon": 0.30,
	"convert_gate": 0.30, "set_gate": 0.30, "demolish": 0.15,
	"wear": 0.2, "unwear": 0.2,
	"choose_clan": 0.5, "hire_fighter": 0.5,
	"learn_skill": 0.2, "forget_skills": 0.5, "use_skill": 0.1,
	"lift": 0.25, "give_up": 0.5,
	"begin_prologue": 0.5, "wake_up": 0.2,
	"work_stop": 0.15, "resident_task": 0.25, "resident_cancel": 0.25, "resident_gear": 0.25, "resident_post": 0.25,
}

# A person lying in the snow needs both hands to get out.
const HAND_ACTIONS := ["gather", "mine", "attack", "bow_draw", "bow_release", "found", "build", "fence_line", "demolish", "work", "dig", "river", "plant", "harvest_crop", "use_skill", "light_brazier"]

var world: RefCounted
var drifts := Drifts.new()
var ice := RiverIce.new()
var yards: Yards
var worker_system: RefCounted
var wildlife: RefCounted
var raid: RefCounted
var rescue: RefCounted
var map_events: MapEvents
var newcomers: Newcomers
var save_path: String
var data: Dictionary
var sessions := {}
var intents := {}
# Residents and enemies in a drift. It is not saved, so a loaded world starts with everyone on their feet.
var snowbound: Dictionary[String, Dictionary] = {}
# Enemies in the water, with the time they fell in. Not saved either.
var sunk: Dictionary[String, Dictionary] = {}
# Heroes without health who wait for a friend.
var fallen := Fallen.new()
# Heroes who dig trenches.
var trenches := Trenches.new()
# The bridges over the rivers and the old dams.
var river := RiverWorks.new()
# New heroes who still lie where they came into the world.
var prologue := Prologue.new()
var ballistas := Ballistas.new()
var combat_until := {}
var footprint := {}
var open_gate_cells := {}
# The drawbridges of all gates, see drawbridge.gd.
var bridges: Dictionary[String, Array] = {}
var _bridges_changed := true
var _route_footprint := {}
var _route_footprint_dirty := true
var _obstacles := {}
var _obstacles_at := -INF
var by_owner := {}
## What the snapshots tell about people and animals, and about buildings and finds, by chunk.
var spatial := {}
var _still := {}
## Key and cell of the deposits by chunk. A deposit never leaves the list, so only new ones have to be added.
var _deposit_keys := {}
var _told_kinds := {}
var _deposits_known := 0
var _last_sight: Dictionary = {}
var world_sounds: Array[Dictionary] = []
var world_sound_serial := 0
# Raiders and animals killed a moment ago: id, place and time. Loot alone does not tell a death from a departure.
var slain: Dictionary[String, Dictionary] = {}
var clock := 0.0
var calendar_offset := 0.0
var last_save := 0.0
var _writing: Saves.Writing
var _write_again := false
var recovered := false
var services_elapsed := 0.0
# A blizzard is blowing now.
var gale := false
# The wind now, in map axes.
var wind := Vector2.ZERO
var storms: Storms
var tree_falls: TreeFalls
var traps: Traps
var _combat_rng := RandomNumberGenerator.new()

func open(seed: int, path: String) -> String:
	save_path = path
	var loaded := Saves.load_world(path)
	if loaded.has("error"):
		return loaded.error
	world_sounds.clear()
	slain.clear()
	combat_until.clear()
	fallen = Fallen.new()
	trenches = Trenches.new()
	river = RiverWorks.new()
	prologue = Prologue.new()
	ballistas = Ballistas.new()
	world_sound_serial = 0
	recovered = loaded.get("recovered", false)
	data = loaded.get("data", {
		"version": Saves.VERSION, "layout": World.CURRENT_LAYOUT, "seed": seed, "next_id": 1, "clock": 0.0,
		"players": {}, "settlements": {}, "buildings": {}, "npcs": {}, "deposits": {},
		"drops": {}, "death_packs": {}, "excavations": {}, Growth.MARK: true,
	})
	var save_version := int(data.version)
	data.erase("match_winner_team")
	if not data.has("death_packs"):
		data.death_packs = {}
	if save_version == Saves.LEGACY_VERSION:
		migrate_inventory()
	if save_version < Saves.QUICK_ACCESS_VERSION:
		for player: Dictionary in data.players.values():
			Pack.extend_bag(player.bag)
	for resident: Dictionary in data.npcs.values():
		if not resident.has("bag"):
			resident.bag = Pack.new_bag()
		elif save_version < Saves.QUICK_ACCESS_VERSION:
			Pack.extend_bag(resident.bag)
	for key: String in ["clans", "raids_repelled"]:
		if not data.get(key) is Dictionary:
			data[key] = {}
	if not data.get("exploration") is Dictionary:
		data.exploration = {}
	Sites.restore(data)
	_last_sight.clear()
	_deposits_known = 0
	_deposit_keys.clear()
	var old_characters := save_version < Saves.CHARACTER_VERSION
	if not Profiles.valid_id(data.get("world_id", "")):
		data.world_id = Profiles.new_id()
	for player in data.players.values():
		player.appearance = Appearance.normalized(player.get("appearance", {}))
		var garment := str(player.get("clothing", "clothing" if old_characters else ""))
		player.clothing = garment if garment in Pack.GARMENTS else ""
		player.satiety = clampf(float(player.get("satiety", StationWork.MAX_SATIETY)), 0.0, StationWork.MAX_SATIETY)
		Heroes.restore(player)
	data.layout = int(data.get("layout", 1))
	clock = float(data.get("clock", 0.0))
	calendar_offset = float(data.get("calendar_offset", 0.0))
	if save_version < Saves.CALENDAR_VERSION:
		migrate_calendar()
	_unite_settlements()
	if not data.get("mild_until") is float:
		data.mild_until = Winter.grace(calendar_time())
	data.version = Saves.VERSION
	last_save = clock
	world = World.new(int(data.seed), int(data.layout))
	world.set_trenches(Trenches.saved(data))
	drifts.setup(world)
	ice.setup(world)
	yards = Yards.new()
	yards.setup(world)
	ice.select(calendar_time())
	sunk.clear()
	worker_system = Workers.new(self)
	footprint.clear()
	open_gate_cells.clear()
	bridges.clear()
	_bridges_changed = true
	by_owner.clear()
	var old_chests := Homes.retire_chests(data)
	for id in data.buildings:
		index_building(id)
	_widen_saved_gates()
	for guard: Dictionary in data.npcs.values():
		if guard.has("fort_stand"):
			var post: Dictionary = data.buildings.get(guard.fort_stand, {})
			if post.get("owner") == guard.owner and Fortifications.is_wall_deck(post):
				Fortifications.place_wall_guard(self, guard, post, guard.fort_stand)
	river.open(self)
	_lay_bridges()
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
	Growth.grow(self)
	map_events = MapEvents.new(self)
	newcomers = Newcomers.new(self)
	storms = Storms.new()
	storms.setup(self)
	tree_falls = TreeFalls.new()
	traps = Traps.new(self)
	Homes.settle(self, old_chests)
	Homes.empty_workshops(self)
	worker_system.resume_construction(self)
	trenches.load_plan(self)
	var altar := altar_id(SHARED_OWNER)
	world.survey_ahead(world.find_spawn(0) if altar.is_empty() else entrance_of(data.buildings[altar]))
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

func weather_seed() -> int:
	return int(world.get("_world_seed"))

func calendar_time() -> float:
	return clock + calendar_offset

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _writing != null:
		_writing.finish()

## Writes the world at once and waits for the disk.
func save() -> Error:
	if _writing != null:
		_saved(_writing.finish())
		_writing = null
	_write_again = false
	data.clock = clock
	data.calendar_offset = calendar_offset
	return _saved(Saves.write_world(save_path, data, recovered))

## Writes the world on a worker thread. The game goes on in the meantime, because a slow disk or an antivirus
## would otherwise stop it for everybody.
func save_soon() -> void:
	if _writing != null:
		_write_again = true
		return
	_write_again = false
	data.clock = clock
	data.calendar_offset = calendar_offset
	_writing = Saves.write_soon(save_path, data, recovered)

func _watch_writing() -> void:
	if _writing == null or not _writing.is_finished():
		return
	_saved(_writing.finish())
	_writing = null
	if _write_again:
		save_soon()

func _saved(result: Error) -> Error:
	if result == OK:
		recovered = false
	else:
		push_error("World save failed (%s): %s" % [result, save_path])
	return result

func next_id(prefix: String) -> String:
	var id := "%s%d" % [prefix, int(data.next_id)]
	data.next_id = int(data.next_id) + 1
	return id

func player_id_for_token(token: String) -> String:
	var digest := token.sha256_text()
	for id: String in data.players:
		if data.players[id].credential == digest:
			return id
	return ""

## Every player fights on the same side and shares one settlement.
func settlement_owner(_player_id: String) -> String:
	return SHARED_OWNER

func clan_of(owner: String) -> String:
	var clan: Variant = data.clans.get(owner, "")
	return clan if Clans.valid(clan) else ""

## Players carry no owner of their own, so their record is matched to its ID.
func clan_of_actor(actor: Dictionary) -> String:
	if data.clans.is_empty():
		return ""
	if actor.has("owner"):
		return clan_of(actor.owner)
	return clan_of(settlement_owner(hero_id(actor)))

## The ID of a player record. Residents and guards get an empty one.
func hero_id(actor: Dictionary) -> String:
	if not actor.has("owner"):
		for id: String in data.players:
			if is_same(data.players[id], actor):
				return id
	return ""

## A new level restores the hero, so it can turn a losing fight.
func grant_xp(id: String, amount: int) -> void:
	var hero: Dictionary = data.players.get(id, {})
	if hero.is_empty() or amount <= 0:
		return
	var before := Heroes.level(hero)
	hero.xp = mini(int(hero.get("xp", 0)) + amount, Heroes.xp_for(Heroes.MAX_LEVEL))
	if Heroes.level(hero) > before and not fallen.has(id):
		hero.health = Heroes.max_health(hero)
		hero.stamina = 100.0
		emit_world_sound("level-up", position(hero))

## Online heroes of a settlement, for experience that the whole village earns.
func grant_settlement_xp(owner: String, amount: int, from_raid := false) -> void:
	for id: String in sessions.values():
		if settlement_owner(id) == owner:
			grant_combat_xp(id, amount, from_raid)

func grant_combat_xp(id: String, amount: int, from_raid: bool) -> void:
	var old := int(data.players.get(id, {}).get("xp", 0))
	grant_xp(id, amount)
	if not from_raid or not data.players.has(id):
		return
	var actual := int(data.players[id].get("xp", 0)) - old
	if actual <= 0:
		return
	var active: Dictionary = data.first_raid
	if active.has("td_stats"):
		RaidStats.xp(active, actual)
	else:
		var report: Dictionary = data.get("td_reports", {}).get(active.owner, {})
		if report.get("id") == active.id:
			report.experience = int(report.experience) + actual

func _grant_kill(actor: Dictionary, amount: int, from_raid := false) -> void:
	var slayer := hero_id(actor)
	if slayer.is_empty():
		return
	grant_combat_xp(slayer, amount, from_raid)
	for id: String in sessions.values():
		if id != slayer and settlement_owner(id) == settlement_owner(slayer) \
				and position(data.players[id]).distance_to(position(actor)) <= Heroes.SHARE_RADIUS:
			grant_combat_xp(id, roundi(amount * Heroes.SHARE), from_raid)

func learn_skill(player: Dictionary, skill: String) -> String:
	var problem := Heroes.learn_problem(player, skill)
	if not problem.is_empty():
		return problem
	var skills: Dictionary = player.get_or_add("skills", {})
	skills[skill] = Heroes.rank(player, skill) + 1
	var gained := Heroes.max_health(player) - float(player.get("max_health", Heroes.BASE_HEALTH))
	player.max_health = Heroes.max_health(player)
	player.health = float(player.health) + maxf(0.0, gained)
	return "skill_gained"

func forget_skills(id: String, player: Dictionary) -> String:
	if player.get("skills", {}).is_empty():
		return "no_skills"
	if combat_until.has(id):
		return "in_combat"
	player.skills = {}
	player.max_health = Heroes.max_health(player)
	player.health = minf(float(player.health), player.max_health)
	return "skills_forgotten"

func use_skill(id: String, player: Dictionary, intent: Dictionary, skill: String, direction: Vector2) -> String:
	if not Heroes.ACTIVE.has(skill) or Heroes.rank(player, skill) == 0:
		return "skill_unknown"
	var record: Dictionary = Heroes.SKILLS[skill]
	var ready: Dictionary = intent.get_or_add("skill_ready", {})
	if clock < float(ready.get(skill, 0.0)):
		return "skill_resting"
	if is_swimming(player):
		return "in_water"
	if player.stamina < float(record.stamina):
		return "tired"
	match skill:
		"dash":
			if direction.length_squared() < 0.01:
				return "denied"
			intent.dash = {"direction": direction.normalized(), "until": clock + float(record.seconds)}
			intent.erase("work_on")
			intent.erase("bow_draw")
			emit_world_sound("gust", position(player))
		"whirl":
			var tool: String = player.bag[int(player.equipped)].get("item", "")
			if not Items.WEAPON_DAMAGE.has(Items.base_item(tool)):
				return "whirl_weapon"
			_whirl(id, player, tool, record)
			emit_world_sound("gust", position(player))
			intent.attack = clock + float(COMMAND_INTERVALS.attack)
			intent.swing_until = clock + 0.38
			intent.erase("work_on")
		"rally":
			_rally(id, player, record)
	player.stamina = float(player.stamina) - float(record.stamina)
	ready[skill] = clock + float(record.cooldown)
	intent.skill = {"id": skill, "at": clock}
	return ""

func _whirl(id: String, player: Dictionary, tool: String, record: Dictionary) -> void:
	var origin := position(player)
	var damage := strike_damage(player, Items.melee_damage(tool)) * float(record.power)
	var reached := func(target: Vector2) -> bool:
		return origin.distance_to(target) <= float(record.radius) and _attack_path_clear(origin, target, "", false)
	var struck := false
	combat_until[id] = clock + COMBAT_DISPLAY_TIME
	for bandit_id: String in data.bandits.keys():
		var bandit: Dictionary = data.bandits.get(bandit_id, {})
		if not bandit.is_empty() and float(bandit.health) > 0.0 and reached.call(position(bandit)):
			var power: float = damage * Raids.Engines.factor(bandit.get("variant", ""), Items.base_item(tool))
			struck = _hit_bandit(player, bandit_id, power, origin, true) != "miss" or struck
	if struck:
		Pack.wear_weapon(player.bag, int(player.equipped))
		_adjust_morale(player, HIT_MORALE)

func _rally(id: String, player: Dictionary, record: Dictionary) -> void:
	var origin := position(player)
	var owner := settlement_owner(id)
	for other: String in sessions.values():
		var hero: Dictionary = data.players[other]
		if settlement_owner(other) == owner and not fallen.has(other) and origin.distance_to(position(hero)) <= float(record.radius):
			hero.health = minf(Heroes.max_health(hero), float(hero.health) + float(record.healing))
			_adjust_morale(hero, float(record.morale))
	for npc: Dictionary in data.npcs.values():
		if npc.owner == owner and not npc.has("raid_recover_at") and origin.distance_to(position(npc)) <= float(record.radius):
			npc.health = minf(float(npc.get("max_health", 100.0)), float(npc.get("health", 100.0)) + float(record.healing))
			npc.morale = minf(100.0, float(npc.get("morale", Services.DEFAULT_MORALE)) + float(record.morale))
	emit_world_sound("war-horn", origin)

## A dash keeps its direction and passes neither walls nor open water.
func _dash_direction(intent: Dictionary) -> Vector2:
	var dash: Dictionary = intent.get("dash", {})
	if dash.is_empty():
		return Vector2.ZERO
	if clock >= float(dash.until):
		intent.erase("dash")
		return Vector2.ZERO
	return dash.direction

## A blow from something heavy: it hurts and throws the hero, at first with this velocity.
func strike_player(id: String, damage: float, shove: Vector2) -> void:
	var intent: Dictionary = intents[id]
	combat_until[id] = clock + COMBAT_DISPLAY_TIME
	intent.combat_hits = int(intent.get("combat_hits", 0)) + 1
	if _apply_player_damage(id, data.players[id], damage):
		return
	for busy: String in ["dash", "work_on", "work_line", "bow_draw"]:
		intent.erase(busy)
	intent.shove = {"velocity": shove, "until": clock + TreeFalls.SHOVE_SECONDS}

func _shove_of(id: String) -> Vector2:
	var shove: Dictionary = intents[id].get("shove", {})
	if shove.is_empty():
		return Vector2.ZERO
	if clock >= float(shove.until) or fallen.has(id):
		intents[id].erase("shove")
		return Vector2.ZERO
	return shove.velocity * ((float(shove.until) - clock) / TreeFalls.SHOVE_SECONDS)

func choose_clan(owner: String, clan: String) -> String:
	if not Clans.valid(clan):
		return "denied"
	if not clan_of(owner).is_empty():
		return "clan_taken"
	data.clans[owner] = clan
	return "clan_joined"

func fighter_ids(owner: String) -> Array[String]:
	var ids: Array[String] = []
	for id: String in data.npcs:
		if data.npcs[id].owner == owner and data.npcs[id].has("fighter"):
			ids.append(id)
	return ids

func fighter_capacity(owner: String) -> int:
	return Clans.fighter_limit(int(data.raids_repelled.get(owner, 0))) + RaidRewards.rank(data, owner, "guard_slots") \
		+ RaidRewards.rank(data, owner, "recruit")

func hire_fighter(owner: String, player: Dictionary) -> String:
	var clan := clan_of(owner)
	if clan.is_empty():
		return "clan_required"
	var altar := altar_id(owner, position(player))
	if altar.is_empty():
		return "found_first"
	var entrance := entrance_of(data.buildings[altar])
	if not near_ledger(player, entrance):
		return "near_altar"
	var hired := fighter_ids(owner).size()
	if hired >= fighter_capacity(owner):
		return "fighter_limit"
	var rewards := RaidRewards.state(data, owner)
	if int(rewards.vouchers) > 0:
		rewards.vouchers = int(rewards.vouchers) - 1
	else:
		var payment := prepare_payment(owner, player, Clans.FIGHTER_COST)
		if payment.is_empty():
			return "cost"
		commit_payment(player, payment)
	var place := _clear_standing_cell(entrance, entrance)
	var id := next_id("n")
	var health: float = Clans.FIGHTERS[clan].health * RaidRewards.factor(data, owner, "guard_hp")
	data.npcs[id] = {
		"owner": owner, "name": Clans.FIGHTER_NAMES[posmod(hash([owner, hired, int(data.seed)]), Clans.FIGHTER_NAMES.size())],
		"fighter": clan, "x": place.x, "y": place.y, "health": health, "max_health": health, "role": "guard",
		"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(),
	}
	if altar == Village.hall(self):
		data.npcs[id].post = true
	return "fighter_hired"

## Older worlds kept a village per team or per lone player. They become one: the
## oldest standing village leads, the other centers stay in place as its outposts.
func _unite_settlements() -> void:
	for player: Dictionary in data.players.values():
		player.team = SHARED_TEAM
	var original: Dictionary = data.settlements
	var ids := original.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var ruined := bool(original[a].has("center_rebuild_site"))
		if ruined != original[b].has("center_rebuild_site"):
			return not ruined
		var first := float(original[a].get("founded_at", -1.0))
		var second := float(original[b].get("founded_at", -1.0))
		return first < second if first != second else a.naturalnocasecmp_to(b) < 0)
	var shared := {}
	for id: String in ids:
		var site: Dictionary = original[id]
		if shared.is_empty():
			shared = site
			shared.owner = SHARED_OWNER
			continue
		if not site.has("center_rebuild_site"):
			_add_outpost(shared, site)
		for outpost: Dictionary in site.get("outposts", []):
			_add_outpost(shared, outpost)
	data.settlements = {} if shared.is_empty() else {SHARED_OWNER: shared}
	var clan := ""
	var repelled := 0
	for id: String in ids + data.clans.keys():
		if clan.is_empty():
			clan = clan_of(id)
	for owner: String in data.raids_repelled:
		repelled = maxi(repelled, int(data.raids_repelled[owner]))
	data.clans = {} if clan.is_empty() else {SHARED_OWNER: clan}
	data.raids_repelled = {SHARED_OWNER: repelled} if repelled > 0 else {}
	for group: String in ["buildings", "npcs", "captives"]:
		for record: Dictionary in data.get(group, {}).values():
			var previous := str(record.get("owner", ""))
			if previous.is_empty() or previous == SHARED_OWNER:
				continue
			if group == "buildings" and record.type == "settlement_center" and data.players.has(previous):
				record.founder = previous
			record.owner = SHARED_OWNER
	var raid_state: Dictionary = data.get("first_raid", {})
	if not str(raid_state.get("owner", "")).is_empty():
		raid_state.owner = SHARED_OWNER

func login(peer: int, token: String, display_name: String, appearance: Dictionary = {}) -> String:
	var name := Profiles.clean_name(display_name)
	if name.is_empty():
		return ""
	var id := player_id_for_token(token)
	if not id.is_empty():
		if id in sessions.values():
			return ""
		sessions[peer] = id
		intents[id] = {}
		var player: Dictionary = data.players[id]
		# The world was closed while this hero lay without health.
		if float(player.health) <= 0.0:
			respawn(id, player)
		prologue.shelter(self, id)
		var fallback := Vector2i(int(player.spawn_x), int(player.spawn_y))
		var cell := Vector2i(position(player).round())
		var building: Dictionary = data.buildings.get(footprint.get(cell, ""), {})
		var walkway := Fortifications.is_wall_deck(building) or Fortifications.has_gallery(building)
		var on_deck: bool = player.get("fort_stand") == footprint.get(cell, "") and (walkway or Fortifications.deck_height(building) > 0.0)
		# A saved position on a gate or wall needs a reachable way down.
		var exit_wall: bool = on_deck and walkway and not Fortifications.has_exit(self, player.fort_stand)
		if not player.has("fort_climb") and (exit_wall or (not on_deck and not building.is_empty() and not can_move(position(player), true))):
			var exit_point := _clear_standing_cell(cell, fallback)
			player.x = exit_point.x
			player.y = exit_point.y
			player.erase("fort_stand")
			player.erase("fort_height")
		if int(data.layout) == World.LARGE_LAYOUT:
			var start: Vector2i = world.find_spawn(0)
			rescue.ensure_near(start)
			if not data.has("expedition_sites"):
				Sites.seed_near(self, start)
		else:
			var altar := altar_id(settlement_owner(id))
			rescue.ensure_near(fallback if altar.is_empty() else entrance_of(data.buildings[altar]))
			Sites.seed_near(self, fallback)
		return id
	id = next_id("p")
	var spawn: Vector2i
	var home: Vector2i
	var adventure: Vector2i
	if int(data.layout) == World.LARGE_LAYOUT:
		var start: Vector2i = world.find_spawn(0)
		home = start
		var altar := altar_id(SHARED_OWNER)
		if not altar.is_empty():
			home = entrance_of(data.buildings[altar])
		spawn = _free_join_cell(home, start)
		if spawn == World.NO_START:
			return ""
		var separation := (spawn - home).abs()
		if maxi(separation.x, separation.y) > JOIN_SEARCH_RADIUS:
			home = start
		adventure = start
	else:
		spawn = _legacy_join_cell()
		home = spawn
		adventure = spawn
	data.players[id] = {
		"credential": token.sha256_text(), "name": name, "x": spawn.x, "y": spawn.y, "team": SHARED_TEAM,
		"appearance": Appearance.normalized(appearance), "clothing": "",
		"spawn_x": home.x, "spawn_y": home.y, "health": 100.0, "stamina": 100.0,
		"satiety": StationWork.MAX_SATIETY,
		"bag": Pack.new_bag(), "equipped": 0, "gear": {}, "xp": 0, "skills": {}, "max_health": Heroes.BASE_HEALTH, "respawns": 0,
		"starter_stone": STARTER_STONE,
	}
	sessions[peer] = id
	intents[id] = {"fresh": true}
	rescue.ensure_near(adventure)
	Sites.seed_near(self, adventure)
	return id

func _legacy_join_cell() -> Vector2i:
	var anchor: Vector2i = world.find_spawn(0)
	var altar := altar_id(SHARED_OWNER)
	if not altar.is_empty():
		anchor = entrance_of(data.buildings[altar])
	elif not data.players.is_empty():
		var companion: Dictionary = data.players.values()[0]
		anchor = Vector2i(int(companion.spawn_x), int(companion.spawn_y))
	return _clear_standing_cell(anchor, anchor)

func _free_join_cell(arrival: Vector2i, start: Vector2i) -> Vector2i:
	var occupied := {}
	for id: String in sessions.values():
		occupied[Vector2i(position(data.players[id]).round())] = true
	for group: String in ["npcs", "bandits", "captives", "refugees", "animals"]:
		for actor: Dictionary in data[group].values():
			occupied[Vector2i(position(actor).round())] = true
	var origins: Array[Vector2i] = [arrival]
	if start != arrival:
		origins.append(start)
	for origin: Vector2i in origins:
		for radius in range(JOIN_SEARCH_RADIUS + 1):
			for y in range(-radius, radius + 1):
				for x in range(-radius, radius + 1):
					if maxi(absi(x), absi(y)) != radius:
						continue
					var cell := origin + Vector2i(x, y)
					if occupied.has(cell) or footprint.has(cell) or not world.contains_cell(cell) or not world.is_walkable(cell):
						continue
					var resource: String = world.resource_at(cell)
					if resource.is_empty() or resource_left(cell, resource) == 0:
						return cell
	return World.NO_START

func logout(peer: int) -> void:
	var id: String = sessions.get(peer, "")
	if fallen.has(id):
		respawn(id, data.players[id])
	fallen.forget(id)
	trenches.stop(id)
	river.stop(id)
	prologue.forget(id)
	intents.erase(id)
	combat_until.erase(id)
	sessions.erase(peer)

func input_for(peer: int, direction: Vector2, sprint: bool, block: bool, serial := 0, crouch := false) -> void:
	var id: String = sessions.get(peer, "")
	if id.is_empty() or GameOver.is_over(self):
		return
	intents[id].merge({
		"direction": direction.limit_length(), "sprint": sprint, "block": block, "crouch": crouch,
		"input_until": clock + 0.45, "input_serial": serial, "input_at": clock,
	}, true)

## What a guest needs to move its own hero without waiting: the input applied here, for how long, and the hero's speeds.
func _input_summary(id: String, player: Dictionary) -> Dictionary:
	var intent: Dictionary = intents[id]
	var stage := snow_stage(id)
	var walk := 0.0 if prologue.holds(self, id) or (fallen.has(id) and not fallen.can_crawl(id, clock)) else Drifts.speed(stage, drifts.depth_at(position(player), calendar_time(), footprint))
	# A hero who is being thrown does not choose the way, so the guest waits for the host.
	var share := _pace_share(player) if _shove_of(id) == Vector2.ZERO else 0.0
	var able := stage.is_empty() and float(player.stamina) > 8.0
	var swim := World.SWIM_SPEED * (RiverIce.PLUNGE_PACE if _floundering(intent) else 1.0)
	return {
		"serial": int(intent.get("input_serial", 0)), "age": clock - float(intent.get("input_at", clock)),
		"pace": {"walk": walk * share, "run": (RUN_SPEED if able else walk) * share,
			"block": (minf(walk, BLOCK_SPEED) if float(player.stamina) > 1.0 else walk) * share, "swim": swim * share, "puddle": minf(walk, World.PUDDLE_SPEED) * share,
			"crouch": (minf(walk, CROUCH_SPEED) if stage.is_empty() else walk) * share},
	}

## The hero has just fallen through the ice and is still coming up.
func _floundering(intent: Dictionary) -> bool:
	return clock < float(intent.get("plunged_until", 0.0))

func _pace_share(player: Dictionary) -> float:
	return (1.0 + Heroes.gain(player, "stride") + Gear.total(player, "speed")) * (Winter.HERO_PACE if gale else 1.0)

func advance(delta: float) -> void:
	if GameOver.is_over(self):
		_watch_writing()
		return
	var last_day := floori(calendar_time() / GAME_DAY_SECONDS)
	clock += delta
	gale = Calendar.weather(calendar_time(), weather_seed()) == "blizzard"
	wind = Wind.at(calendar_time(), weather_seed())
	var thawed := ice.select(calendar_time())
	_lay_bridges()
	for id in intents:
		var player: Dictionary = data.players[id]
		var intent: Dictionary = intents[id]
		if player.has("fort_climb"):
			if fallen.has(id):
				Fortifications.cancel_climb(self, player)
			else:
				Fortifications.advance_climb(self, player)
			continue
		var current := clock < float(intent.get("input_until", 0.0))
		var direction: Vector2 = intent.get("direction", Vector2.ZERO) if current else Vector2.ZERO
		var point := position(player)
		if player.has("below_deck") and not world.is_bridged(Vector2i(point.round())):
			player.erase("below_deck")
		var swimming := is_swimming(player)
		var wading := is_wading(player)
		var snow: Dictionary = intent.get_or_add("snow", {})
		var depth := 0.0 if swimming else drifts.depth_at(point, calendar_time(), footprint)
		Drifts.struggle(snow, depth, direction.length_squared() > 0.01, clock, delta)
		var prone := is_prone(id)
		if prone:
			intent.erase("work_on")
			intent.erase("bow_draw")
		var blocking: bool = not swimming and not prone and current and intent.get("block", false) and player.stamina > 1.0
		var crouching := is_crouching(id)
		var running: bool = not swimming and not wading and not prone and str(snow.stage).is_empty() and current and intent.get("sprint", false) and not blocking and not crouching \
			and direction.length_squared() > 0.01 and player.stamina > 8.0
		var speed := World.SWIM_SPEED if swimming else (RUN_SPEED if running else Drifts.speed(snow.stage, depth))
		if fallen.has(id):
			speed = Drifts.CRAWL_SPEED if fallen.can_crawl(id, clock) else 0.0
		elif fallen.is_rising(id) or prologue.holds(self, id):
			speed = 0.0
		if blocking:
			speed = minf(speed, BLOCK_SPEED)
		if crouching:
			speed = minf(speed, CROUCH_SPEED)
		if wading:
			speed = minf(speed, World.PUDDLE_SPEED)
		speed *= _pace_share(player)
		if swimming and _floundering(intent):
			speed *= RiverIce.PLUNGE_PACE
		if not swimming:
			speed *= Wind.pace(direction, wind)
		var dash := _dash_direction(intent) if not prone else Vector2.ZERO
		var dashing := dash != Vector2.ZERO
		if dashing:
			direction = dash
			speed = float(Heroes.SKILLS.dash.speed)
		var shove := _shove_of(id)
		var shoved := shove != Vector2.ZERO
		if shoved:
			direction = shove.normalized()
			speed = shove.length()
		var travel := direction * speed * delta
		# Keep each axis step shorter than a cell so a long update cannot skip a blocker.
		var steps := maxi(1, ceili(maxf(absf(travel.x), absf(travel.y)) / Obstacles.STEP))
		var step := travel / float(steps)
		var recovery := 12.0 * Services.recovery_factor(player)
		player.stamina = clampf(player.stamina + (-18.0 * stamina_factor(player) if running else (-5.0 if blocking else recovery)) * delta, 0.0, 100.0)
		if player.has("fort_stand"):
			for _index in steps:
				Fortifications.walk(self, player, settlement_owner(id), step)
				if not player.has("fort_stand"):
					break
			intent.running = running
			continue
		var others: Array[Vector3] = []
		if step != Vector2.ZERO:
			others = Obstacles.loose(point, _standing_sites(), rescue.overview(point), data.captives)
		# Nobody crawls into deep water.
		var swims := not dashing and not shoved and not fallen.has(id)
		for _index in steps:
			var before := point
			if _hero_passes(point, point + Vector2(step.x, 0.0), swims):
				point.x += step.x
			if _hero_passes(point, point + Vector2(0.0, step.y), swims):
				point.y += step.y
			if point != before:
				var aside := Obstacles.around(before, point, _obstacle_radius, others)
				point = aside if aside == point or _hero_passes(before, aside, swims) else before
				_pass_under(player, before, point)
		player.x = point.x
		player.y = point.y
		intent.running = running and not is_wet(player)
		if float(player.health) > 0.0:
			Sites.visit(self, player, point)

	yards.advance(delta, data.buildings, _landmark_cells)
	wildlife.advance(delta)
	storms.advance(self, delta)
	tree_falls.advance(self)
	traps.advance(delta)
	_advance_snowbound(delta)
	_advance_ice(delta)
	_advance_sunk(delta)
	fallen.advance(self, delta)
	trenches.advance(self, delta)
	river.advance(self, delta)
	prologue.advance(clock)
	if thawed:
		raid.leave_stranded(self, raid.living_ids(self, data.first_raid.id))
	raid.advance(delta)
	ballistas.advance(self)
	rescue.advance(delta)
	map_events.advance()
	newcomers.advance(delta)
	worker_system.advance(delta)
	_retry_siege_loot()
	services_elapsed += delta
	if services_elapsed >= 0.5:
		Services.advance(self, services_elapsed)
		Winter.advance(self, services_elapsed)
		_advance_player_needs(services_elapsed)
		services_elapsed = 0.0
	var days := floori(calendar_time() / GAME_DAY_SECONDS) - last_day
	if days > 0:
		for building in data.buildings.values():
			var design: Resource = BUILDINGS.get(building.type)
			if design != null and design.blocking and float(building.progress) >= 100.0:
				var health := float(building.hp)
				building.hp = minf(health, maxf(design.hit_points * 0.5, health - 2.0 * days))
	_watch_writing()
	if clock - last_save >= SAVE_PERIOD:
		last_save = clock
		save_soon()

func _advance_player_needs(delta: float) -> void:
	var freezing := Calendar.is_night(calendar_time()) or Winter.is_harsh(self)
	for id: String in intents:
		if fallen.has(id):
			continue
		var player: Dictionary = data.players[id]
		player.satiety = maxf(0.0, float(player.satiety) - SATIETY_DECAY * Clans.bonus(clan_of(settlement_owner(id)), "hunger") * delta)
		var needs := _player_needs(player, freezing)
		var depleted := int(needs.has("hunger_damage")) + int(needs.has("hygiene_damage")) + int(needs.has("cold_damage"))
		var damage := DEPLETED_NEED_DAMAGE * depleted * delta
		if damage > 0.0:
			_apply_player_damage(id, player, damage)

func _player_needs(player: Dictionary, freezing: bool, include_warnings := false) -> Dictionary:
	var satiety := float(player.get("satiety", StationWork.MAX_SATIETY))
	var hygiene := float(player.get("hygiene", Services.DEFAULT_HYGIENE))
	var warmth := float(player.get("warmth", Services.DEFAULT_WARMTH))
	var warmth_limit := LOW_WARMTH if include_warnings else Services.COLD_DAMAGE_WARMTH
	var cold := warmth <= warmth_limit and freezing and not Services.has_nearby_heat(self, position(player))
	var needs := {}
	if satiety <= 0.0:
		needs.hunger_damage = true
	# A player may enter water between service ticks. Bathing raises hygiene before damage is applied.
	if hygiene <= 0.0 and (not include_warnings or not is_wet(player)):
		needs.hygiene_damage = true
	if cold and warmth <= Services.COLD_DAMAGE_WARMTH:
		needs.cold_damage = true
	if include_warnings:
		if satiety <= LOW_SATIETY:
			needs.hunger = true
		if hygiene <= LOW_HYGIENE:
			needs.hygiene = true
		if cold:
			needs.cold = true
		if float(player.get("morale", Services.DEFAULT_MORALE)) < LOW_MORALE:
			needs.low_morale = true
	return needs

## Share of the usual stamina that running, blows and gathering take from a hero.
func stamina_factor(actor: Dictionary) -> float:
	return 1.0 - Heroes.gain(actor, "breath") - Gear.total(actor, "breath")

func active_block(id: String) -> bool:
	var intent: Dictionary = intents.get(id, {})
	var player: Dictionary = data.players[id]
	return intent.get("block", false) and clock < float(intent.get("input_until", 0.0)) \
		and not player.has("fort_climb") and not is_prone(id) and player.stamina > 8.0 and not is_swimming(player)

## Sneaking takes firm ground under the feet, so neither snow nor water allows it.
func is_crouching(id: String) -> bool:
	var intent: Dictionary = intents.get(id, {})
	return intent.get("crouch", false) and clock < float(intent.get("input_until", 0.0)) \
		and not data.players[id].has("fort_climb") and snow_stage(id).is_empty() \
		and _dash_direction(intent) == Vector2.ZERO and not is_wet(data.players[id])

## Whether somebody who sees a walking hero this far away notices this one.
func notices(id: String, distance: float, sight: float) -> bool:
	return distance <= sight * (CROUCH_NOTICE if is_crouching(id) else 1.0)

func is_prone(id: String) -> bool:
	return snow_stage(id) in Drifts.PRONE

## Falling, getting up and keeping above the water take all of a person's attention.
func is_pinned(id: String) -> bool:
	return sunk.has(id) or snow_stage(id) in [Drifts.FALL, Drifts.RISE, Drifts.SLEEP, Drifts.WAKE]

func snow_stage(id: String) -> String:
	var lying := fallen.stage(id, clock)
	if lying.is_empty():
		lying = prologue.stage(self, id)
	if not lying.is_empty():
		return lying
	return intents.get(id, {}).get("snow", snowbound.get(id, {})).get("stage", "")

## Speed of a resident or an enemy who would walk this fast on clear ground in calm air.
func snow_speed(id: String, speed: float) -> float:
	if gale:
		speed *= Winter.WALKER_PACE
	speed *= traps.pace(id)
	var walker: Dictionary = data.bandits.get(id, data.npcs.get(id, {}))
	if not walker.is_empty() and wades(position(walker)):
		speed = minf(speed, RiverWorks.FORD_PACE)
	var state: Dictionary = snowbound.get(id, {})
	return speed if state.is_empty() else minf(speed, Drifts.speed(state.stage, state.depth))

func _advance_snowbound(delta: float) -> void:
	var snowy := drifts.lie(calendar_time())
	if not snowy and snowbound.is_empty():
		return
	for id: String in snowbound.keys():
		if not data.npcs.has(id) and not data.bandits.has(id):
			snowbound.erase(id)
	for group: String in ["npcs", "bandits"]:
		for id: String in data[group]:
			var actor: Dictionary = data[group][id]
			# A raid leader in the middle of a special move does not sink.
			if actor.has("cast") or actor.has("leap") or rescue.Elshibek.rests(actor) or Raids.Engines.is_engine(actor.get("variant", "")):
				continue
			var depth := drifts.depth_at(position(actor), calendar_time(), footprint) if snowy else 0.0
			if depth <= 0.0 and not snowbound.has(id):
				continue
			var state: Dictionary = snowbound.get_or_add(id, {})
			Drifts.trudge(state, depth, position(actor), group == "bandits" and actor.get("state") == "attack", clock, delta)
			if depth <= 0.0 and str(state.stage).is_empty():
				snowbound.erase(id)

## Swimming, unless ice covers the water here.
func afloat(point: Vector2) -> bool:
	return ice.is_open_water(Vector2i(point.round()))

## On foot through a puddle.
func wades(point: Vector2) -> bool:
	return ice.is_open_puddle(Vector2i(point.round()))

func in_water(point: Vector2) -> bool:
	return ice.is_wet(Vector2i(point.round()))

## The same for a hero, who may be under a bridge.
func is_swimming(player: Dictionary) -> bool:
	return ice.is_open_water_at(Vector2i(position(player).round()), player.get("below_deck", false))

func is_wading(player: Dictionary) -> bool:
	return ice.is_open_puddle_at(Vector2i(position(player).round()), player.get("below_deck", false))

func is_wet(player: Dictionary) -> bool:
	return not ice.firm if player.get("below_deck", false) else in_water(position(player))

## Out of the water nobody gets onto a deck. The hero goes on below it, and climbs onto the bridge from the bank.
func _pass_under(player: Dictionary, from: Vector2, to: Vector2) -> void:
	if world.is_below_deck(Vector2i(from.round()), Vector2i(to.round()), player.get("below_deck", false)):
		player.below_deck = true
	else:
		player.erase("below_deck")

## Everyone who is in or on the water now, before a bridge comes down over it.
func people_in_river() -> Dictionary:
	var low := {"players": [], "bandits": []}
	if sessions.is_empty():
		# The world is being opened, and its people already stand where they belong.
		return low
	for id: String in sessions.values():
		var player: Dictionary = data.players[id]
		var cell := Vector2i(position(player).round())
		if world.is_water(cell) and (player.get("below_deck", false) or not world.is_bridged(cell)):
			low.players.append(player)
	for bandit: Dictionary in data.bandits.values():
		var cell := Vector2i(position(bandit).round())
		if world.is_water(cell) and not world.is_bridged(cell) and not bandit.has("leap"):
			low.bandits.append(bandit)
	return low

## A new deck lifts nobody up. Heroes stay below it, and raiders are pushed aside.
func keep_below(low: Dictionary) -> void:
	for player: Dictionary in low.players:
		if world.is_bridged(Vector2i(position(player).round())):
			player.below_deck = true
	for bandit: Dictionary in low.bandits:
		var cell := Vector2i(position(bandit).round())
		if not world.is_bridged(cell):
			continue
		var aside := cell
		for x in range(-3, 4):
			for y in range(-3, 4):
				var next := cell + Vector2i(x, y)
				if (ice.is_wet(next) or can_cross(Vector2(next))) and not world.is_bridged(next) and not navigation_blockers().has(next) \
						and (aside == cell or next.distance_squared_to(cell) < aside.distance_squared_to(cell)):
					aside = next
		bandit.x = float(aside.x)
		bandit.y = float(aside.y)

func _advance_ice(delta: float) -> void:
	if not ice.firm:
		return
	var people: Array[Vector3] = []
	for id: String in intents:
		var place := position(data.players[id])
		people.append(Vector3(place.x, place.y, 1.0))
	for bandit: Dictionary in data.bandits.values():
		if float(bandit.health) > 0.0:
			people.append(Vector3(float(bandit.x), float(bandit.y),
				RiverIce.LEADER_WEIGHT if Raids.Bosses.is_boss(bandit.get("variant", "")) else 1.0))
	var events := ice.advance(people, clock, delta)
	if events.has("creak"):
		emit_world_sound("ice-crack", events.creak)
	if not events.has("broken"):
		return
	break_ice(events.broken)

## Whoever stands on these cells falls into the water.
func break_ice(broken: Array[Vector2i]) -> void:
	if broken.is_empty():
		return
	emit_world_sound("ice-break", Vector2(broken[0]))
	for id: String in intents.keys():
		if Vector2i(position(data.players[id]).round()) in broken:
			_plunge(id)

## The ice gave way under a hero.
func _plunge(id: String) -> void:
	var player: Dictionary = data.players[id]
	var intent: Dictionary = intents[id]
	for busy: String in ["dash", "work_on", "bow_draw"]:
		intent.erase(busy)
	intent.plunged_until = clock + RiverIce.PLUNGE_SECONDS
	player.stamina = maxf(0.0, float(player.stamina) - RiverIce.PLUNGE_STAMINA)
	player.warmth = maxf(0.0, float(player.get("warmth", Services.DEFAULT_WARMTH)) - RiverIce.PLUNGE_WARMTH)
	_apply_player_damage(id, player, RiverIce.PLUNGE_DAMAGE)

## Raiders do not swim well. In the water they cannot fight, lose health and look for the nearest edge.
## A puddle does them no harm, they only have to climb out of it.
func _advance_sunk(delta: float) -> void:
	for id: String in sunk.keys():
		if not data.bandits.has(id):
			sunk.erase(id)
	for id: String in data.bandits.keys():
		var bandit: Dictionary = data.bandits[id]
		if bandit.has("leap") or float(bandit.health) <= 0.0:
			continue
		if not in_water(position(bandit)):
			if sunk.erase(id):
				bandit.state = "waiting"
				if not ice.firm:
					raid.leave_stranded(self, [id])
			continue
		var deep := afloat(position(bandit))
		var damage := RiverIce.DROWNING * delta
		if not sunk.has(id):
			sunk[id] = {"since": clock, "path": raid.crossing(self, id)}
			damage = RiverIce.PLUNGE_DAMAGE
			bandit.erase("cast")
			bandit.state = "sunk"
			bandit.swing_until = 0.0
			raid.forget_actor_route(id)
		_paddle(bandit, sunk[id], delta)
		if not deep:
			continue
		var system: RefCounted = rescue if bandit.has("camp_id") else raid
		system.hit(id, damage, position(bandit), true)

func _paddle(bandit: Dictionary, state: Dictionary, delta: float) -> void:
	if clock - float(state.since) < RiverIce.FLOUNDER_SECONDS:
		return
	var path: Array = state.get("path", [])
	if path.is_empty() or not (ice.is_wet(path[0]) or can_cross(Vector2(path[0]))):
		if clock < float(state.get("search_at", 0.0)):
			return
		state.search_at = clock + 1.0
		var dry := func(cell: Vector2i) -> bool:
			return not navigation_blockers().has(cell) and can_cross(Vector2(cell))
		var shore := func(cell: Vector2i) -> bool: return dry.call(cell) and not world.is_bridged(cell)
		var here := Vector2i(position(bandit).round())
		path = ice.way_out(here, func(cell: Vector2i) -> bool: return shore.call(cell) and not is_obstacle(cell))
		if path.is_empty():
			path = ice.way_out(here, shore)
		if path.is_empty():
			# Walls close the banks all around, so the deck is the only way out.
			path = ice.way_out(here, dry)
		state.path = path
		if path.is_empty():
			return
	var before := position(bandit)
	var place := before.move_toward(Vector2(path[0]), RiverIce.PADDLE_SPEED * delta)
	Raids.face(bandit, place - before)
	bandit.x = place.x
	bandit.y = place.y
	if place.is_equal_approx(Vector2(path[0])):
		path.pop_front()

func command(peer: int, action: String, args: Array) -> String:
	if not sessions.has(peer):
		return "denied"
	if GameOver.is_over(self):
		return "game_over"
	var id: String = sessions[peer]
	var player: Dictionary = data.players[id]
	var owner := settlement_owner(id)
	var intent: Dictionary = intents[id]
	if fallen.has(id) and action != "give_up":
		return "" if action in ["bow_cancel", "work_stop"] else "fallen"
	if prologue.holds(self, id) and action != "wake_up":
		return ""
	if player.has("fort_climb"):
		return "" if action in ["bow_cancel", "work_stop"] else "fort_ladder_busy"
	if action in HAND_ACTIONS and is_prone(id):
		return "" if fallen.is_rising(id) else "in_snow"
	if action in HAND_ACTIONS:
		fallen.let_go(id)
		if action != "dig":
			trenches.stop(id)
		if action != "river":
			river.stop(id)
	if action in ["bow_draw", "bow_cancel", "bow_release"]:
		return _bow_action(id, player, intent, action, args)
	if action == "attack" and equipped_item(player) == "bow":
		return "bow_not_ready"
	if not COMMAND_INTERVALS.has(action):
		return "denied"
	if clock < float(intent.get(action, -1.0)):
		return ""
	intent[action] = clock + COMMAND_INTERVALS[action]
	match action:
		"choose_raid_reward":
			if args.size() == 2 and args[0] is String and args[1] is String and args[0].length() <= 96 and args[1].length() <= 32:
				return RaidRewards.vote(self, owner, id, args[0], args[1])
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
		"fence_line":
			if args.size() == 3 and args[0] is String and args[1] is Array and args[2] is bool:
				var ends: Array = args[1]
				if ends.size() == 2 and ends[0] is Vector2i and ends[1] is Vector2i:
					return build_fence_line(id, player, args[0], ends[0], ends[1], args[2])
		"demolish":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return demolish(id, player, args[0])
		"work":
			if args.size() == 1 and args[0] is String:
				return work_at(id, player, args[0])
		"upgrade_fence":
			if args.size() == 1 and args[0] is String:
				return upgrade_fence(owner, player, args[0])
		"convert_gate":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return convert_gate(owner, player, args[0])
		"set_gate":
			if args.size() == 2 and args[0] is String and args[0].length() <= 24 and args[1] is bool:
				return set_gate(owner, player, args[0], args[1])
		"choose_clan":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return choose_clan(owner, args[0])
		"hire_fighter":
			if args.is_empty():
				return hire_fighter(owner, player)
		"learn_skill":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return learn_skill(player, args[0])
		"forget_skills":
			if args.is_empty():
				return forget_skills(id, player)
		"use_skill":
			if args.size() == 2 and args[0] is String and args[0].length() <= 24 and args[1] is Vector2 and args[1].is_finite():
				return use_skill(id, player, intent, args[0], args[1])
		"lift":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return "in_snow" if is_prone(id) else fallen.lift(self, id, args[0])
		"give_up":
			if args.is_empty() and fallen.has(id):
				respawn(id, player)
				return ""
		"begin_prologue":
			if args.is_empty():
				return "" if prologue.begin(self, id) else "denied"
		"wake_up":
			if args.is_empty():
				prologue.wake(self, id)
				return ""
		"work_stop":
			if args.is_empty():
				intent.erase("work_on")
				return "work_stopped"
		"resident_task", "resident_cancel", "resident_gear", "resident_post":
			return resident_command(owner, player, action, args)
		"resident_item_move":
			if (args.size() == 5 and args[0] is String and args[0].length() <= 24 and args[1] is bool
				and args[2] is int and args[3] is String and args[3].length() <= 24 and args[4] is int):
				return resident_item_move(owner, player, args[0], args[1], args[2], args[3], args[4])
		"job":
			if args.size() == 2 and args[0] is String and args[1] is String:
				return worker_system.assign_job(owner, args[0], args[1])
		"use_building":
			if args.size() == 2 and args[0] is String and args[1] is String:
				return use_building(id, player, args[0], args[1])
		"rescue":
			if args.size() == 1 and args[0] is String and args[0].length() <= 80:
				var released: String = rescue.release(owner, player, args[0])
				if released == "rescued":
					grant_xp(id, Heroes.XP.rescue)
				return released
		"open_chest":
			if args.size() == 1 and args[0] is String and args[0].length() <= 80:
				var opened: String = rescue.open_chest(player, args[0])
				if opened in ["chest_opened", "boon_found", "furs_taken"]:
					grant_xp(id, Heroes.XP.chest if opened == "chest_opened" else Heroes.XP.place)
				return opened
		"light_brazier":
			if args.size() == 2 and args[0] is String and args[0].length() <= 80 and args[1] is int:
				return rescue.spirits.kindle(self, id, args[0], args[1])
		"tend":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return map_events.tend(player, args[0])
		"welcome":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return newcomers.welcome(owner, player, args[0])
		"talk":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return rescue.Elshibek.talk(self, player, args[0])
		"transfer":
			if args.size() == 2 and args[0] is String and args[1] is bool:
				return warehouse_transfer(owner, player, args[0], args[1])
			if args.size() == 3 and args[0] is String and args[1] is bool and args[2] is String:
				return warehouse_transfer(owner, player, args[0], args[1], args[2])
		"stock_move":
			if args.size() == 3 and args[0] is String and args[0].length() <= 24 and args[1] is Array and args[2] is int:
				return stock_move(id, player, args[0], args[1], args[2])
		"home_store":
			if args.size() == 2 and args[0] is String and args[0].length() <= 24 and args[1] is String and args[1] in ["all", "top_up"]:
				return Homes.store_backpack(self, id, args[0], args[1] == "top_up")
		"attack":
			if args.size() == 1 and args[0] is Vector2 and args[0].is_finite():
				return attack(id, player, args[0].limit_length())
			if args.size() == 2 and args[0] is Vector2 and args[0].is_finite() and args[1] is String and args[1].length() <= 48:
				return attack(id, player, args[0].limit_length(), args[1])
		"order":
			if args.size() == 2 and args[0] is String and args[1] is Vector2i and safe_cell(args[1]):
				return worker_system.order(owner, args[0], args[1])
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
					return craft_item(owner, player, args[0])
				if args[1] is String and args[1].length() <= 24:
					return craft_item(owner, player, args[0], args[1])
		"upgrade_weapon":
			if args.size() == 2 and Pack.valid_slot(args[0]) and args[1] is String and args[1].length() <= 24:
				return upgrade_weapon(player, args[0], args[1])
		"equip":
			if args.size() == 1 and Pack.valid_slot(args[0]) and int(args[0]) < Pack.HOTBAR_COUNT:
				intent.erase("bow_draw")
				player.equipped = args[0]
				return ""
		"wear":
			if args.size() == 1 and Pack.valid_slot(args[0]):
				return wear_clothing(player, args[0])
			if args.size() == 2 and Pack.valid_slot(args[0]) and args[1] is String and args[1] in Gear.SLOTS:
				return wear_gear(player, args[0], args[1])
		"unwear":
			if args.is_empty():
				return remove_clothing(player)
			if args.size() == 1 and args[0] is String and args[0] in Gear.SLOTS:
				return remove_gear(player, args[0])
		"pickup":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return pickup_item(player, args[0], 2147483647, id)
		"river":
			if args.size() == 1 and args[0] is String and args[0].length() <= 24:
				return river.use(self, id, args[0])
		"dig":
			if args.size() == 1 and args[0] is Vector2i and safe_cell(args[0]):
				return dig(id, player, args[0])
		"dig_line":
			if args.size() == 2 and args[0] is Array and args[1] is bool:
				var ends: Array = args[0]
				if ends.size() == 2 and ends[0] is Vector2i and ends[1] is Vector2i and safe_cell(ends[0]) and safe_cell(ends[1]):
					return trenches.mark_line(self, id, ends[0], ends[1], args[1]) if Resources.tool_matches("shovel", equipped_item(player)) else "tool_required"
		"dig_cancel":
			if args.size() == 1 and args[0] is Vector2i and safe_cell(args[0]):
				return trenches.unmark(self, args[0])
		"plant":
			if args.size() in [1, 2] and args[0] is String:
				if args.size() == 1:
					return StationWork.plant(self, owner, player, args[0])
				if args[1] is String and args[1].length() <= 24:
					return StationWork.plant(self, owner, player, args[0], args[1])
		"harvest_crop":
			if args.is_empty() or (args.size() == 1 and args[0] is String and args[0].length() <= 24):
				var harvested := StationWork.harvest_crop(self, owner, player, "" if args.is_empty() else args[0])
				if harvested.begins_with("harvested_crop:"):
					grant_xp(id, Heroes.XP.crop)
				return harvested
		"use_item":
			if args.size() == 1 and args[0] is String:
				return StationWork.use_item(player, args[0])
	return "denied"

func resident_command(owner: String, player: Dictionary, action: String, args: Array) -> String:
	var center := altar_id(owner, position(player))
	if center.is_empty() or not near_ledger(player, entrance_of(data.buildings[center])):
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
		"resident_post":
			if args.size() == 2 and args[1] is bool:
				return Village.move(self, owner, args[0], args[1])
	return "denied"

func resident_item_move(owner: String, player: Dictionary, resident_id: String, give: bool,
		source_slot: int, expected: String, qty: int) -> String:
	var npc: Dictionary = data.npcs.get(resident_id, {})
	if not accessible_resident(owner, npc):
		return "denied"
	if not resident_in_reach(player, npc):
		return "near_resident"
	if qty <= 0 or qty > Pack.STACK_LIMIT:
		return "invalid_amount"
	if source_slot in [-1, -2] and not give:
		if qty != 1:
			return "invalid_amount"
		return take_resident_equipment(player.bag, npc, "tool" if source_slot == -1 else "clothing", expected)
	if not Pack.valid_slot(source_slot):
		return "invalid_slot"
	if not npc.has("bag"):
		npc.bag = Pack.new_bag()
	if not Pack.valid(npc.bag):
		return "denied"
	worker_system.jobs.reconcile_bag_cargo(npc)
	var source: Array = player.bag if give else npc.bag
	var destination: Array = npc.bag if give else player.bag
	var slot: Dictionary = source[source_slot]
	if slot.is_empty() or slot.item != expected:
		return "invalid_slot"
	var limit := mini(qty, worker_system.jobs.carrying_capacity(npc, expected)) if give else qty
	var moved := Pack.add_stack(destination, slot, limit)
	if moved <= 0:
		return "bag_full"
	Pack.take_from_slot(source, source_slot, moved)
	if not give:
		worker_system.jobs.reconcile_bag_cargo(npc)
	return ("stored:%d" if give else "withdrawn:%d") % moved

func take_resident_equipment(bag: Array, npc: Dictionary, field: String, expected: String) -> String:
	var item: String = npc.get(field, "")
	var valid_items := Items.TOOLS + Items.WEAPON_VARIANTS if field == "tool" else Pack.GARMENTS
	if item != expected or item not in valid_items:
		return "invalid_slot"
	var uses := resident_tool_durability(npc) if field == "tool" else 0
	if Items.weapon_max_uses(item) > 0 and uses <= 0:
		return "invalid_slot"
	if Pack.add_with_durability(bag, item, uses) != 1:
		return "bag_full"
	npc[field] = ""
	if field == "tool":
		npc.erase("tool_durability")
		var legacy_wear: Dictionary = npc.get("tool_wear", {})
		legacy_wear.erase(item)
	return "withdrawn:1"

func accessible_resident(owner: String, npc: Dictionary) -> bool:
	return npc.get("owner") == owner and not npc.has("fighter") and npc.get("arrived", true) and float(npc.get("health", 100.0)) > 0.0

func resident_in_reach(player: Dictionary, npc: Dictionary) -> bool:
	var origin := position(player)
	var target := position(npc)
	if origin.distance_squared_to(target) > REACH * REACH:
		return false
	for fraction: float in [0.25, 0.5, 0.75, 1.0]:
		if not can_move(origin.lerp(target, fraction)):
			return false
	return true

func resident_tool_durability(npc: Dictionary) -> int:
	return maxi(0, Workers.ResidentJobs.weapon_remaining(npc))

func gather(id: String, player: Dictionary, cell: Vector2i) -> String:
	var kind: String = world.resource_at(cell)
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.is_empty() or rule.tool == "pickaxe":
		return "no_resource" if can_reach_resource(player, cell) else "too_far"
	var result := harvest_at(player, cell, kind, equipped_item(player), true)
	if result.begins_with("chopped:") or result.begins_with("tree_felled:"):
		Pack.wear_weapon(player.bag, int(player.get("equipped", 0)))
		intents[id].gather = clock + 0.50
		intents[id].swing_until = clock + 0.38
		if result.begins_with("tree_felled:"):
			grant_xp(id, Heroes.XP.tree)
	elif not rule.tool.is_empty() and result.begins_with("harvested:"):
		Pack.wear_weapon(player.bag, int(player.equipped))
	return result

func mine_stone(id: String, player: Dictionary, cell: Vector2i) -> String:
	if not can_reach_resource(player, cell):
		return "too_far"
	var kind: String = world.resource_at(cell)
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.get("tool") != "pickaxe":
		return "no_resource"
	var tool := equipped_item(player)
	if not Resources.tool_matches("pickaxe", tool):
		return "pickaxe_required"
	var result := harvest_at(player, cell, kind, tool, true)
	if result.begins_with("rock_hit:") or result.begins_with("rock_broken:"):
		Pack.wear_weapon(player.bag, int(player.equipped))
		intents[id].swing_until = clock + 0.38
		if result.begins_with("rock_broken:"):
			grant_xp(id, Heroes.XP.rock)
	return result

func harvest_at(actor: Dictionary, cell: Vector2i, kind: String, tool: String, drop_on_ground := false, maximum := -1) -> String:
	if not can_reach_resource(actor, cell):
		return "too_far"
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.is_empty() or world.resource_at(cell) != kind:
		return "no_resource"
	var required: String = rule.tool
	if not Resources.tool_matches(required, tool):
		return {"axe": "axe_required", "pickaxe": "pickaxe_required"}.get(required, "tool_required")
	if rule.has("break_hits"):
		return strike_deposit(actor, cell, kind, rule, drop_on_ground, maximum)
	return harvest_resource(actor, cell, kind, rule.item, maximum)

func can_reach_resource(player: Dictionary, cell: Vector2i) -> bool:
	var origin := position(player)
	var target := Vector2(cell)
	if origin.distance_to(target) > REACH:
		return false
	for fraction in [0.25, 0.5, 0.75]:
		var step := origin.lerp(target, fraction)
		if Vector2i(step.round()) != cell and not can_cross(step):
			return false
	return true

func harvest_resource(player: Dictionary, cell: Vector2i, kind: String, item: String, maximum := -1) -> String:
	var yield_count := mini(world.resource_amount(cell, kind), Pack.capacity(player.bag, item))
	if maximum >= 0:
		yield_count = mini(yield_count, maximum)
	if yield_count <= 0:
		return "bag_full"
	var amount := take_resource(cell, kind, yield_count)
	if amount <= 0:
		return "depleted"
	Pack.add(player.bag, item, amount)
	return "stone:%d" % amount if kind == "stone" else "harvested:%s:%d" % [item, amount]

func strike_deposit(actor: Dictionary, cell: Vector2i, kind: String, rule: Dictionary, drop_on_ground: bool, maximum := -1) -> String:
	var left := resource_left(cell, kind)
	if left == 0:
		return "depleted"
	var stamina_cost := HARVEST_STRIKE_STAMINA * stamina_factor(actor) if actor.has("stamina") else 0.0
	if float(actor.get("stamina", 0.0)) < stamina_cost:
		return "tired"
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
	var result: String
	var cue: String
	if remaining > 0:
		for field: String in ["burning", "burns"]:
			if entry.has(field):
				updated[field] = entry[field]
		result = ("chopped:%d" if tree else "rock_hit:%d") % remaining
		cue = "wood-chop" if tree else "stone-hit"
	else:
		var item: String = rule.item
		var quantity := mini(left, world.resource_amount(cell, kind))
		if tree:
			quantity = ceili(quantity * Clans.bonus(clan_of_actor(actor), "logs"))
		var yield_owner := str(actor.get("owner", ""))
		if yield_owner.is_empty() and not data.get("raid_rewards", {}).is_empty():
			yield_owner = settlement_owner(hero_id(actor))
		var gain := RaidRewards.rank(data, yield_owner, "wood_yield" if tree else "stone_yield") if tree or item == "stone" else 0
		var extra := quantity * (Heroes.gain(actor, "bounty") + gain / 100.0)
		if extra > 0.0:
			# The part of a piece decides how likely one more piece is, so every rank pays off.
			quantity += floori(extra) + int(_combat_rng.randf() < fposmod(extra, 1.0))
		if drop_on_ground:
			if not drop_deposit_yield(cell, item, quantity):
				return "ground_full"
		else:
			var carried := quantity if maximum < 0 else mini(quantity, maximum)
			if Pack.capacity(actor.bag, item) < carried:
				return "full"
			if quantity > carried and not drop_deposit_yield(cell, item, quantity - carried):
				return "ground_full"
			Pack.add(actor.bag, item, carried)
		updated.left = 0
		updated.regrow_at = clock + GAME_DAY_SECONDS * world.resource_respawn_days(cell, kind, cycle)
		if tree:
			var way := (Vector2(cell) - position(actor)).angle()
			var blows := Wind.steady(calendar_time(), weather_seed())
			var spread := 0.2
			if Wind.leans(blows):
				way = blows.angle()
				# The arrow on the screen promises this direction.
				spread = 0.1
			if actor.has("stamina"):
				# A hero fells the tree with the wind, or away from himself in calm air, whatever stands there.
				tree_falls.fell(self, cell, updated, way + _combat_rng.randf_range(-spread, spread))
			else:
				tree_falls.fell(self, cell, updated, tree_falls.careful_angle(self, cell, way))
		result = "tree_felled:%d" % quantity if tree else "rock_broken:%s:%d" % [item, quantity]
		cue = "tree-fall" if tree else "stone-break"
	if stamina_cost > 0.0:
		actor.stamina = float(actor.stamina) - stamina_cost
	data.deposits[key] = updated
	emit_world_sound(cue, Vector2(cell))
	return result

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

func mark_slain(id: String, point: Vector2) -> void:
	for old: String in slain.keys():
		if clock - float(slain[old].at) >= SLAIN_LIFETIME:
			slain.erase(old)
	slain[id] = {"position": point, "at": clock}

func nearby_slain(point: Vector2) -> Array[String]:
	var ids: Array[String] = []
	for id: String in slain:
		if clock - float(slain[id].at) < SLAIN_LIFETIME and point.distance_squared_to(slain[id].position) <= SNAPSHOT_RANGE * SNAPSHOT_RANGE:
			ids.append(id)
	return ids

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
	return Items.base_item(player.bag[int(player.get("equipped", 0))].get("item", ""))

func wear_clothing(player: Dictionary, slot: int) -> String:
	var garment: String = player.bag[slot].get("item", "")
	if Gear.ITEMS.has(garment):
		return wear_gear(player, slot, Gear.slot_for(garment, player.gear))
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

func wear_gear(player: Dictionary, index: int, slot: String) -> String:
	var item: String = player.bag[index].get("item", "")
	if not Gear.fits(item, slot):
		return "wrong_gear_slot" if Gear.ITEMS.has(item) else "invalid_slot"
	# Two copies of one ring do not add up.
	if item in player.gear.values():
		return "already_worn"
	var bag: Array = player.bag.duplicate(true)
	Pack.take_from_slot(bag, index, 1)
	var previous := str(player.gear.get(slot, ""))
	if not previous.is_empty() and Pack.add(bag, previous, 1) != 1:
		return "bag_full"
	player.bag = bag
	var worn: Dictionary = player.gear.duplicate()
	worn[slot] = item
	_change_gear(player, worn)
	return "gear_on"

func remove_gear(player: Dictionary, slot: String) -> String:
	var item := str(player.gear.get(slot, ""))
	if item.is_empty():
		return "nothing_worn"
	if Pack.add(player.bag, item, 1) != 1:
		return "bag_full"
	var worn: Dictionary = player.gear.duplicate()
	worn.erase(slot)
	_change_gear(player, worn)
	return "gear_off"

## New armour raises the limit of health, not the health itself, so changing clothes does not heal.
func _change_gear(player: Dictionary, worn: Dictionary) -> void:
	player.gear = worn
	player.max_health = Heroes.max_health(player)
	player.health = minf(float(player.health), player.max_health)

func craft_item(owner: String, player: Dictionary, item: String, station_id := "") -> String:
	if not Pack.RECIPES.has(item):
		return "denied"
	var stations := Pack.recipe_stations(item)
	if not stations.is_empty():
		var station := reachable_station(owner, player, station_id)
		if str(station.get("type", "")) not in stations:
			return "station_required"
	var ingredients := Pack.ingredients_for(item, available_materials(owner, player))
	if ingredients.is_empty():
		return "cost"
	var payment := prepare_payment(owner, player, ingredients)
	var output := Pack.output_amount(item)
	if payment.is_empty():
		return "cost"
	if Pack.capacity(payment.bag, item) < output:
		return "bag_full"
	Pack.add(payment.bag, item, output)
	commit_payment(player, payment)
	return "crafted:" + item

func weapon_upgrade_cost(player: Dictionary, item: String) -> int:
	return ceili(Items.weapon_upgrade_cost(item) * Clans.bonus(clan_of_actor(player), "upgrade_stone"))

## Damage of a weapon in the hands of a player or guard, with the skill of their clan and their own.
func strike_damage(actor: Dictionary, base: float) -> float:
	return base * Clans.bonus(clan_of_actor(actor), "damage") * (1.0 + Heroes.gain(actor, "might") + Gear.total(actor, "damage"))

func upgrade_weapon(player: Dictionary, slot_index: int, expected: String) -> String:
	var slot: Dictionary = player.bag[slot_index]
	var item: String = slot.get("item", "")
	var cost := weapon_upgrade_cost(player, item)
	if item != expected or cost == 0:
		return "invalid_slot"
	var bag: Array = player.bag.duplicate(true)
	if not Pack.charge_materials(bag, {"stone": cost}):
		return "cost"
	var level := Items.weapon_level(item) + 1
	var upgrade := "%s_%d" % [Items.base_item(item), level]
	var upgraded := {"item": upgrade, "qty": 1}
	var durability := Pack.remaining_durability(slot)
	if durability < Items.weapon_max_uses(upgrade):
		upgraded.durabilities = [durability]
	Pack.take_from_slot(bag, slot_index, 1)
	var added := Pack.add_stack(bag, upgraded, 1, slot_index if bag[slot_index].is_empty() else -1)
	if added != 1:
		return "bag_full"
	player.bag.assign(bag)
	return "weapon_upgraded:%d" % level

func drop_item(player: Dictionary, from: int, qty: int) -> String:
	var slot: Dictionary = player.bag[from]
	if slot.is_empty():
		return "invalid_slot"
	if qty <= 0 or qty > int(slot.qty):
		return "invalid_amount"
	if data.drops.size() >= MAX_GROUND_PILES:
		return "ground_full"
	var point := position(player)
	var pile := Pack.stack_portion(slot, qty)
	pile.x = point.x
	pile.y = point.y
	data.drops[next_id("d")] = pile
	Pack.take_from_slot(player.bag, from, qty)
	return "dropped:%d" % qty

func pickup_item(player: Dictionary, drop_id: String, maximum := 2147483647, id := "") -> String:
	if drop_id == Prologue.DROP_ID:
		return _pickup_shorts(player)
	if drop_id.begins_with("starter_"):
		var item := drop_id.trim_prefix("starter_")
		return pickup_starter(player, item)
	if data.death_packs.has(drop_id):
		return _pickup_death_pack(id, player, drop_id, maximum)
	var drop: Dictionary = data.drops.get(drop_id, {})
	if drop.is_empty():
		return "drop_missing"
	if position(player).distance_to(position(drop)) > REACH:
		return "too_far"
	var amount := Pack.add_stack(player.bag, drop, maximum)
	if amount <= 0:
		return "bag_full"
	Pack.remove_stack_portion(drop, amount)
	if int(drop.qty) == 0:
		data.drops.erase(drop_id)
	return "picked_up:%d" % amount

func _pickup_death_pack(id: String, player: Dictionary, pack_id: String, maximum: int) -> String:
	var pack: Dictionary = data.death_packs[pack_id]
	# Backpacks from older saves have no owner and stay open to everyone.
	if str(pack.get("owner", id)) != id:
		return "not_your_pack"
	if position(player).distance_to(position(pack)) > REACH:
		return "too_far"
	var recovered_items := 0
	var remaining := false
	for stack: Dictionary in pack.bag:
		if stack.is_empty():
			continue
		var moved := Pack.add_stack(player.bag, stack, maximum - recovered_items)
		if moved > 0:
			Pack.remove_stack_portion(stack, moved)
			recovered_items += moved
		if int(stack.qty) > 0:
			remaining = true
		else:
			stack.clear()
	var garment := str(pack.clothing)
	if not garment.is_empty() and recovered_items < maximum and Pack.add(player.bag, garment, 1) == 1:
		pack.clothing = ""
		recovered_items += 1
	var lost_gear: Dictionary = pack.get("gear", {})
	for slot: String in lost_gear.keys():
		if recovered_items < maximum and Pack.add(player.bag, lost_gear[slot], 1) == 1:
			lost_gear.erase(slot)
			recovered_items += 1
	if not remaining and str(pack.clothing).is_empty() and lost_gear.is_empty():
		data.death_packs.erase(pack_id)
	return "picked_up:%d" % recovered_items if recovered_items > 0 else "bag_full"

func _pickup_shorts(player: Dictionary) -> String:
	var drop := Prologue.drop(player)
	if drop.is_empty():
		return "drop_missing"
	if position(player).distance_to(position(drop)) > REACH:
		return "too_far"
	# A hero without clothes puts them on at once.
	if str(player.clothing).is_empty():
		player.clothing = Prologue.GARMENT
		player.erase("shorts")
		return "clothing_on"
	if Pack.add(player.bag, Prologue.GARMENT, 1) != 1:
		return "bag_full"
	player.erase("shorts")
	return "picked_up:1"

func starter_drop(player: Dictionary, item: String) -> Dictionary:
	if not STARTER_OFFSETS.has(item):
		return {}
	var qty := 0
	var has_axe: bool = player.bag.any(func(slot: Dictionary) -> bool: return Items.base_item(slot.get("item", "")) == "axe")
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
	if not Resources.tool_matches("shovel", equipped_item(player)):
		return "tool_required"
	if world.resource_at(cell) == "clay" and resource_left(cell, "clay") > 0:
		trenches.stop(id)
		return gather(id, player, cell)
	return trenches.start(self, id, cell)

## A trench was dug or filled in, so everything that remembers the land looks at it again.
func land_changed() -> void:
	drifts.setup(world)
	yards.resurvey()
	raid.march.renew()
	# A trench takes deposits off the list, so their number alone does not tell what changed.
	_deposits_known = -1
	_route_footprint_dirty = true
	_bridges_changed = true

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
	var owner := settlement_owner(id)
	var frame := _placement_frame(owner, player)
	var problem := Placement.preview(world, frame, id, kind, cell, resource_left, turns)
	if not problem.is_empty():
		return problem
	var price := Placement.discounted(BUILDINGS[kind].cost(), RaidRewards.rank(data, owner, "build_price") / 100.0)
	var payment := prepare_payment(owner, player, price)
	if payment.is_empty():
		return "cost"
	commit_payment(player, payment)
	var site := place_building(owner, kind, cell, price, turns, id)
	worker_system.queue_construction(site)
	return "placed"

func build_fence_line(actor: String, player: Dictionary, kind: String, first: Vector2i, last: Vector2i, horizontal_first: bool) -> String:
	var owner := settlement_owner(actor)
	var path := Placement.land_path(world, Placement.fence_path(first, last, horizontal_first))
	var frame := _placement_frame(owner, player)
	var problem := Placement.preview_fence_line(world, frame, actor, kind, path, resource_left)
	if not problem.is_empty():
		return problem
	var unit_price := Placement.discounted(BUILDINGS[kind].cost(), RaidRewards.rank(data, owner, "build_price") / 100.0)
	var price := {}
	for item: String in unit_price:
		price[item] = int(unit_price[item]) * path.size()
	var payment := prepare_payment(owner, player, price)
	if payment.is_empty():
		return "cost"
	commit_payment(player, payment)
	var line := ""
	for index in path.size():
		var id := place_building(owner, kind, path[index], unit_price, 0, actor)
		if index == 0:
			line = id
		data.buildings[id].fence_line = line
		data.buildings[id].fence_step = index
		worker_system.queue_construction(id)
	return "fence_placed:%d" % path.size()

## The materials go into the backpack. What does not fit, and all that was stored inside, stays on the ground.
func demolish(id: String, player: Dictionary, building_id: String) -> String:
	var building: Dictionary = data.buildings.get(building_id, {})
	if building.is_empty():
		# A friend or a raider was faster.
		return ""
	var problem := Demolition.problem(building, settlement_owner(id), id, position(player))
	if not problem.is_empty():
		return problem
	# Otherwise a doomed yard could be taken down a moment before the raiders break it.
	if _is_main_center(building) and GameOver.raid_runs(self, building.owner):
		return "demolish_under_raid"
	var returned := Demolition.refund(building)
	for item: String in returned:
		var left := int(returned[item]) - Pack.add(player.bag, item, int(returned[item]))
		if left > 0:
			building.stock[item] = int(building.stock.get(item, 0)) + left
	var spilled := Items.count(building.stock) > 0
	_destroy_building(building_id, building, false)
	return "demolished_spilled" if spilled else "demolished"

func _placement_frame(owner: String, player: Dictionary) -> Dictionary:
	var online_players := {}
	for online in sessions.values():
		online_players[online] = data.players[online]
	var status := building_counts(owner)
	return {"players": online_players, "npcs": data.npcs, "bandits": data.bandits, "captives": data.captives, "refugees": data.refugees, "buildings": data.buildings,
		"camps": rescue.overview(position(player)),
		"known_settlements": data.settlements, "own_settlement": data.settlements.get(owner, {}), "settlement_owner": owner,
		"center_rebuild_required": center_rebuild_required(owner), "center_rebuild_placed": center_rebuild_placed(owner),
		"completed": status.completed, "build_counts": status.counts,
		"construction_discount": RaidRewards.rank(data, owner, "build_price") / 100.0,
		"available_materials": available_materials(owner, player)}

func center_rebuild_required(owner: String) -> bool:
	# An empty site ID keeps recovery active until a replacement has been placed.
	return data.settlements.get(owner, {}).has("center_rebuild_site")

func center_rebuild_placed(owner: String) -> bool:
	return data.buildings.has(data.settlements.get(owner, {}).get("center_rebuild_site", ""))

func construction_allowed(building: Dictionary) -> bool:
	var settlement: Dictionary = data.settlements.get(building.owner, {})
	if not settlement.has("center_rebuild_site"):
		return true
	return building.type == "settlement_center" and is_same(building, data.buildings.get(settlement.center_rebuild_site))

func building_needs_repair(building: Dictionary) -> bool:
	return float(building.progress) >= 100.0 and RepairCost.missing(building) > 0.001

## Whether there is enough to mend at least the next point of strength.
func can_pay_repair(building: Dictionary, player := {}) -> bool:
	var price := RepairCost.price(building, minf(1.0, RepairCost.missing(building)), newcomers.repair_share(building.owner))
	return price.is_empty() or not prepare_payment(building.owner, player if not player.is_empty() else {"bag": []}, price).is_empty()

func pay_repair(building: Dictionary, points: float, player: Dictionary) -> bool:
	var price := RepairCost.price(building, points, newcomers.repair_share(building.owner))
	if price.is_empty():
		return true
	var payer := player if not player.is_empty() else {"bag": []}
	var payment := prepare_payment(building.owner, payer, price)
	if payment.is_empty():
		return false
	commit_payment(payer, payment)
	return true

## `covers` is for buildings, which stand over grass and branches. Fences and traps need the cell itself clear.
func can_build_at(cell: Vector2i, covers := true) -> bool:
	if not world.is_buildable(cell) or footprint.has(cell):
		return false
	var kind: String = world.resource_at(cell)
	return kind.is_empty() or (covers and kind in Placement.COVERED_SOURCES) or resource_left(cell, kind) == 0

func place_building(owner: String, kind: String, cell: Vector2i, paid: Dictionary, turns: int = 0, builder := "") -> String:
	var building_id := next_id("b")
	var design: Resource = BUILDINGS[kind]
	var original_size: Vector2i = design.footprint
	var size := Placement.rotated_size(original_size, turns)
	var entrance := Placement.rotated_offset(design.entrance, original_size, turns)
	if Placement.is_open_sided(kind):
		var player: Dictionary = data.players.get(builder if not builder.is_empty() else owner, {})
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
	if kind == Homes.HOUSE and not builder.is_empty():
		data.buildings[building_id].keeper = builder
	if kind == "settlement_center":
		if not builder.is_empty():
			data.buildings[building_id].founder = builder
		if center_rebuild_required(owner) and not center_rebuild_placed(owner):
			data.settlements[owner].center_rebuild_site = building_id
	index_building(building_id)
	return building_id

func building_finished(building: Dictionary) -> void:
	# The hall of an abandoned village belongs to nobody.
	if building.type != "settlement_center" or building.owner.is_empty():
		return
	var owner: String = building.owner
	var settlement: Dictionary = data.settlements.get(owner, {})
	if settlement.has("center_rebuild_site"):
		if construction_allowed(building) and float(building.progress) >= 100.0:
			settlement.x = building.x
			settlement.y = building.y
			settlement.erase("center_rebuild_site")
			worker_system.next_construction_dispatch = 0.0
		return
	if not settlement.is_empty():
		_add_outpost(settlement, building)
		return
	var founder: String = building.get("founder", owner)
	data.settlements[owner] = {"owner": owner, "name": data.players.get(founder, {}).get("name", "Village"),
		"x": building.x, "y": building.y, "founded_at": clock}

## Gives a standing building to the village, or to nobody.
func hand_over(id: String, owner: String) -> void:
	var building: Dictionary = data.buildings[id]
	var previous: String = building.owner
	if previous == owner:
		return
	if by_owner.has(previous):
		by_owner[previous].erase(id)
		if by_owner[previous].is_empty():
			by_owner.erase(previous)
	building.owner = owner
	if not by_owner.has(owner):
		by_owner[owner] = []
	by_owner[owner].append(id)
	if not previous.is_empty():
		_clear_building_assignments(id, previous, building.get("fence_line", ""))
	yards.touch()

func _add_outpost(settlement: Dictionary, center: Dictionary) -> void:
	if position(settlement) == position(center):
		return
	var outposts: Array = settlement.get_or_add("outposts", [])
	var anchor := {"x": center.x, "y": center.y}
	if anchor not in outposts:
		outposts.append(anchor)

func building_counts(owner: String) -> Dictionary:
	var counts := {}
	var completed := {}
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		var kind: String = building.type
		counts[kind] = int(counts.get(kind, 0)) + 1
		if float(building.progress) >= 100.0:
			completed[kind] = int(completed.get(kind, 0)) + 1
	if center_rebuild_required(owner):
		completed.erase("settlement_center")
	elif data.settlements.has(owner):
		completed.settlement_center = 1
	if Places.has_boon(self, "ballista"):
		completed.ballista_plan = 1
	return {"counts": counts, "completed": completed}

func has_completed_building(owner: String, kind: String) -> bool:
	if kind == "settlement_center":
		return data.settlements.has(owner) and not center_rebuild_required(owner)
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
	if Placement.is_open_sided(building.type):
		var approaches := Placement.fence_approaches(world, building, footprint)
		if not approaches.is_empty() and preferred not in approaches:
			return approaches[0]
	return preferred

func near_entrance(player: Dictionary, building: Dictionary) -> bool:
	if Placement.is_gate(building):
		var across := Placement.gate_across(building.gate_axis)
		for tile in Placement.building_cells(building):
			if not can_reach_resource(player, tile):
				continue
			for side: Vector2i in [tile - across, tile + across]:
				if not footprint.has(side) and world.is_walkable(side) and can_reach_resource(player, side):
					return true
		return false
	if Placement.is_open_sided(building.type):
		var anchor := Vector2i(position(building))
		if position(player).distance_to(Vector2(anchor)) > REACH:
			return false
		if can_reach_resource(player, anchor):
			for side in Placement.fence_neighbors(world, anchor, footprint):
				if can_reach_resource(player, side):
					return true
		# The way to a corner section passes close to the walls beside it, so only the spot itself has to be in reach.
		for spot in Placement.fence_corners(world, anchor, footprint):
			if can_reach_resource(player, spot):
				return true
		return false
	var entrance := entrance_of(building)
	return position(player).distance_squared_to(Vector2(entrance)) <= REACH * REACH and can_reach_resource(player, entrance)

func near_ledger(player: Dictionary, entrance: Vector2i) -> bool:
	return Placement.ledger_in_reach(position(player), entrance) and can_reach_resource(player, entrance)

func altar_id(owner: String, near := Vector2.INF) -> String:
	var settlement: Dictionary = data.settlements.get(owner, {})
	var reference := position(settlement) if near == Vector2.INF and not settlement.is_empty() else near
	var closest := ""
	var distance := INF
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type == "settlement_center" and float(building.progress) >= 100.0:
			if reference == Vector2.INF:
				return id
			var offset := position(building) if near == Vector2.INF else Vector2(entrance_of(building))
			var separation := reference.distance_squared_to(offset)
			if separation < distance:
				closest = id
				distance = separation
	return closest

func work_at(actor: String, player: Dictionary, id: String) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	var owner := settlement_owner(actor)
	if building.is_empty() or building.owner != owner:
		return "denied"
	if not near_entrance(player, building):
		return "near_entrance"
	var line: String = building.get("fence_line", "")
	var repairing := building_needs_repair(building)
	var upgrading := building.has("upgrade_to")
	var work_line := not repairing and not upgrading and not next_fence_segment(owner, line).is_empty()
	var constructing := work_line or upgrading or float(building.progress) < 100.0
	if constructing and not repairing and not construction_allowed(building):
		return "rebuild_center_first"
	if not constructing and not repairing:
		return "healthy_building"
	if repairing and not (upgrading and construction_allowed(building)) and not can_pay_repair(building, player):
		return "repair_cost"
	intents[actor].work_on = id
	intents[actor].work_line = line if work_line else ""
	return "working"

func next_fence_segment(owner: String, line: String) -> String:
	if line.is_empty():
		return ""
	var next := ""
	var step := Placement.MAX_FENCE_SECTIONS
	for id: String in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		var index := int(building.get("fence_step", Placement.MAX_FENCE_SECTIONS))
		if building.get("fence_line") == line and float(building.progress) < 100.0 and index < step:
			next = id
			step = index
	return next

func upgrade_fence(owner: String, player: Dictionary, id: String) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or building.get("type") != "wood_fence":
		return "denied"
	if center_rebuild_required(owner):
		return "rebuild_center_first"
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
	if building.get("owner") != owner or not Placement.is_fence(str(building.get("type", ""))) or Placement.gate_span(building) > 1:
		return "denied"
	if center_rebuild_required(owner):
		return "rebuild_center_first"
	if float(building.progress) < 100.0 or building.has("upgrade_to"):
		return "build_in_progress"
	if not near_entrance(player, building):
		return "near_entrance"
	var axis := Placement.gate_axis(building, data.buildings, footprint)
	if axis.is_empty():
		return "gate_straight_required"
	var blocked := _gate_conversion_problem(building, axis)
	if not blocked.is_empty():
		return blocked
	if Placement.is_gate(building):
		_widen_gate(id, axis)
		return "gate_widened"
	var payment := prepare_payment(owner, player, Placement.GATE_COSTS[building.type])
	if payment.is_empty():
		return "cost"
	commit_payment(player, payment)
	building.gate_open = false
	_widen_gate(id, axis)
	return "gate_converted"

## A manual conversion and the automatic upgrade of old saves must protect the same three sections.
func _gate_conversion_problem(building: Dictionary, axis: String) -> String:
	var center := Vector2i(position(building))
	var along := Placement.gate_along(axis)
	for cell: Vector2i in [center - along, center, center + along]:
		var section: String = footprint[cell]
		if Fortifications.wall_armed(data.buildings[section]):
			return "gate_armed"
		if not Fortifications.guards_at(data.npcs, building.owner, section).is_empty():
			return "fort_guard_busy"
		for hero: Dictionary in data.players.values():
			if hero.get("fort_stand") == section or hero.get("fort_climb", {}).get("wall") == section:
				return "gate_deck_busy"
	return ""

## Some older saves have a paid mount firing from the road after a conversion.
## Return it once at the gate, without also counting it towards the demolition refund.
func _recover_gate_mount(id: String, gate: Dictionary) -> void:
	var refund := {}
	if gate.erase("mounted_ballista"):
		refund = Fortifications.MOUNT_COST.duplicate()
		var paid: Dictionary = gate.get("fort_paid", {})
		for item: String in refund:
			var remaining := int(paid.get(item, 0)) - int(refund[item])
			if remaining > 0:
				paid[item] = remaining
			else:
				paid.erase(item)
	if gate.get("fort_project", {}).get("mount", false):
		refund = gate.fort_project.cost.duplicate()
		gate.erase("fort_project")
		gate.erase("upgrade_to")
		gate.erase("upgrade_progress")
	leave_goods("gate-mount:" + id, Vector2(entrance_of(gate)), refund)

func _widen_saved_gates() -> void:
	for id: String in data.buildings.keys():
		var building: Dictionary = data.buildings.get(id, {})
		if not Placement.is_gate(building):
			continue
		if Fortifications.wall_armed(building):
			_recover_gate_mount(id, building)
		if Placement.gate_span(building) > 1 or float(building.get("progress", 0.0)) < 100.0 or building.has("upgrade_to"):
			continue
		var axis := Placement.gate_axis(building, data.buildings, footprint)
		if not axis.is_empty() and _gate_conversion_problem(building, axis).is_empty():
			_widen_gate(id, axis)

func _widen_gate(id: String, axis: String) -> void:
	var building: Dictionary = data.buildings[id]
	var center := Vector2i(position(building))
	var along := Placement.gate_along(axis)
	for cell: Vector2i in [center - along, center + along]:
		var section: String = footprint[cell]
		data.buildings.erase(section)
		by_owner[building.owner].erase(section)
		for action: Dictionary in intents.values():
			if action.get("work_on") == section:
				action.erase("work_on")
	building.gate_axis = axis
	building.gate_span = Placement.WIDE_GATE_SPAN
	var size := Placement.size_of(building)
	building.width = size.x
	building.height = size.y
	for cell in Placement.building_cells(building):
		footprint[cell] = id
	_sync_gate_passage(building)

func set_gate(owner: String, player: Dictionary, id: String, open: bool) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or not Placement.is_gate(building):
		return "denied"
	_lay_bridges()
	var decks: Array = bridges.get(id, [])
	if not near_entrance(player, building) and not (Drawbridge.is_at_far_end(decks, position(player)) and not is_swimming(player)):
		return "near_entrance"
	if Placement.gate_open(building) == open:
		return ""
	if not open and (_gate_occupied(building) or _bridge_occupied(decks)):
		return "gate_occupied"
	building.gate_open = open
	_sync_gate_passage(building)
	_lay_bridges()
	if not decks.is_empty():
		return "bridge_lowered" if open else "bridge_raised"
	return "gate_opened" if open else "gate_closed"

## Lowers and raises the drawbridges after the gates, the buildings or the land have changed.
func _lay_bridges() -> void:
	if not _bridges_changed:
		return
	_bridges_changed = false
	bridges = Drawbridge.all(world, data.buildings, footprint)
	var before: Array[Vector2i] = world.bridged_cells()
	var low := people_in_river()
	if not world.set_bridged(Drawbridge.covered(world, data.buildings, bridges)):
		return
	keep_below(low)
	if raid != null:
		raid.march.renew()
	var gone := {}
	for cell in before:
		if world.is_swimmable(cell):
			gone[cell] = true
	_send_ashore(gone)

## The ways over the river have changed. `gone` holds the cells that nobody can walk on any more.
func crossings_changed(gone: Dictionary) -> void:
	_bridges_changed = true
	if raid != null:
		raid.march.renew()
	_send_ashore(gone)

## A bridge is gone. Heroes and raiders fall into the water, the others jump ashore.
func _send_ashore(gone: Dictionary) -> void:
	if gone.is_empty():
		return
	for group: String in ["npcs", "animals", "captives", "refugees"]:
		for actor: Dictionary in data[group].values():
			var cell := Vector2i(position(actor).round())
			if gone.has(cell):
				var shore := _clear_standing_cell(cell, cell)
				actor.x = float(shore.x)
				actor.y = float(shore.y)

func _bridge_occupied(decks: Array) -> bool:
	for deck: Dictionary in decks:
		for id: String in sessions.values():
			if Vector2i(position(data.players[id]).round()) in deck.cells and not data.players[id].get("below_deck", false):
				return true
		for group: String in ["npcs", "animals", "bandits", "captives", "refugees"]:
			for actor: Dictionary in data[group].values():
				if float(actor.get("health", actor.get("hp", 100.0))) > 0.0 and Vector2i(position(actor).round()) in deck.cells:
					return true
	return false

func _sync_gate_passage(building: Dictionary) -> void:
	var open := Placement.gate_open(building)
	for cell in Placement.building_cells(building):
		if open:
			open_gate_cells[cell] = true
		else:
			open_gate_cells.erase(cell)
	_route_footprint_dirty = true
	_bridges_changed = true

func _gate_occupied(building: Dictionary) -> bool:
	var center := position(building)
	var extent := Vector2(Placement.size_of(building)) * 0.5 + Vector2.ONE * 0.06
	for id: String in sessions.values():
		if _actor_in_gate(data.players[id], center, extent):
			return true
	for group in ["npcs", "animals", "bandits", "captives", "refugees"]:
		for actor: Dictionary in data.get(group, {}).values():
			if _actor_in_gate(actor, center, extent):
				return true
	return false

static func _actor_in_gate(actor: Dictionary, center: Vector2, extent: Vector2) -> bool:
	if actor.has("fort_stand"):
		return false
	var offset := (position(actor) - center).abs()
	return offset.x <= extent.x and offset.y <= extent.y and float(actor.get("health", actor.get("hp", 100.0))) > 0.0

func navigation_blockers() -> Dictionary:
	if open_gate_cells.is_empty():
		return footprint
	if _route_footprint_dirty:
		_route_footprint = footprint.duplicate()
		for tile: Vector2i in open_gate_cells:
			_route_footprint.erase(tile)
		_route_footprint_dirty = false
	return _route_footprint

func use_building(actor: String, player: Dictionary, id: String, verb: String) -> String:
	var owner := settlement_owner(actor)
	var building: Dictionary = data.buildings.get(id, {})
	if building.is_empty() or building.owner != owner:
		return "denied"
	match verb:
		"break_ladder":
			return Raids.Tactics.hit_ladder(self, data.first_raid, player, id)
		"install_fort_ladder", "remove_fort_ladder":
			if is_prone(actor):
				return "denied"
			if verb == "install_fort_ladder":
				return Fortifications.install_ladder(self, owner, player, building)
			return Fortifications.remove_ladder(self, player, id, building)
		"ascend_fort", "descend_fort":
			var down := verb == "descend_fort"
			if Fortifications.is_wall_deck(building):
				if is_prone(actor):
					return "denied"
				var result := Fortifications.climb_wall(self, player, id, building, down)
				if player.has("fort_climb"):
					trenches.stop(actor)
					river.stop(actor)
					for field in ["work_on", "work_line", "bow_draw"]:
						intents[actor].erase(field)
					intents[actor].running = false
					intents[actor].input_until = clock
				return result
			if down:
				return "fort_descended" if player.get("fort_stand") == id and Fortifications.descend(self, player) else "denied"
			return Fortifications.ascend(self, player, owner, id)
	# Only the post being stood on can be managed without a ground approach.
	var guard_order := verb in ["post_wall_guard", "recall_wall_guard"]
	if not (guard_order and player.get("fort_stand") == id) and not near_entrance(player, building):
		return "near_entrance"
	if float(building.progress) < 100.0:
		return "building_incomplete"
	if verb in ["install_oil", "oil_guard", "pour_oil"]:
		return GateDefenses.use(self, owner, player, building, verb)
	if verb in ["fortify", "mount_ballista"]:
		if verb == "mount_ballista" and Fortifications.is_wall_deck(building) and not Fortifications.guards_at(data.npcs, owner, id).is_empty():
			return "fort_guard_busy"
		return Fortifications.begin(self, owner, player, building, verb == "mount_ballista")
	if guard_order:
		return post_wall_guard(owner, id, verb == "recall_wall_guard", position(player))
	if Homes.is_house(building):
		Homes.enter(self, building, actor)
	return Services.use(self, owner, player, id, verb)

func post_wall_guard(owner: String, id: String, recall := false, preferred := Vector2.INF) -> String:
	var building: Dictionary = data.buildings.get(id, {})
	if building.get("owner") != owner or Fortifications.deck_height(building) <= 0.0:
		return "denied"
	var wall := Fortifications.is_wall_deck(building)
	var guards := Fortifications.guards_at(data.npcs, owner, id)
	if recall or (not wall and not guards.is_empty()):
		if guards.is_empty():
			return "fort_guard_empty"
		var guard: Dictionary = guards.back()
		if guard.has("fort_stand") and not Fortifications.descend(self, guard, preferred if wall else Vector2.INF):
			return "fort_ladder_blocked"
		guard.erase("fort_order")
		return "fort_guard_recalled" if wall else "fort_descended"
	if wall:
		if Fortifications.wall_armed(building):
			return "fort_guard_armed"
		if guards.size() >= Fortifications.WALL_GUARD_OFFSETS.size():
			return "fort_guard_full"
	var unreachable := false
	for resident in fighter_ids(owner):
		var npc: Dictionary = data.npcs[resident]
		var fighter: Dictionary = Clans.FIGHTERS.get(npc.get("fighter", ""), {})
		if fighter.has("reach") and not npc.has("fort_order") and not npc.has("fort_stand") and not npc.has("raid_recover_at"):
			if wall and not raid.plan_wall_guard(resident, id):
				unreachable = true
				continue
			npc.fort_order = id
			worker_system.routes.erase(resident)
			return "fort_guard_order"
	return "fort_guard_unreachable" if unreachable else "fort_needs_guard"

func index_building(id: String) -> void:
	var building: Dictionary = data.buildings[id]
	RaidRewards.apply_to_structure(data, building)
	building.width = int(building.get("width", 1))
	building.height = int(building.get("height", 1))
	building.stock = building.get("stock", {})
	for cell in Placement.building_cells(building):
		footprint[cell] = id
		# A trap occupies its cell but closes it for nobody, like an open gate.
		if Placement.gate_open(building) or Placement.is_trap(building.type):
			open_gate_cells[cell] = true
		var key := cell_key(cell)
		var source: String = world.resource_at(cell)
		if not source.is_empty() and int(data.deposits.get(key, {}).get("left", 1)) > 0:
			data.deposits[key] = {"x": cell.x, "y": cell.y, "kind": source, "left": 0, "regrow_at": clock}
	if not by_owner.has(building.owner):
		by_owner[building.owner] = []
	by_owner[building.owner].append(id)
	yards.touch()
	_route_footprint_dirty = true
	_bridges_changed = true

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
		if open_gate_cells.has(cell):
			return not Placement.inside_gate_pier(building, point)
		return float(building.progress) < 100.0 or not BUILDINGS[building.type].blocking
	return true

## Like can_move, for those who also walk on ice. Residents, guards and animals keep to the banks.
func can_cross(point: Vector2, allow_swimming := false) -> bool:
	return ice.is_solid(Vector2i(point.round())) or can_move(point, allow_swimming)

## Like can_cross, but a hero does not step into a rising fence either. Whoever already stands there can leave.
func _hero_passes(from: Vector2, to: Vector2, allow_swimming: bool) -> bool:
	var cell := Vector2i(to.round())
	if footprint.has(cell) and cell != Vector2i(from.round()) and Obstacles.is_wall(data.buildings[footprint[cell]]):
		return false
	return can_cross(to, allow_swimming or world.is_puddle(cell))

func _obstacle_radius(cell: Vector2i) -> float:
	if footprint.has(cell):
		return Obstacles.building_radius(data.buildings[footprint[cell]])
	if yards.solid.has(cell):
		return yards.solid[cell]
	var kind: String = world.resource_at(cell)
	return Obstacles.RESOURCES[kind] if Obstacles.RESOURCES.has(kind) and resource_left(cell, kind) > 0 else 0.0

## Residents, raiders and animals walk through the middles of cells, so a thing closes its whole cell for them.
func is_obstacle(cell: Vector2i) -> bool:
	# Searches ask about the same cells again and again. A felled tree frees the way within a second.
	if absf(clock - _obstacles_at) >= 1.0:
		_obstacles_at = clock
		_obstacles = _landmark_cells()
	if not _obstacles.has(cell):
		_obstacles[cell] = _obstacle_radius(cell) > 0.0
	return _obstacles[cell]

## A way for everybody but heroes. It leads through a tree or a rock only when there is no way around,
## so that nobody is locked in by a forest that has grown again.
func find_way(from: Vector2i, goal: Vector2i, blocked: Dictionary, max_nodes := 400,
		area_center := Vector2i.ZERO, area_radius := 0, over_ice: RefCounted = null) -> Array[Vector2i]:
	var straight: Array[Vector2i] = world.find_path(from, goal, blocked, max_nodes, area_center, area_radius, over_ice)
	if is_clear(straight.slice(0, -1)) or _is_walled_in(goal, from, blocked, over_ice):
		return straight
	var aside: Array[Vector2i] = world.find_path(from, goal, blocked, max_nodes * 2, area_center, area_radius, over_ice, is_obstacle)
	return straight if aside.is_empty() else aside

## Whether trees and walls close a small place around the goal. Otherwise a search would look through
## the whole neighborhood of every raider before it gives up.
func _is_walled_in(goal: Vector2i, from: Vector2i, blocked: Dictionary, over_ice: RefCounted) -> bool:
	var seen := {goal: true}
	var queue: Array[Vector2i] = [goal]
	var head := 0
	while head < queue.size():
		if queue.size() > POCKET_CELLS:
			return false
		for side in World.DIRECTIONS:
			var next := queue[head] + side
			if next == from:
				return false
			if seen.has(next) or blocked.has(next) or is_obstacle(next) \
					or not (world.is_walkable(next) or (over_ice != null and over_ice.is_trusted(next))):
				continue
			seen[next] = true
			queue.append(next)
		head += 1
	return true

func _landmark_cells() -> Dictionary:
	return Obstacles.landmarks(_standing_sites(), rescue.overview(Vector2.ZERO, INF), data.captives)

func is_clear(way: Array[Vector2i]) -> bool:
	return not way.any(is_obstacle)

## Whether there is room to stand beside a tree or a rock.
func has_room_beside(cell: Vector2i) -> bool:
	return World.DIRECTIONS.any(func(side: Vector2i) -> bool:
		return not navigation_blockers().has(cell + side) and can_move(Vector2(cell + side)) and not is_obstacle(cell + side))

## The cell to walk to in order to stand by a point: its own one, or the nearest beside a tree or a rock.
func standing_cell(point: Vector2) -> Vector2i:
	var cell := Vector2i(point.round())
	if not is_obstacle(cell):
		return cell
	var best := cell
	for y in range(-1, 2):
		for x in range(-1, 2):
			var beside := cell + Vector2i(x, y)
			if navigation_blockers().has(beside) or not can_move(Vector2(beside)) or is_obstacle(beside):
				continue
			if best == cell or point.distance_squared_to(Vector2(beside)) < point.distance_squared_to(Vector2(best)):
				best = beside
	return best

func _standing_sites() -> Dictionary:
	var standing := {}
	var sites: Dictionary = data.get("expedition_sites", {})
	for id: String in sites:
		if not footprint.has(Vector2i(position(sites[id]))):
			standing[id] = sites[id]
	return standing

func _clear_standing_cell(cell: Vector2i, fallback: Vector2i) -> Vector2i:
	if can_move(Vector2(cell)):
		return cell
	var building: Dictionary = data.buildings.get(footprint.get(cell, ""), {})
	if not building.is_empty():
		var approaches: Array[Vector2i] = [entrance_of(building)]
		if Placement.is_gate(building):
			var side := Placement.gate_across(building.gate_axis)
			approaches = [cell + side, cell - side]
		for approach in approaches:
			if can_move(Vector2(approach)):
				return approach
	for radius in range(1, 9):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var candidate := cell + Vector2i(x, y)
				if can_move(Vector2(candidate)):
					return candidate
	return fallback if can_move(Vector2(fallback)) else world.find_spawn(data.players.size())

func accept_rescued_resident(owner: String, captive: Dictionary) -> String:
	if altar_id(owner).is_empty():
		return "found_first"
	var population := 0
	var occupied := {}
	for npc: Dictionary in data.npcs.values():
		if npc.owner != owner or npc.has("fighter"):
			continue
		population += 1
		var home_id := str(npc.get("home", ""))
		occupied[home_id] = int(occupied.get(home_id, 0)) + 1
	if population >= int(Clans.bonus(clan_of(owner), "residents", Clans.BASE_RESIDENTS)):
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
		if start != destination and world.find_path(start, destination, navigation_blockers(), Village.LONG_WAY if captive.get("far", false) else 400).is_empty():
			status = "no_path"
			continue
		return send_rescued_resident(owner, captive, home, start, destination)
	return status

func send_rescued_resident(owner: String, captive: Dictionary, home: String, start: Vector2i, destination: Vector2i) -> String:
	var npc_id: String = captive.id if captive.has("id") else next_id("n")
	data.npcs[npc_id] = {
		"owner": owner, "name": captive.name,
		"x": start.x, "y": start.y, "health": 100.0, "role": "idle", "home": home,
		"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(),
	}
	# `look` names the record whose face this person had before.
	for field: String in ["craft", "look"]:
		if captive.has(field):
			data.npcs[npc_id][field] = captive[field]
	if Village.is_near(self, Vector2(destination)):
		data.npcs[npc_id].post = true
	if start != destination and not worker_system.send_to(npc_id, destination):
		data.npcs.erase(npc_id)
		return "no_path"
	return "rescued"

func storage_for(id: String, point: Vector2, require_space: bool) -> String:
	var nearest := ""
	var distance := INF
	for building_id in by_owner.get(id, []):
		var building: Dictionary = data.buildings[building_id]
		if building.type != "warehouse":
			continue
		var capacity := storage_capacity(building)
		if capacity <= 0:
			continue
		if require_space and Items.count(building.stock) >= capacity:
			continue
		var separation := Vector2(entrance_of(building)).distance_squared_to(point)
		if separation < distance:
			distance = separation
			nearest = building_id
	return nearest

## Only a finished warehouse or player house keeps things. Workshops and building sites hold nothing.
func storage_capacity(building: Dictionary) -> int:
	if building.is_empty() or float(building.progress) < 100.0 or building.type not in UNLIMITED_STORAGE_TYPES:
		return 0
	return UNLIMITED_STOCK_CAPACITY

## Residents and the other players have no access to a player house.
func resident_storage_capacity(building: Dictionary) -> int:
	return 0 if Homes.is_house(building) else storage_capacity(building)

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
	var remaining := mini(10, capacity - Items.count(building.stock))
	var moved := 0
	for index in range(Pack.SLOT_COUNT - 1, -1, -1):
		if remaining <= 0:
			break
		if player.bag[index].get("item") == kind:
			var amount := store_stack(player.bag, building.stock, index, remaining)
			moved += amount
			remaining -= amount
	return "stored:%d" % moved if moved > 0 else "nothing_moved"

func stock_move(actor: String, player: Dictionary, id: String, entry: Array, qty: int) -> String:
	if qty < 1 or qty > MAX_STOCK_MOVE:
		return "invalid_amount"
	if entry.size() != 2:
		return "denied"
	var building: Dictionary = data.buildings.get(id, {})
	var capacity := storage_capacity(building)
	if building.get("owner") != settlement_owner(actor) or capacity <= 0:
		return "denied"
	if not near_entrance(player, building):
		return "near_warehouse"
	if Homes.is_house(building) and not Homes.enter(self, building, actor):
		return "not_your_house"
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
	var moved := store_stack(bag, stock, index, mini(qty, capacity - Items.count(stock)))
	if moved <= 0:
		return "nothing_moved"
	return "stored:%d" % moved

func store_stack(bag: Array, stock: Dictionary, index: int, limit: int) -> int:
	var slot: Dictionary = bag[index]
	var moved := mini(limit, int(slot.qty))
	if moved <= 0:
		return 0
	var item: String = slot.item
	var wear: Array = slot.get("durabilities", [])
	var worn_count := mini(moved, wear.size())
	for offset in worn_count:
		var key := Items.stock_key(item, int(wear[offset]))
		stock[key] = int(stock.get(key, 0)) + 1
	if moved > worn_count:
		stock[item] = int(stock.get(item, 0)) + moved - worn_count
	Pack.take_from_slot(bag, index, moved)
	return moved

func withdraw_stock(bag: Array, stock: Dictionary, item: String, qty: int, target_slot := -1) -> String:
	if target_slot != -1:
		if not Pack.valid_slot(target_slot):
			return "invalid_slot"
		var slot: Dictionary = bag[target_slot]
		if not slot.is_empty() and slot.item != item:
			return "invalid_slot"
	var available := Items.stock_quantity(stock, item)
	if available <= 0:
		return "nothing_moved"
	var requested := mini(qty, available)
	var moved := 0
	if Items.weapon_max_uses(item) > 0:
		for key: String in stock.keys():
			if not key.begins_with(item + "@"):
				continue
			var count := mini(requested - moved, int(stock[key]))
			if count <= 0:
				continue
			var wear := []
			wear.resize(count)
			wear.fill(Items.stock_durability(key))
			var added := Pack.add_stack(bag, {"item": item, "qty": count, "durabilities": wear}, count, target_slot)
			stock[key] = int(stock[key]) - added
			if int(stock[key]) == 0:
				stock.erase(key)
			moved += added
			if moved == requested:
				break
	var pristine := mini(requested - moved, int(stock.get(item, 0)))
	if pristine > 0:
		var added := Pack.add_stack(bag, {"item": item, "qty": pristine}, pristine, target_slot)
		stock[item] = int(stock[item]) - added
		moved += added
	if moved <= 0:
		return "bag_full"
	return "withdrawn:%d" % moved

func shared_storage(owner: String) -> Array[String]:
	var ids: Array[String] = []
	for id in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[id]
		if building.type == "warehouse" and storage_capacity(building) > 0:
			ids.append(id)
	return ids

func available_materials(owner: String, player: Dictionary) -> Dictionary:
	var totals := Pack.summary(player.bag)
	for id in shared_storage(owner):
		var stock := Items.stock_totals(data.buildings[id].stock)
		for item: String in stock:
			totals[item] = int(totals.get(item, 0)) + int(stock[item])
	return totals

func prepare_payment(owner: String, player: Dictionary, cost: Dictionary) -> Dictionary:
	var bag: Array = player.bag.duplicate(true)
	var carry := Pack.summary(bag)
	var stocks := {}
	var warehouses := shared_storage(owner)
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

func _bow_action(id: String, player: Dictionary, intent: Dictionary, action: String, args: Array) -> String:
	if action in ["bow_draw", "bow_cancel"]:
		if args.size() != 1 or not args[0] is int or args[0] <= 0:
			return "denied"
		if action == "bow_cancel":
			if intent.get("bow_draw", {}).get("id") == args[0]:
				intent.erase("bow_draw")
			return ""
		var index := int(player.equipped)
		var slot: Dictionary = player.bag[index]
		if slot.get("item") != "bow" or float(player.health) <= 0.0:
			return "bow_not_ready"
		intent.bow_draw = {"id": args[0], "slot": index, "weapon": slot,
			"ready_at": maxf(clock + BOW_DRAW_SECONDS, float(intent.get("attack", 0.0)))}
		return ""
	if (args.size() != 3 or not args[0] is Vector2 or not args[0].is_finite()
			or not args[1] is String or args[1].length() > 48 or not args[2] is int or args[2] <= 0):
		return "denied"
	var draw := _active_bow_draw(player, intent)
	if draw.get("id") != args[2]:
		return "bow_not_ready"
	intent.erase("bow_draw")
	if clock < float(draw.ready_at):
		return "bow_not_ready"
	intent.attack = clock + float(COMMAND_INTERVALS.attack)
	return attack(id, player, args[0].limit_length(), args[1])

func _active_bow_draw(player: Dictionary, intent: Dictionary) -> Dictionary:
	var draw: Dictionary = intent.get("bow_draw", {})
	if draw.is_empty():
		return {}
	var index := int(player.equipped)
	var slot: Dictionary = player.bag[index]
	if slot.get("item") == "bow" and index == draw.slot and is_same(slot, draw.weapon) and float(player.health) > 0.0:
		return draw
	intent.erase("bow_draw")
	return {}

func attack(id: String, player: Dictionary, direction: Vector2, target_id := "") -> String:
	var index := int(player.get("equipped", 0))
	var tool: String = player.bag[index].get("item", "")
	var ranged := tool == "bow"
	var tar := ranged and Traps.is_tar(data.buildings.get(target_id, {}))
	if data.buildings.has(target_id) and not tar:
		return "building_allied"
	if tar and data.buildings[target_id].has("alight"):
		return "tar_burns"
	var effort := 14.0 * stamina_factor(player)
	if direction.length_squared() < 0.01 or player.stamina < effort:
		return "tired"
	if ranged:
		if data.players.has(target_id):
			return "miss"
		if not Pack.has_materials(player.bag, {"arrow": 1}):
			return "no_arrows"
		Pack.remove(player.bag, "arrow", 1)
		Pack.wear_weapon(player.bag, index)
	player.stamina = maxf(0.0, float(player.stamina) - effort)
	intents[id].swing_until = clock + 0.38
	combat_until[id] = clock + COMBAT_DISPLAY_TIME
	var morale := float(player.get("morale", Services.DEFAULT_MORALE))
	var miss_chance := MAX_MORALE_MISS_CHANCE * clampf(1.0 - morale / LOW_MORALE, 0.0, 1.0)
	if miss_chance > 0.0 and _combat_rng.randf() < miss_chance:
		return "miss"
	var result: String
	if tar:
		result = _light_tar(player, direction, target_id)
	elif ranged:
		result = _bow_hit(player, direction, target_id)
	else:
		result = _melee_hit(player, direction, target_id, tool)
	if result == "miss" and rescue.spirits.passes_through(position(player), direction, Items.BOW_REACH if ranged else MELEE_REACH):
		return "spirit_unharmed"
	match result:
		"bandit_hit", "bandit_blocked", "animal_hit", "engine_hit":
			if not ranged and Items.is_weapon(tool):
				Pack.wear_weapon(player.bag, index)
			_adjust_morale(player, HIT_MORALE)
		"bandit_defeated", "animal_killed", "engine_broken", "elshibek_beaten":
			if not ranged and Items.is_weapon(tool):
				Pack.wear_weapon(player.bag, index)
			_adjust_morale(player, VICTORY_MORALE)
	return result

func _building_attack_bounds(building: Dictionary) -> Rect2:
	var anchor := position(building)
	if Placement.gate_span(building) == Placement.WIDE_GATE_SPAN:
		anchor -= Vector2(Placement.gate_along(building.gate_axis))
	return Rect2(anchor - Vector2.ONE * 0.5, Vector2(Placement.size_of(building)))

func building_attack_point(origin: Vector2, building: Dictionary) -> Vector2:
	var bounds := _building_attack_bounds(building)
	return origin.clamp(bounds.position, bounds.end)

func can_attack_building(origin: Vector2, building: Dictionary, direction: Vector2, reach: float) -> bool:
	if building.is_empty() or not origin.is_finite() or not direction.is_finite() or reach <= 0.0:
		return false
	var nearest := building_attack_point(origin, building)
	if origin.distance_squared_to(nearest) > reach * reach:
		return false
	var target: String = footprint.get(Vector2i(position(building)), "")
	var ranged := reach > MELEE_REACH
	if nearest.is_equal_approx(origin):
		return _attack_path_clear(origin, nearest, target, ranged)
	var bounds := _building_attack_bounds(building)
	var volume := AABB(Vector3(bounds.position.x, -0.5, bounds.position.y), Vector3(bounds.size.x, 1.0, bounds.size.y))
	var ray: Variant = volume.intersects_ray(Vector3(origin.x, 0.0, origin.y), Vector3(direction.x, 0.0, direction.y))
	if ray is Vector3:
		var point := Vector2(ray.x, ray.z)
		if origin.distance_squared_to(point) <= reach * reach:
			return _attack_path_clear(origin, point, target, ranged)
	var aim := BOW_TARGET_AIM_DOT if ranged else MELEE_AIM_DOT
	return direction.normalized().dot(origin.direction_to(nearest)) > aim and _attack_path_clear(origin, nearest, target, ranged)

func npc_attack_building(origin: Vector2, target_id: String, damage: float) -> String:
	var building: Dictionary = data.buildings.get(target_id, {})
	if building.is_empty() or not is_finite(damage) or damage <= 0.0:
		return "miss"
	var heading := building_attack_point(origin, building) - origin
	if not can_attack_building(origin, building, heading, MELEE_REACH):
		return "miss"
	return _damage_building(target_id, damage)

func _damage_building(id: String, damage: float) -> String:
	var building: Dictionary = data.buildings[id]
	if building.type in Places.BLESSED and Places.has_boon(self, "walls"):
		damage /= Places.BLESSED_STRENGTH
	building.hp = maxf(0.0, float(building.hp) - damage)
	if float(building.hp) > 0.0:
		RaidStats.building_hit(data.first_raid, id, building, false)
		return "building_hit"
	_destroy_building(id, building)
	return "building_destroyed"

func _destroy_building(id: String, building: Dictionary, count_loss := true) -> void:
	if count_loss:
		RaidStats.building_hit(data.first_raid, id, building, true)
	for cell: Vector2i in Placement.building_cells(building):
		if footprint.get(cell) == id:
			footprint.erase(cell)
			open_gate_cells.erase(cell)
	yards.touch()
	_route_footprint_dirty = true
	_bridges_changed = true
	for group in [data.players, data.npcs]:
		for record: Dictionary in group.values():
			if record.get("fort_climb", {}).get("wall") == id:
				Fortifications.cancel_climb(self, record)
				record.health = maxf(1.0, float(record.health) - 12.0)
			elif record.get("fort_stand") == id:
				Fortifications.descend(self, record)
				record.health = maxf(1.0, float(record.health) - 12.0)
			if record.get("fort_order") == id:
				record.erase("fort_order")
	var owner: String = building.owner
	var owned: Array = by_owner.get(owner, [])
	owned.erase(id)
	if owned.is_empty():
		by_owner.erase(owner)
	data.buildings.erase(id)
	if Fortifications.is_wall_deck(building) or Fortifications.has_gallery(building):
		_rescue_cut_off_heroes()
	if building.type == "settlement_center":
		if count_loss and _is_main_center(building):
			GameOver.declare(self, owner)
			# The end of this step writes the finished world down.
			last_save = -INF
		_update_settlement_after_destruction(owner, id, building)
	forget_building(id, owner, building.get("fence_line", ""))
	leave_goods(id, position(building), building.stock)

## Losing one section can strand heroes on other intact sections. Keep them on decks
## with an alternate stair, otherwise let them down safely on the settlement side.
func _rescue_cut_off_heroes() -> void:
	for hero: Dictionary in data.players.values():
		if not hero.has("fort_stand"):
			continue
		var deck: Dictionary = data.buildings.get(hero.fort_stand, {})
		if not Fortifications.is_wall_deck(deck) and not Fortifications.has_gallery(deck):
			continue
		if Fortifications.has_exit(self, hero.fort_stand):
			continue
		var home := Vector2i(int(hero.spawn_x), int(hero.spawn_y))
		var preferred := position(data.settlements[deck.owner]) if data.settlements.has(deck.owner) else Vector2(home)
		if not Fortifications.descend(self, hero, preferred):
			var landing := _clear_standing_cell(Vector2i(position(hero).round()), home)
			hero.x = landing.x
			hero.y = landing.y
			hero.erase("fort_stand")
			hero.erase("fort_height")

## Nobody raids, serves or works at a building that is gone.
func forget_building(id: String, owner: String, fence_line := "") -> void:
	if data.first_raid.get("target") == id:
		data.first_raid.target = altar_id(owner)
	_clear_building_assignments(id, owner, fence_line)

## The finished council yard that the settlement was founded on, neither an outpost hall nor a building site.
func _is_main_center(building: Dictionary) -> bool:
	var settlement: Dictionary = data.settlements.get(building.owner, {})
	return building.type == "settlement_center" and not settlement.is_empty() and float(building.progress) >= 100.0 \
		and not center_rebuild_required(building.owner) and position(settlement) == position(building)

func _update_settlement_after_destruction(owner: String, id: String, building: Dictionary) -> void:
	var settlement: Dictionary = data.settlements.get(owner, {})
	if settlement.is_empty():
		return
	if settlement.get("center_rebuild_site") == id:
		settlement.center_rebuild_site = ""
		return
	var lost := position(building)
	if _is_main_center(building):
		settlement.center_rebuild_site = ""
		worker_system.pause_construction(self, owner)
	var outposts: Array = settlement.get("outposts", [])
	var surviving := outposts.filter(func(outpost: Dictionary) -> bool: return position(outpost) != lost)
	if surviving.is_empty():
		settlement.erase("outposts")
	else:
		settlement.outposts = surviving

func _clear_building_assignments(id: String, owner: String, fence_line: String) -> void:
	var line_finished := not fence_line.is_empty() and next_fence_segment(owner, fence_line).is_empty()
	for action: Dictionary in intents.values():
		if action.get("work_on") == id or (line_finished and action.get("work_line") == fence_line):
			action.erase("work_on")
			action.erase("work_line")
	for player: Dictionary in data.players.values():
		if player.get("home_building") == id:
			player.erase("home_building")
	worker_system.construction_sites.erase(id)
	for resident_id: String in data.npcs:
		var npc: Dictionary = data.npcs[resident_id]
		var route: Dictionary = worker_system.routes.get(resident_id, {})
		var route_target: Variant = route.get("target")
		if route_target is String and route_target == id:
			if route.task == "auto_build":
				worker_system.release_construction_helper(resident_id, npc)
			else:
				worker_system.routes.erase(resident_id)
				if npc.get("state") == route.task:
					worker_system.jobs.status(npc, "idle")
		if npc.get("home") == id:
			npc.erase("home")
			if not npc.get("arrived", true):
				_relocate_arriving_resident(resident_id, npc)
		if npc.get("priority_target") == id:
			worker_system.priorities.clear(resident_id, npc)
		if npc.get("production", {}).get("station") == id:
			npc.erase("production")
			worker_system.jobs.reset(resident_id)
		if npc.get("assist_target") == id:
			npc.erase("assist_target")
			worker_system.jobs.reset(resident_id)
		_release_task(id, resident_id, npc)
		if npc.get("job_detail") == id:
			npc.job_detail = ""

## Residents stop carrying things to and from a store that is closed to them.
func release_store_tasks(id: String) -> void:
	for resident_id: String in data.npcs:
		var npc: Dictionary = data.npcs[resident_id]
		for order: Dictionary in [npc.get("task", {}), npc.get("pending_task", {})]:
			# A craft order names its workshop as the source, and that is no store.
			if order.get("destination") == id or (order.get("source") == id and order.get("kind") != "craft"):
				_release_task(id, resident_id, npc)
				break

func _release_task(id: String, resident_id: String, npc: Dictionary) -> void:
	var pending: Dictionary = npc.get("pending_task", {})
	if _task_targets_building(pending, id):
		npc.pending_task = {}
	var task: Dictionary = npc.get("task", {})
	if task.get("destination") == id:
		if task.get("auto_destination", false) or task.has("work_anchor"):
			task.destination = ""
			task.auto_destination = true
			worker_system.jobs.reset(resident_id)
		else:
			_return_siege_cargo(id, resident_id, npc)
	if _task_targets_building(task, id):
		# A pending order can take over after the resident unloads any existing cargo.
		if npc.get("pending_task", {}).is_empty():
			worker_system.clear_task(npc.owner, resident_id)
		else:
			worker_system.jobs.reset(resident_id)
		for field: String in ["source", "target", "destination"]:
			if task.get(field) == id:
				task[field] = ""

func _task_targets_building(task: Dictionary, id: String) -> bool:
	return task.get("target") == id or task.get("source") == id or task.get("destination") == id

func _return_siege_cargo(building_id: String, resident_id: String, npc: Dictionary) -> void:
	var jobs: RefCounted = worker_system.jobs
	jobs.prepare(npc)
	jobs.clear_legacy_cargo(npc)
	jobs.unload_bag(npc, npc.bag, "", 0)
	var remainder: Dictionary = jobs.cargo_categories(npc).duplicate()
	npc.cargo.clear()
	npc.erase("cargo_durabilities")
	leave_goods("%s:%s" % [building_id, resident_id], position(npc), remainder)

func _relocate_arriving_resident(id: String, npc: Dictionary) -> void:
	var altar := altar_id(npc.owner, position(npc))
	if not altar.is_empty() and worker_system.send_to(id, entrance_of(data.buildings[altar])):
		return
	worker_system.routes.erase(id)
	npc.arrived = true
	npc.erase("arrival_x")
	npc.erase("arrival_y")
	worker_system.jobs.status(npc, "idle")

func leave_goods(id: String, point: Vector2, stock: Dictionary) -> void:
	_scatter_siege_stock(point, stock)
	if Items.count(stock) > 0:
		data.get_or_add("siege_loot", {})[id] = {"x": point.x, "y": point.y, "stock": stock}

func _scatter_siege_stock(point: Vector2, stock: Dictionary) -> void:
	for key: String in stock.keys():
		if data.drops.size() >= MAX_GROUND_PILES:
			return
		var item := key.get_slice("@", 0)
		var quantity := int(stock[key])
		if quantity <= 0 or item not in Items.STORABLE:
			stock.erase(key)
			continue
		var durability := Items.stock_durability(key)
		while quantity > 0 and data.drops.size() < MAX_GROUND_PILES:
			var moved := mini(quantity, Pack.STACK_LIMIT) if durability > 0 else quantity
			var drop := {"x": point.x, "y": point.y, "item": item, "qty": moved}
			if durability > 0:
				var wear := []
				wear.resize(moved)
				wear.fill(durability)
				drop.durabilities = wear
			data.drops[next_id("d")] = drop
			quantity -= moved
		if quantity == 0:
			stock.erase(key)
		else:
			stock[key] = quantity

func _retry_siege_loot() -> void:
	var pending: Dictionary = data.get("siege_loot", {})
	for id: String in pending.keys():
		if data.drops.size() >= MAX_GROUND_PILES:
			return
		var parcel: Dictionary = pending[id]
		_scatter_siege_stock(position(parcel), parcel.stock)
		if parcel.stock.is_empty():
			pending.erase(id)

func _attack_path_clear(origin: Vector2, target: Vector2, building_id: String, ranged: bool) -> bool:
	# Cell centers are integers. Walk the ray through the boundaries at half-integer coordinates.
	var start := origin + Vector2.ONE * 0.5
	var delta := target - origin
	var cell := Vector2i(start.floor())
	var step := Vector2i(delta.sign())
	var boundary := Vector2(cell) + Vector2(maxi(0, step.x), maxi(0, step.y))
	var interval := Vector2(1.0 / absf(delta.x) if step.x else INF, 1.0 / absf(delta.y) if step.y else INF)
	var next := Vector2((boundary.x - start.x) / delta.x if step.x else INF,
		(boundary.y - start.y) / delta.y if step.y else INF)
	while minf(next.x, next.y) < 1.0:
		if not _attack_cell_clear(cell, building_id, ranged):
			return false
		if is_equal_approx(next.x, next.y):
			var horizontal := cell + Vector2i(step.x, 0)
			var vertical := cell + Vector2i(0, step.y)
			if not _attack_cell_clear(horizontal, building_id, ranged) or not _attack_cell_clear(vertical, building_id, ranged):
				return false
			cell += step
			next += interval
		elif next.x < next.y:
			cell.x += step.x
			next.x += interval.x
		else:
			cell.y += step.y
			next.y += interval.y
	return _attack_cell_clear(cell, building_id, ranged) and _attack_cell_clear(Vector2i((target + Vector2.ONE * 0.5).floor()), building_id, ranged)

func can_shoot(origin: Vector2, target: Vector2, fort := "") -> bool:
	return _attack_path_clear(origin, target, fort, true)

func fort_cover(actor: Dictionary) -> float:
	var building: Dictionary = data.buildings.get(actor.get("fort_stand", ""), {})
	return 1.0 if building.is_empty() else Fortifications.below_damage(building)

func _attack_cell_clear(cell: Vector2i, building_id: String, ranged: bool) -> bool:
	if not building_id.is_empty() and footprint.get(cell) == building_id:
		return true
	return can_move(Vector2(cell), ranged or ice.is_frozen(cell))

func _bow_hit(player: Dictionary, direction: Vector2, target_id: String) -> String:
	var origin := position(player)
	if target_id.is_empty():
		target_id = _bow_target(origin, direction.normalized())
	var target := _bow_actor(target_id)
	if target.is_empty():
		return "miss"
	var offset := position(target) - origin
	if offset.length_squared() > Items.BOW_REACH * Items.BOW_REACH:
		return "miss"
	if offset.length_squared() > 0.0064 and direction.normalized().dot(offset.normalized()) <= BOW_TARGET_AIM_DOT:
		return "miss"
	if not _attack_path_clear(origin, position(target), str(player.get("fort_stand", "")), true):
		return "miss"
	if data.bandits.has(target_id):
		var power := Items.BOW_DAMAGE * Raids.Engines.factor(target.get("variant", ""), "bow", true)
		traps.light_with_arrow(origin, position(target))
		return _hit_bandit(player, target_id, strike_damage(player, power), origin, true, "bow")
	return _hit_animal(player, target_id, strike_damage(player, Items.BOW_DAMAGE), origin)

## An arrow shot at tar burns, so that one good shot sets the whole patch on fire.
func _light_tar(player: Dictionary, direction: Vector2, target_id: String) -> String:
	var origin := position(player)
	var target := position(data.buildings[target_id])
	var offset := target - origin
	if offset.length() > Items.BOW_REACH or not _attack_path_clear(origin, target, target_id, true) \
			or (offset.length() > 0.08 and direction.normalized().dot(offset.normalized()) <= BOW_TARGET_AIM_DOT):
		return "miss"
	return "tar_lit" if traps.light_with_arrow(origin, target) else "tar_burns"

func _bow_target(origin: Vector2, direction: Vector2) -> String:
	var candidates: Array = data.bandits.keys() + wildlife.nearby(origin, Items.BOW_REACH)
	var nearest := Items.BOW_REACH
	var result := ""
	for candidate: String in candidates:
		var target := _bow_actor(candidate)
		if target.is_empty():
			continue
		var offset := position(target) - origin
		var projection := offset.dot(direction)
		if projection >= 0.0 and projection < nearest and absf(offset.cross(direction)) <= BOW_UNTARGETED_WIDTH:
			result = candidate
			nearest = projection
	return result

func _bow_actor(id: String) -> Dictionary:
	if data.bandits.has(id):
		return data.bandits[id] if float(data.bandits[id].health) > 0.0 else {}
	var animal: Dictionary = data.animals.get(id, {})
	return animal if not animal.is_empty() and wildlife.visible(animal) else {}

func _melee_hit(player: Dictionary, direction: Vector2, target_id: String, tool: String) -> String:
	if not target_id.is_empty():
		if data.bandits.has(target_id):
			return attack_bandit(player, target_id, direction, tool)
		if data.players.has(target_id):
			return "miss"
		return attack_wildlife(player, target_id, direction, tool)
	var attacker := position(player)
	var closest := MELEE_REACH
	var target := ""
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
	for animal in wildlife.nearby(attacker, MELEE_REACH):
		var record: Dictionary = data.animals[animal]
		var distance := position(record).distance_to(attacker)
		if distance <= closest and in_melee_range(attacker, position(record), direction):
			closest = distance
			target = animal
	return "miss" if target.is_empty() else attack_wildlife(player, target, direction, tool)

func damage_player(id: String, damage: float) -> String:
	if not intents.has(id) or fallen.has(id) or clock < float(intents[id].get("grace_until", 0.0)) or _dash_direction(intents[id]) != Vector2.ZERO:
		return "miss"
	var victim: Dictionary = data.players[id]
	combat_until[id] = clock + COMBAT_DISPLAY_TIME
	var blocked := active_block(id)
	if blocked:
		var shield := equipped_item(victim) == "iron_shield"
		var damage_fraction := 0.15 if shield else 0.25
		if shield:
			Pack.wear_weapon(victim.bag, int(victim.equipped))
		damage = maxf(1.0, floorf(damage * damage_fraction))
		victim.stamina = maxf(0.0, float(victim.stamina) - 15.0)
	damage = maxf(minf(damage, 1.0), damage * Gear.exposure(victim))
	damage = Services.defended_damage(self, settlement_owner(id), victim, damage)
	var intent: Dictionary = intents[id]
	intent.combat_hits = int(intent.get("combat_hits", 0)) + 1
	if _apply_player_damage(id, victim, damage):
		return "fallen" if fallen.has(id) else "defeated"
	return "blocked" if blocked else "hit"

## True when the hero falls or dies.
func _apply_player_damage(id: String, player: Dictionary, damage: float) -> bool:
	if fallen.has(id):
		return false
	var health := float(player.health)
	player.health = maxf(0.0, health - damage)
	_adjust_morale(player, -(health - float(player.health)) * MORALE_PER_DAMAGE)
	if float(player.health) > 0.0:
		return false
	if not fallen.fall(self, id):
		respawn(id, player)
	return true

func _adjust_morale(player: Dictionary, amount: float) -> void:
	player.morale = clampf(float(player.get("morale", Services.DEFAULT_MORALE)) + amount, 0.0, 100.0)

func in_melee_range(origin: Vector2, target: Vector2, direction: Vector2) -> bool:
	var offset := target - origin
	var distance := offset.length()
	return distance <= MELEE_REACH and (distance < 0.08 or direction.normalized().dot(offset.normalized()) > 0.40) \
		and can_move(origin + offset * 0.5, ice.is_frozen(Vector2i((origin + offset * 0.5).round())))

func attack_wildlife(actor: Dictionary, animal_id: String, direction: Vector2, tool: String) -> String:
	var record: Dictionary = data.animals.get(animal_id, {})
	var origin := position(actor)
	if record.is_empty() or not wildlife.visible(record) or not in_melee_range(origin, position(record), direction):
		return "miss"
	return _hit_animal(actor, animal_id, strike_damage(actor, Items.melee_damage(tool)), origin)

func _hit_animal(actor: Dictionary, animal_id: String, damage: float, origin: Vector2) -> String:
	var result: String = wildlife.hit(animal_id, damage, origin)
	if result == "animal_hit":
		combat_until[animal_id] = clock + COMBAT_DISPLAY_TIME
	elif result == "animal_killed":
		_grant_kill(actor, Heroes.XP.bear if animal_id == Wildlife.DenBear.ID else Heroes.XP.animal)
	return result

func attack_bandit(actor: Dictionary, bandit_id: String, direction: Vector2, tool: String) -> String:
	var bandit: Dictionary = data.bandits.get(bandit_id, {})
	var origin := position(actor)
	if bandit.is_empty() or float(bandit.health) <= 0.0 or not in_melee_range(origin, position(bandit), direction):
		return "miss"
	var power := Items.melee_damage(tool) * Raids.Engines.factor(bandit.get("variant", ""), Items.base_item(tool))
	return _hit_bandit(actor, bandit_id, strike_damage(actor, power), origin, false, Items.base_item(tool))

func _hit_bandit(actor: Dictionary, bandit_id: String, damage: float, origin: Vector2, ranged := false, weapon := "") -> String:
	var variant := str(data.bandits[bandit_id].get("variant", ""))
	var camp: bool = data.bandits[bandit_id].has("camp_id")
	var result: String = rescue.hit(bandit_id, damage, origin, ranged) if camp \
		else raid.hit(bandit_id, damage, origin, ranged, weapon, "hero")
	if result in ["bandit_hit", "bandit_blocked"]:
		combat_until[bandit_id] = clock + COMBAT_DISPLAY_TIME
	elif result == "bandit_defeated":
		var kind := "leader" if Raids.Bosses.is_boss(variant) else ("brute" if variant in ["brute", "enforcer", "shieldman", "elshibek"] else "warrior")
		var engine: bool = Raids.Engines.is_engine(variant)
		_grant_kill(actor, Heroes.XP["engine" if engine else kind], not camp)
		if engine:
			return "engine_broken"
		if variant == rescue.Elshibek.VARIANT:
			return "elshibek_beaten"
	return "engine_hit" if result == "bandit_hit" and Raids.Engines.is_engine(variant) else result

## The flood takes a raider. The hero who let the water loose gets the experience.
func flood_hit(slayer: String, bandit_id: String, damage: float) -> void:
	var where := position(data.bandits[bandit_id])
	if data.players.has(slayer) and slayer in sessions.values():
		_hit_bandit(data.players[slayer], bandit_id, damage, where, true)
	else:
		(rescue if data.bandits[bandit_id].has("camp_id") else raid).hit(bandit_id, damage, where, true)

func respawn(id: String, player: Dictionary) -> void:
	RaidStats.defender(data.first_raid, "%s/%d" % [id, int(player.get("respawns", 0))],
		{"owner": settlement_owner(id)}, true)
	fallen.forget(id)
	prologue.forget(id)
	player.erase("fort_climb")
	player.erase("fort_stand")
	player.erase("fort_height")
	player.erase("asleep")
	player.respawn_dropped_bag = _drop_death_pack(id, player)
	player.equipped = 0
	var owner := settlement_owner(id)
	var anchor: Dictionary = data.settlements.get(owner, {"x": player.spawn_x, "y": player.spawn_y})
	var center := position(anchor)
	var home: Dictionary = data.buildings.get(player.get("home_building", ""), {})
	if Homes.is_house(home) and home.owner == owner and home.get("keeper", "") == id and float(home.progress) >= 100.0:
		center = Vector2(entrance_of(home))
	var point := _clear_standing_cell(Vector2i(center.round()), Vector2i(int(player.spawn_x), int(player.spawn_y)))
	player.x = point.x
	player.y = point.y
	player.health = Heroes.max_health(player)
	player.stamina = 65.0
	player.warmth = Services.DEFAULT_WARMTH
	player.hygiene = Services.DEFAULT_HYGIENE
	player.satiety = StationWork.MAX_SATIETY
	player.respawns = int(player.respawns) + 1
	intents[id].merge({"grace_until": clock + 5.0, "input_until": 0.0}, true)
	intents[id].erase("work_on")
	intents[id].erase("bow_draw")
	intents[id].erase("snow")
	intents[id].erase("dash")
	intents[id].erase("shove")
	intents[id].erase("plunged_until")
	combat_until.erase(id)

func _drop_death_pack(id: String, player: Dictionary) -> bool:
	var garment := str(player.get("clothing", ""))
	if garment.is_empty() and player.gear.is_empty() and not player.bag.any(func(slot: Dictionary) -> bool: return not slot.is_empty()):
		return false
	var point := position(player)
	data.death_packs[next_id("d")] = {"x": point.x, "y": point.y, "bag": player.bag, "clothing": garment, "gear": player.gear, "owner": id}
	player.bag = Pack.new_bag()
	player.clothing = ""
	_change_gear(player, {})
	return true

func refresh_spatial() -> void:
	refresh_still()
	refresh_moving()

## Buildings, drops and deposits. They may lag behind the people by a part of a second.
func refresh_still() -> void:
	_still.clear()
	for kind: String in ["buildings", "settlements", "drops"]:
		for id: String in data[kind]:
			index_snapshot(_still, kind, id, data[kind][id])
	for id: String in data.death_packs:
		var pack: Dictionary = data.death_packs[id]
		var owner: String = pack.get("owner", "")
		index_snapshot(_still, "drops", id, {"x": pack.x, "y": pack.y, "item": "death_backpack", "qty": 1,
			"owner": owner, "owner_name": data.players.get(owner, {}).get("name", "")})
	if _deposits_known != data.deposits.size():
		_deposits_known = data.deposits.size()
		_deposit_keys.clear()
		for key: String in data.deposits:
			var cell := Vector2i(position(data.deposits[key]))
			var chunk: Vector2i = world.chunk_coord(cell)
			if not _deposit_keys.has(chunk):
				_deposit_keys[chunk] = []
			_deposit_keys[chunk].append([key, cell])

## People and animals, whose places every snapshot tells anew.
func refresh_moving() -> void:
	spatial.clear()
	for id: String in combat_until.keys():
		if float(combat_until[id]) <= clock:
			combat_until.erase(id)
	for id in sessions.values():
		var player: Dictionary = data.players[id]
		var record := player.duplicate(false)
		record.erase("credential")
		record.erase("team")
		record.erase("bag")
		record.erase("equipped")
		record.erase("starter_stone")
		record.erase("shorts")
		record.erase("asleep")
		if intents[id].get("fresh", false):
			record.fresh = true
		record.erase("starter_stone_refill_at")
		var item := equipped_item(player)
		record.held_item = item if item in Items.TOOLS else ""
		record.working = intents[id].get("work_on", "")
		record.running = bool(intents[id].get("running", false))
		record.swimming = is_swimming(player)
		record.snow = snow_stage(id)
		if fallen.has(id):
			record.fallen = fallen.public(id)
		var friend := fallen.helped_by(id)
		if not friend.is_empty():
			record.lifting = friend
		var labor := river.labor(self, id)
		if not labor.is_empty():
			record.river_work = labor
		var digging := trenches.public(self, id)
		if not digging.is_empty():
			record.digging = digging
		record.combat_hits = int(intents[id].get("combat_hits", 0))
		record.swing = clock < float(intents[id].get("swing_until", 0.0))
		record.block = active_block(id)
		record.crouch = is_crouching(id)
		if intents[id].has("skill"):
			record.skill = intents[id].skill
		index_snapshot(spatial, "players", id, record)
	for kind: String in ["npcs", "animals", "captives"]:
		for id: String in data[kind]:
			var record: Dictionary = data[kind][id]
			if kind == "animals" and not Wildlife.visible(record):
				continue
			if kind == "npcs":
				if Workers.Routine.is_indoors(record):
					continue
				record = spatial_npc(record)
				if snowbound.has(id):
					record.snow = snow_stage(id)
				var digging: Dictionary = worker_system.trench_helpers.public(self, worker_system, id)
				if not digging.is_empty():
					record.digging = digging
			if kind == "captives":
				record = rescue.public_captive(record)
			index_snapshot(spatial, kind, id, record)
	for id: String in data.refugees:
		index_snapshot(spatial, "npcs", id, Newcomers.public(data.refugees[id], data.newcomers.get("leaving", false)))
	for id: String in data.bandits:
		var bandit: Dictionary = data.bandits[id]
		if float(bandit.health) <= 0.0 and not rescue.Elshibek.rests(bandit):
			continue
		var public_bandit := {"raid_id": bandit.get("raid_id", ""), "camp_id": bandit.get("camp_id", ""),
			"variant": bandit.get("variant", ""), "x": bandit.x, "y": bandit.y,
			"health": bandit.health, "max_health": bandit.max_health, "state": bandit.state,
			"facing_x": bandit.get("facing_x", 0.0), "facing_y": bandit.get("facing_y", 0.0),
			"held_item": bandit.get("held_item", "stone_knife"), "swing_until": bandit.get("swing_until", 0.0)}
		if bandit.has("cast"):
			public_bandit.cast = bandit.cast
		if bandit.has("aim"):
			public_bandit.aim = float(bandit.aim.wind)
		if clock - float(bandit.get("blocked_at", -INF)) < Raids.Warriors.BLOCK_SHOWN:
			public_bandit.blocked = true
		if clock < float(bandit.get("frenzy_until", 0.0)) or Raids.Tactics.enraged(bandit):
			public_bandit.frenzy = true
		if bandit.has("climb_wall"):
			public_bandit.climb_wall = bandit.climb_wall
			public_bandit.climb_until = bandit.climb_until
		if bandit.has("held_by"):
			public_bandit.held = bandit.held_by
		if bandit.has("ablaze_until"):
			public_bandit.ablaze = true
		if snowbound.has(id):
			public_bandit.snow = snow_stage(id)
		index_snapshot(spatial, "bandits", id, public_bandit)

func index_snapshot(index: Dictionary, kind: String, id: String, record: Dictionary) -> void:
	var chunk: Vector2i = world.chunk_coord(Vector2i(position(record)))
	if not index.has(chunk):
		index[chunk] = []
	if combat_until.has(id):
		record = record.duplicate(false)
		record.combat_until = combat_until[id]
	index[chunk].append([kind, id, record])

func _survey_snapshot(id: String, player: Dictionary, owner: String) -> Dictionary:
	var center := Vector2i(position(player).round())
	var sight: Array[Vector3i] = []
	if float(player.get("health", 0.0)) > 0.0 or fallen.has(id):
		sight.append(Vector3i(center.x, center.y, Fog.PLAYER_RADIUS))
	for resident: Dictionary in data.npcs.values():
		if resident.owner != owner or not resident.get("arrived", true) or Workers.Routine.is_indoors(resident) \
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

## People of a settlement without its fighters, also those who are still on the way.
func population(owner: String) -> int:
	return data.npcs.values().filter(func(npc: Dictionary) -> bool: return npc.owner == owner and not npc.has("fighter")).size()

## How many people live in each house.
func beds_taken() -> Dictionary:
	var taken := {}
	for npc: Dictionary in data.npcs.values():
		var home := str(npc.get("home", ""))
		taken[home] = int(taken.get(home, 0)) + 1
	return taken

func _clan_summary(owner: String) -> Dictionary:
	var clan := clan_of(owner)
	if clan.is_empty():
		return {}
	var repelled := int(data.raids_repelled.get(owner, 0))
	return {"id": clan, "repelled": repelled, "fighters": fighter_ids(owner).size(), "limit": fighter_capacity(owner)}

## What the player `id` learns about the world. Everyone shares one village, so snapshots made one after another
## can take the same `shared` dictionary and describe each building only once.
func snapshot(id: String, shared := {}) -> Dictionary:
	var views: Dictionary = shared.get_or_add("views", {})
	var stocks: Dictionary = shared.get_or_add("stocks", {})
	var ledger: Dictionary = shared.get_or_add("ledger", {})
	yards.refresh(data.buildings, _landmark_cells)
	var player: Dictionary = data.players[id]
	var owner := settlement_owner(id)
	var point := position(player)
	var start: Vector2i = world.chunk_coord(Vector2i(point) - Vector2i.ONE * SNAPSHOT_RANGE)
	var end: Vector2i = world.chunk_coord(Vector2i(point) + Vector2i.ONE * SNAPSHOT_RANGE)
	var fog := _survey_snapshot(id, player, owner)
	var sight: Array = fog.sight
	var explored: Dictionary = fog.explored
	var settlements := {}
	for sid: String in data.settlements:
		var settlement: Dictionary = data.settlements[sid]
		if sid == owner or Fog.has_explored(Vector2i(position(settlement).round()), explored):
			settlements[sid] = settlement
	var status := building_counts(owner)
	var center := altar_id(owner, point)
	var book := {"available": false, "clock": clock, "residents": {}, "sites": {}}
	if not center.is_empty():
		var entrance := entrance_of(data.buildings[center])
		book.altar = entrance
		book.available = near_ledger(player, entrance)
		book.post = not Village.hall(self).is_empty()
	var result := {
		"game_over": GameOver.record(self), "game_time": clock, "calendar_time": calendar_time(), "players": {}, "npcs": {}, "buildings": {}, "deposits": {}, "drops": {}, "animals": {},
		"bandits": {}, "raid": raid.summary(), "clans": data.clans, "clan": _clan_summary(owner), "winter": Winter.summary(self, owner),
		"raid_reward": RaidRewards.offer(self, owner), "raid_report": data.get("td_reports", {}).get(owner, {}),
		"construction_discount": RaidRewards.rank(data, owner, "build_price") / 100.0,
		"captives": {}, "camps": rescue.overview(point), "fog": fog,
		"sound_events": nearby_world_sounds(point),
		"settlements": {}, "known_settlements": settlements,
		"inventory": Pack.summary(player.bag), "bag": player.bag.duplicate(true), "equipped": int(player.equipped),
		"clothing": player.clothing,
		"stock": Items.empty_stock(), "stations": {}, "craft_stations": {}, "storages": {}, "residents": {}, "resident_inventories": {}, "map_marks": {},
		"completed": status.completed, "build_counts": status.counts, "own_houses": int(not Homes.house_of(self, id).is_empty()),
		"available_materials": available_materials(owner, player),
		"delivered": 0, "population": 0, "own_settlement": data.settlements.get(owner, {}), "settlement_owner": owner,
		"center_rebuild_required": center_rebuild_required(owner), "center_rebuild_placed": center_rebuild_placed(owner),
		"resident_book": book, "manual_work": intents[id].get("work_on", ""),
	}
	result.skill_ready = intents[id].get("skill_ready", {}).duplicate()
	result.input = _input_summary(id, player)
	var cracks := ice.visible(point, SNAPSHOT_RANGE * 0.5)
	for cell: Vector2i in cracks.keys():
		if not Fog.is_in_sight(cell, sight):
			cracks.erase(cell)
	if not cracks.is_empty():
		result.ice = cracks
	if world.has_trenches():
		result.trenches = world.trench_list()
	if not trenches.plan_list().is_empty():
		result.trench_plan = trenches.plan_list()
	if not river.plan.is_empty():
		result.river = river.public(self)
	_tell(result, "strikes", storms.visible_strikes(point))
	_tell(result, "friends", _friends_of(id))
	_tell(result, "slain", nearby_slain(point))
	_tell(result, "fallen", fallen.overview(self))
	_tell(result, "needs", _player_needs(player, Calendar.is_night(result.calendar_time) or Winter.is_harsh(self), true))
	_tell(result, "sites", Sites.known(self, explored, sight))
	result.places = Places.known(self, func(cell: Vector2i) -> bool: return Fog.is_in_sight(cell, sight))
	result.boons = data.get("boons", {})
	_tell(result, "village", Village.known(self, func(cell: Vector2i) -> bool: return Fog.is_in_sight(cell, sight)))
	_tell(result, "shrines", rescue.spirits.overview(self, point, rescue.CAMP_MARK_RANGE))
	_tell(result, "events", map_events.overview())
	_tell(result, "refugees", newcomers.overview())
	if newcomers.repair_share(owner) < 1.0:
		result.repair_share = newcomers.repair_share(owner)
	var draw := _active_bow_draw(player, intents[id])
	if not draw.is_empty():
		result.bow_draw = {"id": draw.id, "ready_at": draw.ready_at}
	var shorts := Prologue.drop(player)
	if not shorts.is_empty():
		result.drops[Prologue.DROP_ID] = shorts
	for item: String in STARTER_OFFSETS:
		var drop := starter_drop(player, item)
		if not drop.is_empty() and Fog.is_in_sight(Vector2i(position(drop).round()), sight):
			result.drops["starter_" + item] = drop
	for x in range(start.x, end.x + 1):
		for y in range(start.y, end.y + 1):
			var chunk := Vector2i(x, y)
			# The fog is kept by the same chunks, so there is nothing to look for in an unknown one.
			if explored.has(chunk):
				var seen: PackedByteArray = explored[chunk]
				for source: Array in _deposit_keys.get(chunk, []):
					var place: Vector2i = source[1]
					if Vector2(place).distance_squared_to(point) > SNAPSHOT_RANGE * SNAPSHOT_RANGE or not Fog.is_marked(seen, place - chunk * Fog.SIDE):
						continue
					var deposit: Dictionary = data.deposits.get(source[0], {})
					if not deposit.is_empty() and (int(deposit.left) != 0 or not resource_ready(place, deposit)):
						result.deposits[source[0]] = deposit
			for entry: Array in _still.get(chunk, []) + spatial.get(chunk, []):
				var kind: String = entry[0]
				if kind == "buildings" and not data.buildings.has(entry[1]):
					continue
				var record: Dictionary = entry[2]
				var location := position(record)
				if location.distance_squared_to(point) > SNAPSHOT_RANGE * SNAPSHOT_RANGE:
					continue
				var cell := Vector2i(location.round())
				if kind in Fog.MOVING_GROUPS:
					if (kind != "players" or entry[1] != id) and not Fog.is_in_sight(cell, sight):
						continue
				elif (kind != "buildings" or record.owner != owner) and not Fog.has_explored(cell, explored):
					continue
				if kind == "buildings":
					if not views.has(entry[1]):
						record = record.duplicate(false)
						if not yards.plan.get(entry[1], []).is_empty():
							record.yard = yards.plan[entry[1]]
						if record.owner == owner and not Homes.is_house(record):
							record.stock = Items.stock_totals(record.stock)
						else:
							record.erase("stock")
						if record.has("keeper"):
							record.keeper_name = data.players.get(record.keeper, {}).get("name", "")
						views[entry[1]] = record
					record = views[entry[1]]
				result[kind][entry[1]] = record
	var near_kinds := {}
	for bid in by_owner.get(owner, []):
		var building: Dictionary = data.buildings[bid]
		# Most of a village is fences, and there is nothing to tell about them away from the ledger.
		if not book.available and not _is_told(building.type):
			continue
		var capacity := resident_storage_capacity(building)
		if building.type in STATION_KINDS and point.distance_squared_to(position(building)) <= STATION_SEARCH * STATION_SEARCH:
			near_kinds[building.type] = true
		var private := Homes.is_house(building)
		if capacity <= 0 and not private and not book.available and building.type != "warning_sign" and not Pack.is_workstation(building.type):
			continue
		# Only the keeper learns what lies in a house.
		var opens: bool = private and (building.get("keeper", "") == id or (str(building.get("keeper", "")).is_empty() and result.own_houses == 0))
		if not stocks.has(bid):
			stocks[bid] = Items.stock_totals(building.stock)
		var stock: Dictionary = stocks[bid] if not private or opens else {}
		if Pack.is_workstation(building.type) and not reachable_station(owner, player, bid).is_empty():
			result.craft_stations[bid] = {"type": building.type, "crop": building.get("crop", {})}
		if building.type == "warning_sign" and float(building.progress) >= 100.0 and building.get("marked", true):
			result.map_marks[bid] = {"x": building.x, "y": building.y, "type": building.type, "marked": true}
		if book.available:
			if not ledger.has(bid):
				var entry := entrance_of(building)
				ledger[bid] = {"type": building.type, "x": building.x, "y": building.y, "progress": building.progress,
					"entry_x": entry.x, "entry_y": entry.y, "capacity": capacity, "stock": {} if private else stock}
			book.sites[bid] = ledger[bid]
		if opens:
			capacity = storage_capacity(building)
		if capacity > 0:
			result.storages[bid] = {"type": building.type, "stock": stock, "near": near_entrance(player, building),
				"capacity": capacity, "unlimited": capacity == UNLIMITED_STOCK_CAPACITY, "progress": building.progress}
			if result.storages[bid].near and building.type in UNLIMITED_STORAGE_TYPES and float(building.progress) >= 100.0:
				var next_uses := Items.next_stock_uses(building.stock)
				if not next_uses.is_empty():
					result.storages[bid].next_uses = next_uses
			if not private:
				for kind: String in stock:
					result.stock[kind] += int(stock[kind])
	for kind: String in STATION_KINDS:
		if not near_kinds.has(kind):
			continue
		var station := station_near(owner, player, kind)
		if not station.is_empty():
			result.stations[kind] = {"id": station, "crop": data.buildings[station].get("crop", {})}
	for nid in data.npcs:
		var npc: Dictionary = data.npcs[nid]
		if npc.owner == owner and npc.get("arrived", true):
			result.residents[nid] = spatial_npc(npc)
			if accessible_resident(owner, npc) and resident_in_reach(player, npc):
				result.resident_inventories[nid] = resident_inventory(npc)
			if npc.has("fighter"):
				continue
			if book.available:
				var record: Dictionary = npc.duplicate(false)
				# The ledger displays material totals. Real slots are published only within reach.
				record.erase("cargo_durabilities")
				record.erase("bag_cargo")
				record.erase("cargo_delivery")
				var supplies := []
				var totals := Pack.summary(npc.get("bag", []))
				for item: String in totals:
					if int(totals[item]) > 0:
						supplies.append({"item": item, "qty": totals[item]})
				record.bag = supplies
				book.residents[nid] = record
			result.population += 1
			result.delivered += int(npc.delivered)
	return result

## Whether a player needs to know about buildings of this kind wherever the player is.
func _is_told(kind: String) -> bool:
	if not _told_kinds.has(kind):
		_told_kinds[kind] = kind in STATION_KINDS or kind in UNLIMITED_STORAGE_TYPES or kind in [Homes.HOUSE, "warning_sign"] or Pack.is_workstation(kind)
	return _told_kinds[kind]

## Leaves out what has nothing to tell, so that the network does not carry empty fields.
static func _tell(result: Dictionary, field: String, value: Variant) -> void:
	if not value.is_empty():
		result[field] = value

## Everyone plays on one team, so the map shows the other players wherever they are.
func _friends_of(id: String) -> Dictionary:
	var friends := {}
	for other: String in sessions.values():
		if other != id:
			var friend: Dictionary = data.players[other]
			friends[other] = {"name": friend.name, "x": snappedf(friend.x, 0.1), "y": snappedf(friend.y, 0.1)}
	return friends

func resident_inventory(npc: Dictionary) -> Dictionary:
	var bag: Variant = npc.get("bag")
	return {"bag": bag.duplicate(true) if Pack.valid(bag) else Pack.new_bag(),
		"name": npc.get("name", ""), "health": npc.get("health", 100.0), "max_health": npc.get("max_health", 100.0),
		"role": npc.get("role", "idle"), "state": npc.get("state", "idle"), "job_status": npc.get("job_status", "idle"),
		"tool": npc.get("tool", ""), "tool_durability": resident_tool_durability(npc), "clothing": npc.get("clothing", "")}

func spatial_npc(npc: Dictionary) -> Dictionary:
	var public := {}
	for field in ["owner", "name", "x", "y", "health", "max_health", "role", "state", "job_status", "carried", "worked", "delivered",
			"home", "tool", "clothing", "working", "swing", "fighter", "craft", "look", "fort_height", "fort_stand", "fort_order"]:
		if npc.has(field):
			public[field] = npc[field]
	if npc.has("fighter"):
		public.tool = Clans.FIGHTERS[npc.fighter].weapon
	var job_status: String = npc.get("job_status", "")
	# A pending unload uses "moving" while following its delivery route.
	if job_status in ["delivering", "unloading"] or (job_status == "moving" and npc.get("cargo_delivery", false)):
		var cargo := Workers.ResidentJobs.amount(npc.get("cargo", {}))
		if cargo > 0:
			public.carried = int(public.get("carried", 0)) + cargo
	var state: String = npc.get("state", "")
	var assisting: bool = state == "auto_build" or npc.get("task", {}).get("kind") == "build_assist"
	if state in ["build", "repair"] or (assisting and npc.get("working", false)):
		public.building_work = true
	Workers.Routine.show(npc, public)
	return public

static func position(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))

static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]

static func safe_cell(cell: Vector2i) -> bool:
	return absi(cell.x) <= 20000 and absi(cell.y) <= 20000
