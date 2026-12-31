extends RefCounted
## A player house holds the belongings of its keeper, and nobody else can open it.
## The shared warehouse is the place for residents. The server applies the rules.

const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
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

## The chest groups worn and pristine copies into the same visible stacks.
static func deposit_limit(slot: Dictionary, stock: Dictionary, top_up: bool) -> int:
	if slot.is_empty():
		return 0
	var item: String = slot.get("item", "")
	var size := Pack.stack_limit(item)
	if size <= 0:
		return 0
	var quantity := mini(size, int(slot.qty))
	if not top_up:
		return quantity
	var partial := Items.stock_quantity(stock, item) % size
	return mini(quantity, size - partial) if partial > 0 else 0

static func store_backpack(sim: RefCounted, player_id: String, house_id: String, top_up: bool) -> String:
	var house: Dictionary = sim.data.buildings.get(house_id, {})
	if not is_house(house) or house.get("owner") != sim.settlement_owner(player_id):
		return "denied"
	var capacity: int = sim.storage_capacity(house)
	if capacity <= 0:
		return "denied"
	var player: Dictionary = sim.data.players[player_id]
	if not sim.near_entrance(player, house):
		return "near_warehouse"
	if not opens_for(sim, house, player_id):
		return "not_your_house"
	var room := capacity - Items.count(house.stock)
	var moved := 0
	for index in range(Pack.HOTBAR_COUNT, Pack.SLOT_COUNT):
		if room <= 0:
			break
		if index == player.equipped:
			continue
		var limit := mini(room, deposit_limit(player.bag[index], house.stock, top_up))
		if limit <= 0:
			continue
		var amount: int = sim.store_stack(player.bag, house.stock, index, limit)
		moved += amount
		room -= amount
	if moved == 0:
		return "nothing_moved"
	# Claim an unassigned legacy house only after a successful transfer.
	house.keeper = player_id
	return "stored:%d" % moved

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
		sim.ruins.forget_building(id, chest.owner)
		var store: String = sim.storage_for(chest.owner, sim.position(chest), true)
		if store.is_empty():
			# Without a warehouse the goods lie where the chest stood.
			sim.ruins.leave_goods(id, sim.position(chest), goods)
		else:
			_put(sim, store, goods)
	for player_id: String in sim.data.players:
		var house: Dictionary = sim.data.buildings.get(sim.data.players[player_id].get("home_building", ""), {})
		if is_house(house) and str(house.get("keeper", "")).is_empty():
			enter(sim, house, player_id)
	for id: String in sim.data.buildings:
		if is_house(sim.data.buildings[id]):
			sim.ruins.release_store_tasks(id)

## Workshops and building sites once held things too. What an older world left in them goes to the nearest warehouse.
static func empty_workshops(sim: RefCounted) -> void:
	for id: String in sim.data.buildings:
		var building: Dictionary = sim.data.buildings[id]
		if is_house(building) or sim.storage_capacity(building) > 0:
			continue
		var entrance := Vector2(sim.entrance_of(building))
		var store: String = sim.storage_for(building.owner, entrance, true)
		if not building.stock.is_empty():
			var goods: Dictionary = building.stock
			building.stock = {}
			if store.is_empty():
				sim.ruins.leave_goods(id, entrance, goods)
			else:
				_put(sim, store, goods)
		if not store.is_empty():
			for npc: Dictionary in sim.data.npcs.values():
				for order: Dictionary in [npc.get("task", {}), npc.get("pending_task", {})]:
					if order.get("destination") == id and order.get("source") != store:
						order.destination = store
		sim.ruins.release_store_tasks(id)

static func _put(sim: RefCounted, store: String, goods: Dictionary) -> void:
	var stock: Dictionary = sim.data.buildings[store].stock
	for item: String in goods:
		stock[item] = int(stock.get(item, 0)) + int(goods[item])
