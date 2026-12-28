extends RefCounted
## Things that have to be walked around. For a hero they are round. Residents, raiders and animals
## keep to the middles of cells and go around the whole cell, see `is_obstacle` in simulation.gd.

const World = preload("res://scripts/world_system.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Places = preload("res://scripts/rare_places.gd")

## How near the middle of a hero comes to the middle of a thing.
const RESOURCES := {"wood": 0.42, "stone": 0.62, "iron_ore": 0.62}
const BUILDINGS := {"campfire": 0.5, "bonfire": 0.6, "floor_torch": 0.28, "warning_sign": 0.3}
const CAMP_FIRE := 0.5
const CAGE := 0.65
const CHEST := 0.42
const SITE := 0.8
const CART := 0.7
## Moves are checked in steps no longer than this, so that a dash cannot leap over a trunk.
const STEP := 0.25
const NEAR := 4.0

## A fence and a gate stop heroes as soon as they start to rise. Other buildings stop them when they are finished.
static func is_wall(building: Dictionary) -> bool:
	var design: Resource = Economy.BUILDINGS.get(building.type)
	if design == null or not design.blocking or Placement.gate_open(building):
		return false
	var progress := float(building.progress)
	return progress >= 100.0 or (progress > 0.0 and Placement.is_fence(building.type))

## An open pit and burning tar are walked around. A covered trap is not in the way.
const OPEN_PIT := 0.5
const BURNING_TAR := 0.6

static func building_radius(building: Dictionary) -> float:
	if building.has("sprung") and building.type == "spike_pit":
		return OPEN_PIT
	if building.has("alight"):
		return BURNING_TAR
	return BUILDINGS.get(building.type, 0.0) if float(building.progress) > 0.0 else 0.0

## Places, camp fires, chests, carts and cages near a point as circles. The records look the same on the host and in a snapshot.
static func loose(point: Vector2, sites: Dictionary, camps: Dictionary, captives: Dictionary) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for site: Dictionary in sites.values():
		_add(found, point, Placement.point(site), SITE)
	for camp: Dictionary in camps.values():
		if camp.has("fire_position"):
			_add(found, point, camp.fire_position, CAMP_FIRE)
		for circle in Places.circles(camp):
			_add(found, point, Vector2(circle.x, circle.y), circle.z)
		if camp.has("chest"):
			_add(found, point, camp.chest, CHEST)
		for cart: Vector2 in camp.get("carts", []):
			_add(found, point, cart, CART)
	for captive: Dictionary in captives.values():
		if str(captive.get("owner", "")).is_empty():
			_add(found, point, Placement.point(captive), CAGE)
	return found

## The cells of all places, camp fires, chests, carts and cages.
static func landmarks(sites: Dictionary, camps: Dictionary, captives: Dictionary) -> Dictionary:
	var cells := {}
	for site: Dictionary in sites.values():
		cells[Vector2i(Placement.point(site).round())] = true
	for camp: Dictionary in camps.values():
		if camp.has("fire_position"):
			cells[Vector2i(camp.fire_position.round())] = true
		for cell in Places.cells(camp):
			cells[cell] = true
		if camp.has("chest"):
			cells[Vector2i(camp.chest.round())] = true
		for cart: Vector2 in camp.get("carts", []):
			cells[Vector2i(cart.round())] = true
	for captive: Dictionary in captives.values():
		if str(captive.get("owner", "")).is_empty():
			cells[Vector2i(Placement.point(captive).round())] = true
	return cells

static func _add(found: Array[Vector3], point: Vector2, center: Vector2, radius: float) -> void:
	if center.distance_squared_to(point) < NEAR * NEAR:
		found.append(Vector3(center.x, center.y, radius))

## Returns where a step ends when round things push the hero aside.
## `radius_at` tells how wide the thing in a cell is, `others` are circles that do not keep to the cells.
static func around(from: Vector2, to: Vector2, radius_at: Callable, others: Array[Vector3]) -> Vector2:
	var circles := others.duplicate()
	var middle := Vector2i(to.round())
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := middle + Vector2i(x, y)
			var radius: float = radius_at.call(cell)
			if radius > 0.0:
				circles.append(Vector3(cell.x, cell.y, radius))
	var place := to
	for index in circles.size():
		var center := Vector2(circles[index].x, circles[index].y)
		# Whoever is already inside, because a tree has grown there, may only walk out.
		circles[index].z = minf(circles[index].z, from.distance_to(center))
		if place.distance_to(center) < circles[index].z:
			place = center + (from - center if place == center else place - center).normalized() * circles[index].z
	for circle in circles:
		if place.distance_to(Vector2(circle.x, circle.y)) < circle.z - 0.001:
			return from
	return place
