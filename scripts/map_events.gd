extends RefCounted
## Things that happen on the map for a day or two and then pass: a caravan with plunder, a wounded trader and
## a wolf pack near the village. One at a time. Everyone sees the mark on the map, wherever they are.
## The caravan is a camp of `rescue_system.gd` and the pack lives in `wildlife_system.gd`. This script only
## chooses the time and the place, and takes away what nobody has reached.

const Calendar = preload("res://scripts/game_calendar.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const World = preload("res://scripts/world_system.gd")

const DAY := Calendar.DAY_SECONDS
## How long each kind waits for the heroes, in seconds.
const LASTS := {"caravan": DAY, "trader": DAY, "wolves": 2.0 * DAY}
## The first event comes on the second day, the next ones after a pause.
const FIRST_AT := DAY
const PAUSE := Vector2(0.5 * DAY, DAY)
const RETRY := 30.0
## An older world gets its first event soon after it is opened.
const OLD_WORLD_DELAY := 60.0
## The outcome is told for a while, so that every guest hears of it.
const OUTCOME_SHOWN := 20.0
## Length of the way from the village.
const NEAREST_WALK := 45
const FARTHEST_WALK := 100
const DEN_WALK := 45
const DEN_NEAREST := 16.0
## A new event lies this much farther away than the eye reaches.
const UNSEEN_MARGIN := 4.0
## How much of the search one step of the host may take.
const CELLS_AT_ONCE := 150
const PLACES_AT_ONCE := 12
## One cell of so many is good enough to look at.
const LUCK := 8
const CROWD := 8
const CARTS: Array[Vector2i] = [Vector2i(-2, 0), Vector2i(2, 0)]
const CAMP_SIDE := 2
const TREATMENT := ["bandage", "remedy"]
const GIFTS := {"leather": 3, "iron_ingot": 2, "metal_parts": 2, "seeds": 4}
const TRINKETS := ["fang_amulet", "herb_amulet", "might_ring", "swift_ring"]
const DEN_GOODS := {"raw_venison": 4, "leather": 3, "remedy": 2}
const TITLES := {
	"caravan": ["Обоз Серых Плащей", "Greycloak convoy"], "trader": ["Раненый коробейник", "Wounded peddler"],
	"wolves": ["Стая с пустошей", "Wasteland pack"],
}
## The healed peddler waits at least this long for an invitation to live in the village.
const TRADER_STAYS := 0.5 * DAY
const TRADER_NAMES := ["Лукьян", "Пахом", "Ермил", "Савва", "Фрол"]
const SIDES := [["к востоку", "east"], ["к юго-востоку", "south-east"], ["к югу", "south"], ["к юго-западу", "south-west"],
	["к западу", "west"], ["к северо-западу", "north-west"], ["к северу", "north"], ["к северо-востоку", "north-east"]]

var _simulation: WeakRef
var _look_at := 0.0
# The search for the place of the next event. It is not saved, a loaded world begins it again.
var _search := {}

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	var saved: Variant = sim.data.get("map_events")
	if not saved is Dictionary or not saved.get("active") is Dictionary:
		sim.data.map_events = {"serial": 0, "last": "", "next_at": maxf(FIRST_AT, sim.clock + OLD_WORLD_DELAY), "active": {}}

## Whether the event still waits for the heroes.
static func is_open(event: Dictionary) -> bool:
	return str(event.get("result", "")).is_empty()

static func title(kind: String, language: String) -> String:
	return TITLES[kind][0 if language == "ru" else 1] if TITLES.has(kind) else ""

## The side of the world where the event lies when seen from `home`. North is up on the map.
static func side(home: Vector2, place: Vector2, language: String) -> String:
	return SIDES[posmod(roundi((place - home).angle() / (TAU / 8.0)), 8)][0 if language == "ru" else 1]

func advance() -> void:
	var sim: RefCounted = _simulation.get_ref()
	if not _search.is_empty():
		_search_on(sim, CELLS_AT_ONCE)
	if sim.clock < _look_at:
		return
	_look_at = sim.clock + 1.0
	var state: Dictionary = sim.data.map_events
	var waiting := false
	for id: String in state.active.keys():
		var event: Dictionary = state.active[id]
		if is_open(event):
			_follow(sim, id, event)
			waiting = true
		elif sim.clock >= float(event.ended_at) + OUTCOME_SHOWN and _clear_away(sim, event):
			state.active.erase(id)
	if not waiting and _search.is_empty() and sim.clock >= float(state.next_at) and not sim.sessions.is_empty() \
			and sim.raid.summary().get("state") != "active":
		_look_for(sim, _next_kind(sim))

## Every kind comes in turn, in an order that differs from world to world, and never twice in a row.
func _next_kind(sim: RefCounted) -> String:
	var kinds: Array = LASTS.keys()
	kinds.erase(sim.data.map_events.last)
	return kinds[posmod(hash([int(sim.data.seed), int(sim.data.map_events.serial), "event"]), kinds.size())]

## Starts an event now. False when there is no fitting place out of sight.
func begin(kind: String) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var before := int(sim.data.map_events.serial)
	_look_for(sim, kind)
	while not _search.is_empty():
		_search_on(sim, CELLS_AT_ONCE)
	return int(sim.data.map_events.serial) > before

## The way to every cell around the village is measured a little at a time, because at once it would stop the host
## for a third of a second.
func _look_for(sim: RefCounted, kind: String) -> void:
	var home := Rescues._home(sim)
	var queue: Array[Vector2i] = [home]
	var places: Array[Vector2i] = []
	_search = {"kind": kind, "home": home, "depths": {home: 0}, "queue": queue, "head": 0, "places": places, "next": 0}

func _search_on(sim: RefCounted, cells: int) -> void:
	var near: bool = _search.kind == "wolves"
	var longest := DEN_WALK if near else FARTHEST_WALK
	var home: Vector2i = _search.home
	var depths: Dictionary = _search.depths
	var queue: Array[Vector2i] = _search.queue
	var places: Array[Vector2i] = _search.places
	var head: int = _search.head
	var last := mini(queue.size(), head + cells)
	if head < last:
		while head < last:
			var cell := queue[head]
			head += 1
			var depth: int = depths[cell]
			var luck := posmod(hash([int(sim.data.seed), int(sim.data.map_events.serial), cell]), LUCK)
			if luck == 0 and (Vector2(cell).distance_to(Vector2(home)) >= DEN_NEAREST if near else depth >= NEAREST_WALK):
				places.append(cell)
			if depth >= longest:
				continue
			for offset: Vector2i in World.DIRECTIONS:
				var next := cell + offset
				if not depths.has(next) and Rescues.open_cell(sim, next):
					depths[next] = depth + 1
					queue.append(next)
		_search.head = head
		return
	var eyes := _eyes(sim, UNSEEN_MARGIN)
	for _index in PLACES_AT_ONCE:
		if _search.next >= places.size():
			_search.clear()
			sim.data.map_events.next_at = sim.clock + RETRY
			return
		# A den lies as near as it can stay unseen. The other events may be anywhere.
		var at: int = _search.next
		var pick := at if near else at + posmod(hash([int(sim.data.seed), int(sim.data.map_events.serial), at]), places.size() - at)
		var cell := places[pick]
		places[pick] = places[at]
		_search.next += 1
		if not _seen(eyes, Vector2(cell)) and sim.rescue.camp_site_open(sim, cell) and _start(sim, _search.kind, cell, home):
			_search.clear()
			return

func _start(sim: RefCounted, kind: String, cell: Vector2i, home: Vector2i) -> bool:
	var state: Dictionary = sim.data.map_events
	var id := "event_%d" % (int(state.serial) + 1)
	var event := {"x": cell.x, "y": cell.y}
	match kind:
		"caravan": event = _halt_caravan(sim, id, cell)
		"wolves": event = _settle_pack(sim, id, cell)
	if event.is_empty():
		return false
	state.serial = int(state.serial) + 1
	state.last = kind
	event.merge({"kind": kind, "until": sim.clock + float(LASTS[kind]), "home_x": home.x, "home_y": home.y})
	state.active[id] = event
	return true

## Everything that sees, as circles: heroes and residents.
static func _eyes(sim: RefCounted, margin := 0.0) -> Array[Vector3]:
	var eyes: Array[Vector3] = []
	for id: String in sim.sessions.values():
		var place := Rescues.point(sim.data.players[id])
		eyes.append(Vector3(place.x, place.y, Fog.PLAYER_RADIUS + margin))
	for npc: Dictionary in sim.data.npcs.values():
		var place := Rescues.point(npc)
		eyes.append(Vector3(place.x, place.y, Fog.RESIDENT_RADIUS + margin))
	return eyes

static func _seen(eyes: Array[Vector3], place: Vector2) -> bool:
	return eyes.any(func(eye: Vector3) -> bool: return place.distance_squared_to(Vector2(eye.x, eye.y)) <= eye.z * eye.z)

static func _heroes(sim: RefCounted) -> int:
	return maxi(1, sim.sessions.size())

func _halt_caravan(sim: RefCounted, id: String, cell: Vector2i) -> Dictionary:
	var fire: Vector2i = cell + Rescues.FIRE_OFFSETS[0]
	if not Rescues.empty_ground(sim, fire) or CARTS.any(func(cart: Vector2i) -> bool: return not Rescues.empty_ground(sim, cell + cart)):
		return {}
	var crew: Array[String] = []
	for index in mini(CROWD, 2 + _heroes(sim)):
		crew.append("enforcer" if index % 3 == 2 else "sentry")
	var posts: Array[Vector2i] = []
	for y in range(-CAMP_SIDE, CAMP_SIDE + 1):
		for x in range(-CAMP_SIDE, CAMP_SIDE + 1):
			var offset := Vector2i(x, y)
			if offset != Vector2i.ZERO and cell + offset != fire and offset not in CARTS and Rescues.empty_ground(sim, cell + offset):
				posts.append(cell + offset)
	if posts.size() < crew.size() + 2:
		return {}
	# The guards stand on all sides, not in one corner.
	var chosen: Array[Vector2i] = []
	for index in crew.size():
		chosen.append(posts[index * posts.size() / crew.size()])
	var camp: String = sim.rescue.place_caravan(sim, id, cell, crew, chosen)
	return {"x": cell.x, "y": cell.y, "camp": camp}

func _settle_pack(sim: RefCounted, id: String, cell: Vector2i) -> Dictionary:
	var dens: Array[Vector2i] = []
	for y in range(-CAMP_SIDE, CAMP_SIDE + 1):
		for x in range(-CAMP_SIDE, CAMP_SIDE + 1):
			if Rescues.empty_ground(sim, cell + Vector2i(x, y)):
				dens.append(cell + Vector2i(x, y))
	var size := mini(CROWD, 2 + _heroes(sim))
	if dens.size() < size:
		return {}
	var pack: Array[String] = []
	for index in size:
		var wolf := "%s_wolf_%d" % [id, index]
		sim.wildlife.add_visitor(wolf, "wolf", dens[index * dens.size() / size])
		pack.append(wolf)
	return {"x": cell.x, "y": cell.y, "pack": pack}

func _follow(sim: RefCounted, id: String, event: Dictionary) -> void:
	match event.kind:
		"caravan":
			var camp: Dictionary = sim.data.rescue_camps.get(event.camp, {})
			if camp.is_empty():
				_finish(sim, event, "lost")
				return
			if camp.chest.opened:
				_finish(sim, event, "won")
				return
		"wolves":
			_bury(sim, event)
			if event.pack.is_empty():
				if sim.drop_materials(Rescues.point(event), DEN_GOODS, id):
					_finish(sim, event, "won")
				return
	# Nobody and nothing vanishes before the eyes of a hero. Only the wolves near the village do not wait for that.
	if sim.clock >= float(event.until) and (event.kind == "wolves" or not _seen(_eyes(sim), Rescues.point(event))):
		_finish(sim, event, "lost")

## Forgets the wolves that are dead and have left their loot.
static func _bury(sim: RefCounted, event: Dictionary) -> void:
	for wolf: String in event.pack.duplicate():
		var animal: Dictionary = sim.data.animals.get(wolf, {})
		if animal.is_empty() or (not sim.wildlife.visible(animal) and not animal.has("pending_loot")):
			sim.wildlife.remove(wolf)
			event.pack.erase(wolf)

func _finish(sim: RefCounted, event: Dictionary, result: String) -> void:
	event.result = result
	if event.kind == "caravan" and result == "lost":
		sim.rescue.remove_camp(sim, event.camp)
	event.ended_at = sim.clock
	var state: Dictionary = sim.data.map_events
	var chance := float(posmod(hash([int(sim.data.seed), int(state.serial), "pause"]), 1000)) / 1000.0
	state.next_at = sim.clock + lerpf(PAUSE.x, PAUSE.y, chance)
	if result == "won":
		sim.grant_settlement_xp(sim.SHARED_OWNER, sim.Heroes.XP.event)

## Takes away what is left of an event that is over. False while somebody still looks at it.
## An opened chest of a caravan goes later, together with those of the other camps.
func _clear_away(sim: RefCounted, event: Dictionary) -> bool:
	var eyes := _eyes(sim)
	match event.kind:
		"trader":
			return event.result == "lost" or event.get("joined", false) \
				or (sim.clock >= float(event.get("stays_until", 0.0)) and not _seen(eyes, Rescues.point(event)))
		"wolves":
			_bury(sim, event)
			for wolf: String in event.pack.duplicate():
				if not _seen(eyes, Rescues.point(sim.data.animals[wolf])):
					sim.wildlife.remove(wolf)
					event.pack.erase(wolf)
			return event.pack.is_empty()
	return true

## A hero dresses the wounds of the trader, who gives goods and a trinket for it.
func tend(player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var event: Dictionary = sim.data.map_events.active.get(id, {})
	if event.get("kind") != "trader" or not is_open(event):
		return "trader_gone"
	if not sim.can_reach_resource(player, Vector2i(Rescues.point(event))):
		return "too_far"
	var supplies := Pack.summary(player.bag)
	for item: String in TREATMENT:
		if int(supplies.get(item, 0)) <= 0:
			continue
		var gifts := GIFTS.duplicate()
		gifts[TRINKETS[posmod(hash([int(sim.data.seed), id]), TRINKETS.size())]] = 1
		if not sim.drop_materials(Rescues.point(event), gifts, id):
			return "chest_no_room"
		Pack.remove(player.bag, item, 1)
		_finish(sim, event, "won")
		sim.Chronicle.add(sim, sim.hero_id(player), "saved")
		event.stays_until = maxf(float(event.until), sim.clock + TRADER_STAYS)
		return "trader_tended"
	return "trader_needs_bandage"

## The healed peddler moves into the village when it has a free house.
func invite(owner: String, player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var event: Dictionary = sim.data.map_events.active.get(id, {})
	if not can_invite(event):
		return "trader_gone"
	if not sim.can_reach_resource(player, Vector2i(Rescues.point(event))):
		return "too_far"
	var result: String = sim.accept_rescued_resident(owner, {"name": TRADER_NAMES[posmod(hash([int(sim.data.seed), id]), TRADER_NAMES.size())],
		"x": event.x, "y": event.y, "craft": "trader", "look": id, "far": true})
	if result != "rescued":
		return sim.Newcomers.refusal(sim, owner, result)
	event.joined = true
	return "trader_joined"

static func can_invite(event: Dictionary) -> bool:
	return event.get("kind") == "trader" and event.get("result") == "won" and event.has("stays_until") and not event.get("joined", false)

## What everybody knows. The times are absolute, so an event changes nothing in the snapshots while it lasts.
func overview() -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var events := {}
	for id: String in sim.data.map_events.active:
		var event: Dictionary = sim.data.map_events.active[id]
		events[id] = {"kind": event.kind, "x": event.x, "y": event.y, "until": event.until, "result": event.get("result", ""),
			"side_from": Vector2(float(event.home_x), float(event.home_y))}
		if event.kind == "wolves" and is_open(event):
			events[id].left = event.pack.size()
		if event.get("joined", false):
			events[id].joined = true
		elif can_invite(event):
			events[id].invite = true
	return events
