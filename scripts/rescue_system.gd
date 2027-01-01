extends RefCounted

const Rules = preload("res://scripts/raid_rules.gd")
const Raid = preload("res://scripts/raid_system.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Places = preload("res://scripts/rare_places.gd")
const Spirits = preload("res://scripts/shrine_spirits.gd")
const Village = preload("res://scripts/lost_village.gd")
const Elshibek = preload("res://scripts/elshibek.gd")
const Finishers = preload("res://scripts/finishers.gd")
## The first captive waits from the first day, then one more may appear every so many days.
const CAPTIVE_DAYS := 4
## Worlds without the field `captive_days` counted by ten.
const OLD_CAPTIVE_DAYS := 10
const CAPTIVE_WALK := 60
const CAPTIVE_RETRY := 60.0
## Camps without captives: how many stand near the start and far from it, and how long the walk there may be.
const NEAR_CAMPS := 2
const FAR_CAMPS := 4
const FAR_WALK := 90
const FAR_SPACING := 20.0
const CAMP_SPACING := 10.0
const SITE_SPACING := 8.0
const ORIGIN_SPACING := 10.0
const START_BUFFER := 9.0
const START_DISTANCE := 11
const MAX_START_WALK := 36
const CAMP_MARK_RANGE := 40.0
const CAMP_ACTIVE_RANGE := 24.0
const CAMP_LEASH := 9.0
const ALERT_RANGE := 6.5
const FIRE_OFFSETS: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
## What a chest may hold, with the smallest and the largest amount. A far camp keeps more of the valuable things.
const CHEST_COMMON := {
	"wood": [6, 12], "stone": [5, 10], "firewood": [4, 8], "plank": [3, 6], "rope": [2, 4], "cloth": [1, 3], "seeds": [2, 4],
}
const CHEST_VALUABLE := {
	"nails": [4, 8], "iron_ore": [3, 6], "iron_ingot": [1, 3], "leather": [1, 3], "metal_parts": [1, 2],
	"bandage": [1, 3], "remedy": [1, 2], "camp_meal": [2, 4],
}
const COMMON_KINDS := 3
const VALUABLE_KINDS := {"near": 1, "far": 3, "caravan": 4}
## A caravan carries more of everything and one piece of iron armour.
const CARAVAN_SHARE := 2
const CARAVAN_ARMOR := ["iron_helmet", "iron_pauldrons", "iron_armor", "iron_gloves", "iron_greaves", "iron_boots"]
const RESCUE_NAMES := ["Ивена", "Твердис", "Снежа", "Рудан", "Береслава", "Градомир", "Ясена", "Лавр"]
const ENEMIES := {
	"sentry": {"health": 34.0, "damage": 6.0, "weapon": "stone_knife"},
	"enforcer": {"health": 52.0, "damage": 11.0, "weapon": "stone_sword"},
	Elshibek.VARIANT: Elshibek.KIND,
}
const WAITING_FEEDBACK := {
	"found_first": "rescue_found_first", "needs_home": "rescue_needs_home",
	"beds": "rescue_beds", "no_path": "rescue_no_path",
}

var _simulation: WeakRef
var _elapsed := 0.0
var _followup_at := 0.0
var _search_at := 0.0
# One look at the land serves everything that is placed at one time.
var _surveys := {}
var spirits := Spirits.new()
var _formation := Raid.Formation.new()

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	for key in ["rescue_camps", "captives", "rescue_origins"]:
		if not sim.data.get(key) is Dictionary:
			sim.data[key] = {}
	if not sim.data.has("captive_round"):
		_adopt_older_camps(sim)
	elif int(sim.data.captive_round) > 0 and not sim.data.has("captive_days"):
		@warning_ignore("integer_division")
		sim.data.captive_round = int(sim.data.captive_round) * OLD_CAPTIVE_DAYS / CAPTIVE_DAYS
	sim.data.captive_days = CAPTIVE_DAYS

## Older worlds held two captives in every camp. The one nearest to the village stays, the other camps get a chest instead.
func _adopt_older_camps(sim: RefCounted) -> void:
	sim.data.captive_round = -1
	if sim.data.rescue_camps.is_empty():
		return
	sim.data.captive_round = captive_round(sim)
	var home := Vector2(_home(sim))
	var kept := ""
	for id: String in held(sim):
		if kept.is_empty() or home.distance_squared_to(point(sim.data.captives[id])) < home.distance_squared_to(point(sim.data.captives[kept])):
			kept = id
	for id: String in held(sim):
		if id != kept:
			sim.data.rescue_camps[sim.data.captives[id].camp_id].captives.erase(id)
			sim.data.captives.erase(id)
	for id: String in sim.data.rescue_camps:
		var camp: Dictionary = sim.data.rescue_camps[id]
		if camp.captives.is_empty() and not camp.guards.is_empty():
			camp.chest = _new_chest(point(camp), "near")
	# The next hero to enter finds the other camps around the start.
	sim.data.rescue_origins.clear()

## Captives nobody has freed yet. Freed people who wait for a home are not among them.
static func held(sim: RefCounted) -> Array:
	return sim.data.captives.keys().filter(func(id: String) -> bool: return sim.data.captives[id].owner.is_empty())

## Counts the days on which a captive appears: 0 from the first day, 1 from the fifth and so on.
static func captive_round(sim: RefCounted) -> int:
	return floori(float(Calendar.minutes(sim.calendar_time())) / Calendar.MINUTES_PER_DAY / CAPTIVE_DAYS)

static func _home(sim: RefCounted) -> Vector2i:
	var altar: String = sim.altar_id(sim.SHARED_OWNER)
	if not altar.is_empty():
		return sim.entrance_of(sim.data.buildings[altar])
	for player: Dictionary in sim.data.players.values():
		return Vector2i(int(player.spawn_x), int(player.spawn_y))
	return sim.world.find_spawn(0)

static func _new_chest(where: Vector2, wealth: String) -> Dictionary:
	return {"x": where.x, "y": where.y, "wealth": wealth, "opened": false}

func ensure_near(origin: Vector2i) -> void:
	var sim: RefCounted = _simulation.get_ref()
	_ensure_camps(sim, origin)
	# After the camps, so that these keep the places they had in older versions.
	Places.settle(self, sim, origin)
	Village.settle(self, sim, origin)
	Elshibek.settle(self, sim, origin)
	_surveys.clear()

func _ensure_camps(sim: RefCounted, origin: Vector2i) -> void:
	var origin_key := "%d:%d" % [origin.x, origin.y]
	for record: Dictionary in sim.data.rescue_origins.values():
		if Vector2(origin).distance_squared_to(point(record)) < ORIGIN_SPACING * ORIGIN_SPACING:
			return
	var depths := _survey(sim, origin, FAR_WALK)
	if int(sim.data.captive_round) < 0:
		_place_captive(sim, origin, depths)
	var near := _sorted_sites(sim, origin, depths, 0, MAX_START_WALK, near_score)
	var far := _sorted_sites(sim, origin, depths, MAX_START_WALK, FAR_WALK, far_score)
	var placed := 0
	for camp: Dictionary in sim.data.rescue_camps.values():
		placed += int(camp.has("chest") and Vector2(origin).distance_to(point(camp)) <= MAX_START_WALK)
	for cell: Vector2i in near:
		if placed >= NEAR_CAMPS:
			break
		if _place_camp(sim, cell, ["sentry", "sentry" if placed % 2 == 0 else "enforcer"], "near", CAMP_SPACING):
			placed += 1
	var distant := 0
	for cell: Vector2i in far:
		if distant >= FAR_CAMPS:
			break
		if _place_camp(sim, cell, ["sentry", "sentry", "enforcer"], "far", FAR_SPACING):
			distant += 1
	sim.data.rescue_origins[origin_key] = {"x": origin.x, "y": origin.y}

## Every cell that can be reached on foot from the origin, with the length of the way.
func _survey(sim: RefCounted, origin: Vector2i, longest: int) -> Dictionary:
	var key := [origin, longest]
	if _surveys.has(key):
		return _surveys[key]
	var depths := {origin: 0}
	var queue: Array[Vector2i] = [origin]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var depth := int(depths[cell])
		if depth >= longest:
			continue
		for offset: Vector2i in World.DIRECTIONS:
			var next := cell + offset
			if not depths.has(next) and open_cell(sim, next):
				depths[next] = depth + 1
				queue.append(next)
	_surveys[key] = depths
	return depths

## Cells farther than `after` steps and no farther than `until`, the best places first.
func _sorted_sites(sim: RefCounted, origin: Vector2i, depths: Dictionary, after: int, until: int, score: Callable) -> Array[Vector2i]:
	var ranked: Array[Array] = []
	for cell: Vector2i in depths:
		var depth := int(depths[cell])
		if depth > after and depth <= until and cell.distance_squared_to(origin) >= START_DISTANCE * START_DISTANCE:
			ranked.append([score.call(cell, depth, int(sim.data.seed)), cell])
	ranked.sort()
	var cells: Array[Vector2i] = []
	for entry in ranked:
		cells.append(entry[1])
	return cells

func _place_captive(sim: RefCounted, origin: Vector2i, depths: Dictionary) -> bool:
	# The first captive is within the power of a hero with stone weapons.
	var crew := ["sentry", "sentry" if captive_round(sim) == 0 else "enforcer"]
	for cell: Vector2i in _sorted_sites(sim, origin, depths, 0, CAPTIVE_WALK, near_score):
		if _is_watched(sim, cell) or not _place_camp(sim, cell, crew, "", CAMP_SPACING):
			continue
		sim.data.captive_round = captive_round(sim)
		return true
	return false

## Nobody sees a camp appear out of thin air. A world that has just begun has no camps yet, so nothing is hidden there.
func _is_watched(sim: RefCounted, cell: Vector2i) -> bool:
	if int(sim.data.captive_round) < 0:
		return false
	for id: String in sim.sessions.values():
		if point(sim.data.players[id]).distance_squared_to(Vector2(cell)) <= Fog.PLAYER_RADIUS * Fog.PLAYER_RADIUS:
			return true
	for npc: Dictionary in sim.data.npcs.values():
		if point(npc).distance_squared_to(Vector2(cell)) <= Fog.RESIDENT_RADIUS * Fog.RESIDENT_RADIUS:
			return true
	return false

func _is_visited(sim: RefCounted, where: Vector2) -> bool:
	return sim.sessions.values().any(func(id: String) -> bool: return point(sim.data.players[id]).distance_to(where) <= CAMP_LEASH)

func _advance_captives(sim: RefCounted) -> void:
	var due := captive_round(sim)
	if due <= int(sim.data.captive_round) or sim.sessions.is_empty() or sim.clock < _search_at:
		return
	if not held(sim).is_empty():
		# There is never more than one, so this turn passes.
		sim.data.captive_round = due
		return
	var home := _home(sim)
	_surveys.clear()
	if not _place_captive(sim, home, _survey(sim, home, CAPTIVE_WALK)):
		_search_at = sim.clock + CAPTIVE_RETRY

func camp_site_open(sim: RefCounted, cell: Vector2i, spacing := CAMP_SPACING) -> bool:
	if not empty_ground(sim, cell):
		return false
	var nearest_start := Vector2i(maxi(0, roundi(float(cell.x) / World.SPAWN_SPACING)),
		maxi(0, roundi(float(cell.y) / World.SPAWN_SPACING))) * World.SPAWN_SPACING
	if cell.distance_squared_to(nearest_start) < START_BUFFER * START_BUFFER:
		return false
	for settlement: Dictionary in sim.data.settlements.values():
		if Placement.within_territory(Placement.territory_centers(settlement), Vector2(cell), sim.TERRITORY + 2.0):
			return false
	for camp: Dictionary in sim.data.rescue_camps.values():
		if point(camp).distance_squared_to(Vector2(cell)) < spacing * spacing:
			return false
	for site: Dictionary in sim.data.get("expedition_sites", {}).values():
		if point(site).distance_squared_to(Vector2(cell)) < SITE_SPACING * SITE_SPACING:
			return false
	return true

## Sets up a camp with a captive, or with a chest when `wealth` is given. Returns false when the place does not fit.
func _place_camp(sim: RefCounted, cell: Vector2i, crew: Array, wealth: String, spacing: float, camp_id := "") -> bool:
	if not camp_site_open(sim, cell, spacing):
		return false
	var steps: Array[Vector2i] = []
	for offset: Vector2i in FIRE_OFFSETS:
		if empty_ground(sim, cell + offset):
			steps.append(cell + offset)
	# The guards need their places and the fire needs one more.
	if steps.size() <= crew.size():
		return false
	if camp_id.is_empty():
		camp_id = "camp_%d_%d" % [cell.x, cell.y]
	var camp := {"x": cell.x, "y": cell.y, "guards": [], "captives": [], "loot_pending": {}}
	if wealth.is_empty():
		var captive_id := camp_id + "_captive_1"
		camp.captives.append(captive_id)
		sim.data.captives[captive_id] = {"x": cell.x, "y": cell.y, "camp_id": camp_id, "owner": "",
			"name": RESCUE_NAMES[posmod(int(sim.data.seed) + captive_round(sim), RESCUE_NAMES.size())]}
		if captive_round(sim) > 0:
			# Whoever comes after the first one knows a craft.
			sim.data.captives[captive_id].craft = sim.Newcomers.next_craft(sim, captive_round(sim))
	else:
		camp.chest = _new_chest(Vector2(cell), wealth)
	for index in crew.size():
		# The first free side is left to the fire.
		_post_guard(sim, camp_id, camp, crew[index], steps[index + 1])
	sim.data.rescue_camps[camp_id] = camp
	return true

func _post_guard(sim: RefCounted, camp_id: String, camp: Dictionary, variant: String, start: Vector2i) -> void:
	var bandit_id := "%s_bandit_%d" % [camp_id, camp.guards.size() + 1]
	var enemy: Dictionary = ENEMIES[variant]
	camp.guards.append(bandit_id)
	sim.data.bandits[bandit_id] = {"raid_id": "", "camp_id": camp_id, "variant": variant,
		"x": start.x, "y": start.y, "base_x": start.x, "base_y": start.y,
		"health": enemy.health, "max_health": enemy.health, "held_item": enemy.weapon,
		"state": "waiting", "attack_at": 0.0, "swing_until": 0.0}

## A caravan of `map_events.gd` is a camp with a rich chest and two carts beside it.
func place_caravan(sim: RefCounted, event_id: String, cell: Vector2i, crew: Array[String], posts: Array[Vector2i]) -> String:
	var camp_id := "camp_" + event_id
	var camp := {"x": cell.x, "y": cell.y, "guards": [], "captives": [], "loot_pending": {}, "caravan": true,
		"chest": _new_chest(Vector2(cell), "caravan")}
	for index in crew.size():
		_post_guard(sim, camp_id, camp, crew[index], posts[index])
	sim.data.rescue_camps[camp_id] = camp
	return camp_id

func remove_camp(sim: RefCounted, id: String) -> void:
	for guard: String in sim.data.rescue_camps.get(id, {}).get("guards", []):
		sim.data.bandits.erase(guard)
		sim.raid.forget_actor_route(guard)
	sim.data.rescue_camps.erase(id)

## The things in a chest depend on the world and the place, so they are the same after a reload.
static func chest_goods(sim: RefCounted, id: String, wealth: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(sim.data.seed), id, "chest"])
	var goods := {}
	for shelf: Array in [[CHEST_COMMON, COMMON_KINDS], [CHEST_VALUABLE, VALUABLE_KINDS[wealth]]]:
		var kinds: Array = shelf[0].keys()
		for _index in int(shelf[1]):
			var item: String = kinds.pop_at(rng.randi_range(0, kinds.size() - 1))
			goods[item] = rng.randi_range(shelf[0][item][0], shelf[0][item][1]) * (CARAVAN_SHARE if wealth == "caravan" else 1)
	if wealth == "caravan":
		goods[CARAVAN_ARMOR[rng.randi_range(0, CARAVAN_ARMOR.size() - 1)]] = 1
	return goods

func open_chest(player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var camp: Dictionary = sim.data.rescue_camps.get(id, {})
	var chest: Dictionary = camp.get("chest", {})
	if chest.is_empty() or chest.opened:
		return "chest_empty"
	if not sim.can_reach_resource(player, Vector2i(point(chest))):
		return "too_far"
	if not camp.guards.is_empty():
		return "captive_guarded"
	var place := str(camp.get("place", ""))
	if place == "shrine" and not camp.get("cleansed", false):
		return "shrine_haunted"
	if place == "den" and Places.DenBear.guards(sim, camp):
		return "bear_guards"
	if not sim.drop_materials(point(chest), chest_goods(sim, id, chest.wealth) if place.is_empty() else Places.goods(sim, place), "chest_" + id):
		return "chest_no_room"
	chest.opened = true
	chest.opened_at = sim.clock
	if place == "den":
		# Even a sleeping bear feels that its bed is pulled away.
		sim.emit_world_sound("gather", point(chest))
		Places.DenBear.wake(sim, point(player))
		return "furs_taken"
	sim.emit_world_sound("gate-open", point(chest))
	if place in ["smithy", "mine"]:
		Places.grant(sim, Places.KINDS[place].boon)
		return "boon_found"
	return "chest_opened"

## An opened chest stays for a day, and goes when no hero is beside it. Then the place is free for a building.
func _clear_looted(sim: RefCounted) -> void:
	for id: String in sim.data.rescue_camps.keys():
		var camp: Dictionary = sim.data.rescue_camps[id]
		if camp.has("chest") and not camp.has("place") and not camp.has("loner") and camp.chest.opened and camp.guards.is_empty() and camp.loot_pending.is_empty() \
				and sim.clock - float(camp.chest.opened_at) >= Calendar.DAY_SECONDS and not _is_visited(sim, point(camp)):
			sim.data.rescue_camps.erase(id)

func hit(id: String, damage: float, attacker_position: Vector2, ranged := false, hand_to_hand := false) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var bandit: Dictionary = sim.data.bandits.get(id, {})
	if bandit.get("camp_id", "").is_empty() or not is_finite(damage) or damage <= 0.0 or not attacker_position.is_finite():
		return "miss"
	var where := point(bandit)
	if float(bandit.health) <= 0.0 or (not ranged and not sim.in_melee_range(attacker_position, where, where - attacker_position)):
		return "miss"
	if damage >= float(bandit.health) and hand_to_hand and Finishers.should_kneel(sim, id, bandit):
		Finishers.kneel(sim, id, bandit)
		return "bandit_kneels"
	bandit.health = maxf(0.0, float(bandit.health) - damage)
	if bandit.health > 0.0:
		return "bandit_hit"
	var camp: Dictionary = sim.data.rescue_camps[bandit.camp_id]
	if bandit.variant == Elshibek.VARIANT:
		Elshibek.beaten(sim, id, bandit, camp)
		return "bandit_defeated"
	var loot := Rules.loot(int(sim.data.seed), id)
	if not sim.drop_materials(where, loot, id):
		camp.loot_pending[id] = {"x": where.x, "y": where.y, "items": loot}
	camp.guards.erase(id)
	sim.mark_slain(id, where)
	sim.data.bandits.erase(id)
	sim.raid.forget_actor_route(id)
	return "bandit_defeated"

func release(owner: String, player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var captive: Dictionary = sim.data.captives.get(id, {})
	if captive.is_empty():
		return "captive_missing"
	if not sim.can_reach_resource(player, Vector2i(point(captive))):
		return "too_far"
	if not captive.owner.is_empty() and captive.owner != owner:
		return "captive_claimed"
	var camp: Dictionary = sim.data.rescue_camps[captive.camp_id]
	if not camp.guards.is_empty():
		return "captive_guarded"
	if captive.owner.is_empty():
		sim.Chronicle.add(sim, sim.hero_id(player), "saved")
	captive.owner = owner
	var result := admit(sim, id, captive)
	return WAITING_FEEDBACK.get(result, result)

func admit(sim: RefCounted, id: String, captive: Dictionary) -> String:
	var person := captive.duplicate()
	person.look = id
	var result: String = sim.accept_rescued_resident(captive.owner, person)
	if result == "rescued":
		sim.data.rescue_camps[captive.camp_id].captives.erase(id)
		sim.data.captives.erase(id)
	return result

func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if sim.clock >= _followup_at:
		_followup_at = sim.clock + 1.0
		for id: String in sim.data.captives.keys():
			var captive: Dictionary = sim.data.captives[id]
			if not captive.owner.is_empty():
				admit(sim, id, captive)
		for camp: Dictionary in sim.data.rescue_camps.values():
			var pending: Dictionary = camp.loot_pending
			for id: String in pending.keys():
				var parcel: Dictionary = pending[id]
				if sim.drop_materials(point(parcel), parcel.items, id):
					pending.erase(id)
		_clear_looted(sim)
		Places.DenBear.tend(sim)
		_advance_captives(sim)
		Village.advance(self, sim)
	_elapsed += minf(maxf(delta, 0.0), Rules.SIM_STEP)
	if _elapsed + 0.000001 < Rules.SIM_STEP:
		return
	_elapsed = maxf(0.0, _elapsed - Rules.SIM_STEP)
	spirits.advance(sim, Rules.SIM_STEP)
	var players: Array[Dictionary] = []
	for id: String in sim.sessions.values():
		if not sim.fallen.has(id):
			players.append({"id": id, "point": point(sim.data.players[id])})
	Elshibek.advance(sim, players)
	for camp: Dictionary in sim.data.rescue_camps.values():
		if camp.guards.is_empty():
			continue
		var center := point(camp)
		var nearby := players.filter(func(player: Dictionary) -> bool:
			return center.distance_squared_to(player.point) <= CAMP_ACTIVE_RANGE * CAMP_ACTIVE_RANGE)
		_formation.begin(sim, camp.guards)
		for id: String in camp.guards:
			advance_enemy(sim, id, sim.data.bandits[id], center, nearby, Village.LEASH if camp.has("village") else CAMP_LEASH)

func advance_enemy(sim: RefCounted, id: String, enemy: Dictionary, center: Vector2, players: Array, leash := CAMP_LEASH) -> void:
	Finishers.tend(enemy, sim.clock)
	if sim.is_pinned(id):
		return
	var origin := point(enemy)
	var speed: float = sim.snow_speed(id, Rules.BANDIT_SPEED)
	# Whoever already fights does not lose a hero that sits down.
	var alert: bool = enemy.state in ["chase", "attack"]
	var targets := players.filter(func(player: Dictionary) -> bool:
		return sim.clock >= float(sim.intents[player.id].get("grace_until", 0.0)) \
			and center.distance_squared_to(player.point) <= leash * leash \
			and origin.distance_squared_to(player.point) <= ALERT_RANGE * ALERT_RANGE \
			and (alert or sim.notices(player.id, origin.distance_to(player.point), ALERT_RANGE)))
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _formation.priority(a.id, origin.distance_squared_to(a.point)) < _formation.priority(b.id, origin.distance_squared_to(b.point)))
	for target: Dictionary in targets:
		var action: String = sim.raid.engage(sim, _formation, id, enemy, target.id, target.point, speed)
		if action.is_empty():
			continue
		if action == "hit":
			var guard_factor: float = sim.Clans.bonus(sim.clan_of(sim.settlement_owner(target.id)), "raid_damage")
			sim.damage_player(target.id, float(ENEMIES[enemy.variant].damage) * guard_factor)
		return
	var post: Vector2i = sim.standing_cell(Vector2(int(enemy.base_x), int(enemy.base_y)))
	if origin.distance_squared_to(Vector2(post)) > 0.25 \
			and sim.raid.move_actor(sim, id, enemy, post, speed, Rules.SIM_STEP):
		enemy.state = "advance"
	else:
		enemy.state = "waiting"

func public_captive(captive: Dictionary) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var camp: Dictionary = sim.data.rescue_camps[captive.camp_id]
	var public := {"x": captive.x, "y": captive.y, "camp_id": captive.camp_id, "name": captive.name,
		"owner": captive.owner, "remaining": camp.guards.size()}
	if captive.has("craft"):
		public.craft = captive.craft
	return public

## Whether anything is left to see: a captive, a chest or the barbarians of a village.
static func stands(camp: Dictionary) -> bool:
	if camp.has("village"):
		return not camp.guards.is_empty()
	return not camp.captives.is_empty() or camp.has("chest")

func overview(origin: Vector2, mark_range := CAMP_MARK_RANGE) -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var camps := {}
	for id: String in sim.data.rescue_camps:
		var camp: Dictionary = sim.data.rescue_camps[id]
		if not stands(camp) or point(camp).distance_squared_to(origin) > mark_range * mark_range:
			continue
		camps[id] = {"x": camp.x, "y": camp.y, "remaining": camp.guards.size(), "captives": camp.captives.size()}
		if not camp.captives.is_empty() and sim.data.captives.get(camp.captives[0], {}).has("craft"):
			camps[id].craft = sim.data.captives[camp.captives[0]].craft
		if camp.has("place"):
			camps[id].place = camp.place
		if camp.has("village"):
			camps[id].village = true
		if camp.has("loner"):
			camps[id].loner = true
		if has_fire(camp):
			camps[id].fire_position = _fire_position(sim, camp)
		if camp.has("chest"):
			camps[id].chest = point(camp.chest)
			camps[id].opened = camp.chest.opened
		if camp.has("caravan"):
			camps[id].carts = [point(camp) + Vector2(-2, 0), point(camp) + Vector2(2, 0)]
	return camps

## Barbarians sit by a fire. The shrine has only its braziers, and a bear has no fire at all.
static func has_fire(camp: Dictionary) -> bool:
	return camp.get("place", "") not in ["shrine", "den"]

func has_nearby_fire(position: Vector2, radius: float) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var max_distance := radius + 1.0
	for camp: Dictionary in sim.data.rescue_camps.values():
		if not stands(camp) or not has_fire(camp) or point(camp).distance_squared_to(position) > max_distance * max_distance:
			continue
		if _fire_position(sim, camp).distance_squared_to(position) <= radius * radius:
			return true
	return false

static func _fire_position(sim: RefCounted, camp: Dictionary) -> Vector2:
	var center := point(camp)
	if camp.has("village"):
		return center
	if camp.has("place"):
		return center + Vector2.UP
	for offset: Vector2i in FIRE_OFFSETS:
		var cell := Vector2i(center.round()) + offset
		if not sim.world.is_walkable(cell) or sim.footprint.has(cell) or not sim.world.resource_at(cell).is_empty():
			continue
		var captive_here := false
		for id: String in camp.captives:
			var captive: Dictionary = sim.data.captives.get(id, {})
			if not captive.is_empty() and point(captive).distance_squared_to(Vector2(cell)) < 0.4:
				captive_here = true
				break
		if not captive_here:
			return Vector2(cell)
	return center + Vector2(-0.62, -0.52)

static func near_score(cell: Vector2i, depth: int, seed_value: int) -> int:
	return absi(depth - 15) * 12 + posmod(hash([seed_value, cell]), 43)

static func far_score(cell: Vector2i, _depth: int, seed_value: int) -> int:
	return hash([seed_value, cell, "far"])

static func empty_ground(sim: RefCounted, cell: Vector2i) -> bool:
	return open_cell(sim, cell) and not sim.world.is_water(cell) and sim.world.resource_at(cell).is_empty()

static func open_cell(sim: RefCounted, cell: Vector2i) -> bool:
	return not sim.navigation_blockers().has(cell) and sim.can_move(Vector2(cell))

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))
