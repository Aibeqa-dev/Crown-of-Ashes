extends RefCounted
## Trees and rocks that a hero has to walk around. Everybody else passes them by the old rules,
## because the ways of residents, raiders and animals lead through the middle of the cells.

const World = preload("res://scripts/world_system.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")

## How near the middle of a hero comes to the middle of a trunk or a rock.
const RADII := {"wood": 0.42, "stone": 0.62, "iron_ore": 0.62}
## Moves are checked in steps shorter than the smallest radius, so that a dash cannot leap over a trunk.
const STEP := 0.25

## A fence stops heroes as soon as it starts to rise. Other buildings stop them when they are finished.
static func is_wall(building: Dictionary) -> bool:
	var design: Resource = Economy.BUILDINGS.get(building.type)
	if design == null or not design.blocking or Placement.gate_open(building):
		return false
	var progress := float(building.progress)
	return progress >= 100.0 or (progress > 0.0 and Placement.is_fence(building.type))

## Returns where a step ends when trees and rocks push the hero aside.
## `stands` tells whether the resource of a kind in a cell is still there.
static func around(world: World, from: Vector2, to: Vector2, stands: Callable) -> Vector2:
	var near: Array[Vector3] = []
	var middle := Vector2i(to.round())
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := middle + Vector2i(x, y)
			var kind := world.resource_at(cell)
			var radius := float(RADII.get(kind, 0.0))
			if radius > 0.0 and to.distance_to(Vector2(cell)) < radius + STEP and stands.call(cell, kind):
				# Whoever is already inside, because a tree has grown there, may only walk out.
				near.append(Vector3(cell.x, cell.y, minf(radius, from.distance_to(Vector2(cell)))))
	var place := to
	for circle in near:
		var center := Vector2(circle.x, circle.y)
		if place.distance_to(center) < circle.z:
			place = center + (from - center if place == center else place - center).normalized() * circle.z
	for circle in near:
		if place.distance_to(Vector2(circle.x, circle.y)) < circle.z - 0.001:
			return from
	return place
