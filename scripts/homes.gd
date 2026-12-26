extends RefCounted
## A player house holds the belongings of its keeper, and nobody else can open it.
## The shared warehouse is the place for residents. The server applies the rules.

const HOUSE := "player_house"
const RETIRED_CHEST := "chest"

static func is_house(building: Dictionary) -> bool:
	return building.get("type") == HOUSE

static func house_of(sim: RefCounted, player_id: String) -> String:
	for id: String in sim.data.buildings:
		var building: Dictionary = sim.data.buildings[id]
		if is_house(building) and building.get("keeper", "") == player_id:
			return id
	return ""

## A house from an older world may have no keeper yet. It opens for a player who has no house.
static func opens_for(sim: RefCounted, building: Dictionary, player_id: String) -> bool:
	if not sim.data.players.has(player_id):
		return false
	var keeper := str(building.get("keeper", ""))
	return keeper == player_id if not keeper.is_empty() else house_of(sim, player_id).is_empty()

## The first use settles who keeps such a house.
static func enter(sim: RefCounted, building: Dictionary, player_id: String) -> bool:
	if not opens_for(sim, building, player_id):
		return false
	building.keeper = player_id
	return true

## Takes the chests of older worlds off the map before the buildings are indexed.
static func retire_chests(data: Dictionary) -> Dictionary:
	var retired := {}
	for id: String in data.buildings.keys():
		if data.buildings[id].get("type") == RETIRED_CHEST:
			retired[id] = data.buildings[id]
			data.buildings.erase(id)
	return retired

## Finishes loading an older world: chests give back what they held and cost, houses get their keepers.
static func settle(sim: RefCounted, chests: Dictionary) -> void:
	for id: String in chests:
		var chest: Dictionary = chests[id]
		var goods: Dictionary = chest.get("stock", {}).duplicate()
		var paid: Dictionary = chest.get("paid", {})
		for item: String in paid:
			goods[item] = int(goods.get(item, 0)) + int(paid[item])
		sim.forget_building(id, chest.owner)
		var store: String = sim.storage_for(chest.owner, sim.position(chest), true)
		if store.is_empty():
			# Without a warehouse the goods lie where the chest stood.
			sim.leave_goods(id, sim.position(chest), goods)
			continue
		var stock: Dictionary = sim.data.buildings[store].stock
		for item: String in goods:
			stock[item] = int(stock.get(item, 0)) + int(goods[item])
	for player_id: String in sim.data.players:
		var house: Dictionary = sim.data.buildings.get(sim.data.players[player_id].get("home_building", ""), {})
		if is_house(house) and str(house.get("keeper", "")).is_empty():
			enter(sim, house, player_id)
	for id: String in sim.data.buildings:
		if is_house(sim.data.buildings[id]):
			sim.release_store_tasks(id)
