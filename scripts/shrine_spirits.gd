extends RefCounted
## The spirits of the forsaken shrine. Blades and arrows pass through them, only the light of a burning brazier hurts them.
## Heroes light the braziers around the shrine, and the spirits try to blow them out. When all of them burn, the shrine is clean.

const Places = preload("res://scripts/rare_places.gd")
const COUNT := 4
const HEALTH := 60.0
const SPEED := 1.9
## How far from the shrine a spirit follows a hero, and how near a hero has to come.
const LEASH := 11.0
const ALERT := 8.0
const TOUCH := 0.8
const TOUCH_DAMAGE := 5.0
const TOUCH_INTERVAL := 1.6
## Several spirits around one hero take turns, so that a lone hero can break through them.
const HURT_PAUSE := 0.7
## They keep this far apart.
const ELBOW := 0.9
## The light of a brazier, what it takes from a spirit in a second and what the dark gives back.
const LIGHT := 2.6
const BURN := 24.0
const HEAL := 2.0
const LIGHT_REACH := 1.35
const LIGHT_SECONDS := 1.6
const STIR := 0.35
## One spirit after another flies at a fire. A hero beside the fire keeps it from being blown out.
const BLOW_PERIOD := 9.0
const BLOW_SECONDS := 1.0
const BLOW_REACH := 0.75
const WARD := 1.5
const FORGET_SECONDS := 30.0
const NEAR := 24.0

## The state of a visit, by camp. It is not saved: whoever comes back later starts anew.
var _rites := {}

func rite(id: String, camp: Dictionary) -> Dictionary:
	if not _rites.has(id):
		var spots := Places.braziers(camp)
		var spirits: Array[Dictionary] = []
		for index in 0 if camp.get("cleansed", false) else COUNT:
			spirits.append({"id": "spirit_%d" % index, "point": _haunt(camp, index, 0.0), "health": HEALTH, "touch_at": 0.0, "mood": "drift", "goal": -1})
		var lit: Array[bool] = []
		var kindling: Array[float] = []
		for _spot in spots:
			lit.append(bool(camp.get("cleansed", false)))
			kindling.append(0.0)
		_rites[id] = {"spots": spots, "lit": lit, "kindling": kindling, "spirits": spirits, "hurt": {}, "blow_at": 0.0, "left_at": 0.0}
	return _rites[id]

static func _haunt(camp: Dictionary, index: int, clock: float) -> Vector2:
	var angle := TAU * index / COUNT + clock * 0.35
	return Vector2(float(camp.x), float(camp.y)) + Vector2(cos(angle) * 3.2, sin(angle) * 2.4 - 0.5)

## A hero starts to light a brazier. The flame catches after a moment in which the hero must not walk away or be hurt.
func kindle(sim: RefCounted, hero: String, id: String, index: int) -> String:
	var camp: Dictionary = sim.data.rescue_camps.get(id, {})
	if camp.get("place", "") != "shrine":
		return "denied"
	var state := rite(id, camp)
	if index < 0 or index >= state.spots.size():
		return "denied"
	if state.lit[index]:
		return "brazier_burns"
	var where: Vector2 = sim.position(sim.data.players[hero])
	if where.distance_to(state.spots[index]) > LIGHT_REACH:
		return "too_far"
	var work: Dictionary = sim.intents[hero].get("kindle", {})
	if work.get("camp") != id or work.get("index") != index:
		sim.intents[hero].kindle = {"camp": id, "index": index, "from": where, "health": float(sim.data.players[hero].health), "spent": 0.0}
	return ""

func advance(sim: RefCounted, step: float) -> void:
	for id: String in sim.data.rescue_camps:
		var camp: Dictionary = sim.data.rescue_camps[id]
		if camp.get("place", "") != "shrine" or camp.get("cleansed", false):
			continue
		var heroes: Array[String] = []
		for hero: String in sim.sessions.values():
			if not sim.fallen.has(hero) and sim.position(sim.data.players[hero]).distance_to(sim.position(camp)) <= NEAR:
				heroes.append(hero)
		if heroes.is_empty():
			if _rites.has(id) and sim.clock - float(_rites[id].left_at) >= FORGET_SECONDS:
				_rites.erase(id)
			continue
		var state := rite(id, camp)
		state.left_at = sim.clock
		_light(sim, id, state, heroes, step)
		if not state.lit.has(false):
			_cleanse(sim, camp, state, heroes)
			continue
		_send_blower(sim, state)
		for index in range(state.spirits.size() - 1, -1, -1):
			_move(sim, camp, state, state.spirits[index], heroes, step)
			if state.spirits[index].health <= 0.0:
				sim.emit_world_sound("fire-burst", state.spirits[index].point)
				state.spirits.remove_at(index)

func _light(sim: RefCounted, id: String, state: Dictionary, heroes: Array[String], step: float) -> void:
	var busy := {}
	for hero in heroes:
		var work: Dictionary = sim.intents[hero].get("kindle", {})
		if work.get("camp") != id:
			continue
		var player: Dictionary = sim.data.players[hero]
		if state.lit[work.index] or float(player.health) < float(work.health) - 0.5 or sim.is_prone(hero) \
				or sim.position(player).distance_to(work.from) > STIR:
			sim.intents[hero].erase("kindle")
			continue
		work.spent = float(work.spent) + step
		busy[work.index] = maxf(busy.get(work.index, 0.0), work.spent / LIGHT_SECONDS)
		if work.spent >= LIGHT_SECONDS:
			state.lit[work.index] = true
			state.blow_at = maxf(state.blow_at, sim.clock + BLOW_PERIOD * 0.5)
			sim.intents[hero].erase("kindle")
			sim.emit_world_sound("fire-burst", state.spots[work.index])
	for index in state.kindling.size():
		state.kindling[index] = busy.get(index, 0.0)

func _cleanse(sim: RefCounted, camp: Dictionary, state: Dictionary, heroes: Array[String]) -> void:
	camp.cleansed = true
	state.spirits.clear()
	Places.grant(sim, "walls")
	sim.emit_world_sound("fire-burst", sim.position(camp))
	for hero in heroes:
		sim.grant_xp(hero, sim.Heroes.XP.place)

func _send_blower(sim: RefCounted, state: Dictionary) -> void:
	if sim.clock < float(state.blow_at) or state.spirits.is_empty() or not state.lit.has(true) \
			or state.spirits.any(func(other: Dictionary) -> bool: return other.goal >= 0):
		return
	# The strongest goes to the fire nearest to it.
	var bravest: Dictionary = state.spirits[0]
	for spirit: Dictionary in state.spirits:
		if spirit.health > bravest.health:
			bravest = spirit
	for index in state.spots.size():
		if state.lit[index] and (bravest.goal < 0 or bravest.point.distance_to(state.spots[index]) < bravest.point.distance_to(state.spots[bravest.goal])):
			bravest.goal = index
	bravest.blown = 0.0

func _move(sim: RefCounted, camp: Dictionary, state: Dictionary, spirit: Dictionary, heroes: Array[String], step: float) -> void:
	var burns := false
	for index in state.spots.size():
		burns = burns or (state.lit[index] and spirit.point.distance_to(state.spots[index]) <= LIGHT)
	spirit.health = minf(HEALTH, spirit.health + (-BURN if burns else HEAL) * step)
	var center: Vector2 = sim.position(camp)
	var prey := ""
	var nearest := INF
	for hero in heroes:
		var where: Vector2 = sim.position(sim.data.players[hero])
		var distance: float = where.distance_to(spirit.point)
		var angry: bool = spirit.mood == "hunt"
		if distance < nearest and where.distance_to(center) <= LEASH and (angry or sim.notices(hero, distance, ALERT)):
			prey = hero
			nearest = distance
	if spirit.goal >= 0 and not state.lit[spirit.goal]:
		spirit.goal = -1
	if spirit.goal >= 0:
		var fire: Vector2 = state.spots[spirit.goal]
		spirit.mood = "blow"
		if spirit.point.distance_to(fire) > BLOW_REACH:
			spirit.point = spirit.point.move_toward(fire, SPEED * step)
		elif not heroes.any(func(hero: String) -> bool: return sim.position(sim.data.players[hero]).distance_to(fire) <= WARD):
			spirit.blown = float(spirit.blown) + step
			if spirit.blown >= BLOW_SECONDS:
				state.lit[spirit.goal] = false
				state.blow_at = sim.clock + BLOW_PERIOD
				spirit.goal = -1
				sim.emit_world_sound("gust", fire)
	elif prey.is_empty():
		spirit.mood = "drift"
		spirit.point = spirit.point.move_toward(_haunt(camp, int(spirit.id.get_slice("_", 1)), sim.clock), SPEED * 0.6 * step)
	else:
		spirit.mood = "hunt"
		var where: Vector2 = sim.position(sim.data.players[prey])
		if nearest > TOUCH * 0.8:
			spirit.point = spirit.point.move_toward(where, SPEED * step)
	for other: Dictionary in state.spirits:
		var gap: Vector2 = spirit.point - other.point
		if not is_same(other, spirit) and gap.length() < ELBOW:
			var aside := Vector2.RIGHT.rotated(float(spirit.id.hash() % 6)) if gap.is_zero_approx() else gap.normalized()
			spirit.point += aside * SPEED * 0.4 * step
	if not prey.is_empty() and spirit.point.distance_to(sim.position(sim.data.players[prey])) <= TOUCH \
			and sim.clock >= float(spirit.touch_at) and sim.clock >= float(state.hurt.get(prey, 0.0)):
		spirit.touch_at = sim.clock + TOUCH_INTERVAL
		state.hurt[prey] = sim.clock + HURT_PAUSE
		sim.damage_player(prey, TOUCH_DAMAGE)
	if spirit.health <= 0.0 and spirit.goal >= 0:
		state.blow_at = sim.clock + BLOW_PERIOD

## Whether a blow or an arrow that hit nothing has gone through a spirit.
func passes_through(origin: Vector2, direction: Vector2, reach: float) -> bool:
	for state: Dictionary in _rites.values():
		for spirit: Dictionary in state.spirits:
			var offset: Vector2 = spirit.point - origin
			var ahead := offset.dot(direction.normalized())
			if ahead > 0.0 and ahead <= reach and absf(offset.cross(direction.normalized())) <= 0.7:
				return true
	return false

## The fires and the spirits of the shrines near a point, for a snapshot.
func overview(sim: RefCounted, origin: Vector2, radius: float) -> Dictionary:
	var shrines := {}
	for id: String in sim.data.rescue_camps:
		var camp: Dictionary = sim.data.rescue_camps[id]
		if camp.get("place", "") != "shrine" or sim.position(camp).distance_to(origin) > radius:
			continue
		var state := rite(id, camp)
		var spirits := {}
		for spirit: Dictionary in state.spirits:
			spirits[spirit.id] = {"x": snappedf(spirit.point.x, 0.01), "y": snappedf(spirit.point.y, 0.01),
				"health": snappedf(spirit.health / HEALTH, 0.01), "mood": spirit.mood}
		shrines[id] = {"lit": state.lit.duplicate(), "kindling": state.kindling.duplicate(), "spirits": spirits,
			"cleansed": camp.get("cleansed", false)}
	return shrines
