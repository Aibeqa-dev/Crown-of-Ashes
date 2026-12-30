extends RefCounted
## What mending a building costs. It mirrors demolition: a ruin mended to full takes the same half
## of the price that a sound building returns. The client shows this price, and the server takes it.

const Economy = preload("res://scripts/economy_catalog.gd")
const Demolition = preload("res://scripts/demolition.gd")

## Setting a sprung trap again is not a repair: nothing of it is broken.
static func is_free(building: Dictionary) -> bool:
	return building.has("sprung") and building.type != "log_trap"

static func strength(building: Dictionary) -> float:
	return float(building.get("max_hp", Economy.BUILDINGS[building.type].hit_points))

static func missing(building: Dictionary) -> float:
	return maxf(0.0, strength(building) - float(building.hp))

## The materials for the next points of strength. A whole piece is taken when its first point is mended,
## and the building remembers how far it lasts, so many small repairs cost as much as a single big one.
## `part` is less than one while a smith lives in the village, see newcomers.gd.
static func price(building: Dictionary, points: float, part := 1.0) -> Dictionary:
	var result := {}
	if building.get("type") == "log_trap" and building.has("sprung"):
		return {"wood": 2} if float(building.hp) <= 1.0 and points > 0.0 else {}
	if is_free(building):
		return result
	var capacity := strength(building)
	var before := float(building.get("mended", 0.0)) / capacity
	var after := before + points / capacity
	var worth: Dictionary = Demolition.worth(building)
	for item: String in worth:
		var share := int(worth[item]) * Demolition.RETURNED_SHARE * part * (1.0 - float(building.get("raid_repair_cut", 0.0)))
		var amount := _pieces(share * after) - _pieces(share * before)
		if amount > 0:
			result[item] = amount
	return result

static func full_price(building: Dictionary, part := 1.0) -> Dictionary:
	return price(building, missing(building), part)

static func mend(building: Dictionary, points: float) -> void:
	var capacity := strength(building)
	if not is_free(building):
		# Two full repairs take whole pieces of everything, so the count can start again there.
		building.mended = fmod(float(building.get("mended", 0.0)) + points, capacity * 2.0)
	building.hp = minf(capacity, float(building.hp) + points)

static func _pieces(amount: float) -> int:
	return ceili(amount - 0.0001)
