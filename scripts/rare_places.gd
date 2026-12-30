extends RefCounted
## Rare places far from the village. Each is guarded and holds one thing the village cannot make: an old smithy with the
## drawing of a ballista, a lost mine with a sword better than any forged one, a shrine whose blessing makes walls tougher
## and the den of a bear with furs for the warmest cloak. The furs are no lasting boon: a year later there are new ones.
## A place is a record of `rescue_camps` with the field `place`, so guards and chests work as in a barbarian camp.

const World = preload("res://scripts/world_system.gd")
const DenBear = preload("res://scripts/den_bear.gd")
const KINDS := {
	"smithy": {"title": ["Кузня Первой искры", "Sparkfall smithy"], "letter": ["К", "S"], "boon": "ballista",
		"crew": ["enforcer", "sentry", "enforcer", "sentry"], "goods": {"iron_ingot": 6, "metal_parts": 4}},
	"mine": {"title": ["Шахта Падшего короля", "Mine of the Lost King"], "letter": ["Ш", "M"], "boon": "blade",
		"crew": ["enforcer", "enforcer", "enforcer", "sentry"], "goods": {"iron_ore": 12}},
	"shrine": {"title": ["Двор забытых клятв", "Hall of Broken Oaths"], "letter": ["Д", "H"], "boon": "walls",
		"crew": [], "goods": {"remedy": 3, "bandage": 3}},
	"den": {"title": ["Медвежий распадок", "Bear hollow"], "letter": ["М", "B"], "boon": "",
		"crew": [], "goods": {"animal_fat": 2}},
}
const BLADE := "dawn_blade"
## A blessed wall, gate, tower or ballista takes this many times less damage.
const BLESSED_STRENGTH := 1.5
const BLESSED := ["wood_fence", "stone_fence", "watchtower", "ballista"]
## The camp stands at the chest. The house of the place is to the north of it, three cells wide and deep.
const HOUSE := Vector2i(0, -3)
const POSTS: Array[Vector2i] = [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(1, 2)]
const BRAZIERS: Array[Vector2i] = [Vector2i(-4, -1), Vector2i(4, -1), Vector2i(-3, 4), Vector2i(3, 4)]
## A hero comes no nearer to the middle of the house and of a brazier than this. The house is two circles side by side.
const HOUSE_RADIUS := 1.2
const HOUSE_HALVES: Array[Vector2] = [Vector2(-0.6, 0.0), Vector2(0.6, 0.0)]
const BRAZIER_RADIUS := 0.42
## How long the walk from the start should be, and how long it is when the land offers nothing better.
const WALK := 45
const SHORT_WALK := 28
const SPACING := 30.0
const TIGHT_SPACING := 18.0
const CAMP_SPACING := 13.0
const NEVER := 1.0e12

static func text(kind: String, field: String, language: String) -> String:
	return KINDS[kind][field][0 if language == "ru" else 1]

## Finds the places of the world once. An empty id means that the land had no room.
static func settle(rescue: RefCounted, sim: RefCounted, origin: Vector2i) -> void:
	var known: Dictionary = sim.data.get_or_add("rare_places", {})
	var missing := KINDS.keys().filter(func(kind: String) -> bool: return not known.has(kind))
	if missing.is_empty():
		return
	var depths: Dictionary = rescue._survey(sim, origin, rescue.FAR_WALK)
	for kind: String in missing:
		known[kind] = _find(rescue, sim, origin, depths, kind)
	sim.data.erase("mine_spots")

static func _find(rescue: RefCounted, sim: RefCounted, origin: Vector2i, depths: Dictionary, kind: String) -> String:
	if kind == "mine":
		# The mine that older worlds know keeps its place on the map.
		for spot: Array in sim.data.get("mine_spots", []):
			var cell := Vector2i(int(spot[0]), int(spot[1])) - HOUSE
			if _fits(rescue, sim, cell, kind, 0.0):
				return _raise(rescue, sim, cell, kind)
	# A bear lives in the woods or on a hill, and in a field only when there is no other place.
	var score := func(cell: Vector2i, _depth: int, seed_value: int) -> int:
		return hash([seed_value, cell, kind]) + (1 << 32 if kind == "den" and sim.world.terrain(cell) not in ["forest", "hill"] else 0)
	for range_of: Array in [[WALK, rescue.FAR_WALK, SPACING], [WALK, rescue.FAR_WALK, TIGHT_SPACING], [SHORT_WALK, WALK, TIGHT_SPACING]]:
		for cell: Vector2i in rescue._sorted_sites(sim, origin, depths, range_of[0], range_of[1], score):
			if _fits(rescue, sim, cell, kind, range_of[2]):
				return _raise(rescue, sim, cell, kind)
	return ""

static func _fits(rescue: RefCounted, sim: RefCounted, cell: Vector2i, kind: String, spacing: float) -> bool:
	if not rescue.camp_site_open(sim, cell, CAMP_SPACING) or rescue._is_watched(sim, cell):
		return false
	for camp: Dictionary in sim.data.rescue_camps.values():
		if camp.has("place") and rescue.point(camp).distance_to(Vector2(cell)) < spacing:
			return false
	return _yard(cell, kind).all(func(tile: Vector2i) -> bool:
		if not sim.world.is_buildable(tile) or not rescue.open_cell(sim, tile):
			return false
		# A felled tree leaves a stump, and that must not stick out of the floor.
		return sim.world.resource_at(tile) != "wood" or absi(tile.x - cell.x) > 1 or tile.y > cell.y)

## All the ground of a place: the house with a path around it, the chest, and the posts or the braziers.
static func _yard(cell: Vector2i, kind: String) -> Array:
	var ground := {}
	for y in range(-1, 2):
		for x in range(-2, 3):
			ground[cell + HOUSE + Vector2i(x, y)] = true
			ground[cell + Vector2i(x, y)] = true
	for offset: Vector2i in BRAZIERS if kind == "shrine" else POSTS:
		ground[cell + offset] = true
	return ground.keys()

## Whoever built the place has cleared the ground, and nothing grows there again.
static func _clear(sim: RefCounted, cell: Vector2i, kind: String) -> void:
	for tile: Vector2i in _yard(cell, kind):
		var source: String = sim.world.resource_at(tile)
		if not source.is_empty():
			sim.data.deposits[sim.cell_key(tile)] = {"x": tile.x, "y": tile.y, "kind": source, "left": 0, "regrow_at": NEVER}

static func _raise(rescue: RefCounted, sim: RefCounted, cell: Vector2i, kind: String) -> String:
	_clear(sim, cell, kind)
	var id := "place_" + kind
	var camp := {"x": cell.x, "y": cell.y, "place": kind, "guards": [], "captives": [], "loot_pending": {},
		"chest": rescue._new_chest(Vector2(cell), "far")}
	var crew: Array = KINDS[kind].crew
	for index in crew.size():
		rescue._post_guard(sim, id, camp, crew[index], cell + POSTS[index])
	sim.data.rescue_camps[id] = camp
	if kind == "den":
		DenBear.settle(sim, camp)
	return id

static func house(camp: Dictionary) -> Vector2:
	return Vector2(float(camp.x), float(camp.y)) + Vector2(HOUSE)

static func braziers(camp: Dictionary) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if camp.get("place", "") == "shrine":
		for offset in BRAZIERS:
			spots.append(Vector2(float(camp.x), float(camp.y)) + Vector2(offset))
	return spots

## The things of a place that stand in the way, as circles.
static func circles(camp: Dictionary) -> Array[Vector3]:
	var found: Array[Vector3] = []
	if camp.has("place"):
		for half in HOUSE_HALVES:
			var middle := house(camp) + half
			found.append(Vector3(middle.x, middle.y, HOUSE_RADIUS))
		for spot in braziers(camp):
			found.append(Vector3(spot.x, spot.y, BRAZIER_RADIUS))
	return found

## The cells of the house and of the braziers.
static func cells(camp: Dictionary) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	if camp.has("place"):
		var middle := Vector2i(house(camp).round())
		for y in range(-1, 2):
			for x in range(-1, 2):
				found.append(middle + Vector2i(x, y))
		for spot in braziers(camp):
			found.append(Vector2i(spot.round()))
	return found

static func has_boon(sim: RefCounted, boon: String) -> bool:
	return bool(sim.data.get("boons", {}).get(boon, false))

static func grant(sim: RefCounted, boon: String) -> void:
	sim.data.get_or_add("boons", {})[boon] = true

## What lies in the chest of a place. Every hero in the world gets a sword of their own, or furs for a cloak.
static func goods(sim: RefCounted, kind: String) -> Dictionary:
	var things: Dictionary = KINDS[kind].goods.duplicate()
	if kind == "mine":
		things[BLADE] = maxi(1, sim.sessions.size())
	elif kind == "den":
		things["bear_hide"] = 2 * maxi(1, sim.sessions.size())
	return things

## What everybody may know: where the places are from the start, and what they are once one of the heroes has seen them.
## `seen` tells whether the hero who asks sees a cell now.
static func known(sim: RefCounted, seen: Callable) -> Dictionary:
	var result := {}
	for id: String in sim.data.get("rare_places", {}).values():
		var camp: Dictionary = sim.data.rescue_camps.get(id, {})
		if not camp.is_empty():
			if not camp.get("seen", false) and (seen.call(Vector2i(int(camp.x), int(camp.y))) or seen.call(Vector2i(house(camp)))):
				camp.seen = true
			result[id] = {"x": camp.x, "y": camp.y, "kind": camp.place if camp.get("seen", false) else "", "taken": camp.chest.opened if camp.place == "den" else has_boon(sim, KINDS[camp.place].boon)}
	return result
