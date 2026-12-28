extends RefCounted
## An abandoned village that barbarians hold. When its guards are dead, it belongs to the heroes: a second post with
## houses, a warehouse and a watchtower, where residents live and work apart from the main village.
## Every third raid goes there. Without its hall the post is lost, and the barbarians settle in again.
##
## The garrison is a camp of `rescue_camps` with the field `village`. The buildings are ordinary ones: they have
## no owner while the barbarians are there, and the field `old` for as long as the village stands.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Clans = preload("res://scripts/clans.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const ID := "lost_village"
const TITLE := ["Заброшенная деревня", "Abandoned village"]
const POST_TITLE := ["Второй пост", "Second post"]
const LETTER := ["В", "V"]
const HALL := "hall"
## Where the middle of the front wall of each building stands, seen from the square. A building may be larger than
## it is now: up to four cells wide and deep it still finds room here.
const LAYOUT := {
	"hall": ["settlement_center", Vector2i(0, -2)],
	"store": ["warehouse", Vector2i(-5, -1)],
	"house_1": ["house", Vector2i(5, -3)],
	"house_2": ["house", Vector2i(5, 2)],
	"house_3": ["house", Vector2i(-4, 4)],
	"tower": ["watchtower", Vector2i(2, 4)],
	"well": ["well", Vector2i(-2, 2)],
	"fence_1": ["wood_fence", Vector2i(-8, 1)],
	"fence_2": ["wood_fence", Vector2i(-8, 2)],
	"fence_3": ["wood_fence", Vector2i(-8, 3)],
	"fence_4": ["wood_fence", Vector2i(8, -1)],
	"fence_5": ["wood_fence", Vector2i(8, 0)],
}
## The strength that years without care have left in a building.
const WORN := 0.35
const GOODS := {"log": 12, "plank": 10, "rope": 6, "nails": 8, "firewood": 12, "camp_meal": 6, "bandage": 3}
const CREW: Array[String] = ["enforcer", "sentry", "sentry", "enforcer", "sentry", "sentry", "enforcer", "sentry"]
const POSTS: Array[Vector2i] = [Vector2i(-1, 1), Vector2i(1, 1), Vector2i(-3, 0), Vector2i(3, 0),
	Vector2i(3, -1), Vector2i(-3, 1), Vector2i(0, 2), Vector2i(1, -1)]
## Barbarians of the village follow a hero this far from the square.
const LEASH := 13.0
## Weeds and trees are gone from the square and from the doors.
const SQUARE := 3
const WALK := 40
const SHORT_WALK := 28
const SPACING := 18.0
const TIGHT_SPACING := 14.0
const FROM_HOME := 28.0
const SITE_SPACING := 11.0
## So many people come back to their village when it is free.
const SETTLERS := 2
const NAMES := ["Стоян", "Велена", "Гордей", "Зоря"]
## One raid of so many goes to the post.
const RAID_TURN := 3
const LONG_WAY := 20000

static func text(title: Array, language: String) -> String:
	return title[0 if language == "ru" else 1]

## Finds a place once in a world. An empty record means that the land had no room.
static func settle(rescue: RefCounted, sim: RefCounted, origin: Vector2i) -> void:
	if sim.data.get(ID) is Dictionary:
		return
	sim.data[ID] = {}
	var depths: Dictionary = rescue._survey(sim, origin, rescue.FAR_WALK)
	var score := func(cell: Vector2i, _depth: int, seed_value: int) -> int: return hash([seed_value, cell, ID])
	for wish: Array in [[WALK, rescue.FAR_WALK, SPACING], [SHORT_WALK, rescue.FAR_WALK, TIGHT_SPACING]]:
		for cell: Vector2i in rescue._sorted_sites(sim, origin, depths, wish[0], wish[1], score):
			if _fits(rescue, sim, cell, depths, wish[2]):
				_raise(rescue, sim, cell)
				return

static func design_of(slot: String) -> Resource:
	return Economy.BUILDINGS[LAYOUT[slot][0]]

static func anchor(cell: Vector2i, slot: String) -> Vector2i:
	var size: Vector2i = design_of(slot).footprint
	@warning_ignore("integer_division")
	return cell + LAYOUT[slot][1] - Vector2i(size.x / 2, size.y - 1)

static func _fits(rescue: RefCounted, sim: RefCounted, cell: Vector2i, depths: Dictionary, spacing: float) -> bool:
	if not rescue.camp_site_open(sim, cell, spacing) or rescue._is_watched(sim, cell):
		return false
	for offset in POSTS:
		if not depths.has(cell + offset):
			return false
	for slot: String in LAYOUT:
		var place := anchor(cell, slot)
		var design := design_of(slot)
		if not Placement.is_fence(design.kind) and not depths.has(place + design.entrance):
			return false
		for tile in Placement.cells(place, design.footprint):
			# A felled tree leaves a stump, and that must not stick out of a floor.
			if not depths.has(tile) or not sim.world.is_buildable(tile) or sim.world.resource_at(tile) == "wood":
				return false
	for site: Dictionary in sim.data.get("expedition_sites", {}).values():
		if rescue.point(site).distance_to(Vector2(cell)) < SITE_SPACING:
			return false
	for settlement: Dictionary in sim.data.settlements.values():
		if Placement.within_territory(Placement.territory_centers(settlement), Vector2(cell), FROM_HOME):
			return false
	return true

static func _raise(rescue: RefCounted, sim: RefCounted, cell: Vector2i) -> void:
	_clear(sim, cell)
	var place := {"x": cell.x, "y": cell.y, "held": false, "buildings": {}}
	sim.data[ID] = place
	for slot: String in LAYOUT:
		_put_up(sim, place, slot)
	sim.data.buildings[place.buildings.store].stock = GOODS.duplicate()
	sim.data.rescue_camps[ID] = {"x": cell.x, "y": cell.y, "village": true, "guards": [], "captives": [], "loot_pending": {}}
	_garrison(rescue, sim)

## An old building of nobody, worn by weather.
static func _put_up(sim: RefCounted, place: Dictionary, slot: String) -> void:
	var cell := Vector2i(int(place.x), int(place.y))
	var id: String = sim.place_building("", LAYOUT[slot][0], anchor(cell, slot), {})
	sim.data.buildings[id].merge({"progress": 100.0, "old": true, "hp": ceilf(design_of(slot).hit_points * WORN)}, true)
	place.buildings[slot] = id

static func _garrison(rescue: RefCounted, sim: RefCounted) -> void:
	var camp: Dictionary = sim.data.rescue_camps[ID]
	for index in CREW.size():
		var spot := Vector2i(int(camp.x), int(camp.y)) + POSTS[index]
		rescue._post_guard(sim, ID, camp, CREW[index], sim._clear_standing_cell(spot, spot))

static func _clear(sim: RefCounted, cell: Vector2i) -> void:
	var ground := {}
	for y in range(-SQUARE, SQUARE + 1):
		for x in range(-SQUARE, SQUARE + 1):
			ground[cell + Vector2i(x, y)] = true
	for slot: String in LAYOUT:
		var door: Vector2i = anchor(cell, slot) + design_of(slot).entrance
		for step in [Vector2i.ZERO, Vector2i.DOWN]:
			ground[door + step] = true
	for tile: Vector2i in ground:
		var source: String = sim.world.resource_at(tile)
		if not source.is_empty():
			sim.data.deposits[sim.cell_key(tile)] = {"x": tile.x, "y": tile.y, "kind": source, "left": 0, "regrow_at": sim.Places.NEVER}

static func record(sim: RefCounted) -> Dictionary:
	return sim.data.get(ID, {})

static func is_held(sim: RefCounted) -> bool:
	return bool(record(sim).get("held", false))

## The hall of the post while the heroes hold it, or nothing.
static func hall(sim: RefCounted) -> String:
	if not is_held(sim):
		return ""
	var id: String = record(sim).buildings.get(HALL, "")
	return id if sim.data.buildings.has(id) else ""

static func is_near(sim: RefCounted, where: Vector2) -> bool:
	var id := hall(sim)
	return not id.is_empty() and sim.position(sim.data.buildings[id]).distance_to(where) <= sim.TERRITORY + 2.0

## The middle of the village this resident belongs to.
static func center_for(sim: RefCounted, npc: Dictionary) -> Dictionary:
	if npc.get("post", false):
		var id := hall(sim)
		if not id.is_empty():
			return sim.data.buildings[id]
	return sim.data.settlements.get(npc.owner, {})

## Builders do not walk from one village to the other.
static func is_own_side(sim: RefCounted, npc: Dictionary, building: Dictionary) -> bool:
	return bool(npc.get("post", false)) == is_near(sim, sim.position(building))

## Whether the raid is at the walls of this resident.
static func concerns(raid: Dictionary, npc: Dictionary) -> bool:
	return bool(raid.get("post", false)) == bool(npc.get("post", false))

static func raid_target(sim: RefCounted, serial: int) -> String:
	return hall(sim) if serial % RAID_TURN == 0 else ""

## Called once in a second.
static func advance(rescue: RefCounted, sim: RefCounted) -> void:
	var place := record(sim)
	if place.is_empty():
		return
	if not place.held:
		# A thunderstorm may have burnt the hall down while the barbarians were at home.
		if not sim.data.buildings.has(place.buildings.get(HALL, "")) and not _put_back(rescue, sim, place, HALL):
			return
		if sim.data.rescue_camps.has(ID) and sim.data.rescue_camps[ID].guards.is_empty() and sim.data.settlements.has(sim.SHARED_OWNER):
			_free(sim, place)
	elif hall(sim).is_empty() and sim.data.first_raid.get("state") != "active":
		_abandon(rescue, sim, place)

static func _free(sim: RefCounted, place: Dictionary) -> void:
	place.held = true
	place.seen = true
	for id: String in place.buildings.values():
		if sim.data.buildings.has(id):
			sim.hand_over(id, sim.SHARED_OWNER)
	sim._add_outpost(sim.data.settlements[sim.SHARED_OWNER], sim.data.buildings[place.buildings[HALL]])
	if not place.get("settled", false):
		place.settled = true
		sim.grant_settlement_xp(sim.SHARED_OWNER, sim.Heroes.XP.place)
		_welcome(sim, place)

static func _welcome(sim: RefCounted, place: Dictionary) -> void:
	var owner: String = sim.SHARED_OWNER
	var room: int = int(Clans.bonus(sim.clan_of(owner), "residents", Clans.BASE_RESIDENTS)) - _population(sim, owner)
	for index in mini(SETTLERS, room):
		var home := free_house(sim, owner, true)
		if home.is_empty():
			return
		var door: Vector2i = sim.entrance_of(sim.data.buildings[home])
		sim.data.npcs[sim.next_id("n")] = {
			"owner": owner, "name": NAMES[posmod(int(sim.data.seed) + index, NAMES.size())],
			"x": door.x, "y": door.y, "health": 100.0, "role": "idle", "home": home, "post": true,
			"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(),
		}
	place.settlers = mini(SETTLERS, maxi(0, room))

static func _population(sim: RefCounted, owner: String) -> int:
	return sim.data.npcs.values().filter(func(npc: Dictionary) -> bool: return npc.owner == owner and not npc.has("fighter")).size()

## A finished house with a bed to spare, at the post or in the main village.
static func free_house(sim: RefCounted, owner: String, at_post: bool) -> String:
	var taken := {}
	for npc: Dictionary in sim.data.npcs.values():
		var home := str(npc.get("home", ""))
		taken[home] = int(taken.get(home, 0)) + 1
	for id: String in sim.by_owner.get(owner, []):
		var building: Dictionary = sim.data.buildings[id]
		if building.type == "house" and float(building.progress) >= 100.0 and is_near(sim, sim.position(building)) == at_post \
				and int(taken.get(id, 0)) < int(sim.BUILDINGS.house.beds):
			return id
	return ""

## The post has no hall any more. The people go home, and the barbarians put up what is missing and stay.
static func _abandon(rescue: RefCounted, sim: RefCounted, place: Dictionary) -> void:
	var cell := Vector2i(int(place.x), int(place.y))
	for id: String in sim.data.npcs:
		var npc: Dictionary = sim.data.npcs[id]
		if npc.get("post", false):
			_go_home(sim, id, npc)
	if rescue._is_watched(sim, cell):
		return
	for slot: String in LAYOUT:
		if not sim.data.buildings.has(place.buildings.get(slot, "")):
			_put_back(rescue, sim, place, slot)
	if not place.buildings.has(HALL):
		# Something else stands where the hall was. The village is no more, and the rest stays with the heroes.
		sim.data[ID] = {}
		sim.data.rescue_camps.erase(ID)
		return
	for id: String in place.buildings.values():
		sim.hand_over(id, "")
	place.held = false
	_garrison(rescue, sim)

## False when something else stands there now.
static func _put_back(rescue: RefCounted, sim: RefCounted, place: Dictionary, slot: String) -> bool:
	place.buildings.erase(slot)
	var tiles := Placement.cells(anchor(Vector2i(int(place.x), int(place.y)), slot), design_of(slot).footprint)
	if not tiles.all(func(tile: Vector2i) -> bool: return rescue.open_cell(sim, tile)):
		return false
	_put_up(sim, place, slot)
	return true

static func _go_home(sim: RefCounted, id: String, npc: Dictionary) -> void:
	npc.erase("post")
	npc.erase("home")
	var home := free_house(sim, npc.owner, false)
	if not home.is_empty():
		npc.home = home
	var altar: String = sim.altar_id(npc.owner)
	var door: String = home if not home.is_empty() else altar
	if not door.is_empty():
		sim.worker_system.send_to(id, sim.entrance_of(sim.data.buildings[door]))

## Moves a resident to the post or back. The ledger of either village serves.
static func move(sim: RefCounted, owner: String, id: String, to_post: bool) -> String:
	var npc: Dictionary = sim.worker_system.jobs.own_resident(sim, owner, id)
	if npc.is_empty():
		return "denied"
	if hall(sim).is_empty():
		return "post_missing"
	if bool(npc.get("post", false)) == to_post:
		return "post_same"
	if sim.data.first_raid.get("state") == "active":
		return "post_raid"
	if not npc.task.is_empty() or not npc.pending_task.is_empty() or not npc.cargo.is_empty() or npc.has("production"):
		return "task_active"
	var home := free_house(sim, owner, to_post)
	if home.is_empty():
		return "post_beds" if to_post else "beds"
	if not sim.worker_system.send_to(id, sim.entrance_of(sim.data.buildings[home])):
		return "post_no_way"
	npc.home = home
	if to_post:
		npc.post = true
	else:
		npc.erase("post")
	return "post_sent" if to_post else "post_left"

## What everybody may know: a question mark until one of the heroes has seen the square.
static func known(sim: RefCounted, seen: Callable) -> Dictionary:
	var place := record(sim)
	if place.is_empty():
		return {}
	if not place.get("seen", false) and seen.call(Vector2i(int(place.x), int(place.y))):
		place.seen = true
	var people := 0
	for npc: Dictionary in sim.data.npcs.values():
		people += int(npc.get("post", false))
	return {"x": place.x, "y": place.y, "seen": place.get("seen", false), "held": place.held,
		"settlers": int(place.get("settlers", 0)), "people": people, "remaining": sim.data.rescue_camps.get(ID, {}).get("guards", []).size()}
