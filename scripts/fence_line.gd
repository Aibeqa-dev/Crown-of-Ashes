extends RefCounted

## Heights at which the sections of a fence meet, so that it runs down a slope as one line.
## Two neighbours ask for the same joint and get the same height, whichever of them asks.

const Terrain = preload("res://scripts/world_terrain_3d.gd")
const STEP := 0.125
## A fence is this thick on each side of its line, and neither side may hang over the ground.
const HALF_WIDTH := preload("res://scripts/fort_ladder_path.gd").FOOTING
const CELL := 1.0

var _terrain: Terrain
var _fallback: float

## Ground that is not loaded yet counts as level with the given height.
func _init(terrain: Terrain, fallback: float) -> void:
	_terrain = terrain
	_fallback = fallback

func ground(at: Vector2, across: Vector2) -> float:
	var lowest := INF
	for side: float in [-HALF_WIDTH, 0.0, HALF_WIDTH]:
		var point := at + across * side
		lowest = minf(lowest, _terrain.height_at(point) if _terrain.has_ground(point) else _fallback)
	return lowest

## How far the ground falls below a straight line between two points.
func sag(from: Vector2, to: Vector2) -> float:
	var across := (to - from).normalized().orthogonal().abs()
	var first := ground(from, across)
	var last := ground(to, across)
	var steps := roundi(from.distance_to(to) / STEP)
	var deepest := 0.0
	for index in range(1, steps):
		var part := float(index) / steps
		deepest = maxf(deepest, lerpf(first, last, part) - ground(from.lerp(to, part), across))
	return deepest

## Height of the joint at the edge between two pieces lying along the direction, with their lengths.
## The joint sinks by the deeper hollow of the two, so that no light shows under either.
func joint(edge: Vector2, direction: Vector2, behind := CELL, ahead := CELL) -> float:
	var hollow := 0.0
	# A corner covers only half of its cell, from the middle to the edge.
	for reach: float in [-behind, -CELL * 0.5, CELL * 0.5, ahead]:
		hollow = maxf(hollow, sag(edge, edge + direction * reach))
	return ground(edge, direction.orthogonal().abs()) - hollow

## Height of the middle of a corner, where its arms meet.
func corner(center: Vector2, directions: Array[Vector2i]) -> float:
	var lowest := INF
	var hollow := 0.0
	# The turning area is flat even where the ground drops diagonally.
	for x: float in [-HALF_WIDTH, 0.0, HALF_WIDTH]:
		lowest = minf(lowest, ground(center + Vector2.RIGHT * x, Vector2.DOWN))
	for direction in directions:
		var along := Vector2(direction)
		lowest = minf(lowest, ground(center, along.orthogonal().abs()))
		hollow = maxf(hollow, sag(center, center + along * CELL * 0.5))
	return lowest - hollow

## Leans a piece of the given length along its X axis. Its posts stay upright.
static func lean(length: float, left: float, right: float) -> Transform3D:
	return Transform3D(Basis(Vector3(1.0, (right - left) / length, 0.0), Vector3.UP, Vector3.BACK), Vector3.UP * (left + right) * 0.5)
