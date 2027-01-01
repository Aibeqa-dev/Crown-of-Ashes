extends RefCounted

const Pack = preload("res://scripts/pack_inventory.gd")
const DAY_SECONDS := preload("res://scripts/resource_rules.gd").DAY_SECONDS
const CROPS := {
	"herbs": {"inputs": {"seeds": 1}, "days": 1, "amount": 2},
	"cotton": {"inputs": {"seeds": 1, "cotton": 1}, "days": 2, "amount": 3},
}
const REMEDY_HEALING := 25.0
const BANDAGE_HEALING := 15.0
const MAX_HEALTH := 100.0
const MAX_SATIETY := 100.0
const FOOD_RECOVERY := {
	"camp_meal": {"health": 5.0, "stamina": 30.0, "satiety": 35.0},
	"fried_eggs": {"health": 6.0, "stamina": 25.0, "satiety": 30.0},
	"roast_chicken": {"health": 12.0, "stamina": 40.0, "satiety": 45.0},
	"meal": {"health": 15.0, "stamina": 55.0, "satiety": 65.0},
	"roast_meat": {"health": 18.0, "stamina": 50.0, "satiety": 60.0},
	"roast_venison": {"health": 20.0, "stamina": 55.0, "satiety": 60.0},
}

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
	var amount: int = CROPS[item].amount + int(sim.Clans.bonus(sim.clan_of(garden.get("owner", "")), "crop", 0.0))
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

## Whether the hero is hurt, or for food also hungry or tired.
static func helps(player: Dictionary, item: String) -> bool:
	return float(player.health) < float(player.get("max_health", MAX_HEALTH)) or (FOOD_RECOVERY.has(item)
		and (float(player.stamina) < 100.0 or float(player.get("satiety", MAX_SATIETY)) < MAX_SATIETY))

static func use_item(player: Dictionary, item: String) -> String:
	if FOOD_RECOVERY.has(item):
		var recovery: Dictionary = FOOD_RECOVERY[item]
		var satiety := float(player.get("satiety", MAX_SATIETY))
		var strongest := float(player.get("max_health", MAX_HEALTH))
		if not helps(player, item):
			return "healthy"
		if not Pack.charge_materials(player.bag, {item: 1}):
			return "cost"
		player.health = minf(strongest, float(player.health) + float(recovery.health))
		player.stamina = minf(100.0, float(player.stamina) + float(recovery.stamina))
		player.satiety = minf(MAX_SATIETY, satiety + float(recovery.satiety))
		return "meal_eaten"
	if item not in ["remedy", "bandage"]:
		return "denied"
	var health := float(player.health)
	var maximum := float(player.get("max_health", MAX_HEALTH))
	if health >= maximum:
		return "healthy"
	if not Pack.charge_materials(player.bag, {item: 1}):
		return "cost"
	var healed := minf(maximum - health, BANDAGE_HEALING if item == "bandage" else REMEDY_HEALING)
	player.health = health + healed
	return "healed:%d" % roundi(healed)
