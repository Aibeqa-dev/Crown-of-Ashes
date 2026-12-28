extends RefCounted
## The bear of the den, see rare_places.gd. It sleeps at night and through the winter, and by day it stays beside its furs.
## A hero who walks up to a sleeping bear wakes it, and one who creeps does not. Whoever takes the furs wakes it too.
## The bear is a record of `animals`, so blows, arrows, loot and the way over the land are those of the other wildlife.

const Catalog = preload("res://scripts/wildlife_catalog.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const ID := "den_bear"
const SPECIES := "bear"
const CAMP := "place_den"
## The bear lies beside the heap of furs, which is the middle of the place.
const BED := Vector2i(2, 0)
## Steps wake it from this far. A runner is heard from farther away, and a creeping hero only when they touch the bear.
const HEARING := 5.0
const RUN_HEARING := 8.0
const TOUCH := 1.0
## Before the fight the bear gets up and roars. That is the time to run.
const RISE_TIME := 1.2
## After a fight or a visit it does not fall asleep at once.
const WAKEFUL := 25.0
## A bear that sees nobody keeps the furs within this distance. Farther away, somebody has lured it off.
const GUARD_RANGE := 7.0
const HEALING := 16.0
const HOME_WAY := 900
## How far a bear moves off its bed before it walks straight back.
const STRAY := 4.0
const PAW_TIME := 0.32
const PAW_SHOWN := 0.65
const PAW_REACH := 1.65
const STAND := 1.25
## Every so many blows it rears up and comes down with its whole weight. It does so at once when several heroes stand close.
const BLOWS := 2
const SLAM := {"move": "slam", "wind": 1.1, "radius": 2.4, "power": 32.0}
## A new bear moves in, and new furs lie in the den, a year after the old ones have gone.
const YEAR := Calendar.YEAR_SECONDS
const UNSEEN := 24.0

static func settle(sim: RefCounted, camp: Dictionary) -> void:
	var cell := Vector2i(int(camp.x), int(camp.y)) + BED
	sim.wildlife.keep(sim, ID, SPECIES, cell)

## The furs of a sleeping, dead or distant bear are free to take.
static func guards(sim: RefCounted, camp: Dictionary) -> bool:
	var bear: Dictionary = sim.data.animals.get(ID, {})
	return not bear.is_empty() and float(bear.hp) > 0.0 and bear.state != "sleep" \
		and _point(bear).distance_to(_point(camp)) <= GUARD_RANGE

## Looks after the den once in a while, also when no hero is near.
static func tend(sim: RefCounted) -> void:
	var camp: Dictionary = sim.data.rescue_camps.get(CAMP, {})
	if camp.is_empty() or _is_visited(sim, _point(camp)):
		return
	var bear: Dictionary = sim.data.animals.get(ID, {})
	if bear.is_empty() or (float(bear.hp) <= 0.0 and not bear.has("pending_loot") and sim.clock >= float(bear.respawn_at)):
		settle(sim, camp)
	elif float(bear.hp) > 0.0 and camp.chest.opened and sim.clock - float(camp.chest.opened_at) >= YEAR:
		camp.chest.opened = false

static func _is_visited(sim: RefCounted, where: Vector2) -> bool:
	return sim.sessions.values().any(func(id: String) -> bool: return _point(sim.data.players[id]).distance_to(where) < UNSEEN)

static func is_sleepy(sim: RefCounted, bear: Dictionary) -> bool:
	var time: float = sim.calendar_time()
	return sim.clock >= float(bear.get("awake_until", 0.0)) and (Calendar.is_winter(time) or Calendar.is_night(time))

## Gets the bear on its feet. It turns to the noise and roars before it attacks.
static func wake(sim: RefCounted, noise: Vector2) -> void:
	var bear: Dictionary = sim.data.animals.get(ID, {})
	if bear.is_empty() or float(bear.hp) <= 0.0 or bear.state != "sleep":
		return
	_rise(sim, bear, noise)
	sim.wildlife.anger(ID)

static func _rise(sim: RefCounted, bear: Dictionary, noise: Vector2) -> void:
	bear.state = "rise"
	bear.until = sim.clock + RISE_TIME
	bear.awake_until = sim.clock + WAKEFUL
	_face(bear, noise - _point(bear))

## Runs the bear for one step. False when it only walks along its route like the other animals.
static func advance(wildlife: RefCounted, sim: RefCounted, bear: Dictionary, interval: float) -> bool:
	var point := _point(bear)
	match str(bear.state):
		"sleep":
			_heal(bear, interval)
			if not is_sleepy(sim, bear):
				bear.state = "idle"
				return true
			for id: String in sim.sessions.values():
				var hero := _point(sim.data.players[id])
				if _is_heard(sim, id, hero.distance_to(point)):
					wake(sim, hero)
					break
			return true
		"rise":
			if sim.clock < float(bear.until):
				return true
			bear.state = "hunt"
		"cast":
			if sim.clock >= float(bear.cast.at):
				_land(sim, bear)
			return true
	var hunt: Dictionary = wildlife.hunt_of(ID)
	var rule: Dictionary = Catalog.SPECIES[SPECIES].hunt
	var prey: String = wildlife.prey_for(sim, ID, bear, rule)
	if prey.is_empty():
		if hunt.has("prey"):
			wildlife.lose_prey(sim, ID, bear)
		return _rest(wildlife, sim, bear, point, interval)
	if not hunt.has("prey"):
		hunt = {"prey": prey, "plan_at": 0.0, "next_at": sim.clock + 0.4, "blows": 0}
		wildlife.start_hunt(ID, hunt)
		if bear.state != "hunt":
			_rise(sim, bear, _point(sim.data.players[prey]))
			return true
	hunt.prey = prey
	bear.awake_until = sim.clock + WAKEFUL
	return _fight(wildlife, sim, bear, point, hunt, rule, interval)

static func _is_heard(sim: RefCounted, id: String, distance: float) -> bool:
	if sim.fallen.has(id) or sim.clock < float(sim.intents[id].get("grace_until", 0.0)):
		return false
	if sim.is_crouching(id):
		return distance <= TOUCH
	return distance <= (RUN_HEARING if bool(sim.intents[id].get("running", false)) else HEARING)

static func _fight(wildlife: RefCounted, sim: RefCounted, bear: Dictionary, point: Vector2, hunt: Dictionary, rule: Dictionary, interval: float) -> bool:
	bear.state = "hunt"
	var hero := _point(sim.data.players[hunt.prey])
	var offset := hero - point
	if hunt.has("strike_at"):
		# The paw is already in the air, and a quick hero is no longer under it.
		if sim.clock >= float(hunt.strike_at):
			hunt.erase("strike_at")
			if offset.length() <= PAW_REACH:
				sim.damage_player(hunt.prey, float(rule.damage))
		return true
	var middle := point + offset * 0.5
	if offset.length() > 2.4 or not sim.can_move(middle) or sim.is_obstacle(Vector2i(middle.round())):
		return wildlife.chase(sim, ID, bear, point, hero, hunt, float(rule.speed) * interval)
	wildlife.forget_route(ID)
	hunt.plan_at = 0.0
	_face(bear, offset)
	if offset.length() > STAND:
		var moved := point.move_toward(hero - offset.normalized() * STAND, float(rule.speed) * interval)
		if sim.can_move(moved) and not sim.is_obstacle(Vector2i(moved.round())):
			bear.x = moved.x
			bear.y = moved.y
	if sim.clock < float(hunt.next_at) or offset.length() > PAW_REACH:
		return true
	if int(hunt.blows) >= BLOWS or _heroes_near(sim, point, float(SLAM.radius)).size() > 1:
		hunt.blows = 0
		hunt.next_at = sim.clock + float(SLAM.wind) + float(rule.pause)
		bear.state = "cast"
		bear.cast = {"move": SLAM.move, "at": sim.clock + float(SLAM.wind), "wind": SLAM.wind, "radius": SLAM.radius, "spots": [[bear.x, bear.y]]}
	else:
		hunt.blows = int(hunt.blows) + 1
		hunt.next_at = sim.clock + float(rule.pause)
		hunt.strike_at = sim.clock + PAW_TIME
		bear.swing_until = sim.clock + PAW_SHOWN
	return true

static func _land(sim: RefCounted, bear: Dictionary) -> void:
	bear.erase("cast")
	bear.state = "hunt"
	for id: String in _heroes_near(sim, _point(bear), float(SLAM.radius)):
		sim.damage_player(id, float(SLAM.power))

static func _heroes_near(sim: RefCounted, point: Vector2, radius: float) -> Array:
	return sim.sessions.values().filter(func(id: String) -> bool:
		return not sim.fallen.has(id) and _point(sim.data.players[id]).distance_to(point) <= radius)

## Nobody is in reach, so wounds heal and the bear goes back to its bed.
static func _rest(wildlife: RefCounted, sim: RefCounted, bear: Dictionary, point: Vector2, interval: float) -> bool:
	_heal(bear, interval)
	var home := Vector2i(int(bear.home_x), int(bear.home_y))
	var distance := point.distance_to(Vector2(home))
	var sleepy := is_sleepy(sim, bear)
	if sleepy and distance < 0.2:
		wildlife.forget_route(ID)
		bear.erase("facing_x")
		bear.erase("facing_y")
		bear.state = "sleep"
		return true
	if (sleepy or distance > STRAY) and wildlife.route_end(ID) != home:
		wildlife.follow(ID, sim.find_way(Vector2i(point.round()), home, sim.navigation_blockers(), HOME_WAY))
		bear.state = "wander"
	return false

static func _heal(bear: Dictionary, interval: float) -> void:
	bear.hp = minf(float(bear.max_hp), float(bear.hp) + HEALING * interval)

static func _face(bear: Dictionary, offset: Vector2) -> void:
	if offset.length() > 0.05:
		bear.facing_x = offset.x
		bear.facing_y = offset.y

static func _point(record: Dictionary) -> Vector2:
	return Vector2(float(record.x), float(record.y))
