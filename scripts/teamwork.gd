extends RefCounted
## What heroes do with their bare hands for each other: throw a friend up onto a wall, carry the wounded out of a fight
## and shove a raider into a trench or a trap. Only the server runs it, and nothing here is saved.

const Drifts = preload("res://scripts/snow_drifts.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const Forts = preload("res://scripts/fortifications.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")

const BOOST := "boost"
const PUSH := "push"

## The friend stands right at the wall, and the one who throws stands next to the friend.
const WALL_REACH := 1.45
const FRIEND_REACH := 1.7
const TOSS_STAMINA := 15.0

const CARRY_PACE := 0.65
## The body is laid down this far ahead of a walking hero.
const LAY_AHEAD := 0.7

const PUSH_STAMINA := 20.0
const PUSH_REST := 2.5
const PUSH_DAMAGE := 4.0
const PUSH_SECONDS := 0.35
const PUSH_DISTANCE := 1.7
## Heavy raiders only stagger back and stay on their feet.
const HEAVY := ["brute", "enforcer", "shieldman"]
const HEAVY_DISTANCE := 0.8
## A fall into the water hurts on top of what the water itself does.
const SPLASH_DAMAGE := 14.0
const PROBE := 0.1
## How far beyond the edge of the water a raider flies.
const PLUNGE_DEPTH := 0.35

# Carrier: the carried hero or defender.
var _loads: Dictionary[String, String] = {}
# Raider: where the push takes him, and who has pushed him.
var _thrown: Dictionary[String, Dictionary] = {}
# Hero: the last throw or push and its time, which everyone sees as a movement of the arms.
var _arms: Dictionary[String, Dictionary] = {}

func load_of(carrier: String) -> String:
	return _loads.get(carrier, "")

func carrier_of(id: String) -> String:
	var carrier: Variant = _loads.find_key(id)
	return "" if carrier == null else str(carrier)

func is_thrown(raider: String) -> bool:
	return _thrown.has(raider)

## Share of the usual speed that a hero keeps with somebody on the shoulders.
func pace(id: String) -> float:
	return CARRY_PACE if _loads.has(id) else 1.0

## Adds to the public record of a hero or a defender what others see of all this.
func show(id: String, record: Dictionary, clock: float) -> void:
	if _loads.is_empty() and _arms.is_empty():
		return
	if _loads.has(id):
		record.carrying = _loads[id]
	var carrier := carrier_of(id)
	if not carrier.is_empty():
		record.carried_by = carrier
		if record.has("fallen"):
			record.fallen.carried = true
	if _arms.has(id) and clock - float(_arms[id].at) < PUSH_REST:
		record.arms = _arms[id]

# -- up onto the wall ---------------------------------------------------------

func boost(sim: RefCounted, helper: String, friend: String) -> String:
	var hero: Dictionary = sim.data.players[helper]
	if friend == helper or not sim.sessions.values().has(friend) or sim.settlement_owner(friend) != sim.settlement_owner(helper):
		return "boost_nobody"
	var guest: Dictionary = sim.data.players[friend]
	if not _stands_free(sim, helper) or _loads.has(helper):
		return "hands_busy"
	if not _stands_free(sim, friend) or _loads.has(friend) or sim.prologue.holds(sim, friend):
		return "boost_busy"
	var from: Vector2 = sim.position(hero)
	var to: Vector2 = sim.position(guest)
	if from.distance_to(to) > FRIEND_REACH or not sim._attack_path_clear(from, to, "", false):
		return "boost_far"
	var wall := _wall_beside(sim, sim.settlement_owner(helper), to)
	if wall.is_empty():
		return "boost_no_wall"
	var effort: float = TOSS_STAMINA * sim.stamina_factor(hero)
	if float(hero.stamina) < effort:
		return "tired"
	hero.stamina = float(hero.stamina) - effort
	_empty_hands(sim, helper)
	_empty_hands(sim, friend)
	Forts.toss_up(sim, guest, wall)
	_arms[helper] = {"act": BOOST, "at": sim.clock}
	return "boosted"

## A hero who was thrown up may find no ladder there, so everybody can jump off a wall.
func jump_down(sim: RefCounted, id: String, direction: Vector2) -> String:
	return Forts.jump_down(sim, sim.data.players[id], direction)

static func _wall_beside(sim: RefCounted, owner: String, place: Vector2) -> String:
	var middle := Vector2i(place.round())
	var nearest := WALL_REACH
	var found := ""
	for y in range(-1, 2):
		for x in range(-1, 2):
			var id: String = sim.footprint.get(middle + Vector2i(x, y), "")
			var wall: Dictionary = sim.data.buildings.get(id, {})
			if wall.get("owner") == owner and Forts.is_wall_deck(wall) and sim.position(wall).distance_to(place) < nearest:
				nearest = sim.position(wall).distance_to(place)
				found = id
	return found

# -- the wounded --------------------------------------------------------------

## The same command takes the wounded up and lays them down.
func carry(sim: RefCounted, id: String, target: String) -> String:
	if _loads.has(id):
		put_down(sim, id)
		return "carry_down"
	var npc: Dictionary = sim.data.npcs.get(target, {})
	if not sim.fallen.can_be_saved(target) and not npc.has("raid_recover_at"):
		return "lift_late"
	if not carrier_of(target).is_empty():
		return "carry_taken"
	if not _stands_free(sim, id):
		return "hands_busy"
	if npc.has("fort_stand") or npc.has("fort_climb"):
		return "carry_wall"
	var from: Vector2 = sim.position(sim.data.players[id])
	var to: Vector2 = sim.position(_body(sim, target))
	if from.distance_to(to) > Fallen.REACH or not sim._attack_path_clear(from, to, "", false):
		return "lift_far"
	_empty_hands(sim, id)
	_loads[id] = target
	if npc.is_empty():
		sim.fallen.take(target, true)
	_follow(sim, id)
	return "carrying"

func put_down(sim: RefCounted, carrier: String) -> void:
	var target := load_of(carrier)
	if not _loads.erase(carrier):
		return
	if sim.fallen.has(target):
		sim.fallen.take(target, false)
	var body := _body(sim, target)
	if body.is_empty():
		return
	var place: Vector2 = sim.position(body)
	var heading: Vector2 = sim.intents.get(carrier, {}).get("direction", Vector2.ZERO)
	var ahead := place + heading.normalized() * LAY_AHEAD
	if heading.length_squared() > 0.01 and sim._hero_passes(place, ahead, false) and _is_open(sim, Vector2i(ahead.round())) \
			and not sim.world.is_deck_edge(Vector2i(place.round()), Vector2i(ahead.round())):
		place = ahead
	elif not sim.can_cross(place) or (sim.data.npcs.has(target) and not _is_open(sim, Vector2i(place.round()))):
		var cell := Vector2i(place.round())
		place = Vector2(sim.standing_cell(place))
		if not sim.can_cross(place):
			place = Vector2(sim._clear_standing_cell(cell, cell))
	body.x = place.x
	body.y = place.y
	if sim.data.npcs.has(target):
		body.erase("below_deck")

## Whoever leaves the game or dies neither carries nor is carried any longer.
func forget(sim: RefCounted, id: String) -> void:
	put_down(sim, id)
	var carrier := carrier_of(id)
	if not carrier.is_empty():
		_loads.erase(carrier)
	_arms.erase(id)

func _follow(sim: RefCounted, carrier: String) -> void:
	var hero: Dictionary = sim.data.players[carrier]
	var body := _body(sim, _loads[carrier])
	body.x = hero.x
	body.y = hero.y
	if hero.get("below_deck", false):
		body.below_deck = true
	else:
		body.erase("below_deck")

static func _body(sim: RefCounted, id: String) -> Dictionary:
	return sim.data.npcs.get(id, sim.data.players.get(id, {}))

static func _is_open(sim: RefCounted, cell: Vector2i) -> bool:
	return not sim.is_obstacle(cell) and not sim.footprint.has(cell)

func _advance_loads(sim: RefCounted, delta: float) -> void:
	for carrier: String in _loads.keys():
		var target := _loads[carrier]
		var npc: Dictionary = sim.data.npcs.get(target, {})
		if not sim.fallen.has(target) and not npc.has("raid_recover_at"):
			# The defender is on their feet again or has died, and a hero is somewhere else.
			put_down(sim, carrier)
		elif not _stands_free(sim, carrier) or sim._shove_of(carrier) != Vector2.ZERO:
			put_down(sim, carrier)
		else:
			_follow(sim, carrier)
			if npc.has("fell_at") and sim.data.first_raid.state == "active":
				# On somebody's shoulders the wounded bleed slower, the same as a hero.
				npc.raid_recover_at = float(npc.raid_recover_at) + delta * (1.0 - Fallen.CARRIED_BLEEDING)

# -- the push -----------------------------------------------------------------

func push(sim: RefCounted, id: String, direction: Vector2, target: String) -> String:
	var hero: Dictionary = sim.data.players[id]
	var origin: Vector2 = sim.position(hero)
	if not _stands_free(sim, id):
		return "hands_busy"
	if _arms.get(id, {}).get("act") == PUSH and sim.clock - float(_arms[id].at) < PUSH_REST:
		return "push_rest"
	var raider := _raider_ahead(sim, origin, direction, target)
	if raider.is_empty():
		return "push_nobody"
	var bandit: Dictionary = sim.data.bandits[raider]
	var variant := str(bandit.get("variant", ""))
	if Engines.is_engine(variant) or Bosses.is_boss(variant) or variant == sim.rescue.Elshibek.VARIANT \
			or bandit.has("climb_wall") or bandit.has("leap") or bandit.has("held_until") or sim.sunk.has(raider):
		return "push_heavy"
	var effort: float = PUSH_STAMINA * sim.stamina_factor(hero)
	if float(hero.stamina) < effort:
		return "tired"
	hero.stamina = float(hero.stamina) - effort
	put_down(sim, id)
	_empty_hands(sim, id)
	_arms[id] = {"act": PUSH, "at": sim.clock}
	sim.combat_until[id] = sim.clock + sim.COMBAT_DISPLAY_TIME
	var from: Vector2 = sim.position(bandit)
	var heading := origin.direction_to(from)
	if heading == Vector2.ZERO:
		heading = direction.normalized()
	if sim._hit_bandit(hero, raider, PUSH_DAMAGE, origin) == "bandit_defeated":
		return "bandit_defeated"
	var heavy := variant in HEAVY
	bandit.erase("aim")
	bandit.erase("cast")
	bandit.swing_until = 0.0
	# He runs on after the push with his back to the hero, until he falls.
	bandit.facing_x = heading.x
	bandit.facing_y = heading.y
	sim.raid.forget_actor_route(raider)
	_thrown[raider] = {"from": from, "to": _flight(sim, from, heading, HEAVY_DISTANCE if heavy else PUSH_DISTANCE),
		"at": sim.clock, "by": id, "falls": not heavy}
	return "pushed"

static func _raider_ahead(sim: RefCounted, origin: Vector2, direction: Vector2, target: String) -> String:
	var nearest := INF
	var found := ""
	for id: String in sim.data.bandits:
		var bandit: Dictionary = sim.data.bandits[id]
		var place: Vector2 = sim.position(bandit)
		if float(bandit.health) <= 0.0 or not sim.in_melee_range(origin, place, place - origin if id == target else direction):
			continue
		if id == target:
			return id
		if origin.distance_to(place) < nearest:
			nearest = origin.distance_to(place)
			found = id
	return found

## The end of the way that a push takes a raider: before a wall, a tree or the rails of a bridge, or in the water.
static func _flight(sim: RefCounted, from: Vector2, heading: Vector2, distance: float) -> Vector2:
	var place := from
	var limit := distance
	var gone := 0.0
	while gone + PROBE <= limit + 0.001:
		gone += PROBE
		var next := from + heading * gone
		var cell := Vector2i(next.round())
		if cell != Vector2i(place.round()) and (not sim.can_cross(next, true) or sim.is_obstacle(cell) \
				or sim.world.is_deck_edge(Vector2i(place.round()), cell)):
			break
		if not sim.in_water(place) and sim.in_water(next):
			limit = gone + PLUNGE_DEPTH
		place = next
	return place

func _advance_thrown(sim: RefCounted) -> void:
	for id: String in _thrown.keys():
		var flight: Dictionary = _thrown[id]
		var bandit: Dictionary = sim.data.bandits.get(id, {})
		if bandit.is_empty() or float(bandit.health) <= 0.0 or bandit.has("held_until"):
			# Dead, or a trap on the way has caught him.
			_thrown.erase(id)
			continue
		var share := clampf((sim.clock - float(flight.at)) / PUSH_SECONDS, 0.0, 1.0)
		var place: Vector2 = Vector2(flight.from).lerp(flight.to, 1.0 - (1.0 - share) * (1.0 - share))
		bandit.x = place.x
		bandit.y = place.y
		var wet: bool = sim.in_water(place)
		if wet and not flight.has("wet") and not sim.wades(place):
			# This comes before the harm that the water does by itself, so that the hero gets the experience.
			flight.wet = true
			sim.flood_hit(flight.by, id, SPLASH_DAMAGE)
		if share < 1.0:
			continue
		_thrown.erase(id)
		if not wet and flight.falls:
			var state: Dictionary = sim.snowbound.get_or_add(id, {})
			state.depth = 0.0
			Drifts._enter(state, Drifts.FALL, sim.clock)

# -----------------------------------------------------------------------------

func advance(sim: RefCounted, delta: float) -> void:
	_advance_loads(sim, delta)
	_advance_thrown(sim)

## On the feet, on the ground and with nothing that takes both hands.
static func _stands_free(sim: RefCounted, id: String) -> bool:
	var player: Dictionary = sim.data.players[id]
	return sim.intents.has(id) and not sim.fallen.has(id) and not player.has("fort_climb") and not player.has("fort_stand") \
		and not sim.is_prone(id) and not sim.is_swimming(player)

static func _empty_hands(sim: RefCounted, id: String) -> void:
	sim.fallen.let_go(id)
	sim.trenches.stop(id)
	sim.river.stop(id)
	for busy: String in ["work_on", "work_line", "bow_draw", "dash"]:
		sim.intents[id].erase(busy)
