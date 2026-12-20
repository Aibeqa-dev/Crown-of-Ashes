extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const DAY_SECONDS := preload("res://scripts/resource_rules.gd").DAY_SECONDS
const CROPS := {
	"herbs": {"inputs": {"seeds": 1}, "days": 1, "amount": 2},
	"cotton": {"inputs": {"seeds": 1, "cotton": 1}, "days": 2, "amount": 3},
}
const REMEDY_HEALING := 25.0
const MAX_HEALTH := 100.0
const FOOD_RECOVERY := {"camp_meal": Vector2(5.0, 30.0), "meal": Vector2(15.0, 55.0), "roast_meat": Vector2(18.0, 50.0)}

static func plant(sim: RefCounted, owner: String, player: Dictionary, crop: String, station_id := "") -> String:
	if not CROPS.has(crop):
		return "denied"
	var garden := _garden(sim, owner, player, station_id)
	if garden.is_empty():
		return "station_required"
	return plant_in(sim, player, garden, crop)

static func plant_in(sim: RefCounted, actor: Dictionary, garden: Dictionary, crop: String) -> String:
	if not CROPS.has(crop):
		return "denied"
	if not garden.get("crop", {}).is_empty():
		return "crop_occupied"
	var recipe: Dictionary = CROPS[crop]
	if not Pack.charge_materials(actor.bag, recipe.inputs):
		return "cost"
	garden.crop = {"item": crop, "ready_at": sim.clock + float(recipe.days) * DAY_SECONDS}
	return "planted:" + crop

static func harvest_crop(sim: RefCounted, owner: String, player: Dictionary, station_id := "") -> String:
	var garden := _garden(sim, owner, player, station_id)
	if garden.is_empty():
		return "station_required"
	return harvest_from(sim, player, garden)

static func _garden(sim: RefCounted, owner: String, player: Dictionary, station_id: String) -> Dictionary:
	var id: String = sim.station_near(owner, player, "garden") if station_id.is_empty() else station_id
	var garden: Dictionary = sim.reachable_station(owner, player, id)
	return garden if garden.get("type") == "garden" else {}

static func harvest_from(sim: RefCounted, actor: Dictionary, garden: Dictionary) -> String:
	var crop: Dictionary = garden.get("crop", {})
	if crop.is_empty() or not CROPS.has(crop.get("item")):
		return "no_crop"
	if sim.clock < float(crop.ready_at):
		return "crop_growing"
	var item: String = crop.item
	var amount: int = CROPS[item].amount
	var updated: Array = actor.bag.duplicate(true)
	if Pack.capacity(updated, item) < amount:
		return "bag_full"
	Pack.add(updated, item, amount)
	if Pack.capacity(updated, "seeds") < 1:
		return "bag_full"
	Pack.add(updated, "seeds", 1)
	actor.bag.assign(updated)
	garden.erase("crop")
	return "harvested_crop:%s:%d" % [item, amount]

static func use_item(player: Dictionary, item: String) -> String:
	if FOOD_RECOVERY.has(item):
		var recovery: Vector2 = FOOD_RECOVERY[item]
		if float(player.health) >= MAX_HEALTH and float(player.stamina) >= 100.0:
			return "healthy"
		if not Pack.charge_materials(player.bag, {item: 1}):
			return "cost"
		player.health = minf(MAX_HEALTH, float(player.health) + recovery.x)
		player.stamina = minf(100.0, float(player.stamina) + recovery.y)
		return "meal_eaten"
	if item != "remedy":
		return "denied"
	var health := float(player.health)
	if health >= MAX_HEALTH:
		return "healthy"
	if not Pack.charge_materials(player.bag, {"remedy": 1}):
		return "cost"
	var healed := minf(MAX_HEALTH - health, REMEDY_HEALING)
	player.health = health + healed
	return "healed:%d" % roundi(healed)
