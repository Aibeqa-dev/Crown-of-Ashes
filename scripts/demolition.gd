extends RefCounted
## Taking down any building of the village, one at a time. The client asks these rules
## to colour the building under the pointer, and the server asks them again before it obeys.

const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const RETURNED_SHARE := 0.5
## Taking one of these down by mistake costs the village a lot, so the client wants a second click.
const PRECIOUS := ["settlement_center", "warehouse", "player_house"]

static func problem(building: Dictionary, owner: String, actor: String, origin: Vector2) -> String:
	if building.get("owner") != owner:
		return "denied"
	var keeper := str(building.get("keeper", ""))
	if not keeper.is_empty() and keeper != actor:
		return "demolish_not_yours"
	var cells := Placement.building_cells(building)
	var nearest := origin.clamp(Vector2(cells.front()), Vector2(cells.back()))
	return "too_far" if origin.distance_to(nearest) > Placement.MAX_DISTANCE else ""

## An unfinished site returns everything that was paid. A finished building returns a half, less if it is damaged.
static func refund(building: Dictionary) -> Dictionary:
	var kind: String = building.type
	if building.has("alight"):
		return {}
	if float(building.get("progress", 0.0)) < 100.0:
		return _whole(building.get("paid", {}))
	var design: Resource = Economy.BUILDINGS[kind]
	var value := worth(building)
	var strength := float(building.get("max_hp", design.hit_points))
	var condition := clampf(float(building.get("hp", strength)) / strength, 0.0, 1.0)
	var result := {}
	for item: String in value:
		result[item] = ceili(int(value[item]) * RETURNED_SHARE * condition)
	# The better fence is paid for before the work on it is done.
	if building.has("upgrade_to"):
		_add(result, building.fort_project.cost if building.has("fort_project") else Economy.BUILDINGS[building.upgrade_to].cost())
	return _whole(result)

## What the finished building took to build.
static func worth(building: Dictionary) -> Dictionary:
	var kind: String = building.type
	var value: Dictionary = Economy.BUILDINGS[kind].cost()
	if Placement.is_gate(building):
		for item: String in value:
			value[item] = int(value[item]) * Placement.gate_span(building)
		_add(value, Placement.GATE_COSTS[kind])
	_add(value, building.get("fort_paid", {}))
	return value

static func _add(total: Dictionary, more: Dictionary) -> void:
	for item: String in more:
		total[item] = int(total.get(item, 0)) + int(more[item])

static func _whole(items: Dictionary) -> Dictionary:
	var result := {}
	for item: String in items:
		if int(items[item]) > 0:
			result[item] = int(items[item])
	return result
