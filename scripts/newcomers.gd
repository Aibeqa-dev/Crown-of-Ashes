extends RefCounted
## How people come to the village by themselves, and what those with a craft do for it.
## On the morning after a repelled raid one or two refugees walk up to the gate. They wait until the evening for a hero
## who takes them in, and that takes a free house. Until then they are not residents: their records lie in `data.refugees`.
## The craft of a resident is the field `craft` of the record. Captives and the peddler have one, refugees have none.

const Calendar = preload("res://scripts/game_calendar.gd")
const Clans = preload("res://scripts/clans.gd")
const MapEvents = preload("res://scripts/map_events.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const World = preload("res://scripts/world_system.gd")
const Couple = preload("res://scripts/married_couple.gd")

const SPEED := 1.9
const LONGEST_WALK := 45
const NEAREST_WALK := 14
## Cells of the way between the refugees and the gate, or the council yard when no gate stands on the way.
const GATE_GAP := 2
const YARD_GAP := 6
const RETRY := 5.0
const LEAVING_SECONDS := 90.0
const WAY_NODES := 3000
const LAST_ARRIVAL_MINUTE := 18 * 60
const NAMES := ["Мирослава", "Ждан", "Веселина", "Богдан", "Забава", "Радим", "Любава", "Тихон", "Услада", "Горазд", "Дарёна", "Прохор"]

## Captives come with these. The peddler has his own.
const RESCUED_CRAFTS := ["smith", "hunter", "medic"]
const CRAFTS := {
	"smith": {"ru": "Кузнец", "en": "Smith", "body": "smith",
		"about_ru": "Пока он живёт в деревне, ремонт построек стоит вдвое меньше материалов.",
		"about_en": "While the smith lives here, repairs of buildings take half the materials."},
	"hunter": {"ru": "Охотник", "en": "Hunter", "body": "hunter",
		"about_ru": "Каждое утро приносит на общий склад 2 куска оленины и кожу.",
		"about_en": "Brings 2 pieces of venison and leather to the shared warehouse every morning."},
	"medic": {"ru": "Лекарь", "en": "Healer", "body": "medic",
		"about_ru": "Лечит героев и жителей, которые стоят рядом.",
		"about_en": "Heals heroes and residents who stand nearby."},
	"trader": {"ru": "Коробейник", "en": "Peddler", "body": "merchant",
		"about_ru": "Каждое утро приносит на общий склад товар: ткань, гвозди, верёвки или семена.",
		"about_en": "Brings goods to the shared warehouse every morning: cloth, nails, rope or seeds."},
}
const HUNTER_CATCH := {"raw_venison": 2, "leather": 1}
const PEDDLER_GOODS := [{"cloth": 2}, {"nails": 4}, {"rope": 3}, {"seeds": 4}]
const SMITH_SHARE := 0.5
const HEALING_PER_SECOND := 1.0

var _simulation: WeakRef
var _look_at := 0.0
var _search_at := 0.0
var _paths := {}
var _path_retry := {}

func _init(sim: RefCounted) -> void:
	_simulation = weakref(sim)
	if not sim.data.get("refugees") is Dictionary:
		sim.data.refugees = {}
	if not sim.data.get("newcomers") is Dictionary:
		sim.data.newcomers = {}
	if not sim.data.newcomers.has("gift_day"):
		sim.data.newcomers.gift_day = _morning(sim)

static func craft_title(craft: String, language: String) -> String:
	return str(Clans.text(CRAFTS.get(craft, {}), "", language))

static func craft_about(craft: String, language: String) -> String:
	return str(Clans.text(CRAFTS.get(craft, {}), "about", language))

## "Name · Craft", or the bare name of somebody without one.
static func full_name(record: Dictionary, language: String) -> String:
	var title := craft_title(str(record.get("craft", "")), language)
	return str(record.get("name", "")) + ("" if title.is_empty() else " · " + title)

## The craft that the village has least of, so that the captives are not all smiths.
static func next_craft(sim: RefCounted, round_index: int) -> String:
	var have := {}
	for npc: Dictionary in sim.data.npcs.values() + sim.data.captives.values():
		var craft := str(npc.get("craft", ""))
		have[craft] = int(have.get(craft, 0)) + 1
	var best := ""
	for index in RESCUED_CRAFTS.size():
		var craft: String = RESCUED_CRAFTS[posmod(int(sim.data.seed) + round_index + index, RESCUED_CRAFTS.size())]
		if best.is_empty() or int(have.get(craft, 0)) < int(have.get(best, 0)):
			best = craft
	return best

static func _now(sim: RefCounted) -> int:
	return Calendar.minutes(sim.calendar_time() + 0.000001)

## Counts the sunrises.
static func _morning(sim: RefCounted) -> int:
	return floori(float(_now(sim) - Calendar.SUNRISE_MINUTE) / Calendar.MINUTES_PER_DAY)

## How many more people the village can take in now: the beds in finished houses, up to the limit of the settlement.
static func room(sim: RefCounted, owner: String) -> int:
	var taken: Dictionary = sim.beds_taken()
	var beds := 0
	for id: String in sim.by_owner.get(owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if building.type == "house" and float(building.progress) >= 100.0:
			beds += maxi(0, int(sim.BUILDINGS.house.beds) - int(taken.get(id, 0)))
	return clampi(_limit(sim, owner) - sim.population(owner), 0, beds)

static func _limit(sim: RefCounted, owner: String) -> int:
	return int(Clans.bonus(sim.clan_of(owner), "residents", Clans.BASE_RESIDENTS))

## The word of a repelled raid spreads, and people come on the next morning.
func raid_repelled(raid: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var state: Dictionary = sim.data.newcomers
	state.due_minute = (_morning(sim) + 1) * Calendar.MINUTES_PER_DAY + Calendar.SUNRISE_MINUTE
	# One and two take turns. Which comes first depends on the world.
	state.count = 1 + posmod(int(raid.get("wave", 1)) + int(sim.data.seed), 2)

## After the second raid Asylbek and Gulzhan set out for the village, whether it was repelled or not.
## `couple` in the state says where they are: "due", "gate" or "home".
func raid_over(raid: Dictionary) -> void:
	var state: Dictionary = _simulation.get_ref().data.newcomers
	if state.has("couple") or int(raid.get("wave", 1)) < Couple.WAVE:
		return
	state.couple = "due"
	if not state.has("due_minute"):
		_expect_couple()

## Only the two of them come on the next morning.
func _expect_couple() -> void:
	var sim: RefCounted = _simulation.get_ref()
	sim.data.newcomers.due_minute = (_morning(sim) + 1) * Calendar.MINUTES_PER_DAY + Calendar.SUNRISE_MINUTE
	sim.data.newcomers.count = 0

func advance(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	for id: String in sim.data.refugees.keys():
		_walk(sim, id, sim.data.refugees[id], delta)
	if sim.clock < _look_at:
		return
	var since := 1.0 if _look_at <= 0.0 else clampf(sim.clock - _look_at + 1.0, 0.0, 2.0)
	_look_at = sim.clock + 1.0
	_practise(sim, since)
	if not sim.data.refugees.is_empty():
		_wait(sim)
	elif sim.data.newcomers.has("due_minute"):
		_expect(sim)

func _expect(sim: RefCounted) -> void:
	var state: Dictionary = sim.data.newcomers
	var now := _now(sim)
	if now < int(state.due_minute) or sim.sessions.is_empty() or sim.clock < _search_at or sim.raid.summary().state == "active":
		return
	var minute := posmod(now, Calendar.MINUTES_PER_DAY)
	if minute < Calendar.SUNRISE_MINUTE or minute >= LAST_ARRIVAL_MINUTE:
		# The morning was missed, for example during a long siege.
		state.due_minute = (_morning(sim) + 1) * Calendar.MINUTES_PER_DAY + Calendar.SUNRISE_MINUTE
		return
	var owner: String = sim.SHARED_OWNER
	var altar: String = sim.altar_id(owner)
	var couple: Array = Couple.PEOPLE.keys() if state.get("couple", "") == "due" else []
	var number := maxi(0, mini(int(state.get("count", 1)), _limit(sim, owner) - sim.population(owner))) + couple.size()
	if altar.is_empty() or number <= 0:
		state.erase("due_minute")
		return
	var way := _way_in(sim, sim.entrance_of(sim.data.buildings[altar]))
	if way.is_empty():
		_search_at = sim.clock + RETRY
		return
	state.erase("due_minute")
	state.until_minute = floori(float(now) / Calendar.MINUTES_PER_DAY) * Calendar.MINUTES_PER_DAY + Calendar.NIGHT_START_MINUTE
	state.leaving = false
	var used := {}
	for person: Dictionary in sim.data.npcs.values() + sim.data.captives.values():
		used[person.name] = true
	for index in number:
		var id: String = sim.next_id("n")
		var name: String = NAMES[posmod(int(sim.data.seed) + id.hash(), NAMES.size())]
		for step in NAMES.size():
			var other: String = NAMES[posmod(int(sim.data.seed) + id.hash() + step, NAMES.size())]
			if not used.has(other):
				name = other
				break
		var persona: String = couple[index] if index < couple.size() else ""
		if not persona.is_empty():
			name = Couple.PEOPLE[persona].name
		used[name] = true
		# They walk and stand one behind the other.
		var start := way[mini(number - 1 - index, way.size() - 1)]
		var spot := way[maxi(0, way.size() - 1 - index)]
		sim.data.refugees[id] = {"name": name, "x": start.x, "y": start.y, "from_x": way[0].x, "from_y": way[0].y,
			"goal_x": spot.x, "goal_y": spot.y}
		if not persona.is_empty():
			sim.data.refugees[id].merge({"persona": persona, "temper": Couple.PEOPLE[persona].temper})
		_paths[id] = way.slice(way.find(start) + 1, way.find(spot) + 1)
	if not couple.is_empty():
		state.couple = "gate"

## The way of the refugees from a place out of sight to the gate. A gate may be shut and the village may have no gate at all,
## so the search goes through gates first and through everything that is built after that.
func _way_in(sim: RefCounted, home: Vector2i) -> Array[Vector2i]:
	for through_walls: bool in [false, true]:
		var way := _search(sim, home, through_walls)
		if not way.is_empty():
			return way
	return []

func _search(sim: RefCounted, home: Vector2i, through_walls: bool) -> Array[Vector2i]:
	var eyes := MapEvents._eyes(sim)
	var came := {home: home}
	var depths := {home: 0}
	var queue: Array[Vector2i] = [home]
	var hidden: Array[Vector2i] = []
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var depth: int = depths[cell]
		if depth >= NEAREST_WALK and Rescues.open_cell(sim, cell) and not MapEvents._seen(eyes, Vector2(cell)):
			hidden.append(cell)
		if depth >= LONGEST_WALK:
			continue
		for offset: Vector2i in World.DIRECTIONS:
			var next := cell + offset
			if not depths.has(next) and _passes(sim, next, through_walls):
				depths[next] = depth + 1
				came[next] = cell
				queue.append(next)
	if hidden.is_empty():
		if through_walls or queue.size() < 2 or int(depths[queue.back()]) < LONGEST_WALK:
			return []
		# The heroes see far and wide. The farthest cell will do.
		hidden.append(queue.back())
	var start := hidden[posmod(hash([int(sim.data.seed), _now(sim)]), hidden.size())]
	var way: Array[Vector2i] = [start]
	while way.back() != home:
		way.append(came[way.back()])
	return _before_gate(sim, way)

static func _passes(sim: RefCounted, cell: Vector2i, through_walls: bool) -> bool:
	if sim.is_obstacle(cell):
		return false
	if not sim.footprint.has(cell):
		return sim.can_move(Vector2(cell))
	return sim.world.is_walkable(cell) and (through_walls or Rescues.open_cell(sim, cell) or _is_gate(sim, cell))

static func _is_gate(sim: RefCounted, cell: Vector2i) -> bool:
	return sim.footprint.has(cell) and Placement.is_gate(sim.data.buildings[sim.footprint[cell]])

## Cuts the way in front of the first gate or wall, or a few steps from the council yard.
static func _before_gate(sim: RefCounted, way: Array[Vector2i]) -> Array[Vector2i]:
	var last := way.size() - 1 - YARD_GAP
	for index in way.size():
		if _is_gate(sim, way[index]) or not Rescues.open_cell(sim, way[index]):
			last = mini(last, index - GATE_GAP)
			break
	# Nobody stops on a bridge or in a ford.
	while last > 0 and sim.world.is_water(way[last]):
		last -= 1
	return way.slice(0, last + 1) if last > 0 else []

func _walk(sim: RefCounted, id: String, person: Dictionary, delta: float) -> void:
	var goal := Vector2i(int(person.goal_x), int(person.goal_y))
	if Rescues.point(person).distance_squared_to(Vector2(goal)) < 0.0004:
		_paths.erase(id)
		return
	if not _paths.has(id):
		if sim.clock < float(_path_retry.get(id, 0.0)):
			return
		_path_retry[id] = sim.clock + RETRY
		var path: Array[Vector2i] = sim.find_way(Vector2i(Rescues.point(person).round()), goal, sim.navigation_blockers(), WAY_NODES)
		if path.is_empty():
			return
		_paths[id] = path
	if not sim.raid.follow_path(sim, person, _paths[id], SPEED, delta):
		_paths.erase(id)

func _wait(sim: RefCounted) -> void:
	var state: Dictionary = sim.data.newcomers
	if not state.get("leaving", false):
		if _now(sim) < int(state.until_minute):
			return
		state.leaving = true
		state.left_at = sim.clock
		for id: String in sim.data.refugees:
			var person: Dictionary = sim.data.refugees[id]
			person.goal_x = person.from_x
			person.goal_y = person.from_y
			_paths.erase(id)
			_path_retry.erase(id)
		return
	var eyes := MapEvents._eyes(sim)
	for id: String in sim.data.refugees.keys():
		if not MapEvents._seen(eyes, Rescues.point(sim.data.refugees[id])) or sim.clock >= float(state.left_at) + LEAVING_SECONDS:
			_forget(sim, id)
	if sim.data.refugees.is_empty() and state.get("couple", "") == "gate":
		# Nobody had a house for the two. They try again tomorrow.
		state.couple = "due"
		if not state.has("due_minute"):
			_expect_couple()

func _forget(sim: RefCounted, id: String) -> void:
	sim.data.refugees.erase(id)
	_paths.erase(id)
	_path_retry.erase(id)

## A hero takes a refugee in, or the healed peddler.
func welcome(owner: String, player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	if sim.data.map_events.active.has(id):
		return sim.map_events.invite(owner, player, id)
	var person: Dictionary = sim.data.refugees.get(id, {})
	if person.is_empty() or sim.data.newcomers.get("leaving", false):
		return "refugee_gone"
	if not sim.can_reach_resource(player, Vector2i(Rescues.point(person).round())):
		return "too_far"
	if person.has("persona"):
		return _welcome_couple(sim, owner)
	# The same id keeps the same face.
	var result: String = sim.accept_rescued_resident(owner, {"name": person.name, "x": person.x, "y": person.y, "id": id})
	if result != "rescued":
		return refusal(sim, owner, result)
	_forget(sim, id)
	sim.Chronicle.add(sim, sim.hero_id(player), "saved")
	return "refugee_welcomed"

## The two move in together, into one house with one bed.
func _welcome_couple(sim: RefCounted, owner: String) -> String:
	var ids: Array = sim.data.refugees.keys().filter(func(id: String) -> bool: return sim.data.refugees[id].has("persona"))
	var home := ""
	for index in ids.size():
		var id: String = ids[index]
		var record: Dictionary = sim.data.refugees[id].duplicate()
		record.id = id
		record.spouse = ids[(index + 1) % ids.size()]
		var result := ""
		if home.is_empty():
			result = sim.accept_rescued_resident(owner, record)
		else:
			result = sim.send_rescued_resident(owner, record, home, Vector2i(Rescues.point(record).round()), sim.entrance_of(sim.data.buildings[home]))
		if result != "rescued":
			for guest: String in ids.slice(0, index):
				sim.worker_system.forget(guest)
				sim.data.npcs.erase(guest)
			return refusal(sim, owner, result) if result != "beds" else "guest_beds"
		home = sim.data.npcs[id].home
	for id: String in ids:
		_forget(sim, id)
	sim.data.newcomers.couple = "home"
	return "couple_welcomed"

## Why somebody cannot move in, said to the hero who asks.
static func refusal(sim: RefCounted, owner: String, result: String) -> String:
	if result == "beds" and sim.population(owner) >= _limit(sim, owner):
		return "guest_limit"
	return {"beds": "guest_beds", "needs_home": "guest_beds", "found_first": "guest_no_yard"}.get(result, "guest_no_path")

## Residents with a craft are of use by themselves, whatever else they are told to do.
func _practise(sim: RefCounted, seconds: float) -> void:
	var state: Dictionary = sim.data.newcomers
	var morning := _morning(sim)
	var gifts := morning > int(state.gift_day)
	state.gift_day = morning
	for id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[id]
		if not is_at_work(npc):
			continue
		match npc.get("craft", ""):
			"medic":
				if not sim.Workers.Routine.is_indoors(npc):
					sim.raid.heal_allies(sim, npc, HEALING_PER_SECOND * seconds)
			"hunter":
				if gifts:
					_bring(sim, npc, HUNTER_CATCH)
			"trader":
				if gifts:
					_bring(sim, npc, PEDDLER_GOODS[posmod(morning, PEDDLER_GOODS.size())])

static func is_at_work(npc: Dictionary) -> bool:
	return npc.has("craft") and npc.get("arrived", true) and float(npc.get("health", 100.0)) > 0.0

func _bring(sim: RefCounted, npc: Dictionary, goods: Dictionary) -> void:
	var store: String = sim.storage_for(npc.owner, Rescues.point(npc), true)
	if store.is_empty():
		return
	var stock: Dictionary = sim.data.buildings[store].stock
	for item: String in goods:
		stock[item] = int(stock.get(item, 0)) + int(goods[item])

## The part of the usual price that repairs take now.
func repair_share(owner: String) -> float:
	var sim: RefCounted = _simulation.get_ref()
	for npc: Dictionary in sim.data.npcs.values():
		if npc.owner == owner and npc.get("craft") == "smith" and is_at_work(npc):
			return SMITH_SHARE
	return 1.0

## What everybody knows of the people at the gate. The time is absolute, so it changes nothing in the snapshots.
func overview() -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	if sim.data.refugees.is_empty():
		return {}
	var state: Dictionary = sim.data.newcomers
	var first: Dictionary = sim.data.refugees.values()[0]
	var until: float = float(int(state.until_minute) - Calendar.START_MINUTE) * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY - sim.calendar_offset
	return {"count": sim.data.refugees.size(), "couple": state.get("couple", "") == "gate", "x": first.goal_x, "y": first.goal_y, "until": until,
		"leaving": state.get("leaving", false), "room": room(sim, sim.SHARED_OWNER)}

## Refugees look like residents to the client, but belong to nobody.
static func public(person: Dictionary, leaving: bool) -> Dictionary:
	var public := {"owner": "", "name": person.name, "x": person.x, "y": person.y, "health": 100.0, "max_health": 100.0,
		"role": "idle", "state": "leaving" if leaving else "refugee", "refugee": true, "job_status": "idle", "carried": 0}
	if person.has("persona"):
		public.persona = person.persona
	return public
