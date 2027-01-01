extends RefCounted
## The black winter: once in a game a blizzard blows for two days without a break, see game_calendar.gd for its time.
## People see only a few steps ahead, food runs out faster and wolves come out of the white with the wind behind them.
## The wolves do not respect a village. Only a burning fire keeps them away, and then they wait in a ring around it.

const Calendar = preload("res://scripts/game_calendar.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const Services = preload("res://scripts/settlement_services.gd")

## How far heroes and residents see in the thick of it.
const HERO_SIGHT := 10
const RESIDENT_SIGHT := 5
const HERO_HUNGER := 1.5
const TICK := 0.5
const FIRST_PACK := 25.0
const PAUSE := Vector2(70.0, 115.0)
const RETRY := 15.0
const MOST_WOLVES := 8
## A pack starts this far from its prey, where nobody sees it yet.
const START := Vector2i(12, 15)
const WAY := 240
## The wolves circle a fire at this distance.
const RING := 6.5
const HOWL := "wolf-howl"

var _simulation: WeakRef
var _look_at := 0.0
var _sheltered: Dictionary[String, bool] = {}

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	var saved: Variant = sim.data.get("black_winter")
	if not saved is Dictionary or not saved.get("pack") is Array:
		sim.data.black_winter = {"serial": 0, "next_at": 0.0, "pack": []}

static func hero_sight(elapsed: float) -> int:
	return roundi(lerpf(Fog.PLAYER_RADIUS, HERO_SIGHT, Calendar.black(elapsed)))

static func resident_sight(elapsed: float) -> int:
	return roundi(lerpf(Fog.RESIDENT_RADIUS, RESIDENT_SIGHT, Calendar.black(elapsed)))

static func hunger(elapsed: float) -> float:
	return HERO_HUNGER if Calendar.is_black(elapsed) else 1.0

## Whether wolves dare not come to this hero because of a fire.
func is_sheltered(id: String) -> bool:
	return _sheltered.get(id, false)

func advance() -> void:
	var sim: RefCounted = _simulation.get_ref()
	if sim.clock < _look_at:
		return
	_look_at = sim.clock + TICK
	var state: Dictionary = sim.data.black_winter
	var raging := Calendar.is_black(sim.calendar_time())
	if not raging and state.pack.is_empty():
		state.next_at = 0.0
		return
	_sheltered.clear()
	for id: String in sim.sessions.values():
		_sheltered[id] = Services.has_nearby_heat(sim, Rescues.point(sim.data.players[id]))
	_clear_away(sim, state, raging)
	if not raging:
		return
	if state.next_at == 0.0:
		state.next_at = sim.clock + FIRST_PACK
	# A raid is trouble enough.
	if sim.clock < float(state.next_at) or sim.raid.summary().get("state") == "active":
		return
	state.next_at = sim.clock + RETRY
	var room := mini(MOST_WOLVES - state.pack.size(), 2 + _prey(sim).size())
	if room >= 2 and call_pack(room):
		var chance := float(posmod(hash([int(sim.data.seed), int(state.serial), "wolves"]), 1000)) / 1000.0
		state.next_at = sim.clock + lerpf(PAUSE.x, PAUSE.y, chance)

## Brings a pack to the heroes in turn. False when there is no way to any of them from a hidden place.
func call_pack(size: int) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var state: Dictionary = sim.data.black_winter
	var heroes := _prey(sim)
	for turn in heroes.size():
		var prey := heroes[(int(state.serial) + turn) % heroes.size()]
		var dens := _dens(sim, Rescues.point(sim.data.players[prey]), size)
		if dens.is_empty():
			continue
		state.serial = int(state.serial) + 1
		for index in dens.size():
			var id := "storm_wolf_%d_%d" % [int(state.serial), index]
			sim.wildlife.add_visitor(id, "wolf", dens[index])
			sim.data.animals[id].storm = true
			state.pack.append(id)
		sim.emit_world_sound(HOWL, Vector2(dens[0]))
		return true
	return false

## Heroes on their feet. The one who still wakes up in the prologue or lies wounded is left alone.
static func _prey(sim: RefCounted) -> Array[String]:
	var heroes: Array[String] = []
	for id: String in sim.sessions.values():
		if float(sim.data.players[id].health) > 0.0 and not sim.fallen.has(id) and not sim.prologue.holds(sim, id):
			heroes.append(id)
	return heroes

## Free cells close together, upwind of the hero if possible, with a way to them.
func _dens(sim: RefCounted, hero: Vector2, size: int) -> Array[Vector2i]:
	var upwind: float = (-sim.wind).angle()
	var eyes := _eyes(sim)
	for turn in 8:
		# Straight upwind first, then farther and farther to both sides.
		var angle := upwind + ceilf(turn * 0.5) * (1.0 if turn % 2 == 0 else -1.0) * TAU / 8.0
		for reach in range(START.x, START.y + 1):
			var cell := Vector2i((hero + Vector2.from_angle(angle) * reach).round())
			if not Rescues.empty_ground(sim, cell) or sim.is_obstacle(cell) or _is_seen(eyes, Vector2(cell)):
				continue
			var way: Array[Vector2i] = sim.find_way(cell, Vector2i(hero.round()), sim.navigation_blockers(), WAY)
			if way.is_empty() or not sim.is_clear(way.slice(0, -1)):
				# A wall is in the way, and looking behind it once more costs the host as much again.
				break
			var dens: Array[Vector2i] = [cell]
			for y in range(-1, 2):
				for x in range(-1, 2):
					var beside := cell + Vector2i(x, y)
					if dens.size() < size and beside != cell and Rescues.empty_ground(sim, beside) and not sim.is_obstacle(beside) \
							and not _is_seen(eyes, Vector2(beside)):
						dens.append(beside)
			return dens
	return []

## Forgets the dead ones that have left their loot. When the storm is over, the others go as soon as nobody looks.
func _clear_away(sim: RefCounted, state: Dictionary, raging: bool) -> void:
	var eyes := _eyes(sim)
	for id: String in state.pack.duplicate():
		var wolf: Dictionary = sim.data.animals.get(id, {})
		var gone: bool = wolf.is_empty() or (not sim.wildlife.visible(wolf) and not wolf.has("pending_loot"))
		var lost: bool = not gone and sim.wildlife.visible(wolf) and not _is_seen(eyes, Rescues.point(wolf)) \
			and (not raging or _is_astray(sim, wolf))
		if gone or lost:
			sim.wildlife.remove(id)
			state.pack.erase(id)

## Everybody has gone so far away that this wolf will not find them any more.
static func _is_astray(sim: RefCounted, wolf: Dictionary) -> bool:
	return not sim.sessions.values().any(func(id: String) -> bool:
		return Rescues.point(sim.data.players[id]).distance_to(Rescues.point(wolf)) < 32.0)

static func _eyes(sim: RefCounted) -> Array[Vector3]:
	var eyes: Array[Vector3] = []
	var far := hero_sight(sim.calendar_time()) + 1.0
	var near := resident_sight(sim.calendar_time()) + 1.0
	for id: String in sim.sessions.values():
		var place := Rescues.point(sim.data.players[id])
		eyes.append(Vector3(place.x, place.y, far))
	for npc: Dictionary in sim.data.npcs.values():
		var place := Rescues.point(npc)
		eyes.append(Vector3(place.x, place.y, near))
	return eyes

static func _is_seen(eyes: Array[Vector3], place: Vector2) -> bool:
	return eyes.any(func(eye: Vector3) -> bool: return place.distance_squared_to(Vector2(eye.x, eye.y)) <= eye.z * eye.z)
