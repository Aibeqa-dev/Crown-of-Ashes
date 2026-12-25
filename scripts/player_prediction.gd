extends RefCounted
## Moves a guest's own hero at once instead of waiting for the host's answer.
## The host still decides where the hero is. Every snapshot says which input the host has applied and for how long,
## so the guest starts from the host's position and repeats only the steps that the host has not seen yet.

const Placement = preload("res://scripts/building_placement.gd")
const RiverIce = preload("res://scripts/river_ice.gd")
const Obstacles = preload("res://scripts/obstacles.gd")

const KEEP_SECONDS := 2.0
# Buildings farther away than this cannot be reached before the next snapshots.
const NEAR := 14.0
# Without news from the host the hero stops, so that it does not have to come back a long way.
const BLIND_SECONDS := 0.8

var position := Vector2.ZERO
var active := false

var _world: RefCounted
var _ice := RiverIce.new()
var _clock := 0.0
var _heard_at := 0.0
var _input := {"serial": 0, "direction": Vector2.ZERO, "sprint": false, "block": false}
var _sent := {}
var _steps: Array[Dictionary] = []
var _pace := {}
# Cells near the hero with a building, and whether it stops the hero.
var _built := {}
var _deposits := {}

func setup(world: RefCounted) -> void:
	_world = world
	_ice.setup(world)
	active = false
	_sent.clear()
	_steps.clear()

func sent(serial: int, direction: Vector2, sprint: bool, block: bool) -> void:
	_input = {"serial": serial, "direction": direction.limit_length(), "sprint": sprint, "block": block}
	_sent[serial] = _clock

func observe(frame: Dictionary, player: Dictionary) -> void:
	var applied: Dictionary = frame.get("input", {})
	if applied.is_empty():
		return
	var origin := Placement.point(player)
	_pace = applied.pace
	_ice.adopt(float(frame.get("calendar_time", 0.0)), frame.get("ice", {}))
	_built = _nearby_buildings(frame.buildings, origin)
	_deposits = frame.get("deposits", {})
	position = origin
	_heard_at = _clock
	active = true
	var serial := int(applied.serial)
	if not _sent.has(serial):
		_steps.clear()
		return
	var seen: float = _sent[serial] + float(applied.age)
	for old: int in _sent.keys():
		if old < serial:
			_sent.erase(old)
	while not _steps.is_empty() and (_steps[0].at <= seen or _steps[0].at < _clock - KEEP_SECONDS):
		_steps.pop_front()
	for step in _steps:
		_walk(step.input, step.delta)

func advance(delta: float) -> void:
	_clock += delta
	if not active or _clock - _heard_at > BLIND_SECONDS:
		return
	_steps.append({"at": _clock, "delta": delta, "input": _input})
	if _steps.size() > 240:
		_steps.pop_front()
	_walk(_input, delta)

# Mirrors the walking part of Simulation.advance.
func _walk(input: Dictionary, delta: float) -> void:
	var direction: Vector2 = input.direction
	if direction == Vector2.ZERO:
		return
	var gait := "walk"
	if _ice.is_open_water(Vector2i(position.round())):
		gait = "swim"
	elif input.block:
		gait = "block"
	elif input.sprint:
		gait = "run"
	var travel: Vector2 = direction * float(_pace[gait]) * delta
	var count := maxi(1, ceili(maxf(absf(travel.x), absf(travel.y)) / Obstacles.STEP))
	var step := travel / float(count)
	for _index in count:
		var before := position
		if _free(position, position + Vector2(step.x, 0.0)):
			position.x += step.x
		if _free(position, position + Vector2(0.0, step.y)):
			position.y += step.y
		if position != before:
			var aside := Obstacles.around(_world, before, position, _stands)
			position = aside if aside == position or _free(before, aside) else before

func _stands(cell: Vector2i, _kind: String) -> bool:
	var deposit: Dictionary = _deposits.get("%d,%d" % [cell.x, cell.y], {})
	return not _built.has(cell) and int(deposit.get("left", 1)) > 0

func _free(from: Vector2, to: Vector2) -> bool:
	var cell := Vector2i(to.round())
	if _built.get(cell, false) and cell != Vector2i(from.round()):
		return false
	return _world.is_walkable(cell) or _world.is_swimmable(cell)

static func _nearby_buildings(buildings: Dictionary, origin: Vector2) -> Dictionary:
	var built := {}
	for building: Dictionary in buildings.values():
		if Placement.point(building).distance_squared_to(origin) > NEAR * NEAR:
			continue
		var wall := Obstacles.is_wall(building)
		for cell in Placement.building_cells(building):
			built[cell] = wall
	return built
